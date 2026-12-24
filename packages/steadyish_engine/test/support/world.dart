import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';

import 'fake_cloud.dart';
import 'fake_edition.dart';
import 'fake_github.dart';
import 'fake_workers.dart';
import 'model_replies.dart';
import 'newsroom.dart';
import 'wav.dart';

/// Secrets that exist only in tests. None of them may ever be printed.
final Map<String, String> testSecrets = {
  'GEMINI_API_KEY': 'g-secret',
  'CLOUDFLARE_API_TOKEN': 'cf-secret',
  'GITHUB_TOKEN': 'gh-secret',
  'EDITION_SIGNING_KEY': _pem(),
};

// The PEM text that `openssl genpkey -algorithm ED25519` would print.
String _pem() {
  const prefix = [48, 46, 2, 1, 0, 48, 5, 6, 3, 43, 101, 112, 4, 34, 4, 32];
  const label = 'PRIVATE KEY';
  return '-----BEGIN $label-----\n'
      '${base64Encode([...prefix, ...testSeed])}\n'
      '-----END $label-----\n';
}

/// The whole engine, wired to an internet that lives in memory.
final class TestWorld {
  TestWorld._(this.cloud, this._keyring)
    : newsroom = Newsroom(cloud),
      github = FakeGitHub(cloud),
      workers = FakeWorkers(cloud) {
    final site = repo.site.cloudflare;
    workers
      ..serve('readsteadyish.com', [site.editionWorker, site.siteWorker])
      ..serve('preview.readsteadyish.com', [site.siteWorker]);
    for (final lifeline in repo.seed.lifelines) {
      programPage(lifeline.id, 'Apply now for help.');
    }
  }

  /// Starts a world. The database is empty until `migrate` has run.
  static Future<TestWorld> start() async =>
      TestWorld._(await FakeCloud.start(migrated: false), await testKeyring());

  /// The fake internet.
  final FakeCloud cloud;

  /// Feeds, models and auditors.
  final Newsroom newsroom;

  /// Issues.
  final FakeGitHub github;

  /// Deployments.
  final FakeWorkers workers;

  final EditionKeyring _keyring;

  /// Current time.
  DateTime now = DateTime.utc(2027, 1, 19, 11, 13);

  /// Everything the program printed.
  final List<String> output = [];

  /// Settings from the environment.
  final Map<String, String> env = {
    ...testSecrets,
    'GITHUB_REPOSITORY': 'radiofreelove/steadyish',
  };

  int _run = 0;

  /// Runs one command, the way a workflow would.
  Future<int> run(List<String> args) => runEngine(
    args,
    EngineWorld(
      repo: repo,
      keyring: _keyring,
      http: cloud,
      env: {...env, 'GITHUB_RUN_ID': '${++_run}', 'GITHUB_RUN_ATTEMPT': '1'},
      out: output.add,
      err: output.add,
      now: () => now,
      sleep: (_) async {},
    ),
  );

  /// Puts [text] on the page of one program.
  void programPage(String id, String text, {int status = 200}) {
    final url = Uri.parse(
      repo.seed.lifelines.singleWhere((l) => l.id == id).url,
    );
    cloud.routes.insert(
      0,
      (call) => call.url.host != url.host
          ? null
          : call.url.path == '/robots.txt'
          ? HttpReply(404, url: call.url)
          : call.url.path == url.path
          ? textReply(
              '<p>$text</p><p>${'More about the program. ' * 20}</p>',
              status: status,
              url: call.url,
            )
          : null,
    );
  }

  /// Lets the voice model read every transcript at a natural pace.
  void voiceWorks({int? seconds}) {
    final others = newsroom;
    cloud.on('generativelanguage.googleapis.com', (call) {
      if (!call.url.path.startsWith('/v1beta/')) return others.gemini(call);
      final body = utf8.decode(call.body!);
      final words = RegExp(r'"text":"((?:[^"\\]|\\.)*)"').firstMatch(body)![1]!;
      final length =
          seconds ??
          (words.split(RegExp(r'\s|\\n')).length * 60 / 140 +
                  '<long pause>'.allMatches(words).length)
              .round();
      return geminiAudio(hum(seconds: length), seconds: length);
    });
  }

  /// The edition a reader would get now.
  Future<Edition?> edition() => readerSees(cloud, workers);
}

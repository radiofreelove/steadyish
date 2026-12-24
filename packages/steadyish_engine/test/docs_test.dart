@TestOn('linux')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/fake_edition.dart';

/// Runs what the documentation tells people to run.
void main() {
  /// The first block of [language] code in the file at [path].
  String block(String path, String language) {
    final fence = RegExp(
      '^```$language\n(.*?)^```',
      multiLine: true,
      dotAll: true,
    );
    return fence.firstMatch(repo.text(path))!.group(1)!;
  }

  Future<String> printed(List<String> args) async {
    final lines = <String>[];
    await runZoned(
      () => runEngine(
        args,
        EngineWorld(
          repo: repo,
          http: _NoNetwork(),
          env: const {},
          out: lines.add,
          err: lines.add,
          now: () => DateTime.utc(2027, 1, 19),
          sleep: (_) async {},
        ),
      ),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => lines.addAll(line.split('\n')),
      ),
    );
    return '${lines.join('\n')}\n';
  }

  test('the README shows what the example really prints', () async {
    expect(
      block('README.md', 'text'),
      await printed(['check-sentence', '--example']),
    );
  });

  test('this repository passes its own ten checks', () async {
    final lines = <String>[];
    final exitCode = await runRepoChecks(repo, lines.add);
    expect(exitCode, 0, reason: lines.join('\n'));
  });

  test('docs/development.md names every engine command', () async {
    final help = await printed(['help']);
    final commands = [
      for (final line in RegExp(
        r'^  ([a-z][a-z-]+)  ',
        multiLine: true,
      ).allMatches(help.split('Available commands:').last))
        line.group(1)!,
    ];
    expect(commands.length, greaterThan(12));
    final page = repo.text('docs/development.md');
    for (final command in commands) {
      expect(page, contains('`$command'), reason: command);
    }
  });

  group('the script in docs/verify-an-edition.md', () {
    late Directory folder;
    late Directory served;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('verify');
      served = Directory('${folder.path}/served')..createSync();
      final curl = File('${folder.path}/curl')
        ..writeAsStringSync(
          '#!/bin/sh\ncp "\$SERVED/\$(basename "\$3")" "\$2"\n',
        );
      Process.runSync('chmod', ['+x', curl.path]);
    });
    tearDown(() => folder.deleteSync(recursive: true));

    final clip = utf8.encode('stands in for a recording');

    /// Puts a signed guide, the public keys and a clip where curl finds them.
    Future<void> serve({
      bool withClip = true,
      String keyId = '2027-01',
      List<int> Function(List<int> payload)? tamper,
      List<int>? servedClip,
    }) async {
      final vector = jsonDecode(
        repo.text('test_vectors/edition_valid_triad.json'),
      ) as Map<String, Object?>;
      final payload = vector['payload']! as Map<String, Object?>;
      final reset =
          (payload['resets']! as List<Object?>).first! as Map<String, Object?>;
      final digest = AudioDigest.sha256Hex(clip);
      final url = AudioAsset.urlFor(
        clipId: reset['id']! as String,
        sha256: digest,
      );
      reset['audio'] = withClip
          ? {
              ...reset['audio']! as Map<String, Object?>,
              'sha256': digest,
              'url': url,
            }
          : null;
      final envelope = await SignedEditionEnvelope.sign(
        Edition.fromJson(payload),
        keyId: keyId,
        signer: await Ed25519Signer.fromSeed(testSeed),
      );
      final json = envelope.toJson();
      if (tamper != null) {
        json['payload'] = base64Encode(tamper([...envelope.payload]));
      }
      void write(String name, List<int> bytes) =>
          File('${served.path}/$name').writeAsBytesSync(bytes);
      write('latest.json', utf8.encode(jsonEncode(json)));
      final keyring = await testKeyring();
      write(
        'edition_keys.json',
        utf8.encode(
          jsonEncode({
            'keys': {
              for (final MapEntry(:key, :value) in keyring.keys.entries)
                key: base64Encode(value),
            },
          }),
        ),
      );
      write(url.split('/').last, servedClip ?? clip);
    }

    ProcessResult follow() => Process.runSync(
      'bash',
      ['-c', block('docs/verify-an-edition.md', 'bash')],
      workingDirectory: folder.path,
      environment: {
        'PATH': '${folder.path}:${Platform.environment['PATH']}',
        'SERVED': served.path,
      },
    );

    test('passes a real edition and its recording', () async {
      await serve();
      final run = follow();
      expect('${run.stdout}', contains('Signature Verified Successfully'));
      expect('${run.stdout}', contains('clip.m4a: OK'));
      expect(run.exitCode, 0, reason: '${run.stderr}');
    });

    test('copes with an edition that has no recordings yet', () async {
      await serve(withClip: false);
      final run = follow();
      expect('${run.stdout}', contains('No recordings in this edition.'));
      expect(run.exitCode, 0, reason: '${run.stderr}');
    });

    test('stops at one changed byte', () async {
      await serve(tamper: (bytes) => bytes..[200] ^= 1);
      final run = follow();
      expect(run.exitCode, isNot(0));
      expect('${run.stdout}', isNot(contains('clip.m4a')));
    });

    test('stops at a key this repository does not list', () async {
      await serve(keyId: '2031-09');
      expect(follow().exitCode, isNot(0));
    });

    test('stops at a swapped recording', () async {
      await serve(servedClip: utf8.encode('something else'));
      final run = follow();
      expect('${run.stdout}', contains('clip.m4a: FAILED'));
      expect(run.exitCode, isNot(0));
    });
  });
}

final class _NoNetwork implements HttpSender {
  @override
  Future<HttpReply> send(HttpCall call) => fail('no network in this command');
}

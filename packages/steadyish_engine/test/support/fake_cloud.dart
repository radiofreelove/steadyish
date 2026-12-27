import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

/// The repository under test.
final repo = RepoFiles.find();

/// Answers a request, or returns null to say it does not know the address.
typedef Route = FutureOr<HttpReply?> Function(HttpCall call);

/// The whole outside world, in memory.
///
/// D1 is real SQLite. Everything else is a route a test adds. A request that
/// no route answers fails the test, so nothing can reach out by surprise.
final class FakeCloud implements HttpSender {
  FakeCloud._(this._sqlite) {
    _sqlite.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) => _waiting.removeAt(0).complete(line));
  }

  /// Starts an empty database and applies the real migration.
  static Future<FakeCloud> start({bool migrated = true}) async {
    final script = repo.file(
      'packages/steadyish_engine/test/support/fake_d1.py',
    );
    final cloud = FakeCloud._(await Process.start('python3', [script.path]));
    addTearDown(cloud._sqlite.kill);
    if (migrated) {
      final d1 = D1Client(cloud, repo.site.cloudflare, token: 'cf-token');
      for (final path in repo.list('migrations', suffix: '.sql')) {
        await d1.migrate(repo.text(path));
      }
      cloud.calls.clear();
    }
    return cloud;
  }

  final Process _sqlite;
  final List<Completer<String>> _waiting = [];

  /// Extra routes, newest first.
  final List<Route> routes = [];

  /// Every request so far.
  final List<HttpCall> calls = [];

  /// When true, the database answers with an error.
  bool databaseDown = false;

  /// Adds a route that answers [host] with [answer].
  void on(String host, Route answer) =>
      routes.insert(0, (call) => call.url.host == host ? answer(call) : null);

  /// Requests that went to [host].
  List<HttpCall> to(String host) => [
    for (final call in calls)
      if (call.url.host == host) call,
  ];

  /// Runs [sql] directly, for setup and for looking at what was stored.
  Future<List<Map<String, Object?>>> sql(
    String sql, [
    List<String?> params = const [],
  ]) async => (await _run([
    {'sql': sql, 'params': params},
  ])).single;

  @override
  Future<HttpReply> send(HttpCall call) async {
    calls.add(call);
    for (final route in [...routes]) {
      if (await route(call) case final reply?) return reply;
    }
    if (call.url.path.contains('/d1/database/')) return _d1(call);
    fail('unexpected request: ${call.method} ${call.url}');
  }

  Future<HttpReply> _d1(HttpCall call) async {
    if (databaseDown) return jsonReply({'success': false}, status: 503);
    final body = jsonDecode(utf8.decode(call.body!)) as Map<String, Object?>;
    final batch = body['batch'] ?? [body];
    try {
      final rows = await _run(batch as List<Object?>);
      return jsonReply({
        'success': true,
        'errors': <Object?>[],
        'result': [
          for (final r in rows) {'success': true, 'results': r},
        ],
      });
    } on StateError catch (error) {
      return jsonReply({
        'success': false,
        'errors': [
          {'message': error.message},
        ],
      }, status: 400);
    }
  }

  Future<List<List<Map<String, Object?>>>> _run(List<Object?> batch) async {
    final line = Completer<String>();
    _waiting.add(line);
    _sqlite.stdin.writeln(jsonEncode(batch));
    final reply = jsonDecode(await line.future) as Map<String, Object?>;
    if (reply['error'] case final String error) throw StateError(error);
    return [
      for (final rows in reply['results']! as List<Object?>)
        (rows! as List<Object?>).cast<Map<String, Object?>>(),
    ];
  }
}

/// A JSON reply.
HttpReply jsonReply(Object? json, {int status = 200}) => HttpReply(
  status,
  body: Uint8List.fromList(utf8.encode(jsonEncode(json))),
  headers: const {'content-type': 'application/json'},
);

/// A text or HTML reply.
HttpReply textReply(String text, {int status = 200, Uri? url}) => HttpReply(
  status,
  body: Uint8List.fromList(utf8.encode(text)),
  headers: const {'content-type': 'text/html; charset=utf-8'},
  url: url,
);

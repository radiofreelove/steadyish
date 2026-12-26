import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';

import '../http/http_call.dart';

/// The database did not answer, or refused a query.
///
/// Whoever catches this must stop paid work: no ledger, no spending.
final class D1Unavailable implements Exception {
  /// Creates the error.
  const D1Unavailable(this.reason);

  /// Short reason that is safe to print.
  final String reason;

  @override
  String toString() => 'D1 is not available: $reason';
}

/// One statement and its text parameters.
typedef Statement = (String sql, List<String?> params);

/// Talks to Cloudflare D1 over its REST API.
///
/// D1 takes parameters as text there. SQLite sorts every number below every
/// text, so a query that compares a sum with a bare parameter is always true.
/// Cast number parameters with `CAST(? AS INTEGER)`.
final class D1Client {
  /// Creates a client for the database in [cloudflare].
  D1Client(this._http, CloudflareConfig cloudflare, {required this._token})
    : _url = Uri.https(
        'api.cloudflare.com',
        '/client/v4/accounts/${cloudflare.accountId}'
            '/d1/database/${cloudflare.d1DatabaseId}/query',
      );

  final HttpSender _http;
  final Uri _url;
  final String _token;

  /// Runs one statement and returns its rows.
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<String?> params = const [],
  ]) async => (await _send({'sql': sql, 'params': params})).first;

  /// Runs statements together. If one fails, none of them count.
  Future<void> batch(List<Statement> statements) async {
    await batchQuery(statements);
  }

  /// Runs statements together and returns the rows for each statement.
  ///
  /// If one fails, none of them count.
  Future<List<List<Map<String, Object?>>>> batchQuery(
    List<Statement> statements,
  ) async {
    if (statements.isEmpty) return const [];
    final results = await _send({
      'batch': [
        for (final (sql, params) in statements) {'sql': sql, 'params': params},
      ],
    });
    if (results.length != statements.length) {
      throw const D1Unavailable('unreadable reply');
    }
    return results;
  }

  /// Applies a migration file.
  Future<void> migrate(String sql) => _send({'sql': sql});

  Future<List<List<Map<String, Object?>>>> _send(Object body) async {
    final HttpReply reply;
    try {
      reply = await _http.send(
        HttpCall(
          'POST',
          _url,
          headers: {
            'authorization': 'Bearer $_token',
            'content-type': 'application/json',
          },
          body: utf8.encode(jsonEncode(body)),
        ),
      );
    } on HttpProblem catch (problem) {
      throw D1Unavailable(problem.kind.name);
    }
    if (!reply.ok) throw D1Unavailable('status ${reply.status}');
    try {
      final json = reply.json;
      if (json case {'success': true, 'result': final List<Object?> results}) {
        return [
          for (final result in results)
            if (result case {
              'success': true,
              'results': final List<Object?> rows,
            })
              rows.cast<Map<String, Object?>>().toList()
            else
              throw const FormatException(),
        ];
      }
      throw const FormatException();
    } on FormatException {
      throw const D1Unavailable('unreadable reply');
    }
  }
}

import 'dart:convert';

import '../http/http_call.dart';
import 'run_log.dart';

/// Labels the engine may use.
enum IssueLabel {
  /// A program opened, closed or started a waitlist.
  grantStatusChange('grant-status-change'),

  /// A program's link is gone.
  brokenLifeline('broken-lifeline'),

  /// A cited study was retracted.
  retraction('retraction'),

  /// Spending reached the warning level.
  spendWarning('spend-warning'),

  /// Spending reached the hard stop.
  spendHalted('spend-halted');

  const IssueLabel(this.wire);

  /// Name on GitHub.
  final String wire;
}

/// Opens issues when a person should look at something.
final class GitHubIssues {
  /// Creates a client for [repository], such as `owner/name`.
  GitHubIssues(this._http, this._log, {required this.repository, this._token});

  final HttpSender _http;
  final RunLog _log;
  final String? _token;

  /// Repository that gets the issues.
  final String repository;

  final Map<IssueLabel, Set<String>> _openTitles = {};

  /// Opens an issue unless an open one with the same title exists.
  ///
  /// It never throws: a missing issue must not stop a run.
  Future<void> open(
    IssueLabel label, {
    required String title,
    required String body,
  }) async {
    final token = _token;
    if (token == null || token.isEmpty) {
      _log.event('issue_skipped', {'label': label.wire});
      return;
    }
    final headers = {
      'authorization': 'Bearer $token',
      'accept': 'application/vnd.github+json',
      'content-type': 'application/json',
    };
    Uri issues([Map<String, String>? query]) =>
        Uri.https('api.github.com', '/repos/$repository/issues', query);
    try {
      var titles = _openTitles[label];
      if (titles == null) {
        final existing = await _http.send(
          HttpCall(
            'GET',
            issues({'state': 'open', 'labels': label.wire, 'per_page': '100'}),
            headers: headers,
          ),
        );
        if (!existing.ok) throw const FormatException();
        titles = {
          for (final issue in existing.json! as List<Object?>)
            if ((issue! as Map<String, Object?>)['title'] case final String t)
              t,
        };
        _openTitles[label] = titles;
      }
      if (titles.contains(title)) return;
      final created = await _http.send(
        HttpCall(
          'POST',
          issues(),
          headers: headers,
          body: utf8.encode(
            jsonEncode({
              'title': title,
              'body': body,
              'labels': [label.wire],
            }),
          ),
        ),
      );
      if (!created.ok) throw const FormatException();
      titles.add(title);
      _log.event('issue_opened', {'label': label.wire});
    } on HttpProblem {
      _log.event('issue_failed', {'label': label.wire});
    } on FormatException {
      _log.event('issue_failed', {'label': label.wire});
    }
  }
}

/// A short quote from a web page, fenced so that it cannot notify anyone or
/// change how the issue reads.
String quoteForIssue(String text) {
  final plain = text
      .replaceAll('`', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final short = plain.length <= 240 ? plain : '${plain.substring(0, 240)}...';
  return '```text\n$short\n```';
}

import 'dart:convert';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'fake_cloud.dart';

/// One open issue.
typedef Issue = ({String title, String body, List<String> labels});

/// GitHub's issue list, in memory.
final class FakeGitHub {
  /// Answers for `api.github.com` on [cloud].
  FakeGitHub(FakeCloud cloud) {
    cloud.on('api.github.com', _answer);
  }

  /// Open issues, oldest first.
  final List<Issue> issues = [];

  /// Whether GitHub answers with an error.
  bool down = false;

  /// Titles of open issues with [label].
  List<String> titled(String label) => [
    for (final i in issues)
      if (i.labels.contains(label)) i.title,
  ];

  HttpReply _answer(HttpCall call) {
    if (down) return jsonReply({}, status: 500);
    expect(call.headers['authorization'], 'Bearer gh-secret');
    expect(call.url.path, '/repos/radiofreelove/steadyish/issues');
    if (call.method == 'GET') {
      final label = call.url.queryParameters['labels'];
      return jsonReply([
        for (final i in issues)
          if (i.labels.contains(label)) {'title': i.title, 'state': 'open'},
      ]);
    }
    final json = jsonDecode(utf8.decode(call.body!)) as Map<String, Object?>;
    issues.add((
      title: json['title']! as String,
      body: json['body']! as String,
      labels: (json['labels']! as List<Object?>).cast<String>(),
    ));
    return jsonReply({'number': issues.length}, status: 201);
  }
}

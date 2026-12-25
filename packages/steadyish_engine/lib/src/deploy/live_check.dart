import '../http/http_call.dart';
import 'cf_direct.dart';
import 'headers_file.dart';

/// Reads a deployment back the way a visitor would.
final class LiveCheck {
  /// Creates a check.
  LiveCheck(this._http, {Future<void> Function(Duration)? sleep})
    : _sleep = sleep ?? Future<void>.delayed;

  final HttpSender _http;
  final Future<void> Function(Duration) _sleep;

  static const _tries = 12;

  /// Waits until [url] serves exactly [bytes] with [status], then checks its
  /// headers. Throws [DeployProblem] after a minute.
  Future<void> expect(
    Uri url,
    List<int> bytes, {
    required HeadersFile headers,
    int status = 200,
  }) async {
    for (var attempt = 1; ; attempt++) {
      final HttpReply reply;
      try {
        reply = await _http.send(HttpCall.get(url));
      } on HttpProblem catch (problem) {
        final permanent =
            problem.kind == HttpProblemKind.refused ||
            problem.kind == HttpProblemKind.tooLarge;
        if (permanent || attempt == _tries) {
          throw DeployProblem('read back', '${url.host} ${problem.kind.name}');
        }
        await _sleep(const Duration(seconds: 5));
        continue;
      }
      if (reply.status == status && sameBytes(reply.body, bytes)) {
        final problems = headers.problems(reply);
        if (problems.isNotEmpty) {
          throw DeployProblem('headers', problems.join(', '));
        }
        return;
      }
      if (attempt == _tries) {
        throw DeployProblem('read back', '$url is not the new file yet');
      }
      await _sleep(const Duration(seconds: 5));
    }
  }
}

/// Whether two files are the same.
bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

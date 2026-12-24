import 'dart:convert';
import 'dart:typed_data';

/// One request.
final class HttpCall {
  /// Creates a request. Redirects are followed only when [follow] is true.
  const HttpCall(
    this.method,
    this.url, {
    this.headers = const {},
    this.body,
    this.follow = false,
    this.maxBytes,
    this.timeout,
  });

  /// A plain read that carries no secret, so it may follow redirects.
  const HttpCall.get(Uri url, {Map<String, String> headers = const {}})
    : this('GET', url, headers: headers, follow: true);

  /// HTTP method.
  final String method;

  /// Full address.
  final Uri url;

  /// Request headers.
  final Map<String, String> headers;

  /// Request body.
  final List<int>? body;

  /// Whether to follow redirects. Never set this on a call with a secret.
  final bool follow;

  /// Largest reply to accept, when it differs from the client's own limit.
  final int? maxBytes;

  /// Longest wait, when it differs from the client's own limit.
  final Duration? timeout;
}

/// One complete reply.
final class HttpReply {
  /// Creates a reply.
  HttpReply(this.status, {Uint8List? body, this.headers = const {}, Uri? url})
    : body = body ?? Uint8List(0),
      url = url ?? Uri();

  /// Status code.
  final int status;

  /// Headers with lower-case names.
  final Map<String, String> headers;

  /// Whole body.
  final Uint8List body;

  /// Address that finally answered.
  final Uri url;

  /// True for 200 to 299.
  bool get ok => status >= 200 && status < 300;

  /// Body as text. Broken characters become replacement marks.
  String get text => utf8.decode(body, allowMalformed: true);

  /// Body as JSON.
  Object? get json => jsonDecode(text);
}

/// Why no reply came back.
enum HttpProblemKind {
  /// The address breaks our rules, so nothing was sent.
  refused,

  /// The name does not exist.
  noSuchHost,

  /// The connection failed or broke.
  connection,

  /// The server took too long.
  timeout,

  /// The body passed the size limit.
  tooLarge,

  /// The server kept redirecting.
  tooManyRedirects,
}

/// A request that ended without a reply.
///
/// It names the host and nothing else, so it is safe in a public log.
final class HttpProblem implements Exception {
  /// Creates a problem.
  const HttpProblem(this.kind, this.host);

  /// What went wrong.
  final HttpProblemKind kind;

  /// Host that was asked.
  final String host;

  @override
  String toString() => 'HTTP ${kind.name} at $host';
}

/// Anything that can send a request. Tests pass a stand-in.
abstract interface class HttpSender {
  /// Sends [call] and returns the reply, or throws an [HttpProblem].
  Future<HttpReply> send(HttpCall call);
}

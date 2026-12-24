import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'http_call.dart';
import 'public_address.dart';

/// Looks a host name up.
typedef Resolve = Future<List<InternetAddress>> Function(String host);

/// Opens a connection to one address.
typedef Dial = FutureOr<ConnectionTask<Socket>> Function(
  InternetAddress address,
  int port,
);

/// Waits between calls to hosts that ask for gentle use.
final class HostPacer {
  /// Creates a pacer from the shortest gap per host.
  HostPacer(
    this.gaps, {
    DateTime Function()? now,
    Future<void> Function(Duration)? sleep,
  }) : _now = now ?? DateTime.now,
       _sleep = sleep ?? Future<void>.delayed;

  /// Shortest time between two calls to one host.
  final Map<String, Duration> gaps;

  final DateTime Function() _now;
  final Future<void> Function(Duration) _sleep;
  final Map<String, DateTime> _last = {};

  /// Returns when the next call to [host] may go out.
  Future<void> wait(String host) async {
    final gap = gaps[host];
    if (gap == null) return;
    final last = _last[host];
    if (last != null) {
      final left = gap - _now().difference(last);
      if (left > Duration.zero) await _sleep(left);
    }
    _last[host] = _now();
  }
}

/// The only way this engine reaches the network.
///
/// It speaks https on port 443, resolves names itself, refuses any name that
/// points at a private address, and connects to the exact address it checked.
/// It keeps no cookies, follows at most five redirects and checks each one,
/// and stops at a size and a time limit.
final class SafeHttpClient implements HttpSender {
  /// Creates a client. Tests replace [resolve] and [dial].
  SafeHttpClient({
    this.maxBytes = 5 * 1024 * 1024,
    this.timeout = const Duration(seconds: 30),
    HostPacer? pacer,
    Resolve? resolve,
    Dial? dial,
  }) : _pacer = pacer ?? HostPacer(politeGaps),
       _resolve = resolve ?? InternetAddress.lookup,
       _dial = dial ?? _secureDial;

  /// NCBI allows three requests a second without a key. Crossref allows five
  /// for everyone on the same machine.
  static const politeGaps = {
    'eutils.ncbi.nlm.nih.gov': Duration(milliseconds: 400),
    'api.crossref.org': Duration(seconds: 1),
  };

  /// Name sent with every request, so site owners know who is asking.
  static const userAgent =
      'SteadyishWatch/1.0 (+https://readsteadyish.com/methodology)';

  static const _maxRedirects = 5;

  /// Largest body accepted.
  final int maxBytes;

  /// Longest wait for one whole reply.
  final Duration timeout;

  final HostPacer _pacer;
  final Resolve _resolve;
  final Dial _dial;
  final Set<HttpClient> _open = {};

  // An address from a lookup remembers its name, so the certificate is still
  // checked against the name while the socket goes to the checked address.
  static Future<ConnectionTask<Socket>> _secureDial(
    InternetAddress address,
    int port,
  ) => SecureSocket.startConnect(address, port);

  @override
  Future<HttpReply> send(HttpCall call) async {
    var url = call.url;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final reply = await _visit(call, url);
      final next = reply.headers['location'];
      final redirected = const {301, 302, 303, 307, 308}.contains(reply.status);
      if (!call.follow || !redirected || next == null) return reply;
      final target = Uri.tryParse(next);
      if (target == null) {
        throw HttpProblem(HttpProblemKind.refused, url.host);
      }
      url = url.resolveUri(target);
    }
    throw HttpProblem(HttpProblemKind.tooManyRedirects, call.url.host);
  }

  /// Drops every open connection.
  void close() {
    for (final client in _open.toList()) {
      client.close(force: true);
    }
    _open.clear();
  }

  Future<HttpReply> _visit(HttpCall call, Uri url) async {
    if (url.scheme != 'https' ||
        url.port != 443 ||
        url.userInfo.isNotEmpty ||
        url.host.isEmpty) {
      throw HttpProblem(HttpProblemKind.refused, url.host);
    }
    final addresses = await _lookUp(url.host);
    await _pacer.wait(url.host);
    final reply = await _tryAll(call, url, addresses);
    final viaIpv4 = [
      for (final a in addresses)
        if (a.type == InternetAddressType.IPv4) a,
    ];
    final wentOverIpv6 = addresses.first.type == InternetAddressType.IPv6;
    if (call.method == 'GET' &&
        const {401, 403}.contains(reply.status) &&
        wentOverIpv6 &&
        viaIpv4.isNotEmpty) {
      return _tryAll(call, url, viaIpv4);
    }
    return reply;
  }

  Future<List<InternetAddress>> _lookUp(String host) async {
    final List<InternetAddress> found;
    try {
      found = await _resolve(host).timeout(timeout);
    } on SocketException {
      throw HttpProblem(HttpProblemKind.noSuchHost, host);
    } on TimeoutException {
      throw HttpProblem(HttpProblemKind.timeout, host);
    }
    if (found.isEmpty) throw HttpProblem(HttpProblemKind.noSuchHost, host);
    if (!found.every(isPublicAddress)) {
      throw HttpProblem(HttpProblemKind.refused, host);
    }
    return found;
  }

  Future<HttpReply> _tryAll(
    HttpCall call,
    Uri url,
    List<InternetAddress> addresses,
  ) async {
    for (final address in addresses) {
      final client = HttpClient()
        ..connectionFactory = ((_, _, _) async => _dial(address, 443))
        ..findProxy = ((_) => 'DIRECT')
        ..userAgent = userAgent;
      _open.add(client);
      try {
        return await _exchange(
          client,
          call,
          url,
        ).timeout(call.timeout ?? timeout);
      } on TimeoutException {
        throw HttpProblem(HttpProblemKind.timeout, url.host);
      } on SocketException {
        if (address == addresses.last) {
          throw HttpProblem(HttpProblemKind.connection, url.host);
        }
      } on IOException {
        throw HttpProblem(HttpProblemKind.connection, url.host);
      } finally {
        _open.remove(client);
        client.close(force: true);
      }
    }
    throw HttpProblem(HttpProblemKind.connection, url.host);
  }

  Future<HttpReply> _exchange(HttpClient client, HttpCall call, Uri url) async {
    final request = await client.openUrl(call.method, url)
      ..followRedirects = false;
    call.headers.forEach(request.headers.set);
    if (call.body case final body?) {
      request
        ..contentLength = body.length
        ..add(body);
    }
    final response = await request.close();
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > (call.maxBytes ?? maxBytes)) {
        throw HttpProblem(HttpProblemKind.tooLarge, url.host);
      }
    }
    final headers = <String, String>{};
    response.headers.forEach(
      (name, values) => headers[name.toLowerCase()] = values.join(', '),
    );
    return HttpReply(
      response.statusCode,
      headers: headers,
      body: bytes.takeBytes(),
      url: url,
    );
  }
}

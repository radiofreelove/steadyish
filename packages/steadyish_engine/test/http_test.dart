import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

/// A public address that no test ever connects to.
final _public = InternetAddress('93.184.216.34');
final _public6 = InternetAddress('2606:2800:220:1::1');

/// Serves on loopback while the client believes it talks to the public web.
final class _Web {
  _Web._(this.server, this.client, this.dialed);

  static Future<_Web> start(
    FutureOr<void> Function(HttpRequest) handler, {
    Map<String, List<InternetAddress>>? dns,
    List<InternetAddress> unreachable = const [],
    int maxBytes = 5 * 1024 * 1024,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await handler(request);
      await request.response.close();
    });
    final dialed = <String>[];
    final client = SafeHttpClient(
      maxBytes: maxBytes,
      timeout: timeout,
      resolve: (host) async {
        final found = dns == null ? [_public] : dns[host];
        if (found == null) throw const SocketException('Failed host lookup');
        return found;
      },
      dial: (address, port) {
        dialed.add('${address.address}:$port');
        if (unreachable.contains(address)) {
          throw const SocketException('unreachable');
        }
        return Socket.startConnect(InternetAddress.loopbackIPv4, server.port);
      },
    );
    addTearDown(() async {
      client.close();
      await server.close(force: true);
    });
    return _Web._(server, client, dialed);
  }

  final HttpServer server;
  final SafeHttpClient client;
  final List<String> dialed;

  Future<HttpReply> get(String url) =>
      client.send(HttpCall.get(Uri.parse(url)));
}

Matcher _problem(HttpProblemKind kind) =>
    throwsA(isA<HttpProblem>().having((e) => e.kind, 'kind', kind));

void main() {
  group('public addresses', () {
    test('accepts only addresses on the open internet', () {
      for (final ok in ['93.184.216.34', '8.8.8.8', '2606:4700::6810:1']) {
        expect(isPublicAddress(InternetAddress(ok)), isTrue, reason: ok);
      }
      for (final bad in [
        '0.0.0.0',
        '10.1.2.3',
        '100.64.0.1',
        '127.0.0.1',
        '169.254.169.254',
        '172.16.0.1',
        '172.31.255.255',
        '192.0.0.8',
        '192.0.2.1',
        '192.168.1.1',
        '198.18.0.1',
        '198.51.100.7',
        '203.0.113.9',
        '224.0.0.1',
        '255.255.255.255',
        '::',
        '::1',
        '::ffff:10.0.0.1',
        '64:ff9b::a00:1',
        '100::1',
        '2001:db8::1',
        '2002:a00:1::',
        'fc00::1',
        'fd12:3456::1',
        'fe80::1',
        'ff02::1',
      ]) {
        expect(isPublicAddress(InternetAddress(bad)), isFalse, reason: bad);
      }
    });
  });

  group('SafeHttpClient', () {
    test('returns status, lower-case headers and body', () async {
      final web = await _Web.start((r) {
        r.response.headers.set('X-Test', 'yes');
        r.response.write('hello ${r.uri.path}');
      });
      final reply = await web.get('https://example.org/there');
      expect(reply.status, 200);
      expect(reply.headers['x-test'], 'yes');
      expect(reply.text, 'hello /there');
      expect(web.dialed, ['93.184.216.34:443']);
    });

    test('sends a body, and never cookies', () async {
      final web = await _Web.start((r) async {
        final body = await utf8.decodeStream(r);
        r.response.headers.set('set-cookie', 'a=b');
        r.response.write(
          jsonEncode({
            'method': r.method,
            'body': body,
            'type': r.headers.value('content-type'),
            'cookies': r.cookies.length,
          }),
        );
      });
      Future<HttpReply> post() => web.client.send(
        HttpCall(
          'POST',
          Uri.parse('https://example.org/'),
          headers: const {'content-type': 'application/json'},
          body: utf8.encode('{"a":1}'),
        ),
      );
      await post();
      expect((await post()).json, {
        'method': 'POST',
        'body': '{"a":1}',
        'type': 'application/json',
        'cookies': 0,
      });
    });

    test('refuses anything but https on port 443', () async {
      final web = await _Web.start((r) {});
      for (final url in [
        'http://example.org/',
        'https://example.org:8443/',
        'https://user:pw@example.org/',
        'file:///etc/passwd',
      ]) {
        await expectLater(web.get(url), _problem(HttpProblemKind.refused));
      }
      expect(web.dialed, isEmpty);
    });

    test('refuses a name that points anywhere private', () async {
      final web = await _Web.start(
        (r) {},
        dns: {
          'inside.example.org': [InternetAddress('10.0.0.8')],
          'mixed.example.org': [_public, InternetAddress('127.0.0.1')],
        },
      );
      for (final host in ['inside', 'mixed']) {
        await expectLater(
          web.get('https://$host.example.org/'),
          _problem(HttpProblemKind.refused),
        );
      }
      await expectLater(
        web.get('https://gone.example.org/'),
        _problem(HttpProblemKind.noSuchHost),
      );
      expect(web.dialed, isEmpty);
    });

    test('checks every stop of a redirect', () async {
      final web = await _Web.start(
        (r) {
          r.response.statusCode = 302;
          r.response.headers.set('location', switch (r.uri.path) {
            '/ok' => 'https://example.org/landed',
            '/private' => 'https://inside.example.org/',
            '/plain' => 'http://example.org/',
            _ => '/around',
          });
          if (r.uri.path == '/landed') {
            r.response
              ..statusCode = 200
              ..write('here');
          }
        },
        dns: {
          'example.org': [_public],
          'inside.example.org': [InternetAddress('192.168.0.2')],
        },
      );
      final landed = await web.get('https://example.org/ok');
      expect(
        (landed.text, '${landed.url}'),
        ('here', 'https://example.org/landed'),
      );
      await expectLater(
        web.get('https://example.org/private'),
        _problem(HttpProblemKind.refused),
      );
      await expectLater(
        web.get('https://example.org/plain'),
        _problem(HttpProblemKind.refused),
      );
      await expectLater(
        web.get('https://example.org/around'),
        _problem(HttpProblemKind.tooManyRedirects),
      );
    });

    test('a call that carries a secret is never redirected', () async {
      final web = await _Web.start((r) {
        r.response.statusCode = 307;
        r.response.headers.set('location', 'https://example.org/elsewhere');
      });
      final reply = await web.client.send(
        HttpCall('POST', Uri.parse('https://example.org/')),
      );
      expect(reply.status, 307);
      expect(web.dialed, hasLength(1));
    });

    test('stops reading at the size limit', () async {
      final web = await _Web.start(
        (r) => r.response.write('x' * 2000),
        maxBytes: 1000,
      );
      await expectLater(
        web.get('https://example.org/'),
        _problem(HttpProblemKind.tooLarge),
      );
    });

    test('gives up on a server that never answers', () async {
      final web = await _Web.start(
        (r) => Future<void>.delayed(const Duration(milliseconds: 400)),
        timeout: const Duration(milliseconds: 60),
      );
      await expectLater(
        web.get('https://example.org/'),
        _problem(HttpProblemKind.timeout),
      );
    });

    test('tries the next address when one is unreachable', () async {
      final web = await _Web.start(
        (r) => r.response.write('ok'),
        dns: {
          'example.org': [_public6, _public],
        },
        unreachable: [_public6],
      );
      expect((await web.get('https://example.org/')).text, 'ok');
      expect(web.dialed, hasLength(2));
    });

    test('retries a refusal over IPv4 once', () async {
      var calls = 0;
      final web = await _Web.start(
        (r) => r.response.statusCode = ++calls == 1 ? 403 : 200,
        dns: {
          'example.org': [_public6, _public],
        },
      );
      expect((await web.get('https://example.org/')).status, 200);
      expect(web.dialed.last, '93.184.216.34:443');
    });

    test('problems never repeat the address or the body', () async {
      final web = await _Web.start((r) {}, dns: const {});
      try {
        await web.get('https://example.org/path?token=abc');
        fail('expected a problem');
      } on HttpProblem catch (problem) {
        expect('$problem', contains('example.org'));
        expect('$problem', isNot(contains('token')));
      }
    });
  });

  group('HostPacer', () {
    test('spaces calls to one host and leaves other hosts alone', () async {
      var now = DateTime.utc(2027);
      final waits = <Duration>[];
      final pacer = HostPacer(
        {'eutils.ncbi.nlm.nih.gov': const Duration(milliseconds: 400)},
        now: () => now,
        sleep: (d) async {
          waits.add(d);
          now = now.add(d);
        },
      );
      await pacer.wait('eutils.ncbi.nlm.nih.gov');
      now = now.add(const Duration(milliseconds: 150));
      await pacer.wait('eutils.ncbi.nlm.nih.gov');
      await pacer.wait('example.org');
      await pacer.wait('example.org');
      expect(waits, [const Duration(milliseconds: 250)]);
    });
  });
}

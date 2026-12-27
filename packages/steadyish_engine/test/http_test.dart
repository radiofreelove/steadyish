import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

/// A public address that no test ever connects to.
final _public = InternetAddress('93.184.216.34');
final _public2 = InternetAddress('93.184.216.35');
final _public3 = InternetAddress('93.184.216.36');
final _public6 = InternetAddress('2606:2800:220:1::1');

/// Serves on loopback while the client believes it talks to the public web.
final class _Web {
  _Web._(this.server, this.client, this.dialed, this.resolved);

  static Future<_Web> start(
    FutureOr<void> Function(HttpRequest) handler, {
    Map<String, List<InternetAddress>>? dns,
    Resolve? resolve,
    List<InternetAddress> unreachable = const [],
    int maxBytes = 5 * 1024 * 1024,
    Duration timeout = const Duration(seconds: 5),
    Duration dnsTtl = const Duration(seconds: 60),
    int maxPoolEntries = 32,
    int maxDnsEntries = 128,
    DateTime Function()? now,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await handler(request);
      await request.response.close();
    });
    final dialed = <String>[];
    final resolved = <String>[];
    final client = SafeHttpClient(
      maxBytes: maxBytes,
      timeout: timeout,
      dnsTtl: dnsTtl,
      maxPoolEntries: maxPoolEntries,
      maxDnsEntries: maxDnsEntries,
      now: now,
      resolve: (host) async {
        resolved.add(host);
        if (resolve != null) return resolve(host);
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
    return _Web._(server, client, dialed, resolved);
  }

  final HttpServer server;
  final SafeHttpClient client;
  final List<String> dialed;
  final List<String> resolved;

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

    test('reuses cached DNS and keep-alive socket within TTL', () async {
      var now = DateTime.utc(2027);
      final web = await _Web.start(
        (r) => r.response.write('ok ${r.uri.path}'),
        dnsTtl: const Duration(seconds: 60),
        now: () => now,
      );
      for (var i = 0; i < 5; i++) {
        final reply = await web.get('https://example.org/$i');
        expect(reply.text, 'ok /$i');
        now = now.add(const Duration(seconds: 5));
      }
      expect(web.resolved, ['example.org']);
      expect(web.dialed, ['93.184.216.34:443']);
    });

    test(
      're-resolves after TTL expiry and refuses private rebinding',
      () async {
        var now = DateTime.utc(2027);
        var records = [_public];
        final web = await _Web.start(
          (r) => r.response.write('ok'),
          dnsTtl: const Duration(seconds: 30),
          now: () => now,
          resolve: (_) async => records,
        );
        expect((await web.get('https://example.org/first')).text, 'ok');
        now = now.add(const Duration(seconds: 29));
        expect((await web.get('https://example.org/cached')).text, 'ok');
        expect(web.resolved, hasLength(1));
        expect(web.dialed, hasLength(1));

        // DNS rebinds to include a private address after TTL expires.
        records = [_public, InternetAddress('10.0.0.1')];
        now = now.add(const Duration(seconds: 2));
        await expectLater(
          web.get('https://example.org/rebound'),
          _problem(HttpProblemKind.refused),
        );
        expect(web.resolved, hasLength(2));
        expect(web.dialed, hasLength(1));
      },
    );

    test('invalidates DNS cache when all cached addresses fail', () async {
      var records = [_public];
      final unreachable = <InternetAddress>[];
      final web = await _Web.start(
        (r) {
          r.response.headers.set(HttpHeaders.connectionHeader, 'close');
          r.response.write('ok');
        },
        resolve: (_) async => records,
        unreachable: unreachable,
      );
      expect((await web.get('https://example.org/1')).text, 'ok');
      expect(web.resolved, hasLength(1));

      // Cached address becomes unreachable; failure must invalidate DNS cache.
      unreachable.add(_public);
      await expectLater(
        web.get('https://example.org/2'),
        _problem(HttpProblemKind.connection),
      );
      expect(web.resolved, hasLength(1));

      // Next request re-resolves and reaches the new public address.
      records = [_public2];
      expect((await web.get('https://example.org/3')).text, 'ok');
      expect(web.resolved, hasLength(2));
      expect(web.dialed.last, '93.184.216.35:443');
    });

    test('IPv4 retry uses its own pool entry separate from IPv6', () async {
      var calls = 0;
      final web = await _Web.start(
        (r) => r.response.statusCode = (++calls).isOdd ? 403 : 200,
        dns: {
          'example.org': [_public6, _public],
        },
      );
      expect((await web.get('https://example.org/a')).status, 200);
      expect(web.dialed, ['2606:2800:220:1::1:443', '93.184.216.34:443']);

      // Second request reuses both the IPv6 and IPv4 pooled clients.
      expect((await web.get('https://example.org/b')).status, 200);
      expect(web.resolved, ['example.org']);
      expect(web.dialed, ['2606:2800:220:1::1:443', '93.184.216.34:443']);
    });

    test(
      'evicts only failing pool entry on timeout, tooLarge, and IO error',
      () async {
        final web = await _Web.start(
          (r) async {
            switch (r.uri.path) {
              case '/timeout':
                await Future<void>.delayed(const Duration(milliseconds: 250));
              case '/large':
                r.response.write('x' * 2000);
              case '/broken':
                final socket = await r.response.detachSocket(
                  writeHeaders: false,
                );
                socket.write('NOT_VALID_HTTP\r\n\r\n');
                await socket.flush();
                socket.destroy();
              default:
                r.response.write('ok');
            }
          },
          dns: {
            'flaky.example.org': [_public],
            'healthy.example.org': [_public2],
          },
          maxBytes: 500,
          timeout: const Duration(milliseconds: 80),
        );

        // Warm both hosts.
        expect((await web.get('https://flaky.example.org/ok')).text, 'ok');
        expect((await web.get('https://healthy.example.org/ok')).text, 'ok');
        expect(web.dialed, ['93.184.216.34:443', '93.184.216.35:443']);

        // Timeout evicts flaky, healthy stays warm.
        await expectLater(
          web.get('https://flaky.example.org/timeout'),
          _problem(HttpProblemKind.timeout),
        );
        expect((await web.get('https://healthy.example.org/ok')).text, 'ok');
        expect((await web.get('https://flaky.example.org/ok')).text, 'ok');
        expect(web.dialed.where((d) => d == '93.184.216.35:443'), hasLength(1));
        expect(web.dialed.where((d) => d == '93.184.216.34:443'), hasLength(2));

        // tooLarge evicts flaky, healthy stays warm.
        await expectLater(
          web.get('https://flaky.example.org/large'),
          _problem(HttpProblemKind.tooLarge),
        );
        expect((await web.get('https://healthy.example.org/ok')).text, 'ok');
        expect((await web.get('https://flaky.example.org/ok')).text, 'ok');
        expect(web.dialed.where((d) => d == '93.184.216.35:443'), hasLength(1));
        expect(web.dialed.where((d) => d == '93.184.216.34:443'), hasLength(3));

        // IOException evicts flaky, healthy stays warm.
        await expectLater(
          web.get('https://flaky.example.org/broken'),
          _problem(HttpProblemKind.connection),
        );
        expect((await web.get('https://healthy.example.org/ok')).text, 'ok');
        expect((await web.get('https://flaky.example.org/ok')).text, 'ok');
        expect(web.dialed.where((d) => d == '93.184.216.35:443'), hasLength(1));
        expect(web.dialed.where((d) => d == '93.184.216.34:443'), hasLength(4));
      },
    );

    test(
      'evicts least recently used pooled client at maxPoolEntries',
      () async {
        final web = await _Web.start(
          (r) => r.response.write('ok'),
          dns: {
            'a.example.org': [_public],
            'b.example.org': [_public2],
            'c.example.org': [_public3],
          },
          maxPoolEntries: 2,
        );

        await web.get('https://a.example.org/1');
        await web.get('https://b.example.org/1');
        // Touch a so b becomes least recently used.
        await web.get('https://a.example.org/2');
        // Adding c must evict b, keeping a warm.
        await web.get('https://c.example.org/1');
        expect(web.dialed, [
          '93.184.216.34:443',
          '93.184.216.35:443',
          '93.184.216.36:443',
        ]);

        // a is still pooled (no new dial); b was evicted (must re-dial).
        await web.get('https://a.example.org/3');
        expect(web.dialed, hasLength(3));
        await web.get('https://b.example.org/2');
        expect(web.dialed, hasLength(4));
        expect(web.dialed.last, '93.184.216.35:443');
      },
    );

    test('close drops all pooled clients and clears DNS cache', () async {
      final web = await _Web.start((r) => r.response.write('ok'));
      expect((await web.get('https://example.org/1')).text, 'ok');
      expect(web.resolved, hasLength(1));
      expect(web.dialed, hasLength(1));

      web.client.close();

      expect((await web.get('https://example.org/2')).text, 'ok');
      expect(web.resolved, hasLength(2));
      expect(web.dialed, hasLength(2));
    });

    test(
      'benchmark: pooled client cuts resolves, dials, and latency',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((r) async {
          r.response.write('ok');
          await r.response.close();
        });
        addTearDown(() => server.close(force: true));

        const exchanges = 30;
        const simulatedLatency = Duration(milliseconds: 2);

        Future<({int resolves, int dials, Duration elapsed})> run({
          required Duration dnsTtl,
          required int maxPoolEntries,
        }) async {
          var resolves = 0;
          var dials = 0;
          final client = SafeHttpClient(
            dnsTtl: dnsTtl,
            maxPoolEntries: maxPoolEntries,
            resolve: (_) async {
              resolves++;
              await Future<void>.delayed(simulatedLatency);
              return [_public];
            },
            dial: (_, _) async {
              dials++;
              await Future<void>.delayed(simulatedLatency);
              return Socket.startConnect(
                InternetAddress.loopbackIPv4,
                server.port,
              );
            },
          );
          try {
            final watch = Stopwatch()..start();
            for (var i = 0; i < exchanges; i++) {
              final reply = await client.send(
                HttpCall.get(Uri.parse('https://example.org/$i')),
              );
              expect(reply.status, 200);
            }
            watch.stop();
            return (resolves: resolves, dials: dials, elapsed: watch.elapsed);
          } finally {
            client.close();
          }
        }

        final baseline = await run(dnsTtl: Duration.zero, maxPoolEntries: 0);
        final pooled = await run(
          dnsTtl: const Duration(seconds: 60),
          maxPoolEntries: 32,
        );

        expect(baseline.resolves, exchanges);
        expect(baseline.dials, exchanges);
        expect(pooled.resolves, 1);
        expect(pooled.dials, 1);
        expect(pooled.elapsed, lessThan(baseline.elapsed));
      },
    );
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

    test(
      'enforces minimum gap across concurrent callers to the same host',
      () async {
        const gap = Duration(seconds: 1);
        final start = DateTime.utc(2027);
        var now = start;
        final scheduled = <({DateTime wakeAt, Completer<void> done})>[];
        final waits = <Duration>[];
        final dispatches = <DateTime>[];

        final pacer = HostPacer(
          {'api.crossref.org': gap},
          now: () => now,
          sleep: (d) {
            waits.add(d);
            final completer = Completer<void>();
            scheduled.add((wakeAt: now.add(d), done: completer));
            return completer.future;
          },
        );

        Future<void> call(String host) async {
          await pacer.wait(host);
          dispatches.add(now);
        }

        // Launch four concurrent callers to the same paced host plus one to an
        // unpaced host.
        final futures = [
          call('api.crossref.org'),
          call('api.crossref.org'),
          call('api.crossref.org'),
          call('api.crossref.org'),
        ];
        var otherDone = false;
        final other = pacer.wait('example.org').then((_) => otherDone = true);

        // Let the first paced caller and the unpaced caller complete.
        await Future<void>.delayed(Duration.zero);
        expect(otherDone, isTrue);
        await other;
        expect(dispatches, [start]);
        expect(waits, [
          const Duration(seconds: 1),
          const Duration(seconds: 2),
          const Duration(seconds: 3),
        ]);

        // Advance the simulated clock through each scheduled wakeup in order.
        scheduled.sort((a, b) => a.wakeAt.compareTo(b.wakeAt));
        for (final entry in scheduled) {
          now = entry.wakeAt;
          entry.done.complete();
          await Future<void>.delayed(Duration.zero);
        }
        await Future.wait(futures);

        expect(dispatches, hasLength(4));
        for (var i = 1; i < dispatches.length; i++) {
          expect(
            dispatches[i].difference(dispatches[i - 1]),
            greaterThanOrEqualTo(gap),
          );
        }
      },
    );
  });
}

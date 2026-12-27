import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:hashlib/hashlib.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/fake_workers.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  group('headers files', () {
    final site = HeadersFile.parse(repo.text('edge/site_headers'));
    final edition = HeadersFile.parse(repo.text('edge/edition_headers'));

    test('give each address its own headers', () {
      final page = site.expectedFor(Uri.parse('https://readsteadyish.com/'));
      expect(page['content-security-policy'], contains("default-src 'none'"));
      expect(page['content-security-policy'], contains("script-src 'none'"));
      expect(page['content-security-policy'], contains("media-src 'self'"));
      expect(page, isNot(contains('x-robots-tag')));
      expect(
        site.expectedFor(
          Uri.parse('https://preview.readsteadyish.com/about'),
        )['x-robots-tag'],
        'noindex, nofollow',
      );
      expect(
        site.expectedFor(
          Uri.parse('https://readsteadyish.com/fonts/a.woff2'),
        )['cache-control'],
        'public, max-age=2592000',
      );
    });

    test('cover the feed and the clips', () {
      expect(
        edition.expectedFor(
          Uri.parse('https://readsteadyish.com/edition/v1/latest.json'),
        )['cache-control'],
        'public, max-age=300',
      );
      expect(
        edition.expectedFor(
          Uri.parse('https://readsteadyish.com/audio/v1/x.m4a'),
        )['content-type'],
        'audio/mp4',
      );
    });

    test('a missing or changed live header is named', () {
      final url = Uri.parse('https://readsteadyish.com/');
      final good = site.expectedFor(url);
      expect(site.problems(HttpReply(200, headers: good, url: url)), isEmpty);
      final weak = {...good, 'x-frame-options': 'ALLOWALL'}
        ..remove('content-security-policy');
      expect(
        site.problems(HttpReply(200, headers: weak, url: url)),
        unorderedEquals([
          contains('content-security-policy'),
          contains('x-frame-options'),
        ]),
      );
    });

    test('cookies are always a problem', () {
      final url = Uri.parse('https://readsteadyish.com/');
      expect(
        site.problems(
          HttpReply(
            200,
            url: url,
            headers: {...site.expectedFor(url), 'set-cookie': 'a=b'},
          ),
        ),
        [contains('cookie')],
      );
    });
  });

  group('CloudflareDeployer', () {
    late FakeCloud cloud;
    late FakeWorkers workers;
    late CloudflareDeployer deployer;

    setUp(() async {
      cloud = await FakeCloud.start(migrated: false);
      workers = FakeWorkers(cloud);
      deployer = CloudflareDeployer(
        cloud,
        repo.site.cloudflare,
        token: 'cf-secret',
        sleep: (_) async {},
      );
    });

    final files = [
      AssetFile('/index.html', _bytes('<h1>Hi</h1>')),
      AssetFile('/fonts/a.woff2', Uint8List.fromList([0, 1, 2, 255])),
      AssetFile('/copy.html', _bytes('<h1>Hi</h1>')),
    ];

    Future<void> deploy({List<AssetFile>? only}) => deployer.deploy(
      worker: 'steadyish-site',
      files: only ?? files,
      headers: '/*\n  X-Test: yes\n',
      notFound: NotFoundHandling.page,
    );

    test('names each file by the hash Cloudflare expects', () {
      // BLAKE3 over the base64 text plus the extension, first 32 digits.
      final file = AssetFile('/a.html', _bytes('hi'));
      expect(file.hash, hasLength(32));
      expect(
        file.hash,
        blake3
            .string('${base64Encode(utf8.encode('hi'))}html')
            .hex()
            .substring(0, 32),
      );
    });

    test('uploads what is new and serves every file', () async {
      await deploy();
      final live = workers.live['steadyish-site']!;
      expect(live.files.keys, ['/index.html', '/fonts/a.woff2', '/copy.html']);
      expect(live.files['/fonts/a.woff2'], [0, 1, 2, 255]);
      expect(live.metadata, {
        'assets': {
          'jwt': isNotEmpty,
          'config': {
            '_headers': '/*\n  X-Test: yes\n',
            'html_handling': 'auto-trailing-slash',
            'not_found_handling': '404-page',
          },
        },
        'compatibility_date': repo.site.cloudflare.compatibilityDate,
        'observability': {'enabled': false},
      });
    });

    test('sends nothing twice', () async {
      await deploy();
      final before = workers.uploadedParts;
      expect(before, 2, reason: 'two files share their bytes');
      await deploy();
      expect(workers.uploadedParts, before);
      expect(workers.live['steadyish-site']!.files, hasLength(3));
    });

    test('tries again after a hiccup, then gives up', () async {
      workers.failUploads = 2;
      await deploy();
      expect(workers.live, contains('steadyish-site'));
      workers
        ..live.clear()
        ..forget()
        ..failUploads = 99;
      await expectLater(deploy(), throwsA(isA<DeployProblem>()));
      expect(workers.live, isEmpty);
    });

    test('a refused token fails at once and names no secret', () async {
      workers.refuse = true;
      try {
        await deploy();
        fail('expected a problem');
      } on DeployProblem catch (problem) {
        expect('$problem', contains('403'));
        expect('$problem', isNot(contains('cf-secret')));
      }
    });

    test('refuses an empty set of files', () async {
      await expectLater(deploy(only: const []), throwsArgumentError);
    });

    test('uploads multiple buckets concurrently up to cap 3 and handles '
        'out-of-order 202 and 201 completion JWT responses', () async {
      final sixFiles = [
        for (var i = 0; i < 6; i++)
          AssetFile('/page-$i.html', _bytes('<h1>Page $i</h1>')),
      ];
      final firstHash = sixFiles.first.hash;
      var inFlight = 0;
      var maxInFlight = 0;
      final finishedOrder = <String>[];
      final reachedCap = Completer<void>();
      final releaseFirst = Completer<void>();

      final http = _InterceptingHttp(cloud, (call, next) async {
        if (call.url.path.endsWith('/workers/assets/upload')) {
          final hash = readMultipart(call).single.name;
          inFlight++;
          maxInFlight = max(maxInFlight, inFlight);
          if (inFlight == 3 && !reachedCap.isCompleted) {
            reachedCap.complete();
          }
          // Hold bucket 0 until the other 5 buckets finish so it receives 201 + JWT.
          if (hash == firstHash) {
            await releaseFirst.future;
          } else {
            await reachedCap.future;
          }
          try {
            final reply = await next(call);
            finishedOrder.add(hash);
            if (finishedOrder.length == sixFiles.length - 1 &&
                !releaseFirst.isCompleted) {
              releaseFirst.complete();
            }
            return reply;
          } finally {
            inFlight--;
          }
        }
        return next(call);
      });

      final parallelDeployer = CloudflareDeployer(
        http,
        repo.site.cloudflare,
        token: 'cf-secret',
        sleep: (_) async {},
      );

      await parallelDeployer.deploy(
        worker: 'steadyish-site',
        files: sixFiles,
        headers: '/*\n  X-Test: yes\n',
      );

      expect(maxInFlight, 3);
      expect(
        finishedOrder.last,
        firstHash,
        reason: 'bucket 0 finished last and returned the 201 completion JWT',
      );
      expect(workers.live['steadyish-site']!.files, hasLength(6));
    });

    test('retries transient 503 errors per bucket under concurrency', () async {
      final fourFiles = [
        for (var i = 0; i < 4; i++)
          AssetFile('/item-$i.html', _bytes('<h1>Item $i</h1>')),
      ];
      final flakyHash = fourFiles[1].hash;
      var flakyAttempts = 0;

      final http = _InterceptingHttp(cloud, (call, next) async {
        if (call.url.path.endsWith('/workers/assets/upload')) {
          final hash = readMultipart(call).single.name;
          if (hash == flakyHash) {
            flakyAttempts++;
            if (flakyAttempts <= 2) {
              return jsonReply({'success': false}, status: 503);
            }
          }
        }
        return next(call);
      });

      final parallelDeployer = CloudflareDeployer(
        http,
        repo.site.cloudflare,
        token: 'cf-secret',
        sleep: (_) async {},
      );
      await parallelDeployer.deploy(
        worker: 'steadyish-site',
        files: fourFiles,
        headers: '/*\n  X-Test: yes\n',
      );
      expect(flakyAttempts, 3);
      expect(workers.live['steadyish-site']!.files, hasLength(4));
    });

    test(
      'reuses cached base64Text without double-encoding on upload',
      () async {
        final original = Uint8List.fromList(utf8.encode('<h1>Cached</h1>'));
        final file = AssetFile('/cached.html', original);
        final expectedBase64 = base64Encode(original);

        // Access hash first to trigger the single base64Encode(bytes) call.
        expect(file.hash, hasLength(32));
        expect(file.base64Text, expectedBase64);
        expect(identical(file.base64Text, file.base64Text), isTrue);

        // Mutate underlying bytes; upload must still use cached base64Text.
        original.fillRange(0, original.length, 0);
        await deploy(only: [file]);
        expect(
          utf8.decode(workers.live['steadyish-site']!.files['/cached.html']!),
          '<h1>Cached</h1>',
        );
      },
    );
  });
}

final class _InterceptingHttp implements HttpSender {
  _InterceptingHttp(this._inner, this._handler);

  final HttpSender _inner;
  final Future<HttpReply> Function(
    HttpCall call,
    Future<HttpReply> Function(HttpCall) next,
  )
  _handler;

  @override
  Future<HttpReply> send(HttpCall call) => _handler(call, _inner.send);
}

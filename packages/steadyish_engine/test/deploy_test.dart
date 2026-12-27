import 'dart:convert';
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
  });
}

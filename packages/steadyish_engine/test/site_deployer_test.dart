import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/world.dart';

void main() {
  late TestWorld world;
  late Directory folder;

  setUp(() async {
    world = await TestWorld.start();
    folder = Directory.systemTemp.createTempSync('steadyish_site');
    addTearDown(() => folder.deleteSync(recursive: true));
    void write(String path, String text) => File('${folder.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    write('index.html', '<h1>Hello</h1>');
    write('privacy.html', '<h1>Privacy</h1>');
    write('404.html', '<h1>Not here</h1>');
    write('assets/site.0123abcd.css', 'body{}');
    write('.well-known/security.txt', 'Contact: x');
  });

  Future<int> deploy() => world.run(['deploy-site', '--folder', folder.path]);
  String printed() => world.output.join('\n');

  test('uploads the folder and checks both addresses', () async {
    expect(await deploy(), 0, reason: printed());
    final files = world.workers.live['steadyish-site']!.files.keys;
    expect(
      files,
      unorderedEquals([
        '/index.html',
        '/privacy.html',
        '/404.html',
        '/assets/site.0123abcd.css',
        '/.well-known/security.txt',
      ]),
    );
    final seen = world.cloud.calls.map((c) => '${c.url}').toSet();
    expect(
      seen,
      containsAll([
        'https://readsteadyish.com/',
        'https://readsteadyish.com/privacy',
        'https://preview.readsteadyish.com/',
        'https://readsteadyish.com/assets/site.0123abcd.css',
      ]),
    );
    expect(printed(), contains('site_live files=5 pages=3'));
  });

  test('refuses a folder that holds a script or no front page', () async {
    File('${folder.path}/privacy.html')
        .writeAsStringSync('<h1>x</h1><SCRIPT>1</SCRIPT>');
    expect(await deploy(), 1);
    expect(printed(), contains('/privacy.html holds a script'));
    File('${folder.path}/privacy.html').writeAsStringSync('<h1>x</h1>');
    File('${folder.path}/index.html').deleteSync();
    expect(await deploy(), 1);
    expect(world.workers.live, isEmpty);
  });

  /// Serves the deployed files on [host] with [headers] of its own.
  void serveWith(String host, Map<String, String> Function(Uri) headers) =>
      world.cloud.on(host, (call) {
        final files = world.workers.live['steadyish-site']!.files;
        final path = call.url.path == '/' ? '/index' : call.url.path;
        final body = files['$path.html'] ?? files[path];
        return HttpReply(
          body == null ? 404 : 200,
          url: call.url,
          body: body ?? files['/404.html']!,
          headers: headers(call.url),
        );
      });

  Map<String, String> good(Uri url) =>
      HeadersFile.parse(repo.text('edge/site_headers')).expectedFor(url);

  test('a missing header or a cookie fails the run', () async {
    serveWith(
      'readsteadyish.com',
      (url) => {...good(url)}..remove('content-security-policy'),
    );
    expect(await deploy(), 1);
    expect(printed(), contains('should send content-security-policy'));
    serveWith('readsteadyish.com', (url) => {...good(url), 'set-cookie': 'a'});
    expect(await deploy(), 1);
    expect(printed(), contains('sets a cookie'));
  });

  test('the preview address must ask search engines to stay away', () async {
    serveWith(
      'preview.readsteadyish.com',
      (url) => {...good(url)}..remove('x-robots-tag'),
    );
    expect(await deploy(), 1);
    expect(printed(), contains('x-robots-tag'));
  });

  test('read-back retries transient connection errors', () async {
    var calls = 0;
    final url = Uri.parse('https://readsteadyish.com/');
    final body = Uint8List.fromList([1, 2, 3]);
    world.cloud.on('readsteadyish.com', (call) {
      calls++;
      if (calls == 1) {
        throw const HttpProblem(
          HttpProblemKind.connection,
          'readsteadyish.com',
        );
      }
      if (calls == 2) {
        throw const HttpProblem(HttpProblemKind.timeout, 'readsteadyish.com');
      }
      return HttpReply(200, url: call.url, body: body, headers: good(url));
    });
    final check = LiveCheck(world.cloud, sleep: (_) async {});
    await check.expect(
      url,
      body,
      headers: HeadersFile.parse(repo.text('edge/site_headers')),
    );
    expect(calls, 3);
  });

  test('read-back fails after repeated connection errors', () async {
    var calls = 0;
    final url = Uri.parse('https://readsteadyish.com/');
    world.cloud.on('readsteadyish.com', (_) {
      calls++;
      throw const HttpProblem(HttpProblemKind.connection, 'readsteadyish.com');
    });
    final check = LiveCheck(world.cloud, sleep: (_) async {});
    await expectLater(
      check.expect(
        url,
        Uint8List.fromList([1, 2, 3]),
        headers: HeadersFile.parse(repo.text('edge/site_headers')),
      ),
      throwsA(isA<DeployProblem>()),
    );
    expect(calls, 12);
  });

  test('checks all 28 canonical and preview URLs concurrently up to cap 4 and '
      'beats serial latency', () async {
    final fullSite = Directory.systemTemp.createTempSync('steadyish_28');
    addTearDown(() => fullSite.deleteSync(recursive: true));
    void write(String path, String text) => File('${fullSite.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);

    // 9 HTML pages (checked on both canonical and preview = 18 checks)
    write('index.html', '<h1>Home</h1>');
    write('404.html', '<h1>Not found</h1>');
    for (var i = 1; i <= 7; i++) {
      write('page-$i.html', '<h1>Page $i</h1>');
    }
    // 10 static assets (checked on canonical = 10 checks; total = 28)
    for (var i = 1; i <= 10; i++) {
      write('assets/style-$i.css', 'body { opacity: $i; }');
    }

    var inFlight = 0;
    var maxInFlight = 0;
    var getCount = 0;
    final delayingHttp = _InterceptingHttp(world.cloud, (call, next) async {
      if (call.method == 'GET' &&
          (call.url.host == 'readsteadyish.com' ||
              call.url.host == 'preview.readsteadyish.com')) {
        getCount++;
        inFlight++;
        maxInFlight = max(maxInFlight, inFlight);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        try {
          return await next(call);
        } finally {
          inFlight--;
        }
      }
      return next(call);
    });

    final lines = <String>[];
    final deployer = SiteDeployer(
      http: delayingHttp,
      deployer: CloudflareDeployer(
        delayingHttp,
        repo.site.cloudflare,
        token: 'cf-secret',
        sleep: (_) async {},
      ),
      repo: repo,
      log: RunLog(lines.add),
      sleep: (_) async {},
    );

    final watch = Stopwatch()..start();
    await deployer.deploy(fullSite);
    watch.stop();

    expect(getCount, 28);
    expect(maxInFlight, 4);
    // 28 * 30ms = 840ms serially; 4-way parallel finishes ~210ms.
    expect(
      watch.elapsedMilliseconds,
      lessThan(550),
      reason: 'parallel site checks must beat serial 28 * 30ms = 840ms',
    );
    expect(lines, ['site_live files=19 pages=9']);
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

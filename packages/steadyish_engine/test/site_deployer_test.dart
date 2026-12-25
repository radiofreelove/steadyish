import 'dart:io';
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
}

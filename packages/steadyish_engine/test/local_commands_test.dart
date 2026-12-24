import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/small_repo.dart';

/// Commands that need no network and no secrets.
void main() {
  late List<String> output;

  setUp(() => output = []);

  Future<int> run(List<String> args, {RepoFiles? inRepo}) => runEngine(
    args,
    EngineWorld(
      repo: inRepo ?? repo,
      http: _NoNetwork(),
      env: const {},
      out: output.add,
      err: output.add,
      now: () => DateTime.utc(2027, 1, 19),
      sleep: (_) async {},
    ),
  );
  String printed() => output.join('\n');

  group('check-sentence', () {
    test('passes a plain sentence', () async {
      expect(await run(['check-sentence', 'The form took me ten minutes.']), 0);
      expect(printed(), contains('passes'));
    });

    test('names every rule that objects, with its number', () async {
      expect(
        await run([
          'check-sentence',
          'Stay strong, warrior! Trust the universe.',
        ]),
        1,
      );
      expect(printed(), contains(RegExp(r'rule \d\d')));
      expect(output.length, greaterThan(2));
    });

    test('the example shows both kinds and always succeeds', () async {
      expect(await run(['check-sentence', '--example']), 0);
      expect(printed(), contains('passes'));
      expect(printed(), contains(RegExp(r'rule \d\d')));
    });

    test('needs something to check', () async {
      expect(await run(['check-sentence']), 64);
    });
  });

  group('codegen', () {
    late Directory copy;

    setUp(() {
      copy = Directory.systemTemp.createTempSync('steadyish_codegen');
      addTearDown(() => copy.deleteSync(recursive: true));
      for (final path in repo.list('config')) {
        File('${copy.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(repo.text(path));
      }
    });

    test('the committed files are up to date', () async {
      expect(await run(['codegen', '--check']), 0, reason: printed());
    });

    test('--check names what is stale and changes nothing', () async {
      final other = RepoFiles(copy);
      expect(await run(['codegen', '--check'], inRepo: other), 1);
      expect(printed(), contains('Run: dart run steadyish_engine codegen'));
      expect(other.folder('test_vectors').existsSync(), isFalse);
      expect(await run(['codegen'], inRepo: other), 0);
      expect(await run(['codegen', '--check'], inRepo: other), 0);
      expect(
        other.text('ios/Steadyish/Generated/SteadyishContract.swift'),
        repo.text('ios/Steadyish/Generated/SteadyishContract.swift'),
      );
    });

    test('--check also finds a file that codegen no longer writes', () async {
      final other = RepoFiles(copy);
      await run(['codegen'], inRepo: other);
      File('${copy.path}/test_vectors/old.json').writeAsStringSync('{}');
      expect(await run(['codegen', '--check'], inRepo: other), 1);
      expect(printed(), contains('test_vectors/old.json'));
    });
  });

  group('check', () {
    test('prints one line per check and fails when one does', () async {
      final bare = Directory.systemTemp.createTempSync('steadyish_bare');
      addTearDown(() => bare.deleteSync(recursive: true));
      for (final path in [...repo.list('config'), ...repo.list('assets')]) {
        File('${bare.path}/$path')
          ..createSync(recursive: true)
          ..writeAsBytesSync(repo.file(path).readAsBytesSync());
      }
      expect(await run(['check'], inRepo: RepoFiles(bare)), 1);
      for (final name in repoChecks.keys) {
        expect(printed(), contains(name));
      }
      expect(printed(), contains('README.md is missing.'));
    });
  });

  group('wiki-export', () {
    late Directory out;

    setUp(() {
      final parent = Directory.systemTemp.createTempSync('steadyish_wiki');
      addTearDown(() => parent.deleteSync(recursive: true));
      out = Directory('${parent.path}/wiki');
    });

    RepoFiles withPages(Map<String, String> pages) =>
        smallRepo({'docs/a.md': '# A\n', ...pages}, copied: ['config']).repo;

    test('rewrites links so they work on the wiki', () async {
      final source = withPages({
        'wiki/Home.md':
            'See [rules](Rules-explained.md#tone), [docs](../docs/a.md#a), '
            '[folder](../config) and [out](https://example.org/x.md).\n'
            '`[not](FAQ.md)`\n',
        'wiki/_Sidebar.md': '[Home](Home.md)\n',
      });
      expect(
        await run(['wiki-export', '--out', out.path], inRepo: source),
        0,
        reason: printed(),
      );
      const blob = 'https://github.com/radiofreelove/steadyish';
      expect(
        File('${out.path}/Home.md').readAsStringSync(),
        'See [rules](Rules-explained#tone), [docs]($blob/blob/main/docs/a.md#a), '
        '[folder]($blob/tree/main/config) and [out](https://example.org/x.md).\n'
        '`[not](FAQ.md)`\n',
      );
      expect(File('${out.path}/_Sidebar.md').existsSync(), isTrue);
    });

    test(
      'updates a clone of the wiki and removes pages that went away',
      () async {
        File('${out.path}/.git/config')
          ..createSync(recursive: true)
          ..writeAsStringSync('keep');
        File('${out.path}/Old.md').writeAsStringSync('old');
        final source = withPages({'wiki/Home.md': 'Hi.\n'});
        expect(
          await run(['wiki-export', '--out', out.path], inRepo: source),
          0,
        );
        expect(File('${out.path}/Old.md').existsSync(), isFalse);
        expect(File('${out.path}/.git/config').readAsStringSync(), 'keep');
      },
    );

    test('refuses a folder that holds something else', () async {
      File('${out.path}/photo.jpg')
        ..createSync(recursive: true)
        ..writeAsStringSync('mine');
      final source = withPages({'wiki/Home.md': 'Hi.\n'});
      expect(await run(['wiki-export', '--out', out.path], inRepo: source), 64);
      expect(out.listSync(), hasLength(1));
    });

    test('refuses when there are no pages, and needs --out', () async {
      expect(
        await run(['wiki-export', '--out', out.path], inRepo: withPages({})),
        1,
      );
      expect(await run(['wiki-export']), 64);
    });
  });
}

final class _NoNetwork implements HttpSender {
  @override
  Future<HttpReply> send(HttpCall call) => fail('no network in this command');
}

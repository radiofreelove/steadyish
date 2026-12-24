import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';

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
}

final class _NoNetwork implements HttpSender {
  @override
  Future<HttpReply> send(HttpCall call) => fail('no network in this command');
}

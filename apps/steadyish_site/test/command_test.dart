import 'dart:io';

import 'package:steadyish_site/steadyish_site.dart';
import 'package:test/test.dart';

void main() {
  late Directory folder;
  late List<String> output;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('steadyish_site');
    addTearDown(() => folder.deleteSync(recursive: true));
    output = [];
  });

  Future<int> run(List<String> args) =>
      runSiteCommand(args, out: output.add, err: output.add);
  String out(String name) => '${folder.path}/$name';

  test('writes the site, and clears its own older files', () async {
    expect(await run(['--out', out('site')]), 0);
    expect(File(out('site/index.html')).existsSync(), isTrue);
    expect(File(out('site/.well-known/security.txt')).existsSync(), isTrue);
    File(out('site/assets/site.old.css')).writeAsStringSync('old');
    File(out('site/assets/home.old.css')).writeAsStringSync('old');
    expect(await run(['--out', out('site')]), 0);
    expect(File(out('site/assets/site.old.css')).existsSync(), isFalse);
    expect(File(out('site/assets/home.old.css')).existsSync(), isFalse);
    expect(output.last, contains('Wrote 20 files'));
  });

  test('never clears a folder that holds something else', () async {
    File(out('photos/one.jpg'))
      ..createSync(recursive: true)
      ..writeAsStringSync('keep me');
    expect(await run(['--out', out('photos')]), 64);
    expect(output.single, contains('something else'));
    expect(File(out('photos/one.jpg')).readAsStringSync(), 'keep me');
  });

  test('uses the seed until there is an edition', () async {
    expect(await run(['--out', out('site'), '--edition', out('none.json')]), 0);
    expect(output.first, contains('Showing the seed'));
  });

  test('refuses an edition that is not signed', () async {
    File(out('bad.json')).writeAsStringSync('{"format":"steadyish.edition"}');
    expect(await run(['--out', out('site'), '--edition', out('bad.json')]), 1);
    expect(output.single, contains('refused'));
    expect(Directory(out('site')).existsSync(), isFalse);
  });

  test('explains itself', () async {
    expect(await run(['--help']), 0);
    expect(await run(['--nonsense']), 64);
    expect(output.join('\n'), contains('--edition'));
  });
}

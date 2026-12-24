import 'dart:convert';
import 'dart:io';

import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/model_replies.dart';
import 'support/world.dart';

void main() {
  late TestWorld world;
  late Directory folder;

  setUp(() async {
    world = await TestWorld.start();
    folder = Directory.systemTemp.createTempSync('steadyish_draft');
    addTearDown(() => folder.deleteSync(recursive: true));
    File('${folder.path}/evidence.txt').writeAsStringSync(
      'Slow breathing in 40 adults\n\nIn a small trial, 40 adults did it.\n',
    );
    expect(await world.run(['migrate']), 0);
  });

  final good = {
    'title': 'Hallway, bad coffee',
    'subtitle': 'While you wait for the doctor to come out',
    'paragraphs': repo.seed.resets.first.transcript.split('\n\n'),
    'skeptic_note': 'The trial had 40 adults. None of them were caregivers.',
  };

  /// Answers with [replies], one after another, and keeps every question.
  List<String> modelSays(List<Map<String, Object?>> replies) {
    final asked = <String>[];
    world.cloud.on('generativelanguage.googleapis.com', (call) {
      asked.add(utf8.decode(call.body!));
      return geminiText(replies[asked.length - 1]);
    });
    return asked;
  }

  Future<int> draft() => world.run([
    'draft-reset',
    '--moment',
    'Waiting in the hallway',
    '--method',
    'slow counted breathing',
    '--seconds',
    '120',
    '--evidence',
    '${folder.path}/evidence.txt',
    '--out',
    '${folder.path}/drafts',
  ]);

  Map<String, Object?> written() => jsonDecode(
    (Directory('${folder.path}/drafts').listSync().single as File)
        .readAsStringSync(),
  ) as Map<String, Object?>;

  test('writes a draft in the shape of the config file', () async {
    final asked = modelSays([good]);
    expect(await draft(), 0, reason: world.output.join('\n'));
    expect(asked.single, contains('Slow breathing in 40 adults'));
    expect(asked.single, contains('"store":false'));
    expect(written()['title'], good['title']);
    expect(written()['transcript'], good['paragraphs']);
    expect(written()['rules_still_broken'], isEmpty);
  });

  test('sends a draft that breaks a rule back once', () async {
    final asked = modelSays([
      {...good, 'title': 'Stay strong, warrior'},
      good,
    ]);
    expect(await draft(), 0);
    expect(asked, hasLength(2));
    expect(asked.last, contains('toxicHeroWarrior'));
  });

  test('keeps a stubborn draft, and says what is wrong with it', () async {
    final bad = {...good, 'title': 'Stay strong, warrior'};
    modelSays([bad, bad]);
    expect(await draft(), 1);
    expect(written()['rules_still_broken'], isNotEmpty);
  });

  test('never prints the words, only where they are', () async {
    modelSays([good]);
    await draft();
    final printed = world.output.join('\n');
    expect(printed, contains('drafts/'));
    expect(printed, isNot(contains('Hallway, bad coffee')));
  });

  test('refuses to run in a public build', () async {
    final asked = modelSays([good]);
    world.env['GITHUB_ACTIONS'] = 'true';
    expect(await draft(), exitUsage);
    expect(asked, isEmpty);
  });
}

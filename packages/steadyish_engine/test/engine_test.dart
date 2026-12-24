import 'dart:convert';
import 'dart:io';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/fake_edition.dart';
import 'support/model_replies.dart';
import 'support/newsroom.dart';
import 'support/openssl.dart';
import 'support/world.dart';

/// Whole commands, start to end, over an internet that lives in memory.
void main() {
  late TestWorld world;

  setUp(() async {
    world = await TestWorld.start();
    world.voiceWorks();
    expect(await world.run(['migrate']), 0);
  });

  String printed() => world.output.join('\n');
  Future<List<Map<String, Object?>>> runs() => world.cloud.sql(
    'SELECT * FROM pipeline_runs ORDER BY started_at, run_id',
  );
  Future<int> spent() async =>
      (await world.cloud.sql(
            'SELECT COALESCE(SUM(cost_micro_usd), 0) AS n FROM ai_spend_ledger',
          )).single['n']!
          as int;

  test('migrating twice does no harm', () async {
    expect(await world.run(['migrate']), 0);
    final rows = await world.cloud.sql('SELECT COUNT(*) AS n FROM lifelines');
    expect(rows.single['n'], 24);
  });

  group('the drop run', () {
    test('goes from a feed to a signed edition that readers get', () async {
      world.env['AUTOPUBLISH_ENABLED'] = 'true';
      expect(await world.run(['run', '--live']), 0);
      final card = (await world.edition())!.weeklyDrop.single;
      expect(card.headline, goodDraft()['headline']);
      expect(card.primarySource.url, 'https://doi.org/10.1002/pon.501');
      final row = (await runs()).single;
      expect((row['job_type'], row['status']), ('drop', 'succeeded'));
      expect(row['gemini_micro_usd'], await spent());
      expect(row['gemini_micro_usd'], greaterThan(0));
      expect(row['workers_ai_neurons'], greaterThan(0));
      expect(jsonDecode(row['counts_json']! as String), {
        'found': 1,
        'queued': 1,
        'rejected': 0,
        'sources_down': 0,
        'purged': 0,
        'triaged': 1,
        'kept': 1,
        'drafted': 1,
        'held': 0,
        'finished': 1,
      });
      final file = world
          .workers
          .live['steadyish-edition']!
          .files['/edition/v1/latest.json']!;
      expect(
        opensslVerifies(file, (await testKeyring()).keys['2027-01']!),
        isTrue,
      );
    });

    test('will not publish by itself until the switch is on', () async {
      expect(await world.run(['run', '--live']), 64);
      expect(printed(), contains('AUTOPUBLISH_ENABLED'));
      expect(await runs(), isEmpty);
      expect(world.workers.live, isEmpty);
    });

    test('a trial run saves cards and publishes nothing', () async {
      expect(await world.run(['run', '--shadow']), 0);
      expect(world.workers.live, isEmpty);
      final rows = await world.cloud.sql('SELECT status FROM published_items');
      expect(rows.single['status'], 'shadow');
    });

    test('intake alone costs nothing', () async {
      expect(await world.run(['run', '--intake-only']), 0);
      expect(await spent(), 0);
      expect(world.cloud.to('generativelanguage.googleapis.com'), isEmpty);
    });

    test('needs exactly one mode', () async {
      expect(await world.run(['run']), 64);
      expect(await world.run(['run', '--live', '--shadow']), 64);
    });

    for (final (cap, amount, day) in [
      ('sixty cent day', 595000, '2027-01-19'),
      ('ten dollar month', 9995000, '2027-01-02'),
    ]) {
      test('the $cap cap ends the writing, not the edition', () async {
        world.env['AUTOPUBLISH_ENABLED'] = 'true';
        await _fillLedger(world, amount, day: day);
        expect(await world.run(['run', '--live']), 0);
        expect((await runs()).last['status'], 'stopped_budget');
        expect((await world.edition())!.weeklyDrop, isEmpty);
        expect(world.cloud.to('generativelanguage.googleapis.com'), isEmpty);
      });
    }

    test(
      'a model that keeps failing turns the run red, not the guide',
      () async {
        world.env['AUTOPUBLISH_ENABLED'] = 'true';
        world.newsroom.studies = {
          for (var i = 501; i < 504; i++) i: 'Trial $i for cancer caregivers',
        };
        world.cloud.on(
          'generativelanguage.googleapis.com',
          (_) => HttpReply(403),
        );
        expect(await world.run(['run', '--live']), 1);
        expect(await world.edition(), isNotNull);
        final row = (await runs()).single;
        expect(row['status'], 'failed');
        expect(row['error_summary'], endsWith('triage failed: status 403'));
      },
    );

    test('no database means no calls and a failed run', () async {
      world.cloud.databaseDown = true;
      world.env['AUTOPUBLISH_ENABLED'] = 'true';
      expect(await world.run(['run', '--live']), 1);
      expect(world.cloud.to('generativelanguage.googleapis.com'), isEmpty);
      expect(world.workers.live, isEmpty);
      expect(printed(), contains('D1 is not available'));
    });

    test('a failed deployment leaves the last edition up', () async {
      world.env['AUTOPUBLISH_ENABLED'] = 'true';
      expect(await world.run(['publish-edition']), 0);
      final before = (await world.edition())!.publishedAt;
      world.now = world.now.add(const Duration(days: 3));
      world.workers.refuse = true;
      expect(await world.run(['run', '--live']), 1);
      expect((await world.edition())!.publishedAt, before);
      final row = (await runs()).last;
      expect(row['status'], 'failed');
      expect(row['error_summary'], startsWith('Deploy stopped at'));
    });
  });

  group('the Monday sweep', () {
    test('updates statuses and publishes them once the switch is on', () async {
      world.programPage('kesem', 'Applications are closed for this year.');
      expect(await world.run(['sweep']), 0);
      expect(world.workers.live, isEmpty, reason: 'the switch is off');
      world.env['AUTOPUBLISH_ENABLED'] = 'true';
      expect(await world.run(['sweep']), 0);
      final kesem = (await world.edition())!.lifelines.singleWhere(
        (l) => l.id == 'kesem',
      );
      expect(kesem.liveStatus, LiveStatus.paused);
      expect(await spent(), 0);
    });
  });

  group('override', () {
    test('retires anything by id', () async {
      expect(
        await world.run([
          'override', '--action', 'retire', '--id', 'kesem', //
          '--note', 'They merged with another group.',
        ]),
        0,
      );
      final edition = (await world.edition())!;
      expect(edition.lifelines.any((l) => l.id == 'kesem'), isFalse);
      expect(edition.retiredIds, ['kesem']);
      final row = (await runs()).single;
      expect(row['job_type'], 'override');
      expect(row['error_summary'], 'They merged with another group.');
    });

    test('closes a grant in one step', () async {
      expect(
        await world.run([
          'override', '--action', 'status', '--id', 'dollar-for', //
          '--note', 'Paused per org site',
        ]),
        0,
      );
      final program = (await world.edition())!.lifelines.singleWhere(
        (l) => l.id == 'dollar-for',
      );
      expect(program.liveStatus, LiveStatus.paused);
      expect(program.statusNote, 'Paused per org site');
      expect(program.lastCheckedAt, world.now);
    });

    test('puts a card from a trial run on show', () async {
      await world.run(['run', '--shadow']);
      final id =
          (await world.cloud.sql('SELECT item_id FROM published_items'))
                  .single['item_id']!
              as String;
      expect(
        await world.run([
          'override', '--action', 'status', '--id', id, //
          '--status', 'active', '--note', 'Read it twice, it holds up.',
        ]),
        0,
      );
      expect((await world.edition())!.weeklyDrop.single.id, id);
      world.now = world.now.add(const Duration(minutes: 1));
      expect(
        await world.run([
          'override', '--action', 'correct', '--id', id, //
          '--note', 'We first said two trials. It was one.',
        ]),
        0,
      );
      expect(
        (await world.edition())!.weeklyDrop.single.skepticNote,
        'We first said two trials. It was one.',
      );
    });

    test('refuses unknown ids and words that break the house rules', () async {
      for (final args in [
        ['--action', 'status', '--id', 'no-such-thing', '--note', 'x'],
        ['--action', 'status', '--id', 'kesem', '--note', 'Stay strong!'],
        ['--action', 'correct', '--id', 'kesem', '--note', 'Not a card.'],
        ['--action', 'retire', '--id', 'kesem'],
        ['--action', 'explode', '--id', 'kesem', '--note', 'x'],
      ]) {
        expect(await world.run(['override', ...args]), 64, reason: '$args');
      }
      expect(await runs(), isEmpty, reason: 'stopped before any work');
      for (final args in [
        ['--action', 'retire', '--id', 'no-such-thing', '--note', 'x'],
        ['--action', 'correct', '--id', 'drop-000000000000', '--note', 'Hm.'],
      ]) {
        expect(await world.run(['override', ...args]), 1, reason: '$args');
      }
      expect(world.workers.live, isEmpty);
    });
  });

  group('money', () {
    test('the report adds up and can open an issue', () async {
      await _fillLedger(world, 8100000);
      expect(await world.run(['spend-report', '--check-thresholds']), 0);
      expect(printed(), contains(r'$8.10 of $10.00'));
      expect(world.github.titled('spend-warning'), [
        r'Spending passed $8.00 in 2027-01',
      ]);
      expect(world.github.titled('spend-halted'), isEmpty);
      await _fillLedger(world, 1850000);
      expect(await world.run(['spend-report', '--check-thresholds']), 0);
      expect(world.github.titled('spend-halted'), [
        r'Paid calls stopped near the $10.00 cap in 2027-01',
      ]);
    });

    test('an older month can be read', () async {
      expect(await world.run(['spend-report', '--month', '2026-12']), 0);
      expect(printed(), contains('Spending in 2026-12'));
      expect(await world.run(['spend-report', '--month', 'December']), 64);
    });
  });

  group('smoke', () {
    test('tries every service once, for about a cent', () async {
      world.voiceWorks(seconds: 3);
      expect(await world.run(['smoke']), 0);
      for (final step in [
        'database',
        'signing_key',
        'text_model',
        'voice_model',
        'audit_quotes',
        'audit_skeptic_safety',
      ]) {
        expect(printed(), contains('smoke step=$step ok=true'));
      }
      expect(await spent(), lessThan(10000));
    });

    test('says what to change when Workers AI is locked', () async {
      world.cloud
        ..onModel('llama', (_) => jsonReply({}, status: 403))
        ..onModel('mistral', (_) => jsonReply({}, status: 403))
        ..onModel('gpt-oss', (_) => jsonReply({}, status: 403));
      expect(await world.run(['smoke']), 1);
      expect(printed(), contains('Workers AI: Edit'));
      expect(printed(), contains('smoke step=text_model ok=true'));
    });
  });

  group('fetch-edition', () {
    test('saves the live edition after checking it', () async {
      final dir = Directory.systemTemp.createTempSync('steadyish_fetch');
      addTearDown(() => dir.deleteSync(recursive: true));
      final out = '${dir.path}/latest.json';
      expect(await world.run(['fetch-edition', '--out', out]), 0);
      expect(File(out).existsSync(), isFalse, reason: 'nothing is live yet');
      await world.run(['publish-edition']);
      expect(await world.run(['fetch-edition', '--out', out]), 0);
      expect(File(out).existsSync(), isTrue);
      world.cloud.on('readsteadyish.com', (_) => textReply('{}'));
      File(out).deleteSync();
      expect(await world.run(['fetch-edition', '--out', out]), 1);
      expect(File(out).existsSync(), isFalse);
    });
  });

  test('a missing key is named, never shown', () async {
    world.env.remove('GEMINI_API_KEY');
    expect(await world.run(['run', '--shadow']), 64);
    expect(printed(), contains('GEMINI_API_KEY is not set'));
  });

  test('a setting that fails halfway through a job is named too', () async {
    world.env.remove('EDITION_SIGNING_KEY');
    expect(await world.run(['publish-edition']), isNot(0));
    expect(printed(), contains('EDITION_SIGNING_KEY is not set'));
    expect(printed(), isNot(contains('Unexpected')));
  });

  test('nothing private ever reaches the log', () async {
    world.env['AUTOPUBLISH_ENABLED'] = 'true';
    world.newsroom
      ..studies = {
        for (var i = 501; i < 505; i++) i: 'Trial $i for cancer caregivers',
      }
      ..safety = safetyReply(issues: ['reads like a pep talk']);
    await world.run(['run', '--intake-only']);
    await world.run(['run', '--shadow']);
    world.newsroom.safety = safetyReply();
    await world.run(['run', '--live']);
    world.programPage('kesem', 'A very quotable line. Fund is closed.');
    await world.run(['sweep']);
    world.workers.refuse = true;
    await world.run(['publish-edition']);
    world.cloud.databaseDown = true;
    await world.run(['run', '--live']);
    await world.run(['spend-report']);
    expect(world.output, hasLength(greaterThan(20)));
    for (final leak in [
      ...testSecrets.values,
      base64Encode(testSeed),
      'secret',
      'PRIVATE KEY',
      secretSentence,
      'for cancer caregivers',
      'pep talk',
      'quotable',
      goodDraft()['headline']! as String,
      goodDraft()['skeptic_note']! as String,
    ]) {
      expect(printed(), isNot(contains(leak)), reason: 'leaked "$leak"');
    }
  });
}

/// Adds spending to today's ledger.
Future<void> _fillLedger(
  TestWorld world,
  int microUsd, {
  String day = '2027-01-19',
}) => world.cloud.sql(
  'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, stage, '
  'model_id, store_flag, input_tokens, output_tokens, thought_tokens, '
  "cost_micro_usd, status, created_at) VALUES ('2027-01', '$day', "
  "'earlier', 'google_gemini', 'draft_drop', 'gemini-helium', 0, 0, 0, 0, "
  "$microUsd, 'ok', '2027-01-19T01:00:00Z')",
);

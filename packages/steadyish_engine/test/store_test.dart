import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';

final _site = repo.site;
final _noon = DateTime.utc(2027, 1, 19, 12);

void main() {
  late FakeCloud cloud;
  late StateStore store;

  setUp(() async {
    cloud = await FakeCloud.start();
    store = StateStore(
      D1Client(cloud, _site.cloudflare, token: 'cf-token'),
      now: () => _noon,
    );
  });

  group('D1Client', () {
    test('asks the right database and sends the token in a header', () async {
      await store.neuronsToday();
      final call = cloud.calls.single;
      expect(
        '${call.url}',
        'https://api.cloudflare.com/client/v4/accounts/'
            '92589f29386406d94475e596ed8c09b8/d1/database/'
            'fc261345-08e9-4b28-996d-ee11d4a0d070/query',
      );
      expect(call.headers['authorization'], 'Bearer cf-token');
    });

    test('any failure becomes D1Unavailable without details', () async {
      cloud.databaseDown = true;
      await expectLater(store.neuronsToday(), throwsA(isA<D1Unavailable>()));
      cloud
        ..databaseDown = false
        ..routes.add(
          (_) => throw const HttpProblem(HttpProblemKind.timeout, 'x'),
        );
      await expectLater(store.neuronsToday(), throwsA(isA<D1Unavailable>()));
    });

    test('the migration runs twice without harm', () async {
      final fresh = await FakeCloud.start();
      final tables = await fresh.sql(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' ORDER BY name",
      );
      expect(tables.map((t) => t['name']), [
        'ai_spend_ledger',
        'audio_assets',
        'candidates',
        'editions',
        'lifelines',
        'neuron_ledger',
        'pipeline_runs',
        'published_items',
        'seen_urls',
      ]);
    });
  });

  group('spend ledger', () {
    Future<int?> reserve(int cost, {int day = 600000, int month = 10000000}) =>
        store.reserveSpend(
          runId: 'run-1',
          stage: 'draft_drop',
          modelId: 'gemini-helium',
          worstCaseMicroUsd: cost,
          dayCapMicroUsd: day,
          monthCapMicroUsd: month,
        );

    test('counts a reservation at once', () async {
      expect(await reserve(40000), isNotNull);
      final totals = await store.spendTotals();
      expect((totals.today, totals.month), (40000, 40000));
    });

    test('the database itself refuses to pass a cap', () async {
      expect(await reserve(400000), isNotNull);
      expect(await reserve(200001), isNull, reason: 'day');
      expect(await reserve(200000), isNotNull, reason: 'exactly the cap');
      expect(await reserve(1, month: 600000, day: 9999999), isNull);
      expect((await store.spendTotals()).today, 600000);
    });

    test('another day starts at zero, and the month carries on', () async {
      await reserve(500000);
      final tomorrow = StateStore(
        D1Client(cloud, _site.cloudflare, token: 't'),
        now: () => _noon.add(const Duration(days: 1)),
      );
      final totals = await tomorrow.spendTotals();
      expect((totals.today, totals.month), (0, 500000));
    });

    test('settling replaces the worst case with the real cost', () async {
      final id = await reserve(40000);
      await store.settleSpend(
        id!,
        inputTokens: 1000,
        outputTokens: 500,
        thoughtTokens: 200,
        costMicroUsd: 6750,
        status: 'settled',
      );
      expect((await store.spendTotals()).today, 6750);
      final row = (await cloud.sql('SELECT * FROM ai_spend_ledger')).single;
      expect(row['store_flag'], 0);
      expect(row['provider'], 'google_gemini');
      expect(row['cost_micro_usd'], 6750);
      expect(row['thought_tokens'], 200);
    });

    test('counts calls per stage and clips per run', () async {
      await reserve(10);
      await reserve(10);
      final refused = await reserve(10);
      await store.settleSpend(refused!, costMicroUsd: 0, status: 'refused');
      expect(await store.callsToday('draft_drop'), 2);
      expect(await store.callsInRun('run-1', 'draft_drop'), 2);
      expect(await store.callsInRun('run-2', 'draft_drop'), 0);
    });

    test('reports a month by day, model and stage', () async {
      await reserve(40000);
      await reserve(1000);
      final report = await store.spendByStage('2027-01');
      expect(report.single.costMicroUsd, 41000);
      expect(report.single.calls, 2);
      expect(await store.spendByStage('2026-12'), isEmpty);
    });
  });

  group('neuron ledger', () {
    test('reserves under the soft stop and settles', () async {
      Future<int?> reserve(int neurons) => store.reserveNeurons(
        runId: 'run-1',
        stage: 'audit_quotes',
        modelId: '@cf/meta/x',
        worstCase: neurons,
        dayCap: 8000,
      );
      final id = await reserve(7000);
      expect(await reserve(1001), isNull);
      expect(await reserve(1000), isNotNull);
      await store.settleNeurons(
        id!,
        inputTokens: 10,
        outputTokens: 5,
        neurons: 300,
      );
      expect(await store.neuronsToday(), 1300);
    });
  });

  group('lifelines', () {
    Future<void> seed() =>
        store.seedLifelines(repo.seed.lifelines, repo.watchPlans);

    test('seeding keeps what the live check learned', () async {
      await seed();
      expect(await store.lifelineStates(), hasLength(24));
      await store.saveLifelineState(
        'dollar-for',
        LifelineState(
          status: LiveStatus.open,
          note: 'Their form is up.',
          failures: 0,
          lastCheckedAt: _noon,
        ),
      );
      await seed();
      final state = (await store.lifelineStates())['dollar-for']!;
      expect(
        (state.status, state.note),
        (LiveStatus.open, 'Their form is up.'),
      );
    });

    test('a new link in the config starts the check over', () async {
      await seed();
      await cloud.sql(
        "UPDATE lifelines SET url = 'https://old.example.org/', "
        "live_status = 'open', consecutive_fetch_failures = 2 "
        "WHERE id = 'dollar-for'",
      );
      await seed();
      final state = (await store.lifelineStates())['dollar-for']!;
      expect((state.status, state.failures), (LiveStatus.verifyOnSite, 0));
    });
  });

  group('intake', () {
    CandidateRecord candidate(String key, {String tier = 'abstract_only'}) =>
        CandidateRecord(
          key: key,
          sourceId: 'pubmed',
          url: 'https://pubmed.ncbi.nlm.nih.gov/$key/',
          title: 'Sleep in caregivers',
          publishedOn: '2027-01-10',
          sourceText: 'An abstract.',
          licenseTier: tier,
          status: CandidateStatus.pending,
        );

    test('remembers links and studies', () async {
      await store.markSeen(
        url: 'https://pubmed.ncbi.nlm.nih.gov/1',
        sourceId: 'pubmed',
        status: 'rejected',
        reason: 'freshnessStale',
      );
      await store.saveCandidate(candidate('1'));
      expect(await store.seenUrls(), {'https://pubmed.ncbi.nlm.nih.gov/1'});
      expect(await store.studyKeys(), {'1'});
      expect((await store.candidates(CandidateStatus.pending)).single.key, '1');
    });

    test('a decision moves a candidate on', () async {
      await store.saveCandidate(candidate('1'));
      await store.decide('1', CandidateStatus.quarantined);
      expect(await store.candidates(CandidateStatus.pending), isEmpty);
      expect(await store.candidates(CandidateStatus.quarantined), hasLength(1));
    });

    test('purges borrowed text after 14 days and keeps public text', () async {
      await store.saveCandidate(candidate('old'));
      await store.saveCandidate(candidate('public', tier: 'public_domain'));
      final later = StateStore(
        D1Client(cloud, _site.cloudflare, token: 't'),
        now: () => _noon.add(const Duration(days: 14, minutes: 1)),
      );
      await later.saveCandidate(candidate('new'));
      expect(await later.purgeSourceText(), 1);
      final rows = await cloud.sql(
        'SELECT cluster_key, source_text FROM candidates ORDER BY cluster_key',
      );
      expect(
        {for (final r in rows) r['cluster_key']: r['source_text']},
        {'new': 'An abstract.', 'old': null, 'public': 'An abstract.'},
      );
    });
  });

  group('published items', () {
    test(
      'shows recent cards newest first and lists what was retired',
      () async {
        Future<void> save(String id, String date) => store.saveItem(
          id: id,
          kind: 'weekly_drop',
          editionDate: date,
          item: {'id': id},
          audit: const {'prompts': <String, String>{}},
        );
        await save('old', '2027-01-11');
        await save('one', '2027-01-15');
        await save('two', '2027-01-19');
        await save('gone', '2027-01-19');
        await store.retire('gone', kind: 'weekly_drop');
        await store.retire('dollar-for', kind: 'lifeline');
        final since = await store.activeItems(
          'weekly_drop',
          since: '2027-01-12',
        );
        expect(since.map((i) => i['id']), ['two', 'one']);
        expect(await store.retiredIds(), ['dollar-for', 'gone']);
      },
    );
  });

  group('audio assets', () {
    test('a new recording replaces the old one and counts up', () async {
      AudioRecord clip(String sha) => AudioRecord(
        resetId: 'sunday-dread',
        sha256: sha * 64,
        bytes: 900000,
        durationSeconds: 100,
        voiceId: 'steadyish-dry-warm-v1',
        transcriptSha256: 'c' * 64,
      );
      await store.saveAudio(clip('a'));
      await store.saveAudio(clip('b'));
      final row = (await cloud.sql('SELECT * FROM audio_assets')).single;
      expect(row['version'], 2);
      expect(row['filename'], 'sunday-dread.bbbbbbbbbbbb.m4a');
      expect((await store.audio())['sunday-dread']!.sha256, 'b' * 64);
    });
  });

  group('editions and runs', () {
    test('remembers the newest edition', () async {
      expect(await store.lastPublishedAt(), isNull);
      await store.saveEdition(
        editionDate: '2027-01-19',
        publishedAt: _noon,
        keyId: '2027-01',
        payloadSha256: 'a' * 64,
        envelope: '{}',
      );
      expect(await store.lastPublishedAt(), _noon);
    });

    test('records how a run ended', () async {
      await store.startRun('run-1', 'drop');
      await store.finishRun(
        'run-1',
        status: 'stopped_budget',
        counts: {'drafted': 1},
        problem: 'month cap',
      );
      final row = (await cloud.sql('SELECT * FROM pipeline_runs')).single;
      expect(row['status'], 'stopped_budget');
      expect(row['counts_json'], '{"drafted":1}');
      expect(row['error_summary'], 'month cap');
      expect(row['finished_at'], '2027-01-19T12:00:00Z');
    });

    test('a run adds up what it spent', () async {
      await store.startRun('run-1', 'drop');
      await store.reserveSpend(
        runId: 'run-1',
        stage: 'triage',
        modelId: 'gemini-helium',
        worstCaseMicroUsd: 1234,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
      );
      await store.finishRun('run-1', status: 'succeeded', counts: const {});
      final row = (await cloud.sql('SELECT * FROM pipeline_runs')).single;
      expect(row['gemini_micro_usd'], 1234);
    });
  });
}

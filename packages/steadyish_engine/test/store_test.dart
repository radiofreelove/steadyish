import 'dart:convert';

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
      final d1 = D1Client(fresh, _site.cloudflare, token: 'cf-token');
      for (final path in repo.list('migrations', suffix: '.sql')) {
        await d1.migrate(repo.text(path));
      }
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
      final indexes = await fresh.sql(
        "SELECT name FROM sqlite_master WHERE type = 'index' "
        "AND name NOT LIKE 'sqlite_%' ORDER BY name",
      );
      expect(indexes.map((i) => i['name']), [
        'idx_candidates_purge_due',
        'idx_candidates_status',
        'idx_editions_published_at',
        'idx_neuron_day',
        'idx_neuron_run',
        'idx_published_items_active',
        'idx_published_items_retired',
        'idx_seen_urls_first_seen',
        'idx_spend_day',
        'idx_spend_month',
        'idx_spend_run_stage',
      ]);
    });

    test(
      'batchQuery returns per-statement rows and handles empty batch',
      () async {
        final d1 = D1Client(cloud, _site.cloudflare, token: 'cf-token');
        expect(await d1.batchQuery(const []), isEmpty);
        expect(cloud.calls, isEmpty);

        final rows = await d1.batchQuery([
          ('SELECT CAST(? AS INTEGER) AS a', ['1']),
          ('SELECT CAST(? AS INTEGER) AS b', ['2']),
        ]);
        expect(rows, hasLength(2));
        expect(rows[0].single['a'], 1);
        expect(rows[1].single['b'], 2);
        expect(cloud.calls, hasLength(1));
      },
    );
  });

  group('spend ledger', () {
    Future<int?> reserve(
      int cost, {
      int day = 600000,
      int month = 10000000,
    }) async => (await store.checkAndReserveSpend(
      runId: 'run-1',
      stage: 'draft_drop',
      modelId: 'gemini-helium',
      worstCaseMicroUsd: cost,
      dayCapMicroUsd: day,
      monthCapMicroUsd: month,
      dailyCallCap: 100,
    )).id;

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

    test('a call at midnight UTC snapshots the clock once', () async {
      final ticks = [
        DateTime.utc(2026, 12, 31, 23, 59, 59, 999),
        DateTime.utc(2027, 1, 1, 0, 0, 0, 1),
        DateTime.utc(2027, 1, 1, 0, 0, 0, 2),
        DateTime.utc(2027, 1, 1, 0, 0, 0, 3),
        DateTime.utc(2027, 1, 1, 0, 0, 0, 4),
      ];
      var i = 0;
      final ticking = StateStore(
        D1Client(cloud, _site.cloudflare, token: 't'),
        now: () => ticks[i < ticks.length ? i++ : ticks.length - 1],
      );
      final id = (await ticking.checkAndReserveSpend(
        runId: 'midnight',
        stage: 'draft_drop',
        modelId: 'gemini-helium',
        worstCaseMicroUsd: 1000,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
        dailyCallCap: 100,
      )).id;
      expect(id, isNotNull);
      final row = (await cloud.sql(
        "SELECT utc_month, utc_day FROM ai_spend_ledger WHERE run_id = 'midnight'",
      )).single;
      expect(row['utc_month'], '2026-12');
      expect(row['utc_day'], '2026-12-31');

      final totalsTicks = [
        DateTime.utc(2026, 12, 31, 23, 59, 59, 999),
        DateTime.utc(2027, 1, 1, 0, 0, 0, 1),
      ];
      var j = 0;
      final totalsStore = StateStore(
        D1Client(cloud, _site.cloudflare, token: 't'),
        now: () => totalsTicks[j < totalsTicks.length ? j++ : 1],
      );
      final totals = await totalsStore.spendTotals();
      expect((totals.today, totals.month), (1000, 1000));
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
      final sameRun = await store.checkAndReserveSpend(
        runId: 'run-1',
        stage: 'draft_drop',
        modelId: 'gemini-helium',
        worstCaseMicroUsd: 10,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
        dailyCallCap: 2,
      );
      expect(sameRun.id, isNull);
      expect((sameRun.callsToday, sameRun.clipsInRun), (2, 2));
      final otherRun = await store.checkAndReserveSpend(
        runId: 'run-2',
        stage: 'draft_drop',
        modelId: 'gemini-helium',
        worstCaseMicroUsd: 10,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
        dailyCallCap: 2,
      );
      expect(otherRun.id, isNull);
      expect((otherRun.callsToday, otherRun.clipsInRun), (2, 0));
    });

    test('reports a month by day, model and stage', () async {
      await reserve(40000);
      await reserve(1000);
      final report = await store.spendByStage('2027-01');
      expect(report.single.costMicroUsd, 41000);
      expect(report.single.calls, 2);
      expect(await store.spendByStage('2026-12'), isEmpty);
    });

    test('checkAndReserveSpend snapshots clock once across midnight and '
        'counts clipsInRun across month boundary', () async {
      final decStore = StateStore(
        D1Client(cloud, _site.cloudflare, token: 't'),
        now: () => DateTime.utc(2026, 12, 31, 23, 59, 59),
      );
      final first = await decStore.checkAndReserveSpend(
        runId: 'cross-month',
        stage: 'tts_render',
        modelId: 'gemini-3.8-flash-tts',
        worstCaseMicroUsd: 50000,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
        dailyCallCap: 10,
        maxClipsInRun: 3,
      );
      expect(first.id, isNotNull);
      expect(
        (first.today, first.month, first.callsToday, first.clipsInRun),
        (0, 0, 0, 0),
      );

      final refused = await decStore.checkAndReserveSpend(
        runId: 'cross-month',
        stage: 'tts_render',
        modelId: 'gemini-3.8-flash-tts',
        worstCaseMicroUsd: 50000,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
        dailyCallCap: 10,
        maxClipsInRun: 3,
      );
      await decStore.settleSpend(
        refused.id!,
        costMicroUsd: 0,
        status: 'refused',
      );

      // Now in January: previous month spend must not count in January's
      // month total, but the Dec clip in the same run must count in clipsInRun.
      final ticks = [
        DateTime.utc(2027, 1, 1, 0, 0, 1),
        DateTime.utc(2027, 1, 2, 0, 0, 1),
      ];
      var idx = 0;
      final janStore = StateStore(
        D1Client(cloud, _site.cloudflare, token: 't'),
        now: () => ticks[idx < ticks.length ? idx++ : ticks.length - 1],
      );
      final second = await janStore.checkAndReserveSpend(
        runId: 'cross-month',
        stage: 'tts_render',
        modelId: 'gemini-3.8-flash-tts',
        worstCaseMicroUsd: 50000,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
        dailyCallCap: 10,
        maxClipsInRun: 3,
      );
      expect(second.id, isNotNull);
      expect(
        (second.today, second.month, second.callsToday, second.clipsInRun),
        (0, 0, 0, 1),
      );
      expect(idx, 1, reason: 'clock snapshotted once');

      // Refuses when maxClipsInRun is reached.
      final blocked = await janStore.checkAndReserveSpend(
        runId: 'cross-month',
        stage: 'tts_render',
        modelId: 'gemini-3.8-flash-tts',
        worstCaseMicroUsd: 50000,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
        dailyCallCap: 10,
        maxClipsInRun: 2,
      );
      expect(blocked.id, isNull);
      expect(blocked.clipsInRun, 2);
    });
  });

  group('neuron ledger', () {
    test('reserves under the soft stop and settles', () async {
      Future<int?> reserve(int neurons) async =>
          (await store.checkAndReserveNeurons(
            runId: 'run-1',
            stage: 'audit_quotes',
            modelId: '@cf/meta/x',
            worstCase: neurons,
            dayCap: 8000,
            dailyCallCap: 100,
          )).id;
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

    test('checkAndReserveNeurons enforces soft stop and daily call cap in one batch', () async {
      final first = await store.checkAndReserveNeurons(
        runId: 'run-1',
        stage: 'audit_quotes',
        modelId: '@cf/meta/x',
        worstCase: 3000,
        dayCap: 8000,
        dailyCallCap: 2,
      );
      expect(first.id, isNotNull);
      expect((first.usedToday, first.auditsToday), (0, 0));

      // Different stage contributes to usedToday but not audit_quotes auditsToday.
      final other = await store.checkAndReserveNeurons(
        runId: 'run-1',
        stage: 'audit_skeptic_safety',
        modelId: '@cf/meta/y',
        worstCase: 4000,
        dayCap: 8000,
        dailyCallCap: 2,
      );
      expect(other.id, isNotNull);
      expect((other.usedToday, other.auditsToday), (3000, 0));

      // Over neuron cap: rejected with no insert.
      final overNeurons = await store.checkAndReserveNeurons(
        runId: 'run-1',
        stage: 'audit_quotes',
        modelId: '@cf/meta/x',
        worstCase: 1001,
        dayCap: 8000,
        dailyCallCap: 2,
      );
      expect(overNeurons.id, isNull);
      expect((overNeurons.usedToday, overNeurons.auditsToday), (7000, 1));

      // Over dailyCallCap: rejected with no insert.
      final overCalls = await store.checkAndReserveNeurons(
        runId: 'run-1',
        stage: 'audit_quotes',
        modelId: '@cf/meta/x',
        worstCase: 100,
        dayCap: 8000,
        dailyCallCap: 1,
      );
      expect(overCalls.id, isNull);
      expect((overCalls.usedToday, overCalls.auditsToday), (7000, 1));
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

    test('saves multiple lifeline states in one D1 batch', () async {
      await seed();
      cloud.calls.clear();
      await store.saveLifelineStates([
        (
          'dollar-for',
          LifelineState(
            status: LiveStatus.open,
            note: 'Open now.',
            failures: 0,
            lastCheckedAt: _noon,
          ),
        ),
        (
          'family-reach',
          LifelineState(
            status: LiveStatus.paused,
            note: 'Closed for now.',
            failures: 1,
            lastCheckedAt: _noon,
          ),
        ),
        (
          'pan-foundation',
          LifelineState(
            status: LiveStatus.verifyOnSite,
            note: 'Many funds.',
            failures: 2,
            lastCheckedAt: _noon,
          ),
        ),
      ]);
      expect(cloud.calls, hasLength(1));
      final body = jsonDecode(
        utf8.decode(cloud.calls.single.body!),
      ) as Map<String, Object?>;
      expect(body['batch'], hasLength(3));
      final states = await store.lifelineStates();
      expect(
        (states['dollar-for']!.status, states['dollar-for']!.note),
        (LiveStatus.open, 'Open now.'),
      );
      expect(
        (states['family-reach']!.status, states['family-reach']!.failures),
        (LiveStatus.paused, 1),
      );
      expect(
        (states['pan-foundation']!.status, states['pan-foundation']!.failures),
        (LiveStatus.verifyOnSite, 2),
      );

      cloud.calls.clear();
      await store.saveLifelineStates(const []);
      expect(cloud.calls, isEmpty);
    });
  });

  group('intake', () {
    SourceCandidate study(String title, {String tier = 'abstract_only'}) =>
        SourceCandidate(
          sourceId: 'pubmed',
          url: 'https://pubmed.ncbi.nlm.nih.gov/$title/?utm_source=x',
          title: title,
          publishedOn: DateTime.utc(2027, 1, 10),
          text: 'An abstract.',
          publisher: 'Cancer Nursing',
          kind: SourceKind.review,
          publicationTypes: const ['Systematic Review'],
          licenseTier: tier,
        );

    test('remembers links and studies', () async {
      await store.queue(study('one'));
      expect(await store.seenUrls(), {'https://pubmed.ncbi.nlm.nih.gov/one'});
      expect(await store.studyKeys(), {'title:one'});
      final waiting = (await store.stories(CandidateStatus.pending)).single;
      expect(waiting.title, 'one');
      expect(waiting.text, 'An abstract.');
      expect(waiting.publisher, 'Cancer Nursing');
      expect(waiting.kind, SourceKind.review);
      expect(waiting.publishedOn, DateTime.utc(2027, 1, 10));
      expect(waiting.url, contains('utm_source'), reason: 'link kept as is');
    });

    test('a rejected link is seen but never queued', () async {
      await store.reject(study('one'), 'freshnessStale');
      expect(await store.seenUrls(), hasLength(1));
      expect(await store.studyKeys(), isEmpty);
      final row = (await cloud.sql('SELECT * FROM seen_urls')).single;
      expect(
        (row['status'], row['drop_reason']),
        ('rejected', 'freshnessStale'),
      );
    });

    test('a decision moves a story on and says why', () async {
      await store.queue(study('one'));
      await store.decide(
        study('one'),
        CandidateStatus.rejected,
        reason: 'triage',
      );
      expect(await store.stories(CandidateStatus.pending), isEmpty);
      final row = (await cloud.sql('SELECT * FROM seen_urls')).single;
      expect((row['status'], row['drop_reason']), ('rejected', 'triage'));
    });

    test('decideMany batches decisions with one shared timestamp and chunks large lists', () async {
      cloud.calls.clear();
      await store.decideMany(const []);
      expect(cloud.calls, isEmpty);

      final stories = [for (var i = 0; i < 30; i++) study('batch-$i')];
      for (final s in stories) {
        await store.queue(s);
      }

      var ticks = 0;
      final tickingStore = StateStore(
        D1Client(cloud, _site.cloudflare, token: 'cf-token'),
        now: () => _noon.add(Duration(seconds: ticks++)),
      );
      cloud.calls.clear();
      await tickingStore.decideMany([
        for (final s in stories)
          (
            story: s,
            status: CandidateStatus.rejected,
            reason: 'freshnessStale',
          ),
      ]);

      expect(ticks, 1, reason: 'clock snapshotted once across chunks');
      expect(cloud.calls, hasLength(2));
      final firstBody =
          jsonDecode(utf8.decode(cloud.calls[0].body!)) as Map<String, Object?>;
      final secondBody =
          jsonDecode(utf8.decode(cloud.calls[1].body!)) as Map<String, Object?>;
      expect(firstBody['batch'], hasLength(50));
      expect(secondBody['batch'], hasLength(10));

      expect(await store.stories(CandidateStatus.pending), isEmpty);
      final candidateRows = await cloud.sql(
        'SELECT pipeline_status, decision_at FROM candidates',
      );
      expect(candidateRows, hasLength(30));
      expect(candidateRows.map((r) => r['pipeline_status']).toSet(), {
        'rejected',
      });
      expect(candidateRows.map((r) => r['decision_at']).toSet(), {
        formatWireInstant(_noon),
      });
      final seenRows = await cloud.sql(
        'SELECT status, drop_reason FROM seen_urls',
      );
      expect(seenRows, hasLength(30));
      expect(seenRows.map((r) => r['status']).toSet(), {'rejected'});
      expect(seenRows.map((r) => r['drop_reason']).toSet(), {'freshnessStale'});
    });

    test('purges borrowed text after 14 days and keeps public text', () async {
      await store.queue(study('old'));
      await store.queue(study('public', tier: 'public_domain'));
      final later = StateStore(
        D1Client(cloud, _site.cloudflare, token: 't'),
        now: () => _noon.add(const Duration(days: 14, minutes: 1)),
      );
      await later.queue(study('new'));
      expect(await later.purgeSourceText(), 1);
      expect(
        (await later.stories(CandidateStatus.pending)).map((s) => s.title),
        unorderedEquals(['new', 'public']),
        reason: 'a story without text cannot be checked any more',
      );
      final row = (await cloud.sql(
        "SELECT * FROM candidates WHERE title = 'old'",
      )).single;
      expect(row['source_text'], isNull);
      expect(row['source_text_purged_at'], isNotNull);
      expect(row['pipeline_status'], 'rejected', reason: 'nothing to check');
    });

    test('intakeState loads seenUrls and studyKeys in one D1 call', () async {
      await store.queue(study('queued-one'));
      await store.reject(study('rejected-one'), 'freshnessStale');
      // Insert a stale seen_urls row older than 180 days to verify cutoff.
      await cloud.sql(
        'INSERT INTO seen_urls (url_hash, source_id, canonical_url, '
        "first_seen_at, status, drop_reason) VALUES ('old-hash', 'pubmed', "
        "'https://pubmed.ncbi.nlm.nih.gov/ancient', '2026-01-01T00:00:00Z', "
        "'rejected', 'freshnessStale')",
      );

      final expectedSeen = await store.seenUrls();
      final expectedKeys = await store.studyKeys();

      cloud.calls.clear();
      final state = await store.intakeState();
      expect(cloud.calls, hasLength(1));
      expect(state.seenUrls, expectedSeen);
      expect(state.studyKeys, expectedKeys);
      expect(
        state.seenUrls,
        isNot(contains('https://pubmed.ncbi.nlm.nih.gov/ancient')),
      );
    });

    test('recordIntake writes identical rows as queue and reject in chunked batches', () async {
      final serialCloud = await FakeCloud.start();
      final serialStore = StateStore(
        D1Client(serialCloud, _site.cloudflare, token: 'cf-token'),
        now: () => _noon,
      );

      final decisions = <IntakeDecision>[
        for (var i = 0; i < 25; i++)
          if (i % 5 == 0)
            IntakeDecision.reject(study('story-$i'), 'freshnessStale')
          else
            IntakeDecision.queue(study('story-$i')),
      ];

      for (final decision in decisions) {
        if (decision.rejectReason case final reason?) {
          await serialStore.reject(decision.story, reason);
        } else {
          await serialStore.queue(decision.story);
        }
      }

      cloud.calls.clear();
      // 20 queued (40 statements) + 5 rejected (5 statements) = 45 statements
      // -> 2 D1 calls at the default 40-statement limit.
      await store.recordIntake(decisions);
      expect(cloud.calls, hasLength(2));
      expect(serialCloud.calls, hasLength(25));

      final serialSeen = await serialCloud.sql(
        'SELECT * FROM seen_urls ORDER BY url_hash',
      );
      final batchedSeen = await cloud.sql(
        'SELECT * FROM seen_urls ORDER BY url_hash',
      );
      expect(batchedSeen, serialSeen);

      final serialCandidates = await serialCloud.sql(
        'SELECT * FROM candidates ORDER BY cluster_key',
      );
      final batchedCandidates = await cloud.sql(
        'SELECT * FROM candidates ORDER BY cluster_key',
      );
      expect(batchedCandidates, serialCandidates);

      // Empty list makes zero D1 calls.
      cloud.calls.clear();
      await store.recordIntake(const []);
      expect(cloud.calls, isEmpty);
    });

    test('recordIntake chunks 105 queued stories into 6 D1 calls', () async {
      final decisions = [
        for (var i = 0; i < 105; i++) IntakeDecision.queue(study('bulk-$i')),
      ];
      cloud.calls.clear();
      await store.recordIntake(decisions);
      expect(cloud.calls, hasLength(6));
      for (final call in cloud.calls) {
        final body =
            jsonDecode(utf8.decode(call.body!)) as Map<String, Object?>;
        final batch = body['batch']! as List<Object?>;
        expect(
          batch.length,
          lessThanOrEqualTo(StateStore.maxIntakeBatchStatements),
        );
        // Every queued story contributes 2 statements and is never split.
        expect(batch.length.isEven, isTrue);
      }
      expect(await store.studyKeys(), hasLength(105));
    });
  });

  group('cards', () {
    Future<void> save(
      String id,
      String date, {
      ItemStatus status = ItemStatus.active,
    }) => store.saveCard(
      id: id,
      editionDate: date,
      card: {'id': id},
      audit: const {'prompts': <String, String>{}},
      status: status,
    );

    test(
      'shows recent cards newest first and lists what was retired',
      () async {
        await save('old', '2027-01-11');
        await save('one', '2027-01-15');
        await save('two', '2027-01-19');
        await save('gone', '2027-01-19');
        await save('held', '2027-01-19', status: ItemStatus.quarantined);
        await save('trial', '2027-01-19', status: ItemStatus.shadow);
        await store.retire('gone');
        await store.retire('dollar-for');
        final since = await store.activeCards(since: '2027-01-12');
        expect(since.map((c) => c['id']), ['two', 'one']);
        expect(await store.retiredIds(), ['dollar-for', 'gone']);
      },
    );

    test('only a card from a trial run can be promoted', () async {
      await save('trial', '2027-01-05', status: ItemStatus.shadow);
      await save('held', '2027-01-05', status: ItemStatus.quarantined);
      expect(await store.promote('trial'), isTrue);
      expect(await store.promote('held'), isFalse);
      expect(await store.promote('unknown'), isFalse);
      final live = await store.activeCards(since: '2027-01-13');
      expect(live.map((c) => c['id']), ['trial'], reason: 'dated today');
    });

    test('a card can be corrected in place', () async {
      await save('one', '2027-01-19');
      expect((await store.card('one'))!['id'], 'one');
      await store.replaceCard('one', {'id': 'one', 'skeptic_note': 'Fixed.'});
      expect((await store.card('one'))!['skeptic_note'], 'Fixed.');
      expect(await store.card('unknown'), isNull);
    });

    test('saveCardAndDecide commits all three tables in one POST and rolls back on failure', () async {
      SourceCandidate candidate(String title) => SourceCandidate(
        sourceId: 'pubmed',
        url: 'https://pubmed.ncbi.nlm.nih.gov/$title/',
        title: title,
        publishedOn: DateTime.utc(2027, 1, 10),
        text: 'An abstract.',
        publisher: 'Cancer Nursing',
        kind: SourceKind.study,
        publicationTypes: const ['Randomized Controlled Trial'],
        licenseTier: 'abstract_only',
      );

      final s1 = candidate('card-one');
      await store.queue(s1);
      cloud.calls.clear();

      await store.saveCardAndDecide(
        id: 'drop-1',
        editionDate: '2027-01-19',
        card: const {'id': 'drop-1'},
        audit: const {'prompts': <String, String>{}},
        itemStatus: ItemStatus.active,
        story: s1,
        candidateStatus: CandidateStatus.published,
      );

      expect(cloud.calls, hasLength(1));
      final body = jsonDecode(
        utf8.decode(cloud.calls.single.body!),
      ) as Map<String, Object?>;
      expect(body['batch'], hasLength(3));

      final itemRow = (await cloud.sql(
        "SELECT status, updated_at FROM published_items WHERE item_id = 'drop-1'",
      )).single;
      final candidateRow = (await cloud.sql(
        "SELECT pipeline_status, decision_at FROM candidates WHERE title = 'card-one'",
      )).single;
      final seenRow = (await cloud.sql(
        "SELECT status, drop_reason FROM seen_urls WHERE canonical_url LIKE '%card-one%'",
      )).single;
      expect(itemRow['status'], 'active');
      expect(candidateRow['pipeline_status'], 'published');
      expect(seenRow['status'], 'published');
      expect(seenRow['drop_reason'], isNull);
      expect(itemRow['updated_at'], candidateRow['decision_at']);

      // Fail the third statement (seen_urls upsert) and verify all three
      // tables roll back atomically.
      final s2 = candidate('card-two');
      await store.queue(s2);
      await cloud.sql(
        'CREATE TRIGGER fail_seen_update BEFORE UPDATE ON seen_urls '
        "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
      );
      cloud.calls.clear();

      await expectLater(
        store.saveCardAndDecide(
          id: 'drop-2',
          editionDate: '2027-01-19',
          card: const {'id': 'drop-2'},
          audit: const {'prompts': <String, String>{}},
          itemStatus: ItemStatus.active,
          story: s2,
          candidateStatus: CandidateStatus.published,
        ),
        throwsA(isA<D1Unavailable>()),
      );
      expect(cloud.calls, hasLength(1));
      expect(
        await cloud.sql(
          "SELECT * FROM published_items WHERE item_id = 'drop-2'",
        ),
        isEmpty,
      );
      expect(
        (await cloud.sql(
          "SELECT pipeline_status FROM candidates WHERE title = 'card-two'",
        )).single['pipeline_status'],
        'pending',
      );
      expect(
        (await cloud.sql(
          "SELECT status FROM seen_urls WHERE canonical_url LIKE '%card-two%'",
        )).single['status'],
        'pending',
      );
    });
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

    test('saveAudios writes multiple clips in one D1 batch', () async {
      AudioRecord clip(String id, String hex) => AudioRecord(
        resetId: id,
        sha256: hex * 64,
        bytes: 800000,
        durationSeconds: 90,
        voiceId: 'steadyish-dry-warm-v1',
        transcriptSha256: 'd' * 64,
      );
      cloud.calls.clear();
      await store.saveAudios(const []);
      expect(cloud.calls, isEmpty);

      await store.saveAudios([
        clip('reset-a', 'a'),
        clip('reset-b', 'b'),
        clip('reset-c', 'c'),
      ]);
      expect(cloud.calls, hasLength(1));
      final body = jsonDecode(
        utf8.decode(cloud.calls.single.body!),
      ) as Map<String, Object?>;
      expect(body['batch'], hasLength(3));
      final stored = await store.audio();
      expect(stored.keys, unorderedEquals(['reset-a', 'reset-b', 'reset-c']));
      expect(stored['reset-b']!.sha256, 'b' * 64);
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

    test(
      'publishSnapshot matches the four individual queries in one D1 POST',
      () async {
        await store.seedLifelines(repo.seed.lifelines, repo.watchPlans);
        await store.saveLifelineState(
          'dollar-for',
          LifelineState(
            status: LiveStatus.open,
            note: 'Open now.',
            failures: 0,
            lastCheckedAt: _noon,
          ),
        );
        await store.retire('kesem');
        await store.saveCard(
          id: 'recent-card',
          editionDate: '2027-01-19',
          card: const {'id': 'recent-card'},
          audit: const {},
          status: ItemStatus.active,
        );
        await store.saveCard(
          id: 'stale-card',
          editionDate: '2027-01-01',
          card: const {'id': 'stale-card'},
          audit: const {},
          status: ItemStatus.active,
        );
        await store.saveEdition(
          editionDate: '2027-01-18',
          publishedAt: _noon.subtract(const Duration(days: 1)),
          keyId: '2027-01',
          payloadSha256: 'e' * 64,
          envelope: '{}',
        );

        cloud.calls.clear();
        final snapshot = await store.publishSnapshot(cardsSince: '2027-01-13');
        expect(cloud.calls, hasLength(1));
        final body = jsonDecode(
          utf8.decode(cloud.calls.single.body!),
        ) as Map<String, Object?>;
        expect(body['batch'], hasLength(4));

        expect(snapshot.lastPublishedAt, await store.lastPublishedAt());
        expect(snapshot.retiredIds, await store.retiredIds());
        expect(
          snapshot.lifelineStates.keys,
          (await store.lifelineStates()).keys,
        );
        final expectedStates = await store.lifelineStates();
        for (final id in expectedStates.keys) {
          final actual = snapshot.lifelineStates[id]!;
          final expected = expectedStates[id]!;
          expect(
            (actual.status, actual.note, actual.failures, actual.lastCheckedAt),
            (
              expected.status,
              expected.note,
              expected.failures,
              expected.lastCheckedAt,
            ),
          );
        }
        expect(
          snapshot.activeCards,
          await store.activeCards(since: '2027-01-13'),
        );
      },
    );

    test(
      'savePublishedEdition writes all audio records and edition in one POST',
      () async {
        final clips = [
          for (var i = 0; i < 12; i++)
            AudioRecord(
              resetId: 'reset-$i',
              sha256: i.toRadixString(16).padLeft(64, '0'),
              bytes: 500000 + i,
              durationSeconds: 120,
              voiceId: 'steadyish-dry-warm-v1',
              transcriptSha256: 'f' * 64,
            ),
        ];

        cloud.calls.clear();
        await store.savePublishedEdition(
          clips: clips,
          editionDate: '2027-01-19',
          publishedAt: _noon,
          keyId: '2027-01',
          payloadSha256: 'a' * 64,
          envelope: '{"ok":true}',
        );
        expect(cloud.calls, hasLength(1));
        final body = jsonDecode(
          utf8.decode(cloud.calls.single.body!),
        ) as Map<String, Object?>;
        expect(body['batch'], hasLength(13));
        expect((await store.audio()).length, 12);
        expect(await store.lastPublishedAt(), _noon);
      },
    );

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
      await store.checkAndReserveSpend(
        runId: 'run-1',
        stage: 'triage',
        modelId: 'gemini-helium',
        worstCaseMicroUsd: 1234,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
        dailyCallCap: 100,
      );
      await store.finishRun('run-1', status: 'succeeded', counts: const {});
      final row = (await cloud.sql('SELECT * FROM pipeline_runs')).single;
      expect(row['gemini_micro_usd'], 1234);
    });
  });

  group('query plans', () {
    Future<List<String>> explain(
      String sql, [
      List<String?> params = const [],
    ]) async {
      final rows = await cloud.sql('EXPLAIN QUERY PLAN $sql', params);
      return [for (final row in rows) row['detail']! as String];
    }

    test('hot StateStore queries use secondary indexes without full scans or '
        'temp B-tree sorts', () async {
      final checkReadPlan = await explain(
        'SELECT '
        'COALESCE(SUM(CASE WHEN utc_day = ? THEN cost_micro_usd END), 0) '
        'AS today, '
        'COALESCE(SUM(CASE WHEN utc_month = ? THEN cost_micro_usd END), 0) '
        'AS month, '
        'COALESCE(SUM(CASE WHEN utc_day = ? AND stage = ? '
        "AND status != 'refused' THEN 1 ELSE 0 END), 0) AS calls_today, "
        'COALESCE(SUM(CASE WHEN run_id = ? AND stage = ? '
        "AND status != 'refused' THEN 1 ELSE 0 END), 0) AS clips_in_run "
        'FROM ai_spend_ledger WHERE utc_month = ? OR run_id = ?',
        [
          '2027-01-19',
          '2027-01',
          '2027-01-19',
          'tts_render',
          'run-1',
          'tts_render',
          '2027-01',
          'run-1',
        ],
      );
      expect(checkReadPlan, contains('MULTI-INDEX OR'));
      expect(
        checkReadPlan,
        contains(contains('USING INDEX idx_spend_month (utc_month=?)')),
      );
      expect(
        checkReadPlan,
        contains(contains('USING INDEX idx_spend_run_stage (run_id=?)')),
      );
      expect(checkReadPlan, isNot(contains('SCAN ai_spend_ledger')));

      final checkInsertPlan = await explain(
        'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
        'stage, model_id, store_flag, input_tokens, output_tokens, '
        'thought_tokens, cost_micro_usd, status, created_at) '
        "SELECT ?, ?, ?, 'google_gemini', ?, ?, 0, 0, 0, 0, "
        "CAST(? AS INTEGER), 'reserved', ? "
        'WHERE (SELECT COALESCE(SUM(cost_micro_usd), 0) '
        'FROM ai_spend_ledger WHERE utc_day = ?) + CAST(? AS INTEGER) '
        '<= CAST(? AS INTEGER) '
        'AND (SELECT COALESCE(SUM(cost_micro_usd), 0) '
        'FROM ai_spend_ledger WHERE utc_month = ?) + CAST(? AS INTEGER) '
        '<= CAST(? AS INTEGER) '
        'AND (SELECT COUNT(*) FROM ai_spend_ledger '
        "WHERE utc_day = ? AND stage = ? AND status != 'refused') "
        '< CAST(? AS INTEGER) '
        'AND (SELECT COUNT(*) FROM ai_spend_ledger '
        "WHERE run_id = ? AND stage = ? AND status != 'refused') "
        '< CAST(? AS INTEGER) '
        'RETURNING id',
        [
          '2027-01',
          '2027-01-19',
          'run-1',
          'tts_render',
          'gemini-3.8-flash-tts',
          '50000',
          '2027-01-19T12:00:00Z',
          '2027-01-19',
          '50000',
          '600000',
          '2027-01',
          '50000',
          '10000000',
          '2027-01-19',
          'tts_render',
          '10',
          'run-1',
          'tts_render',
          '3',
        ],
      );
      expect(
        checkInsertPlan,
        contains(
          'SEARCH ai_spend_ledger USING INDEX idx_spend_run_stage '
          '(run_id=? AND stage=?)',
        ),
      );
      expect(checkInsertPlan, isNot(contains('SCAN ai_spend_ledger')));

      final callsInRunPlan = await explain(
        'SELECT COUNT(*) AS n FROM ai_spend_ledger '
        "WHERE run_id = ? AND stage = ? AND status != 'refused'",
        ['run-1', 'tts_render'],
      );
      expect(
        callsInRunPlan,
        contains(
          'SEARCH ai_spend_ledger USING INDEX idx_spend_run_stage '
          '(run_id=? AND stage=?)',
        ),
      );
      expect(callsInRunPlan, isNot(contains('SCAN ai_spend_ledger')));

      final finishRunPlan = await explain(
        'UPDATE pipeline_runs SET finished_at = ?, status = ?, '
        'counts_json = ?, error_summary = ?, '
        'gemini_micro_usd = (SELECT COALESCE(SUM(cost_micro_usd), 0) '
        'FROM ai_spend_ledger WHERE ai_spend_ledger.run_id = '
        'pipeline_runs.run_id), '
        'workers_ai_neurons = (SELECT COALESCE(SUM(neurons_used), 0) '
        'FROM neuron_ledger WHERE neuron_ledger.run_id = '
        'pipeline_runs.run_id) '
        'WHERE run_id = ?',
        ['2027-01-19T12:00:00Z', 'succeeded', '{}', null, 'run-1'],
      );
      expect(
        finishRunPlan,
        contains(
          'SEARCH ai_spend_ledger USING INDEX idx_spend_run_stage (run_id=?)',
        ),
      );
      expect(
        finishRunPlan,
        contains('SEARCH neuron_ledger USING INDEX idx_neuron_run (run_id=?)'),
      );
      expect(finishRunPlan, isNot(contains('SCAN ai_spend_ledger')));
      expect(finishRunPlan, isNot(contains('SCAN neuron_ledger')));

      final activeCardsPlan = await explain(
        "SELECT item_json FROM published_items WHERE status = 'active' "
        'AND item_kind = ? AND edition_date >= ? '
        'ORDER BY edition_date DESC, updated_at DESC, item_id',
        ['weekly_drop', '2027-01-01'],
      );
      expect(
        activeCardsPlan,
        contains(
          'SEARCH published_items USING INDEX idx_published_items_active '
          '(item_kind=? AND edition_date>?)',
        ),
      );
      expect(activeCardsPlan, isNot(contains('SCAN published_items')));
      expect(activeCardsPlan, isNot(contains('USE TEMP B-TREE FOR ORDER BY')));

      final retiredIdsPlan = await explain(
        "SELECT item_id FROM published_items WHERE status = 'retired' "
        'ORDER BY item_id',
      );
      expect(
        retiredIdsPlan,
        contains(
          'SCAN published_items USING COVERING INDEX '
          'idx_published_items_retired',
        ),
      );
      expect(
        retiredIdsPlan,
        isNot(contains('sqlite_autoindex_published_items_1')),
      );

      final purgeSourceTextPlan = await explain(
        'UPDATE candidates SET source_text = NULL, source_text_purged_at = ?, '
        "pipeline_status = CASE pipeline_status WHEN 'pending' THEN 'rejected' "
        'ELSE pipeline_status END '
        "WHERE source_text IS NOT NULL AND license_tier != 'public_domain' "
        'AND decision_at < ? RETURNING cluster_key',
        ['2027-01-19T12:00:00Z', '2027-01-05T12:00:00Z'],
      );
      expect(
        purgeSourceTextPlan,
        contains(
          'SEARCH candidates USING INDEX idx_candidates_purge_due '
          '(decision_at<?)',
        ),
      );
      expect(purgeSourceTextPlan, isNot(contains('SCAN candidates')));

      final lastPublishedAtPlan = await explain(
        'SELECT MAX(published_at) AS at FROM editions',
      );
      expect(
        lastPublishedAtPlan,
        contains(
          'SEARCH editions USING COVERING INDEX idx_editions_published_at',
        ),
      );
      expect(lastPublishedAtPlan, isNot(contains('SEARCH editions')));
    });
  });
}

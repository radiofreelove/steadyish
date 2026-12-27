import 'dart:convert';
import 'dart:math';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_engine/steadyish_engine.dart';
import 'package:test/test.dart';

import 'support/fake_cloud.dart';
import 'support/model_replies.dart';
import 'support/newsroom.dart';

final _tuesday = DateTime.utc(2027, 1, 19, 11, 13);

void main() {
  late FakeCloud cloud;
  late Newsroom newsroom;
  late StateStore store;
  late DateTime now;
  late List<String> lines;

  setUp(() async {
    cloud = await FakeCloud.start();
    newsroom = Newsroom(cloud);
    now = _tuesday;
    lines = [];
    store = StateStore(
      D1Client(cloud, repo.site.cloudflare, token: 'cf-secret'),
      now: () => now,
    );
    await store.startRun('run-1', 'drop');
  });

  DropRun run() =>
      newsroom.run(store: store, log: RunLog(lines.add), now: () => now);

  Future<List<Map<String, Object?>>> items() =>
      cloud.sql('SELECT * FROM published_items ORDER BY item_id');
  Future<Map<String, Object?>> seen(String part) async =>
      (await cloud.sql('SELECT * FROM seen_urls'))
          .singleWhere((r) => '${r['canonical_url']}'.contains(part));

  group('intake', () {
    test('queues what is new and remembers it', () async {
      expect(await run().intake(), {
        'found': 1,
        'queued': 1,
        'rejected': 0,
        'sources_down': 0,
      });
      expect(await run().intake(), containsPair('queued', 0));
      expect(cloud.to('generativelanguage.googleapis.com'), isEmpty);
    });

    test('turns away old, retracted and off-limits stories', () async {
      newsroom
        ..studies = {
          501: 'A trial of phone calls for cancer caregivers',
          502: 'Erratum: phone calls for cancer caregivers',
        }
        ..retracted = ['pon.501'];
      expect(await run().intake(), containsPair('rejected', 2));
      expect(
        (await seen('pon.501'))['drop_reason'],
        'integrityRetractedOrClosed',
      );
      expect(
        (await seen('pon.502'))['drop_reason'],
        'prefilterErratumOrCorrection',
      );
    });

    test('waits when Crossref cannot vouch for a study', () async {
      newsroom.crossrefDown = true;
      expect(await run().intake(), containsPair('queued', 0));
      newsroom.crossrefDown = false;
      expect(await run().intake(), containsPair('queued', 1));
    });

    test('one source down does not stop the others', () async {
      cloud.on('www.ebi.ac.uk', (_) => HttpReply(503));
      final tally = await run().intake();
      expect((tally['sources_down'], tally['queued']), (1, 1));
      expect(lines, contains('source_down source=europe_pmc_caregiver_oa'));
    });
  });

  group('writing', () {
    test('a good story becomes a card with our own link and date', () async {
      await run().intake();
      final result = await run().write(live: true);
      expect(result.stop, isNull);
      expect(result.tally, {
        'triaged': 1,
        'kept': 1,
        'drafted': 1,
        'held': 0,
        'finished': 1,
      });
      final card = WeeklyDropItem.fromReader(
        JsonReader((await store.activeCards(since: '2027-01-13')).single, 'c'),
      );
      expect(card.id, matches(r'^drop-[0-9a-f]{12}$'));
      expect(card.kind, DropKind.caregiverStudy);
      expect(card.primarySource.url, 'https://doi.org/10.1002/pon.501');
      expect(card.primarySource.publishedOn, '2027-01-12');
      expect(card.audit.rulesPassed, RuleId.values.length);
      expect(card.audit.drafterModel, repo.models.draft.modelId);
      expect(card.audit.auditorModels, [
        repo.models.auditQuotes.primary.modelId,
        repo.models.auditSkepticSafety.primary.modelId,
      ]);
      final row = (await items()).single;
      expect(row['audit_json'], contains(run().writerPrompt.sha256));
      expect((await seen('pon.501'))['status'], 'published');
    });

    test('a trial run saves the card out of sight', () async {
      await run().intake();
      await run().write(live: false);
      expect(await store.activeCards(since: '2027-01-13'), isEmpty);
      expect((await items()).single['status'], 'shadow');
      expect((await seen('pon.501'))['status'], 'approved');
    });

    test('triage drops what is weak, off topic, or for kids only', () async {
      newsroom
        ..studies = {
          501: 'Weak trial for cancer caregivers',
          502: 'Kids camp trial for cancer caregivers',
          503: 'Boring trial for cancer caregivers',
        }
        ..triage = (prompt) => triageReply(
          keep: !prompt.contains('Weak'),
          kidsOnly: prompt.contains('Kids camp'),
          usefulness: prompt.contains('Boring') ? 40 : 90,
        );
      await run().intake();
      final result = await run().write(live: true);
      expect((result.tally['triaged'], result.tally['kept']), (3, 0));
      expect(await items(), isEmpty);
      expect((await seen('pon.501'))['drop_reason'], 'triage');
    });

    test('the most useful stories go first, two a run', () async {
      newsroom
        ..studies = {
          for (var i = 501; i < 505; i++) i: 'Trial $i for cancer caregivers',
        }
        ..triage = (prompt) =>
            triageReply(usefulness: prompt.contains('Trial 503') ? 95 : 70);
      await run().intake();
      final result = await run().write(live: true);
      expect(result.tally['finished'], 2);
      expect((await seen('pon.503'))['status'], 'published');
      expect(
        await store.stories(CandidateStatus.pending),
        hasLength(2),
        reason: 'the others wait for the next run',
      );
    });

    test('never more than four cards on show', () async {
      newsroom.studies = {
        for (var i = 501; i < 506; i++) i: 'Trial $i for cancer caregivers',
      };
      await run().intake();
      await run().write(live: true);
      await run().write(live: true);
      expect(await store.activeCards(since: '2027-01-13'), hasLength(4));
      final before = cloud.to('generativelanguage.googleapis.com').length;
      expect((await run().write(live: true)).tally['triaged'], 0);
      expect(
        cloud.to('generativelanguage.googleapis.com'),
        hasLength(before),
        reason: 'no money is spent when there is no room',
      );
    });

    test('a draft gets one chance to fix what broke', () async {
      newsroom.draft = (_) => newsroom.draftPrompts.length == 1
          ? goodDraft(headline: 'This breakthrough will change your life!')
          : goodDraft();
      await run().intake();
      expect((await run().write(live: true)).tally['finished'], 1);
      expect(newsroom.draftPrompts, hasLength(2));
      expect(newsroom.draftPrompts.last, contains('This breakthrough'));
      expect(newsroom.draftPrompts.last, contains('headline'));
    });

    test('a draft that stays broken is dropped', () async {
      newsroom.draft = (_) =>
          goodDraft(headline: 'Phone calls cut distress by 73 points.');
      await run().intake();
      final result = await run().write(live: true);
      expect(result.tally['finished'], 0);
      expect(newsroom.draftPrompts, hasLength(2));
      expect((await seen('pon.501'))['drop_reason'], 'rules');
      expect(
        cloud.calls.where((c) => c.url.path.contains('/ai/run/')),
        isEmpty,
      );
    });

    test('one doubtful auditor holds the card back', () async {
      newsroom.safety = safetyReply(issues: ['sounds like a pep talk']);
      await run().intake();
      final result = await run().write(live: true);
      expect((result.tally['held'], result.tally['finished']), (1, 0));
      final row = (await items()).single;
      expect(row['status'], 'quarantined');
      expect(row['audit_json'], contains('sounds like a pep talk'));
      expect((await seen('pon.501'))['status'], 'quarantined');
    });

    test('an invented quote holds the card back', () async {
      newsroom.quotes = quotesReply(quote: 'Everyone felt much better at once');
      await run().intake();
      expect((await run().write(live: true)).tally['held'], 1);
    });

    test('a story that got too old while waiting is dropped', () async {
      await run().intake();
      now = now.add(const Duration(days: 10));
      expect((await run().write(live: true)).tally['triaged'], 1);
      newsroom.publishedOn = DateTime.utc(2026, 12, 20);
      newsroom.studies = {777: 'Old trial for cancer caregivers'};
      await run().intake();
      now = now.add(const Duration(days: 40));
      final result = await run().write(live: true);
      expect(result.tally['triaged'], 0);
      expect((await seen('pon.777'))['drop_reason'], 'freshnessStale');
    });

    test('running out of money keeps the finished cards', () async {
      newsroom.studies = {
        for (var i = 501; i < 504; i++) i: 'Trial $i for cancer caregivers',
      };
      await run().intake();
      newsroom.draftOutputTokens = 3900;
      // An earlier run today used up most of the day's money.
      await store.startRun('run-0', 'drop');
      final id = await store.reserveSpend(
        runId: 'run-0',
        stage: 'draft',
        modelId: 'gemini-helium',
        worstCaseMicroUsd: 540000,
        dayCapMicroUsd: 600000,
        monthCapMicroUsd: 10000000,
      );
      await store.settleSpend(id!, costMicroUsd: 540000, status: 'ok');
      final result = await run().write(live: true);
      expect(result.stop, SpendStop.day);
      expect(result.tally['finished'], 1);
      expect(await store.activeCards(since: '2027-01-13'), hasLength(1));
      expect(lines, contains('writing_stopped reason=day'));
    });

    test('two unreadable answers in a row end the run early', () async {
      newsroom
        ..studies = {
          for (var i = 501; i < 505; i++) i: 'Trial $i for cancer caregivers',
        }
        ..triage = (_) => {'nonsense': true};
      await run().intake();
      final result = await run().write(live: true);
      expect(cloud.to('generativelanguage.googleapis.com'), hasLength(2));
      expect(result.tally['finished'], 0);
      expect(lines, contains('writing_stopped reason=repeated_failures'));
      expect(await store.stories(CandidateStatus.pending), hasLength(4));
    });

    test('auditors that stay down end the run after two paid drafts', () async {
      newsroom.studies = {
        for (var i = 501; i < 507; i++) i: 'Trial $i for cancer caregivers',
      };
      cloud.on(
        'api.cloudflare.com',
        (call) => call.url.path.contains('/ai/run/') ? HttpReply(403) : null,
      );
      await run().intake();
      final result = await run().write(live: true);
      expect(newsroom.draftPrompts, hasLength(2));
      expect('${result.trouble}', contains('audit_quotes failed: status 403'));
      expect(await store.stories(CandidateStatus.pending), hasLength(6));
    });

    test('nothing from a story or a draft reaches the log', () async {
      newsroom.studies = {
        for (var i = 501; i < 504; i++) i: 'Trial $i for cancer caregivers',
      };
      await run().intake();
      await run().write(live: true);
      final log = lines.join('\n');
      for (final leak in ['caregivers', secretSentence, 'phone', 'secret']) {
        expect(log, isNot(contains(leak)));
      }
    });

    test(
      'auditors run concurrently and finish faster than the sum of both delays',
      () async {
        await run().intake();
        const delay = Duration(milliseconds: 180);
        var inFlight = 0;
        var maxInFlight = 0;
        cloud.on('api.cloudflare.com', (call) async {
          if (!call.url.path.contains('/ai/run/')) return null;
          inFlight++;
          maxInFlight = max(maxInFlight, inFlight);
          try {
            await Future<void>.delayed(delay);
            return call.url.path.contains('llama')
                ? workersAi(newsroom.quotes)
                : workersAi(newsroom.safety);
          } finally {
            inFlight--;
          }
        });

        final watch = Stopwatch()..start();
        final result = await run().write(live: true);
        watch.stop();

        expect(result.tally['finished'], 1);
        expect(
          maxInFlight,
          2,
          reason: 'quotes and skepticSafety overlap in flight',
        );
        expect(
          watch.elapsed,
          lessThan(const Duration(milliseconds: 330)),
          reason: 'wall-clock time is less than the sum of both 180ms delays',
        );
      },
    );

    test('SpendRefused takes precedence over AiProblem when auditors fail together', () async {
      await run().intake();
      // Exhaust audit_skeptic_safety daily call cap so skepticSafety throws
      // SpendRefused while quotes fails with AiProblem.
      final cap = repo.models.auditSkepticSafety.dailyCallCap;
      for (var i = 0; i < cap; i++) {
        await store.reserveNeurons(
          runId: 'run-0',
          stage: 'audit_skeptic_safety',
          modelId: repo.models.auditSkepticSafety.primary.modelId,
          worstCase: 10,
          dayCap: repo.models.caps.dailyNeuronSoftStop,
        );
      }
      cloud.on(
        'api.cloudflare.com',
        (call) =>
            call.url.path.contains('/ai/run/') &&
                call.url.path.contains('llama')
            ? HttpReply(500)
            : null,
      );

      final result = await run().write(live: true);
      expect(result.stop, SpendStop.callsPerDay);
      expect(result.trouble, isNull);
      expect(await store.stories(CandidateStatus.pending), hasLength(1));
    });

    test('D1Unavailable takes precedence over AiProblem when auditors fail together', () async {
      await run().intake();
      cloud.on('api.cloudflare.com', (call) {
        if (call.url.path.contains('/ai/run/') &&
            call.url.path.contains('llama')) {
          return HttpReply(500);
        }
        if (call.url.path.contains('/d1/database/') &&
            call.body != null &&
            utf8.decode(call.body!).contains('audit_skeptic_safety')) {
          return HttpReply(503);
        }
        return null;
      });

      await expectLater(run().write(live: true), throwsA(isA<D1Unavailable>()));
      expect(await store.stories(CandidateStatus.pending), hasLength(1));
    });

    test(
      'both auditors failing on one card counts as one circuit breaker step',
      () async {
        newsroom.studies = {
          501: 'Trial 501 for cancer caregivers',
          502: 'Trial 502 for cancer caregivers',
        };
        await run().intake();
        cloud.on(
          'api.cloudflare.com',
          (call) =>
              call.url.path.contains('/ai/run/') &&
                  newsroom.draftPrompts.length == 1
              ? HttpReply(500)
              : null,
        );

        final result = await run().write(live: true);
        expect(newsroom.draftPrompts, hasLength(2));
        expect(result.trouble, isNull);
        expect(result.tally['finished'], 1);
        expect(await store.stories(CandidateStatus.pending), hasLength(1));
      },
    );

    test('expiring stale pending stories and saving audited cards use batched D1 writes', () async {
      // Intake 5 stories that will become stale after advancing the clock.
      newsroom
        ..publishedOn = DateTime.utc(2026, 12, 20)
        ..studies = {
          for (var i = 701; i < 706; i++)
            i: 'Stale trial $i for cancer caregivers',
        };
      await run().intake();

      // Advance 40 days so the 5 stories exceed the 45-day study window,
      // then intake 1 fresh story.
      now = now.add(const Duration(days: 40));
      newsroom
        ..publishedOn = now.subtract(const Duration(days: 3))
        ..studies = {801: 'Fresh trial for cancer caregivers'};
      await run().intake();

      cloud.calls.clear();
      final result = await run().write(live: true);
      expect(result.tally['finished'], 1);
      for (var i = 701; i < 706; i++) {
        expect((await seen('pon.$i'))['drop_reason'], 'freshnessStale');
      }
      expect((await seen('pon.801'))['status'], 'published');

      final d1Calls = [
        for (final call in cloud.calls)
          if (call.url.path.contains('/d1/database/'))
            jsonDecode(utf8.decode(call.body!)) as Map<String, Object?>,
      ];
      final expirationBatches = [
        for (final body in d1Calls)
          if (body['batch'] case final List<Object?> stmts
              when stmts.length == 10 &&
                  jsonEncode(stmts).contains('freshnessStale'))
            stmts,
      ];
      final saveCardBatches = [
        for (final body in d1Calls)
          if (body['batch'] case final List<Object?> stmts
              when stmts.length == 3 &&
                  jsonEncode(stmts).contains('published_items') &&
                  jsonEncode(stmts).contains('candidates') &&
                  jsonEncode(stmts).contains('seen_urls'))
            stmts,
      ];
      expect(
        expirationBatches,
        hasLength(1),
        reason: '5 expired stories persisted in 1 batch POST instead of 5',
      );
      expect(
        saveCardBatches,
        hasLength(1),
        reason: 'card + candidate + seen_urls persisted in 1 batch POST instead of 2',
      );
      // Baseline for this write() would have been:
      // 1 activeCards + 1 pending stories + 5 decide (expired) + 2 triage
      // (reserve/settle) + 2 draft (reserve/settle) + 4 audit (2x reserve/settle)
      // + 1 saveCard + 1 decide = 17 D1 POSTs.
      // With batching, 5 expired -> 1 and 2 post-audit -> 1 = 12 D1 POSTs.
      expect(d1Calls, hasLength(12));
    });
  });
}

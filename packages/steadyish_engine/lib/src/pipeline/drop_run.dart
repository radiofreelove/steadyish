import 'dart:convert';
import 'dart:math';

import 'package:steadyish_core/steadyish_core.dart';

import '../ai/auditors.dart';
import '../ai/budget_guard.dart';
import '../ai/gemini_text.dart';
import '../ai/prompts.dart';
import '../alerts/run_log.dart';
import '../config/repo_files.dart';
import '../data/d1_client.dart';
import '../data/records.dart';
import '../data/state_store.dart';
import '../publish/edition_publisher.dart';
import '../sources/crossref.dart';
import '../sources/source_reader.dart';

/// What a run did, in numbers that are safe to print.
typedef Tally = Map<String, int>;

/// The outcome of a writing stage, with the cap or the broken service that
/// ended it early, if any.
typedef WriteResult = ({Tally tally, SpendStop? stop, StageAborted? trouble});

/// Finds stories, writes cards about the best ones, and checks each card.
///
/// Links, publishers and dates always come from the source, never from a
/// model. Cards that finish before a cap or an outage are kept.
final class DropRun {
  /// Creates a run.
  DropRun({
    required RepoFiles repo,
    required this._store,
    required this._reader,
    required this._crossref,
    required this._writer,
    required this._auditors,
    required this._log,
    required this._now,
  }) : _repo = repo,
       triagePrompt = Prompt.load(repo, PromptName.triage),
       writerPrompt = Prompt.load(repo, PromptName.draftDrop);

  final RepoFiles _repo;
  final StateStore _store;
  final SourceReader _reader;
  final CrossrefCheck _crossref;
  final GeminiText _writer;
  final Auditors _auditors;
  final RunLog _log;
  final DateTime Function() _now;

  /// Prompt that picks stories.
  final Prompt triagePrompt;

  /// Prompt that writes cards.
  final Prompt writerPrompt;

  /// Most stories to triage in one run.
  static const maxTriaged = 8;

  /// Least usefulness that earns a card.
  static const minUsefulness = 60;

  /// New cards in one live run.
  static const cardsPerRun = 2;

  /// New cards in one trial run.
  static const cardsPerTrial = 4;

  // ---------------------------------------------------------------- intake

  /// Reads every feed and queues what is new and sound. No model is involved.
  Future<Tally> intake() async {
    final seenUrls = await _store.seenUrls();
    final studyKeys = await _store.studyKeys();
    var found = 0;
    var queued = 0;
    var rejected = 0;
    var down = 0;
    for (final source in _repo.sources.where((s) => s.isFeed)) {
      final List<SourceCandidate> stories;
      try {
        stories = await _reader.read(source, seenUrls: seenUrls);
      } on SourceProblem {
        down++;
        _log.event('source_down', {'source': source.id});
        continue;
      }
      for (final story in stories) {
        final url = SourceRules.canonicalUrl(story.url);
        if (seenUrls.contains(url)) continue;
        found++;
        final verdict = await _firstGate(story, studyKeys);
        if (verdict == _Gate.askAgainLater) continue;
        seenUrls.add(url);
        if (verdict.reason case final reason?) {
          rejected++;
          await _store.reject(story, reason);
          _log.event('rejected', {'source': source.id, 'reason': reason});
        } else {
          queued++;
          studyKeys.add(
            SourceRules.studyKey(doi: story.doi, title: story.title),
          );
          await _store.queue(story);
        }
      }
    }
    final tally = {
      'found': found,
      'queued': queued,
      'rejected': rejected,
      'sources_down': down,
    };
    _log.event('intake', tally);
    return tally;
  }

  Future<_Gate> _firstGate(SourceCandidate story, Set<String> keys) async {
    final findings = SourceRules.check(
      story,
      today: _now(),
      seenStudyKeys: keys,
    );
    if (findings.isNotEmpty) return _Gate(findings.first.rule.name);
    final doi = story.doi;
    if (doi == null) return const _Gate(null);
    return switch (await _crossref.check(doi)) {
      Integrity.sound => const _Gate(null),
      Integrity.retracted => _Gate(RuleId.integrityRetractedOrClosed.name),
      Integrity.unknown => _Gate.askAgainLater,
    };
  }

  // --------------------------------------------------------------- writing

  /// Writes and checks cards. A trial run saves them out of sight.
  Future<WriteResult> write({required bool live}) async {
    var triaged = 0;
    var kept = 0;
    var drafted = 0;
    var held = 0;
    var finished = 0;
    SpendStop? stop;
    StageAborted? trouble;
    final room = live
        ? min(cardsPerRun, WireLimits.maxWeeklyDrop - await _cardsOnShow())
        : cardsPerTrial;
    if (room > 0) {
      try {
        final keepers = <_Keeper>[];
        final triage = CircuitBreaker();
        for (final story in await _freshStories()) {
          triaged++;
          if (await _triage(triage, story) case final keeper?) {
            kept++;
            keepers.add(keeper);
          }
        }
        keepers.sort((a, b) => b.usefulness.compareTo(a.usefulness));
        // Two breakers, because a good draft says nothing about the auditors.
        final drafting = CircuitBreaker();
        final auditing = CircuitBreaker();
        for (final keeper in keepers) {
          if (finished == room) break;
          try {
            final card = await _draft(drafting, keeper);
            if (card == null) continue;
            drafted++;
            if (await _audit(auditing, keeper, card, live: live)) {
              finished++;
            } else {
              held++;
            }
          } on AiProblem catch (problem) {
            // The story stays in line for the next run.
            _log.event('ai_problem', {'stage': problem.stage});
          }
        }
      } on SpendRefused catch (refused) {
        stop = refused.stop;
        _log.event('writing_stopped', {'reason': refused.stop});
      } on StageAborted catch (aborted) {
        trouble = aborted;
        _log.event('writing_stopped', {'reason': 'repeated_failures'});
      }
    }
    final tally = {
      'triaged': triaged,
      'kept': kept,
      'drafted': drafted,
      'held': held,
      'finished': finished,
    };
    _log.event('writing', tally);
    return (tally: tally, stop: stop, trouble: trouble);
  }

  Future<int> _cardsOnShow() async =>
      (await _store.activeCards(since: EditionPublisher.cardsSince(_now())))
          .length;

  /// Stories in line that still pass the first gate. Some grew too old.
  Future<List<SourceCandidate>> _freshStories() async {
    final fresh = <SourceCandidate>[];
    final expired = <CandidateDecision>[];
    for (final story in await _store.stories(CandidateStatus.pending)) {
      if (fresh.length == maxTriaged) break;
      final findings = SourceRules.check(story, today: _now());
      if (findings.isEmpty) {
        fresh.add(story);
      } else {
        expired.add((
          story: story,
          status: CandidateStatus.rejected,
          reason: findings.first.rule.name,
        ));
      }
    }
    if (expired.isNotEmpty) {
      await _store.decideMany(expired);
    }
    return fresh;
  }

  Map<String, String> _about(SourceCandidate story) => {
    'today': formatWireDate(_now()),
    'publisher': story.publisher,
    'title': story.title,
    'published_on': formatWireDate(story.publishedOn),
    'text': clipSource(story.text),
  };

  Future<_Keeper?> _triage(
    CircuitBreaker breaker,
    SourceCandidate story,
  ) async {
    final Map<String, Object?> answer;
    try {
      answer = await breaker.run(
        () => _writer.ask(
          _repo.models.triage,
          triagePrompt,
          stage: 'triage',
          values: _about(story),
        ),
      );
    } on AiProblem {
      _log.event('ai_problem', {'stage': 'triage'});
      return null;
    }
    final usefulness = answer['usefulness']! as int;
    if (answer['keep'] != true ||
        // Cards have no switch for households without children.
        answer['kids_only'] == true ||
        usefulness < minUsefulness) {
      await _store.decide(story, CandidateStatus.rejected, reason: 'triage');
      return null;
    }
    return (
      story: story,
      usefulness: usefulness,
      kind: switch (story.kind) {
        SourceKind.study || SourceKind.review => DropKind.caregiverStudy,
        SourceKind.grant => DropKind.grantAlert,
        SourceKind.policy =>
          tryParseWire(DropKind.values, answer['kind']! as String) ??
              DropKind.rightsOrPolicy,
      },
    );
  }

  /// Drafts a card, with one more try when a rule objects.
  Future<WeeklyDropItem?> _draft(CircuitBreaker breaker, _Keeper keeper) async {
    var earlier = '';
    var problems = '';
    for (var attempt = 1; attempt <= 2; attempt++) {
      final words = await breaker.run(
        () => _writer.ask(
          _repo.models.draft,
          writerPrompt,
          stage: 'draft_drop',
          values: {
            ..._about(keeper.story),
            'kind': keeper.kind.label,
            'earlier_draft': earlier,
            'problems': problems,
          },
        ),
      );
      final List<Finding> findings;
      try {
        final card = _card(keeper, words);
        findings = RuleEngine.checkDrop(card, keeper.story);
        if (findings.isEmpty) return card;
      } on WireFormatException catch (e) {
        // A field is missing or far too long.
        earlier = jsonEncode(words);
        problems = e.path;
        continue;
      }
      earlier = jsonEncode(words);
      problems = findings
          .map((f) => '${f.field}: ${f.rule.name}, ${f.detail}')
          .join('\n');
      _log.event('draft_findings', {
        'attempt': attempt,
        'count': findings.length,
        'first': findings.first.rule,
      });
    }
    await _store.decide(
      keeper.story,
      CandidateStatus.rejected,
      reason: 'rules',
    );
    return null;
  }

  WeeklyDropItem _card(_Keeper keeper, Map<String, Object?> words) {
    final story = keeper.story;
    final key = SourceRules.studyKey(doi: story.doi, title: story.title);
    return WeeklyDropItem.fromReader(
      JsonReader({
        ...words,
        // The same story always gets the same id, so a rerun cannot double it.
        'id':
            'drop-'
            '${AudioDigest.sha256Hex(utf8.encode(key)).substring(0, 12)}',
        'kind': keeper.kind.wire,
        'primary_source': {
          'title': story.title,
          'publisher': story.publisher,
          'url': story.url,
          'published_on': formatWireDate(story.publishedOn),
        },
        'audit': {
          'rules_passed': RuleId.values.length,
          'drafter_model': _repo.models.draft.modelId,
          'auditor_models': [
            _repo.models.auditQuotes.primary.modelId,
            _repo.models.auditSkepticSafety.primary.modelId,
          ],
        },
      }, 'draft'),
    );
  }

  /// Sends a card to both auditors and saves it. Returns true when it passed.
  Future<bool> _audit(
    CircuitBreaker breaker,
    _Keeper keeper,
    WeeklyDropItem card, {
    required bool live,
  }) async {
    final json = card.toJson();
    final words = jsonEncode({
      for (final field in const [
        'badge',
        'headline',
        'why_this_helps_at_40',
        'key_takeaways',
        'skeptic_note',
      ])
        field: json[field],
    });
    final verdicts = await breaker.run(() async {
      final quotesFuture = _settleAudit(
        () => _auditors.quotes(keeper.story, words),
      );
      final safetyFuture = _settleAudit(
        () => _auditors.skepticSafety(keeper.story, words),
      );
      final quotes = await quotesFuture;
      final safety = await safetyFuture;
      if (quotes.error != null || safety.error != null) {
        final chosen = _pickAuditorFailure(quotes, safety);
        Error.throwWithStackTrace(chosen.error!, chosen.stack!);
      }
      return [quotes.verdict!, safety.verdict!];
    });
    final passed = AssemblyRules.checkConsensus(verdicts).isEmpty;
    await _store.saveCardAndDecide(
      id: card.id,
      editionDate: formatWireDate(_now()),
      card: {
        ...json,
        'audit': {
          ...json['audit']! as Map<String, Object?>,
          // A fallback may have answered, so name who really did.
          'auditor_models': [for (final v in verdicts) v.modelId],
        },
      },
      audit: {
        'usefulness': keeper.usefulness,
        'prompts': {
          for (final prompt in [
            triagePrompt,
            writerPrompt,
            _auditors.quotePrompt,
            _auditors.safetyPrompt,
          ])
            prompt.name.path: prompt.sha256,
        },
        'verdicts': [
          for (final v in verdicts)
            {
              'model': v.modelId,
              'approved': v.approved,
              'issues': v.blockingIssues,
            },
        ],
      },
      itemStatus: !passed
          ? ItemStatus.quarantined
          : live
          ? ItemStatus.active
          : ItemStatus.shadow,
      story: keeper.story,
      candidateStatus: !passed
          ? CandidateStatus.quarantined
          : live
          ? CandidateStatus.published
          : CandidateStatus.approved,
      reason: passed ? null : 'audit',
    );
    _log.event('audited', {'id': card.id, 'passed': passed});
    return passed;
  }

  static Future<_SettledAudit> _settleAudit(
    Future<AuditVerdict> Function() run,
  ) async {
    try {
      return (verdict: await run(), error: null, stack: null);
    } catch (error, stack) {
      return (verdict: null, error: error, stack: stack);
    }
  }

  static _SettledAudit _pickAuditorFailure(
    _SettledAudit quotes,
    _SettledAudit safety,
  ) {
    if (quotes.error == null) return safety;
    if (safety.error == null) return quotes;
    return _auditErrorPriority(quotes.error!) <=
            _auditErrorPriority(safety.error!)
        ? quotes
        : safety;
  }

  static int _auditErrorPriority(Object error) => switch (error) {
    D1Unavailable() => 0,
    SpendRefused() => 1,
    AiProblem() => 3,
    _ => 2,
  };
}

typedef _SettledAudit = ({
  AuditVerdict? verdict,
  Object? error,
  StackTrace? stack,
});

typedef _Keeper = ({SourceCandidate story, int usefulness, DropKind kind});

final class _Gate {
  const _Gate(this.reason);

  /// Crossref was out, so nothing is written down.
  static const askAgainLater = _Gate('ask_again_later');

  /// Why the story was turned away, or null when it passed.
  final String? reason;
}

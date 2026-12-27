import 'dart:convert';

import 'package:steadyish_core/steadyish_core.dart';

import '../config/repo_files.dart';
import 'd1_client.dart';
import 'records.dart';

/// Every query the engine makes, in one place.
///
/// Number parameters travel as text, so each one is cast in the query.
final class StateStore {
  /// Creates a store. [now] is replaceable for tests.
  StateStore(this._d1, {DateTime Function()? now})
    : _now = now ?? (() => DateTime.now().toUtc());

  final D1Client _d1;
  final DateTime Function() _now;

  ({String instant, String day, String month}) _clock() {
    final t = _now();
    final day = formatWireDate(t);
    return (
      instant: formatWireInstant(t),
      day: day,
      month: day.substring(0, 7),
    );
  }

  // ---------------------------------------------------------------- runs

  /// Notes that a run started.
  Future<void> startRun(String runId, String jobType) => _d1.query(
    'INSERT INTO pipeline_runs (run_id, job_type, started_at, status, '
    "counts_json) VALUES (?, ?, ?, 'running', '{}')",
    [runId, jobType, _clock().instant],
  );

  /// Notes how a run ended, and adds up what it used.
  Future<void> finishRun(
    String runId, {
    required String status,
    required Map<String, int> counts,
    String? problem,
  }) => _d1.query(
    'UPDATE pipeline_runs SET finished_at = ?, status = ?, counts_json = ?, '
    'error_summary = ?, '
    'gemini_micro_usd = (SELECT COALESCE(SUM(cost_micro_usd), 0) '
    'FROM ai_spend_ledger WHERE ai_spend_ledger.run_id = pipeline_runs.run_id), '
    'workers_ai_neurons = (SELECT COALESCE(SUM(neurons_used), 0) '
    'FROM neuron_ledger WHERE neuron_ledger.run_id = pipeline_runs.run_id) '
    'WHERE run_id = ?',
    [_clock().instant, status, jsonEncode(counts), problem, runId],
  );

  // ---------------------------------------------------------- spend ledger

  /// What was spent today and this month, in UTC.
  Future<SpendTotals> spendTotals() async {
    final (:day, :month, instant: _) = _clock();
    final row = (await _d1.query(
      'SELECT COALESCE(SUM(CASE WHEN utc_day = ? THEN cost_micro_usd END), 0) '
      'AS today, COALESCE(SUM(cost_micro_usd), 0) AS month '
      'FROM ai_spend_ledger WHERE utc_month = ?',
      [day, month],
    )).single;
    return (today: row['today']! as int, month: row['month']! as int);
  }

  /// Reads pre-flight spend counters and conditionally reserves
  /// [worstCaseMicroUsd] in one atomic D1 batch.
  ///
  /// The returned counters reflect the ledger before the reservation attempt.
  /// The returned `id` is null when any cap prevented the insert.
  Future<SpendReservation> checkAndReserveSpend({
    required String runId,
    required String stage,
    required String modelId,
    required int worstCaseMicroUsd,
    required int dayCapMicroUsd,
    required int monthCapMicroUsd,
    required int dailyCallCap,
    int? maxClipsInRun,
  }) async {
    final (:instant, :day, :month) = _clock();
    final clipGuard = maxClipsInRun == null
        ? ''
        : 'AND (SELECT COUNT(*) FROM ai_spend_ledger '
              "WHERE run_id = ? AND stage = ? AND status != 'refused') "
              '< CAST(? AS INTEGER) ';
    final results = await _d1.batchQuery([
      (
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
        [day, month, day, stage, runId, stage, month, runId],
      ),
      (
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
            '$clipGuard'
            'RETURNING id',
        [
          month,
          day,
          runId,
          stage,
          modelId,
          '$worstCaseMicroUsd',
          instant,
          day,
          '$worstCaseMicroUsd',
          '$dayCapMicroUsd',
          month,
          '$worstCaseMicroUsd',
          '$monthCapMicroUsd',
          day,
          stage,
          '$dailyCallCap',
          if (maxClipsInRun != null) ...[runId, stage, '$maxClipsInRun'],
        ],
      ),
    ]);
    if (results[0].length != 1) {
      throw const D1Unavailable('unreadable reply');
    }
    final row = results[0].single;
    return (
      today: row['today']! as int,
      month: row['month']! as int,
      callsToday: row['calls_today']! as int,
      clipsInRun: row['clips_in_run']! as int,
      id: results[1].firstOrNull?['id'] as int?,
    );
  }

  /// Replaces a reservation with what the call really cost.
  Future<void> settleSpend(
    int id, {
    required int costMicroUsd,
    required String status,
    int inputTokens = 0,
    int outputTokens = 0,
    int thoughtTokens = 0,
  }) => _d1.query(
    'UPDATE ai_spend_ledger SET input_tokens = CAST(? AS INTEGER), '
    'output_tokens = CAST(? AS INTEGER), thought_tokens = CAST(? AS INTEGER), '
    'cost_micro_usd = CAST(? AS INTEGER), status = ? '
    'WHERE id = CAST(? AS INTEGER)',
    [
      '$inputTokens',
      '$outputTokens',
      '$thoughtTokens',
      '$costMicroUsd',
      status,
      '$id',
    ],
  );

  /// Spending in [month], such as `2027-01`, by model and stage.
  Future<List<StageSpend>> spendByStage(String month) async => [
    for (final row in await _d1.query(
      'SELECT model_id, stage, COUNT(*) AS calls, '
      'SUM(cost_micro_usd) AS cost FROM ai_spend_ledger '
      'WHERE utc_month = ? GROUP BY model_id, stage ORDER BY model_id, stage',
      [month],
    ))
      StageSpend(
        modelId: row['model_id']! as String,
        stage: row['stage']! as String,
        calls: row['calls']! as int,
        costMicroUsd: row['cost']! as int,
      ),
  ];

  // --------------------------------------------------------- neuron ledger

  /// Neurons used today, in UTC.
  Future<int> neuronsToday() => _count(
    'SELECT COALESCE(SUM(neurons_used), 0) AS n FROM neuron_ledger '
    'WHERE utc_day = ?',
    [_clock().day],
  );

  /// Reads pre-flight neuron counters and conditionally reserves [worstCase]
  /// in one atomic D1 batch.
  ///
  /// The returned counters reflect the ledger before the reservation attempt.
  /// The returned `id` is null when a cap prevented the insert.
  Future<NeuronReservation> checkAndReserveNeurons({
    required String runId,
    required String stage,
    required String modelId,
    required int worstCase,
    required int dayCap,
    required int dailyCallCap,
  }) async {
    final (:instant, :day, month: _) = _clock();
    final results = await _d1.batchQuery([
      (
        'SELECT COALESCE(SUM(neurons_used), 0) AS used_today, '
            'COALESCE(SUM(CASE WHEN stage = ? THEN 1 ELSE 0 END), 0) '
            'AS audits_today '
            'FROM neuron_ledger WHERE utc_day = ?',
        [stage, day],
      ),
      (
        'INSERT INTO neuron_ledger (utc_day, run_id, stage, model_id, '
            'input_tokens, output_tokens, neurons_used, created_at) '
            'SELECT ?, ?, ?, ?, 0, 0, CAST(? AS INTEGER), ? '
            'WHERE (SELECT COALESCE(SUM(neurons_used), 0) FROM neuron_ledger '
            'WHERE utc_day = ?) + CAST(? AS INTEGER) <= CAST(? AS INTEGER) '
            'AND (SELECT COUNT(*) FROM neuron_ledger '
            'WHERE utc_day = ? AND stage = ?) < CAST(? AS INTEGER) '
            'RETURNING id',
        [
          day,
          runId,
          stage,
          modelId,
          '$worstCase',
          instant,
          day,
          '$worstCase',
          '$dayCap',
          day,
          stage,
          '$dailyCallCap',
        ],
      ),
    ]);
    if (results[0].length != 1) {
      throw const D1Unavailable('unreadable reply');
    }
    final row = results[0].single;
    return (
      usedToday: row['used_today']! as int,
      auditsToday: row['audits_today']! as int,
      id: results[1].firstOrNull?['id'] as int?,
    );
  }

  /// Replaces a neuron reservation with real usage.
  Future<void> settleNeurons(
    int id, {
    required int inputTokens,
    required int outputTokens,
    required int neurons,
  }) => _d1.query(
    'UPDATE neuron_ledger SET input_tokens = CAST(? AS INTEGER), '
    'output_tokens = CAST(? AS INTEGER), neurons_used = CAST(? AS INTEGER) '
    'WHERE id = CAST(? AS INTEGER)',
    ['$inputTokens', '$outputTokens', '$neurons', '$id'],
  );

  // ------------------------------------------------------------- lifelines

  /// Copies the field guide from the config, and keeps what live checks
  /// learned. A program whose link changed starts over.
  Future<void> seedLifelines(
    List<Lifeline> lifelines,
    Map<String, WatchPlan> plans,
  ) {
    String fresh(String column) =>
        '$column = CASE WHEN lifelines.url = excluded.url '
        'THEN lifelines.$column ELSE excluded.$column END';
    final sql =
        'INSERT INTO lifelines (id, name, category, kids_only, tagline, '
        'what_it_actually_is, who_really_qualifies, the_catch, apply_minutes, '
        'url, closed_regex_json, live_status, status_note, '
        'consecutive_fetch_failures, last_checked_at) '
        'VALUES (?, ?, ?, CAST(? AS INTEGER), ?, ?, ?, ?, CAST(? AS INTEGER), '
        '?, ?, ?, ?, 0, ?) ON CONFLICT(id) DO UPDATE SET '
        'name = excluded.name, category = excluded.category, '
        'kids_only = excluded.kids_only, tagline = excluded.tagline, '
        'what_it_actually_is = excluded.what_it_actually_is, '
        'who_really_qualifies = excluded.who_really_qualifies, '
        'the_catch = excluded.the_catch, '
        'apply_minutes = excluded.apply_minutes, '
        'closed_regex_json = excluded.closed_regex_json, '
        '${fresh('live_status')}, ${fresh('status_note')}, '
        '${fresh('consecutive_fetch_failures')}, ${fresh('last_checked_at')}, '
        'url = excluded.url';
    return _d1.batch([
      for (final l in lifelines)
        (
          sql,
          [
            l.id,
            l.name,
            l.category.wire,
            l.kidsOnly ? '1' : '0',
            l.tagline,
            l.whatItActuallyIs,
            l.whoReallyQualifies,
            l.theCatch,
            '${l.applyMinutes}',
            l.url,
            switch (plans[l.id]?.closedPhrases) {
              final phrases? when phrases.isNotEmpty => jsonEncode(phrases),
              _ => null,
            },
            l.liveStatus.wire,
            l.statusNote,
            formatWireInstant(l.lastCheckedAt),
          ],
        ),
    ]);
  }

  static const _lifelineStatesSql =
      'SELECT id, live_status, status_note, consecutive_fetch_failures, '
      'last_checked_at FROM lifelines';

  static Map<String, LifelineState> _parseLifelineStates(
    List<Map<String, Object?>> rows,
  ) => {
    for (final row in rows)
      row['id']! as String: LifelineState(
        status: readWire(
          JsonReader(row, 'lifelines'),
          'live_status',
          LiveStatus.values,
        ),
        note: row['status_note']! as String,
        failures: row['consecutive_fetch_failures']! as int,
        lastCheckedAt: DateTime.parse(row['last_checked_at']! as String),
      ),
  };

  /// What live checks learned, by program.
  Future<Map<String, LifelineState>> lifelineStates() async =>
      _parseLifelineStates(await _d1.query(_lifelineStatesSql));

  static const _updateLifelineSql =
      'UPDATE lifelines SET live_status = ?, status_note = ?, '
      'consecutive_fetch_failures = CAST(? AS INTEGER), last_checked_at = ? '
      'WHERE id = ?';

  static Statement _lifelineStateUpdate(String id, LifelineState state) => (
    _updateLifelineSql,
    [
      state.status.wire,
      state.note,
      '${state.failures}',
      formatWireInstant(state.lastCheckedAt),
      id,
    ],
  );

  /// Saves what a live check learned.
  Future<void> saveLifelineState(String id, LifelineState state) {
    final (sql, params) = _lifelineStateUpdate(id, state);
    return _d1.query(sql, params);
  }

  /// Saves what a sweep learned for every program in one batch.
  Future<void> saveLifelineStates(
    List<(String id, LifelineState state)> updates,
  ) => _d1.batch([
    for (final (id, state) in updates) _lifelineStateUpdate(id, state),
  ]);

  // ---------------------------------------------------------------- intake

  /// Default statement limit per D1 batch when recording intake decisions.
  static const maxIntakeBatchStatements = 40;

  /// Loads seen links and study keys for an intake run in one D1 batch.
  Future<IntakeState> intakeState() async {
    final cutoff = formatWireInstant(
      _now().subtract(const Duration(days: 180)),
    );
    final results = await _d1.batchQuery([
      (
        'SELECT canonical_url FROM seen_urls WHERE first_seen_at >= ?',
        [cutoff],
      ),
      const ('SELECT cluster_key FROM candidates', []),
    ]);
    return (
      seenUrls: {for (final row in results[0]) row['canonical_url']! as String},
      studyKeys: {for (final row in results[1]) row['cluster_key']! as String},
    );
  }

  /// Links seen in the last 180 days. Older stories are stale anyway.
  Future<Set<String>> seenUrls() async {
    final cutoff = formatWireInstant(
      _now().subtract(const Duration(days: 180)),
    );
    return {
      for (final row in await _d1.query(
        'SELECT canonical_url FROM seen_urls WHERE first_seen_at >= ?',
        [cutoff],
      ))
        row['canonical_url']! as String,
    };
  }

  /// Every study or story that ever passed the first gate.
  Future<Set<String>> studyKeys() async => {
    for (final row in await _d1.query('SELECT cluster_key FROM candidates'))
      row['cluster_key']! as String,
  };

  /// Puts a story that passed the first gate in line for triage.
  Future<void> queue(SourceCandidate story) =>
      _d1.batch(_queueStatements(story, _clock().instant));

  /// Remembers a story that a rule turned away, so it is not read again.
  Future<void> reject(SourceCandidate story, String reason) => _d1.batch([
    _seen(story, CandidateStatus.rejected.name, reason, _clock().instant),
  ]);

  /// Writes queued and rejected intake decisions in chunked D1 batches.
  Future<void> recordIntake(
    List<IntakeDecision> decisions, {
    int maxStatementsPerBatch = maxIntakeBatchStatements,
  }) async {
    if (decisions.isEmpty) return;
    assert(maxStatementsPerBatch >= 2, 'a queued story needs two statements');
    final instant = _clock().instant;
    final chunk = <Statement>[];
    for (final decision in decisions) {
      final reason = decision.rejectReason;
      final statements = reason != null
          ? [
              _seen(
                decision.story,
                CandidateStatus.rejected.name,
                reason,
                instant,
              ),
            ]
          : _queueStatements(decision.story, instant);
      if (chunk.length + statements.length > maxStatementsPerBatch &&
          chunk.isNotEmpty) {
        await _d1.batch(chunk);
        chunk.clear();
      }
      chunk.addAll(statements);
    }
    if (chunk.isNotEmpty) {
      await _d1.batch(chunk);
    }
  }

  List<Statement> _queueStatements(SourceCandidate story, String instant) => [
    _seen(story, CandidateStatus.pending.name, null, instant),
    (
      'INSERT OR IGNORE INTO candidates (cluster_key, source_id, url, title, '
          'published_on, source_text, license_tier, pipeline_status, '
          "decision_at) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', ?)",
      [
        _key(story),
        story.sourceId,
        story.url,
        story.title,
        formatWireDate(story.publishedOn),
        // Everything a later step needs travels with the text, and goes when
        // the text goes.
        jsonEncode({
          'text': story.text,
          'publisher': story.publisher,
          'kind': story.kind.name,
          'types': story.publicationTypes,
          'doi': story.doi,
        }),
        story.licenseTier,
        instant,
      ],
    ),
  ];

  Statement _seen(
    SourceCandidate story,
    String status,
    String? reason,
    String instant,
  ) {
    final url = SourceRules.canonicalUrl(story.url);
    return (
      'INSERT INTO seen_urls (url_hash, source_id, canonical_url, '
          'first_seen_at, status, drop_reason) VALUES (?, ?, ?, ?, ?, ?) '
          'ON CONFLICT(url_hash) DO UPDATE SET status = excluded.status, '
          'drop_reason = excluded.drop_reason',
      [
        AudioDigest.sha256Hex(utf8.encode(url)),
        story.sourceId,
        url,
        instant,
        status,
        reason,
      ],
    );
  }

  static String _key(SourceCandidate story) =>
      SourceRules.studyKey(title: story.title, doi: story.doi);

  /// Stories at [status] that still have their text, newest first.
  Future<List<SourceCandidate>> stories(CandidateStatus status) async => [
    for (final row in await _d1.query(
      'SELECT * FROM candidates WHERE pipeline_status = ? '
      'AND source_text IS NOT NULL ORDER BY published_on DESC, cluster_key',
      [status.name],
    ))
      _story(row),
  ];

  static SourceCandidate _story(Map<String, Object?> row) {
    final kept =
        jsonDecode(row['source_text']! as String) as Map<String, Object?>;
    return SourceCandidate(
      sourceId: row['source_id']! as String,
      url: row['url']! as String,
      title: row['title']! as String,
      text: kept['text']! as String,
      publisher: kept['publisher']! as String,
      publishedOn: DateTime.parse('${row['published_on']}T00:00:00Z'),
      kind: SourceKind.values.byName(kept['kind']! as String),
      publicationTypes: (kept['types']! as List<Object?>).cast<String>(),
      doi: kept['doi'] as String?,
      licenseTier: row['license_tier']! as String,
    );
  }

  static Statement _updateCandidateStatement(
    SourceCandidate story,
    CandidateStatus status,
    String instant,
  ) => (
    'UPDATE candidates SET pipeline_status = ?, decision_at = ? '
        'WHERE cluster_key = ?',
    [status.name, instant, _key(story)],
  );

  /// Max candidate decisions per D1 batch (two statements each).
  static const maxDecisionsPerBatch = 25;

  /// Moves a story on, and notes why.
  Future<void> decide(
    SourceCandidate story,
    CandidateStatus status, {
    String? reason,
  }) {
    final instant = _clock().instant;
    return _d1.batch([
      _updateCandidateStatement(story, status, instant),
      _seen(story, status.name, reason, instant),
    ]);
  }

  /// Moves many stories on in chunked atomic batches with one shared timestamp.
  Future<void> decideMany(List<CandidateDecision> decisions) async {
    if (decisions.isEmpty) return;
    final instant = _clock().instant;
    for (var i = 0; i < decisions.length; i += maxDecisionsPerBatch) {
      final end = i + maxDecisionsPerBatch < decisions.length
          ? i + maxDecisionsPerBatch
          : decisions.length;
      await _d1.batch([
        for (var j = i; j < end; j++) ...[
          _updateCandidateStatement(
            decisions[j].story,
            decisions[j].status,
            instant,
          ),
          _seen(
            decisions[j].story,
            decisions[j].status.name,
            decisions[j].reason,
            instant,
          ),
        ],
      ]);
    }
  }

  /// Deletes borrowed text 14 days after the last decision about it, and
  /// returns how many texts went. Public domain text may stay.
  Future<int> purgeSourceText() async {
    final t = _now();
    return (await _d1.query(
      'UPDATE candidates SET source_text = NULL, source_text_purged_at = ?, '
      "pipeline_status = CASE pipeline_status WHEN 'pending' THEN 'rejected' "
      'ELSE pipeline_status END '
      "WHERE source_text IS NOT NULL AND license_tier != 'public_domain' "
      'AND decision_at < ? RETURNING cluster_key',
      [
        formatWireInstant(t),
        formatWireInstant(t.subtract(const Duration(days: 14))),
      ],
    )).length;
  }

  // -------------------------------------------------------- published items

  static const _cardKind = 'weekly_drop';

  static Statement _saveCardStatement({
    required String id,
    required String editionDate,
    required Map<String, Object?> card,
    required Map<String, Object?> audit,
    required ItemStatus status,
    required String instant,
  }) => (
    'INSERT OR REPLACE INTO published_items (item_id, item_kind, '
        'edition_date, item_json, audit_json, status, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
    [
      id,
      _cardKind,
      editionDate,
      jsonEncode(card),
      jsonEncode(audit),
      status.name,
      instant,
    ],
  );

  /// Saves a finished card.
  Future<void> saveCard({
    required String id,
    required String editionDate,
    required Map<String, Object?> card,
    required Map<String, Object?> audit,
    required ItemStatus status,
  }) {
    final (sql, params) = _saveCardStatement(
      id: id,
      editionDate: editionDate,
      card: card,
      audit: audit,
      status: status,
      instant: _clock().instant,
    );
    return _d1.query(sql, params);
  }

  /// Saves a finished card and records the candidate decision in one atomic
  /// batch.
  Future<void> saveCardAndDecide({
    required String id,
    required String editionDate,
    required Map<String, Object?> card,
    required Map<String, Object?> audit,
    required ItemStatus itemStatus,
    required SourceCandidate story,
    required CandidateStatus candidateStatus,
    String? reason,
  }) {
    final instant = _clock().instant;
    return _d1.batch([
      _saveCardStatement(
        id: id,
        editionDate: editionDate,
        card: card,
        audit: audit,
        status: itemStatus,
        instant: instant,
      ),
      _updateCandidateStatement(story, candidateStatus, instant),
      _seen(story, candidateStatus.name, reason, instant),
    ]);
  }

  static const _activeCardsSql =
      "SELECT item_json FROM published_items WHERE status = 'active' "
      'AND item_kind = ? AND edition_date >= ? '
      'ORDER BY edition_date DESC, updated_at DESC, item_id';

  static List<Map<String, Object?>> _parseActiveCards(
    List<Map<String, Object?>> rows,
  ) => [
    for (final row in rows)
      jsonDecode(row['item_json']! as String) as Map<String, Object?>,
  ];

  /// Active cards from [since] on, newest first.
  Future<List<Map<String, Object?>>> activeCards({
    required String since,
  }) async =>
      _parseActiveCards(await _d1.query(_activeCardsSql, [_cardKind, since]));

  /// The active card with this id, or null.
  Future<Map<String, Object?>?> card(String id) async {
    final rows = await _d1.query(
      "SELECT item_json FROM published_items WHERE status = 'active' "
      'AND item_kind = ? AND item_id = ?',
      [_cardKind, id],
    );
    return rows.isEmpty
        ? null
        : jsonDecode(rows.single['item_json']! as String)
              as Map<String, Object?>;
  }

  /// Replaces the text of a card.
  Future<void> replaceCard(String id, Map<String, Object?> card) => _d1.query(
    'UPDATE published_items SET item_json = ?, updated_at = ? '
    'WHERE item_id = ?',
    [jsonEncode(card), _clock().instant, id],
  );

  /// Puts a card from a trial run live, dated today. Returns false for any
  /// other card: a card that failed an audit has no way in.
  Future<bool> promote(String id) async {
    final (:instant, :day, month: _) = _clock();
    return (await _d1.query(
      "UPDATE published_items SET status = 'active', edition_date = ?, "
      "updated_at = ? WHERE item_id = ? AND status = 'shadow' "
      'RETURNING item_id',
      [day, instant, id],
    )).isNotEmpty;
  }

  /// Takes anything with an id out of every future edition.
  Future<void> retire(String id) {
    final (:instant, :day, month: _) = _clock();
    return _d1.query(
      'INSERT INTO published_items (item_id, item_kind, edition_date, '
      "item_json, audit_json, status, updated_at) VALUES (?, 'retired', ?, "
      "'{}', '{}', 'retired', ?) ON CONFLICT(item_id) DO UPDATE SET "
      "status = 'retired', updated_at = excluded.updated_at",
      [id, day, instant],
    );
  }

  static const _retiredIdsSql =
      "SELECT item_id FROM published_items WHERE status = 'retired' "
      'ORDER BY item_id';

  static List<String> _parseRetiredIds(List<Map<String, Object?>> rows) => [
    for (final row in rows) row['item_id']! as String,
  ];

  /// Every retired id.
  Future<List<String>> retiredIds() async =>
      _parseRetiredIds(await _d1.query(_retiredIdsSql));

  // ----------------------------------------------------------------- audio

  /// The current clip of each reset.
  Future<Map<String, AudioRecord>> audio() async => {
    for (final row in await _d1.query('SELECT * FROM audio_assets'))
      row['reset_id']! as String: AudioRecord.fromRow(row),
  };

  static const _saveAudioSql =
      'INSERT INTO audio_assets (clip_id, reset_id, version, sha256, filename, '
      'bytes, duration_seconds, voice_id, transcript_sha256, uploaded_at) '
      'VALUES (?, ?, 1, ?, ?, CAST(? AS INTEGER), CAST(? AS INTEGER), ?, ?, ?) '
      'ON CONFLICT(clip_id) DO UPDATE SET version = audio_assets.version + 1, '
      'sha256 = excluded.sha256, filename = excluded.filename, '
      'bytes = excluded.bytes, duration_seconds = excluded.duration_seconds, '
      'voice_id = excluded.voice_id, '
      'transcript_sha256 = excluded.transcript_sha256, '
      'uploaded_at = excluded.uploaded_at';

  static Statement _saveAudioStatement(AudioRecord clip, String instant) => (
    _saveAudioSql,
    [
      clip.resetId,
      clip.resetId,
      clip.sha256,
      clip.fileName,
      '${clip.bytes}',
      '${clip.durationSeconds}',
      clip.voiceId,
      clip.transcriptSha256,
      instant,
    ],
  );

  /// Saves a clip. A new recording replaces the old one.
  Future<void> saveAudio(AudioRecord clip) {
    final (sql, params) = _saveAudioStatement(clip, _clock().instant);
    return _d1.query(sql, params);
  }

  /// Saves multiple clips in one atomic D1 batch.
  Future<void> saveAudios(List<AudioRecord> clips) {
    if (clips.isEmpty) return Future<void>.value();
    final instant = _clock().instant;
    return _d1.batch([
      for (final clip in clips) _saveAudioStatement(clip, instant),
    ]);
  }

  // -------------------------------------------------------------- editions

  static const _lastPublishedAtSql =
      'SELECT MAX(published_at) AS at FROM editions';

  static DateTime? _parseLastPublishedAt(List<Map<String, Object?>> rows) {
    if (rows.length != 1) {
      throw const D1Unavailable('unreadable reply');
    }
    return switch (rows.single['at']) {
      final String at => DateTime.parse(at),
      _ => null,
    };
  }

  /// When the newest edition went out, or null before the first one.
  Future<DateTime?> lastPublishedAt() async =>
      _parseLastPublishedAt(await _d1.query(_lastPublishedAtSql));

  /// Reads all state needed to assemble and verify an edition in one D1 batch.
  Future<PublishSnapshot> publishSnapshot({required String cardsSince}) async {
    final results = await _d1.batchQuery([
      (_lastPublishedAtSql, const []),
      (_retiredIdsSql, const []),
      (_lifelineStatesSql, const []),
      (_activeCardsSql, [_cardKind, cardsSince]),
    ]);
    return (
      lastPublishedAt: _parseLastPublishedAt(results[0]),
      retiredIds: _parseRetiredIds(results[1]),
      lifelineStates: _parseLifelineStates(results[2]),
      activeCards: _parseActiveCards(results[3]),
    );
  }

  static const _saveEditionSql =
      'INSERT OR REPLACE INTO editions (edition_date, published_at, key_id, '
      'payload_sha256, envelope_json) VALUES (?, ?, ?, ?, ?)';

  static Statement _saveEditionStatement({
    required String editionDate,
    required DateTime publishedAt,
    required String keyId,
    required String payloadSha256,
    required String envelope,
  }) => (
    _saveEditionSql,
    [
      editionDate,
      formatWireInstant(publishedAt),
      keyId,
      payloadSha256,
      envelope,
    ],
  );

  /// Saves a signed edition.
  Future<void> saveEdition({
    required String editionDate,
    required DateTime publishedAt,
    required String keyId,
    required String payloadSha256,
    required String envelope,
  }) {
    final (sql, params) = _saveEditionStatement(
      editionDate: editionDate,
      publishedAt: publishedAt,
      keyId: keyId,
      payloadSha256: payloadSha256,
      envelope: envelope,
    );
    return _d1.query(sql, params);
  }

  /// Saves [clips] and the signed edition together in one atomic D1 batch.
  Future<void> savePublishedEdition({
    required List<AudioRecord> clips,
    required String editionDate,
    required DateTime publishedAt,
    required String keyId,
    required String payloadSha256,
    required String envelope,
  }) {
    final instant = _clock().instant;
    return _d1.batch([
      for (final clip in clips) _saveAudioStatement(clip, instant),
      _saveEditionStatement(
        editionDate: editionDate,
        publishedAt: publishedAt,
        keyId: keyId,
        payloadSha256: payloadSha256,
        envelope: envelope,
      ),
    ]);
  }

  Future<int> _count(String sql, List<String?> params) async =>
      (await _d1.query(sql, params)).single['n']! as int;
}

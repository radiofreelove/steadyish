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

  String get _instant => formatWireInstant(_now());
  String get _day => formatWireDate(_now());
  String get _month => _day.substring(0, 7);

  // ---------------------------------------------------------------- runs

  /// Notes that a run started.
  Future<void> startRun(String runId, String jobType) => _d1.query(
    'INSERT INTO pipeline_runs (run_id, job_type, started_at, status, '
    "counts_json) VALUES (?, ?, ?, 'running', '{}')",
    [runId, jobType, _instant],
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
    [_instant, status, jsonEncode(counts), problem, runId],
  );

  // ---------------------------------------------------------- spend ledger

  /// What was spent today and this month, in UTC.
  Future<SpendTotals> spendTotals() async {
    final row = (await _d1.query(
      'SELECT COALESCE(SUM(CASE WHEN utc_day = ? THEN cost_micro_usd END), 0) '
      'AS today, COALESCE(SUM(cost_micro_usd), 0) AS month '
      'FROM ai_spend_ledger WHERE utc_month = ?',
      [_day, _month],
    )).single;
    return (today: row['today']! as int, month: row['month']! as int);
  }

  /// Writes the worst case into the ledger before a call goes out.
  ///
  /// One statement both checks the caps and writes the row, so two runs can
  /// never slip under a cap together. Returns null when a cap says no.
  Future<int?> reserveSpend({
    required String runId,
    required String stage,
    required String modelId,
    required int worstCaseMicroUsd,
    required int dayCapMicroUsd,
    required int monthCapMicroUsd,
  }) async {
    final rows = await _d1.query(
      'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
      'stage, model_id, store_flag, input_tokens, output_tokens, '
      'thought_tokens, cost_micro_usd, status, created_at) '
      "SELECT ?, ?, ?, 'google_gemini', ?, ?, 0, 0, 0, 0, "
      "CAST(? AS INTEGER), 'reserved', ? "
      'WHERE (SELECT COALESCE(SUM(cost_micro_usd), 0) FROM ai_spend_ledger '
      'WHERE utc_day = ?) + CAST(? AS INTEGER) <= CAST(? AS INTEGER) '
      'AND (SELECT COALESCE(SUM(cost_micro_usd), 0) FROM ai_spend_ledger '
      'WHERE utc_month = ?) + CAST(? AS INTEGER) <= CAST(? AS INTEGER) '
      'RETURNING id',
      [
        _month,
        _day,
        runId,
        stage,
        modelId,
        '$worstCaseMicroUsd',
        _instant,
        _day,
        '$worstCaseMicroUsd',
        '$dayCapMicroUsd',
        _month,
        '$worstCaseMicroUsd',
        '$monthCapMicroUsd',
      ],
    );
    return rows.firstOrNull?['id'] as int?;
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

  /// Calls made today for [stage]. Refused calls do not count.
  Future<int> callsToday(String stage) => _count(
    'SELECT COUNT(*) AS n FROM ai_spend_ledger '
    "WHERE utc_day = ? AND stage = ? AND status != 'refused'",
    [_day, stage],
  );

  /// Calls made in one run for [stage]. Refused calls do not count.
  Future<int> callsInRun(String runId, String stage) => _count(
    'SELECT COUNT(*) AS n FROM ai_spend_ledger '
    "WHERE run_id = ? AND stage = ? AND status != 'refused'",
    [runId, stage],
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
    [_day],
  );

  /// Auditor calls made today for [stage].
  Future<int> auditsToday(String stage) => _count(
    'SELECT COUNT(*) AS n FROM neuron_ledger WHERE utc_day = ? AND stage = ?',
    [_day, stage],
  );

  /// Writes the worst case before an auditor call, or returns null when that
  /// would pass [dayCap].
  Future<int?> reserveNeurons({
    required String runId,
    required String stage,
    required String modelId,
    required int worstCase,
    required int dayCap,
  }) async {
    final rows = await _d1.query(
      'INSERT INTO neuron_ledger (utc_day, run_id, stage, model_id, '
      'input_tokens, output_tokens, neurons_used, created_at) '
      'SELECT ?, ?, ?, ?, 0, 0, CAST(? AS INTEGER), ? '
      'WHERE (SELECT COALESCE(SUM(neurons_used), 0) FROM neuron_ledger '
      'WHERE utc_day = ?) + CAST(? AS INTEGER) <= CAST(? AS INTEGER) '
      'RETURNING id',
      [
        _day,
        runId,
        stage,
        modelId,
        '$worstCase',
        _instant,
        _day,
        '$worstCase',
        '$dayCap',
      ],
    );
    return rows.firstOrNull?['id'] as int?;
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

  /// What live checks learned, by program.
  Future<Map<String, LifelineState>> lifelineStates() async => {
    for (final row in await _d1.query(
      'SELECT id, live_status, status_note, consecutive_fetch_failures, '
      'last_checked_at FROM lifelines',
    ))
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

  /// Saves what a live check learned.
  Future<void> saveLifelineState(String id, LifelineState state) => _d1.query(
    'UPDATE lifelines SET live_status = ?, status_note = ?, '
    'consecutive_fetch_failures = CAST(? AS INTEGER), last_checked_at = ? '
    'WHERE id = ?',
    [
      state.status.wire,
      state.note,
      '${state.failures}',
      formatWireInstant(state.lastCheckedAt),
      id,
    ],
  );

  // ---------------------------------------------------------------- intake

  /// Links seen in the last 180 days. Older stories are stale anyway.
  Future<Set<String>> seenUrls() async => {
    for (final row in await _d1.query(
      'SELECT canonical_url FROM seen_urls WHERE first_seen_at >= ?',
      [formatWireInstant(_now().subtract(const Duration(days: 180)))],
    ))
      row['canonical_url']! as String,
  };

  /// Every study or story that ever passed the first gate.
  Future<Set<String>> studyKeys() async => {
    for (final row in await _d1.query('SELECT cluster_key FROM candidates'))
      row['cluster_key']! as String,
  };

  /// Remembers a link and why it was kept or dropped.
  Future<void> markSeen({
    required String url,
    required String sourceId,
    required String status,
    String? reason,
  }) => _d1.query(
    'INSERT OR IGNORE INTO seen_urls (url_hash, source_id, canonical_url, '
    'first_seen_at, status, drop_reason) VALUES (?, ?, ?, ?, ?, ?)',
    [
      AudioDigest.sha256Hex(utf8.encode(url)),
      sourceId,
      url,
      _instant,
      status,
      reason,
    ],
  );

  /// Saves a story that passed the first gate.
  Future<void> saveCandidate(CandidateRecord c) => _d1.query(
    'INSERT OR IGNORE INTO candidates (cluster_key, source_id, url, title, '
    'published_on, source_text, license_tier, pipeline_status, decision_at) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      c.key,
      c.sourceId,
      c.url,
      c.title,
      c.publishedOn,
      c.sourceText,
      c.licenseTier,
      c.status.name,
      _instant,
    ],
  );

  /// Stories at [status], newest first.
  Future<List<CandidateRecord>> candidates(CandidateStatus status) async => [
    for (final row in await _d1.query(
      'SELECT * FROM candidates WHERE pipeline_status = ? '
      'ORDER BY published_on DESC, cluster_key',
      [status.name],
    ))
      CandidateRecord.fromRow(row),
  ];

  /// Moves a story on.
  Future<void> decide(String key, CandidateStatus status) => _d1.query(
    'UPDATE candidates SET pipeline_status = ?, decision_at = ? '
    'WHERE cluster_key = ?',
    [status.name, _instant, key],
  );

  /// Deletes borrowed text 14 days after the last decision about it, and
  /// returns how many texts went. Public domain text may stay.
  Future<int> purgeSourceText() async => (await _d1.query(
    'UPDATE candidates SET source_text = NULL, source_text_purged_at = ? '
    "WHERE source_text IS NOT NULL AND license_tier != 'public_domain' "
    'AND decision_at < ? RETURNING cluster_key',
    [_instant, formatWireInstant(_now().subtract(const Duration(days: 14)))],
  )).length;

  // -------------------------------------------------------- published items

  /// Saves an item that passed every gate.
  Future<void> saveItem({
    required String id,
    required String kind,
    required String editionDate,
    required Map<String, Object?> item,
    required Map<String, Object?> audit,
  }) => _d1.query(
    'INSERT INTO published_items (item_id, item_kind, edition_date, item_json, '
    "audit_json, status, updated_at) VALUES (?, ?, ?, ?, ?, 'active', ?) "
    'ON CONFLICT(item_id) DO UPDATE SET item_json = excluded.item_json, '
    'audit_json = excluded.audit_json, updated_at = excluded.updated_at',
    [id, kind, editionDate, jsonEncode(item), jsonEncode(audit), _instant],
  );

  /// Active items of [kind] from [since] on, newest first.
  Future<List<Map<String, Object?>>> activeItems(
    String kind, {
    required String since,
  }) async => [
    for (final row in await _d1.query(
      "SELECT item_json FROM published_items WHERE status = 'active' "
      'AND item_kind = ? AND edition_date >= ? '
      'ORDER BY edition_date DESC, updated_at DESC, item_id',
      [kind, since],
    ))
      jsonDecode(row['item_json']! as String) as Map<String, Object?>,
  ];

  /// Takes anything with an id out of every future edition.
  Future<void> retire(String id, {required String kind}) => _d1.query(
    'INSERT INTO published_items (item_id, item_kind, edition_date, item_json, '
    "audit_json, status, updated_at) VALUES (?, ?, ?, '{}', '{}', 'retired', "
    "?) ON CONFLICT(item_id) DO UPDATE SET status = 'retired', "
    'updated_at = excluded.updated_at',
    [id, kind, _day, _instant],
  );

  /// Every retired id.
  Future<List<String>> retiredIds() async => [
    for (final row in await _d1.query(
      "SELECT item_id FROM published_items WHERE status = 'retired' "
      'ORDER BY item_id',
    ))
      row['item_id']! as String,
  ];

  // ----------------------------------------------------------------- audio

  /// The current clip of each reset.
  Future<Map<String, AudioRecord>> audio() async => {
    for (final row in await _d1.query('SELECT * FROM audio_assets'))
      row['reset_id']! as String: AudioRecord.fromRow(row),
  };

  /// Saves a clip. A new recording replaces the old one.
  Future<void> saveAudio(AudioRecord clip) => _d1.query(
    'INSERT INTO audio_assets (clip_id, reset_id, version, sha256, filename, '
    'bytes, duration_seconds, voice_id, transcript_sha256, uploaded_at) '
    'VALUES (?, ?, 1, ?, ?, CAST(? AS INTEGER), CAST(? AS INTEGER), ?, ?, ?) '
    'ON CONFLICT(clip_id) DO UPDATE SET version = audio_assets.version + 1, '
    'sha256 = excluded.sha256, filename = excluded.filename, '
    'bytes = excluded.bytes, duration_seconds = excluded.duration_seconds, '
    'voice_id = excluded.voice_id, '
    'transcript_sha256 = excluded.transcript_sha256, '
    'uploaded_at = excluded.uploaded_at',
    [
      clip.resetId,
      clip.resetId,
      clip.sha256,
      clip.fileName,
      '${clip.bytes}',
      '${clip.durationSeconds}',
      clip.voiceId,
      clip.transcriptSha256,
      _instant,
    ],
  );

  // -------------------------------------------------------------- editions

  /// When the newest edition went out, or null before the first one.
  Future<DateTime?> lastPublishedAt() async {
    final row = (await _d1.query(
      'SELECT MAX(published_at) AS at FROM editions',
    )).single;
    return switch (row['at']) {
      final String at => DateTime.parse(at),
      _ => null,
    };
  }

  /// Saves a signed edition.
  Future<void> saveEdition({
    required String editionDate,
    required DateTime publishedAt,
    required String keyId,
    required String payloadSha256,
    required String envelope,
  }) => _d1.query(
    'INSERT OR REPLACE INTO editions (edition_date, published_at, key_id, '
    'payload_sha256, envelope_json) VALUES (?, ?, ?, ?, ?)',
    [
      editionDate,
      formatWireInstant(publishedAt),
      keyId,
      payloadSha256,
      envelope,
    ],
  );

  Future<int> _count(String sql, List<String?> params) async =>
      (await _d1.query(sql, params)).single['n']! as int;
}

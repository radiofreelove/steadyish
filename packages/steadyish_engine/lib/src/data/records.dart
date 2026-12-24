import 'package:steadyish_core/steadyish_core.dart';

/// What the engine has spent so far.
typedef SpendTotals = ({int today, int month});

/// One line of a spend report.
final class StageSpend {
  /// Creates a line.
  const StageSpend({
    required this.modelId,
    required this.stage,
    required this.calls,
    required this.costMicroUsd,
  });

  /// Model that was called.
  final String modelId;

  /// What for.
  final String stage;

  /// How many calls counted.
  final int calls;

  /// Total cost, with unsettled calls at their worst case.
  final int costMicroUsd;
}

/// What the last live check learned about a program.
final class LifelineState {
  /// Creates a state.
  const LifelineState({
    required this.status,
    required this.note,
    required this.failures,
    required this.lastCheckedAt,
  });

  /// Status to show.
  final LiveStatus status;

  /// One sentence about it.
  final String note;

  /// Dead links in a row.
  final int failures;

  /// Last time we actually saw the page.
  final DateTime lastCheckedAt;
}

/// Where a candidate stands.
enum CandidateStatus {
  /// Waiting for triage.
  pending,

  /// Dropped by a rule or by triage.
  rejected,

  /// Held because an auditor objected or a check failed.
  quarantined,

  /// Passed every gate but not live yet.
  approved,

  /// Live in an edition.
  published,
}

/// One story that passed the first gate.
final class CandidateRecord {
  /// Creates a record.
  const CandidateRecord({
    required this.key,
    required this.sourceId,
    required this.url,
    required this.title,
    required this.publishedOn,
    required this.sourceText,
    required this.licenseTier,
    required this.status,
  });

  /// Reads a database row.
  factory CandidateRecord.fromRow(Map<String, Object?> row) => CandidateRecord(
    key: row['cluster_key']! as String,
    sourceId: row['source_id']! as String,
    url: row['url']! as String,
    title: row['title']! as String,
    publishedOn: row['published_on']! as String,
    sourceText: row['source_text'] as String? ?? '',
    licenseTier: row['license_tier']! as String,
    status: CandidateStatus.values.byName(row['pipeline_status']! as String),
  );

  /// Study or story, however many links lead to it.
  final String key;

  /// Source that found it.
  final String sourceId;

  /// Link to the original.
  final String url;

  /// Title as published.
  final String title;

  /// Publication day.
  final String publishedOn;

  /// Text we were given. Deleted after 14 days unless it is public domain.
  final String sourceText;

  /// How much of the text we may keep.
  final String licenseTier;

  /// Where it stands.
  final CandidateStatus status;
}

/// One recorded clip.
final class AudioRecord {
  /// Creates a record.
  const AudioRecord({
    required this.resetId,
    required this.sha256,
    required this.bytes,
    required this.durationSeconds,
    required this.voiceId,
    required this.transcriptSha256,
  });

  /// Reads a database row.
  factory AudioRecord.fromRow(Map<String, Object?> row) => AudioRecord(
    resetId: row['reset_id']! as String,
    sha256: row['sha256']! as String,
    bytes: row['bytes']! as int,
    durationSeconds: row['duration_seconds']! as int,
    voiceId: row['voice_id']! as String,
    transcriptSha256: row['transcript_sha256']! as String,
  );

  /// Reset the clip belongs to.
  final String resetId;

  /// Digest of the file.
  final String sha256;

  /// Size of the file.
  final int bytes;

  /// Length.
  final int durationSeconds;

  /// Voice and direction.
  final String voiceId;

  /// Digest of the words that were spoken.
  final String transcriptSha256;

  /// Name of the file, which carries its digest.
  String get fileName => '$resetId.${sha256.substring(0, 12)}.m4a';

  /// The clip as the wire format describes it.
  AudioAsset toAsset() => AudioAsset(
    url: AudioAsset.urlFor(clipId: resetId, sha256: sha256),
    sha256: sha256,
    durationSeconds: durationSeconds,
    bytes: bytes,
    voiceId: voiceId,
    codec: WireLimits.audioCodec,
  );
}

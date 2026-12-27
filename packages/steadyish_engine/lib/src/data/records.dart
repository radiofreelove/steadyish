import 'package:steadyish_core/steadyish_core.dart';

/// What the engine has spent so far.
typedef SpendTotals = ({int today, int month});

/// Pre-flight spend counters and optional reservation id from one batch.
typedef SpendReservation = ({
  int today,
  int month,
  int callsToday,
  int clipsInRun,
  int? id,
});

/// Pre-flight neuron counters and optional reservation id from one batch.
typedef NeuronReservation = ({int usedToday, int auditsToday, int? id});

/// One candidate decision to persist in a batch.
typedef CandidateDecision = ({
  SourceCandidate story,
  CandidateStatus status,
  String? reason,
});

/// State needed to assemble and verify a new edition, read in one D1 batch.
typedef PublishSnapshot = ({
  DateTime? lastPublishedAt,
  List<String> retiredIds,
  Map<String, LifelineState> lifelineStates,
  List<Map<String, Object?>> activeCards,
});

/// Deduplication state loaded at the start of an intake run.
typedef IntakeState = ({Set<String> seenUrls, Set<String> studyKeys});

/// One intake decision ready to be written in a batch.
final class IntakeDecision {
  /// Queues [story] for triage.
  const IntakeDecision.queue(this.story) : rejectReason = null;

  /// Turns [story] away for [rejectReason].
  const IntakeDecision.reject(this.story, String this.rejectReason);

  /// Story that was checked.
  final SourceCandidate story;

  /// Why the story was turned away, or null when it is queued.
  final String? rejectReason;
}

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

/// Where a finished card stands.
enum ItemStatus {
  /// In every new edition.
  active,

  /// Passed every gate in a trial run. A person may promote it.
  shadow,

  /// Failed an audit. Kept so a person can see why, and never shown.
  quarantined,

  /// Taken out by a person or by a retraction.
  retired,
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

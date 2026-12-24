/// Result of comparing a new edition with the last one shown.
enum WatermarkDecision {
  /// Newer than anything seen. Show it.
  accept,

  /// Exactly the edition already on the device.
  unchanged,

  /// Older, or a different document with the same time. Refuse it.
  stale,

  /// Dated too far ahead. Accepting it would block every later edition.
  fromTheFuture,
}

/// Stops an old, validly signed edition from replacing a newer one.
final class WatermarkGuard {
  /// Creates a guard. With no arguments it accepts any edition that is not
  /// dated in the future, which is right for a first launch.
  const WatermarkGuard({this.lastPublishedAt, this.lastPayloadSha256});

  /// How far ahead of the device clock an edition may be dated.
  static const futureTolerance = Duration(hours: 48);

  /// Signing time of the last edition shown.
  final DateTime? lastPublishedAt;

  /// Digest of the last payload shown.
  final String? lastPayloadSha256;

  /// Judges an edition signed at [publishedAt] with digest [payloadSha256].
  WatermarkDecision evaluate({
    required DateTime publishedAt,
    required String payloadSha256,
    required DateTime now,
  }) {
    if (publishedAt.isAfter(now.add(futureTolerance))) {
      return WatermarkDecision.fromTheFuture;
    }
    final last = lastPublishedAt;
    if (last == null || publishedAt.isAfter(last)) {
      return WatermarkDecision.accept;
    }
    return publishedAt.isAtSameMomentAs(last) &&
            payloadSha256 == lastPayloadSha256
        ? WatermarkDecision.unchanged
        : WatermarkDecision.stale;
  }
}

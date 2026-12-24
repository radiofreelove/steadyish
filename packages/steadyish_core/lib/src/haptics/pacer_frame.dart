import 'haptic_pattern.dart';

/// Where a pacing pattern is at one instant.
///
/// The haptics, the ring and the words all read this one clock.
final class PacerFrame {
  const PacerFrame._({
    required this.phase,
    required this.breath,
    required this.phaseProgressMilli,
    required this.turnMilli,
    required this.finished,
  });

  /// Finds the frame [elapsedMs] after the start of [pattern].
  factory PacerFrame.at(HapticPattern pattern, int elapsedMs) {
    final last = pattern.totalMs - 1;
    final clock = elapsedMs < 0 ? 0 : (elapsedMs > last ? last : elapsedMs);
    final inTurn = clock % pattern.cycleMs;
    var start = 0;
    for (final (phase, ms) in [
      (HapticPhase.inhale, pattern.inhaleMs),
      (HapticPhase.topUp, pattern.topUpInhaleMs),
      (HapticPhase.exhale, pattern.exhaleMs),
      (HapticPhase.pause, pattern.pauseMs),
    ]) {
      if (inTurn < start + ms) {
        return PacerFrame._(
          phase: phase,
          breath: clock ~/ pattern.cycleMs + 1,
          phaseProgressMilli: (inTurn - start) * 1000 ~/ ms,
          turnMilli: inTurn * 1000 ~/ pattern.cycleMs,
          finished: elapsedMs > last,
        );
      }
      start += ms;
    }
    throw ArgumentError.value(pattern, 'pattern', 'has no length');
  }

  /// Part of the breath.
  final HapticPhase phase;

  /// Which breath, counting from 1.
  final int breath;

  /// How far through the phase, in thousandths.
  final int phaseProgressMilli;

  /// How far round the ring, in thousandths of a turn.
  final int turnMilli;

  /// True once the last breath is over.
  final bool finished;
}

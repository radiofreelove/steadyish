import 'haptic_pattern.dart';

/// Where a pacing pattern is at one instant.
///
/// The haptics, the stone and the words all read this one clock.
final class PacerFrame {
  const PacerFrame._({
    required this.phase,
    required this.breath,
    required this.phaseProgressMilli,
    required this.fullnessMilli,
    required this.stillMilli,
    required this.finished,
  });

  /// Finds the frame [elapsedMs] after the start of [pattern].
  factory PacerFrame.at(HapticPattern pattern, int elapsedMs) {
    final last = pattern.totalMs - 1;
    final clock = elapsedMs < 0 ? 0 : (elapsedMs > last ? last : elapsedMs);
    final inTurn = clock % pattern.cycleMs;
    final first = pattern.topUpInhaleMs > 0 ? firstInhaleMilli : 1000;
    var start = 0;
    for (final (phase, ms, from, to) in [
      (HapticPhase.inhale, pattern.inhaleMs, 0, first),
      (HapticPhase.topUp, pattern.topUpInhaleMs, first, 1000),
      (HapticPhase.exhale, pattern.exhaleMs, 1000, 0),
      (HapticPhase.pause, pattern.pauseMs, 0, 0),
    ]) {
      if (inTurn < start + ms) {
        final progress = (inTurn - start) * 1000 ~/ ms;
        return PacerFrame._(
          phase: phase,
          breath: clock ~/ pattern.cycleMs + 1,
          phaseProgressMilli: progress,
          fullnessMilli: from + (to - from) * _gently(progress) ~/ 1000,
          stillMilli: to,
          finished: elapsedMs > last,
        );
      }
      start += ms;
    }
    throw ArgumentError.value(pattern, 'pattern', 'has no length');
  }

  /// How far the first inhale fills the stone when a second one follows: six
  /// of its seven steps. The outermost one waits for the second, shorter
  /// breath.
  static const firstInhaleMilli = 857;

  /// Slow at both ends, like a breath.
  static int _gently(int milli) =>
      milli * milli * (3000 - 2 * milli) ~/ 1000000;

  /// Part of the breath.
  final HapticPhase phase;

  /// Which breath, counting from 1.
  final int breath;

  /// How far through the phase, in thousandths.
  final int phaseProgressMilli;

  /// How full the lungs are, in thousandths.
  final int fullnessMilli;

  /// How full they are when this part of the breath ends. With Reduce Motion
  /// the stone goes straight there and stays put.
  final int stillMilli;

  /// True once the last breath is over.
  final bool finished;
}

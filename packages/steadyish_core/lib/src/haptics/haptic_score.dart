import '../design/design_tokens.dart';
import 'haptic_pattern.dart';

/// One long, smooth vibration.
final class HapticSwell {
  /// Creates a swell.
  const HapticSwell({
    required this.startMs,
    required this.durationMs,
    required this.intensityMilli,
    required this.points,
  });

  /// Start, counted from the beginning of the pattern.
  final int startMs;

  /// Length.
  final int durationMs;

  /// Strongest point, in thousandths.
  final int intensityMilli;

  /// Curve as (milliseconds into the swell, level in thousandths of the
  /// strongest point).
  final List<(int, int)> points;
}

/// One soft tap that says "change direction now".
final class HapticTap {
  /// Creates a tap.
  const HapticTap({
    required this.atMs,
    required this.intensityMilli,
    required this.sharpnessMilli,
  });

  /// When, counted from the beginning of the pattern.
  final int atMs;

  /// Strength, in thousandths.
  final int intensityMilli;

  /// Sharpness, in thousandths.
  final int sharpnessMilli;
}

/// A [HapticPattern] written out for a vibration motor.
///
/// Swells and taps stay apart because Core Haptics applies a curve to every
/// event in the same pattern, and that would mute the taps.
final class HapticScore {
  const HapticScore._(this.swells, this.taps);

  /// Shapes [pattern] with [envelope].
  factory HapticScore.build(HapticPattern pattern, HapticEnvelope envelope) {
    final swells = <HapticSwell>[];
    final taps = <HapticTap>[];
    for (final s in HapticTimeline.build(pattern)) {
      final ms = s.durationMs;
      final points = switch (s.phase) {
        HapticPhase.inhale => [
          (0, envelope.inhaleStartMilli),
          (ms ~/ 2, envelope.middleMilli),
          (ms, 1000),
        ],
        HapticPhase.topUp => [(0, envelope.topUpStartMilli), (ms, 1000)],
        HapticPhase.exhale => [
          (0, 1000),
          (ms ~/ 2, envelope.middleMilli),
          (ms, envelope.exhaleEndMilli),
        ],
        HapticPhase.pause => const <(int, int)>[],
      };
      if (points.isEmpty) continue;
      swells.add(
        HapticSwell(
          startMs: s.startMs,
          durationMs: ms,
          intensityMilli: s.peakIntensityMilli,
          points: points,
        ),
      );
      if (s.phase != HapticPhase.topUp) {
        taps.add(
          HapticTap(
            atMs: s.startMs,
            intensityMilli: pattern.intensityMilli * envelope.tapPercent ~/ 100,
            sharpnessMilli: envelope.tapSharpnessMilli,
          ),
        );
      }
    }
    return HapticScore._(swells, taps);
  }

  /// Long vibrations, in order.
  final List<HapticSwell> swells;

  /// Taps, in order.
  final List<HapticTap> taps;
}

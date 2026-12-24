import 'haptic_pattern.dart';

/// One value outside the safe range.
final class HapticIssue {
  /// Creates an issue.
  const HapticIssue(this.field, this.value, this.min, this.max);

  /// Wire name of the field.
  final String field;

  /// Value found.
  final int value;

  /// Lowest allowed value.
  final int min;

  /// Highest allowed value.
  final int max;

  @override
  String toString() => '$field is $value, allowed $min to $max';
}

/// Keeps every pattern gentle: slow, bounded, and never a hard buzz.
abstract final class HapticPatternValidator {
  /// Fewest breaths.
  static const minCycles = 3;

  /// Most breaths.
  static const maxCycles = 24;

  /// Shortest segment.
  static const minSegmentMs = 500;

  /// Longest segment.
  static const maxSegmentMs = 8000;

  /// Weakest peak a thumb can still feel.
  static const minIntensityMilli = 200;

  /// Strongest peak allowed.
  static const maxIntensityMilli = 850;

  /// Returns every problem, or an empty list.
  static List<HapticIssue> validate(HapticPattern p) => [
    ..._range('cycles', p.cycles, minCycles, maxCycles),
    ..._range('inhale_ms', p.inhaleMs, minSegmentMs, maxSegmentMs),
    if (p.topUpInhaleMs != 0)
      ..._range(
        'top_up_inhale_ms',
        p.topUpInhaleMs,
        minSegmentMs,
        maxSegmentMs,
      ),
    ..._range('exhale_ms', p.exhaleMs, minSegmentMs, maxSegmentMs),
    ..._range('pause_ms', p.pauseMs, minSegmentMs, maxSegmentMs),
    ..._range(
      'intensity_milli',
      p.intensityMilli,
      minIntensityMilli,
      maxIntensityMilli,
    ),
  ];

  static Iterable<HapticIssue> _range(
    String field,
    int value,
    int min,
    int max,
  ) sync* {
    if (value < min || value > max) yield HapticIssue(field, value, min, max);
  }
}

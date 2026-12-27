import '../json/json_reader.dart';

/// Timing and strength of one silent pacing pattern.
///
/// Every value is an integer so Dart and Swift agree to the millisecond.
final class HapticPattern {
  /// Creates a pattern. It is not checked until
  /// `HapticPatternValidator.validate` runs.
  const HapticPattern({
    required this.cycles,
    required this.inhaleMs,
    required this.topUpInhaleMs,
    required this.exhaleMs,
    required this.pauseMs,
    required this.intensityMilli,
  });

  /// Reads a pattern without judging its range.
  factory HapticPattern.fromReader(JsonReader r) {
    const max = 1 << 31;
    int read(String key) => r.integer(key, min: -max, max: max);
    return HapticPattern(
      cycles: read('cycles'),
      inhaleMs: read('inhale_ms'),
      topUpInhaleMs: read('top_up_inhale_ms'),
      exhaleMs: read('exhale_ms'),
      pauseMs: read('pause_ms'),
      intensityMilli: read('intensity_milli'),
    );
  }

  /// Breaths in the pattern.
  final int cycles;

  /// First inhale, in milliseconds.
  final int inhaleMs;

  /// Second short inhale, or 0 for none.
  final int topUpInhaleMs;

  /// Exhale, in milliseconds.
  final int exhaleMs;

  /// Rest after the exhale, in milliseconds.
  final int pauseMs;

  /// Peak strength in thousandths, so 550 means 0.55.
  final int intensityMilli;

  /// The four parts of one breath, in order.
  List<(HapticPhase, int)> get phases => [
    (HapticPhase.inhale, inhaleMs),
    (HapticPhase.topUp, topUpInhaleMs),
    (HapticPhase.exhale, exhaleMs),
    (HapticPhase.pause, pauseMs),
  ];

  /// Length of one breath.
  int get cycleMs => inhaleMs + topUpInhaleMs + exhaleMs + pauseMs;

  /// Length of the whole pattern.
  int get totalMs => cycleMs * cycles;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'cycles': cycles,
    'inhale_ms': inhaleMs,
    'top_up_inhale_ms': topUpInhaleMs,
    'exhale_ms': exhaleMs,
    'pause_ms': pauseMs,
    'intensity_milli': intensityMilli,
  };
}

/// The part of a breath a segment belongs to.
enum HapticPhase {
  /// First inhale.
  inhale('inhale'),

  /// Second short inhale.
  topUp('top_up'),

  /// Exhale.
  exhale('exhale'),

  /// Rest.
  pause('pause');

  const HapticPhase(this.wire);

  /// Name used in the shared test vectors.
  final String wire;
}

/// One stretch of a pattern on a single clock.
final class HapticSegment {
  /// Creates a segment.
  const HapticSegment({
    required this.phase,
    required this.startMs,
    required this.durationMs,
    required this.peakIntensityMilli,
  });

  /// Part of the breath.
  final HapticPhase phase;

  /// Start, counted from the beginning of the pattern.
  final int startMs;

  /// Length.
  final int durationMs;

  /// Strongest point, in thousandths.
  final int peakIntensityMilli;
}

/// Lays a [HapticPattern] out as back-to-back segments.
abstract final class HapticTimeline {
  /// The exhale peaks at this share of the inhale, in percent.
  static const exhalePercent = 60;

  /// Builds the full list of segments.
  static List<HapticSegment> build(HapticPattern p) {
    final out = <HapticSegment>[];
    var clock = 0;
    for (var i = 0; i < p.cycles; i++) {
      for (final (phase, ms) in p.phases) {
        if (ms == 0) continue;
        final peak = switch (phase) {
          HapticPhase.inhale || HapticPhase.topUp => p.intensityMilli,
          HapticPhase.exhale => p.intensityMilli * exhalePercent ~/ 100,
          HapticPhase.pause => 0,
        };
        out.add(
          HapticSegment(
            phase: phase,
            startMs: clock,
            durationMs: ms,
            peakIntensityMilli: peak,
          ),
        );
        clock += ms;
      }
    }
    return out;
  }
}

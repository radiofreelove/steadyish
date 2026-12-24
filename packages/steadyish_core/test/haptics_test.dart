import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

HapticPattern _pattern({
  int cycles = 9,
  int inhale = 2000,
  int topUp = 1000,
  int exhale = 6000,
  int pause = 1000,
  int intensity = 550,
}) => HapticPattern(
  cycles: cycles,
  inhaleMs: inhale,
  topUpInhaleMs: topUp,
  exhaleMs: exhale,
  pauseMs: pause,
  intensityMilli: intensity,
);

void main() {
  test('accepts the documented range, edges included', () {
    expect(HapticPatternValidator.validate(_pattern()), isEmpty);
    expect(
      HapticPatternValidator.validate(
        _pattern(cycles: 3, inhale: 500, topUp: 500, exhale: 500, pause: 500),
      ),
      isEmpty,
    );
    expect(
      HapticPatternValidator.validate(
        _pattern(cycles: 24, exhale: 8000, intensity: 850),
      ),
      isEmpty,
    );
    expect(HapticPatternValidator.validate(_pattern(intensity: 200)), isEmpty);
  });

  test('treats a zero top-up as "no second inhale"', () {
    final pattern = _pattern(topUp: 0);
    expect(HapticPatternValidator.validate(pattern), isEmpty);
    expect(HapticTimeline.build(pattern).map((s) => s.phase).toSet(), {
      HapticPhase.inhale,
      HapticPhase.exhale,
      HapticPhase.pause,
    });
  });

  test('names every value outside the range', () {
    expect(
      HapticPatternValidator.validate(
        _pattern(
          cycles: 25,
          inhale: 499,
          topUp: 499,
          exhale: 8001,
          pause: 0,
          intensity: 851,
        ),
      ).map((i) => i.field),
      [
        'cycles',
        'inhale_ms',
        'top_up_inhale_ms',
        'exhale_ms',
        'pause_ms',
        'intensity_milli',
      ],
    );
    expect(
      HapticPatternValidator.validate(_pattern(cycles: 2, intensity: 199))
          .map((i) => i.field),
      ['cycles', 'intensity_milli'],
    );
  });

  test('lays out segments back to back', () {
    final timeline = HapticTimeline.build(_pattern(cycles: 3));
    expect(timeline, hasLength(12));
    var clock = 0;
    for (final segment in timeline) {
      expect(segment.startMs, clock);
      clock += segment.durationMs;
    }
    expect(clock, _pattern(cycles: 3).totalMs);
    expect(clock, 30000);
  });

  test('presses hardest on the inhale and goes quiet in the pause', () {
    final timeline = HapticTimeline.build(_pattern(intensity: 500));
    expect(timeline[0].peakIntensityMilli, 500);
    expect(timeline[1].peakIntensityMilli, 500);
    expect(timeline[2].peakIntensityMilli, 300);
    expect(timeline[3].peakIntensityMilli, 0);
  });
}

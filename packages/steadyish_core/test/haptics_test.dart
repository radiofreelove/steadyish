import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';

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

  test('lists the four parts of a breath in order and sums to cycleMs', () {
    final sigh = _pattern(inhale: 2000, topUp: 1000, exhale: 6000, pause: 1000);
    expect(sigh.phases, [
      (HapticPhase.inhale, 2000),
      (HapticPhase.topUp, 1000),
      (HapticPhase.exhale, 6000),
      (HapticPhase.pause, 1000),
    ]);
    expect(sigh.phases.fold(0, (sum, part) => sum + part.$2), sigh.cycleMs);

    final plain = _pattern(inhale: 4000, topUp: 0, exhale: 6000, pause: 2000);
    expect(plain.phases, [
      (HapticPhase.inhale, 4000),
      (HapticPhase.topUp, 0),
      (HapticPhase.exhale, 6000),
      (HapticPhase.pause, 2000),
    ]);
    expect(plain.phases.fold(0, (sum, part) => sum + part.$2), plain.cycleMs);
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

  group('haptic score', () {
    const pattern = HapticPattern(
      cycles: 3,
      inhaleMs: 2000,
      topUpInhaleMs: 1000,
      exhaleMs: 6000,
      pauseMs: 1000,
      intensityMilli: 500,
    );
    final envelope = DesignTokens.fromJson(
      readJsonObject('config/design_tokens.json'),
    ).haptics;
    final score = HapticScore.build(pattern, envelope);

    test('swells on the way in, fades on the way out, rests in between', () {
      expect(score.swells, hasLength(9));
      final inhale = score.swells[0];
      expect((inhale.startMs, inhale.durationMs), (0, 2000));
      expect(inhale.intensityMilli, 500);
      expect(inhale.points, [(0, 150), (1000, 450), (2000, 1000)]);
      final topUp = score.swells[1];
      expect((topUp.startMs, topUp.durationMs), (2000, 1000));
      expect(topUp.points, [(0, 500), (1000, 1000)]);
      final exhale = score.swells[2];
      expect((exhale.startMs, exhale.durationMs), (3000, 6000));
      expect(exhale.intensityMilli, 300);
      expect(exhale.points, [(0, 1000), (3000, 450), (6000, 80)]);
      expect(score.swells[3].startMs, 10000);
    });

    test('taps softly when it is time to change direction', () {
      expect(score.taps.map((t) => t.atMs), [
        0, 3000, 10000, 13000, 20000, 23000, //
      ]);
      expect(score.taps.map((t) => t.intensityMilli).toSet(), {200});
      expect(score.taps.map((t) => t.sharpnessMilli).toSet(), {350});
    });

    test('never exceeds the strongest peak allowed', () {
      const strong = HapticPattern(
        cycles: 24,
        inhaleMs: 500,
        topUpInhaleMs: 500,
        exhaleMs: 500,
        pauseMs: 500,
        intensityMilli: 850,
      );
      final all = HapticScore.build(strong, envelope);
      for (final swell in all.swells) {
        expect(swell.intensityMilli, lessThanOrEqualTo(850));
        for (final (_, level) in swell.points) {
          expect(level, inInclusiveRange(0, 1000));
        }
      }
    });
  });

  group('how full a breath is', () {
    const sigh = HapticPattern(
      cycles: 2,
      inhaleMs: 2000,
      topUpInhaleMs: 1000,
      exhaleMs: 6000,
      pauseMs: 1000,
      intensityMilli: 550,
    );
    const plain = HapticPattern(
      cycles: 2,
      inhaleMs: 4000,
      topUpInhaleMs: 0,
      exhaleMs: 6000,
      pauseMs: 0,
      intensityMilli: 550,
    );
    int full(HapticPattern p, int ms) => PacerFrame.at(p, ms).fullnessMilli;

    test('the first inhale leaves room for the second one', () {
      expect(full(sigh, 0), 0);
      expect(full(sigh, 2000), PacerFrame.firstInhaleMilli);
      expect(full(sigh, 2999), greaterThan(990));
      expect(full(sigh, 3000), 1000);
      expect(full(sigh, 6000), 500);
      expect(full(sigh, 9500), 0);
    });

    test('a breath without a second inhale fills all the way', () {
      expect(full(plain, 2000), 500);
      expect(full(plain, 3999), greaterThan(990));
      expect(full(plain, 4000), 1000);
    });

    test('it starts and stops gently, and never jumps', () {
      for (final pattern in [sigh, plain]) {
        var before = 0;
        for (var ms = 0; ms < pattern.cycleMs; ms += 20) {
          final now = full(pattern, ms);
          expect((now - before).abs(), lessThan(25), reason: '$ms');
          before = now;
        }
      }
      expect(full(sigh, 200), lessThan(PacerFrame.firstInhaleMilli ~/ 10));
    });

    test('Reduce Motion shows where each part of the breath ends', () {
      int still(int ms) => PacerFrame.at(sigh, ms).stillMilli;
      expect([0, 1999, 2000, 3000, 8999, 9500].map(still), [
        PacerFrame.firstInhaleMilli,
        PacerFrame.firstInhaleMilli,
        1000,
        0,
        0,
        0,
      ]);
      expect(PacerFrame.at(plain, 10).stillMilli, 1000);
    });
  });
}

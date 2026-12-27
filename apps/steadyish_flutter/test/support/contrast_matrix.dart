import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'stage.dart';

/// Looks behind every text in the app in each of [palettes].
void testContrastIn(List<PaletteId> palettes) {
  for (final palette in palettes) {
    testWidgets('${palette.wire}: text stands out from what is behind it', (
      tester,
    ) async {
      final problems = <String>[];
      for (final MapEntry(key: place, value: visit) in places.entries) {
        final stage = await Stage.open(
          tester,
          height: place.startsWith('lifelines') || place == 'shield, texts'
              ? tall
              : 7000,
          state: usedState.copyWith(comfort: ComfortSettings(palette: palette)),
        );
        await visit(stage);
        final low = await contrastProblems(
          tester,
          atLeast: palette.isHighContrast ? 7 : 4.5,
        );
        problems.addAll([for (final problem in low) '$place: $problem']);
      }
      expect(problems, isEmpty);
    });
  }
}

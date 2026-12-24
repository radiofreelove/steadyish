import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_flutter/src/look.dart';

import 'stage.dart';

/// Lays out every place in the app on [devices], from normal text to the
/// largest that iOS offers.
void testLayoutOn(List<Device> devices) {
  for (final device in devices) {
    for (final scale in [1.0, 1.4, 1.6, 2.1, 3.1]) {
      testWidgets('everything fits: ${device.name} at $scale', (tester) async {
        final problems = <String>[];
        for (final MapEntry(key: place, value: visit) in places.entries) {
          final stage = await Stage.open(
            tester,
            device: device,
            textScale: scale,
          );
          await visit(stage);
          if (tester.takeException() case final Object error) {
            problems.add('$place: ${'$error'.split('\n').first}');
          }
          problems.addAll([
            for (final problem in layoutProblems(tester)) '$place: $problem',
            for (final text in textsOf({
              TextKind.dock,
              TextKind.screenTitle,
              TextKind.sectionTitle,
              TextKind.cardTitle,
              TextKind.control,
              TextKind.status,
            }))
              for (final word in brokenWords(text))
                '$place: "${text.text.toPlainText()}" is broken at "$word"',
          ]);
        }
        expect(problems, isEmpty);
      });
    }
  }
}

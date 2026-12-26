import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_flutter/src/controls.dart';

void main() {
  test('Tap rejects setting both isLink and isToggled', () {
    Widget builder(BuildContext context, bool isPressed) =>
        const SizedBox.shrink();

    expect(
      () => Tap(
        label: 'Invalid',
        onTap: () {},
        isLink: true,
        isToggled: true,
        builder: builder,
      ),
      throwsAssertionError,
    );
    expect(
      () => Tap(
        label: 'Invalid',
        onTap: () {},
        isLink: true,
        isToggled: false,
        builder: builder,
      ),
      throwsAssertionError,
    );
  });

  testWidgets('Tap with isToggled sets toggled without button or link role', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var isOn = false;
    var lastPressed = false;

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: StatefulBuilder(
          builder: (context, setState) => Tap(
            label: 'Check me',
            isToggled: isOn,
            onTap: () => setState(() => isOn = !isOn),
            builder: (context, isPressed) {
              lastPressed = isPressed;
              return const SizedBox.square(dimension: 48);
            },
          ),
        ),
      ),
    );

    final offFlags = tester.getSemantics(find.byType(Tap)).flagsCollection;
    expect(offFlags.isToggled, ui.Tristate.isFalse);
    expect(offFlags.isButton, isFalse);
    expect(offFlags.isLink, isFalse);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Tap)),
    );
    await tester.pump();
    expect(lastPressed, isTrue);

    await gesture.up();
    await tester.pump();
    expect(lastPressed, isFalse);
    expect(isOn, isTrue);

    final onFlags = tester.getSemantics(find.byType(Tap)).flagsCollection;
    expect(onFlags.isToggled, ui.Tristate.isTrue);
    expect(onFlags.isButton, isFalse);
    expect(onFlags.isLink, isFalse);

    handle.dispose();
  });
}

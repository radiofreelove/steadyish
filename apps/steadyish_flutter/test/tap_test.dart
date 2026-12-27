import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/controls.dart';
import 'package:steadyish_flutter/src/generated/design_tokens.g.dart';
import 'package:steadyish_flutter/src/look.dart';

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

    // Touch taps do not paint a keyboard focus ring.
    final customPaint = tester.widget<CustomPaint>(
      find.descendant(of: find.byType(Tap), matching: find.byType(CustomPaint)),
    );
    expect(customPaint.foregroundPainter, isNull);

    handle.dispose();
  });

  testWidgets(
    'Tap skips focus when onTap is null and works without LookScope',
    (tester) async {
      final activated = <String>[];

      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFF000000),
          builder: (context, _) => FocusScope(
            autofocus: true,
            child: Column(
              children: [
                Tap(
                  label: 'First',
                  onTap: () => activated.add('First'),
                  builder: (_, _) => const SizedBox.square(dimension: 48),
                ),
                Tap(
                  label: 'Disabled',
                  onTap: null,
                  builder: (_, _) => const SizedBox.square(dimension: 48),
                ),
                Tap(
                  label: 'Third',
                  onTap: () => activated.add('Third'),
                  builder: (_, _) => const SizedBox.square(dimension: 48),
                ),
              ],
            ),
          ),
        ),
      );

      // First Tab lands on First.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(activated, ['First']);

      // Second Tab skips Disabled (onTap == null) and lands on Third.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(activated, ['First', 'Third']);
    },
  );

  for (final palette in PaletteId.values) {
    testWidgets('Tap paints dual-ring FocusColors in ${palette.label}', (
      tester,
    ) async {
      final focus = steadyishPalettes[palette]!.focus;
      var taps = 0;

      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFF000000),
          builder: (context, _) => FocusScope(
            autofocus: true,
            child: LookScope(
              look: Look(
                palette: palette,
                scaleMilli: 1000,
                thumbSide: ThumbSide.right,
                isBold: false,
                isStill: true,
              ),
              child: Center(
                child: Tap(
                  label: 'Action',
                  focusRadius: Radii.dockTab,
                  onTap: () => taps++,
                  builder: (_, _) => const SizedBox(width: 120, height: 52),
                ),
              ),
            ),
          ),
        ),
      );

      final paintFinder = find.descendant(
        of: find.byType(Tap),
        matching: find.byType(CustomPaint),
      );

      // No focus ring before keyboard focus.
      expect(tester.widget<CustomPaint>(paintFinder).foregroundPainter, isNull);

      // Tab focuses the control and paints halo (2 px) and ring (3 px).
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(
        paintFinder,
        paints
          ..rrect(color: focus.halo, strokeWidth: 2)
          ..rrect(color: focus.ring, strokeWidth: 3),
      );

      // Enter and Space both activate the focused control.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(taps, 2);
    });
  }
}

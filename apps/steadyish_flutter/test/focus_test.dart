import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/controls.dart';
import 'package:steadyish_flutter/src/sheets.dart';
import 'package:steadyish_flutter/steadyish_flutter.dart';

import 'support/stage.dart';

void main() {
  testWidgets(
    'Escape dismisses SheetFrame and restores focus to the opener button',
    (tester) async {
      final stage = await Stage.open(tester, device: Device.tablet);

      // Tab through top-row controls until the Comfort button has focus.
      final comfortFinder = stage.named(UiText.comfort.text);
      expect(comfortFinder, findsOneWidget);

      FocusNode? focusedInside(Finder finder) {
        final primary = FocusManager.instance.primaryFocus;
        final context = primary?.context;
        if (primary == null || context == null) return null;
        final tap = context.findAncestorWidgetOfExactType<Tap>();
        if (tap == tester.widget<Tap>(finder)) return primary;
        return null;
      }

      FocusNode? openerNode;
      for (var step = 0; step < 20; step++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        openerNode = focusedInside(comfortFinder);
        if (openerNode != null) break;
      }
      expect(openerNode, isNotNull);

      // Press Enter to open the Comfort sheet.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(stage.model.sheet, TwinSheet.comfort);
      expect(find.byType(SheetFrame), findsOneWidget);

      // Press Escape to dismiss the sheet.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(stage.model.sheet, isNull);
      expect(find.byType(SheetFrame), findsNothing);

      // Focus returns to the Comfort opener button.
      expect(FocusManager.instance.primaryFocus, same(openerNode));
    },
  );

  testWidgets(
    'tapping dimmed backdrop dismisses wide SheetFrame but ignores card taps',
    (tester) async {
      final stage = await Stage.open(tester, device: Device.tablet);
      stage.model.show(TwinSheet.about);
      await tester.pump();
      expect(stage.model.sheet, TwinSheet.about);

      // Tapping inside the centered 580x700 sheet card does not dismiss it.
      final card = find.descendant(
        of: find.byType(SheetFrame),
        matching: find.byType(ClipRRect),
      );
      await tester.tapAt(tester.getCenter(card));
      await tester.pump();
      expect(stage.model.sheet, TwinSheet.about);

      // Tapping the dimmed backdrop outside the card dismisses the sheet.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(stage.model.sheet, isNull);
      expect(find.byType(SheetFrame), findsNothing);
    },
  );

  testWidgets(
    'narrow full-height SheetFrame does not dismiss on backdrop tap',
    (tester) async {
      final stage = await Stage.open(tester, device: Device.phone);
      stage.model.show(TwinSheet.about);
      await tester.pump();
      expect(stage.model.sheet, TwinSheet.about);

      // Tapping near the top edge (safe-area inset above the narrow sheet) does
      // not dismiss it.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(stage.model.sheet, TwinSheet.about);

      // Escape still dismisses narrow sheets.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(stage.model.sheet, isNull);
    },
  );

  testWidgets(
    'Tab traversal stays inside SheetFrame and cannot reach background widgets',
    (tester) async {
      final stage = await Stage.open(tester, device: Device.tablet);
      stage.model.show(TwinSheet.crisis);
      await tester.pump();

      final sheetElement = tester.element(find.byType(SheetFrame));

      bool isInsideSheet(BuildContext? context) {
        if (context == null) return false;
        var inside = false;
        context.visitAncestorElements((ancestor) {
          if (ancestor == sheetElement) {
            inside = true;
            return false;
          }
          return true;
        });
        return inside;
      }

      // Press Tab many times to wrap around all focusable controls in Crisis.
      final visitedLabels = <String>{};
      for (var step = 0; step < 15; step++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final primary = FocusManager.instance.primaryFocus;
        expect(primary, isNotNull);
        expect(
          isInsideSheet(primary!.context),
          isTrue,
          reason: 'Focus escaped SheetFrame at step $step: $primary',
        );
        final tap = primary.context?.findAncestorWidgetOfExactType<Tap>();
        if (tap != null) visitedLabels.add(tap.label);
      }

      expect(visitedLabels, contains(UiText.close.text));
      expect(visitedLabels, isNot(contains(AppCopy.tabLifelines)));
      expect(visitedLabels, isNot(contains(AppCopy.tabResets)));
      expect(visitedLabels, isNot(contains(AppCopy.tabShield)));
    },
  );
}

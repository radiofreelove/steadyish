import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/instrument.dart';
import 'package:steadyish_flutter/src/lettering.dart';
import 'package:steadyish_flutter/src/pocket_stone.dart';
import 'package:steadyish_flutter/steadyish_flutter.dart';

import 'support/repo.dart';
import 'support/stage.dart';

void main() {
  ResetItem parkedCar() =>
      guide.resets.firstWhere((r) => r.id == 'parked-car-before-clinic');

  testWidgets(
    'intra-phase pacer ticks do not rebuild widgets outside the stone',
    (tester) async {
      final stage = await Stage.open(
        tester,
        state: const AppState(),
        isStill: false,
      );
      await stage.reset(parkedCar());
      final pacer = stage.model.pacer!;
      pacer.startWithoutHolding();
      await tester.pump();

      final startStep = pacer.step.value;
      final startHeld = pacer.held.value;
      final counts = <String, int>{};
      var totalRebuilds = 0;

      final previousHook = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        totalRebuilds++;
        final name = element.widget.runtimeType.toString();
        counts[name] = (counts[name] ?? 0) + 1;
        previousHook?.call(element, builtOnce);
      };
      addTearDown(() => debugOnRebuildDirtyWidget = previousHook);

      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }

      expect(pacer.step.value, startStep);
      expect(pacer.held.value, startHeld);
      expect(totalRebuilds, lessThan(60 * 20));

      for (final widgetName in const [
        'ZonePage',
        'PaintedTitle',
        'FittedLine',
        'StageControl',
        '_StageKey',
        'SpokenStrip',
        '_Footnotes',
        'KeyRow',
        'ActionKey',
        'PocketStone',
      ]) {
        expect(
          counts[widgetName] ?? 0,
          0,
          reason: '$widgetName rebuilt during intra-phase pacer ticks: $counts',
        );
      }
    },
  );

  testWidgets(
    'discrete transitions update phase word, stage control, and scroll lock',
    (tester) async {
      final stage = await Stage.open(
        tester,
        state: const AppState(),
        isStill: false,
      );
      final reset = parkedCar();
      await stage.reset(reset);
      final pacer = stage.model.pacer!;
      final pattern = pacer.pattern;

      SingleChildScrollView scrollView() =>
          tester.widget<SingleChildScrollView>(
            find.byKey(PageStorageKey('reset.${reset.id}')),
          );

      expect(scrollView().physics, isNull);
      expect(
        find.widgetWithText(FittedLine, UiText.holdToStart.text),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(StageControl),
          matching: find.text(AppCopy.pocketStoneHold),
        ),
        findsOneWidget,
      );

      // Thumb press locks scrolling and starts inhale on breath 1.
      final stoneCenter = tester.getCenter(
        find
            .descendant(
              of: find.byType(PocketStone),
              matching: find.byType(Listener),
            )
            .first,
      );
      final thumb = await tester.startGesture(stoneCenter);
      await tester.pump();

      expect(pacer.isHeld, isTrue);
      expect(scrollView().physics, isA<NeverScrollableScrollPhysics>());
      expect(
        find.widgetWithText(FittedLine, UiText.breatheIn.text),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(StageControl),
          matching: find.text(UiText.breathCount.fill([1, pattern.cycles])),
        ),
        findsWidgets,
      );

      // Cross the first phase boundary (inhale -> next non-zero phase).
      await tester.pump(Duration(milliseconds: pattern.inhaleMs + 50));
      final nextPhase = pacer.frame.phase;
      expect(nextPhase, isNot(HapticPhase.inhale));
      expect(
        find.widgetWithText(FittedLine, wordForPhase(nextPhase).text),
        findsOneWidget,
      );

      // Lift thumb: pauses, unlocks scrolling, and updates word & stage control.
      await thumb.up();
      await tester.pump();
      expect(pacer.isHeld, isFalse);
      expect(pacer.stage, PacerStage.paused);
      expect(scrollView().physics, isNull);
      expect(
        find.widgetWithText(FittedLine, UiText.paused.text),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(StageControl),
          matching: find.text(UiText.resumePacer.text),
        ),
        findsOneWidget,
      );

      // Resume hands-free and cross into breath 2.
      await stage.press(UiText.resumePacer.text);
      expect(pacer.stage, PacerStage.running);
      expect(pacer.isHeld, isFalse);
      expect(scrollView().physics, isNull);

      await tester.pump(Duration(milliseconds: pattern.cycleMs + 50));
      expect(pacer.frame.breath, 2);
      expect(
        find.descendant(
          of: find.byType(StageControl),
          matching: find.text(UiText.breathCount.fill([2, pattern.cycles])),
        ),
        findsWidgets,
      );

      // Advance to completion.
      for (var breath = 2; breath <= pattern.cycles; breath++) {
        await tester.pump(Duration(milliseconds: pattern.cycleMs + 50));
      }
      expect(pacer.stage, PacerStage.finished);
      expect(
        find.widgetWithText(FittedLine, UiText.pacerDone.text),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(StageControl),
          matching: find.text(UiText.startOver.text),
        ),
        findsWidgets,
      );
    },
  );

  test(
    'TwinPacer discrete listenables emit only on state changes and dispose',
    () {
      final pacer = TwinPacer(parkedCar().hapticPattern);
      var heldEvents = 0;
      var stepEvents = 0;
      var changeEvents = 0;
      pacer.held.addListener(() => heldEvents++);
      pacer.step.addListener(() => stepEvents++);
      pacer.addListener(() => changeEvents++);

      pacer.startWithoutHolding();
      expect(heldEvents, 0);
      expect(stepEvents, 1);
      expect(changeEvents, 1);

      for (var i = 0; i < 10; i++) {
        pacer.tick(16);
      }
      expect(heldEvents, 0);
      expect(stepEvents, 1);
      expect(changeEvents, 11);

      pacer.press();
      expect(heldEvents, 1);
      expect(stepEvents, 1);

      pacer.lift();
      expect(heldEvents, 2);
      expect(stepEvents, 2);
      expect(pacer.stage, PacerStage.paused);

      pacer.dispose();
    },
  );
}

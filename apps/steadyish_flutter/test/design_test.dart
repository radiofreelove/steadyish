import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/chrome.dart';
import 'package:steadyish_flutter/src/controls.dart';
import 'package:steadyish_flutter/src/frame.dart';
import 'package:steadyish_flutter/src/generated/design_tokens.g.dart';
import 'package:steadyish_flutter/src/instrument.dart';
import 'package:steadyish_flutter/src/lettering.dart';
import 'package:steadyish_flutter/src/lifelines_tab.dart';
import 'package:steadyish_flutter/src/pocket_stone.dart';
import 'package:steadyish_flutter/src/surfaces.dart';
import 'package:steadyish_flutter/steadyish_flutter.dart';

import 'support/repo.dart';
import 'support/stage.dart';

final _help = '${UiText.crisisShort.text}. ${AppCopy.crisisLinkLabel}';
const _tabs = [AppCopy.tabLifelines, AppCopy.tabResets, AppCopy.tabShield];

void main() {
  Rect at(WidgetTester tester, Finder finder) =>
      rectOf(tester.renderObject<RenderBox>(finder));

  group('the dock', () {
    for (final device in Device.values) {
      testWidgets('has three equal tabs and floats on ${device.name}', (
        tester,
      ) async {
        for (final (scale, thumb) in [
          (1.0, ThumbSide.right),
          (3.1, ThumbSide.left),
        ]) {
          final stage = await Stage.open(
            tester,
            device: device,
            textScale: scale,
            state: AppState(comfort: ComfortSettings(thumbSide: thumb)),
          );
          final dock = at(tester, find.byType(Dock));
          final tabs = [for (final tab in _tabs) at(tester, stage.named(tab))];
          for (final (index, tab) in tabs.indexed) {
            expect(tab.width, closeTo(tabs.first.width, 0.01));
            expect(tab.width, greaterThanOrEqualTo(56));
            expect(tab.height, greaterThanOrEqualTo(56));
            for (final next in tabs.skip(index + 1)) {
              final gap = stage.isRail
                  ? next.top - tab.bottom
                  : next.left - tab.right;
              expect(gap, greaterThan(8 - 0.01));
            }
          }

          final size = device.size;
          final margin = LayoutRules.marginPt(
            widthPt: size.width.floor(),
            scaleMilli: (scale * 1000).round(),
          );
          expect(size.height - dock.bottom, greaterThanOrEqualTo(margin));
          expect(
            size.height - dock.bottom,
            greaterThanOrEqualTo(device.bottom),
          );
          if (stage.isRail) {
            // A short pill at the side of the thumb.
            expect(dock.width, LayoutRules.railPt);
            expect(dock.height, LayoutRules.railHeightPt);
            expect(
              thumb == ThumbSide.right ? size.width - dock.right : dock.left,
              math.max(margin, device.side),
            );
          } else {
            expect(dock.left, margin);
            expect(size.width - dock.right, margin);
            expect(dock.height, LayoutRules.dockPt);
          }
        }
      });
    }

    testWidgets('holds the tabs and nothing else, and all of it is flat', (
      tester,
    ) async {
      final stage = await Stage.open(tester);
      final inside = find.descendant(
        of: find.byType(Dock),
        matching: find.byType(Tap),
      );
      expect(tester.widgetList<Tap>(inside).map((tap) => tap.label), _tabs);
      expect(stage.named(_help), findsOneWidget);
      final pens = tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(Dock),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(pens.map((pen) => pen.painter).whereType<BodyPen>(), isEmpty);
    });

    testWidgets('lights up under the open tab, in the paint of its room', (
      tester,
    ) async {
      final stage = await Stage.open(tester);
      final colors = steadyishPalettes[PaletteId.daylight]!;
      for (final (index, tab) in AppTab.values.indexed) {
        await stage.tab(tab);
        await tester.pumpAndSettle();
        final light = find.byKey(const ValueKey('light'));
        final box = tester.widget<DecoratedBox>(
          find.descendant(of: light, matching: find.byType(DecoratedBox)),
        );
        expect(
          (box.decoration as BoxDecoration).color,
          zoneOf(tab, colors).sign.fill,
        );
        expect(at(tester, light), at(tester, stage.named(_tabs[index])));
      }
    });

    testWidgets('gives way to the keyboard, and 988 stays', (tester) async {
      final stage = await Stage.open(tester);
      expect(find.byType(Dock), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      expect(find.byType(Dock), findsNothing);
      expect(stage.named(_help), findsOneWidget);
    });

    testWidgets('leaves the lines of the page alone while somebody types', (
      tester,
    ) async {
      for (final device in [Device.phone, Device.sideways, Device.tablet]) {
        await Stage.open(tester, device: device);
        final before = at(tester, find.byType(PaintedTitle));
        tester.view.viewInsets = const FakeViewPadding(bottom: 180);
        await tester.pump();
        expect(find.byType(Dock), findsNothing);
        final after = at(tester, find.byType(PaintedTitle));
        expect(after.left, before.left, reason: device.name);
        expect(after.width, before.width, reason: device.name);
        tester.view.resetViewInsets();
      }
    });

    testWidgets('lies exactly over the end of the page', (tester) async {
      for (final device in [Device.narrow, Device.phone]) {
        final stage = await Stage.open(tester, device: device);
        await stage.tab(AppTab.lifelines);
        final page = at(tester, find.byType(SingleChildScrollView).first);
        final dock = at(tester, find.byType(Dock));
        // The page ends where the dock is widest, so nothing shows below it.
        expect(page.bottom, closeTo(dock.center.dy, 0.01));
      }
    });
  });

  group('988, Comfort and About', () {
    testWidgets('are one tap away in every place', (tester) async {
      for (final (device, scale) in [
        (Device.narrow, 3.1),
        (Device.phone, 1.0),
        (Device.sideways, 1.6),
        (Device.tablet, 1.0),
      ]) {
        for (final MapEntry(key: place, value: visit) in places.entries) {
          final stage = await Stage.open(
            tester,
            device: device,
            textScale: scale,
          );
          await visit(stage);
          final sheet = stage.model.sheet;
          final screen = Offset.zero & device.size;
          for (final name in [
            sheet == TwinSheet.crisis ? UiText.call988.text : _help,
            if (sheet == null) ...[UiText.comfort.text, UiText.about.text],
          ]) {
            final key = at(tester, onTop(stage.named(name)));
            expect(
              screen.contains(key.topLeft) && screen.contains(key.bottomRight),
              isTrue,
              reason: '$name, $place on ${device.name}: $key',
            );
          }
        }
      }
    });

    testWidgets('stay in one short row above the page at any text size', (
      tester,
    ) async {
      for (final (device, scale, thumb) in [
        (Device.narrow, 3.1, ThumbSide.right),
        (Device.narrow, 1.0, ThumbSide.left),
        (Device.small, 2.1, ThumbSide.right),
        (Device.phone, 1.0, ThumbSide.right),
        (Device.tablet, 3.1, ThumbSide.left),
      ]) {
        for (final tab in AppTab.values) {
          final stage = await Stage.open(
            tester,
            device: device,
            textScale: scale,
            state: usedState.copyWith(
              comfort: ComfortSettings(thumbSide: thumb),
            ),
          );
          await stage.tab(tab);
          final keys = [
            for (final name in [_help, UiText.comfort.text, UiText.about.text])
              at(tester, stage.named(name)),
          ]..sort((a, b) => a.left.compareTo(b.left));
          for (final key in keys) {
            expect(key.height, 48);
            expect(key.width, greaterThanOrEqualTo(48));
            expect(key.top, keys.first.top, reason: 'side by side');
          }
          expect(keys[1].left - keys[0].right, greaterThanOrEqualTo(8));
          expect(keys[2].left - keys[1].right, greaterThanOrEqualTo(8));
          final middle = (keys.first.left + keys.last.right) / 2;
          expect(
            middle,
            thumb == ThumbSide.right
                ? greaterThan(device.size.width / 2)
                : lessThan(device.size.width / 2),
          );
          final title = at(tester, find.byType(PaintedTitle));
          expect(title.top, greaterThanOrEqualTo(keys.first.bottom));
          expect(title.bottom - device.top, lessThan(device.size.height * 0.3));
        }
      }
    });

    testWidgets('stay where they are while the page scrolls', (tester) async {
      for (final place in ['lifelines', 'reset, running', 'shield, texts']) {
        final stage = await Stage.open(tester);
        await places[place]!(stage);
        final before = at(tester, stage.named(_help));
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -700),
        );
        await tester.pump();
        expect(at(tester, stage.named(_help)), before, reason: place);
        final page = at(tester, find.byType(SingleChildScrollView).first);
        expect(page.top, greaterThanOrEqualTo(before.bottom), reason: place);
      }
    });
  });

  testWidgets('the name of a page goes from wall to wall', (tester) async {
    for (final device in [Device.narrow, Device.small, Device.phone]) {
      for (final (tab, name) in AppTab.values.indexed.map(
        (t) => (t.$2, _tabs[t.$1]),
      )) {
        final stage = await Stage.open(tester, device: device);
        await stage.tab(tab);
        final title = find.descendant(
          of: find.byType(PaintedTitle),
          matching: find.text(name),
        );
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: title, matching: find.byType(RichText)),
        );
        expect(
          paragraph.getMaxIntrinsicWidth(double.infinity),
          greaterThan((device.size.width - 32) * 0.97),
          reason: '$name on ${device.name}',
        );
      }
    }
  });

  group('a program card', () {
    testWidgets('shows the time larger than anything else', (tester) async {
      for (final scale in [1.0, 1.6, 3.1]) {
        final stage = await Stage.open(tester, textScale: scale);
        await stage.tab(AppTab.lifelines);
        final program = AppView.lifelines(guide, stage.model.state).first;
        final card = find.byKey(ValueKey('program.${program.id}'));
        double size(Element text) =>
            (text.renderObject! as RenderParagraph).text.style!.fontSize!;
        final sizes = {
          for (final text
              in find
                  .descendant(of: card, matching: find.byType(RichText))
                  .evaluate())
            (text.renderObject! as RenderParagraph).text.toPlainText(): size(
              text,
            ),
        };
        final time = sizes.remove('${program.applyMinutes}')!;
        for (final MapEntry(key: words, value: other) in sizes.entries) {
          expect(time, greaterThan(other * 1.15), reason: words);
        }
      }
    });

    testWidgets('gives the catch a surface of its own', (tester) async {
      final stage = await Stage.open(tester);
      await stage.tab(AppTab.lifelines);
      final program = AppView.lifelines(guide, stage.model.state).first;
      SurfaceRole roleOf(String words) =>
          Ground.of(tester.element(find.text(words))).role;
      expect(roleOf(program.theCatch), SurfaceRole.well);
      expect(roleOf(program.tagline), SurfaceRole.slab);
    });
  });

  testWidgets('a key goes down under a thumb and comes up again', (
    tester,
  ) async {
    final stage = await Stage.open(tester, state: const AppState());
    final key = stage.named(UiText.openSaved.fill([0]));
    await tester.ensureVisible(key);
    await tester.pump();
    double sink() {
      final pens = tester.widgetList<CustomPaint>(
        find.descendant(of: key, matching: find.byType(CustomPaint)),
      );
      return pens.map((p) => p.painter).whereType<BodyPen>().single.sink;
    }

    expect(sink(), 0);
    final thumb = await tester.startGesture(tester.getCenter(key));
    // Long enough to be a press and not the start of a scroll.
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));
    expect(sink(), 4);
    await thumb.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(sink(), 0);
  });

  testWidgets('what is on stays pressed in', (tester) async {
    final stage = await Stage.open(tester);
    await stage.tab(AppTab.shield);
    BodyPen pen(UiText name) => tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: stage.named(name.text),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((paint) => paint.painter)
        .whereType<BodyPen>()
        .single;
    await tester.pumpAndSettle();
    expect(pen(UiText.partToday).isIn, isTrue);
    expect(pen(UiText.partToday).sink, 4);
    expect(pen(UiText.partTexts).isIn, isFalse);
    expect(pen(UiText.partTexts).sink, 0);
  });

  group('an open reset', () {
    testWidgets('fits its stone, the word and its control on one screen', (
      tester,
    ) async {
      for (final device in [
        Device.small,
        Device.phone,
        Device.large,
        Device.sideways,
        Device.tablet,
        Device.largeTablet,
      ]) {
        for (final reset in guide.resets) {
          final stage = await Stage.open(tester, device: device);
          await stage.reset(reset);
          stage.model.pacer!.startWithoutHolding();
          await tester.pump();
          final stone = at(tester, find.byType(PocketStone));
          expect(stone.top, greaterThan(device.top));
          expect(stone.shortestSide, greaterThanOrEqualTo(180));
          final floor = device.size.height - device.bottom;
          final word = at(
            tester,
            find.widgetWithText(FittedLine, UiText.breatheIn.text),
          );
          final reason = '${reset.title} on ${device.name}';
          final control = at(tester, stage.named(UiText.pausePacer.text));
          final strip = at(tester, find.byType(SpokenStrip));
          if (device == Device.sideways || device == Device.largeTablet) {
            // The stone stands beside the words, on the side of the thumb.
            expect(word.right, lessThan(stone.left), reason: reason);
            expect(control.right, lessThan(stone.left), reason: reason);
          } else {
            expect(stone.bottom, lessThan(word.top + 1), reason: reason);
            expect(control.top, greaterThan(stone.bottom), reason: reason);
          }
          expect(control.top, greaterThan(word.bottom), reason: reason);
          expect(control.bottom, lessThan(strip.top), reason: reason);
          expect(stone.bottom, lessThan(floor), reason: reason);
          expect(control.bottom, lessThan(floor), reason: reason);
        }
      }
    });

    for (final device in [
      Device.narrow,
      Device.small,
      Device.phone,
      Device.sideways,
      Device.tablet,
    ]) {
      testWidgets('keeps its key under the thumb on ${device.name}', (
        tester,
      ) async {
        for (final scale in [1.0, 1.3, 3.1]) {
          for (final isStill in [false, true]) {
            final stage = await Stage.open(
              tester,
              device: device,
              textScale: scale,
              isStill: isStill,
            );
            await stage.reset(silentReset);
            final pacer = stage.model.pacer!;
            Future<double> topOf(UiText name) async {
              await tester.pump(const Duration(milliseconds: 400));
              return at(tester, stage.named(name.text)).top;
            }

            final top = await topOf(UiText.startHandsFree);
            final reason = '$scale, isStill: $isStill';
            pacer.startWithoutHolding();
            expect(
              await topOf(UiText.pausePacer),
              closeTo(top, 0.5),
              reason: reason,
            );
            pacer.pause();
            expect(
              await topOf(UiText.resumePacer),
              closeTo(top, 0.5),
              reason: reason,
            );
            pacer
              ..startWithoutHolding()
              ..tick(pacer.pattern.cycleMs * pacer.pattern.cycles);
            expect(
              await topOf(UiText.startOver),
              closeTo(top, 0.5),
              reason: reason,
            );
          }
        }
      });
    }

    testWidgets('with Reduce Motion shows how long each part of a breath is', (
      tester,
    ) async {
      final stage = await Stage.open(tester);
      final reset = guide.resets.firstWhere(
        (r) => r.hapticPattern.topUpInhaleMs > 0,
      );
      await stage.reset(reset);
      final marks = find.byKey(const ValueKey('marks'));
      List<Rect> bars() => [
        for (final bar
            in find
                .descendant(of: marks, matching: find.byType(Container))
                .evaluate())
          rectOf(bar.renderObject! as RenderBox),
      ];
      final pattern = reset.hapticPattern;
      final parts = [
        pattern.inhaleMs,
        pattern.topUpInhaleMs,
        pattern.exhaleMs,
        pattern.pauseMs,
      ];
      final before = bars();
      expect(before, hasLength(4));
      final all = before.fold<double>(0, (sum, bar) => sum + bar.width);
      for (final (index, bar) in before.indexed) {
        expect(bar.width / all, closeTo(parts[index] / pattern.cycleMs, 0.01));
        expect(bar.height, lessThan(6), reason: 'none is marked yet');
      }

      final pacer = stage.model.pacer!..startWithoutHolding();
      await tester.pump();
      expect(bars()[0].height, greaterThan(10));
      pacer.tick(pattern.inhaleMs + pattern.topUpInhaleMs + 100);
      await tester.pump();
      expect(bars()[0].height, lessThan(6));
      expect(bars()[2].height, greaterThan(10));
    });

    testWidgets('shows the stone first with the largest text', (tester) async {
      final stage = await Stage.open(
        tester,
        device: Device.narrow,
        textScale: 3.1,
      );
      await stage.reset(silentReset);
      final stone = at(tester, find.byType(PocketStone));
      expect(stone.top, lessThan(568 / 2));
    });

    testWidgets('has the way back opposite 988, and no dock', (tester) async {
      for (final (device, scale, thumb) in [
        (Device.narrow, 1.0, ThumbSide.right),
        (Device.narrow, 3.1, ThumbSide.left),
        (Device.phone, 1.0, ThumbSide.left),
        (Device.sideways, 1.0, ThumbSide.right),
        (Device.largeTablet, 1.0, ThumbSide.right),
      ]) {
        final stage = await Stage.open(
          tester,
          device: device,
          textScale: scale,
          state: AppState(comfort: ComfortSettings(thumbSide: thumb)),
        );
        await stage.reset(silentReset);
        expect(find.byType(Dock), findsNothing);
        final back = at(tester, stage.named(UiText.allResets.text));
        final keys = [
          for (final name in [_help, UiText.comfort.text, UiText.about.text])
            at(tester, stage.named(name)),
        ];
        expect(back.height, greaterThanOrEqualTo(48));
        for (final key in keys) {
          expect(back.center.dy, closeTo(key.center.dy, 0.01));
          expect(
            thumb == ThumbSide.right
                ? key.left - back.right
                : back.left - key.right,
            greaterThanOrEqualTo(8),
          );
        }
        await stage.press(UiText.allResets.text);
        expect(find.byType(PocketStone), findsNothing);
        expect(find.byType(Dock), findsOneWidget);
      }
    });

    testWidgets('runs without a thumb from one control under the stone', (
      tester,
    ) async {
      final stage = await Stage.open(tester);
      await stage.reset(silentReset);
      void isBetween(String label) {
        final key = at(tester, stage.named(label));
        final stone = at(tester, find.byType(PocketStone));
        final strip = at(tester, find.byType(SpokenStrip));
        expect(key.top, greaterThanOrEqualTo(stone.bottom), reason: label);
        expect(key.bottom, lessThanOrEqualTo(strip.top), reason: label);
        expect(key.height, greaterThanOrEqualTo(52), reason: label);
      }

      final pacer = stage.model.pacer!;
      isBetween(UiText.startHandsFree.text);
      expect(stage.named(UiText.startOver.text), findsNothing);
      await stage.press(UiText.startHandsFree.text);
      expect(pacer.stage, PacerStage.running);
      isBetween(UiText.pausePacer.text);
      await stage.press(UiText.pausePacer.text);
      isBetween(UiText.resumePacer.text);
      isBetween(UiText.startOver.text);
      await stage.press(UiText.resumePacer.text);
      expect(pacer.stage, PacerStage.running);

      await stage.press(UiText.pausePacer.text);
      await stage.press(UiText.startOver.text);
      expect(pacer.stage, PacerStage.running);
      expect(pacer.frame.breath, 1);

      pacer.tick(pacer.pattern.cycleMs * pacer.pattern.cycles);
      await tester.pump();
      isBetween(UiText.startOver.text);
      await stage.press(UiText.startOver.text);
      expect(pacer.stage, PacerStage.running);
    });
  });

  testWidgets('one thing leans, and nothing does with large text', (
    tester,
  ) async {
    for (final scale in [1.0, 2.1]) {
      for (final MapEntry(key: place, value: visit) in places.entries) {
        final stage = await Stage.open(tester, textScale: scale);
        await visit(stage);
        final angles = [
          for (final lean in find.byType(Lean).evaluate())
            MatrixUtils.getAsTranslation(
                  (find
                              .descendant(
                                of: find.byWidget(lean.widget),
                                matching: find.byType(Transform),
                              )
                              .evaluate()
                              .first
                              .renderObject!
                          as RenderBox)
                      .getTransformTo(null),
                ) ==
                null,
        ];
        if (scale > 1.5) {
          expect(angles, everyElement(isFalse), reason: place);
        } else {
          // The pile of questions is three cards.
          expect(angles.length, anyOf(0, 1, 3), reason: place);
        }
      }
    }
  });

  testWidgets('every weekly card has a tab, and a finished one says so', (
    tester,
  ) async {
    final card = guide.weeklyDrop.single.toJson();
    final edition = Edition.fromJson({
      ...guide.toJson(),
      'weekly_drop': [
        for (final n in [1, 2, 3])
          {...card, 'id': '${card['id']}-$n', 'headline': 'Headline $n'},
      ],
    });
    final stage = await Stage.open(
      tester,
      edition: edition,
      state: const AppState(),
    );
    String tab(int n) => UiText.cardOf.fill([n, 3]);
    expect(find.byType(WeeklyDeck), findsOneWidget);
    expect(find.text('Headline 1'), findsOneWidget);
    await stage.press(tab(3));
    expect(find.text('Headline 3'), findsOneWidget);
    expect(find.text('Headline 1'), findsNothing);
    await stage.press(UiText.markRead.text);
    expect(find.text('Headline 1'), findsOneWidget, reason: 'the next unread');
    expect(
      (stage.named(tab(3)).evaluate().single.widget as Tap).value,
      UiText.cardDone.text,
    );
    await stage.press(UiText.markRead.text);
    await stage.press(UiText.markRead.text);
    expect(find.text(AppCopy.weeklyDropEnd), findsOneWidget);
  });

  testWidgets('a wide shield shows all of its parts at once', (tester) async {
    final stage = await Stage.open(tester, device: Device.largeTablet);
    await stage.tab(AppTab.shield);
    expect(stage.named(UiText.partTexts.text), findsNothing);
    expect(find.text(AppCopy.triageTitle), findsOneWidget);
    expect(find.text(UiText.stillUsTitle.text), findsOneWidget);
    expect(find.text(UiText.textsTitle.text), findsOneWidget);
  });
}

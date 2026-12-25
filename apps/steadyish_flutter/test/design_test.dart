import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/controls.dart';
import 'package:steadyish_flutter/src/frame.dart';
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

  group('the handle', () {
    for (final device in Device.values) {
      testWidgets('is the same size for all three on ${device.name}', (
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
          final tabs = [for (final tab in _tabs) at(tester, stage.named(tab))];
          for (final tab in tabs) {
            expect(tab.width, closeTo(tabs.first.width, 0.01));
            expect(tab.width, greaterThanOrEqualTo(56));
            expect(tab.height, greaterThanOrEqualTo(56));
          }
          final help = at(tester, stage.named(_help));
          expect(help.shortestSide, greaterThanOrEqualTo(48));

          // It is on the side of the thumb, or at the bottom of a rail there.
          final middle = device.size.width / 2;
          expect(
            help.center.dx,
            thumb == ThumbSide.right ? greaterThan(middle) : lessThan(middle),
          );
          for (final tab in tabs) {
            final gap = tab.left >= help.right
                ? tab.left - help.right
                : help.left >= tab.right
                ? help.left - tab.right
                : help.top - tab.bottom;
            expect(gap, greaterThanOrEqualTo(8));
          }
        }
      });
    }

    testWidgets('gives way to the keyboard', (tester) async {
      await Stage.open(tester);
      expect(find.byType(Handle), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      expect(find.byType(Handle), findsNothing);
    });
  });

  testWidgets('988 is one tap away in every place', (tester) async {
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
        final isCard = stage.model.sheet == TwinSheet.crisis;
        final key = at(
          tester,
          onTop(stage.named(isCard ? UiText.call988.text : _help)),
        );
        final screen = Offset.zero & device.size;
        expect(
          screen.contains(key.topLeft) && screen.contains(key.bottomRight),
          isTrue,
          reason: '$place on ${device.name}: $key',
        );
      }
    }
  });

  testWidgets('comfort and about never push the page down', (tester) async {
    for (final (device, scale) in [
      (Device.narrow, 3.1),
      (Device.small, 3.1),
      (Device.phone, 1.0),
    ]) {
      for (final tab in AppTab.values) {
        final stage = await Stage.open(
          tester,
          device: device,
          textScale: scale,
        );
        await stage.tab(tab);
        final keys = [
          for (final name in [UiText.comfort, UiText.about])
            at(tester, stage.named(name.text)),
        ];
        expect(keys.first.top, keys.last.top, reason: 'side by side');
        for (final key in keys) {
          expect(key.width, 48);
          expect(key.height, lessThan(56));
        }
        final title = at(tester, find.byType(PaintedTitle));
        expect(title.bottom - device.top, lessThan(device.size.height * 0.3));
      }
    }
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
    double sink() {
      final pens = tester.widgetList<CustomPaint>(
        find.descendant(
          of: stage.named(UiText.about.text),
          matching: find.byType(CustomPaint),
        ),
      );
      return pens.map((p) => p.painter).whereType<BodyPen>().single.sink;
    }

    expect(sink(), 0);
    final thumb = await tester.startGesture(
      tester.getCenter(stage.named(UiText.about.text)),
    );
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
    BodyPen pen(String name) => tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: stage.named(name),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((paint) => paint.painter)
        .whereType<BodyPen>()
        .single;
    await tester.pumpAndSettle();
    expect(pen(AppCopy.tabShield).isIn, isTrue);
    expect(pen(AppCopy.tabShield).sink, 4);
    expect(pen(AppCopy.tabResets).isIn, isFalse);
    expect(pen(AppCopy.tabResets).sink, 0);
  });

  group('an open reset', () {
    testWidgets('fits its stone, the word and the breaths on one screen', (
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
          final help = at(tester, stage.named(_help));
          final floor = help.width > 0 && help.top > stone.top
              ? device.size.height - (stage.isRail ? 0 : 87)
              : device.size.height;
          final word = at(
            tester,
            find.widgetWithText(FittedLine, UiText.breatheIn.text),
          );
          final reason = '${reset.title} on ${device.name}';
          expect(stone.bottom, lessThan(floor), reason: reason);
          expect(word.bottom + 24, lessThan(floor), reason: reason);
        }
      }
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

    testWidgets('replaces the tabs with what the stone needs', (tester) async {
      final stage = await Stage.open(tester);
      await stage.reset(silentReset);
      expect(stage.named(AppCopy.tabShield), findsNothing);
      await stage.press(UiText.startHandsFree.text);
      await stage.press(UiText.pausePacer.text);
      await stage.press(UiText.resumePacer.text);
      final pacer = stage.model.pacer!;
      pacer.tick(pacer.pattern.cycleMs * pacer.pattern.cycles);
      await tester.pump();
      await stage.press(UiText.startOver.text);
      await stage.press(UiText.allResets.text);
      expect(find.byType(PocketStone), findsNothing);
      expect(stage.named(AppCopy.tabShield), findsOneWidget);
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

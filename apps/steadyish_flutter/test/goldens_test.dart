import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/controls.dart';
import 'package:steadyish_flutter/src/lifelines_tab.dart';
import 'package:steadyish_flutter/src/shield_tab.dart';
import 'package:steadyish_flutter/steadyish_flutter.dart';

import 'support/repo.dart';
import 'support/stage.dart';

/// Pictures of the screens people see most.
///
/// After a change on purpose, look at the new ones before committing them:
/// `flutter test --update-goldens apps/steadyish_flutter/test/goldens_test.dart`
void main() {
  for (final palette in PaletteId.values) {
    testWidgets('looks right in ${palette.label}', (tester) async {
      await _show(tester, Device.phone, _screens, palette: palette);
      await _compare('${palette.wire}.png');
    });
  }

  testWidgets('looks right with the largest text on the narrowest screen', (
    tester,
  ) async {
    await _show(tester, Device.narrow, _screens, textScale: 3.1);
    await _compare('largest_text.png');
  });

  testWidgets('looks right on a phone on its side', (tester) async {
    await _show(tester, Device.sideways, const [
      _Screen.instrument,
      _Screen.lifelines,
    ]);
    await _compare('sideways.png');
  });

  testWidgets('looks right on a tablet, for a left thumb', (tester) async {
    await _show(tester, Device.tablet, const [
      _Screen.guide,
      _Screen.instrument,
      _Screen.shield,
    ], thumbSide: ThumbSide.left);
    await _compare('tablet.png');
  });
}

Future<void> _compare(String picture) =>
    expectLater(find.byType(Row).first, matchesGoldenFile('goldens/$picture'));

/// One of the screens in a picture.
enum _Screen {
  /// The first page people see.
  lifelines,

  /// Two program cards further down.
  guide(ProgramCard),

  /// All the moments.
  resets,

  /// A reset, part of the way through the second breath.
  instrument,

  /// Today's list.
  shield,

  /// Texts to copy.
  texts(MessageCard),

  /// The card with 988.
  crisis;

  const _Screen([this.goesTo]);

  /// Scrolls to the first of these, if any.
  final Type? goesTo;

  void prepare(TwinModel model) {
    switch (this) {
      case lifelines || guide:
        break;
      case resets:
        model.select(AppTab.resets);
      case instrument:
        model
          ..select(AppTab.resets)
          ..open(silentReset);
        model.pacer!
          ..startWithoutHolding()
          ..tick(model.pacer!.pattern.cycleMs + 2600);
      case shield || texts:
        model.select(AppTab.shield);
      case crisis:
        model.show(TwinSheet.crisis);
    }
  }
}

const List<_Screen> _screens = _Screen.values;

/// Several screens side by side, in one picture.
Future<void> _show(
  WidgetTester tester,
  Device device,
  List<_Screen> screens, {
  PaletteId palette = PaletteId.daylight,
  ThumbSide thumbSide = ThumbSide.right,
  double textScale = 1,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(
      device.size.width * screens.length,
      device.size.height,
    );
  addTearDown(tester.view.reset);
  final comfort = ComfortSettings(palette: palette, thumbSide: thumbSide);
  final models = {
    for (final screen in screens)
      screen: TwinModel(
        edition: guide,
        state: usedState.copyWith(
          tab: AppTab.lifelines,
          retiredNotice: 0,
          comfort: comfort,
        ),
        today: DateTime.utc(2027, 1, 5),
      ),
  };
  for (final MapEntry(key: screen, value: model) in models.entries) {
    screen.prepare(model);
    addTearDown(model.dispose);
  }
  await tester.pumpWidget(
    WidgetsApp(
      color: const Color(0xFF000000),
      debugShowCheckedModeBanner: false,
      builder: (context, _) => Row(
        children: [
          for (final MapEntry(key: screen, value: model) in models.entries)
            SizedBox.fromSize(
              key: ValueKey(screen),
              size: device.size,
              child: MediaQuery(
                data: MediaQueryData(
                  size: device.size,
                  padding: EdgeInsets.fromLTRB(
                    device.side,
                    device.top,
                    device.side,
                    device.bottom,
                  ),
                  textScaler: TextScaler.linear(textScale),
                ),
                child: ClipRect(child: SteadyishTwin(model: model)),
              ),
            ),
        ],
      ),
    ),
  );
  for (final screen in screens) {
    Finder inside(Finder finder) =>
        find.descendant(of: find.byKey(ValueKey(screen)), matching: finder);
    if (screen == _Screen.texts) {
      final part = inside(
        find.byWidgetPredicate(
          (w) => w is Tap && w.label == UiText.partTexts.text,
        ),
      );
      tester.widget<Tap>(part).onTap!();
      await tester.pump();
    }
    if (screen.goesTo case final kind?) {
      unawaited(
        Scrollable.ensureVisible(
          tester.element(inside(find.byType(kind)).first),
          alignment: 0.02,
        ),
      );
    }
  }
  await tester.pump();
  // Keys have come up again and the stone has settled.
  await tester.pump(const Duration(seconds: 1));
}

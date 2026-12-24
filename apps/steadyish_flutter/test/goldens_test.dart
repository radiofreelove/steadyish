import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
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
      await expectLater(
        find.byType(Row).first,
        matchesGoldenFile('goldens/${palette.wire}.png'),
      );
    });
  }

  testWidgets('looks right with the largest text on the narrowest screen', (
    tester,
  ) async {
    await _show(tester, Device.narrow, _screens, textScale: 3.1);
    await expectLater(
      find.byType(Row).first,
      matchesGoldenFile('goldens/largest_text.png'),
    );
  });

  testWidgets('looks right on a phone on its side', (tester) async {
    await _show(tester, Device.sideways, [_reset]);
    await expectLater(
      find.byType(Row).first,
      matchesGoldenFile('goldens/sideways.png'),
    );
  });

  testWidgets('looks right on a tablet, for a left thumb', (tester) async {
    await _show(tester, Device.tablet, [
      _lifelines,
      _crisis,
    ], thumbSide: ThumbSide.left);
    await expectLater(
      find.byType(Row).first,
      matchesGoldenFile('goldens/tablet.png'),
    );
  });
}

typedef _Screen = void Function(TwinModel);

void _lifelines(TwinModel model) => model
  ..send(ToggleDropRead(guide.weeklyDrop.single.id))
  ..select(AppTab.lifelines);

void _reset(TwinModel model) {
  model
    ..select(AppTab.resets)
    ..open(silentReset);
  // Part of the way through the second breath.
  model.pacer!
    ..startWithoutHolding()
    ..tick(model.pacer!.pattern.cycleMs + 2600);
}

void _shield(TwinModel model) => model.select(AppTab.shield);

void _crisis(TwinModel model) => model.show(TwinSheet.crisis);

const List<_Screen> _screens = [_lifelines, _reset, _shield, _crisis];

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
  final models = [
    for (final prepare in screens)
      _model(prepare, ComfortSettings(palette: palette, thumbSide: thumbSide)),
  ];
  for (final model in models) {
    addTearDown(model.dispose);
  }
  await tester.pumpWidget(
    WidgetsApp(
      color: const Color(0xFF000000),
      debugShowCheckedModeBanner: false,
      builder: (context, _) => Row(
        children: [
          for (final model in models)
            SizedBox.fromSize(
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
}

TwinModel _model(_Screen prepare, ComfortSettings comfort) {
  final model = TwinModel(
    edition: guide,
    state: usedState.copyWith(retiredNotice: 0, comfort: comfort),
    today: DateTime.utc(2027, 1, 5),
  );
  prepare(model);
  return model;
}

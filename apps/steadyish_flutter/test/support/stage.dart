import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/chrome.dart';
import 'package:steadyish_flutter/src/controls.dart';
import 'package:steadyish_flutter/src/sheets.dart';
import 'package:steadyish_flutter/steadyish_flutter.dart';

import 'repo.dart';

/// A screen to test on.
enum Device {
  /// The narrowest window an iPad gives, and a zoomed small iPhone.
  narrow(Size(320, 568), top: 20),

  /// iPhone SE.
  small(Size(375, 667), top: 20),

  /// iPhone 17.
  phone(Size(393, 852), top: 59, bottom: 34),

  /// The largest iPhones.
  large(Size(430, 932), top: 59, bottom: 34),

  /// iPhone 17 on its side.
  sideways(Size(852, 393), side: 59, bottom: 21),

  /// iPad mini.
  tablet(Size(768, 1024), top: 24, bottom: 20),

  /// iPad Pro 13-inch.
  largeTablet(Size(1024, 1366), top: 24, bottom: 20);

  const Device(this.size, {this.top = 0, this.bottom = 0, this.side = 0});

  /// Points across and down.
  final Size size;

  /// Points under the camera.
  final double top;

  /// Points under the home bar.
  final double bottom;

  /// Points at each side of a phone on its side.
  final double side;
}

/// Tall enough to draw a whole page without scrolling.
const tall = 16000.0;

/// A reader who has used everything at least once.
final AppState usedState = AppState(
  tab: AppTab.shield,
  retiredNotice: 2,
  personal: PersonalState(
    includeKids: true,
    savedLifelines: [guide.lifelines[2].id, guide.lifelines[7].id],
    lifelineProgress: {
      guide.lifelines[2].id: LifelineProgress.applied,
      guide.lifelines[7].id: LifelineProgress.toCheck,
    },
    favoriteResets: [guide.resets[4].id],
    fillValues: const {ScriptToken.name: 'Bartholomew from accounting'},
    triage: const TriageCard(
      first: TriageItem(text: 'Refill the nausea prescription before five'),
      second: TriageItem(text: 'Call the school', done: true),
      delegate: TriageItem(text: 'Dog'),
      leaveUndone: 'Thank-you notes',
    ),
  ),
);

/// Every place in the app, with whatever makes it hardest to lay out.
final Map<String, Future<void> Function(Stage)> places = {
  'lifelines': (s) async {
    await s.tab(AppTab.lifelines);
    await s.unfold(UiText.programDetails.text);
  },
  'lifelines, caught up': (s) async {
    for (final card in guide.weeklyDrop) {
      s.model.send(ToggleDropRead(card.id));
    }
    await s.tab(AppTab.lifelines);
  },
  'resets': (s) => s.tab(AppTab.resets),
  for (final stage in PacerStage.values)
    'reset, ${stage.name}': (s) async {
      await s.reset(silentReset);
      final pacer = s.model.pacer!;
      if (stage != PacerStage.ready) pacer.startWithoutHolding();
      if (stage == PacerStage.paused) pacer.pause();
      if (stage == PacerStage.finished) {
        pacer.tick(pacer.pattern.cycleMs * pacer.pattern.cycles);
      }
      await s.tester.pump();
      await s.unfold(UiText.transcript.text);
    },
  for (final stage in SpokenStage.values)
    'spoken version, ${stage.name}': (s) async {
      await s.reset(recordedReset);
      s.model.say(stage);
      await s.tester.pump();
    },
  'shield, today': (s) => s.tab(AppTab.shield),
  'shield, cleared': (s) async {
    s.model.send(const ResetForTomorrow());
    await s.tab(AppTab.shield);
  },
  'shield, texts': (s) => s.shield(UiText.partTexts),
  'shield, still us': (s) => s.shield(UiText.stillUsTitle),
  for (final sheet in TwinSheet.values)
    'sheet, ${sheet.name}': (s) async {
      if (sheet == TwinSheet.glossary) await s.reset(silentReset);
      s.model.show(sheet);
      await s.tester.pump();
    },
};

/// The twin on a pretend device.
final class Stage {
  Stage._(this.tester, this.model);

  /// Drives it.
  final WidgetTester tester;

  /// State of the app.
  final TwinModel model;

  /// Starts the app.
  static Future<Stage> open(
    WidgetTester tester, {
    Device device = Device.phone,
    double height = 0,
    double textScale = 1,
    AppState? state,
    Edition? edition,
    bool isDark = false,
    bool moreContrast = false,
    bool boldText = false,
    bool isStill = true,
  }) async {
    final size = height > 0 ? Size(device.size.width, height) : device.size;
    final insets = FakeViewPadding(
      left: device.side,
      right: device.side,
      top: device.top,
      bottom: device.bottom,
    );
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = insets
      ..viewPadding = insets;
    tester.platformDispatcher
      ..textScaleFactorTestValue = textScale
      ..platformBrightnessTestValue = isDark
          ? Brightness.dark
          : Brightness.light
      ..accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
        highContrast: moreContrast,
        boldText: boldText,
        disableAnimations: isStill,
      );
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final model = TwinModel(
      edition: edition ?? guide,
      state: state ?? usedState,
      today: DateTime.utc(2027, 1, 5),
    );
    addTearDown(model.dispose);
    await tester.pumpWidget(
      WidgetsApp(
        key: UniqueKey(),
        color: const Color(0xFF000000),
        debugShowCheckedModeBanner: false,
        builder: (context, _) => SteadyishTwin(model: model),
      ),
    );
    return Stage._(tester, model);
  }

  /// Whether the dock stands at the side.
  bool get isRail => tester.widget<Dock>(find.byType(Dock)).isRail;

  /// Opens a tab.
  Future<void> tab(AppTab tab) async {
    model.select(tab);
    await tester.pump();
  }

  /// Opens a reset.
  Future<void> reset(ResetItem reset) async {
    model
      ..select(AppTab.resets)
      ..open(reset);
    await tester.pump();
  }

  /// Opens a part of the shield. A wide page shows all of them already.
  Future<void> shield(UiText part) async {
    await tab(AppTab.shield);
    if (named(part.text).evaluate().isNotEmpty) await press(part.text);
  }

  /// The control that a screen reader calls [label], if it is on the page.
  Finder named(String label) => find.byWidgetPredicate(
    (w) =>
        (w is Tap && w.label == label) || (w is CheckBox && w.label == label),
    description: 'a control named "$label"',
  );

  /// Runs what a double tap on [label] would run in a screen reader.
  Future<void> press(String label) async {
    final control = named(label).evaluate().first.widget;
    (control is Tap ? control.onTap : (control as CheckBox).onChange)!();
    await tester.pump();
  }

  /// Opens the first fold called [title].
  Future<void> unfold(String title) => press(title);
}

/// Everything on the screen that is cut off, off the side, too small to tap or
/// in the way of something else, and every word that is broken in two.
List<String> layoutProblems(WidgetTester tester) {
  final problems = <String>[];
  final width = tester.view.physicalSize.width;
  for (final (_, text) in _shown<RenderParagraph>(find.byType(RichText))) {
    final words = text.text.toPlainText();
    final rect = rectOf(text);
    if (text.textSize.height > text.size.height + 0.5) {
      problems.add('"$words" is cut off at the bottom');
    }
    if (text.textSize.width > text.size.width + 0.5) {
      problems.add('"$words" is cut off at the side');
    }
    for (final word in brokenWords(text)) {
      problems.add('"$words" is broken at "$word"');
    }
    if (_areaOf(text, Axis.horizontal) != null) continue;
    if (rect.left < -0.5 || rect.right > width + 0.5) {
      problems.add('"$words" runs off the side: $rect');
    }
  }
  final targets = [
    for (final (element, box) in _shown<RenderBox>(
      find.byWidgetPredicate(
        (w) => w is Tap || w is CheckBox || w is LineField,
        description: 'controls',
      ),
    ))
      (
        name: _nameOf(element.widget),
        rect: rectOf(box),
        // A page scrolls under the dock, so only neighbors can collide.
        page: _areaOf(box, Axis.vertical),
      ),
  ];
  for (final (index, target) in targets.indexed) {
    if (target.rect.height < 48 || target.rect.width < 48) {
      problems.add('"${target.name}" is too small to tap: ${target.rect.size}');
    }
    for (final other in targets.skip(index + 1)) {
      if (other.page == target.page &&
          target.rect.deflate(0.1).overlaps(other.rect)) {
        problems.add('"${target.name}" overlaps "${other.name}"');
      }
    }
  }
  return problems;
}

/// Text that is too close in color to something behind it.
///
/// It looks at the finished picture. The blurred edge of a letter has every
/// color in between, so only a pixel with the same color as its neighbors
/// counts as part of a surface.
Future<List<String>> contrastProblems(
  WidgetTester tester, {
  required double atLeast,
}) async {
  final (width, pixels) = (await tester.runAsync(() async {
    final image = await captureImage(tester.allElements.first);
    final bytes = await image.toByteData();
    return (image.width, bytes!);
  }))!;
  final height = pixels.lengthInBytes ~/ 4 ~/ width;
  int colorAt(int x, int y) => pixels.getUint32((y * width + x) * 4) >> 8;
  // A gradient changes a little from one pixel to the next.
  bool isFlat(int here, int next) => [16, 8, 0].every(
    (channel) => ((here >> channel & 255) - (next >> channel & 255)).abs() < 5,
  );

  final problems = <String>[];
  for (final (_, text) in _shown<RenderParagraph>(find.byType(RichText))) {
    final corner = text.localToGlobal(Offset.zero);
    for (final run in _runsOf(text)) {
      final surfaces = <int, int>{};
      var all = 0;
      for (final box in run.boxes) {
        final area = box
            .toRect()
            .shift(corner)
            .intersect(Rect.fromLTRB(0, 0, width - 1, height - 1));
        for (var y = area.top.ceil(); y < area.bottom.floor(); y++) {
          for (var x = area.left.ceil(); x < area.right.floor(); x++) {
            final here = colorAt(x, y);
            if (isFlat(here, colorAt(x + 1, y)) &&
                isFlat(here, colorAt(x, y + 1))) {
              final shade = here & 0xF8F8F8;
              surfaces[shade] = (surfaces[shade] ?? 0) + 1;
              all++;
            }
          }
        }
      }
      var letters = 0;
      for (final MapEntry(key: rgb, value: count) in surfaces.entries) {
        final color = Color(0xFF000000 | rgb);
        final ratio = _contrast(run.color, color);
        if (ratio < 1.5) {
          letters += count;
        } else if (count > all * 0.05 &&
            ratio < atLeast - 0.2 &&
            _contrast(run.line, color) > 1.2) {
          problems.add('"${run.words}" has only ${ratio.toStringAsFixed(2)}');
        }
      }
      if (letters > all * 0.9) problems.add('"${run.words}" is invisible');
    }
  }
  return problems;
}

double _contrast(Color one, Color other) {
  final (a, b) = (one.computeLuminance(), other.computeLuminance());
  return (max(a, b) + 0.05) / (min(a, b) + 0.05);
}

typedef _Run = ({String words, Color color, Color line, List<TextBox> boxes});

/// Every run of one color in a paragraph, and where it is.
Iterable<_Run> _runsOf(RenderParagraph text) sync* {
  final parts = <(String, TextStyle?)>[];
  void walk(InlineSpan span, TextStyle? inherited) {
    if (span is! TextSpan) {
      // Something else that stands in the line, as wide as one letter.
      parts.add(('\uFFFC', null));
      return;
    }
    final style = inherited?.merge(span.style) ?? span.style;
    if (span.text case final words? when words.isNotEmpty) {
      parts.add((words, style));
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      walk(child, style);
    }
  }

  walk(text.text, null);
  var start = 0;
  for (final (words, style) in parts) {
    final end = start + words.length;
    if (style?.color case final color?) {
      yield (
        words: words,
        color: color,
        line: style?.decorationColor ?? color,
        boxes: text.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        ),
      );
    }
    start = end;
  }
}

String _nameOf(Widget widget) => switch (widget) {
  Tap(:final label) ||
  CheckBox(:final label) ||
  LineField(:final label) => label,
  _ => '$widget',
};

/// Everything drawn on the top layer. A sheet hides what is behind it.
Finder onTop(Finder finder) {
  final sheet = find.byType(SheetFrame);
  return sheet.evaluate().isEmpty
      ? finder
      : find.descendant(of: sheet, matching: finder);
}

Iterable<(Element, T)> _shown<T extends RenderBox>(Finder finder) sync* {
  for (final element in onTop(finder).evaluate()) {
    final box = element.renderObject;
    if (box is T && box.hasSize) yield (element, box);
  }
}

/// The part of the screen that scrolls [object] along [axis], if any does.
RenderObject? _areaOf(RenderObject object, Axis axis) {
  for (var area = object.parent; area != null; area = area.parent) {
    if (area is RenderAbstractViewport && _axisOf(area) == axis) return area;
  }
  return null;
}

Axis _axisOf(RenderAbstractViewport area) => axisDirectionToAxis(
  Scrollable.of((area.debugCreator! as DebugCreator).element).axisDirection,
);

/// The smallest upright box around [box] on the screen.
Rect rectOf(RenderBox box) =>
    MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

/// Words that end on one line and go on in the next, without a hyphen.
List<String> brokenWords(RenderParagraph text) {
  final words = text.text.toPlainText();
  // A single line cannot break anything.
  final line = text.getMaxIntrinsicWidth(double.infinity);
  if (line <= text.size.width) return const [];
  final broken = <String>[];
  for (final match in RegExp("[A-Za-z0-9'\u2019]{2,}").allMatches(words)) {
    final boxes = text.getBoxesForSelection(
      TextSelection(baseOffset: match.start, extentOffset: match.end),
    );
    if (boxes.any((box) => (box.top - boxes.first.top).abs() > 2)) {
      broken.add(match[0]!);
    }
  }
  return broken;
}

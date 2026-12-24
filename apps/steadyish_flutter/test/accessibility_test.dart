import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/generated/design_tokens.g.dart';
import 'package:steadyish_flutter/src/pocket_stone.dart';
import 'package:steadyish_flutter/src/sheets.dart';
import 'package:steadyish_flutter/steadyish_flutter.dart';

import 'support/repo.dart';
import 'support/stage.dart';

/// Tall enough to draw a whole page without scrolling.
const _tall = 16000.0;

void main() {
  for (final palette in PaletteId.values) {
    testWidgets('${palette.wire}: text stands out from what is behind it', (
      tester,
    ) async {
      final problems = <String>[];
      for (final MapEntry(key: place, value: visit) in places.entries) {
        final stage = await Stage.open(
          tester,
          height: place.startsWith('lifelines') ? _tall : 6000,
          state: usedState.copyWith(comfort: ComfortSettings(palette: palette)),
        );
        await visit(stage);
        final low = await contrastProblems(
          tester,
          steadyishPalettes[palette]!,
          atLeast: palette.isHighContrast ? 7 : 4.5,
        );
        problems.addAll([for (final problem in low) '$place: $problem']);
      }
      expect(problems, isEmpty);
    });
  }

  testWidgets('every page starts with one heading and names its tab', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final (tab, title) in [
      (AppTab.lifelines, AppCopy.tabLifelines),
      (AppTab.resets, AppCopy.tabResets),
      (AppTab.shield, AppCopy.tabShield),
    ]) {
      final stage = await Stage.open(tester, height: _tall);
      await stage.tab(tab);
      final nodes = _spoken(tester);
      expect(nodes.firstWhere(_isHeading).label, title);
      expect([
        for (final node in nodes)
          if (_isButton(node) && _isSelected(node)) node.label,
      ], contains(title));
    }
    handle.dispose();
  });

  testWidgets('a program card reads in the order it is written', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final stage = await Stage.open(tester, height: _tall);
    await stage.tab(AppTab.lifelines);
    final program = AppView.lifelines(guide, stage.model.state).first;
    final said = [for (final node in _spoken(tester)) node.label];
    final start = said.indexOf(program.name);
    expect(said.sublist(start - 2, start + 6), [
      program.liveStatus.label,
      UiText.minutesToApply.fill([program.applyMinutes]),
      program.name,
      program.tagline,
      '${UiText.theCatch.text}\n${program.theCatch}',
      UiText.programDetails.text,
      '${UiText.save.text}, ${program.name}',
      '${UiText.openSite.text}, ${program.name}',
    ]);
    handle.dispose();
  });

  testWidgets('links, buttons and check boxes say which one they are', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final stage = await Stage.open(tester, height: _tall);
    await stage.tab(AppTab.lifelines);
    final program = AppView.lifelines(guide, stage.model.state).first;
    SemanticsNode node(String label) =>
        _spoken(tester).firstWhere((n) => n.label == label);
    final site = node('${UiText.openSite.text}, ${program.name}');
    expect(site.flagsCollection.isLink, isTrue);
    expect(_isButton(site), isFalse);
    expect(_isButton(node('${UiText.save.text}, ${program.name}')), isTrue);
    expect(
      node(AppCopy.kidsToggleLabel).flagsCollection.isToggled,
      ui.Tristate.isTrue,
    );
    handle.dispose();
  });

  testWidgets('the page behind a sheet is out of reach', (tester) async {
    final handle = tester.ensureSemantics();
    final stage = await Stage.open(tester, height: _tall);
    stage.model.show(TwinSheet.crisis);
    await tester.pump();
    final said = [for (final node in _spoken(tester)) node.label];
    expect(said.take(2), [UiText.close.text, AppCopy.crisisLinkLabel]);
    expect(said, isNot(contains(AppCopy.tabLifelines)));
    handle.dispose();
  });

  testWidgets('the pacer runs from one control that tells where it is', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final stage = await Stage.open(tester, height: _tall);
    await stage.reset(silentReset);
    SemanticsNode stone() =>
        _spoken(tester).firstWhere((n) => n.label == UiText.pacerLabel.text);
    expect(stone().value, startsWith(UiText.holdToStart.text));
    tester.semantics.tap(find.semantics.byLabel(UiText.pacerLabel.text));
    await tester.pump();
    expect(stone().value, startsWith(UiText.breatheIn.text));
    expect(stone().value, contains('1'));
    handle.dispose();
  });

  group('Reduce Motion', () {
    Future<bool> movesDuringBreath(
      WidgetTester tester, {
      required bool isStill,
    }) async {
      final stage = await Stage.open(tester, isStill: isStill);
      await stage.reset(silentReset);
      stage.model.pacer!.startWithoutHolding();
      await tester.pump();
      Future<List<int>> picture() async => (await tester.runAsync(() async {
        final stone = tester.element(find.byType(PocketStone));
        final bytes = await (await captureImage(stone)).toByteData();
        return bytes!.buffer.asUint8List();
      }))!;
      await tester.pump(const Duration(milliseconds: 300));
      final first = await picture();
      await tester.pump(const Duration(milliseconds: 900));
      return !listEquals(first, await picture());
    }

    testWidgets('on: nothing moves while a breath goes in', (tester) async {
      expect(await movesDuringBreath(tester, isStill: true), isFalse);
    });

    testWidgets('off: the bubble travels', (tester) async {
      expect(await movesDuringBreath(tester, isStill: false), isTrue);
    });
  });

  testWidgets('Reduce Transparency has nothing to change', (tester) async {
    for (final MapEntry(key: place, value: visit) in places.entries) {
      final stage = await Stage.open(tester);
      await visit(stage);
      for (final color in [
        for (final box in tester.widgetList<DecoratedBox>(
          find.byType(DecoratedBox),
        ))
          ?(box.decoration as BoxDecoration).color,
        for (final box in tester.widgetList<ColoredBox>(
          find.descendant(
            of: find.byType(LookScope),
            matching: find.byType(ColoredBox),
          ),
        ))
          if (box.color != dimmed) box.color,
      ]) {
        expect(color.a, 1, reason: place);
      }
    }
  });
}

List<SemanticsNode> _spoken(WidgetTester tester) =>
    tester.semantics.simulatedAccessibilityTraversal().toList();

bool _isHeading(SemanticsNode node) => node.flagsCollection.isHeader;

bool _isButton(SemanticsNode node) => node.flagsCollection.isButton;

bool _isSelected(SemanticsNode node) =>
    node.flagsCollection.isSelected == ui.Tristate.isTrue;

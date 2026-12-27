import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:steadyish_flutter/src/controls.dart';
import 'package:steadyish_flutter/src/generated/design_tokens.g.dart';
import 'package:steadyish_flutter/src/lettering.dart';
import 'package:steadyish_flutter/src/lifelines_tab.dart';
import 'package:steadyish_flutter/src/pocket_stone.dart';
import 'package:steadyish_flutter/src/sheets.dart';
import 'package:steadyish_flutter/src/surfaces.dart';
import 'package:steadyish_flutter/steadyish_flutter.dart';

import 'support/repo.dart';
import 'support/stage.dart';

void main() {
  testWidgets('finds help from any tab, without a connection', (tester) async {
    for (final tab in AppTab.values) {
      final stage = await Stage.open(tester, state: const AppState());
      await stage.tab(tab);
      await stage.press(
        '${UiText.crisisShort.text}. ${AppCopy.crisisLinkLabel}',
      );
      expect(find.text(UiText.emergency.text), findsOneWidget);
      await stage.press(UiText.call988.text);
      await stage.press(UiText.callHelpline.text);
      expect(stage.model.opened, ['tel:988', 'tel:888-793-9355']);
      await stage.press(UiText.close.text);
      expect(find.text(UiText.emergency.text), findsNothing);
    }
  });

  testWidgets('saves a program, tracks local status, shares, and reports', (
    tester,
  ) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.press(UiText.openSaved.fill([0]));
    expect(find.text(UiText.savedEmpty.text), findsOneWidget);
    await stage.press(UiText.close.text);

    final program = AppView.lifelines(guide, stage.model.state).first;
    await stage.press('${UiText.shareText.text}, ${program.name}');
    expect(
      stage.model.shared.single,
      '${program.name}\n${program.tagline}\n${program.url}',
    );

    await stage.press('${UiText.save.text}, ${program.name}');
    expect(
      stage.model.state.personal.lifelineProgress[program.id],
      LifelineProgress.toCheck,
    );
    await stage.press(
      '${UiText.lifelineStatus.text}, ${LifelineProgress.applied.label}, '
      '${program.name}',
    );
    expect(
      stage.model.state.personal.lifelineProgress[program.id],
      LifelineProgress.applied,
    );

    await stage.press(UiText.openSaved.fill([1]));
    expect(find.byType(ProgramCard).evaluate().last.widget, isA<ProgramCard>());
    expect(stage.named('${UiText.saved.text}, ${program.name}'), findsWidgets);
    await stage.press(
      '${UiText.lifelineStatus.text}, ${LifelineProgress.waiting.label}, '
      '${program.name}',
    );
    expect(
      stage.model.state.personal.lifelineProgress[program.id],
      LifelineProgress.waiting,
    );

    await stage.unfold(UiText.programDetails.text);
    await stage.press('${UiText.reportProgram.text}, ${program.name}');
    final mailto = stage.model.opened.last;
    expect(mailto, startsWith('mailto:editorial@readsteadyish.com?subject='));
    expect(Uri.decodeComponent(mailto), contains(program.id));
    expect(Uri.decodeComponent(mailto), contains(program.url));
  });

  testWidgets(
    'edits private notes, filters SavedSheet by status, and undoes removal with status and note intact',
    (tester) async {
      final stage = await Stage.open(tester, state: const AppState());
      final visible = AppView.lifelines(guide, stage.model.state);
      final first = visible[0];
      final second = visible[1];

      stage.model
        ..send(ToggleSavedLifeline(first.id))
        ..send(SetLifelineProgress(first.id, LifelineProgress.applied))
        ..send(ToggleSavedLifeline(second.id))
        ..send(SetLifelineProgress(second.id, LifelineProgress.waiting));
      await tester.pump();

      await stage.press(UiText.openSaved.fill([2]));

      // Type a private note on the first saved program inside SavedSheet.
      final noteField = find.descendant(
        of: find.byWidgetPredicate(
          (w) =>
              w is LineField &&
              w.label == '${UiText.lifelineNote.text}, ${first.name}',
        ),
        matching: find.byType(EditableText),
      );
      await tester.enterText(
        noteField.last,
        'Sarah Chen (social worker) - check Jan 4',
      );
      await tester.pump();
      expect(
        stage.model.state.personal.lifelineNotes[first.id],
        'Sarah Chen (social worker) - check Jan 4',
      );
      expect(find.text(UiText.staysHere.text), findsWidgets);

      // Filter by Waiting: only the second program remains visible.
      await stage.press(
        UiText.categoryCount.fill([LifelineProgress.waiting.label, 1]),
      );
      expect(find.byKey(ValueKey('saved.${second.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('saved.${first.id}')), findsNothing);

      // Filter by Not a fit (0 matches): shows calm empty state and Show all saved.
      await stage.press(
        UiText.categoryCount.fill([LifelineProgress.notAFit.label, 0]),
      );
      expect(find.text(UiText.noSavedMatchingFilter.text), findsOneWidget);
      await stage.press(UiText.showAllSaved.text);
      expect(find.byKey(ValueKey('saved.${first.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('saved.${second.id}')), findsOneWidget);

      // Remove the first program inside SavedSheet and tap Undo.
      final savedCard = find.byKey(ValueKey('saved.${first.id}'));
      final unsaveInSheet = find.descendant(
        of: savedCard,
        matching: find.byWidgetPredicate(
          (w) => w is Tap && w.label == '${UiText.saved.text}, ${first.name}',
        ),
      );
      tester.widget<Tap>(unsaveInSheet).onTap!();
      await tester.pump();
      expect(
        stage.model.state.personal.savedLifelines,
        isNot(contains(first.id)),
      );
      expect(
        find.descendant(
          of: find.byType(SheetFrame),
          matching: find.text(UiText.removedProgram.fill([first.name])),
        ),
        findsOneWidget,
      );

      await stage.press(UiText.undo.text);
      expect(stage.model.state.personal.savedLifelines, contains(first.id));
      expect(
        stage.model.state.personal.lifelineProgress[first.id],
        LifelineProgress.applied,
      );
      expect(
        stage.model.state.personal.lifelineNotes[first.id],
        'Sarah Chen (social worker) - check Jan 4',
      );
    },
  );

  testWidgets(
    'unsaving in Saved sheet or Field Guide shows Undo that restores progress and order',
    (tester) async {
      final programs = AppView.lifelines(guide, const AppState());
      final first = programs[0];
      final second = programs[1];
      final initialState = SteadyishStateMachine.reduce(
        SteadyishStateMachine.reduce(
          SteadyishStateMachine.reduce(
            SteadyishStateMachine.reduce(
              const AppState(),
              ToggleSavedLifeline(first.id),
            ),
            SetLifelineProgress(first.id, LifelineProgress.applied),
          ),
          ToggleSavedLifeline(second.id),
        ),
        SetLifelineProgress(second.id, LifelineProgress.waiting),
      );
      final stage = await Stage.open(tester, state: initialState);

      // 1. Unsave first program in Saved sheet and Undo -> restores index 0 & Applied.
      await stage.press(UiText.openSaved.fill([2]));
      await stage.press('${UiText.saved.text}, ${first.name}');
      expect(
        find.descendant(
          of: find.byType(SheetFrame),
          matching: find.text(UiText.removedProgram.fill([first.name])),
        ),
        findsOneWidget,
      );
      expect(stage.model.state.personal.savedLifelines, [second.id]);
      await stage.press(UiText.undo.text);
      expect(find.text(UiText.removedProgram.fill([first.name])), findsNothing);
      expect(stage.model.state.personal.savedLifelines, [first.id, second.id]);
      expect(
        stage.model.state.personal.lifelineProgress[first.id],
        LifelineProgress.applied,
      );

      // 2. Unsave in Saved sheet then close sheet -> clears Undo banner.
      await stage.press('${UiText.saved.text}, ${first.name}');
      expect(
        find.descendant(
          of: find.byType(SheetFrame),
          matching: find.text(UiText.removedProgram.fill([first.name])),
        ),
        findsOneWidget,
      );
      await stage.press(UiText.close.text);
      expect(stage.model.state.removedLifeline, isNull);
      expect(find.text(UiText.removedProgram.fill([first.name])), findsNothing);

      // 3. Unsave second program in Field Guide and Undo -> restores Waiting & order.
      await stage.press('${UiText.saved.text}, ${second.name}');
      expect(
        find.text(UiText.removedProgram.fill([second.name])),
        findsOneWidget,
      );
      await stage.press(UiText.undo.text);
      expect(stage.model.state.personal.savedLifelines, [second.id]);
      expect(
        stage.model.state.personal.lifelineProgress[second.id],
        LifelineProgress.waiting,
      );

      // 4. Unsave in Field Guide then switch away from Lifelines -> clears Undo banner.
      await stage.press('${UiText.saved.text}, ${second.name}');
      expect(stage.model.state.removedLifeline?.id, second.id);
      await stage.tab(AppTab.resets);
      expect(stage.model.state.removedLifeline, isNull);
    },
  );

  testWidgets('tracks local status in the stacked picker at large text', (
    tester,
  ) async {
    final program = AppView.lifelines(guide, const AppState()).first;
    final stage = await Stage.open(
      tester,
      textScale: 3.1,
      state: AppState(
        personal: PersonalState(
          savedLifelines: [program.id],
          lifelineProgress: {program.id: LifelineProgress.toCheck},
        ),
      ),
    );
    final header =
        '${UiText.lifelineStatus.text}, ${program.name}, '
        '${LifelineProgress.toCheck.label}';
    final applied =
        '${UiText.lifelineStatus.text}, ${LifelineProgress.applied.label}, '
        '${program.name}';
    final waiting =
        '${UiText.lifelineStatus.text}, ${LifelineProgress.waiting.label}, '
        '${program.name}';

    expect(stage.named(header), findsOneWidget);
    expect(stage.named(applied), findsNothing);

    await stage.press(header);
    expect(stage.named(applied), findsOneWidget);
    expect(stage.named(waiting), findsOneWidget);

    await stage.press(applied);
    expect(
      stage.model.state.personal.lifelineProgress[program.id],
      LifelineProgress.applied,
    );
    expect(
      stage.named(
        '${UiText.lifelineStatus.text}, ${program.name}, '
        '${LifelineProgress.applied.label}',
      ),
      findsOneWidget,
    );
    expect(stage.named(waiting), findsNothing);
  });

  testWidgets('narrows the guide, and hides what is for parents', (
    tester,
  ) async {
    final stage = await Stage.open(tester, state: const AppState());
    int shown() => find.byType(ProgramCard).evaluate().length;
    final all = shown();
    final kidsCount = guide.lifelines
        .where((l) => l.category == LifelineCategory.kidsAtHome)
        .length;
    final kidsChip = UiText.categoryCount.fill([
      LifelineCategory.kidsAtHome.label,
      kidsCount,
    ]);
    expect(stage.named(kidsChip), findsNothing);
    await stage.press(AppCopy.kidsToggleLabel);
    expect(shown(), greaterThan(all));
    await stage.press(kidsChip);
    expect(shown(), lessThan(all));
    expect(shown(), greaterThan(0));
    final allWithKidsChip = UiText.categoryCount.fill([
      UiText.allCategories.text,
      guide.lifelines.length,
    ]);
    await stage.press(allWithKidsChip);
    await stage.press(AppCopy.kidsToggleLabel);
    expect(shown(), all);
  });

  testWidgets(
    'searches, filters by apply time with inline clear bar, and hides Open now on seed edition',
    (tester) async {
      final stage = await Stage.open(tester, state: const AppState());
      expect(find.text(UiText.applyTime.text), findsOneWidget);
      expect(find.text(UiText.noConfirmedOpen.text), findsOneWidget);
      expect(find.text(UiText.openOnly.text), findsNothing);
      expect(find.text(UiText.clearFilters.text), findsNothing);

      final searchField = find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is LineField && w.label == UiText.searchPrograms.text,
        ),
        matching: find.byType(EditableText),
      );
      await tester.enterText(searchField, 'meal');
      await tester.pump();
      await stage.press(UiText.applyTenMin.text);
      final cards = tester.widgetList<ProgramCard>(find.byType(ProgramCard));
      expect(cards, isNotEmpty);
      for (final card in cards) {
        expect(card.program.applyMinutes, lessThanOrEqualTo(10));
      }
      final scopedTotal = AppView.scopedLifelineCount(guide, stage.model.state);
      expect(
        find.text(UiText.activeFilterMany.fill([cards.length, scopedTotal, 2])),
        findsOneWidget,
      );
      expect(find.text(UiText.clearFilters.text), findsOneWidget);

      await stage.unfold(UiText.statusLegend.text);
      for (final status in LiveStatus.values) {
        expect(find.text(status.meaning), findsOneWidget);
      }

      // One tap on the inline Clear filters bar resets all filters while matches exist.
      await stage.press(UiText.clearFilters.text);
      expect(stage.model.state.searchQuery, isEmpty);
      expect(stage.model.state.maxApplyTime, ApplyTimeFilter.any);
      expect(find.text(UiText.clearFilters.text), findsNothing);
      expect(find.byType(ProgramCard), findsWidgets);

      // Empty-state board still surfaces Clear filters when zero programs match.
      await tester.enterText(searchField, 'zzzznotaprogram');
      await tester.pump();
      expect(find.text(UiText.noMatchingPrograms.text), findsOneWidget);
      await stage.press(UiText.clearFilters.text);
      expect(find.byType(ProgramCard), findsWidgets);
    },
  );

  testWidgets(
    'shows Open now as a LatchRow switch when live open programs exist',
    (tester) async {
      final adultOpen = guide.lifelines.firstWhere((l) => !l.kidsOnly);
      final kidsOpen = guide.lifelines.firstWhere((l) => l.kidsOnly);
      final liveGuide = Edition(
        editionDate: guide.editionDate,
        publishedAt: guide.publishedAt,
        weeklyDrop: guide.weeklyDrop,
        lifelines: [
          for (final l in guide.lifelines)
            if (l.id == adultOpen.id || l.id == kidsOpen.id)
              l.withStatus(
                status: LiveStatus.open,
                note: 'Confirmed open.',
                checkedAt: DateTime.utc(2027),
              )
            else
              l,
        ],
        resets: guide.resets,
        shieldScripts: guide.shieldScripts,
        stillUsPrompts: guide.stillUsPrompts,
        crisisHelplines: guide.crisisHelplines,
        retiredIds: guide.retiredIds,
      );

      final handle = tester.ensureSemantics();
      final stage = await Stage.open(
        tester,
        edition: liveGuide,
        state: const AppState(),
      );
      expect(find.text(UiText.noConfirmedOpen.text), findsNothing);
      final openOneLabel = UiText.openOnlyCount.fill([1]);
      expect(find.widgetWithText(LatchRow, openOneLabel), findsOneWidget);
      final switchNode = tester.getSemantics(
        find.widgetWithText(LatchRow, openOneLabel),
      );
      expect(switchNode.flagsCollection.isToggled, isNotNull);

      await stage.press(openOneLabel);
      expect(stage.model.state.openOnly, isTrue);
      expect(find.byType(ProgramCard), findsOneWidget);
      final scopedTotal = AppView.scopedLifelineCount(
        liveGuide,
        stage.model.state,
      );
      expect(
        find.text(UiText.activeFilterOne.fill([1, scopedTotal])),
        findsOneWidget,
      );
      await stage.press(UiText.clearFilters.text);
      expect(stage.model.state.openOnly, isFalse);

      // Enabling kids updates the Open now count to 2.
      await stage.press(AppCopy.kidsToggleLabel);
      expect(
        find.widgetWithText(LatchRow, UiText.openOnlyCount.fill([2])),
        findsOneWidget,
      );
      handle.dispose();
    },
  );
  testWidgets('orders resets by duration and shows full subtitles', (
    tester,
  ) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.tab(AppTab.resets);
    for (final reset in guide.resets) {
      expect(find.text(reset.subtitle), findsOneWidget);
    }
    await stage.press(UiText.resetOrderTwoMinutes.text);
    expect(stage.model.state.resetOrder, ResetOrder.twoMinutesOrLess);
    for (final reset in guide.resets) {
      expect(
        find.byKey(ValueKey('reset.${reset.id}')),
        reset.durationSeconds <= 120 ? findsOneWidget : findsNothing,
      );
    }
    await stage.press(UiText.resetOrderShortest.text);
    expect(stage.model.state.resetOrder, ResetOrder.shortestFirst);
    await stage.press(UiText.resetOrderAll.text);
    expect(stage.model.state.resetOrder, ResetOrder.all);
  });

  testWidgets('the weekly cards end', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    final headline = guide.weeklyDrop.single.headline;
    expect(find.text(headline), findsOneWidget);
    await stage.press(UiText.markRead.text);
    expect(find.text(headline), findsNothing);
    expect(find.text(AppCopy.weeklyDropEnd), findsOneWidget);
    await stage.press(UiText.showDropAgain.text);
    expect(find.text(headline), findsOneWidget);
  });

  testWidgets('a thumb on the stone starts the pacer, and lifting it pauses', (
    tester,
  ) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.reset(silentReset);
    final pacer = stage.model.pacer!;
    final stone = tester.getCenter(
      find
          .descendant(
            of: find.byType(PocketStone),
            matching: find.byType(Listener),
          )
          .first,
    );
    final thumb = await tester.startGesture(stone);
    await tester.pump();
    expect(pacer.isHeld, isTrue);
    await tester.pump(Duration(milliseconds: pacer.pattern.inhaleMs + 50));
    expect(
      find.widgetWithText(FittedLine, UiText.breatheIn.text),
      findsNothing,
    );

    await thumb.moveBy(const Offset(0, -60));
    await tester.pump();
    expect(pacer.stage, PacerStage.running, reason: 'thumbs wander');

    await thumb.up();
    await tester.pump();
    expect(find.text(UiText.paused.text), findsOneWidget);
    expect(pacer.frame.phase, HapticPhase.inhale);
    await stage.press(UiText.resumePacer.text);
    expect(pacer.stage, PacerStage.running);
    expect(pacer.isHeld, isFalse, reason: 'it goes on without a thumb');
  });

  testWidgets('the pacer finishes by itself and then waits', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.reset(silentReset);
    await stage.press(UiText.startHandsFree.text);
    final pattern = stage.model.pacer!.pattern;
    for (var breath = 0; breath < pattern.cycles; breath++) {
      await tester.pump(Duration(milliseconds: pattern.cycleMs + 1));
    }
    expect(find.text(UiText.pacerDone.text), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, 0, reason: 'no clock runs');
  });

  testWidgets('every word can be read, one paragraph at a time', (
    tester,
  ) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.reset(silentReset);
    await stage.unfold(UiText.transcript.text);
    final paragraphs = silentReset.paragraphs;
    for (final words in paragraphs) {
      expect(
        find.text(words, skipOffstage: false),
        findsNWidgets(paragraphs.where((p) => p == words).length),
      );
    }
  });

  testWidgets('today is two urgent things, one to hand off, one to let go', (
    tester,
  ) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.tab(AppTab.shield);
    Finder field(UiText hint) =>
        find.byWidgetPredicate((w) => w is LineField && w.label == hint.text);
    await tester.enterText(
      find.descendant(
        of: field(UiText.urgentFirst),
        matching: find.byType(EditableText),
      ),
      'Refill the prescription',
    );
    await tester.pump();
    await stage.press('Refill the prescription');
    expect(stage.model.state.personal.triage.first.done, isTrue);
    expect(find.byType(LineField), findsNWidgets(4));

    await stage.press(UiText.resetTomorrow.text);
    expect(stage.model.state.personal.triage.isBlank, isTrue);
    await stage.press(UiText.undo.text);
    expect(
      stage.model.state.personal.triage.first.text,
      'Refill the prescription',
    );
  });

  testWidgets('Return finishes a line instead of adding one', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.tab(AppTab.shield);
    final field = find.byType(EditableText).first;
    await tester.enterText(field, 'Call the school\n');
    await tester.pump();
    expect(
      tester.widget<EditableText>(field).controller.text,
      'Call the school',
    );
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isFalse);
  });

  testWidgets('fills the names into a text and copies it', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.shield(UiText.partTexts);
    final script = guide.shieldScripts.firstWhere(
      (s) => s.body.contains(ScriptToken.partner.placeholder),
    );
    Future<void> fillBlank(UiText label, String value) async {
      await tester.enterText(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is LineField && w.label == label.text,
          ),
          matching: find.byType(EditableText),
        ),
        value,
      );
      await tester.pump();
    }

    await fillBlank(UiText.partnerName, 'Robin');
    await fillBlank(UiText.whichDay, 'Thursday');
    await stage.press('${UiText.copyText.text}, ${script.title}');
    expect(stage.model.copied.single, contains('Robin'));
    expect(stage.model.copied.single, contains('Thursday'));
    expect(
      stage.model.copied.single,
      isNot(contains(ScriptToken.partner.placeholder)),
    );
    expect(find.text(AppCopy.scriptCopied), findsOneWidget);
  });

  testWidgets('shares a filled text and shows confirmation', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.shield(UiText.partTexts);
    final script = guide.shieldScripts.firstWhere(
      (s) => s.body.contains(ScriptToken.partner.placeholder),
    );
    stage.model
      ..send(const SetFillValue(ScriptToken.partner, 'Robin'))
      ..send(const SetFillValue(ScriptToken.day, 'Thursday'));
    await tester.pump();
    await stage.press('${UiText.shareText.text}, ${script.title}');
    expect(stage.model.shared.single, contains('Robin'));
    expect(stage.model.shared.single, contains('Thursday'));
    expect(find.text(UiText.scriptShared.text), findsOneWidget);
  });

  testWidgets(
    'guards unfilled blanks on Copy and Share without swapping key slots',
    (tester) async {
      final stage = await Stage.open(
        tester,
        state: const AppState(),
        height: tall,
      );
      await stage.shield(UiText.partTexts);
      final script = guide.shieldScripts.firstWhere(
        (s) => s.body.contains(ScriptToken.partner.placeholder),
      );
      final copyBefore = tester.getTopLeft(
        stage.named('${UiText.copyText.text}, ${script.title}'),
      );
      final shareBefore = tester.getTopLeft(
        stage.named('${UiText.shareText.text}, ${script.title}'),
      );
      expect(shareBefore.dx, lessThan(copyBefore.dx));

      await stage.press('${UiText.copyText.text}, ${script.title}');
      expect(stage.model.copied, isEmpty);
      expect(
        stage.named('${UiText.copyAnyway.text}, ${script.title}'),
        findsOneWidget,
      );

      await stage.press('${UiText.copyAnyway.text}, ${script.title}');
      expect(stage.model.copied, hasLength(1));
      expect(find.text(AppCopy.scriptCopied), findsOneWidget);

      await stage.press('${UiText.shareText.text}, ${script.title}');
      expect(stage.model.shared, isEmpty);
      final copyDuringShareWarn = tester.getTopLeft(
        stage.named('${UiText.copyText.text}, ${script.title}'),
      );
      final shareDuringShareWarn = tester.getTopLeft(
        stage.named('${UiText.shareAnyway.text}, ${script.title}'),
      );
      expect(
        shareDuringShareWarn.dx,
        lessThan(copyDuringShareWarn.dx),
        reason: 'Copy and Share key slots must not swap',
      );

      await stage.press('${UiText.shareAnyway.text}, ${script.title}');
      expect(stage.model.shared, hasLength(1));
      expect(find.text(UiText.scriptShared.text), findsOneWidget);
      expect(find.text(AppCopy.scriptCopied), findsNothing);
    },
  );

  testWidgets('edits a text inline, updates warnings, and resets to template', (
    tester,
  ) async {
    final stage = await Stage.open(
      tester,
      state: const AppState(),
      height: tall,
    );
    await stage.shield(UiText.partTexts);
    final script = guide.shieldScripts.firstWhere(
      (s) => s.body.contains(ScriptToken.partner.placeholder),
    );
    final card = find.byKey(ValueKey('script.${script.id}'));

    await stage.press('${UiText.editBeforeSending.text}, ${script.title}');
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining('Fill it in above or edit here.'),
      ),
      findsOneWidget,
    );
    final editor = find.descendant(
      of: card,
      matching: find.byType(EditableText),
    );
    expect(editor, findsOneWidget);

    const edited = 'Quick update: Alex is resting and we will text Friday.';
    await tester.enterText(editor, edited);
    await tester.pump();
    expect(
      find.descendant(of: card, matching: find.textContaining('Still says')),
      findsNothing,
    );

    await stage.press('${UiText.shareText.text}, ${script.title}');
    expect(stage.model.shared.single, edited);
    expect(find.text(UiText.scriptShared.text), findsOneWidget);

    await stage.press('${UiText.resetText.text}, ${script.title}');
    expect(
      find.descendant(of: card, matching: find.byType(EditableText)),
      findsNothing,
    );
    expect(find.text(UiText.scriptShared.text), findsNothing);
    expect(
      stage.named('${UiText.editBeforeSending.text}, ${script.title}'),
      findsOneWidget,
    );
  });

  testWidgets(
    'hands off an errand from Today, filters categories, and clears blanks',
    (tester) async {
      final stage = await Stage.open(
        tester,
        state: const AppState(),
        height: tall,
      );
      await stage.tab(AppTab.shield);
      await tester.enterText(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is LineField && w.label == UiText.delegateHint.text,
          ),
          matching: find.byType(EditableText),
        ),
        'Pick up groceries',
      );
      await tester.pump();

      await stage.press(UiText.findText.text);
      expect(
        find.text(UiText.fromToday.fill(['Pick up groceries'])),
        findsOneWidget,
      );
      final errandScript = guide.shieldScripts.firstWhere(
        (s) => s.category == ScriptCategory.concreteErrandDelegation,
      );
      final otherScript = guide.shieldScripts.firstWhere(
        (s) => s.category != ScriptCategory.concreteErrandDelegation,
      );
      expect(find.byKey(ValueKey('script.${errandScript.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('script.${otherScript.id}')), findsNothing);

      await stage.press(UiText.allCategories.text);
      expect(
        find.text(UiText.fromToday.fill(['Pick up groceries'])),
        findsNothing,
      );
      expect(find.byKey(ValueKey('script.${otherScript.id}')), findsOneWidget);

      expect(stage.named(UiText.clearBlanks.text), findsNothing);
      await tester.enterText(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is LineField && w.label == UiText.theirName.text,
          ),
          matching: find.byType(EditableText),
        ),
        'Sam',
      );
      await tester.pump();
      expect(stage.named(UiText.clearBlanks.text), findsOneWidget);

      final noBlankScript = guide.shieldScripts.firstWhere(
        (s) => ScriptFill.remainingTokens(s.body).isEmpty,
      );
      await stage.press('${UiText.copyText.text}, ${noBlankScript.title}');
      expect(find.text(AppCopy.scriptCopied), findsOneWidget);

      await stage.press(UiText.clearBlanks.text);
      expect(stage.model.state.personal.fillValues, isEmpty);
      expect(stage.named(UiText.clearBlanks.text), findsNothing);
      expect(find.text(AppCopy.scriptCopied), findsNothing);
    },
  );

  testWidgets('hands off an errand from Today in wide tablet layout', (
    tester,
  ) async {
    final stage = await Stage.open(
      tester,
      device: Device.tablet,
      height: tall,
      state: const AppState(
        personal: PersonalState(
          triage: TriageCard(delegate: TriageItem(text: 'Drop off soup')),
        ),
      ),
    );
    await stage.tab(AppTab.shield);
    await stage.press(UiText.findText.text);
    expect(find.text(UiText.fromToday.fill(['Drop off soup'])), findsOneWidget);
    final otherScript = guide.shieldScripts.firstWhere(
      (s) => s.category != ScriptCategory.concreteErrandDelegation,
    );
    expect(find.byKey(ValueKey('script.${otherScript.id}')), findsNothing);
  });

  testWidgets('Shield Texts Wave 2 controls lay out cleanly at stacked scale', (
    tester,
  ) async {
    final stage = await Stage.open(
      tester,
      device: Device.phone,
      height: tall,
      textScale: 2.0,
      state: const AppState(
        personal: PersonalState(
          fillValues: {ScriptToken.name: 'Sam'},
          triage: TriageCard(delegate: TriageItem(text: 'Walk the dog')),
        ),
      ),
    );
    await stage.shield(UiText.partTexts);
    expect(find.text(UiText.blanksTitle.text), findsOneWidget);
    expect(stage.named(UiText.clearBlanks.text), findsOneWidget);
    expect(layoutProblems(tester), isEmpty);

    await stage.press('${UiText.category.text}, ${UiText.allCategories.text}');
    await stage.press(ScriptCategory.concreteErrandDelegation.label);
    expect(find.text(UiText.fromToday.fill(['Walk the dog'])), findsOneWidget);

    final errandScript = guide.shieldScripts.firstWhere(
      (s) => s.category == ScriptCategory.concreteErrandDelegation,
    );
    await stage.press(
      '${UiText.editBeforeSending.text}, ${errandScript.title}',
    );
    expect(layoutProblems(tester), isEmpty);
  });

  testWidgets('skips a question that is no good today', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.shield(UiText.stillUsTitle);
    StillUsPrompt current() => guide.stillUsPrompts.firstWhere(
      (p) => find.text(p.title).evaluate().isNotEmpty,
    );
    final first = current();
    expect(stage.named(UiText.previousPrompt.text), findsNothing);
    await stage.press(UiText.shareText.text);
    expect(stage.model.shared.single, '${first.title}\n${first.body}');
    await stage.press(UiText.anotherPrompt.text);
    expect(current().title, isNot(first.title));
    expect(stage.named(UiText.previousPrompt.text), findsOneWidget);
    await stage.press(UiText.previousPrompt.text);
    expect(current().title, first.title);
    expect(stage.named(UiText.previousPrompt.text), findsNothing);
  });

  testWidgets('comfort settings change the page at once', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    Look look() => tester.widget<LookScope>(find.byType(LookScope)).look;
    double aboutLeft() => tester.getTopLeft(stage.named(UiText.about.text)).dx;
    final before = aboutLeft();
    await stage.press(UiText.comfort.text);
    await stage.press(PaletteId.eveningHighContrast.label);
    expect(look().palette, PaletteId.eveningHighContrast);
    await stage.press(UiText.sizeLargest.text);
    expect(look().scaleMilli, 1400);
    await stage.press(UiText.leftThumb.text);
    expect(stage.model.state.comfort.hapticsEnabled, isTrue);
    await stage.press(UiText.hapticsOff.text);
    expect(stage.model.state.comfort.hapticsEnabled, isFalse);
    await stage.press(UiText.hapticsOn.text);
    expect(stage.model.state.comfort.hapticsEnabled, isTrue);
    await stage.press(UiText.close.text);
    expect(aboutLeft(), lessThan(before));
    expect(find.text(AppCopy.tabLifelines), findsWidgets);
  });

  testWidgets('filters Saved sheet by status and clears empty status filter', (
    tester,
  ) async {
    final programs = AppView.lifelines(guide, const AppState());
    final first = programs[0];
    final second = programs[1];
    final initialState = SteadyishStateMachine.reduce(
      SteadyishStateMachine.reduce(
        SteadyishStateMachine.reduce(
          const AppState(),
          ToggleSavedLifeline(first.id),
        ),
        SetLifelineProgress(first.id, LifelineProgress.waiting),
      ),
      ToggleSavedLifeline(second.id),
    );
    final stage = await Stage.open(tester, state: initialState);
    await stage.press(UiText.openSaved.fill([2]));

    final waitingChip = UiText.categoryCount.fill([
      LifelineProgress.waiting.label,
      1,
    ]);
    final notAFitChip = UiText.categoryCount.fill([
      LifelineProgress.notAFit.label,
      0,
    ]);
    expect(find.byKey(ValueKey('saved.${first.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('saved.${second.id}')), findsOneWidget);

    await stage.press(waitingChip);
    expect(stage.model.state.savedStatusFilter, LifelineProgress.waiting);
    expect(find.byKey(ValueKey('saved.${first.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('saved.${second.id}')), findsNothing);

    await stage.press(notAFitChip);
    expect(find.text(UiText.noSavedMatchingFilter.text), findsOneWidget);
    await stage.press(UiText.showAllSaved.text);
    expect(stage.model.state.savedStatusFilter, isNull);
    expect(find.byKey(ValueKey('saved.${first.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('saved.${second.id}')), findsOneWidget);
  });

  testWidgets('without a choice, light and contrast follow the device', (
    tester,
  ) async {
    for (final (isDark, moreContrast, palette) in [
      (false, false, PaletteId.daylight),
      (true, false, PaletteId.evening),
      (false, true, PaletteId.daylightHighContrast),
      (true, true, PaletteId.eveningHighContrast),
    ]) {
      await Stage.open(tester, isDark: isDark, moreContrast: moreContrast);
      expect(
        tester.widget<LookScope>(find.byType(LookScope)).look.palette,
        palette,
      );
    }
  });

  testWidgets('names Chairside and the limits of all this', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.press(UiText.about.text);
    for (final line in [
      AppCopy.companionNod,
      AppCopy.disclaimer,
      UiText.aboutCare.text,
    ]) {
      expect(find.text(line), findsOneWidget);
    }
  });

  testWidgets('ends the About sheet on a quiet note', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.press(UiText.about.text);
    final lines = tester
        .widgetList<Words>(
          find.descendant(
            of: find.byType(SingleChildScrollView).last,
            matching: find.byType(Words),
          ),
        )
        .toList();
    final note = lines.sublist(lines.length - 2);
    expect(
      [for (final line in note) line.text],
      [AppCopy.dedicationHeader, AppCopy.dedicationBody],
    );
    // Small print like the lines before it, straight on the wall.
    for (final line in note) {
      expect(line.style, TypeStyles.note);
      expect(line.ink, Ink.soft);
      expect(line.isHeading, isFalse);
      expect(
        find.ancestor(of: find.text(line.text), matching: find.byType(Board)),
        findsNothing,
      );
    }
  });

  testWidgets('says so when a saved program has closed', (tester) async {
    final gone = guide.lifelines.first.id;
    final stage = await Stage.open(
      tester,
      state: AppState(personal: PersonalState(savedLifelines: [gone])),
    );
    stage.model.send(ApplyEdition(dropIds: const [], retiredIds: [gone]));
    await tester.pump();
    expect(find.text(UiText.retiredOne.text), findsOneWidget);
    await stage.press(UiText.gotIt.text);
    expect(find.text(UiText.retiredOne.text), findsNothing);
  });

  testWidgets('a second tap on Resets goes back to the list', (tester) async {
    final stage = await Stage.open(tester, state: const AppState());
    await stage.reset(silentReset);
    expect(find.byType(PocketStone), findsOneWidget);
    await stage.tab(AppTab.resets);
    expect(find.byType(PocketStone), findsNothing);
  });
}

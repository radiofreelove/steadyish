import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';

AppState _run(List<AppEvent> events, [AppState from = const AppState()]) =>
    events.fold(from, SteadyishStateMachine.reduce);

Edition _seedEdition({
  List<WeeklyDropItem> drop = const [],
  List<Lifeline>? lifelines,
}) =>
    SeedContent.fromConfig(
      lifelines: readJson('config/lifelines_seed.json'),
      resets: readJson('config/resets_seed.json'),
      shield: readJson('config/shield_seed.json'),
    ).toEdition(
      publishedAt: DateTime.utc(2027, 1, 4),
      weeklyDrop: drop,
      lifelines: lifelines,
    );

WeeklyDropItem _drop(String id) => WeeklyDropItem(
  id: id,
  kind: DropKind.grantAlert,
  badge: 'Grant',
  headline: 'A fund opened.',
  whyThisHelpsAt40: 'Because parking costs money.',
  keyTakeaways: const [
    Takeaway(label: 'The move', text: 'Apply early.'),
    Takeaway(label: 'The catch', text: 'It closes fast.'),
  ],
  skepticNote: 'Money runs out.',
  primarySource: const PrimarySource(
    title: 'Fund news',
    publisher: 'A fund',
    url: 'https://example.org/fund',
    publishedOn: '2027-01-02',
  ),
  audit: const AuditStamp(
    rulesPassed: 56,
    drafterModel: 'gemini-helium',
    auditorModels: ['a', 'b'],
  ),
);

void main() {
  group('tabs and filters', () {
    test('start on Lifelines with everything but kids programs showing', () {
      const state = AppState();
      expect(state.tab, AppTab.lifelines);
      final shown = AppView.lifelines(_seedEdition(), state);
      expect(shown, isNotEmpty);
      expect(shown.any((l) => l.kidsOnly), isFalse);
      expect(
        AppView.categories(state),
        isNot(contains(LifelineCategory.kidsAtHome)),
      );
    });

    test('a category narrows the list', () {
      final state = _run([
        const SelectCategory(LifelineCategory.travelAndFlights),
      ]);
      final shown = AppView.lifelines(_seedEdition(), state);
      expect(shown, isNotEmpty);
      expect(shown.map((l) => l.category).toSet(), {
        LifelineCategory.travelAndFlights,
      });
      expect(_run([const SelectCategory(null)], state).category, isNull);
    });

    test('the kids toggle adds its programs and its category', () {
      final state = _run([const SetIncludeKids(include: true)]);
      expect(
        AppView.lifelines(_seedEdition(), state).where((l) => l.kidsOnly),
        hasLength(3),
      );
      expect(AppView.categories(state), LifelineCategory.values);
    });

    test('turning kids off while looking at them goes back to all', () {
      final on = _run([
        const SetIncludeKids(include: true),
        const SelectCategory(LifelineCategory.kidsAtHome),
      ]);
      expect(on.category, LifelineCategory.kidsAtHome);
      expect(_run([const SetIncludeKids(include: false)], on).category, isNull);
    });

    test('the kids category cannot be picked while hidden', () {
      final state = _run([const SelectCategory(LifelineCategory.kidsAtHome)]);
      expect(state.category, isNull);
    });

    test('paused programs sink to the bottom and keep their order', () {
      final base = _seedEdition().lifelines;
      Lifeline paused(Lifeline l) => l.withStatus(
        status: LiveStatus.paused,
        note: 'Closed for now.',
        checkedAt: DateTime.utc(2027),
      );
      final edition = _seedEdition(
        lifelines: [
          for (var i = 0; i < base.length; i++)
            i < 2 ? paused(base[i]) : base[i],
        ],
      );
      final ids = AppView.lifelines(
        edition,
        const AppState(),
      ).map((l) => l.id).toList();
      expect(ids.first, base[2].id);
      expect(ids.sublist(ids.length - 2), [base[0].id, base[1].id]);
    });

    test(
      'keyword search matches case-insensitively across all five fields',
      () {
        final edition = _seedEdition();
        // Matches across name, tagline, whatItActuallyIs, whoReallyQualifies, theCatch
        for (final query in ['rent', 'MEALS', 'Chicago', '  cleaning  ']) {
          final state = _run([SetSearchQuery(query)]);
          final needle = query.trim().toLowerCase();
          final expected = edition.lifelines
              .where(
                (l) =>
                    !l.kidsOnly &&
                    (l.name.toLowerCase().contains(needle) ||
                        l.tagline.toLowerCase().contains(needle) ||
                        l.whatItActuallyIs.toLowerCase().contains(needle) ||
                        l.whoReallyQualifies.toLowerCase().contains(needle) ||
                        l.theCatch.toLowerCase().contains(needle)),
              )
              .map((l) => l.id)
              .toSet();
          final shown = AppView.lifelines(edition, state);
          expect(shown, isNotEmpty, reason: query);
          expect(shown.map((l) => l.id).toSet(), expected, reason: query);
        }
      },
    );

    test('open only hides non-open programs and restores order when off', () {
      final base = _seedEdition().lifelines;
      final statuses = LiveStatus.values;
      final edition = _seedEdition(
        lifelines: [
          for (var i = 0; i < base.length; i++)
            base[i].withStatus(
              status: statuses[i % statuses.length],
              note: 'Checked.',
              checkedAt: DateTime.utc(2027),
            ),
        ],
      );
      final openState = _run([const SetOpenOnly(openOnly: true)]);
      final openShown = AppView.lifelines(edition, openState);
      expect(openShown, isNotEmpty);
      expect(openShown.every((l) => l.liveStatus == LiveStatus.open), isTrue);

      final restored = AppView.lifelines(
        edition,
        _run([const SetOpenOnly(openOnly: false)], openState),
      );
      expect(restored.length, greaterThan(openShown.length));
      final firstPaused = restored.indexWhere(
        (l) => l.liveStatus == LiveStatus.paused,
      );
      expect(firstPaused, greaterThan(0));
      expect(
        restored
            .sublist(firstPaused)
            .every((l) => l.liveStatus == LiveStatus.paused),
        isTrue,
      );
    });

    test('apply-time filter restricts by applyMinutes', () {
      final edition = _seedEdition();
      final ten = AppView.lifelines(
        edition,
        _run([const SetMaxApplyTime(ApplyTimeFilter.tenMinutes)]),
      );
      final twenty = AppView.lifelines(
        edition,
        _run([const SetMaxApplyTime(ApplyTimeFilter.twentyMinutes)]),
      );
      final any = AppView.lifelines(edition, const AppState());
      expect(ten, isNotEmpty);
      expect(ten.every((l) => l.applyMinutes <= 10), isTrue);
      expect(twenty.every((l) => l.applyMinutes <= 20), isTrue);
      expect(ten.length, lessThanOrEqualTo(twenty.length));
      expect(twenty.length, lessThanOrEqualTo(any.length));
    });

    test('category counts reflect search, status, apply-time, and kids', () {
      final edition = _seedEdition();
      final state = _run([
        const SetIncludeKids(include: true),
        const SetOpenOnly(openOnly: true),
        const SetMaxApplyTime(ApplyTimeFilter.twentyMinutes),
        const SetSearchQuery('cancer'),
        const SelectCategory(LifelineCategory.moneyAndBills),
      ]);
      final allCount = AppView.lifelineCount(edition, state, null);
      final sum = AppView.categories(state).fold<int>(
        0,
        (total, c) => total + AppView.lifelineCount(edition, state, c),
      );
      expect(allCount, sum);
      expect(
        AppView.lifelineCount(edition, state, LifelineCategory.moneyAndBills),
        AppView.lifelines(edition, state).length,
      );
    });

    test('clear field guide filters resets transient filters only', () {
      final state = _run([
        const SetIncludeKids(include: true),
        const SetSearchQuery('rent'),
        const SetOpenOnly(openOnly: true),
        const SetMaxApplyTime(ApplyTimeFilter.tenMinutes),
        const SelectCategory(LifelineCategory.moneyAndBills),
        const ClearFieldGuideFilters(),
      ]);
      expect(state.searchQuery, isEmpty);
      expect(state.openOnly, isFalse);
      expect(state.maxApplyTime, ApplyTimeFilter.any);
      expect(state.category, isNull);
      expect(state.personal.includeKids, isTrue);
    });

    test('openLifelineCount and scopedLifelineCount respect includeKids', () {
      final seed = _seedEdition();
      expect(AppView.openLifelineCount(seed, const AppState()), 0);
      final withoutKids = AppView.scopedLifelineCount(seed, const AppState());
      final withKids = AppView.scopedLifelineCount(
        seed,
        _run([const SetIncludeKids(include: true)]),
      );
      expect(withoutKids, seed.lifelines.where((l) => !l.kidsOnly).length);
      expect(withKids, seed.lifelines.length);

      final adultOpen = seed.lifelines.firstWhere((l) => !l.kidsOnly);
      final kidsOpen = seed.lifelines.firstWhere((l) => l.kidsOnly);
      final liveEdition = _seedEdition(
        lifelines: [
          for (final l in seed.lifelines)
            if (l.id == adultOpen.id || l.id == kidsOpen.id)
              l.withStatus(
                status: LiveStatus.open,
                note: 'Open now.',
                checkedAt: DateTime.utc(2027),
              )
            else
              l,
        ],
      );
      expect(AppView.openLifelineCount(liveEdition, const AppState()), 1);
      expect(
        AppView.openLifelineCount(
          liveEdition,
          _run([const SetIncludeKids(include: true)]),
        ),
        2,
      );
    });

    test('activeFilterCount tracks non-default transient filters only', () {
      expect(AppView.activeFilterCount(const AppState()), 0);
      expect(
        AppView.activeFilterCount(_run([const SetIncludeKids(include: true)])),
        0,
      );
      expect(AppView.activeFilterCount(_run([const SetSearchQuery('   ')])), 0);
      expect(
        AppView.activeFilterCount(_run([const SetSearchQuery('rent')])),
        1,
      );
      expect(
        AppView.activeFilterCount(_run([const SetOpenOnly(openOnly: true)])),
        1,
      );
      expect(
        AppView.activeFilterCount(
          _run([const SetMaxApplyTime(ApplyTimeFilter.tenMinutes)]),
        ),
        1,
      );
      expect(
        AppView.activeFilterCount(
          _run([const SelectCategory(LifelineCategory.moneyAndBills)]),
        ),
        1,
      );

      final allFour = _run([
        const SetIncludeKids(include: true),
        const SetSearchQuery('rent'),
        const SetOpenOnly(openOnly: true),
        const SetMaxApplyTime(ApplyTimeFilter.twentyMinutes),
        const SelectCategory(LifelineCategory.moneyAndBills),
      ]);
      expect(AppView.activeFilterCount(allFour), 4);
      expect(
        AppView.activeFilterCount(
          _run([const ClearFieldGuideFilters()], allFour),
        ),
        0,
      );
    });
  });

  group('saving', () {
    test('toggles, keeps the order saved, and shows only live programs', () {
      final state = _run([
        const ToggleSavedLifeline('dollar-for'),
        const ToggleSavedLifeline('cleaning-for-a-reason'),
        const ToggleSavedLifeline('not-in-this-edition'),
      ]);
      expect(state.personal.savedLifelines, [
        'dollar-for',
        'cleaning-for-a-reason',
        'not-in-this-edition',
      ]);
      expect(AppView.savedLifelines(_seedEdition(), state).map((l) => l.id), [
        'dollar-for',
        'cleaning-for-a-reason',
      ]);
      expect(
        _run([
          const ToggleSavedLifeline('dollar-for'),
        ], state).personal.savedLifelines,
        ['cleaning-for-a-reason', 'not-in-this-edition'],
      );
    });

    test(
      'saving defaults progress to To check, updates, and clears on unsave',
      () {
        final saved = _run([const ToggleSavedLifeline('dollar-for')]);
        expect(saved.personal.lifelineProgress, {
          'dollar-for': LifelineProgress.toCheck,
        });
        final applied = _run([
          const SetLifelineProgress('dollar-for', LifelineProgress.applied),
          const SetLifelineProgress('not-saved', LifelineProgress.waiting),
        ], saved);
        expect(applied.personal.lifelineProgress, {
          'dollar-for': LifelineProgress.applied,
        });
        final unsaved = _run([
          const ToggleSavedLifeline('dollar-for'),
        ], applied);
        expect(unsaved.personal.lifelineProgress, isEmpty);
        expect(
          unsaved.removedLifeline,
          const RemovedLifeline(
            id: 'dollar-for',
            progress: LifelineProgress.applied,
            index: 0,
          ),
        );
      },
    );

    test('saved status filter narrows saved list and reports live counts', () {
      final edition = _seedEdition();
      final state = _run([
        const ToggleSavedLifeline('family-reach'),
        const SetLifelineProgress('family-reach', LifelineProgress.applied),
        const ToggleSavedLifeline('dollar-for'),
        const SetLifelineProgress('dollar-for', LifelineProgress.waiting),
        const ToggleSavedLifeline('culinary-care'),
        const ToggleSavedLifeline('not-in-edition'),
        const SelectSavedStatusFilter(LifelineProgress.waiting),
      ]);
      expect(AppView.savedLifelineCount(edition, state, null), 3);
      expect(
        AppView.savedLifelineCount(edition, state, LifelineProgress.toCheck),
        1,
      );
      expect(
        AppView.savedLifelineCount(edition, state, LifelineProgress.applied),
        1,
      );
      expect(
        AppView.savedLifelineCount(edition, state, LifelineProgress.waiting),
        1,
      );
      expect(
        AppView.savedLifelineCount(edition, state, LifelineProgress.notAFit),
        0,
      );
      expect(AppView.filteredSavedLifelines(edition, state).map((l) => l.id), [
        'dollar-for',
      ]);
      final emptyFilter = _run([
        const SelectSavedStatusFilter(LifelineProgress.notAFit),
      ], state);
      expect(AppView.filteredSavedLifelines(edition, emptyFilter), isEmpty);
      final allFilter = _run([
        const SelectSavedStatusFilter(null),
      ], emptyFilter);
      expect(
        AppView.filteredSavedLifelines(edition, allFilter).map((l) => l.id),
        ['family-reach', 'dollar-for', 'culinary-care'],
      );
    });

    test('undo unsave restores exact progress and original index', () {
      for (final progress in [
        LifelineProgress.applied,
        LifelineProgress.waiting,
        LifelineProgress.notAFit,
      ]) {
        final saved = _run([
          const ToggleSavedLifeline('dollar-for'),
          SetLifelineProgress('dollar-for', progress),
          const SetLifelineNote('dollar-for', 'Called intake desk'),
          const ToggleSavedLifeline('family-reach'),
          const SetLifelineProgress('family-reach', LifelineProgress.toCheck),
        ]);
        final unsaved = _run(const [ToggleSavedLifeline('dollar-for')], saved);
        expect(unsaved.personal.savedLifelines, ['family-reach']);
        expect(unsaved.personal.lifelineNotes, isEmpty);
        expect(
          unsaved.removedLifeline,
          RemovedLifeline(
            id: 'dollar-for',
            progress: progress,
            index: 0,
            note: 'Called intake desk',
          ),
        );
        final restored = _run(const [UndoUnsaveLifeline()], unsaved);
        expect(restored.personal.savedLifelines, [
          'dollar-for',
          'family-reach',
        ]);
        expect(restored.personal.lifelineProgress['dollar-for'], progress);
        expect(
          restored.personal.lifelineNotes['dollar-for'],
          'Called intake desk',
        );
        expect(restored.removedLifeline, isNull);
        // Persisted PersonalState JSON never includes removed_lifeline.
        expect(
          unsaved.personal.toJson().containsKey('removed_lifeline'),
          isFalse,
        );
      }
    });

    test(
      'second unsave replaces snapshot, dismiss and direct re-save clear it, '
      'and ApplyEdition clears retired snapshots or clamps index',
      () {
        final two = _run(const [
          ToggleSavedLifeline('old-fund'),
          SetLifelineProgress('old-fund', LifelineProgress.waiting),
          ToggleSavedLifeline('dollar-for'),
          SetLifelineProgress('dollar-for', LifelineProgress.applied),
          ToggleSavedLifeline('family-reach'),
          SetLifelineProgress('family-reach', LifelineProgress.notAFit),
        ]);

        // Second unsave overwrites the first snapshot.
        final secondUnsave = _run(const [
          ToggleSavedLifeline('dollar-for'),
          ToggleSavedLifeline('family-reach'),
        ], two);
        expect(
          secondUnsave.removedLifeline,
          const RemovedLifeline(
            id: 'family-reach',
            progress: LifelineProgress.notAFit,
            index: 1,
          ),
        );

        // Dismiss clears snapshot so Undo is a no-op.
        final dismissed = _run(const [
          DismissRemovedLifeline(),
          UndoUnsaveLifeline(),
        ], secondUnsave);
        expect(dismissed.removedLifeline, isNull);
        expect(dismissed.personal.savedLifelines, ['old-fund']);

        // Direct re-save of same ID clears snapshot and resets to toCheck.
        final resaved = _run(const [
          ToggleSavedLifeline('family-reach'),
        ], secondUnsave);
        expect(resaved.removedLifeline, isNull);
        expect(resaved.personal.savedLifelines, ['old-fund', 'family-reach']);
        expect(
          resaved.personal.lifelineProgress['family-reach'],
          LifelineProgress.toCheck,
        );

        // ApplyEdition retires the unsaved program and clears the snapshot.
        final retired = _run(const [
          ToggleSavedLifeline('old-fund'),
          ApplyEdition(dropIds: [], retiredIds: ['old-fund']),
          UndoUnsaveLifeline(),
        ], two);
        expect(retired.removedLifeline, isNull);
        expect(retired.personal.savedLifelines, ['dollar-for', 'family-reach']);

        // ApplyEdition retiring a different program shrinks the list; Undo clamps index.
        final clamped = _run(const [
          ToggleSavedLifeline('family-reach'),
          ApplyEdition(dropIds: [], retiredIds: ['old-fund', 'dollar-for']),
          UndoUnsaveLifeline(),
        ], two);
        expect(clamped.personal.savedLifelines, ['family-reach']);
        expect(
          clamped.personal.lifelineProgress['family-reach'],
          LifelineProgress.notAFit,
        );
        expect(clamped.removedLifeline, isNull);
      },
    );

    test('notes clip to 120 single-line scalars, ignore unsaved, and clear on whitespace or unsave', () {
      final saved = _run([
        const ToggleSavedLifeline('dollar-for'),
        const ToggleSavedLifeline('family-reach'),
        const SetLifelineNote('not-saved', 'Ignored'),
        SetLifelineNote(
          'dollar-for',
          'Sarah Chen\ncheck Jan 4\u0007 ${'x' * 150}',
        ),
        const SetLifelineNote('family-reach', 'Called '),
      ]);
      expect(saved.personal.lifelineNotes['not-saved'], isNull);
      expect(
        saved.personal.lifelineNotes['dollar-for'],
        startsWith('Sarah Chen check Jan 4 '),
      );
      expect(saved.personal.lifelineNotes['dollar-for']!.runes, hasLength(120));
      expect(saved.personal.lifelineNotes['family-reach'], 'Called ');

      final cleared = _run([
        const SetLifelineNote('family-reach', '   '),
      ], saved);
      expect(
        cleared.personal.lifelineNotes.containsKey('family-reach'),
        isFalse,
      );

      final unsaved = _run([const ToggleSavedLifeline('dollar-for')], cleared);
      expect(unsaved.personal.lifelineNotes, isEmpty);
    });

    test(
      'a saved kids program stays in the saved list with the toggle off',
      () {
        final state = _run([const ToggleSavedLifeline('kesem')]);
        expect(AppView.savedLifelines(_seedEdition(), state).map((l) => l.id), [
          'kesem',
        ]);
      },
    );

    test('favorite resets come first, both groups in edition order', () {
      final edition = _seedEdition();
      final ids = edition.resets.map((r) => r.id).toList();
      final state = _run([
        ToggleFavoriteReset(ids[5]),
        ToggleFavoriteReset(ids[2]),
      ]);
      final shown = AppView.resets(edition, state).map((r) => r.id).toList();
      expect(shown.take(2), [ids[2], ids[5]]);
      expect(shown.toSet(), ids.toSet());
      expect(shown[2], ids[0]);
    });

    test('reset order sorts shortest first, breaks ties by edition order, and filters to two minutes', () {
      final base = _seedEdition();
      final sample = base.resets.first;
      ResetItem makeReset(String id, int durationSeconds) => ResetItem(
        id: id,
        situation: sample.situation,
        title: sample.title,
        subtitle: sample.subtitle,
        durationSeconds: durationSeconds,
        evidenceMechanism: sample.evidenceMechanism,
        skepticNote: sample.skepticNote,
        citationUrl: sample.citationUrl,
        hapticPattern: sample.hapticPattern,
        audio: sample.audio,
        transcript: sample.transcript,
      );
      final edition = Edition(
        editionDate: base.editionDate,
        publishedAt: base.publishedAt,
        weeklyDrop: base.weeklyDrop,
        lifelines: base.lifelines,
        resets: [
          makeReset('first-120', 120),
          makeReset('long-pinned', 180),
          makeReset('short-90-a', 90),
          makeReset('short-pinned', 100),
          makeReset('short-90-b', 90),
          makeReset('quick-65', 65),
        ],
        shieldScripts: base.shieldScripts,
        stillUsPrompts: base.stillUsPrompts,
        crisisHelplines: base.crisisHelplines,
        retiredIds: base.retiredIds,
      );
      final pinned = _run(const [
        ToggleFavoriteReset('long-pinned'),
        ToggleFavoriteReset('short-pinned'),
      ]);
      expect(AppView.resets(edition, pinned).map((r) => r.id), [
        'long-pinned',
        'short-pinned',
        'first-120',
        'short-90-a',
        'short-90-b',
        'quick-65',
      ]);
      final shortest = _run(const [
        SelectResetOrder(ResetOrder.shortestFirst),
      ], pinned);
      expect(AppView.resets(edition, shortest).map((r) => r.id), [
        'long-pinned',
        'short-pinned',
        'quick-65',
        'short-90-a',
        'short-90-b',
        'first-120',
      ]);
      final quick = _run(const [
        SelectResetOrder(ResetOrder.twoMinutesOrLess),
      ], pinned);
      expect(AppView.resets(edition, quick).map((r) => r.id), [
        'short-pinned',
        'quick-65',
        'short-90-a',
        'short-90-b',
        'first-120',
      ]);

      final longOnly = Edition(
        editionDate: base.editionDate,
        publishedAt: base.publishedAt,
        weeklyDrop: base.weeklyDrop,
        lifelines: base.lifelines,
        resets: [
          makeReset('long-180', 180),
          makeReset('pinned-150', 150),
          makeReset('mid-130-a', 130),
          makeReset('mid-130-b', 130),
        ],
        shieldScripts: base.shieldScripts,
        stillUsPrompts: base.stillUsPrompts,
        crisisHelplines: base.crisisHelplines,
        retiredIds: base.retiredIds,
      );
      final fallback = _run(const [
        ToggleFavoriteReset('pinned-150'),
        SelectResetOrder(ResetOrder.twoMinutesOrLess),
      ]);
      expect(AppView.resets(longOnly, fallback).map((r) => r.id), [
        'pinned-150',
        'mid-130-a',
        'mid-130-b',
        'long-180',
      ]);
    });
  });

  group('weekly drop', () {
    test('is caught up when every card is read, or when there are none', () {
      final edition = _seedEdition(drop: [_drop('one'), _drop('two')]);
      expect(AppView.caughtUp(_seedEdition(), const AppState()), isTrue);
      expect(AppView.caughtUp(edition, const AppState()), isFalse);
      final read = _run([
        const ToggleDropRead('one'),
        const ToggleDropRead('two'),
      ]);
      expect(AppView.caughtUp(edition, read), isTrue);
      expect(
        AppView.caughtUp(edition, _run([const ToggleDropRead('two')], read)),
        isFalse,
      );
    });

    test('a new edition forgets old read marks', () {
      final state = _run([
        const ToggleDropRead('one'),
        const ToggleDropRead('two'),
        const ApplyEdition(dropIds: ['two', 'three'], retiredIds: []),
      ]);
      expect(state.personal.readDrops, ['two']);
    });
  });

  group('retired programs', () {
    test('leave the saved lists, and the reader is told how many', () {
      final state = _run([
        const ToggleSavedLifeline('old-fund'),
        const SetLifelineProgress('old-fund', LifelineProgress.waiting),
        const SetLifelineNote('old-fund', 'Waiting on letter'),
        const ToggleSavedLifeline('dollar-for'),
        const SetLifelineProgress('dollar-for', LifelineProgress.applied),
        const SetLifelineNote('dollar-for', 'Sent hospital bill'),
        const ToggleFavoriteReset('old-reset'),
        const ApplyEdition(dropIds: [], retiredIds: ['old-fund', 'old-reset']),
      ]);
      expect(state.personal.savedLifelines, ['dollar-for']);
      expect(state.personal.lifelineProgress, {
        'dollar-for': LifelineProgress.applied,
      });
      expect(state.personal.lifelineNotes, {
        'dollar-for': 'Sent hospital bill',
      });
      expect(state.personal.favoriteResets, isEmpty);
      expect(state.retiredNotice, 2);
      expect(_run([const DismissRetiredNotice()], state).retiredNotice, 0);
    });

    test('say nothing when nothing saved was retired', () {
      final state = _run([
        const ToggleSavedLifeline('dollar-for'),
        const ApplyEdition(dropIds: [], retiredIds: ['old-fund']),
      ]);
      expect(state.retiredNotice, 0);
    });

    test('an unread notice survives the next edition', () {
      final state = _run([
        const ToggleSavedLifeline('old-fund'),
        const ApplyEdition(dropIds: [], retiredIds: ['old-fund']),
        const ApplyEdition(dropIds: [], retiredIds: ['old-fund']),
      ]);
      expect(state.retiredNotice, 1);
    });
  });

  group('two things today', () {
    test('has exactly two urgent slots, whatever is asked', () {
      final state = _run([
        const EditUrgent(0, 'Refill the script'),
        const EditUrgent(1, 'Call about the claim'),
        const EditUrgent(2, 'A third thing'),
        const EditUrgent(-1, 'A sneaky thing'),
        const ToggleUrgent(5),
      ]);
      expect(state.personal.triage.urgent.map((i) => i.text), [
        'Refill the script',
        'Call about the claim',
      ]);
    });

    test('checks items off, and an emptied line is not done', () {
      final state = _run([
        const EditUrgent(0, 'Refill the script'),
        const ToggleUrgent(0),
        const ToggleUrgent(1),
        const EditDelegate('Laundry, to my brother'),
        const ToggleDelegate(),
      ]);
      expect(state.personal.triage.urgent.map((i) => i.done), [true, false]);
      expect(state.personal.triage.delegate.done, isTrue);
      expect(
        _run([
          const EditUrgent(0, '  '),
        ], state).personal.triage.urgent.first.done,
        isFalse,
      );
    });

    test('keeps one line, no control characters, at most 120 characters', () {
      final state = _run([
        EditLeaveUndone('The laundry\nmountain\u0007\u202E${'x' * 200}'),
      ]);
      final text = state.personal.triage.leaveUndone;
      expect(text, startsWith('The laundry mountainx'));
      expect(text.runes, hasLength(120));
    });

    test('keeps a trailing space so typing feels normal', () {
      final state = _run([const EditUrgent(0, 'Refill ')]);
      expect(state.personal.triage.urgent.first.text, 'Refill ');
    });

    test('resets for tomorrow in one step and can be undone', () {
      final full = _run([
        const EditUrgent(0, 'Refill the script'),
        const EditLeaveUndone('Laundry'),
      ]);
      final cleared = _run([const ResetForTomorrow()], full);
      expect(cleared.personal.triage.isBlank, isTrue);
      expect(cleared.clearedTriage, full.personal.triage);
      final back = _run([const UndoReset()], cleared);
      expect(back.personal.triage, full.personal.triage);
      expect(back.clearedTriage, isNull);
    });

    test('typing after a reset drops the undo copy', () {
      final state = _run([
        const EditUrgent(0, 'Old'),
        const ResetForTomorrow(),
        const EditUrgent(0, 'New'),
        const UndoReset(),
      ]);
      expect(state.personal.triage.urgent.first.text, 'New');
    });

    test('a field that repeats its emptied text keeps the undo copy', () {
      final full = _run([
        const EditUrgent(0, 'Refill'),
        const EditDelegate('Groceries'),
        const EditLeaveUndone('Laundry'),
      ]);
      // Text fields follow the card, and then report what they show.
      final back = _run([
        const ResetForTomorrow(),
        const EditUrgent(0, ''),
        const EditUrgent(1, ''),
        const EditDelegate(''),
        const EditLeaveUndone(''),
        const UndoReset(),
      ], full);
      expect(back.personal.triage, full.personal.triage);
    });

    test('resetting an empty card keeps an earlier undo copy', () {
      final state = _run([
        const EditUrgent(0, 'Old'),
        const ResetForTomorrow(),
        const ResetForTomorrow(),
        const UndoReset(),
      ]);
      expect(state.personal.triage.urgent.first.text, 'Old');
    });
  });

  group('comfort', () {
    test('follows the phone until a palette is picked', () {
      PaletteId resolve(
        PaletteId? choice, {
        bool dark = false,
        bool hc = false,
      }) =>
          ComfortSettings(palette: choice)
              .resolvePalette(systemDark: dark, systemHighContrast: hc);
      expect(resolve(null), PaletteId.daylight);
      expect(resolve(null, dark: true), PaletteId.evening);
      expect(resolve(null, hc: true), PaletteId.daylightHighContrast);
      expect(
        resolve(null, dark: true, hc: true),
        PaletteId.eveningHighContrast,
      );
      expect(resolve(PaletteId.evening), PaletteId.evening);
      expect(resolve(PaletteId.daylight, dark: true), PaletteId.daylight);
      expect(
        resolve(PaletteId.evening, hc: true),
        PaletteId.eveningHighContrast,
        reason: 'the phone asked for more contrast',
      );
      expect(
        resolve(PaletteId.daylightHighContrast, dark: true),
        PaletteId.daylightHighContrast,
      );
    });

    test('accepts only the three text sizes', () {
      expect(_run([const SetScale(1200)]).comfort.scaleMilli, 1200);
      expect(_run([const SetScale(9000)]).comfort.scaleMilli, 1000);
    });

    test('remembers the thumb side', () {
      expect(
        _run([const SetThumbSide(ThumbSide.left)]).comfort.thumbSide,
        ThumbSide.left,
      );
    });

    test('turns haptics off and back on, and palette changes keep it', () {
      const start = AppState();
      expect(start.comfort.hapticsEnabled, isTrue);
      final muted = _run([
        const SetHapticsEnabled(enabled: false),
        const SetPalette(PaletteId.evening),
      ], start);
      expect(muted.comfort.hapticsEnabled, isFalse);
      expect(muted.comfort.palette, PaletteId.evening);
      expect(
        _run([
          const SetHapticsEnabled(enabled: true),
        ], muted).comfort.hapticsEnabled,
        isTrue,
      );
    });
  });

  group('storage', () {
    final full = _run([
      const SelectTab(AppTab.shield),
      const SetIncludeKids(include: true),
      const SelectCategory(LifelineCategory.kidsAtHome),
      const ToggleSavedLifeline('dollar-for'),
      const SetLifelineProgress('dollar-for', LifelineProgress.applied),
      const SetLifelineNote('dollar-for', 'Called intake desk'),
      const ToggleFavoriteReset('sunday-dread'),
      const ToggleDropRead('one'),
      const EditUrgent(0, 'Refill'),
      const ToggleUrgent(0),
      const EditDelegate('Laundry'),
      const EditLeaveUndone('Lawn'),
      const SetFillValue(ScriptToken.partner, 'Sam'),
      const SetPalette(PaletteId.evening),
      const SetScale(1400),
      const SetThumbSide(ThumbSide.left),
      const SetHapticsEnabled(enabled: false),
    ]);

    test('round trips personal state and comfort separately', () {
      expect(PersonalState.fromJson(full.personal.toJson()), full.personal);
      expect(ComfortSettings.fromJson(full.comfort.toJson()), full.comfort);
    });

    test('one damaged field does not cost the reader the rest', () {
      final json = full.personal.toJson();
      json['triage'] = 'gone';
      json['favorite_resets'] = ['ok-id', 7, 'NOT A SLUG', 'ok-id'];
      final restored = PersonalState.fromJson(json);
      expect(restored.savedLifelines, ['dollar-for']);
      expect(restored.favoriteResets, ['ok-id']);
      expect(restored.triage.isBlank, isTrue);
      expect(restored.includeKids, isTrue);
    });

    test('a stored blank made only of hidden characters is not a value', () {
      final restored = PersonalState.fromJson({
        'fill_values': {'name': '\u202E\u200B', 'partner': 'Sam\u200B'},
      });
      expect(restored.fillValues, {ScriptToken.partner: 'Sam'});
    });

    test(
      'legacy saved list without lifeline_progress defaults to To check',
      () {
        final restored = PersonalState.fromJson({
          'saved_lifelines': ['dollar-for', 'family-reach'],
        });
        expect(restored.lifelineProgress, {
          'dollar-for': LifelineProgress.toCheck,
          'family-reach': LifelineProgress.toCheck,
        });
      },
    );

    test(
      'invalid progress strings fall back to To check and unsaved entries drop',
      () {
        final restored = PersonalState.fromJson({
          'saved_lifelines': ['dollar-for', 'family-reach'],
          'lifeline_progress': {
            'dollar-for': 'waiting',
            'family-reach': 'bogus',
            'not-saved': 'applied',
          },
        });
        expect(restored.lifelineProgress, {
          'dollar-for': LifelineProgress.waiting,
          'family-reach': LifelineProgress.toCheck,
        });
      },
    );

    test('missing or corrupted lifeline_notes falls back to empty without losing saved programs', () {
      final legacy = PersonalState.fromJson({
        'saved_lifelines': ['dollar-for', 'family-reach'],
        'lifeline_progress': {'dollar-for': 'applied'},
      });
      expect(legacy.savedLifelines, ['dollar-for', 'family-reach']);
      expect(legacy.lifelineProgress['dollar-for'], LifelineProgress.applied);
      expect(legacy.lifelineNotes, isEmpty);

      final damaged = PersonalState.fromJson({
        'saved_lifelines': ['dollar-for', 'family-reach'],
        'lifeline_notes': {
          'dollar-for': 'Sarah\nChen\u200B',
          'family-reach': '   ',
          'not-saved': 'Ignored',
        },
      });
      expect(damaged.lifelineNotes, {'dollar-for': 'Sarah Chen'});

      final wrongType = PersonalState.fromJson({
        'saved_lifelines': ['dollar-for'],
        'lifeline_notes': 42,
      });
      expect(wrongType.savedLifelines, ['dollar-for']);
      expect(wrongType.lifelineNotes, isEmpty);
    });

    test('nonsense restores a fresh start instead of crashing', () {
      for (final junk in [null, 7, 'x', <Object?>[], <String, Object?>{}]) {
        expect(PersonalState.fromJson(junk), const PersonalState());
        expect(ComfortSettings.fromJson(junk), const ComfortSettings());
      }
    });

    test('comfort holds nothing personal', () {
      expect(full.comfort.toJson().keys, [
        'palette',
        'scale_milli',
        'thumb_side',
        'haptics_enabled',
      ]);
    });

    test(
      'legacy comfort payload without haptics_enabled defaults haptics on',
      () {
        final legacy = ComfortSettings.fromJson({
          'palette': 'evening',
          'scale_milli': 1200,
          'thumb_side': 'left',
        });
        expect(legacy.palette, PaletteId.evening);
        expect(legacy.scaleMilli, 1200);
        expect(legacy.thumbSide, ThumbSide.left);
        expect(legacy.hapticsEnabled, isTrue);

        final damaged = ComfortSettings.fromJson({'haptics_enabled': 'nope'});
        expect(damaged.hapticsEnabled, isTrue);
      },
    );
  });

  group('events', () {
    test('every event survives a trip through JSON', () {
      const events = <AppEvent>[
        SelectTab(AppTab.resets),
        SelectCategory(LifelineCategory.workAndLegal),
        SelectCategory(null),
        SetSearchQuery('rent'),
        SetOpenOnly(openOnly: true),
        SetMaxApplyTime(ApplyTimeFilter.tenMinutes),
        ClearFieldGuideFilters(),
        SelectResetOrder(ResetOrder.shortestFirst),
        SetIncludeKids(include: true),
        ToggleSavedLifeline('a'),
        UndoUnsaveLifeline(),
        DismissRemovedLifeline(),
        SetLifelineProgress('a', LifelineProgress.applied),
        SetLifelineNote('a', 'Case 42'),
        SelectSavedStatusFilter(LifelineProgress.waiting),
        SelectSavedStatusFilter(null),
        ToggleFavoriteReset('b'),
        ToggleDropRead('c'),
        EditUrgent(1, 'x'),
        ToggleUrgent(1),
        EditDelegate('y'),
        ToggleDelegate(),
        EditLeaveUndone('z'),
        ResetForTomorrow(),
        UndoReset(),
        SetFillValue(ScriptToken.day, 'Tuesday'),
        ClearFillValues(),
        SetPalette(PaletteId.evening),
        SetPalette(null),
        SetScale(1200),
        SetThumbSide(ThumbSide.left),
        SetHapticsEnabled(enabled: false),
        ApplyEdition(dropIds: ['a'], retiredIds: ['b']),
        DismissRetiredNotice(),
      ];
      expect(events.map((e) => e.toJson()['type']).toSet(), AppEvent.types);
      for (final event in events) {
        final copy = AppEvent.fromJson(event.toJson());
        expect(copy.toJson(), event.toJson());
        expect(copy.runtimeType, event.runtimeType);
      }
      expect(
        () => AppEvent.fromJson({'type': 'launch_confetti'}),
        throwsA(isA<WireFormatException>()),
      );
    });

    test('clear fill values empties all blanks in one step', () {
      final filled = _run(const [
        SetFillValue(ScriptToken.name, 'Dana'),
        SetFillValue(ScriptToken.partner, 'Sam'),
        SetFillValue(ScriptToken.day, 'Thursday'),
      ]);
      expect(filled.personal.fillValues, hasLength(3));
      final cleared = _run(const [ClearFillValues()], filled);
      expect(cleared.personal.fillValues, isEmpty);
      expect(_run(const [ClearFillValues()], cleared), cleared);
    });
  });

  group('script filling', () {
    FilledScript fill(String body, Map<ScriptToken, String> values) =>
        ScriptFill.fill(body, values);

    test('replaces every token and reports what is missing', () {
      final out = fill('Hi [Name]. [Partner] is resting. Try [Day], [Name].', {
        ScriptToken.name: 'Dana',
        ScriptToken.partner: 'Sam',
      });
      expect(out.text, 'Hi Dana. Sam is resting. Try [Day], Dana.');
      expect(out.missing, [ScriptToken.day]);
    });

    test('blank values leave the token in place', () {
      final out = fill('Hi [Name].', {ScriptToken.name: ' \u200B '});
      expect(out.text, 'Hi [Name].');
      expect(out.missing, [ScriptToken.name]);
    });

    test('a value that looks like a token is not filled again', () {
      final out = fill('Hi [Name]. [Partner].', {
        ScriptToken.name: '[Partner]',
        ScriptToken.partner: 'Sam',
      });
      expect(out.text, 'Hi [Partner]. Sam.');
      expect(out.missing, isEmpty);
    });

    test('strips control and direction characters and folds spaces', () {
      expect(ScriptFill.clean('  Da\u202Ena\n\tLee\u0000 '), 'Dana Lee');
      expect(ScriptFill.clean('Zoë 李雷'), 'Zoë 李雷');
      expect(ScriptFill.clean('A\u00A0\u3000B'), 'A B');
    });

    test('stops at 40 characters without leaving half an emoji', () {
      expect(ScriptFill.clean('x' * 60).runes, hasLength(40));
      final family = '${'x' * 38}\u{1F469}\u200D\u{1F467}';
      expect(ScriptFill.clean(family), '${'x' * 38}\u{1F469}');
    });

    test('hands back pieces so the app can mark what was filled', () {
      final out = fill('Hi [Name], see [Day]', {ScriptToken.name: 'Dana'});
      expect(out.pieces.map((p) => (p.text, p.token, p.filled)), [
        ('Hi ', null, false),
        ('Dana', ScriptToken.name, true),
        (', see ', null, false),
        ('[Day]', ScriptToken.day, false),
      ]);
    });

    test('reports remaining tokens in order of first appearance', () {
      expect(
        ScriptFill.remainingTokens(
          'Porch drop [Day] after 3 for [Partner] and [Day]',
        ),
        [ScriptToken.day, ScriptToken.partner],
      );
      expect(
        ScriptFill.remainingTokens('Porch drop Thursday after 3 for Alex'),
        isEmpty,
      );
    });

    test('every seeded text uses only known tokens', () {
      final known = {for (final t in ScriptToken.values) t.placeholder};
      for (final script in _seedEdition().shieldScripts) {
        final used = RegExp(r'\[[^\]]*\]')
            .allMatches(script.body)
            .map((m) => m[0]!);
        expect(known, containsAll(used.toSet()), reason: script.id);
      }
    });
  });

  group('pacer clock', () {
    const pattern = HapticPattern(
      cycles: 3,
      inhaleMs: 2000,
      topUpInhaleMs: 1000,
      exhaleMs: 6000,
      pauseMs: 1000,
      intensityMilli: 550,
    );

    test('knows the phase, the breath and how far along it is', () {
      PacerFrame at(int ms) => PacerFrame.at(pattern, ms);
      expect(at(0).phase, HapticPhase.inhale);
      expect(at(0).breath, 1);
      expect(at(1000).phaseProgressMilli, 500);
      expect(at(2000).phase, HapticPhase.topUp);
      expect(at(3000).phase, HapticPhase.exhale);
      expect(at(9500).phase, HapticPhase.pause);
      expect(at(10000).breath, 2);
      expect(at(10000).phase, HapticPhase.inhale);
      expect(at(29999).finished, isFalse);
      expect(at(30000).finished, isTrue);
      expect(at(30000).breath, 3);
      expect(at(99999).finished, isTrue);
      expect(at(-5).phase, HapticPhase.inhale);
    });

    test('skips the second inhale when a pattern has none', () {
      const plain = HapticPattern(
        cycles: 3,
        inhaleMs: 4000,
        topUpInhaleMs: 0,
        exhaleMs: 6000,
        pauseMs: 2000,
        intensityMilli: 500,
      );
      expect(PacerFrame.at(plain, 4000).phase, HapticPhase.exhale);
    });

    test('agrees with the haptic timeline at every segment edge', () {
      for (final reset in _seedEdition().resets) {
        for (final s in HapticTimeline.build(reset.hapticPattern)) {
          final frame = PacerFrame.at(reset.hapticPattern, s.startMs);
          expect(frame.phase, s.phase, reason: '${reset.id} ${s.startMs}');
          expect(frame.phaseProgressMilli, 0);
          final last = PacerFrame.at(
            reset.hapticPattern,
            s.startMs + s.durationMs - 1,
          );
          expect(last.phase, s.phase);
        }
      }
    });
  });

  group('mechanism glossary', () {
    test('explains every mechanism with a source already in the resets', () {
      final cited = _seedEdition().resets.map((r) => r.citationUrl).toSet();
      expect(
        mechanismGlossary.map((g) => g.mechanism),
        EvidenceMechanism.values,
      );
      for (final entry in mechanismGlossary) {
        expect(
          cited,
          contains(entry.citationUrl),
          reason: entry.mechanism.wire,
        );
        final findings = [
          for (final (field, text) in [
            ('what_it_is', entry.whatItIs),
            ('what_studies_show', entry.whatStudiesShow),
          ])
            ...ToneRules.check(text, field: field),
        ];
        expect(findings, isEmpty, reason: entry.mechanism.wire);
      }
    });
  });

  group('interface text', () {
    test('follows the house style and has no loose placeholders', () {
      for (final item in UiText.values) {
        final shown = item.text.replaceAll('{}', '2');
        expect(
          ToneRules.check(shown, field: item.name),
          isEmpty,
          reason: item.name,
        );
        expect(item.text.trim(), item.text);
      }
      for (final status in LiveStatus.values) {
        expect(
          ToneRules.check(status.meaning, field: status.wire),
          isEmpty,
          reason: status.wire,
        );
      }
    });

    test('fills its blanks in order', () {
      expect(UiText.breathCount.fill([2, 9]), 'Breath 2 of\u00A09');
      expect(() => UiText.breathCount.fill([2]), throwsArgumentError);
      expect(() => UiText.save.fill([1]), throwsArgumentError);
    });
  });
}

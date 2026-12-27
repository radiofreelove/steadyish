import 'dart:math' as math;

import '../enums/wire_enums.dart';
import '../model/edition.dart';
import 'app_event.dart';
import 'app_state.dart';

/// Every change the app can make to its own state.
///
/// Swift runs the same table of cases from `state_machine_vectors.json`.
abstract final class SteadyishStateMachine {
  /// Applies [event] to [state].
  static AppState reduce(AppState state, AppEvent event) {
    final personal = state.personal;
    final triage = personal.triage;
    return switch (event) {
      SelectTab(:final tab) => state.copyWith(tab: tab),
      SelectCategory(:final category) =>
        category == LifelineCategory.kidsAtHome && !personal.includeKids
            ? state
            : state.withCategory(category),
      SetSearchQuery(:final query) => state.copyWith(
        searchQuery: TriageItem.clip(query),
      ),
      SetOpenOnly(:final openOnly) => state.copyWith(openOnly: openOnly),
      SetMaxApplyTime(:final maxApplyTime) => state.copyWith(
        maxApplyTime: maxApplyTime,
      ),
      ClearFieldGuideFilters() =>
        state
            .withCategory(null)
            .copyWith(
              searchQuery: '',
              openOnly: false,
              maxApplyTime: ApplyTimeFilter.any,
            ),
      SelectResetOrder(:final order) => state.copyWith(resetOrder: order),
      SetIncludeKids(:final include) =>
        state
            .withCategory(
              !include && state.category == LifelineCategory.kidsAtHome
                  ? null
                  : state.category,
            )
            .copyWith(personal: personal.copyWith(includeKids: include)),
      ToggleSavedLifeline(:final id) => _toggleSavedLifeline(state, id),
      UndoUnsaveLifeline() => _undoUnsaveLifeline(state),
      DismissRemovedLifeline() => state.withRemovedLifeline(null),
      SetLifelineProgress(:final id, :final progress) =>
        personal.savedLifelines.contains(id)
            ? state.copyWith(
                personal: personal.copyWith(
                  lifelineProgress: {
                    ...personal.lifelineProgress,
                    id: progress,
                  },
                ),
              )
            : state,
      SetLifelineNote(:final id, :final text) => _setLifelineNote(
        state,
        id,
        text,
      ),
      SelectSavedStatusFilter(:final progress) => state.withSavedStatusFilter(
        progress,
      ),
      ToggleFavoriteReset(:final id) => state.copyWith(
        personal: personal.copyWith(
          favoriteResets: _toggled(personal.favoriteResets, id),
        ),
      ),
      ToggleDropRead(:final id) => state.copyWith(
        personal: personal.copyWith(
          readDrops: _toggled(personal.readDrops, id),
        ),
      ),
      EditUrgent(slot: 0, :final text) => _edited(
        state,
        triage.copyWith(first: triage.first.withText(text)),
      ),
      EditUrgent(slot: 1, :final text) => _edited(
        state,
        triage.copyWith(second: triage.second.withText(text)),
      ),
      EditUrgent() => state,
      ToggleUrgent(slot: 0) => state.withTriage(
        triage.copyWith(first: triage.first.withDone(done: !triage.first.done)),
        cleared: state.clearedTriage,
      ),
      ToggleUrgent(slot: 1) => state.withTriage(
        triage.copyWith(
          second: triage.second.withDone(done: !triage.second.done),
        ),
        cleared: state.clearedTriage,
      ),
      ToggleUrgent() => state,
      EditDelegate(:final text) => _edited(
        state,
        triage.copyWith(delegate: triage.delegate.withText(text)),
      ),
      ToggleDelegate() => state.withTriage(
        triage.copyWith(
          delegate: triage.delegate.withDone(done: !triage.delegate.done),
        ),
        cleared: state.clearedTriage,
      ),
      EditLeaveUndone(:final text) => _edited(
        state,
        triage.copyWith(leaveUndone: TriageItem.clip(text)),
      ),
      ResetForTomorrow() =>
        triage.isBlank
            ? state
            : state.withTriage(const TriageCard(), cleared: triage),
      UndoReset() => switch (state.clearedTriage) {
        final TriageCard card => state.withTriage(card),
        null => state,
      },
      SetFillValue(:final token, :final text) => state.copyWith(
        personal: personal.copyWith(
          fillValues: {...personal.fillValues, token: TriageItem.clip(text)}
            ..removeWhere((_, value) => value.isEmpty),
        ),
      ),
      ClearFillValues() =>
        personal.fillValues.isEmpty
            ? state
            : state.copyWith(personal: personal.copyWith(fillValues: const {})),
      SetPalette(:final palette) => state.copyWith(
        comfort: state.comfort.withPalette(palette),
      ),
      SetScale(:final scaleMilli) =>
        ComfortSettings.scales.contains(scaleMilli)
            ? state.copyWith(
                comfort: state.comfort.copyWith(scaleMilli: scaleMilli),
              )
            : state,
      SetThumbSide(:final side) => state.copyWith(
        comfort: state.comfort.copyWith(thumbSide: side),
      ),
      SetHapticsEnabled(:final enabled) => state.copyWith(
        comfort: state.comfort.copyWith(hapticsEnabled: enabled),
      ),
      ApplyEdition(:final dropIds, :final retiredIds) => _applied(
        state,
        dropIds.toSet(),
        retiredIds.toSet(),
      ),
      DismissRetiredNotice() => state.copyWith(retiredNotice: 0),
    };
  }

  /// Text fields follow the card and then report what they show, so an edit
  /// may change nothing. Only a real one drops the undo copy.
  static AppState _edited(AppState state, TriageCard card) =>
      card == state.personal.triage ? state : state.withTriage(card);

  static List<String> _toggled(List<String> ids, String id) => [
    for (final other in ids)
      if (other != id) other,
    if (!ids.contains(id)) id,
  ];

  static AppState _toggleSavedLifeline(AppState state, String id) {
    final personal = state.personal;
    final index = personal.savedLifelines.indexOf(id);
    final wasSaved = index != -1;
    final saved = _toggled(personal.savedLifelines, id);
    final progress = {...personal.lifelineProgress};
    final notes = {...personal.lifelineNotes};
    final RemovedLifeline? removedLifeline;
    if (wasSaved) {
      final priorProgress = progress.remove(id) ?? LifelineProgress.toCheck;
      final priorNote = notes.remove(id);
      removedLifeline = RemovedLifeline(
        id: id,
        progress: priorProgress,
        index: index,
        note: priorNote,
      );
    } else {
      progress[id] = LifelineProgress.toCheck;
      removedLifeline = state.removedLifeline?.id == id
          ? null
          : state.removedLifeline;
    }
    return state
        .copyWith(
          personal: personal.copyWith(
            savedLifelines: saved,
            lifelineProgress: progress,
            lifelineNotes: notes,
          ),
        )
        .withRemovedLifeline(removedLifeline);
  }

  static AppState _undoUnsaveLifeline(AppState state) {
    final removed = state.removedLifeline;
    if (removed == null) return state;
    final personal = state.personal;
    final saved = [...personal.savedLifelines];
    if (!saved.contains(removed.id)) {
      final insertAt = math.min(math.max(removed.index, 0), saved.length);
      saved.insert(insertAt, removed.id);
    }
    final progress = {
      ...personal.lifelineProgress,
      removed.id: removed.progress,
    };
    final notes = {...personal.lifelineNotes};
    if (removed.note case final String note when note.trim().isNotEmpty) {
      notes[removed.id] = note;
    }
    return state
        .copyWith(
          personal: personal.copyWith(
            savedLifelines: saved,
            lifelineProgress: progress,
            lifelineNotes: notes,
          ),
        )
        .withRemovedLifeline(null);
  }

  static AppState _setLifelineNote(AppState state, String id, String text) {
    final personal = state.personal;
    if (!personal.savedLifelines.contains(id)) return state;
    final line = TriageItem.clip(text);
    final notes = {...personal.lifelineNotes};
    if (line.trim().isEmpty) {
      notes.remove(id);
    } else {
      notes[id] = line;
    }
    return state.copyWith(personal: personal.copyWith(lifelineNotes: notes));
  }

  static AppState _applied(
    AppState state,
    Set<String> dropIds,
    Set<String> retired,
  ) {
    List<String> live(List<String> ids) => [
      for (final id in ids)
        if (!retired.contains(id)) id,
    ];
    final personal = state.personal;
    final saved = live(personal.savedLifelines);
    final favorites = live(personal.favoriteResets);
    final lost =
        personal.savedLifelines.length -
        saved.length +
        personal.favoriteResets.length -
        favorites.length;
    final removedLifeline =
        state.removedLifeline != null &&
            retired.contains(state.removedLifeline!.id)
        ? null
        : state.removedLifeline;
    return state
        .copyWith(
          personal: personal.copyWith(
            savedLifelines: saved,
            lifelineProgress: {
              for (final id in saved)
                id: personal.lifelineProgress[id] ?? LifelineProgress.toCheck,
            },
            lifelineNotes: {
              for (final id in saved)
                if (personal.lifelineNotes[id] case final String note) id: note,
            },
            favoriteResets: favorites,
            readDrops: [
              for (final id in personal.readDrops)
                if (dropIds.contains(id)) id,
            ],
          ),
          retiredNotice: state.retiredNotice + lost,
        )
        .withRemovedLifeline(removedLifeline);
  }
}

/// What the current state shows from an edition.
abstract final class AppView {
  /// Categories offered as filters.
  static List<LifelineCategory> categories(AppState state) => [
    for (final category in LifelineCategory.values)
      if (category != LifelineCategory.kidsAtHome || state.personal.includeKids)
        category,
  ];

  /// Programs that match the filters, paused ones last.
  static List<Lifeline> lifelines(Edition edition, AppState state) {
    final shown = [
      for (final l in _matchingBaseFilters(edition, state))
        if (state.category == null || l.category == state.category) l,
    ];
    return [
      for (final l in shown)
        if (l.liveStatus != LiveStatus.paused) l,
      for (final l in shown)
        if (l.liveStatus == LiveStatus.paused) l,
    ];
  }

  /// Number of programs matching active search, status, apply-time, and kids
  /// filters for [category], or across all visible categories when null.
  static int lifelineCount(
    Edition edition,
    AppState state,
    LifelineCategory? category,
  ) {
    final matching = _matchingBaseFilters(edition, state);
    if (category == null) return matching.length;
    return matching.where((l) => l.category == category).length;
  }

  /// Number of programs in scope (respecting kids visibility) with confirmed
  /// open status.
  static int openLifelineCount(Edition edition, AppState state) => edition
      .lifelines
      .where(
        (l) =>
            (!l.kidsOnly || state.personal.includeKids) &&
            l.liveStatus == LiveStatus.open,
      )
      .length;

  /// Total number of programs in scope (respecting kids visibility) before
  /// transient Field Guide filters.
  static int scopedLifelineCount(Edition edition, AppState state) => edition
      .lifelines
      .where((l) => !l.kidsOnly || state.personal.includeKids)
      .length;

  /// Number of non-default transient Field Guide filters currently active.
  static int activeFilterCount(AppState state) =>
      (state.searchQuery.trim().isNotEmpty ? 1 : 0) +
      (state.openOnly ? 1 : 0) +
      (state.maxApplyTime != ApplyTimeFilter.any ? 1 : 0) +
      (state.category != null ? 1 : 0);

  static List<Lifeline> _matchingBaseFilters(Edition edition, AppState state) {
    final needle = state.searchQuery.trim().toLowerCase();
    final maxMinutes = state.maxApplyTime.maxMinutes;
    return [
      for (final l in edition.lifelines)
        if ((!l.kidsOnly || state.personal.includeKids) &&
            (!state.openOnly || l.liveStatus == LiveStatus.open) &&
            (maxMinutes == null || l.applyMinutes <= maxMinutes) &&
            (needle.isEmpty || _matchesQuery(l, needle)))
          l,
    ];
  }

  static bool _matchesQuery(Lifeline l, String needle) =>
      l.name.toLowerCase().contains(needle) ||
      l.tagline.toLowerCase().contains(needle) ||
      l.whatItActuallyIs.toLowerCase().contains(needle) ||
      l.whoReallyQualifies.toLowerCase().contains(needle) ||
      l.theCatch.toLowerCase().contains(needle);

  /// Saved programs still in the edition, oldest first.
  static List<Lifeline> savedLifelines(Edition edition, AppState state) {
    final byId = {for (final l in edition.lifelines) l.id: l};
    return [for (final id in state.personal.savedLifelines) ?byId[id]];
  }

  /// Saved programs still in the edition matching [AppState.savedStatusFilter],
  /// oldest first.
  static List<Lifeline> filteredSavedLifelines(
    Edition edition,
    AppState state,
  ) {
    final saved = savedLifelines(edition, state);
    final filter = state.savedStatusFilter;
    if (filter == null) return saved;
    return [
      for (final l in saved)
        if ((state.personal.lifelineProgress[l.id] ??
                LifelineProgress.toCheck) ==
            filter)
          l,
    ];
  }

  /// Number of saved programs in [edition] with [progress], or all saved
  /// programs when null.
  static int savedLifelineCount(
    Edition edition,
    AppState state,
    LifelineProgress? progress,
  ) {
    final saved = savedLifelines(edition, state);
    if (progress == null) return saved.length;
    return saved
        .where(
          (l) =>
              (state.personal.lifelineProgress[l.id] ??
                  LifelineProgress.toCheck) ==
              progress,
        )
        .length;
  }

  /// Resets with favorites first, ordered or filtered by duration.
  static List<ResetItem> resets(Edition edition, AppState state) {
    final favorites = state.personal.favoriteResets.toSet();
    final pinned = [
      for (final r in edition.resets)
        if (favorites.contains(r.id)) r,
    ];
    final rest = [
      for (final r in edition.resets)
        if (!favorites.contains(r.id)) r,
    ];
    return switch (state.resetOrder) {
      ResetOrder.all => [...pinned, ...rest],
      ResetOrder.shortestFirst => [...pinned, ..._sortedByDuration(rest)],
      ResetOrder.twoMinutesOrLess => () {
        final quick = [
          for (final r in pinned)
            if (r.durationSeconds <= 120) r,
          ..._sortedByDuration([
            for (final r in rest)
              if (r.durationSeconds <= 120) r,
          ]),
        ];
        return quick.isEmpty ? [...pinned, ..._sortedByDuration(rest)] : quick;
      }(),
    };
  }

  static List<ResetItem> _sortedByDuration(List<ResetItem> items) {
    final indexed = items.indexed.toList()
      ..sort((a, b) {
        final byDuration = a.$2.durationSeconds.compareTo(b.$2.durationSeconds);
        return byDuration != 0 ? byDuration : a.$1.compareTo(b.$1);
      });
    return [for (final (_, item) in indexed) item];
  }

  /// True when no Weekly Drop card is left to read.
  static bool caughtUp(Edition edition, AppState state) =>
      edition.weeklyDrop.every((c) => state.personal.readDrops.contains(c.id));
}

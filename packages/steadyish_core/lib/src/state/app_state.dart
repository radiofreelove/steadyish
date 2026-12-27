import '../design/design_tokens.dart';
import '../design/ui_text.dart';
import '../enums/wire_enums.dart';
import 'script_fill.dart';

/// The three equal tabs.
enum AppTab {
  /// Practical programs.
  lifelines('lifelines'),

  /// Brief resets.
  resets('resets'),

  /// Boundary texts, today's card and off-topic prompts.
  shield('shield');

  const AppTab(this.wire);

  /// Name used in storage and test vectors.
  final String wire;
}

/// How resets are ordered or filtered in the grid.
enum ResetOrder {
  /// All resets in guide order, favorites first.
  all('all'),

  /// Favorites first, then remaining resets shortest first.
  shortestFirst('shortest_first'),

  /// Resets of two minutes or less, falling back to shortest first.
  twoMinutesOrLess('two_minutes_or_less');

  const ResetOrder(this.wire);

  /// Name used in test vectors.
  final String wire;

  /// The words a reader sees.
  String get label => switch (this) {
    all => UiText.resetOrderAll.text,
    shortestFirst => UiText.resetOrderShortest.text,
    twoMinutesOrLess => UiText.resetOrderTwoMinutes.text,
  };
}

/// Which side the one-handed controls sit on.
enum ThumbSide {
  /// Right thumb.
  right('right'),

  /// Left thumb.
  left('left');

  const ThumbSide(this.wire);

  /// Name used in storage and test vectors.
  final String wire;
}

/// Quick apply-time limit for the Field Guide.
enum ApplyTimeFilter {
  /// Show programs regardless of how long applying takes.
  any('any', null),

  /// Show programs that take 10 minutes or less.
  tenMinutes('ten_minutes', 10),

  /// Show programs that take 20 minutes or less.
  twentyMinutes('twenty_minutes', 20);

  const ApplyTimeFilter(this.wire, this.maxMinutes);

  /// Name used in test vectors.
  final String wire;

  /// Upper bound on `applyMinutes`, or null for no limit.
  final int? maxMinutes;
}

/// Where the reader is with a saved program.
enum LifelineProgress {
  /// Saved to look at later.
  toCheck('to_check', 'To check'),

  /// Application sent.
  applied('applied', 'Applied'),

  /// Waiting to hear back.
  waiting('waiting', 'Waiting'),

  /// Looked and moved on.
  notAFit('not_a_fit', 'Not a fit');

  const LifelineProgress(this.wire, this.label);

  /// Name used in storage and test vectors.
  final String wire;

  /// The words a reader sees.
  final String label;
}

/// How the app looks and feels. Nothing in here is personal.
final class ComfortSettings {
  /// Creates settings.
  const ComfortSettings({
    this.palette,
    this.scaleMilli = 1000,
    this.thumbSide = ThumbSide.right,
    this.hapticsEnabled = true,
  });

  /// Restores settings, using the default for anything damaged.
  factory ComfortSettings.fromJson(Object? json) {
    final map = _map(json);
    final scale = map['scale_milli'];
    final haptics = map['haptics_enabled'];
    return ComfortSettings(
      palette: _byWire(PaletteId.values, (v) => v.wire, map['palette']),
      scaleMilli: scale is int && scales.contains(scale) ? scale : 1000,
      thumbSide:
          _byWire(ThumbSide.values, (v) => v.wire, map['thumb_side']) ??
          ThumbSide.right,
      hapticsEnabled: haptics is bool ? haptics : true,
    );
  }

  /// Text sizes on offer, in thousandths.
  static const scales = [1000, 1200, 1400];

  /// Chosen palette, or null to match the device.
  final PaletteId? palette;

  /// Extra text scale on top of the system setting, in thousandths.
  final int scaleMilli;

  /// Side for one-handed controls.
  final ThumbSide thumbSide;

  /// Whether Pocket Stone resets vibrate on devices with a haptic motor.
  final bool hapticsEnabled;

  /// Picks the palette to draw. If the device asks for more contrast, a
  /// chosen palette gets its high-contrast twin.
  PaletteId resolvePalette({
    required bool systemDark,
    required bool systemHighContrast,
  }) {
    final dark = palette?.isDark ?? systemDark;
    final strong = (palette?.isHighContrast ?? false) || systemHighContrast;
    return PaletteId.values.firstWhere(
      (p) => p.isDark == dark && p.isHighContrast == strong,
    );
  }

  /// Returns a copy with some values replaced.
  ComfortSettings copyWith({
    int? scaleMilli,
    ThumbSide? thumbSide,
    bool? hapticsEnabled,
  }) => ComfortSettings(
    palette: palette,
    scaleMilli: scaleMilli ?? this.scaleMilli,
    thumbSide: thumbSide ?? this.thumbSide,
    hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
  );

  /// Returns a copy with another palette, or null to match the device.
  ComfortSettings withPalette(PaletteId? palette) => ComfortSettings(
    palette: palette,
    scaleMilli: scaleMilli,
    thumbSide: thumbSide,
    hapticsEnabled: hapticsEnabled,
  );

  /// Writes the storage form.
  Map<String, Object?> toJson() => {
    'palette': palette?.wire,
    'scale_milli': scaleMilli,
    'thumb_side': thumbSide.wire,
    'haptics_enabled': hapticsEnabled,
  };

  @override
  bool operator ==(Object other) =>
      other is ComfortSettings &&
      other.palette == palette &&
      other.scaleMilli == scaleMilli &&
      other.thumbSide == thumbSide &&
      other.hapticsEnabled == hapticsEnabled;

  @override
  int get hashCode =>
      Object.hash(palette, scaleMilli, thumbSide, hapticsEnabled);
}

/// One line on today's card.
final class TriageItem {
  /// Creates a line.
  const TriageItem({this.text = '', this.done = false});

  factory TriageItem._restore(Object? json) {
    final map = _map(json);
    final text = map['text'];
    return const TriageItem()
        .withText(text is String ? text : '')
        .withDone(done: map['done'] == true);
  }

  /// Longest line kept, in Unicode scalars.
  static const maxScalars = 120;

  /// Cuts [value] down to one safe line. Spaces at the end survive, so
  /// typing feels normal.
  static String clip(String value) =>
      String.fromCharCodes(ScriptFill.singleLine(value).runes.take(maxScalars));

  /// What to do.
  final String text;

  /// Whether it is done.
  final bool done;

  /// True when there is nothing to read.
  bool get isBlank => text.trim().isEmpty;

  /// Returns a copy with new text. A blank line is never done.
  TriageItem withText(String value) {
    final clipped = clip(value);
    return TriageItem(text: clipped, done: done && clipped.trim().isNotEmpty);
  }

  /// Returns a copy checked or unchecked. A blank line stays unchecked.
  TriageItem withDone({required bool done}) =>
      TriageItem(text: text, done: done && !isBlank);

  /// Writes the storage form.
  Map<String, Object?> toJson() => {'text': text, 'done': done};

  @override
  bool operator ==(Object other) =>
      other is TriageItem && other.text == text && other.done == done;

  @override
  int get hashCode => Object.hash(text, done);
}

/// Two urgent things, one to hand off, and one to let go.
final class TriageCard {
  /// Creates a card.
  const TriageCard({
    this.first = const TriageItem(),
    this.second = const TriageItem(),
    this.delegate = const TriageItem(),
    this.leaveUndone = '',
  });

  factory TriageCard._restore(Object? json) {
    final map = _map(json);
    final urgent = map['urgent'];
    Object? slot(int i) =>
        urgent is List<Object?> && i < urgent.length ? urgent[i] : null;
    final leave = map['leave_undone'];
    return TriageCard(
      first: TriageItem._restore(slot(0)),
      second: TriageItem._restore(slot(1)),
      delegate: TriageItem._restore(map['delegate']),
      leaveUndone: TriageItem.clip(leave is String ? leave : ''),
    );
  }

  /// First urgent thing.
  final TriageItem first;

  /// Second urgent thing. There is no third.
  final TriageItem second;

  /// Something for someone else to do.
  final TriageItem delegate;

  /// Something to leave undone on purpose.
  final String leaveUndone;

  /// The two urgent things.
  List<TriageItem> get urgent => [first, second];

  /// True when nothing is written down.
  bool get isBlank =>
      first.isBlank &&
      second.isBlank &&
      delegate.isBlank &&
      leaveUndone.trim().isEmpty;

  /// Returns a copy with some lines replaced.
  TriageCard copyWith({
    TriageItem? first,
    TriageItem? second,
    TriageItem? delegate,
    String? leaveUndone,
  }) => TriageCard(
    first: first ?? this.first,
    second: second ?? this.second,
    delegate: delegate ?? this.delegate,
    leaveUndone: leaveUndone ?? this.leaveUndone,
  );

  /// Writes the storage form.
  Map<String, Object?> toJson() => {
    'urgent': [first.toJson(), second.toJson()],
    'delegate': delegate.toJson(),
    'leave_undone': leaveUndone,
  };

  @override
  bool operator ==(Object other) =>
      other is TriageCard &&
      other.first == first &&
      other.second == second &&
      other.delegate == delegate &&
      other.leaveUndone == leaveUndone;

  @override
  int get hashCode => Object.hash(first, second, delegate, leaveUndone);
}

/// Everything the reader saved or typed. It stays on the device.
final class PersonalState {
  /// Creates personal state.
  const PersonalState({
    this.includeKids = false,
    this.savedLifelines = const [],
    this.lifelineProgress = const {},
    this.lifelineNotes = const {},
    this.favoriteResets = const [],
    this.readDrops = const [],
    this.triage = const TriageCard(),
    this.fillValues = const {},
  });

  /// Restores saved state. One damaged field falls back to its default and
  /// leaves the rest alone.
  factory PersonalState.fromJson(Object? json) {
    final map = _map(json);
    final saved = _ids(map['saved_lifelines']);
    final progress = _map(map['lifeline_progress']);
    final notes = _map(map['lifeline_notes']);
    final fills = _map(map['fill_values']);
    return PersonalState(
      includeKids: map['include_kids'] == true,
      savedLifelines: saved,
      lifelineProgress: {
        for (final id in saved)
          id:
              _byWire(LifelineProgress.values, (v) => v.wire, progress[id]) ??
              LifelineProgress.toCheck,
      },
      lifelineNotes: {
        for (final id in saved)
          if (notes[id] case final String value)
            if (TriageItem.clip(value) case final line
                when line.trim().isNotEmpty)
              id: line,
      },
      favoriteResets: _ids(map['favorite_resets']),
      readDrops: _ids(map['read_drops']),
      triage: TriageCard._restore(map['triage']),
      fillValues: {
        for (final token in ScriptToken.values)
          if (fills[token.wire] case final String value)
            if (TriageItem.clip(value) case final line
                when line.trim().isNotEmpty)
              token: line,
      },
    );
  }

  static List<String> _ids(Object? json) {
    if (json is! List<Object?>) return const [];
    final slug = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
    return {
      for (final id in json)
        if (id is String && id.length <= 80 && slug.hasMatch(id)) id,
    }.toList(growable: false);
  }

  /// Whether programs for children show up.
  final bool includeKids;

  /// Saved programs, oldest first.
  final List<String> savedLifelines;

  /// Local progress for each saved program.
  final Map<String, LifelineProgress> lifelineProgress;

  /// Private single-line note for each saved program.
  final Map<String, String> lifelineNotes;

  /// Resets kept at the top, oldest first.
  final List<String> favoriteResets;

  /// Weekly Drop cards already read.
  final List<String> readDrops;

  /// Today's card.
  final TriageCard triage;

  /// What the reader typed into the blanks.
  final Map<ScriptToken, String> fillValues;

  /// Returns a copy with some values replaced.
  PersonalState copyWith({
    bool? includeKids,
    List<String>? savedLifelines,
    Map<String, LifelineProgress>? lifelineProgress,
    Map<String, String>? lifelineNotes,
    List<String>? favoriteResets,
    List<String>? readDrops,
    TriageCard? triage,
    Map<ScriptToken, String>? fillValues,
  }) => PersonalState(
    includeKids: includeKids ?? this.includeKids,
    savedLifelines: savedLifelines ?? this.savedLifelines,
    lifelineProgress: lifelineProgress ?? this.lifelineProgress,
    lifelineNotes: lifelineNotes ?? this.lifelineNotes,
    favoriteResets: favoriteResets ?? this.favoriteResets,
    readDrops: readDrops ?? this.readDrops,
    triage: triage ?? this.triage,
    fillValues: fillValues ?? this.fillValues,
  );

  /// Writes the storage form.
  Map<String, Object?> toJson() => {
    'include_kids': includeKids,
    'saved_lifelines': savedLifelines,
    'lifeline_progress': {
      for (final id in savedLifelines)
        id: (lifelineProgress[id] ?? LifelineProgress.toCheck).wire,
    },
    'lifeline_notes': {
      for (final id in savedLifelines)
        if (lifelineNotes[id] case final String note
            when note.trim().isNotEmpty)
          id: note,
    },
    'favorite_resets': favoriteResets,
    'read_drops': readDrops,
    'triage': triage.toJson(),
    'fill_values': {
      for (final token in ScriptToken.values) token.wire: ?fillValues[token],
    },
  };

  @override
  bool operator ==(Object other) =>
      other is PersonalState &&
      other.includeKids == includeKids &&
      _same(other.savedLifelines, savedLifelines) &&
      savedLifelines.every(
        (id) =>
            (other.lifelineProgress[id] ?? LifelineProgress.toCheck) ==
            (lifelineProgress[id] ?? LifelineProgress.toCheck),
      ) &&
      savedLifelines.every(
        (id) => other.lifelineNotes[id] == lifelineNotes[id],
      ) &&
      _same(other.favoriteResets, favoriteResets) &&
      _same(other.readDrops, readDrops) &&
      other.triage == triage &&
      ScriptToken.values.every((t) => other.fillValues[t] == fillValues[t]);

  @override
  int get hashCode => Object.hash(
    includeKids,
    Object.hashAll(savedLifelines),
    Object.hashAll([
      for (final id in savedLifelines)
        lifelineProgress[id] ?? LifelineProgress.toCheck,
    ]),
    Object.hashAll([for (final id in savedLifelines) lifelineNotes[id]]),
    Object.hashAll(favoriteResets),
    Object.hashAll(readDrops),
    triage,
  );

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// A recently unsaved program, kept in memory so one tap can bring it back
/// at its previous position with its local progress and note intact.
final class RemovedLifeline {
  /// Creates a snapshot of an unsaved program.
  const RemovedLifeline({
    required this.id,
    required this.progress,
    required this.index,
    this.note,
  });

  /// Program identifier.
  final String id;

  /// Local progress before unsaving.
  final LifelineProgress progress;

  /// Position in [PersonalState.savedLifelines] before unsaving.
  final int index;

  /// Private note before unsaving, if any.
  final String? note;

  /// Writes the snapshot for the shared test vectors.
  Map<String, Object?> toJson() => {
    'id': id,
    'progress': progress.wire,
    'index': index,
    'note': note,
  };

  @override
  bool operator ==(Object other) =>
      other is RemovedLifeline &&
      id == other.id &&
      progress == other.progress &&
      index == other.index &&
      note == other.note;

  @override
  int get hashCode => Object.hash(id, progress, index, note);
}

/// The whole app in one value.
final class AppState {
  /// Creates a state. The default is a first launch.
  const AppState({
    this.tab = AppTab.lifelines,
    this.category,
    this.searchQuery = '',
    this.openOnly = false,
    this.maxApplyTime = ApplyTimeFilter.any,
    this.savedStatusFilter,
    this.resetOrder = ResetOrder.all,
    this.personal = const PersonalState(),
    this.comfort = const ComfortSettings(),
    this.clearedTriage,
    this.removedLifeline,
    this.retiredNotice = 0,
  });

  /// Tab on screen.
  final AppTab tab;

  /// Category filter, or null for all.
  final LifelineCategory? category;

  /// Transient keyword query for the Field Guide. Never persisted.
  final String searchQuery;

  /// Whether the Field Guide shows only open programs. Never persisted.
  final bool openOnly;

  /// Quick apply-time filter for the Field Guide. Never persisted.
  final ApplyTimeFilter maxApplyTime;

  /// Transient progress filter for the saved list, or null for all. Never persisted.
  final LifelineProgress? savedStatusFilter;

  /// How resets are ordered or filtered.
  final ResetOrder resetOrder;

  /// Saved and typed things.
  final PersonalState personal;

  /// How the app looks and feels.
  final ComfortSettings comfort;

  /// Yesterday's card, kept in memory so one tap can bring it back.
  final TriageCard? clearedTriage;

  /// Most recently unsaved program, kept in memory so one tap can bring it back.
  final RemovedLifeline? removedLifeline;

  /// Saved things that were retired and not yet mentioned.
  final int retiredNotice;

  /// Returns a copy with some values replaced.
  AppState copyWith({
    AppTab? tab,
    String? searchQuery,
    bool? openOnly,
    ApplyTimeFilter? maxApplyTime,
    ResetOrder? resetOrder,
    PersonalState? personal,
    ComfortSettings? comfort,
    int? retiredNotice,
  }) => AppState(
    tab: tab ?? this.tab,
    category: category,
    searchQuery: searchQuery ?? this.searchQuery,
    openOnly: openOnly ?? this.openOnly,
    maxApplyTime: maxApplyTime ?? this.maxApplyTime,
    savedStatusFilter: savedStatusFilter,
    resetOrder: resetOrder ?? this.resetOrder,
    personal: personal ?? this.personal,
    comfort: comfort ?? this.comfort,
    clearedTriage: clearedTriage,
    removedLifeline: removedLifeline,
    retiredNotice: retiredNotice ?? this.retiredNotice,
  );

  /// Returns a copy with another filter, or null for all.
  AppState withCategory(LifelineCategory? category) => AppState(
    tab: tab,
    category: category,
    searchQuery: searchQuery,
    openOnly: openOnly,
    maxApplyTime: maxApplyTime,
    savedStatusFilter: savedStatusFilter,
    resetOrder: resetOrder,
    personal: personal,
    comfort: comfort,
    clearedTriage: clearedTriage,
    removedLifeline: removedLifeline,
    retiredNotice: retiredNotice,
  );

  /// Returns a copy with another saved-list status filter, or null for all.
  AppState withSavedStatusFilter(LifelineProgress? savedStatusFilter) =>
      AppState(
        tab: tab,
        category: category,
        searchQuery: searchQuery,
        openOnly: openOnly,
        maxApplyTime: maxApplyTime,
        savedStatusFilter: savedStatusFilter,
        resetOrder: resetOrder,
        personal: personal,
        comfort: comfort,
        clearedTriage: clearedTriage,
        removedLifeline: removedLifeline,
        retiredNotice: retiredNotice,
      );

  /// Returns a copy with another card and undo copy.
  AppState withTriage(TriageCard triage, {TriageCard? cleared}) => AppState(
    tab: tab,
    category: category,
    searchQuery: searchQuery,
    openOnly: openOnly,
    maxApplyTime: maxApplyTime,
    savedStatusFilter: savedStatusFilter,
    resetOrder: resetOrder,
    personal: personal.copyWith(triage: triage),
    comfort: comfort,
    clearedTriage: cleared,
    removedLifeline: removedLifeline,
    retiredNotice: retiredNotice,
  );

  /// Returns a copy with another unsave undo snapshot, or null to clear it.
  AppState withRemovedLifeline(RemovedLifeline? removedLifeline) => AppState(
    tab: tab,
    category: category,
    searchQuery: searchQuery,
    openOnly: openOnly,
    maxApplyTime: maxApplyTime,
    savedStatusFilter: savedStatusFilter,
    resetOrder: resetOrder,
    personal: personal,
    comfort: comfort,
    clearedTriage: clearedTriage,
    removedLifeline: removedLifeline,
    retiredNotice: retiredNotice,
  );

  /// Writes everything, for the shared test vectors.
  Map<String, Object?> toJson() => {
    'tab': tab.wire,
    'category': category?.wire,
    'search_query': searchQuery,
    'open_only': openOnly,
    'max_apply_time': maxApplyTime.wire,
    'saved_status_filter': savedStatusFilter?.wire,
    'reset_order': resetOrder.wire,
    'personal': personal.toJson(),
    'comfort': comfort.toJson(),
    'cleared_triage': clearedTriage?.toJson(),
    'removed_lifeline': removedLifeline?.toJson(),
    'retired_notice': retiredNotice,
  };
}

Map<String, Object?> _map(Object? json) =>
    json is Map<String, Object?> ? json : const {};

T? _byWire<T>(List<T> values, String Function(T) wire, Object? raw) {
  for (final value in values) {
    if (wire(value) == raw) return value;
  }
  return null;
}

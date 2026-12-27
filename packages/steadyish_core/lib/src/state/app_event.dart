import '../design/design_tokens.dart';
import '../enums/wire_enums.dart';
import '../json/json_reader.dart';
import 'app_state.dart';
import 'script_fill.dart';

/// Something the reader did, or a new edition arriving.
sealed class AppEvent {
  /// Creates an event.
  const AppEvent();

  /// Reads an event from a shared test vector.
  factory AppEvent.fromJson(Object? json) {
    final r = JsonReader(json, r'$event');
    final type = r.string('type', maxLength: 40);
    final read = _readers[type];
    if (read == null) throw r.error('type', 'unknown event "$type"');
    return read(r);
  }

  static final Map<String, AppEvent Function(JsonReader)> _readers = {
    'select_tab': (r) =>
        SelectTab(_one(r, 'tab', AppTab.values, (v) => v.wire)),
    'select_category': (r) => SelectCategory(
      _maybe(r, 'category', LifelineCategory.values, (v) => v.wire),
    ),
    'set_search_query': (r) => SetSearchQuery(_text(r)),
    'set_open_only': (r) => SetOpenOnly(openOnly: r.boolean('open_only')),
    'set_max_apply_time': (r) => SetMaxApplyTime(
      _one(r, 'max_apply_time', ApplyTimeFilter.values, (v) => v.wire),
    ),
    'clear_field_guide_filters': (_) => const ClearFieldGuideFilters(),
    'select_reset_order': (r) =>
        SelectResetOrder(_one(r, 'order', ResetOrder.values, (v) => v.wire)),
    'set_include_kids': (r) => SetIncludeKids(include: r.boolean('include')),
    'toggle_saved_lifeline': (r) => ToggleSavedLifeline(r.slug('id')),
    'undo_unsave_lifeline': (_) => const UndoUnsaveLifeline(),
    'dismiss_removed_lifeline': (_) => const DismissRemovedLifeline(),
    'set_lifeline_progress': (r) => SetLifelineProgress(
      r.slug('id'),
      _one(r, 'progress', LifelineProgress.values, (v) => v.wire),
    ),
    'set_lifeline_note': (r) => SetLifelineNote(r.slug('id'), _text(r)),
    'select_saved_status_filter': (r) => SelectSavedStatusFilter(
      _maybe(r, 'progress', LifelineProgress.values, (v) => v.wire),
    ),
    'toggle_favorite_reset': (r) => ToggleFavoriteReset(r.slug('id')),
    'toggle_drop_read': (r) => ToggleDropRead(r.slug('id')),
    'edit_urgent': (r) => EditUrgent(_slot(r), _text(r)),
    'toggle_urgent': (r) => ToggleUrgent(_slot(r)),
    'edit_delegate': (r) => EditDelegate(_text(r)),
    'toggle_delegate': (_) => const ToggleDelegate(),
    'edit_leave_undone': (r) => EditLeaveUndone(_text(r)),
    'reset_for_tomorrow': (_) => const ResetForTomorrow(),
    'undo_reset': (_) => const UndoReset(),
    'set_fill_value': (r) => SetFillValue(
      _one(r, 'token', ScriptToken.values, (v) => v.wire),
      _text(r),
    ),
    'clear_fill_values': (_) => const ClearFillValues(),
    'set_palette': (r) =>
        SetPalette(_maybe(r, 'palette', PaletteId.values, (v) => v.wire)),
    'set_scale': (r) => SetScale(r.integer('scale_milli', min: 0, max: 100000)),
    'set_thumb_side': (r) =>
        SetThumbSide(_one(r, 'side', ThumbSide.values, (v) => v.wire)),
    'set_haptics_enabled': (r) =>
        SetHapticsEnabled(enabled: r.boolean('enabled')),
    'apply_edition': (r) => ApplyEdition(
      dropIds: r.strings('drop_ids'),
      retiredIds: r.strings('retired_ids'),
    ),
    'dismiss_retired_notice': (_) => const DismissRetiredNotice(),
  };

  static int _slot(JsonReader r) => r.integer('slot', min: -100, max: 100);

  static String _text(JsonReader r) => r.rawString('text');

  static T _one<T>(
    JsonReader r,
    String key,
    List<T> values,
    String Function(T) wire,
  ) {
    final raw = r.string(key, maxLength: 64);
    for (final value in values) {
      if (wire(value) == raw) return value;
    }
    throw r.error(key, 'unknown value "$raw"');
  }

  static T? _maybe<T>(
    JsonReader r,
    String key,
    List<T> values,
    String Function(T) wire,
  ) => r.isNull(key) ? null : _one<T>(r, key, values, wire);

  /// Every event name.
  static Set<String> get types => _readers.keys.toSet();

  /// Name of this event.
  String get type;

  /// Details, without the name.
  Map<String, Object?> get _details => const {};

  /// Writes the event for a shared test vector.
  Map<String, Object?> toJson() => {'type': type, ..._details};
}

/// Opens a tab.
final class SelectTab extends AppEvent {
  /// Creates the event.
  const SelectTab(this.tab);

  /// Tab to open.
  final AppTab tab;

  @override
  String get type => 'select_tab';

  @override
  Map<String, Object?> get _details => {'tab': tab.wire};
}

/// Filters the field guide.
final class SelectCategory extends AppEvent {
  /// Creates the event.
  const SelectCategory(this.category);

  /// Category to show, or null for all.
  final LifelineCategory? category;

  @override
  String get type => 'select_category';

  @override
  Map<String, Object?> get _details => {'category': category?.wire};
}

/// Updates the transient keyword search query for the field guide.
final class SetSearchQuery extends AppEvent {
  /// Creates the event.
  const SetSearchQuery(this.query);

  /// Keyword query text.
  final String query;

  @override
  String get type => 'set_search_query';

  @override
  Map<String, Object?> get _details => {'text': query};
}

/// Toggles the open-only status filter for the field guide.
final class SetOpenOnly extends AppEvent {
  /// Creates the event.
  const SetOpenOnly({required this.openOnly});

  /// Whether to restrict to open programs.
  final bool openOnly;

  @override
  String get type => 'set_open_only';

  @override
  Map<String, Object?> get _details => {'open_only': openOnly};
}

/// Sets the apply-time ceiling for the field guide.
final class SetMaxApplyTime extends AppEvent {
  /// Creates the event.
  const SetMaxApplyTime(this.maxApplyTime);

  /// Chosen apply-time limit.
  final ApplyTimeFilter maxApplyTime;

  @override
  String get type => 'set_max_apply_time';

  @override
  Map<String, Object?> get _details => {'max_apply_time': maxApplyTime.wire};
}

/// Resets query, status, apply-time, and category filters in the field guide.
final class ClearFieldGuideFilters extends AppEvent {
  /// Creates the event.
  const ClearFieldGuideFilters();

  @override
  String get type => 'clear_field_guide_filters';
}

/// Orders or filters the reset grid.
final class SelectResetOrder extends AppEvent {
  /// Creates the event.
  const SelectResetOrder(this.order);

  /// Order to show.
  final ResetOrder order;

  @override
  String get type => 'select_reset_order';

  @override
  Map<String, Object?> get _details => {'order': order.wire};
}

/// Shows or hides programs for children.
final class SetIncludeKids extends AppEvent {
  /// Creates the event.
  const SetIncludeKids({required this.include});

  /// Whether to show them.
  final bool include;

  @override
  String get type => 'set_include_kids';

  @override
  Map<String, Object?> get _details => {'include': include};
}

/// Saves a program, or lets it go.
final class ToggleSavedLifeline extends AppEvent {
  /// Creates the event.
  const ToggleSavedLifeline(this.id);

  /// Program.
  final String id;

  @override
  String get type => 'toggle_saved_lifeline';

  @override
  Map<String, Object?> get _details => {'id': id};
}

/// Restores the most recently unsaved program with its prior progress and order.
final class UndoUnsaveLifeline extends AppEvent {
  /// Creates the event.
  const UndoUnsaveLifeline();

  @override
  String get type => 'undo_unsave_lifeline';
}

/// Clears the transient unsave undo snapshot.
final class DismissRemovedLifeline extends AppEvent {
  /// Creates the event.
  const DismissRemovedLifeline();

  @override
  String get type => 'dismiss_removed_lifeline';
}

/// Updates the local status of a saved program.
final class SetLifelineProgress extends AppEvent {
  /// Creates the event.
  const SetLifelineProgress(this.id, this.progress);

  /// Saved program.
  final String id;

  /// Chosen local status.
  final LifelineProgress progress;

  @override
  String get type => 'set_lifeline_progress';

  @override
  Map<String, Object?> get _details => {'id': id, 'progress': progress.wire};
}

/// Updates the private single-line note on a saved program.
final class SetLifelineNote extends AppEvent {
  /// Creates the event.
  const SetLifelineNote(this.id, this.text);

  /// Saved program.
  final String id;

  /// Note text.
  final String text;

  @override
  String get type => 'set_lifeline_note';

  @override
  Map<String, Object?> get _details => {'id': id, 'text': text};
}

/// Filters the saved list by local progress status.
final class SelectSavedStatusFilter extends AppEvent {
  /// Creates the event.
  const SelectSavedStatusFilter(this.progress);

  /// Status to show, or null for all saved programs.
  final LifelineProgress? progress;

  @override
  String get type => 'select_saved_status_filter';

  @override
  Map<String, Object?> get _details => {'progress': progress?.wire};
}

/// Keeps a reset at the top, or puts it back.
final class ToggleFavoriteReset extends AppEvent {
  /// Creates the event.
  const ToggleFavoriteReset(this.id);

  /// Reset.
  final String id;

  @override
  String get type => 'toggle_favorite_reset';

  @override
  Map<String, Object?> get _details => {'id': id};
}

/// Marks a Weekly Drop card read, or unread.
final class ToggleDropRead extends AppEvent {
  /// Creates the event.
  const ToggleDropRead(this.id);

  /// Card.
  final String id;

  @override
  String get type => 'toggle_drop_read';

  @override
  Map<String, Object?> get _details => {'id': id};
}

/// Rewrites one of the two urgent lines.
final class EditUrgent extends AppEvent {
  /// Creates the event.
  const EditUrgent(this.slot, this.text);

  /// 0 or 1. Anything else is ignored.
  final int slot;

  /// New text.
  final String text;

  @override
  String get type => 'edit_urgent';

  @override
  Map<String, Object?> get _details => {'slot': slot, 'text': text};
}

/// Checks an urgent line off, or back on.
final class ToggleUrgent extends AppEvent {
  /// Creates the event.
  const ToggleUrgent(this.slot);

  /// 0 or 1. Anything else is ignored.
  final int slot;

  @override
  String get type => 'toggle_urgent';

  @override
  Map<String, Object?> get _details => {'slot': slot};
}

/// Rewrites the line for someone else.
final class EditDelegate extends AppEvent {
  /// Creates the event.
  const EditDelegate(this.text);

  /// New text.
  final String text;

  @override
  String get type => 'edit_delegate';

  @override
  Map<String, Object?> get _details => {'text': text};
}

/// Checks the handed-off line, or unchecks it.
final class ToggleDelegate extends AppEvent {
  /// Creates the event.
  const ToggleDelegate();

  @override
  String get type => 'toggle_delegate';
}

/// Rewrites the line to leave undone.
final class EditLeaveUndone extends AppEvent {
  /// Creates the event.
  const EditLeaveUndone(this.text);

  /// New text.
  final String text;

  @override
  String get type => 'edit_leave_undone';

  @override
  Map<String, Object?> get _details => {'text': text};
}

/// Clears today's card.
final class ResetForTomorrow extends AppEvent {
  /// Creates the event.
  const ResetForTomorrow();

  @override
  String get type => 'reset_for_tomorrow';
}

/// Brings the cleared card back.
final class UndoReset extends AppEvent {
  /// Creates the event.
  const UndoReset();

  @override
  String get type => 'undo_reset';
}

/// Fills a blank in the boundary texts.
final class SetFillValue extends AppEvent {
  /// Creates the event.
  const SetFillValue(this.token, this.text);

  /// Which blank.
  final ScriptToken token;

  /// What the reader typed.
  final String text;

  @override
  String get type => 'set_fill_value';

  @override
  Map<String, Object?> get _details => {'token': token.wire, 'text': text};
}

/// Empties every blank in the boundary texts.
final class ClearFillValues extends AppEvent {
  /// Creates the event.
  const ClearFillValues();

  @override
  String get type => 'clear_fill_values';
}

/// Picks a palette.
final class SetPalette extends AppEvent {
  /// Creates the event.
  const SetPalette(this.palette);

  /// Palette, or null to match the device.
  final PaletteId? palette;

  @override
  String get type => 'set_palette';

  @override
  Map<String, Object?> get _details => {'palette': palette?.wire};
}

/// Picks a text size.
final class SetScale extends AppEvent {
  /// Creates the event.
  const SetScale(this.scaleMilli);

  /// One of [ComfortSettings.scales]. Anything else is ignored.
  final int scaleMilli;

  @override
  String get type => 'set_scale';

  @override
  Map<String, Object?> get _details => {'scale_milli': scaleMilli};
}

/// Moves one-handed controls to the other side.
final class SetThumbSide extends AppEvent {
  /// Creates the event.
  const SetThumbSide(this.side);

  /// Side to use.
  final ThumbSide side;

  @override
  String get type => 'set_thumb_side';

  @override
  Map<String, Object?> get _details => {'side': side.wire};
}

/// Turns Pocket Stone haptics on or off.
final class SetHapticsEnabled extends AppEvent {
  /// Creates the event.
  const SetHapticsEnabled({required this.enabled});

  /// Whether haptics are enabled.
  final bool enabled;

  @override
  String get type => 'set_haptics_enabled';

  @override
  Map<String, Object?> get _details => {'enabled': enabled};
}

/// A new checked edition is on the device.
final class ApplyEdition extends AppEvent {
  /// Creates the event.
  const ApplyEdition({required this.dropIds, required this.retiredIds});

  /// This week's cards.
  final List<String> dropIds;

  /// Everything that has been retired.
  final List<String> retiredIds;

  @override
  String get type => 'apply_edition';

  @override
  Map<String, Object?> get _details => {
    'drop_ids': dropIds,
    'retired_ids': retiredIds,
  };
}

/// The reader saw the note about retired programs.
final class DismissRetiredNotice extends AppEvent {
  /// Creates the event.
  const DismissRetiredNotice();

  @override
  String get type => 'dismiss_retired_notice';
}

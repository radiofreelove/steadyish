import 'dart:async' show unawaited;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'controls.dart';
import 'frame.dart';
import 'generated/design_tokens.g.dart';
import 'lettering.dart';
import 'look.dart';
import 'surfaces.dart';
import 'twin_model.dart';

/// Tab 1: this week's cards, which end, and the field guide, which stays.
final class LifelinesTab extends StatelessWidget {
  /// Creates the tab.
  const LifelinesTab(this.model, {super.key});

  /// State of the app.
  final TwinModel model;

  @override
  Widget build(BuildContext context) => ZonePage(
    name: 'lifelines',
    zone: Look.of(context).colors.lifelines,
    children: (context, _) => [
      PageOpening(title: AppCopy.tabLifelines, lead: UiText.lifelinesLead.text),
      if (model.state.retiredNotice > 0) ...[
        const SizedBox(height: Space.loose),
        _Notice(model),
      ],
      if (model.edition.weeklyDrop.isNotEmpty) ...[
        const SizedBox(height: Space.section),
        WeeklyDeck(model),
      ],
      const SizedBox(height: Space.section),
      _FieldGuide(model),
    ],
  );
}

/// Says that something the reader saved is gone.
final class _Notice extends StatelessWidget {
  const _Notice(this.model);

  final TwinModel model;

  @override
  Widget build(BuildContext context) {
    final gone = model.state.retiredNotice;
    return Board(
      child: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.snug,
          children: [
            Words(
              gone == 1
                  ? UiText.retiredOne.text
                  : UiText.retiredMany.fill([gone]),
              style: TypeStyles.strong,
            ),
            KeyRow(
              main: ActionKey(
                UiText.gotIt.text,
                onTap: () => model.send(const DismissRetiredNotice()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- the weekly deck

/// At most four cards a week. Each has an index tab, a finished one gets a
/// check mark, and after the last one there is nothing left to scroll.
final class WeeklyDeck extends StatefulWidget {
  /// Creates the deck.
  const WeeklyDeck(this.model, {super.key});

  /// State of the app.
  final TwinModel model;

  @override
  State<WeeklyDeck> createState() => _WeeklyDeckState();
}

final class _WeeklyDeckState extends State<WeeklyDeck> {
  late int _open = _nextUnread(0);
  var _showsRead = false;

  List<WeeklyDropItem> get _cards => widget.model.edition.weeklyDrop;

  bool _isRead(WeeklyDropItem card) =>
      widget.model.state.personal.readDrops.contains(card.id);

  /// The first unread card from [start] on, then from the beginning.
  int _nextUnread(int start) {
    for (var i = 0; i < _cards.length; i++) {
      final at = (start + i) % _cards.length;
      if (!_isRead(_cards[at])) return at;
    }
    return 0;
  }

  void _finish(WeeklyDropItem card) {
    widget.model.send(ToggleDropRead(card.id));
    setState(() => _open = _nextUnread(_open));
  }

  @override
  Widget build(BuildContext context) {
    final isOver = widget.model.isCaughtUp && !_showsRead;
    return Section(
      title: UiText.weeklyDrop.text,
      children: [
        if (isOver)
          Lean(
            -1.4,
            child: Board(
              child: Builder(
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Space.base,
                  children: [
                    const Reading(
                      child: Words(
                        AppCopy.weeklyDropEnd,
                        style: TypeStyles.card,
                      ),
                    ),
                    KeyRow(
                      main: ActionKey(
                        UiText.showDropAgain.text,
                        onTap: () => setState(() => _showsRead = true),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          // The open tab is drawn over the edge of the card it belongs to.
          Column(
            verticalDirection: VerticalDirection.up,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DropCard(
                card: _cards[_open],
                onDone: _isRead(_cards[_open])
                    ? null
                    : () => _finish(_cards[_open]),
                onSource: widget.model.opened.add,
              ),
              Padding(
                padding: const EdgeInsets.only(left: Radii.slab),
                child: Row(
                  spacing: 6,
                  children: [
                    for (final (index, card) in _cards.indexed)
                      _IndexTab(
                        number: index + 1,
                        count: _cards.length,
                        isOpen: index == _open,
                        isDone: _isRead(card),
                        onTap: () => setState(() => _open = index),
                      ),
                  ],
                ),
              ),
            ],
          ),
        const Reading(
          child: Words(
            AppCopy.verificationFooter,
            style: TypeStyles.note,
            ink: Ink.soft,
          ),
        ),
      ],
    );
  }
}

/// The tab of a card, with its number.
final class _IndexTab extends StatelessWidget {
  const _IndexTab({
    required this.number,
    required this.count,
    required this.isOpen,
    required this.isDone,
    required this.onTap,
  });

  final int number;
  final int count;
  final bool isOpen;
  final bool isDone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    final role = isOpen ? SurfaceRole.block : SurfaceRole.well;
    final color = isOpen ? ground.zone.block.accent : ground.zone.well.text;
    final size = look.grown(22, 34);
    return Tap(
      label: UiText.cardOf.fill([number, count]),
      value: isDone ? UiText.cardDone.text : null,
      isSelected: isOpen,
      onTap: onTap,
      builder: (context, _) => Container(
        width: 58,
        height: Sizes.utility,
        // One point lower than the edge of the card, so the open tab and its
        // card are one piece.
        transform: Matrix4.translationValues(0, isOpen ? 1.5 : 0, 0),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ground.zone.surface(role).fill,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
        ),
        child: isDone
            ? GlyphIcon(Glyph.check, size: size + 4, color: color)
            : Room(
                size,
                child: FittedLine('$number', size: size, color: color),
              ),
      ),
    );
  }
}

final class _DropCard extends StatelessWidget {
  const _DropCard({
    required this.card,
    required this.onDone,
    required this.onSource,
  });

  final WeeklyDropItem card;
  final VoidCallback? onDone;
  final ValueChanged<String> onSource;

  @override
  Widget build(BuildContext context) => Board(
    role: SurfaceRole.block,
    child: Builder(
      builder: (context) {
        final room = Ground.of(context).room;
        final isWide = room >= 640 && !Look.of(context).stacks;
        if (!isWide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.base,
            children: [..._news(), ..._details(), _keys()],
          );
        }
        final half = (room - Space.section) / 2;
        Widget column(List<Widget> children) => SizedBox(
          width: half,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.base,
            children: children,
          ),
        );
        return Room(
          half,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.section,
            children: [
              column([..._news(), _keys()]),
              column(_details()),
            ],
          ),
        );
      },
    ),
  );

  List<Widget> _news() => [
    Words(
      '${card.kind.label}\n${card.badge}',
      style: TypeStyles.stamp,
      ink: Ink.soft,
    ),
    Words(card.headline, style: TypeStyles.card, isHeading: true),
    Words(card.whyThisHelpsAt40),
  ];

  List<Widget> _details() => [
    for (final takeaway in card.keyTakeaways)
      Labeled(label: takeaway.label, text: takeaway.text, ink: Ink.accent),
    Labeled(
      label: UiText.skepticNote.text,
      text: card.skepticNote,
      ink: Ink.accent,
    ),
    Words(
      '${card.primarySource.publisher}, '
      '${formatUtcLongDate(parseWireDate(card.primarySource.publishedOn))}',
      style: TypeStyles.stamp,
      ink: Ink.soft,
    ),
  ];

  Widget _keys() {
    final source = ActionKey(
      UiText.readSource.text,
      label: '${UiText.readSource.text}, ${card.headline}',
      isLink: true,
      onTap: () => onSource(card.primarySource.url),
    );
    final onDone = this.onDone;
    return onDone == null
        ? KeyRow(main: source)
        : KeyRow(
            main: ActionKey(
              UiText.markRead.text,
              glyph: Glyph.check,
              isMain: true,
              onTap: onDone,
            ),
            other: source,
          );
  }
}

// ----------------------------------------------------------- the field guide

final class _FieldGuide extends StatelessWidget {
  const _FieldGuide(this.model);

  final TwinModel model;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final state = model.state;
    final room = Ground.of(context).room;
    final saved = ActionKey(
      UiText.openSaved.fill([state.personal.savedLifelines.length]),
      glyph: Glyph.bookmark,
      onTap: () => model.show(TwinSheet.saved),
    );
    final savedWidth = saved.width(context);
    final title = Words(
      UiText.fieldGuide.text,
      style: TypeStyles.section,
      isHeading: true,
    );
    final programs = AppView.lifelines(model.edition, state);
    final openCount = AppView.openLifelineCount(model.edition, state);
    final scopedCount = AppView.scopedLifelineCount(model.edition, state);
    final activeFilters = AppView.activeFilterCount(state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.base,
      children: [
        if (look.stacks) ...[
          title,
          saved,
        ] else
          Row(
            spacing: Space.tight,
            children: look.towardThumb([
              Expanded(
                child: Room(room - savedWidth - Space.tight, child: title),
              ),
              SizedBox(width: savedWidth, child: saved),
            ]),
          ),
        _SearchBar(
          query: state.searchQuery,
          onChange: (value) => model.send(SetSearchQuery(value)),
          onClear: () => model.send(const SetSearchQuery('')),
        ),
        _applyTimeFilter(state),
        ChoiceBar<LifelineCategory?>(
          name: UiText.category.text,
          choices: [null, ...AppView.categories(state)],
          selection: state.category,
          title: (c) => UiText.categoryCount.fill([
            c?.label ?? UiText.allCategories.text,
            AppView.lifelineCount(model.edition, state, c),
          ]),
          onSelect: (c) => model.send(SelectCategory(c)),
        ),
        Board(
          child: Builder(
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.snug,
              children: [
                Fold(
                  title: UiText.statusLegend.text,
                  child: const _StatusLegend(),
                ),
                LatchRow(
                  label: AppCopy.kidsToggleLabel,
                  isOn: state.personal.includeKids,
                  onChange: () => model.send(
                    SetIncludeKids(include: !state.personal.includeKids),
                  ),
                ),
                if (openCount > 0)
                  LatchRow(
                    label: UiText.openOnlyCount.fill([openCount]),
                    isOn: state.openOnly,
                    onChange: () =>
                        model.send(SetOpenOnly(openOnly: !state.openOnly)),
                  )
                else
                  Words(
                    UiText.noConfirmedOpen.text,
                    style: TypeStyles.note,
                    ink: Ink.soft,
                  ),
              ],
            ),
          ),
        ),
        if (model.removedProgram case final removed?)
          RemovedProgramBanner(model: model, program: removed),
        if (programs.isEmpty)
          Board(
            child: Builder(
              builder: (context) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.base,
                children: [
                  Words(
                    UiText.noMatchingPrograms.text,
                    style: TypeStyles.strong,
                  ),
                  KeyRow(
                    main: ActionKey(
                      UiText.clearFilters.text,
                      isMain: true,
                      onTap: () => model.send(const ClearFieldGuideFilters()),
                    ),
                  ),
                ],
              ),
            ),
          )
        else ...[
          if (activeFilters > 0)
            _activeFilterBar(
              context,
              shown: programs.length,
              total: scopedCount,
              activeFilters: activeFilters,
            ),
          ProgramGrid(model: model, programs: programs),
        ],
      ],
    );
  }

  Widget _applyTimeFilter(AppState state) {
    String applyLabel(ApplyTimeFilter f) => switch (f) {
      ApplyTimeFilter.any => UiText.anyApplyTime.text,
      ApplyTimeFilter.tenMinutes => UiText.applyTenMin.text,
      ApplyTimeFilter.twentyMinutes => UiText.applyTwentyMin.text,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.tight,
      children: [
        Words(UiText.applyTime.text, style: TypeStyles.label, ink: Ink.soft),
        ChoiceBar<ApplyTimeFilter>(
          name: UiText.applyTime.text,
          choices: ApplyTimeFilter.values,
          selection: state.maxApplyTime,
          title: applyLabel,
          onSelect: (f) => model.send(SetMaxApplyTime(f)),
        ),
      ],
    );
  }

  Widget _activeFilterBar(
    BuildContext context, {
    required int shown,
    required int total,
    required int activeFilters,
  }) {
    final look = Look.of(context);
    final room = Ground.of(context).room;
    final summary = activeFilters == 1
        ? UiText.activeFilterOne.fill([shown, total])
        : UiText.activeFilterMany.fill([shown, total, activeFilters]);
    final clearKey = ActionKey(
      UiText.clearFilters.text,
      onTap: () => model.send(const ClearFieldGuideFilters()),
    );
    final clearWidth = clearKey.width(context);
    if (look.stacks || clearWidth + Space.tight + 100 > room) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.tight,
        children: [
          Words(summary, style: TypeStyles.note),
          clearKey,
        ],
      );
    }
    return Row(
      spacing: Space.tight,
      children: look.towardThumb([
        Expanded(
          child: Room(
            room - clearWidth - Space.tight,
            child: Words(summary, style: TypeStyles.note),
          ),
        ),
        SizedBox(width: clearWidth, child: clearKey),
      ]),
    );
  }
}

final class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.query,
    required this.onChange,
    required this.onClear,
  });

  final String query;
  final ValueChanged<String> onChange;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final mark = look.grown(20, 36);
    return Patch(
      borderRadius: BorderRadius.circular(Radii.key),
      padding: const EdgeInsets.symmetric(horizontal: Space.snug),
      child: Builder(
        builder: (context) {
          final ground = Ground.of(context);
          final leading = look.stacks ? 0.0 : mark + Space.tight;
          final trailing = query.isEmpty ? 0.0 : Sizes.utility + Space.tight;
          return Row(
            spacing: Space.tight,
            children: [
              if (!look.stacks)
                GlyphIcon(Glyph.search, size: mark, color: ground.paint.soft),
              Expanded(
                child: Room(
                  ground.room - leading - trailing,
                  child: LineField(
                    label: UiText.searchPrograms.text,
                    hint: UiText.searchHint.text,
                    value: query,
                    onChange: onChange,
                  ),
                ),
              ),
              if (query.isNotEmpty)
                Tap(
                  label: UiText.clearSearch.text,
                  onTap: onClear,
                  builder: (context, _) => SizedBox(
                    width: Sizes.utility,
                    height: Sizes.utility,
                    child: Center(child: GlyphIcon(Glyph.close, size: mark)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

final class _StatusLegend extends StatelessWidget {
  const _StatusLegend();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.snug,
    children: [
      for (final status in LiveStatus.values)
        Semantics(
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.hair,
            children: [
              StatusPlate(status),
              Words(status.meaning, style: TypeStyles.note),
            ],
          ),
        ),
    ],
  );
}

/// Inline notice offering one-tap Undo for the most recently unsaved program.
final class RemovedProgramBanner extends StatelessWidget {
  /// Creates the notice.
  const RemovedProgramBanner({
    required this.model,
    required this.program,
    super.key,
  });

  /// State of the app.
  final TwinModel model;

  /// Program that was just unsaved.
  final Lifeline program;

  @override
  Widget build(BuildContext context) => Board(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.snug,
      children: [
        Words(
          UiText.removedProgram.fill([program.name]),
          style: TypeStyles.strong,
        ),
        KeyRow(
          main: ActionKey(
            UiText.undo.text,
            glyph: Glyph.restart,
            onTap: () => model.send(const UndoUnsaveLifeline()),
          ),
        ),
      ],
    ),
  );
}

/// Program cards in as many columns as fit.
final class ProgramGrid extends StatelessWidget {
  /// Creates a grid.
  const ProgramGrid({required this.model, required this.programs, super.key});

  /// State of the app.
  final TwinModel model;

  /// The programs, in order.
  final List<Lifeline> programs;

  @override
  Widget build(BuildContext context) => CardGrid(
    gap: Space.base,
    columns: LayoutRules.columns(
      widthPt: Ground.of(context).room.floor(),
      scaleMilli: Look.of(context).scaleMilli,
      cellPt: LayoutRules.cardCellPt,
      atLeast: 1,
      atMost: 3,
    ),
    children: [
      for (final program in programs)
        ProgramCard(
          key: ValueKey('program.${program.id}'),
          model: model,
          program: program,
        ),
    ],
  );
}

/// One program. Three things can be read from across the room: how long it
/// takes to apply, whether it is open, and the catch.
final class ProgramCard extends StatelessWidget {
  /// Creates a card.
  const ProgramCard({required this.model, required this.program, super.key});

  /// State of the app.
  final TwinModel model;

  /// The program.
  final Lifeline program;

  static const _sides = EdgeInsets.symmetric(horizontal: 14);

  @override
  Widget build(BuildContext context) {
    final isSaved = model.state.personal.savedLifelines.contains(program.id);
    return Board(
      padding: EdgeInsets.zero,
      child: Builder(
        builder: (context) {
          final room = Ground.of(context).room - _sides.horizontal;
          Widget padded(Widget child, {double top = 0, double bottom = 0}) =>
              Padding(
                padding: _sides.copyWith(top: top, bottom: bottom),
                child: Room(room, child: child),
              );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Head(program),
                  padded(
                    Words(program.tagline),
                    top: Space.snug,
                    bottom: Space.snug,
                  ),
                  Patch(
                    padding: _sides.copyWith(top: Space.snug, bottom: 14),
                    child: Labeled(
                      label: UiText.theCatch.text,
                      text: program.theCatch,
                      ink: Ink.accent,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  padded(_details(context), top: Space.hair),
                  if (isSaved) ...[
                    padded(
                      _ProgramStatusPicker(
                        programName: program.name,
                        selection:
                            model.state.personal.lifelineProgress[program.id] ??
                            LifelineProgress.toCheck,
                        onSelect: (progress) => model.send(
                          SetLifelineProgress(program.id, progress),
                        ),
                      ),
                      top: Space.snug,
                      bottom: Space.snug,
                    ),
                    padded(
                      _ProgramNoteField(
                        programName: program.name,
                        value:
                            model.state.personal.lifelineNotes[program.id] ??
                            '',
                        onChange: (text) =>
                            model.send(SetLifelineNote(program.id, text)),
                      ),
                      bottom: Space.snug,
                    ),
                  ],
                  padded(
                    _ProgramKeys(
                      program: program,
                      isSaved: isSaved,
                      onVisit: () => model.opened.add(program.url),
                      onToggleSave: () {
                        model.send(ToggleSavedLifeline(program.id));
                        if (isSaved) {
                          unawaited(
                            SemanticsService.sendAnnouncement(
                              View.of(context),
                              UiText.removedProgram.fill([program.name]),
                              Directionality.of(context),
                            ),
                          );
                        }
                      },
                      onShare: () => model.shared.add(_shareText(program)),
                    ),
                    top: Space.hair,
                    bottom: 14,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _details(BuildContext context) => Fold(
    title: UiText.programDetails.text,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.base,
      children: [
        Labeled(label: UiText.whatItIs.text, text: program.whatItActuallyIs),
        Labeled(
          label: UiText.whoQualifies.text,
          text: program.whoReallyQualifies,
        ),
        Words(
          '${program.statusNote}\n'
          '${UiText.lastChecked.fill([formatUtcLongDate(program.lastCheckedAt)])}',
          style: TypeStyles.note,
          ink: Ink.soft,
        ),
        KeyRow(
          main: ActionKey(
            UiText.reportProgram.text,
            label: '${UiText.reportProgram.text}, ${program.name}',
            isLink: true,
            onTap: () => model.opened.add(_reportMailto(program)),
          ),
        ),
      ],
    ),
  );
}

String _shareText(Lifeline program) =>
    '${program.name}\n${program.tagline}\n${program.url}';

String _reportMailto(Lifeline program) {
  final subject = '${UiText.reportProgram.text}: ${program.name}';
  final body =
      'Program: ${program.name}\n'
      'ID: ${program.id}\n'
      'Link: ${program.url}\n'
      'Current status: ${program.liveStatus.label} (${program.liveStatus.wire})\n'
      'Last checked: ${program.lastCheckedAt.toUtc().toIso8601String()}';
  return 'mailto:editorial@readsteadyish.com'
      '?subject=${Uri.encodeComponent(subject)}'
      '&body=${Uri.encodeComponent(body)}';
}

/// Private single-line application note on a saved program.
final class _ProgramNoteField extends StatelessWidget {
  const _ProgramNoteField({
    required this.programName,
    required this.value,
    required this.onChange,
  });

  final String programName;
  final String value;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.tight,
    children: [
      Words(UiText.lifelineNote.text, style: TypeStyles.label, ink: Ink.soft),
      Patch(
        borderRadius: BorderRadius.circular(Radii.key),
        padding: const EdgeInsets.symmetric(horizontal: Space.snug),
        child: LineField(
          label: '${UiText.lifelineNote.text}, $programName',
          hint: UiText.lifelineNoteHint.text,
          value: value,
          onChange: onChange,
        ),
      ),
      Words(UiText.staysHere.text, style: TypeStyles.note, ink: Ink.soft),
    ],
  );
}

/// Local application progress on a saved program. Switches to an expandable
/// list at large text sizes so nothing clips.
final class _ProgramStatusPicker extends StatelessWidget {
  const _ProgramStatusPicker({
    required this.programName,
    required this.selection,
    required this.onSelect,
  });

  final String programName;
  final LifelineProgress selection;
  final ValueChanged<LifelineProgress> onSelect;

  String _choiceLabel(LifelineProgress choice) =>
      '${UiText.lifelineStatus.text}, ${choice.label}, $programName';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.tight,
    children: [
      Words(UiText.lifelineStatus.text, style: TypeStyles.label, ink: Ink.soft),
      if (Look.of(context).stacks)
        ChoiceBar<LifelineProgress>(
          name: '${UiText.lifelineStatus.text}, $programName',
          choices: LifelineProgress.values,
          selection: selection,
          title: (choice) => choice.label,
          label: _choiceLabel,
          onSelect: onSelect,
        )
      else
        SwitchKeys<LifelineProgress>(
          choices: LifelineProgress.values,
          selection: selection,
          title: (choice) => choice.label,
          label: _choiceLabel,
          onSelect: onSelect,
        ),
    ],
  );
}

/// Primary visit action, plus Save/Saved and Share below it.
final class _ProgramKeys extends StatelessWidget {
  const _ProgramKeys({
    required this.program,
    required this.isSaved,
    required this.onVisit,
    required this.onToggleSave,
    required this.onShare,
  });

  final Lifeline program;
  final bool isSaved;
  final VoidCallback onVisit;
  final VoidCallback onToggleSave;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final room = Ground.of(context).room;
    final saveTitle = (isSaved ? UiText.saved : UiText.save).text;
    final visitKey = ActionKey(
      UiText.openSite.text,
      label: '${UiText.openSite.text}, ${program.name}',
      isMain: true,
      isLink: true,
      onTap: onVisit,
    );
    final saveKey = ActionKey(
      saveTitle,
      label: '$saveTitle, ${program.name}',
      glyph: isSaved ? Glyph.bookmarkFilled : Glyph.bookmark,
      isOn: isSaved,
      onTap: onToggleSave,
    );
    final shareKey = ActionKey(
      UiText.shareText.text,
      label: '${UiText.shareText.text}, ${program.name}',
      glyph: Glyph.share,
      onTap: onShare,
    );
    final half = (room - Space.tight) / 2;
    final sideBySide =
        !look.stacks &&
        saveKey.width(context) <= half &&
        shareKey.width(context) <= half;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.tight,
      children: [
        visitKey,
        if (sideBySide)
          Row(
            spacing: Space.tight,
            children: look.towardThumb([
              Expanded(child: Room(half, child: shareKey)),
              Expanded(child: Room(half, child: saveKey)),
            ]),
          )
        else ...[
          saveKey,
          shareKey,
        ],
      ],
    );
  }
}

/// Minutes on a dark plate, and beside it the name and the status. A screen
/// reader says the name first.
final class _Head extends StatelessWidget {
  const _Head(this.program);

  final Lifeline program;

  @override
  Widget build(BuildContext context) {
    final isStacked = Look.of(context).stacks;
    final room = Ground.of(context).room;
    final words = Room(
      isStacked ? room - 28 : room - Sizes.numeralPlate - 28,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, Space.snug),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: Space.tight,
          children: [
            Semantics(
              sortKey: const OrdinalSortKey(0),
              child: Words(
                program.name,
                style: TypeStyles.card,
                isHeading: true,
              ),
            ),
            Semantics(
              sortKey: const OrdinalSortKey(2),
              child: StatusPlate(program.liveStatus),
            ),
          ],
        ),
      ),
    );
    final time = Semantics(
      sortKey: const OrdinalSortKey(1),
      container: true,
      excludeSemantics: true,
      label: UiText.minutesToApply.fill([program.applyMinutes]),
      child: _TimePlate(minutes: program.applyMinutes, isBand: isStacked),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: isStacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [time, words],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: Sizes.numeralPlate, child: time),
                  Expanded(child: words),
                ],
              ),
            ),
    );
  }
}

/// How long applying takes, larger than anything else on the card.
final class _TimePlate extends StatelessWidget {
  const _TimePlate({required this.minutes, required this.isBand});

  final int minutes;

  /// With large text it runs along the top of the card.
  final bool isBand;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final unit = Words(
      UiText.minutesUnit.text,
      style: TypeStyles.status,
      ink: Ink.accent,
    );
    Widget number(double size, double room) => Room(
      room,
      child: FittedLine('$minutes', size: size, ink: Ink.accent),
    );
    return Patch(
      role: SurfaceRole.block,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.tight,
        vertical: Space.snug,
      ),
      child: isBand
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: Space.snug,
                children: [
                  number(look.grown(52, 110), 150),
                  Expanded(child: unit),
                ],
              ),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                number(76, Sizes.numeralPlate - 2 * Space.tight),
                unit,
              ],
            ),
    );
  }
}

/// A status in words, with its own mark, on its own color.
final class StatusPlate extends StatelessWidget {
  /// Creates a plate.
  const StatusPlate(this.status, {super.key});

  /// The status.
  final LiveStatus status;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final paint = look.colors.status.plate(status);
    final mark = look.grown(17, 44);
    const sides = 9.0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: sides, vertical: 6),
      decoration: BoxDecoration(
        color: paint.fill,
        borderRadius: BorderRadius.circular(Radii.plate),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          GlyphIcon(Glyph.of(status), size: mark, color: paint.text),
          Flexible(
            child: Room(
              Ground.of(context).room - 2 * sides - mark - 7,
              child: Words(
                status.label,
                style: TypeStyles.status,
                color: paint.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

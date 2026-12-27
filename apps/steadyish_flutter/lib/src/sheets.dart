import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'chrome.dart';
import 'controls.dart';
import 'frame.dart';
import 'generated/design_tokens.g.dart';
import 'lettering.dart';
import 'lifelines_tab.dart';
import 'look.dart';
import 'surfaces.dart';
import 'twin_model.dart';

/// The page behind an open sheet, the only thing in the app that is see-through.
const dimmed = Color(0x80000000);

/// The frame around each of the five sheets.
final class SheetFrame extends StatefulWidget {
  /// Creates an open sheet.
  const SheetFrame({required this.model, required this.sheet, super.key});

  /// State of the app.
  final TwinModel model;

  /// Which one.
  final TwinSheet sheet;

  @override
  State<SheetFrame> createState() => _SheetFrameState();
}

final class _SheetFrameState extends State<SheetFrame> {
  static const _shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
  };

  late final FocusScopeNode _scopeNode;
  FocusNode? _previousFocus;

  TwinModel get model => widget.model;
  TwinSheet get sheet => widget.sheet;

  @override
  void initState() {
    super.initState();
    _previousFocus = FocusManager.instance.primaryFocus;
    _scopeNode = FocusScopeNode(debugLabel: 'SheetFrame');
  }

  @override
  void dispose() {
    final previous = _previousFocus;
    _scopeNode.dispose();
    if (previous != null &&
        (previous.context?.mounted ?? false) &&
        previous.canRequestFocus) {
      previous.requestFocus();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final zone = look.colors.house;
    final isWide = MediaQuery.sizeOf(context).width >= LayoutRules.railFromPt;
    return Shortcuts(
      shortcuts: _shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              model.show(null);
              return null;
            },
          ),
        },
        child: FocusScope(
          node: _scopeNode,
          autofocus: true,
          child: ColoredBox(
            color: dimmed,
            child: Stack(
              children: [
                if (isWide)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onTap: () => model.show(null),
                    ),
                  ),
                SafeArea(
                  bottom: false,
                  child: Align(
                    alignment: isWide
                        ? Alignment.center
                        : Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: isWide
                          ? const BoxConstraints(maxWidth: 580, maxHeight: 700)
                          : const BoxConstraints.expand(),
                      child: MetaData(
                        behavior: HitTestBehavior.opaque,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(Radii.sheet),
                          child: Wall(
                            zone: zone,
                            child: Column(
                              children: [
                                _SheetBar(model: model, sheet: sheet),
                                Expanded(
                                  child: ZonePage(
                                    name: 'sheet.${sheet.name}',
                                    zone: zone,
                                    children: (context, height) => [
                                      PaintedTitle(
                                        _title,
                                        size: LayoutRules.sheetTitlePt(
                                          roomPt: Ground.of(context).room,
                                          heightPt: MediaQuery.sizeOf(context)
                                              .height,
                                          scaleMilli: look.scaleMilli,
                                        ),
                                      ),
                                      const SizedBox(height: Space.base),
                                      ..._content(context),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String get _title => switch (sheet) {
    TwinSheet.comfort => UiText.comfort.text,
    TwinSheet.about => UiText.about.text,
    TwinSheet.crisis => AppCopy.crisisLinkLabel,
    TwinSheet.saved => UiText.savedTitle.text,
    TwinSheet.glossary => UiText.glossaryTitle.text,
  };

  List<Widget> _content(BuildContext context) => switch (sheet) {
    TwinSheet.comfort => _spaced(Space.section, _comfort(context)),
    TwinSheet.about => _spaced(Space.loose, _about()),
    TwinSheet.crisis => _spaced(Space.loose, _crisis()),
    TwinSheet.saved => _spaced(Space.base, _saved()),
    TwinSheet.glossary => _spaced(Space.base, _glossary()),
  };

  static List<Widget> _spaced(double gap, List<Widget> children) => [
    for (final (index, child) in children.indexed) ...[
      if (index > 0) SizedBox(height: gap),
      child,
    ],
  ];

  ActionKey _link(String title, String address, {String? subject}) => ActionKey(
    title,
    label: subject == null ? title : '$title, $subject',
    isLink: true,
    onTap: () => model.opened.add(address),
  );

  // ---------------------------------------------------------------- comfort

  List<Widget> _comfort(BuildContext context) {
    final comfort = model.state.comfort;
    return [
      Section(
        title: UiText.light.text,
        children: [
          ChoiceKey(
            title: UiText.matchDevice.text,
            isChosen: comfort.palette == null,
            onTap: () => model.send(const SetPalette(null)),
          ),
          for (final palette in PaletteId.values)
            ChoiceKey(
              title: palette.label,
              isChosen: comfort.palette == palette,
              sample: _Swatch(palette),
              onTap: () => model.send(SetPalette(palette)),
            ),
        ],
      ),
      Section(
        title: UiText.textSize.text,
        children: [
          SwitchKeys(
            choices: ComfortSettings.scales,
            selection: comfort.scaleMilli,
            title: (scale) => [
              UiText.sizeStandard,
              UiText.sizeLarger,
              UiText.sizeLargest,
            ][ComfortSettings.scales.indexOf(scale)].text,
            onSelect: (scale) => model.send(SetScale(scale)),
          ),
        ],
      ),
      Section(
        title: UiText.thumbSide.text,
        children: [
          SwitchKeys(
            choices: const [ThumbSide.left, ThumbSide.right],
            selection: comfort.thumbSide,
            title: (side) => switch (side) {
              ThumbSide.left => UiText.leftThumb.text,
              ThumbSide.right => UiText.rightThumb.text,
            },
            onSelect: (side) => model.send(SetThumbSide(side)),
          ),
        ],
      ),
      Section(
        title: UiText.downloadedAudio.text,
        children: [Words(UiText.noAudio.text)],
      ),
    ];
  }

  // ------------------------------------------------------------------ about

  List<Widget> _about() => [
    Words(UiText.aboutWhy.text, style: TypeStyles.lead),
    Words(UiText.aboutCare.text, style: TypeStyles.strong),
    Words(UiText.aboutMaking.text),
    Words(UiText.aboutPrivacy.text),
    _KeyPad([
      _link(UiText.howWeCheck.text, 'https://readsteadyish.com/methodology'),
      _link(UiText.visitSite.text, 'https://readsteadyish.com/'),
      _link(
        UiText.readTheCode.text,
        'https://github.com/radiofreelove/steadyish',
      ),
      _link(UiText.writeUs.text, 'mailto:editorial@readsteadyish.com'),
    ]),
    const Words(AppCopy.companionNod),
    KeyRow(
      main: _link(UiText.visitChairside.text, 'https://readchairside.com/'),
    ),
    const Words(AppCopy.disclaimer, style: TypeStyles.note, ink: Ink.soft),
    Words(UiText.fontCredit.text, style: TypeStyles.note, ink: Ink.soft),
    // Small print, below everything else.
    const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Words(AppCopy.dedicationHeader, style: TypeStyles.note, ink: Ink.soft),
        Words(AppCopy.dedicationBody, style: TypeStyles.note, ink: Ink.soft),
      ],
    ),
  ];

  // ----------------------------------------------------------------- crisis

  /// The number comes first. On the smallest screen with the largest text, the
  /// key that calls it is still on the first page.
  List<Widget> _crisis() => [
    for (final (index, line) in model.edition.crisisHelplines.indexed) ...[
      if (index == 1) Words(UiText.emergency.text, style: TypeStyles.lead),
      _Helpline(
        line: line,
        keys: line.phoneOrSms == UiText.crisisShort.text
            ? KeyRow(
                main: ActionKey(
                  UiText.call988.text,
                  glyph: Glyph.phone,
                  isMain: true,
                  isLink: true,
                  onTap: () => model.opened.add('tel:988'),
                ),
                other: _link(UiText.text988.text, 'sms:988'),
              )
            : KeyRow(
                main: ActionKey(
                  UiText.callHelpline.text,
                  glyph: Glyph.phone,
                  isMain: true,
                  isLink: true,
                  onTap: () => model.opened.add('tel:${line.phoneOrSms}'),
                ),
              ),
      ),
    ],
    Words(UiText.crisisOffline.text, style: TypeStyles.note, ink: Ink.soft),
  ];

  // ------------------------------------------------------------------ saved

  List<Widget> _saved() => [_SavedSheet(model: model)];

  // --------------------------------------------------------------- glossary

  /// The idea behind the open reset comes first.
  List<Widget> _glossary() {
    final first = model.openReset?.evidenceMechanism;
    return [
      Words(UiText.glossaryLead.text, style: TypeStyles.lead),
      for (final entry in [
        ...mechanismGlossary.where((e) => e.mechanism == first),
        ...mechanismGlossary.where((e) => e.mechanism != first),
      ])
        Board(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.snug,
            children: [
              Words(
                entry.mechanism.label,
                style: TypeStyles.card,
                isHeading: true,
              ),
              Words(entry.whatItIs),
              Labeled(
                label: UiText.whatStudiesShow.text,
                text: entry.whatStudiesShow,
                ink: Ink.accent,
              ),
              KeyRow(
                main: _link(
                  UiText.seeStudy.text,
                  entry.citationUrl,
                  subject: entry.mechanism.label,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/// Closes the sheet, where the thumb is. On the far side is 988, unless this is
/// its own card.
final class _SheetBar extends StatelessWidget {
  const _SheetBar({required this.model, required this.sheet});

  final TwinModel model;
  final TwinSheet sheet;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final margin = LayoutRules.marginPt(
          widthPt: box.maxWidth.floor(),
          scaleMilli: look.scaleMilli,
        ).toDouble();
        final room = box.maxWidth - 2 * margin;
        return Padding(
          padding: EdgeInsets.fromLTRB(margin, Space.snug, margin, Space.tight),
          child: Ground(
            zone: look.colors.house,
            role: SurfaceRole.field,
            room: room,
            child: TopRow(
              keys: [
                if (sheet != TwinSheet.crisis)
                  HelpPill(onTap: () => model.show(TwinSheet.crisis)),
                TrayKey(
                  glyph: Glyph.close,
                  label: UiText.close.text,
                  showsLabel: true,
                  onTap: () => model.show(null),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Links in a block of keys, two in a row unless the text is large.
final class _KeyPad extends StatelessWidget {
  const _KeyPad(this.keys);

  final List<ActionKey> keys;

  @override
  Widget build(BuildContext context) => CardGrid(
    gap: Space.tight,
    columns: Look.of(context).stacks ? 1 : 2,
    children: keys,
  );
}

/// The walls of the three parts of the app in one palette.
final class _Swatch extends StatelessWidget {
  const _Swatch(this.palette);

  final PaletteId palette;

  @override
  Widget build(BuildContext context) {
    final colors = steadyishPalettes[palette]!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.plate),
      child: SizedBox(
        height: 28,
        child: Row(
          children: [
            for (final zone in [colors.lifelines, colors.resets, colors.shield])
              Expanded(
                child: ColoredBox(
                  color: zone.field.fill,
                  child: const SizedBox.expand(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A number to call, painted across its card. An iPad cannot make the call, so
/// the number has to be easy to copy by eye.
final class _Helpline extends StatelessWidget {
  const _Helpline({required this.line, required this.keys});

  final CrisisHelpline line;
  final Widget keys;

  @override
  Widget build(BuildContext context) => Board(
    role: SurfaceRole.block,
    radius: Radii.panel,
    child: Builder(
      builder: (context) {
        final look = Look.of(context);
        final name = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.hair,
          children: [
            Words(line.name, style: TypeStyles.card, isHeading: true),
            Words(line.availability, ink: Ink.soft),
          ],
        );
        final number = Semantics(
          label: line.phoneOrSms,
          excludeSemantics: true,
          child: FittedLine(
            line.phoneOrSms,
            // On its side a phone is so low that a full-size number would push
            // the key below it off the screen.
            size: math.min(
              line.phoneOrSms.length > 4 ? 52 : 104,
              MediaQuery.sizeOf(context).height * 0.2,
            ),
            ink: Ink.accent,
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.base,
          children: look.stacks ? [number, keys, name] : [number, name, keys],
        );
      },
    ),
  );
}

final class _RemovedProgram {
  const _RemovedProgram({
    required this.program,
    required this.progress,
    required this.note,
  });

  final Lifeline program;
  final LifelineProgress progress;
  final String note;
}

final class _SavedSheet extends StatefulWidget {
  const _SavedSheet({required this.model});

  final TwinModel model;

  @override
  State<_SavedSheet> createState() => _SavedSheetState();
}

final class _SavedSheetState extends State<_SavedSheet> {
  _RemovedProgram? _removed;

  void _remove(Lifeline program) {
    final personal = widget.model.state.personal;
    final progress =
        personal.lifelineProgress[program.id] ?? LifelineProgress.toCheck;
    final note = personal.lifelineNotes[program.id] ?? '';
    widget.model.send(ToggleSavedLifeline(program.id));
    setState(() {
      _removed = _RemovedProgram(
        program: program,
        progress: progress,
        note: note,
      );
    });
  }

  void _undo(_RemovedProgram entry) {
    if (!widget.model.state.personal.savedLifelines.contains(
      entry.program.id,
    )) {
      widget.model.send(ToggleSavedLifeline(entry.program.id));
    }
    widget.model.send(SetLifelineProgress(entry.program.id, entry.progress));
    if (entry.note.isNotEmpty) {
      widget.model.send(SetLifelineNote(entry.program.id, entry.note));
    }
    setState(() => _removed = null);
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final state = model.state;
    final allSaved = AppView.savedLifelines(model.edition, state);
    final programs = AppView.filteredSavedLifelines(model.edition, state);
    final removed = _removed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.base,
      children: [
        if (removed != null)
          Board(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.snug,
              children: [
                Words(
                  UiText.removedProgram.fill([removed.program.name]),
                  style: TypeStyles.strong,
                ),
                KeyRow(
                  main: ActionKey(
                    UiText.undo.text,
                    glyph: Glyph.restart,
                    onTap: () => _undo(removed),
                  ),
                ),
              ],
            ),
          ),
        if (allSaved.isNotEmpty)
          ChoiceBar<LifelineProgress?>(
            name: UiText.savedStatusFilter.text,
            choices: const [null, ...LifelineProgress.values],
            selection: state.savedStatusFilter,
            title: (progress) => UiText.categoryCount.fill([
              progress?.label ?? UiText.allCategories.text,
              AppView.savedLifelineCount(model.edition, state, progress),
            ]),
            onSelect: (progress) =>
                model.send(SelectSavedStatusFilter(progress)),
          ),
        if (allSaved.isEmpty)
          Words(UiText.savedEmpty.text)
        else if (programs.isEmpty)
          Board(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.base,
              children: [
                Words(
                  UiText.noSavedMatchingFilter.text,
                  style: TypeStyles.strong,
                ),
                KeyRow(
                  main: ActionKey(
                    UiText.showAllSaved.text,
                    isMain: true,
                    onTap: () =>
                        model.send(const SelectSavedStatusFilter(null)),
                  ),
                ),
              ],
            ),
          )
        else
          for (final program in programs)
            ProgramCard(
              key: ValueKey('saved.${program.id}'),
              model: model,
              program: program,
              onUnsave: () => _remove(program),
            ),
      ],
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'controls.dart';
import 'generated/design_tokens.g.dart';
import 'lettering.dart';
import 'look.dart';
import 'twin_model.dart';

/// The paint of a tab.
ZoneColors zoneOf(AppTab tab, PaletteColors colors) => switch (tab) {
  AppTab.lifelines => colors.lifelines,
  AppTab.resets => colors.resets,
  AppTab.shield => colors.shield,
};

/// A page that scrolls. It works out how wide its text may run.
final class ZonePage extends StatelessWidget {
  /// Creates a page.
  const ZonePage({
    required this.name,
    required this.zone,
    required this.children,
    this.isLocked = false,
    this.bottom = Space.section + Radii.dock,
    super.key,
  });

  /// Tells pages apart, so that each keeps its own position.
  final String name;

  /// Its paint.
  final ZoneColors zone;

  /// Everything on it, for a page that shows this many points of its height.
  final List<Widget> Function(BuildContext context, double height) children;

  /// Whether it holds still under a thumb that rests on it.
  final bool isLocked;

  /// Free space at its end.
  final double bottom;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final margin = LayoutRules.marginPt(
        widthPt: box.maxWidth.floor(),
        scaleMilli: Look.of(context).scaleMilli,
      );
      final room = math.min(
        box.maxWidth - 2 * margin,
        LayoutRules.contentMaxPt.toDouble(),
      );
      return SingleChildScrollView(
        key: PageStorageKey(name),
        physics: isLocked ? const NeverScrollableScrollPhysics() : null,
        padding: EdgeInsets.only(top: Space.tight, bottom: bottom),
        child: Center(
          child: SizedBox(
            width: room,
            child: Ground(
              zone: zone,
              role: SurfaceRole.field,
              room: room,
              child: Builder(
                builder: (context) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children(context, box.maxHeight),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The row above a title: a stamp on one side, and Comfort and About where the
/// thumb is. Large text has no room for the stamp here.
final class PageHeader extends StatelessWidget {
  /// Creates a header.
  const PageHeader({required this.stamp, required this.open, super.key});

  /// When it was checked, how long it takes, or where it stays.
  final String stamp;

  /// Opens a sheet.
  final ValueChanged<TwinSheet> open;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    const keys = 2 * Sizes.utility + Space.tight;
    return Row(
      mainAxisAlignment: look.isRightHanded
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      spacing: Space.tight,
      children: look.towardThumb([
        if (!look.stacks)
          Expanded(
            child: Room(
              Ground.of(context).room - keys - Space.tight,
              child: Words(stamp, style: TypeStyles.stamp, ink: Ink.soft),
            ),
          ),
        IconKey(
          glyph: Glyph.comfort,
          label: UiText.comfort.text,
          onTap: () => open(TwinSheet.comfort),
        ),
        IconKey(
          glyph: Glyph.about,
          label: UiText.about.text,
          onTap: () => open(TwinSheet.about),
        ),
      ]),
    );
  }
}

/// The start of each tab: its name from wall to wall, and what it is for.
final class PageOpening extends StatelessWidget {
  /// Creates an opening.
  const PageOpening({
    required this.title,
    required this.lead,
    required this.stamp,
    required this.open,
    super.key,
  });

  /// Name of the tab.
  final String title;

  /// One sentence below it.
  final String lead;

  /// Small print.
  final String stamp;

  /// Opens a sheet.
  final ValueChanged<TwinSheet> open;

  @override
  Widget build(BuildContext context) {
    final room = Ground.of(context).room;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(stamp: stamp, open: open),
        const SizedBox(height: Space.tight),
        PaintedTitle(
          title,
          size: LayoutRules.paintedTitlePt(
            widthPt: room.floor(),
            heightPt: MediaQuery.sizeOf(context).height.floor(),
          ),
        ),
        const SizedBox(height: Space.base),
        Reading(child: Words(lead, style: TypeStyles.lead)),
        if (Look.of(context).stacks) ...[
          const SizedBox(height: Space.snug),
          Words(stamp, style: TypeStyles.stamp, ink: Ink.soft),
        ],
      ],
    );
  }
}

/// Keeps lines of text short on a wide page.
final class Reading extends StatelessWidget {
  /// Creates a column of text.
  const Reading({required this.child, super.key});

  /// The text.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final room = math.min(
      Ground.of(context).room,
      LayoutRules.readingPt.toDouble(),
    );
    return Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: SizedBox(
        width: room,
        child: Room(room, child: child),
      ),
    );
  }
}

/// A heading and what belongs to it.
final class Section extends StatelessWidget {
  /// Creates a section.
  const Section({
    required this.title,
    required this.children,
    this.gap = Space.snug,
    super.key,
  });

  /// Its name.
  final String title;

  /// What it holds.
  final List<Widget> children;

  /// Space between them.
  final double gap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: gap,
    children: [
      Words(title, style: TypeStyles.section, isHeading: true),
      ...children,
    ],
  );
}

/// A few words in front of a paragraph that a screen reader reads with it.
final class Labeled extends StatelessWidget {
  /// Creates a paragraph with a label.
  const Labeled({
    required this.label,
    required this.text,
    this.ink = Ink.text,
    super.key,
  });

  /// What it is about.
  final String label;

  /// The paragraph.
  final String text;

  /// Strength of the label.
  final Ink ink;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.hair,
      children: [
        Words(label, style: TypeStyles.label, ink: ink),
        Words(text),
      ],
    ),
  );
}

/// The handle: the three parts of the app, all the same size, and 988.
///
/// It lies along the bottom edge. In a wide or a short window it stands at the
/// side of the thumb. While a reset is open it carries what a reset needs.
final class Handle extends StatelessWidget {
  /// Creates a handle.
  const Handle({required this.model, required this.isRail, super.key});

  /// State of the app.
  final TwinModel model;

  /// Whether it stands at the side.
  final bool isRail;

  static const _pad = 10.0;

  /// Height at the bottom of a window with this much space below it.
  static double heightAbove(double inset) =>
      _pad + Sizes.dockKey + Sizes.keySide + math.max(_pad, inset);

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final colors = look.colors;
    final insets = MediaQuery.paddingOf(context);
    final pacer = model.state.tab == AppTab.resets ? model.pacer : null;
    final help = HelpKey(onTap: () => model.show(TwinSheet.crisis));
    final keys = [
      if (pacer == null)
        for (final tab in AppTab.values)
          _TabKey(
            key: ValueKey('tab.${tab.wire}'),
            tab: tab,
            isOpen: tab == model.state.tab,
            isRail: isRail,
            onTap: () => model.select(tab),
          )
      else ...[
        _StageKey(
          title: UiText.allResets.text,
          glyph: Glyph.back,
          isRail: isRail,
          onTap: model.closeReset,
        ),
        ListenableBuilder(
          listenable: pacer,
          builder: (context, _) => _pacerKey(pacer),
        ),
      ],
    ];
    const corner = Radius.circular(Radii.dock);
    final side = look.isRightHanded ? insets.right : insets.left;
    return Container(
      width: isRail ? LayoutRules.railPt + side : null,
      padding: isRail
          ? EdgeInsets.fromLTRB(
              _pad + (look.isRightHanded ? 0 : side),
              _pad + insets.top,
              _pad + (look.isRightHanded ? side : 0),
              math.max(_pad, insets.bottom),
            )
          : EdgeInsets.fromLTRB(
              _pad,
              _pad,
              _pad,
              math.max(_pad, insets.bottom),
            ),
      decoration: BoxDecoration(
        color: colors.dock.fill,
        borderRadius: isRail
            ? BorderRadius.horizontal(
                left: look.isRightHanded ? corner : Radius.zero,
                right: look.isRightHanded ? Radius.zero : corner,
              )
            : const BorderRadius.vertical(top: corner),
      ),
      child: isRail
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: Space.tight,
                    children: keys,
                  ),
                ),
                const SizedBox(height: Space.tight),
                help,
              ],
            )
          : Row(
              spacing: Space.tight,
              children: look.isRightHanded
                  ? [for (final key in keys) Expanded(child: key), help]
                  : [help, for (final key in keys) Expanded(child: key)],
            ),
    );
  }

  Widget _pacerKey(TwinPacer pacer) => switch (pacer.stage) {
    PacerStage.ready => _StageKey(
      title: UiText.startPacer.text,
      label: UiText.startHandsFree.text,
      glyph: Glyph.play,
      isRail: isRail,
      onTap: pacer.startWithoutHolding,
    ),
    PacerStage.running => _StageKey(
      title: UiText.pausePacer.text,
      glyph: Glyph.pause,
      isRail: isRail,
      onTap: pacer.pause,
    ),
    PacerStage.paused => _StageKey(
      title: UiText.resumePacer.text,
      glyph: Glyph.play,
      isRail: isRail,
      onTap: pacer.startWithoutHolding,
    ),
    PacerStage.finished => _StageKey(
      title: UiText.startOver.text,
      glyph: Glyph.restart,
      isRail: isRail,
      onTap: pacer.startOver,
    ),
  };
}

/// Text on the handle has a room of its own, because the handle is no page.
Widget _onHandle(BuildContext context, double room, Widget child) => Ground(
  zone: Look.of(context).colors.house,
  role: SurfaceRole.field,
  room: room,
  child: child,
);

final class _TabKey extends StatelessWidget {
  const _TabKey({
    required this.tab,
    required this.isOpen,
    required this.isRail,
    required this.onTap,
    super.key,
  });

  final AppTab tab;
  final bool isOpen;
  final bool isRail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    final (title, glyph) = switch (tab) {
      AppTab.lifelines => (AppCopy.tabLifelines, Glyph.lifelines),
      AppTab.resets => (AppCopy.tabResets, Glyph.resets),
      AppTab.shield => (AppCopy.tabShield, Glyph.shield),
    };
    return Tap(
      label: title,
      isSelected: isOpen,
      onTap: onTap,
      builder: (context, isPressed) => _HandleKey(
        isPressed: isPressed,
        isOn: isOpen,
        sign: zoneOf(tab, colors).sign,
        isRail: isRail,
        builder: (context, color) => Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            GlyphIcon(glyph, size: 25, color: color),
            Words(title, style: TypeStyles.dock, color: color),
          ],
        ),
      ),
    );
  }
}

final class _StageKey extends StatelessWidget {
  const _StageKey({
    required this.title,
    required this.glyph,
    required this.isRail,
    required this.onTap,
    this.label,
  });

  final String title;
  final String? label;
  final Glyph glyph;
  final bool isRail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    label: label ?? title,
    onTap: onTap,
    builder: (context, isPressed) => _HandleKey(
      isPressed: isPressed,
      isRail: isRail,
      keys: 2,
      beside: isRail ? 0 : 25 + Space.tight,
      builder: (context, color) => Flex(
        direction: isRail ? Axis.vertical : Axis.horizontal,
        mainAxisSize: MainAxisSize.min,
        spacing: isRail ? 3 : Space.tight,
        children: [
          GlyphIcon(glyph, size: 25, color: color),
          Flexible(
            child: Words(
              title,
              style: TypeStyles.dock,
              color: color,
              isCentered: isRail,
            ),
          ),
        ],
      ),
    ),
  );
}

/// A key on the handle.
final class _HandleKey extends StatelessWidget {
  const _HandleKey({
    required this.isPressed,
    required this.isRail,
    required this.builder,
    this.isOn = false,
    this.sign,
    this.keys = 3,
    this.beside = 0,
  });

  final bool isPressed;
  final bool isOn;
  final KeyColors? sign;
  final bool isRail;

  /// How many share the handle.
  final int keys;

  /// What the drawing takes from the words.
  final double beside;

  final Widget Function(BuildContext context, Color color) builder;

  static const _padding = 5.0;

  @override
  Widget build(BuildContext context) {
    final width = isRail
        ? LayoutRules.railPt - 2.0 * LayoutRules.dockPadPt
        : (MediaQuery.sizeOf(context).width -
                  2 * LayoutRules.dockPadPt -
                  LayoutRules.helpKeyPt -
                  keys * LayoutRules.dockGapPt) /
              keys;
    return KeyCap(
      colors: Look.of(context).colors.dockKey,
      isPressed: isPressed,
      isOn: isOn,
      sign: sign ?? Look.of(context).colors.house.sign,
      minHeight: Sizes.dockKey,
      padding: const EdgeInsets.symmetric(horizontal: _padding),
      builder: (context, color) => _onHandle(
        context,
        width - 2 * _padding - beside,
        Builder(builder: (context) => builder(context, color)),
      ),
    );
  }
}

/// Opens the card with 988, from anywhere.
final class HelpKey extends StatelessWidget {
  /// Creates the key.
  const HelpKey({required this.onTap, this.height = Sizes.dockKey, super.key});

  /// Opens the card.
  final VoidCallback onTap;

  /// Height of its face.
  final double height;

  @override
  Widget build(BuildContext context) => Tap(
    label: '${UiText.crisisShort.text}. ${AppCopy.crisisLinkLabel}',
    onTap: onTap,
    builder: (context, isPressed) => KeyCap(
      colors: Look.of(context).colors.help,
      isPressed: isPressed,
      sign: Look.of(context).colors.house.sign,
      minWidth: Sizes.helpKey,
      minHeight: height,
      padding: EdgeInsets.zero,
      builder: (context, color) => _onHandle(
        context,
        Sizes.helpKey - 12,
        FittedLine(UiText.crisisShort.text, size: 25, color: color),
      ),
    ),
  );
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'generated/design_tokens.g.dart';
import 'lettering.dart';
import 'look.dart';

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
    this.lock,
    this.bottom = Space.section,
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

  /// Live lock state that updates scroll physics without rebuilding the page.
  final ValueListenable<bool>? lock;

  /// Free space at its end, besides what the dock covers.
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
      final content = Center(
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
      );
      Widget scroll(bool locked, Widget? child) => SingleChildScrollView(
        key: PageStorageKey(name),
        physics: locked ? const NeverScrollableScrollPhysics() : null,
        padding: EdgeInsets.only(
          top: Space.tight,
          bottom: bottom + LayoutRules.dockPt / 2,
        ),
        child: child,
      );
      if (lock case final listenable?) {
        return ValueListenableBuilder<bool>(
          valueListenable: listenable,
          child: content,
          builder: (context, locked, child) =>
              scroll(isLocked || locked, child),
        );
      }
      return scroll(isLocked, content);
    },
  );
}

/// The start of each tab: its name from wall to wall, and what it is for.
final class PageOpening extends StatelessWidget {
  /// Creates an opening.
  const PageOpening({required this.title, required this.lead, super.key});

  /// Name of the tab.
  final String title;

  /// One sentence below it.
  final String lead;

  @override
  Widget build(BuildContext context) {
    final room = Ground.of(context).room;
    final stamp = SmallPrint.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaintedTitle(
          title,
          size: LayoutRules.paintedTitlePt(
            widthPt: room.floor(),
            heightPt: MediaQuery.sizeOf(context).height.floor(),
          ),
        ),
        const SizedBox(height: Space.base),
        Reading(child: Words(lead, style: TypeStyles.lead)),
        if (stamp != null) ...[
          const SizedBox(height: Space.snug),
          Words(stamp, style: TypeStyles.stamp, ink: Ink.soft),
        ],
      ],
    );
  }
}

/// Hands the small print of a page to its opening when there is no room for it
/// beside the keys at the top.
final class SmallPrint extends InheritedWidget {
  /// Creates a scope.
  const SmallPrint({required this.words, required super.child, super.key});

  /// The small print, or null when it is at the top.
  final String? words;

  /// The small print that belongs below the first sentence, if any.
  static String? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SmallPrint>()?.words;

  @override
  bool updateShouldNotify(SmallPrint oldWidget) => oldWidget.words != words;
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

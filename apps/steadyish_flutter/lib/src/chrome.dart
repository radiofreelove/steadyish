import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'controls.dart';
import 'frame.dart';
import 'generated/design_tokens.g.dart';
import 'lettering.dart';
import 'look.dart';
import 'twin_model.dart';

/// The dark tray under everything that floats over a page.
///
/// What lies on a page has an edge that a thumb can find. What floats is flat,
/// so nobody takes it for a part of the page.
final class Tray extends StatelessWidget {
  /// Creates a tray.
  const Tray({
    required this.radius,
    required this.padding,
    required this.child,
    super.key,
  });

  /// Its corners.
  final double radius;

  /// Space around what is on it.
  final double padding;

  /// What is on it.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return CustomPaint(
      painter: _TrayPen(
        colors: look.colors.dock,
        radius: radius,
        hasShadow: !look.palette.isHighContrast,
      ),
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    );
  }
}

/// Draws a tray: its shadow on the page, a thin lit edge, and a flat face.
final class _TrayPen extends CustomPainter {
  const _TrayPen({
    required this.colors,
    required this.radius,
    required this.hasShadow,
  });

  final SurfaceColors colors;
  final double radius;
  final bool hasShadow;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    if (hasShadow) {
      canvas.drawRRect(
        shape.shift(const Offset(0, 5)),
        Paint()
          ..color = const Color(0x61000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }
    canvas
      ..drawRRect(shape, Paint()..color = colors.lit)
      ..drawRRect(shape.deflate(1), Paint()..color = colors.fill);
  }

  @override
  bool shouldRepaint(_TrayPen oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.radius != radius ||
      oldDelegate.hasShadow != hasShadow;
}

/// Text on a tray has a room of its own, because a tray is no page.
Widget _onTray(BuildContext context, double room, Widget child) => Ground(
  zone: Look.of(context).colors.house,
  role: SurfaceRole.field,
  room: room,
  child: child,
);

/// Something flat to press. It gives way a little under a thumb.
final class FlatTap extends StatelessWidget {
  /// Creates a flat control.
  const FlatTap({
    required this.label,
    required this.onTap,
    required this.builder,
    this.isSelected,
    this.focusRadius = Radii.key,
    super.key,
  });

  /// What a screen reader calls it.
  final String label;

  /// What it does.
  final VoidCallback onTap;

  /// How it looks, and how it looks under a thumb.
  final Widget Function(BuildContext context, bool isPressed) builder;

  /// Whether it is the chosen one, if it can be.
  final bool? isSelected;

  /// Corners of the focus ring.
  final double focusRadius;

  @override
  Widget build(BuildContext context) => Tap(
    label: label,
    onTap: onTap,
    isSelected: isSelected,
    focusRadius: focusRadius,
    builder: (context, isPressed) => AnimatedScale(
      scale: isPressed ? 0.95 : 1,
      duration: Look.of(context).answer,
      child: builder(context, isPressed),
    ),
  );
}

/// The row at the top of a page. It stays there while the page scrolls, so
/// 988 is never further away than one tap.
final class TopRow extends StatelessWidget {
  /// Creates a row that starts with [lead].
  const TopRow({required this.keys, this.lead, super.key});

  /// Opposite the keys: small print, or the way back.
  final Widget? lead;

  /// What is on the tray at the side of the thumb.
  final List<Widget> keys;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: LayoutRules.headerPt * 1.0),
      child: Row(
        spacing: Space.tight,
        children: look.towardThumb([
          Expanded(
            child: Align(
              alignment: look.isRightHanded
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              heightFactor: 1,
              child: lead,
            ),
          ),
          Tray(
            radius: LayoutRules.headerPt / 2,
            padding: LayoutRules.clusterPadPt * 1.0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: LayoutRules.dockGapPt * 1.0,
              children: look.towardThumb(keys),
            ),
          ),
        ]),
      ),
    );
  }
}

/// 988, Comfort and About.
final class PageKeys {
  const PageKeys._();

  /// The three keys at the top of every page.
  static List<Widget> of(TwinModel model) => [
    HelpPill(onTap: () => model.show(TwinSheet.crisis)),
    TrayKey(
      glyph: Glyph.comfort,
      label: UiText.comfort.text,
      onTap: () => model.show(TwinSheet.comfort),
    ),
    TrayKey(
      glyph: Glyph.about,
      label: UiText.about.text,
      onTap: () => model.show(TwinSheet.about),
    ),
  ];
}

/// Opens the card with 988, from anywhere.
final class HelpPill extends StatelessWidget {
  /// Creates the pill.
  const HelpPill({required this.onTap, super.key});

  /// Opens the card.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final paint = Look.of(context).colors.help;
    return FlatTap(
      label: '${UiText.crisisShort.text}. ${AppCopy.crisisLinkLabel}',
      onTap: onTap,
      focusRadius: Sizes.utility / 2,
      builder: (context, _) => Container(
        width: Sizes.helpPill,
        height: Sizes.utility,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: paint.fill,
          borderRadius: BorderRadius.circular(Sizes.utility / 2),
        ),
        child: _onTray(
          context,
          Sizes.helpPill - 20,
          FittedLine(UiText.crisisShort.text, size: 23, color: paint.text),
        ),
      ),
    );
  }
}

/// A drawing on a tray, with a word beside it if there is only one.
final class TrayKey extends StatelessWidget {
  /// Creates a key.
  const TrayKey({
    required this.glyph,
    required this.label,
    required this.onTap,
    this.showsLabel = false,
    super.key,
  });

  /// The drawing.
  final Glyph glyph;

  /// What a screen reader calls it.
  final String label;

  /// What it does.
  final VoidCallback onTap;

  /// Whether the label is on the key too.
  final bool showsLabel;

  @override
  Widget build(BuildContext context) {
    final paint = Look.of(context).colors.dock;
    return FlatTap(
      label: label,
      onTap: onTap,
      builder: (context, isPressed) {
        final color = isPressed ? paint.accent : paint.text;
        return Container(
          constraints: const BoxConstraints(minWidth: Sizes.utility),
          height: Sizes.utility,
          padding: showsLabel
              ? const EdgeInsets.symmetric(horizontal: 14)
              : EdgeInsets.zero,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: Space.tight,
            children: [
              GlyphIcon(glyph, size: 24, color: color),
              if (showsLabel)
                _onTray(
                  context,
                  120,
                  Words(label, style: TypeStyles.bar, color: color),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The way back to all resets, on the painted wall.
final class BackKey extends StatelessWidget {
  /// Creates a key.
  const BackKey({required this.title, required this.onTap, super.key});

  /// Where it leads.
  final String title;

  /// Goes there.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FlatTap(
      label: title,
      onTap: onTap,
      builder: (context, isPressed) {
        final paint = Ground.of(context).paint;
        final color = isPressed ? paint.accent : paint.text;
        const mark = 22.0;
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.utility),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              GlyphIcon(Glyph.back, size: mark, color: color),
              Flexible(
                child: Room(
                  box.maxWidth - mark - 6,
                  child: Words(title, style: TypeStyles.bar, color: color),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// The dock: the three parts of the app, all the same size.
///
/// It floats over the end of the page. In a wide or a short window it floats
/// at the side of the thumb. Only the open tab is lit, in the paint of its
/// room.
final class Dock extends StatelessWidget {
  /// Creates a dock.
  const Dock({required this.model, required this.isRail, super.key});

  /// State of the app.
  final TwinModel model;

  /// Whether it stands at the side.
  final bool isRail;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final colors = look.colors;
    final open = model.state.tab;
    const gap = LayoutRules.dockGapPt * 1.0;
    final width = isRail
        ? LayoutRules.railPt - 2.0 * LayoutRules.dockPadPt
        : LayoutRules.dockTabWidthPt(
            widthPt: MediaQuery.sizeOf(context).width.floor(),
            scaleMilli: look.scaleMilli,
          );
    final height = isRail ? LayoutRules.railTabPt * 1.0 : Sizes.dockTab;
    final place = AppTab.values.indexOf(open) - 1.0;
    return Tray(
      radius: Radii.dock,
      padding: LayoutRules.dockPadPt * 1.0,
      child: SizedBox(
        width: isRail ? width : 3 * width + 2 * gap,
        height: isRail ? 3 * height + 2 * gap : height,
        child: Stack(
          children: [
            AnimatedAlign(
              alignment: isRail ? Alignment(0, place) : Alignment(place, 0),
              duration: look.settle,
              curve: Curves.easeOutCubic,
              child: AnimatedContainer(
                key: const ValueKey('light'),
                duration: look.settle,
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: zoneOf(open, colors).sign.fill,
                  borderRadius: BorderRadius.circular(Radii.dockTab),
                ),
              ),
            ),
            Flex(
              direction: isRail ? Axis.vertical : Axis.horizontal,
              spacing: gap,
              children: [
                for (final tab in AppTab.values)
                  SizedBox(
                    key: ValueKey('tab.${tab.wire}'),
                    width: width,
                    height: height,
                    child: _DockTab(
                      tab: tab,
                      isOpen: tab == open,
                      room: width - 2 * Space.tight,
                      onTap: () => model.select(tab),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

final class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.tab,
    required this.isOpen,
    required this.room,
    required this.onTap,
  });

  final AppTab tab;
  final bool isOpen;
  final double room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    final (title, glyph) = switch (tab) {
      AppTab.lifelines => (AppCopy.tabLifelines, Glyph.lifelines),
      AppTab.resets => (AppCopy.tabResets, Glyph.resets),
      AppTab.shield => (AppCopy.tabShield, Glyph.shield),
    };
    return FlatTap(
      label: title,
      isSelected: isOpen,
      onTap: onTap,
      focusRadius: Radii.dockTab,
      builder: (context, isPressed) {
        final color = isOpen
            ? zoneOf(tab, colors).sign.text
            : isPressed
            ? colors.dock.text
            : colors.dock.soft;
        return _onTray(
          context,
          room,
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 2,
            children: [
              GlyphIcon(glyph, size: 24, color: color),
              Words(title, style: TypeStyles.dock, color: color),
            ],
          ),
        );
      },
    );
  }
}

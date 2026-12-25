import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'generated/design_tokens.g.dart';
import 'look.dart';

/// Draws a thick piece with a side you can find with a thumb and a lit edge.
///
/// Pushed down, it covers most of its side. Pushed in for good, its edge lies
/// in shadow instead of light.
final class BodyPen extends CustomPainter {
  /// Creates a pen.
  const BodyPen({
    required this.fill,
    required this.lit,
    required this.thick,
    required this.radius,
    this.side = Sizes.keySide,
    this.sink = 0,
    this.isIn = false,
  });

  /// Color of the face.
  final Color fill;

  /// Color of the edge that catches the light.
  final Color lit;

  /// Color of the side.
  final Color thick;

  /// Corners.
  final double radius;

  /// Height of the side.
  final double side;

  /// How far it is pushed down.
  final double sink;

  /// Whether it stays down.
  final bool isIn;

  @override
  void paint(Canvas canvas, Size size) {
    final corner = Radius.circular(radius);
    final face = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, sink, size.width, size.height - side),
      corner,
    );
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, side, size.width, size.height - side),
          corner,
        ),
        Paint()..color = thick,
      )
      ..drawRRect(
        face,
        Paint()
          ..color = isIn
              ? Color.lerp(fill, const Color(0xFF000000), 0.2)!
              : lit,
      )
      ..save()
      ..clipRRect(face)
      ..drawRRect(face.shift(Offset(0, isIn ? 3 : 1.5)), Paint()..color = fill)
      ..restore();
  }

  @override
  bool shouldRepaint(BodyPen oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.lit != lit ||
      oldDelegate.thick != thick ||
      oldDelegate.radius != radius ||
      oldDelegate.side != side ||
      oldDelegate.sink != sink ||
      oldDelegate.isIn != isIn;
}

/// A thick board that things are written on: a light slab or a dark block.
final class Board extends StatelessWidget {
  /// Creates a board.
  const Board({
    required this.child,
    this.role = SurfaceRole.slab,
    this.radius = Radii.slab,
    this.padding = const EdgeInsets.all(Space.base),
    super.key,
  });

  /// What is on it.
  final Widget child;

  /// Which surface it is.
  final SurfaceRole role;

  /// Corners.
  final double radius;

  /// Space around [child].
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    final paint = ground.zone.surface(role);
    return CustomPaint(
      painter: BodyPen(
        fill: paint.fill,
        lit: paint.lit,
        thick: paint.thick,
        radius: radius,
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: Sizes.keySide),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
            padding: padding,
            child: Ground(
              zone: ground.zone,
              role: role,
              room: ground.room - padding.horizontal,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A flat patch of another surface.
final class Patch extends StatelessWidget {
  /// Creates a patch.
  const Patch({
    required this.child,
    this.role = SurfaceRole.well,
    this.borderRadius = BorderRadius.zero,
    this.padding = const EdgeInsets.all(Space.base),
    super.key,
  });

  /// What is on it.
  final Widget child;

  /// Which surface it is.
  final SurfaceRole role;

  /// Corners.
  final BorderRadius borderRadius;

  /// Space around [child].
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: ground.zone.surface(role).fill,
        borderRadius: borderRadius,
      ),
      child: Ground(
        zone: ground.zone,
        role: role,
        room: ground.room - padding.horizontal,
        child: child,
      ),
    );
  }
}

/// The painted wall behind a page, a little darker toward the floor.
final class Wall extends StatelessWidget {
  /// Creates a wall.
  const Wall({required this.zone, required this.child, super.key});

  /// Whose paint it has.
  final ZoneColors zone;

  /// What is in front of it.
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: const Alignment(-0.27, -1),
        end: const Alignment(0.27, 1),
        colors: [zone.field.fill, zone.field.low],
        stops: const [0, 0.92],
      ),
    ),
    child: child,
  );
}

/// Diagonal stripes, like the floor where nobody may park.
final class HatchPen extends CustomPainter {
  /// Creates a pen.
  const HatchPen({required this.stripe, required this.gap});

  /// Color of the stripes.
  final Color stripe;

  /// Color between them.
  final Color gap;

  /// Width of a stripe.
  static const width = 13.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(gap, BlendMode.src);
    final pen = Paint()
      ..color = stripe
      ..strokeWidth = width;
    // Stripes run at 45 degrees, so their distance along the edge is longer.
    const step = width * 2 * 1.41421356;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x - width, size.height + width),
        Offset(x + size.height + width, -width),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(HatchPen oldDelegate) =>
      oldDelegate.stripe != stripe || oldDelegate.gap != gap;
}

/// Turns one thing on a page a few degrees, unless the text is large.
final class Lean extends StatelessWidget {
  /// Creates a lean of [degrees], clockwise.
  const Lean(this.degrees, {required this.child, super.key});

  /// How far.
  final double degrees;

  /// What leans.
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: Look.of(context).stacks ? 0 : degrees * 3.14159265 / 180,
    child: child,
  );
}

/// Cards in rows of equal height.
final class CardGrid extends StatelessWidget {
  /// Creates a grid.
  const CardGrid({
    required this.columns,
    required this.children,
    this.gap = Space.snug,
    super.key,
  });

  /// Cards in a row.
  final int columns;

  /// The cards.
  final List<Widget> children;

  /// Space between rows. The side of a card is part of the card.
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (columns == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: children,
      );
    }
    final between = LayoutRules.gridGapPt.toDouble();
    final cell = (Ground.of(context).room - between * (columns - 1)) / columns;
    return Room(
      cell,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: [
          for (var first = 0; first < children.length; first += columns)
            IntrinsicHeight(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: between,
                children: [
                  for (final card in children.skip(first).take(columns))
                    SizedBox(width: cell, child: card),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

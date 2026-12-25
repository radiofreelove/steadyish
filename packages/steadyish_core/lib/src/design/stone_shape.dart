import 'dart:math' as math;

import '../state/app_state.dart' show ThumbSide;

/// One step of the stone, in shares of the stone's size.
final class StoneStep {
  /// Creates a step.
  const StoneStep({
    required this.centerX,
    required this.centerY,
    required this.radiusX,
    required this.radiusY,
    required this.exponent,
    required this.turn,
  });

  /// Center, from the left.
  final double centerX;

  /// Center, from the top.
  final double centerY;

  /// Half the width, before the turn.
  final double radiusX;

  /// Half the height, before the turn.
  final double radiusY;

  /// How square the outline is. Two is an ellipse.
  final double exponent;

  /// Turn in radians, clockwise.
  final double turn;

  /// [count] points around the edge, clockwise from the right.
  List<(double, double)> outline(int count) => [
    for (var i = 0; i < count; i++) _pointAt(i / count * 2 * math.pi),
  ];

  (double, double) _pointAt(double angle) {
    double bent(double value, double radius) =>
        value.sign * math.pow(value.abs(), 2 / exponent) * radius;
    final x = bent(math.cos(angle), radiusX);
    final y = bent(math.sin(angle), radiusY);
    final (c, s) = (math.cos(turn), math.sin(turn));
    return (centerX + x * c - y * s, centerY + x * s + y * c);
  }

  /// Whether a point lies inside.
  bool contains(double x, double y) {
    final (dx, dy) = (x - centerX, y - centerY);
    final (c, s) = (math.cos(turn), math.sin(turn));
    final across = ((dx * c + dy * s) / radiusX).abs();
    final down = ((dy * c - dx * s) / radiusY).abs();
    return math.pow(across, exponent) + math.pow(down, exponent) < 1;
  }
}

/// How far a step stands out and how warm it is.
final class StoneRelief {
  /// Creates a relief.
  const StoneRelief({required this.lift, required this.warmth});

  /// From -1, sunk below the step around it, to 1, standing on it.
  final double lift;

  /// From 0, cold, to 1, warm.
  final double warmth;
}

/// The Pocket Stone: a soft block with seven steps milled into it.
///
/// Empty lungs are a well. As a breath comes in, the steps rise one by one
/// from the middle until the well is a mound. The middle stays warm even at
/// the bottom, like a pilot light. The block leans toward the thumb that
/// rests on it. The apps, the website and the icon all draw this one shape.
abstract final class StoneShape {
  /// Steps, counting the block itself as step 0.
  static const steps = 8;

  /// How far a step rises or sinks, as a share of the size.
  static const rise = 0.017;

  /// The outline of [index], counted from the outside.
  static StoneStep step(int index, {required ThumbSide thumbSide}) {
    final t = index / (steps - 1);
    final side = thumbSide == ThumbSide.right ? 1 : -1;
    final radius = 0.456 * (1 - 0.8 * t);
    return StoneStep(
      centerX: 0.5 + side * 0.055 * t * t,
      centerY: 0.5126 + 0.075 * t * t,
      radiusX: radius * (1 - 0.02 * t),
      radiusY: radius * (0.96 + 0.05 * t),
      exponent: 3.4 - 1.15 * t,
      turn: side * (0.42 * t - 0.1),
    );
  }

  /// How [index] stands when the lungs are this full.
  static StoneRelief relief(int index, {required int fullnessMilli}) {
    if (index == 0) return const StoneRelief(lift: 1, warmth: 0);
    final reach = fullnessMilli / 1000 * (steps - 1) - (steps - 1 - index);
    return StoneRelief(
      lift: 2 * reach.clamp(0, 1) - 1,
      warmth: index == steps - 1 ? 1 : (reach + 0.5).clamp(0, 1).toDouble(),
    );
  }
}

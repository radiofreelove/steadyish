import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'generated/design_tokens.g.dart';
import 'look.dart';
import 'twin_model.dart';

/// The word for where a breath is.
UiText wordFor(TwinPacer pacer) => switch (pacer.stage) {
  PacerStage.ready => UiText.holdToStart,
  PacerStage.paused => UiText.paused,
  PacerStage.finished => UiText.pacerDone,
  PacerStage.running => wordForPhase(pacer.frame.phase),
};

/// The word for one part of a breath.
UiText wordForPhase(HapticPhase phase) => switch (phase) {
  HapticPhase.inhale => UiText.breatheIn,
  HapticPhase.topUp => UiText.topUp,
  HapticPhase.exhale => UiText.breatheOut,
  HapticPhase.pause => UiText.rest,
};

/// The stone a thumb rests on. Steps rise out of it as a breath comes in and
/// sink back as it goes out, so it can be followed from the corner of an eye.
final class PocketStone extends StatefulWidget {
  /// Creates a stone.
  const PocketStone({required this.pacer, required this.size, super.key});

  /// The clock it follows.
  final TwinPacer pacer;

  /// Width and height.
  final double size;

  @override
  State<PocketStone> createState() => _PocketStoneState();
}

final class _PocketStoneState extends State<PocketStone>
    with SingleTickerProviderStateMixin {
  late final Ticker _clock = createTicker(_tick);
  var _last = Duration.zero;

  TwinPacer get _pacer => widget.pacer;

  @override
  void initState() {
    super.initState();
    _pacer.addListener(_follow);
    _follow();
  }

  @override
  void didUpdateWidget(PocketStone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pacer == _pacer) return;
    oldWidget.pacer.removeListener(_follow);
    _pacer.addListener(_follow);
    _follow();
  }

  @override
  void dispose() {
    _pacer.removeListener(_follow);
    _clock.dispose();
    super.dispose();
  }

  void _follow() {
    final runs = _pacer.stage == PacerStage.running;
    if (runs && !_clock.isActive) {
      _last = Duration.zero;
      unawaited(_clock.start());
    } else if (!runs && _clock.isActive) {
      _clock.stop();
    }
  }

  void _tick(Duration now) {
    _pacer.tick((now - _last).inMilliseconds);
    _last = now;
  }

  void _toggle() => switch (_pacer.stage) {
    PacerStage.running => _pacer.pause(),
    PacerStage.finished => _pacer.startOver(),
    _ => _pacer.startWithoutHolding(),
  };

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return ListenableBuilder(
      listenable: _pacer,
      builder: (context, _) {
        final frame = _pacer.frame;
        final runs = _pacer.stage == PacerStage.running;
        return Semantics(
          container: true,
          button: true,
          label: UiText.pacerLabel.text,
          value: [
            wordFor(_pacer).text,
            if (runs)
              UiText.breathCount.fill([frame.breath, _pacer.pattern.cycles]),
          ].join(', '),
          onTap: _toggle,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _pacer.press(),
            onPointerUp: (_) => _pacer.lift(),
            onPointerCancel: (_) => _pacer.lift(),
            child: _Settling(
              press: _pacer.isHeld ? 1 : 0,
              // Nothing glides with Reduce Motion. The stone goes straight to
              // where this part of the breath ends.
              fullness: switch (runs) {
                false => 0,
                true when look.isStill => frame.stillMilli.toDouble(),
                true => frame.fullnessMilli.toDouble(),
              },
              // While it runs, the clock moves it. Lifting the thumb lets it
              // sink back.
              settles: runs || look.isStill ? Duration.zero : Motion.settle,
              answers: look.answer,
              builder: (press, fullness) => CustomPaint(
                size: Size.square(widget.size),
                painter: StonePen(
                  colors: look.colors.stone,
                  thumbSide: look.thumbSide,
                  press: press,
                  fullnessMilli: fullness.round(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Moves two numbers to where they should be, each at its own pace.
final class _Settling extends StatelessWidget {
  const _Settling({
    required this.press,
    required this.fullness,
    required this.settles,
    required this.answers,
    required this.builder,
  });

  final double press;
  final double fullness;
  final Duration settles;
  final Duration answers;
  final Widget Function(double press, double fullness) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: press),
    duration: answers,
    builder: (context, press, _) => TweenAnimationBuilder<double>(
      tween: Tween(end: fullness),
      duration: settles,
      curve: Curves.easeOut,
      builder: (context, fullness, _) => builder(press, fullness),
    ),
  );
}

/// Draws the stone in eight steps with one light from the upper corner on the
/// far side of the thumb.
final class StonePen extends CustomPainter {
  /// Creates a pen.
  const StonePen({
    required this.colors,
    required this.thumbSide,
    required this.fullnessMilli,
    this.press = 0,
  });

  /// Its paint.
  final StoneColors colors;

  /// The side it leans to.
  final ThumbSide thumbSide;

  /// How full the lungs are.
  final int fullnessMilli;

  /// How far a thumb pushes it down, from 0 to 1.
  final double press;

  static Color _mix(Color a, Color b, double t) =>
      Color.lerp(a, b, t.clamp(0, 1))!;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = size.width;
    final unit = whole / Sizes.stone;
    final side = thumbSide == ThumbSide.right ? 1.0 : -1.0;
    final steps = [
      for (var i = 0; i < StoneShape.steps; i++)
        StoneShape.step(i, thumbSide: thumbSide),
    ];
    Path shape(StoneStep step, [double dx = 0, double dy = 0]) => Path()
      ..addPolygon([
        for (final (x, y) in step.outline(120))
          Offset(x * whole + dx, y * whole + dy),
      ], true);
    Paint lit(StoneStep step, Color from, Color middle, Color to) {
      final center = Offset(step.centerX, step.centerY) * whole;
      final (rx, ry) = (step.radiusX * whole, step.radiusY * whole);
      return Paint()
        ..shader = LinearGradient(
          colors: [from, middle, to],
          stops: const [0, 0.5, 1],
          transform: _Along(
            center + Offset(-side * rx * 0.72, -ry * 0.95),
            center + Offset(side * rx * 0.62, ry * 0.95),
          ),
        ).createShader(Offset.zero & size);
    }

    final sunk = press * 6 * unit;
    canvas
      ..drawPath(
        shape(steps[0], side * 5 * unit, 17 * unit),
        Paint()
          ..color = colors.shadow.withValues(alpha: 0.55)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * unit),
      )
      ..drawPath(
        shape(steps[0], 0, 9 * unit * (1 - press * 0.75)),
        Paint()..color = colors.coldWall,
      )
      ..save()
      ..translate(0, sunk);
    for (final (index, step) in steps.indexed) {
      final t = index / (StoneShape.steps - 1);
      final StoneRelief(:lift, :warmth) = StoneShape.relief(
        index,
        fullnessMilli: fullnessMilli,
      );
      final face = _mix(
        _mix(colors.coldRim, colors.coldCore, t),
        _mix(colors.warmRim, colors.warmCore, t),
        warmth,
      );
      final wall = _mix(colors.coldWall, colors.warmWall, warmth);
      final height = StoneShape.rise * whole * lift.abs() * (1 - press * 0.7);
      final path = shape(step);
      if (index > 0 && lift > 0) {
        canvas
          ..save()
          ..clipPath(shape(steps[index - 1]))
          ..drawPath(
            shape(step, side * 4.5 * unit * lift, height + 6.5 * unit * lift),
            Paint()
              ..color = _mix(
                colors.shadow,
                colors.warmShade,
                warmth,
              ).withValues(alpha: 0.62 * lift)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * unit),
          )
          ..drawPath(
            shape(step, 0, height),
            lit(step, _mix(wall, face, 0.35), _mix(wall, face, 0.175), wall),
          )
          ..restore();
      }
      canvas.drawPath(
        path,
        lift > 0
            ? lit(
                step,
                _mix(face, colors.light, 0.24),
                face,
                _mix(face, wall, 0.26),
              )
            : lit(
                step,
                _mix(face, colors.shadow, 0.2),
                face,
                _mix(face, colors.light, 0.07),
              ),
      );
      if (index > 0 && lift <= 0) {
        // The step around it throws a shadow into the well.
        canvas
          ..save()
          ..clipPath(path)
          ..drawPath(
            Path.combine(
              PathOperation.difference,
              Path()..addRect((Offset.zero & size).inflate(whole)),
              shape(step, side * 3.2 * unit * -lift, 7 * unit * -lift),
            ),
            Paint()
              ..color = colors.shadow.withValues(alpha: 0.8 * -lift)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.6 * unit),
          )
          ..restore();
      }
      // A step that stands out catches the light on its near edge, a sunk one
      // on its far edge.
      final glow = _mix(face, colors.light, 0.85);
      final strength = 0.3 + 0.7 * lift.abs();
      Color edge(double alpha) => glow.withValues(alpha: alpha * strength);
      canvas.drawPath(
        path,
        (lift > 0
              ? lit(step, edge(0.95), edge(0.18), edge(0))
              : lit(step, edge(0), edge(0.1), edge(0.75)))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * unit,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StonePen oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.thumbSide != thumbSide ||
      oldDelegate.fullnessMilli != fullnessMilli ||
      oldDelegate.press != press;
}

/// Lays a gradient, which runs from left to right through a box, between two
/// points instead.
final class _Along extends GradientTransform {
  const _Along(this.from, this.to);

  final Offset from;
  final Offset to;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final way = to - from;
    final scale = way.distance / bounds.width;
    return Matrix4.identity()
      ..translateByDouble(from.dx, from.dy, 0, 1)
      ..rotateZ(math.atan2(way.dy, way.dx))
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-bounds.left, -bounds.center.dy, 0, 1);
  }
}

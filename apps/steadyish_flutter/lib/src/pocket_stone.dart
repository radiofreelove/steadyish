import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../generated/design_tokens.g.dart';
import 'controls.dart';
import 'look.dart';
import 'twin_model.dart';

/// A thumb rest that breathes, and the same controls for anyone who does not
/// want to hold it.
///
/// There is no motor here. The bubble on the ring travels through the same
/// breath that a phone would let the thumb feel.
final class PocketStone extends StatefulWidget {
  /// Creates a stone.
  const PocketStone({required this.pacer, super.key});

  /// Its clock.
  final TwinPacer pacer;

  @override
  State<PocketStone> createState() => _PocketStoneState();
}

final class _PocketStoneState extends State<PocketStone>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  var _last = Duration.zero;
  Offset? _thumb;

  TwinPacer get _pacer => widget.pacer;

  void _tick(Duration now) {
    _pacer.tick((now - _last).inMilliseconds);
    _last = now;
  }

  /// The clock only runs while the pacer does.
  void _follow() {
    if (_pacer.stage == PacerStage.running) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else {
      _ticker.stop();
    }
  }

  void _touch(Offset? thumb) {
    setState(() => _thumb = thumb);
    if (thumb == null) _pacer.lift();
  }

  @override
  void initState() {
    super.initState();
    _pacer.addListener(_follow);
    _follow();
  }

  @override
  void didUpdateWidget(PocketStone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pacer != _pacer) {
      oldWidget.pacer.removeListener(_follow);
      _pacer.addListener(_follow);
      _follow();
    }
  }

  @override
  void dispose() {
    _pacer.removeListener(_follow);
    _ticker.dispose();
    super.dispose();
  }

  String get _headline => switch (_pacer.stage) {
    PacerStage.ready => UiText.holdToStart,
    PacerStage.running => switch (_pacer.frame.phase) {
      HapticPhase.inhale => UiText.breatheIn,
      HapticPhase.topUp => UiText.topUp,
      HapticPhase.exhale => UiText.breatheOut,
      HapticPhase.pause => UiText.rest,
    },
    PacerStage.paused => UiText.paused,
    PacerStage.finished => UiText.pacerDone,
  }.text;

  String get _detail => _pacer.stage == PacerStage.ready
      ? AppCopy.pocketStoneFallback
      : UiText.breathCount.fill([_pacer.frame.breath, _pacer.pattern.cycles]);

  void _toggle() => _pacer.stage == PacerStage.running
      ? _pacer.pause()
      : _pacer.startWithoutHolding();

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Column(
      spacing: Space.base,
      children: [
        Semantics(
          key: const ValueKey('pocket-stone'),
          container: true,
          excludeSemantics: true,
          button: true,
          label: UiText.pacerLabel.text,
          value: '$_headline. $_detail',
          onTap: _toggle,
          child: SizedBox(
            width: double.infinity,
            child: Column(
              spacing: Space.base,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: Sizes.ring),
                  child: AspectRatio(aspectRatio: 1, child: _dial(look)),
                ),
                Column(
                  spacing: Space.hair,
                  children: [
                    Words(
                      _headline,
                      kind: TextKind.cardTitle,
                      isCentered: true,
                    ),
                    Words(
                      _detail,
                      color: look.colors.textSecondary,
                      isCentered: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        _controls(look),
      ],
    );
  }

  Widget _dial(Look look) => LayoutBuilder(
    builder: (context, box) {
      final unit = box.maxWidth / Sizes.ring;
      final side = Sizes.stone * unit;
      final glow = switch (look.isStill) {
        true => _thumb == null ? 0.0 : 0.5,
        false =>
          _pacer.stage == PacerStage.running
              ? _pacer.fullnessMilli / 1000
              : 0.0,
      };
      return CustomPaint(
        painter: _RingPen(
          pattern: _pacer.pattern,
          turnMilli: _pacer.frame.turnMilli,
          isStill: look.isStill,
          colors: look.colors,
          unit: unit,
        ),
        child: Center(
          child: Listener(
            onPointerDown: (e) {
              _touch(e.localPosition);
              _pacer.press();
            },
            onPointerMove: (e) => setState(() => _thumb = e.localPosition),
            onPointerUp: (_) => _touch(null),
            onPointerCancel: (_) => _touch(null),
            child: CustomPaint(
              size: Size.square(side),
              painter: _StonePen(
                colors: look.colors,
                thumb: _thumb,
                glow: glow,
                unit: unit,
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _controls(Look look) {
    final buttons = [
      switch (_pacer.stage) {
        PacerStage.ready => ActionButton(
          UiText.startHandsFree.text,
          onTap: _pacer.startWithoutHolding,
        ),
        PacerStage.running => ActionButton(
          UiText.pausePacer.text,
          onTap: _pacer.pause,
        ),
        PacerStage.paused || PacerStage.finished => ActionButton(
          UiText.startOver.text,
          onTap: _pacer.startOver,
        ),
      },
      if (_pacer.stage == PacerStage.paused)
        ActionButton(
          UiText.resumePacer.text,
          onTap: _pacer.startWithoutHolding,
        ),
    ];
    return look.stacks
        ? Column(spacing: Space.tight, children: buttons)
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: Space.tight,
            children: [for (final button in buttons) Flexible(child: button)],
          );
  }
}

/// One breath, bent into a round spirit level. Each tick ends one part of it.
final class _RingPen extends CustomPainter {
  const _RingPen({
    required this.pattern,
    required this.turnMilli,
    required this.isStill,
    required this.colors,
    required this.unit,
  });

  final HapticPattern pattern;
  final int turnMilli;
  final bool isStill;
  final PaletteColors colors;
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final width = Sizes.ringWidth * unit;
    final outer = size.width / 2;
    final middle = outer - width / 2;
    final track = Rect.fromCircle(center: center, radius: middle);
    Paint stroke(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;

    canvas.drawCircle(center, middle, stroke(colors.inset, width));
    final ends = _ends();
    final turn = turnMilli / 1000;
    final (start, end) = isStill
        ? (
            ends.lastWhere((e) => e <= turn, orElse: () => 0),
            ends.firstWhere((e) => e > turn, orElse: () => 1),
          )
        : (0.0, turn);
    canvas.drawArc(
      track,
      (start - 0.25) * 2 * pi,
      (end - start) * 2 * pi,
      false,
      stroke(colors.vial, width),
    );
    for (final mark in ends) {
      _turned(canvas, center, mark, () {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(0, -middle),
            width: 2 * unit,
            height: width + 6 * unit,
          ),
          Paint()..color = colors.textSecondary,
        );
      });
    }
    canvas
      ..drawCircle(center, outer - 0.75, stroke(colors.controlBorder, 1.5))
      ..drawCircle(center, outer - width, stroke(colors.controlBorder, 1.5));
    if (isStill) return;
    _turned(canvas, center, turn, () {
      final bubble = Offset(0, -middle);
      final radius = (width - 5 * unit) / 2;
      canvas
        ..drawCircle(bubble, radius, Paint()..color = colors.bubble)
        ..drawCircle(bubble, radius - 0.75, stroke(colors.vialEdge, 1.5));
    });
  }

  void _turned(Canvas canvas, Offset center, double turn, VoidCallback draw) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(turn * 2 * pi);
    draw();
    canvas.restore();
  }

  /// Where each part ends, as a share of one turn.
  List<double> _ends() {
    var clock = 0;
    return [
      for (final ms in [
        pattern.inhaleMs,
        pattern.topUpInhaleMs,
        pattern.exhaleMs,
        pattern.pauseMs,
      ])
        if (ms > 0) (clock += ms) / pattern.cycleMs,
    ];
  }

  @override
  bool shouldRepaint(_RingPen oldDelegate) =>
      oldDelegate.turnMilli != turnMilli ||
      oldDelegate.isStill != isStill ||
      oldDelegate.colors != colors ||
      oldDelegate.unit != unit;
}

/// A machined block with a dish for a thumb. The dish warms up where the thumb
/// is, and with each breath in.
final class _StonePen extends CustomPainter {
  const _StonePen({
    required this.colors,
    required this.thumb,
    required this.glow,
    required this.unit,
  });

  final PaletteColors colors;
  final Offset? thumb;
  final double glow;
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rim = 9 * unit;
    final block = RRect.fromRectAndRadius(
      rect,
      Radius.circular(Radii.stone * unit),
    );
    final dish = block.deflate(rim);
    Paint slope(List<Color> stops, Rect area) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: stops,
      ).createShader(area);
    final isUp = thumb == null;
    canvas
      ..drawRRect(
        block.shift(Offset(0, (isUp ? 9 : 3) * unit)),
        Paint()
          ..color = colors.stoneLow.withValues(alpha: isUp ? 0.45 : 0.25)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            (isUp ? 14 : 5) * unit / 2,
          ),
      )
      ..drawRRect(block, slope([colors.stoneHigh, colors.stoneLow], rect))
      ..drawRRect(
        dish,
        slope([colors.stoneLow, colors.stoneHigh], dish.outerRect),
      );
    if (glow > 0) {
      final spot = Rect.fromCircle(
        center: thumb ?? rect.center,
        radius: 120 * unit,
      );
      canvas.drawRRect(
        dish,
        Paint()
          ..shader = RadialGradient(
            colors: [
              colors.vial.withValues(alpha: 0.55 * glow),
              colors.vial.withValues(alpha: 0),
            ],
          ).createShader(spot),
      );
    }
    canvas.drawRRect(
      block.deflate(0.5),
      Paint()
        ..color = colors.controlBorder
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_StonePen oldDelegate) =>
      oldDelegate.thumb != thumb ||
      oldDelegate.glow != glow ||
      oldDelegate.colors != colors ||
      oldDelegate.unit != unit;
}

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'controls.dart';
import 'frame.dart';
import 'generated/design_tokens.g.dart';
import 'instrument.dart';
import 'lettering.dart';
import 'look.dart';
import 'surfaces.dart';
import 'twin_model.dart';

/// Tab 2: pick the moment, then slow down for a minute or three.
final class ResetsTab extends StatelessWidget {
  /// Creates the tab.
  const ResetsTab(this.model, {super.key});

  /// State of the app.
  final TwinModel model;

  @override
  Widget build(BuildContext context) => switch (model.openReset) {
    final reset? => Instrument(model: model, reset: reset),
    null => ZonePage(
      name: 'resets',
      zone: Look.of(context).colors.resets,
      children: (context, _) => [
        PageOpening(title: AppCopy.tabResets, lead: UiText.resetsLead.text),
        const SizedBox(height: Space.loose),
        _Moments(model),
        const SizedBox(height: Space.loose),
        const Reading(
          child: Words(
            AppCopy.disclaimer,
            style: TypeStyles.note,
            ink: Ink.soft,
          ),
        ),
      ],
    ),
  };
}

final class _Moments extends StatelessWidget {
  const _Moments(this.model);

  final TwinModel model;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.base,
    children: [
      ChoiceBar<ResetOrder>(
        name: UiText.resetOrder.text,
        choices: ResetOrder.values,
        selection: model.state.resetOrder,
        title: (order) => order.label,
        onSelect: (order) => model.send(SelectResetOrder(order)),
      ),
      CardGrid(
        columns: LayoutRules.columns(
          widthPt: Ground.of(context).room.floor(),
          scaleMilli: Look.of(context).scaleMilli,
          cellPt: LayoutRules.resetCellPt,
          atLeast: 2,
          atMost: 4,
        ),
        children: [
          for (final reset in AppView.resets(model.edition, model.state))
            _MomentKey(
              key: ValueKey('reset.${reset.id}'),
              reset: reset,
              isPinned: model.state.personal.favoriteResets.contains(reset.id),
              onTap: () => model.open(reset),
            ),
        ],
      ),
    ],
  );
}

/// A whole card that goes down like a key: how long, which moment, and the
/// idea behind it.
final class _MomentKey extends StatelessWidget {
  const _MomentKey({
    required this.reset,
    required this.isPinned,
    required this.onTap,
    super.key,
  });

  final ResetItem reset;
  final bool isPinned;
  final VoidCallback onTap;

  static const _padding = 13.0;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    final slab = ground.zone.slab;
    // Alone in its row, a card has the seconds beside the words.
    final isRow = ground.room > 240 && !look.stacks;
    const beside = 104.0;
    final time = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Room(
          math.min(
            look.grown(94, 170),
            ground.room - 2 * _padding - 6 - look.grown(24, 74),
          ),
          child: FittedLine(
            '${reset.durationSeconds}',
            size: look.grown(48, 88),
            ink: Ink.accent,
          ),
        ),
        Words(
          UiText.secondsUnit.text,
          style: TypeStyles.stamp,
          ink: Ink.accent,
        ),
      ],
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: [
        Words(reset.title, style: TypeStyles.moment),
        Words(reset.subtitle, style: TypeStyles.note, ink: Ink.soft),
      ],
    );
    final idea = Row(
      spacing: 6,
      children: [
        if (isPinned)
          GlyphIcon(
            Glyph.pinFilled,
            size: look.grown(18, 44),
            color: slab.accent,
          ),
        Expanded(
          child: Words(
            reset.evidenceMechanism.label,
            style: TypeStyles.stamp,
            ink: Ink.soft,
          ),
        ),
      ],
    );
    return Tap(
      label: [
        reset.title,
        reset.subtitle,
        UiText.seconds.fill([reset.durationSeconds]),
        reset.evidenceMechanism.label,
        if (isPinned) UiText.keptOnTop.text,
      ].join(', '),
      onTap: onTap,
      focusRadius: Radii.slab,
      builder: (context, isPressed) => TweenAnimationBuilder<double>(
        tween: Tween(end: isPressed ? Sizes.keyTravel : 0),
        duration: look.answer,
        builder: (context, sink, child) => CustomPaint(
          painter: BodyPen(
            fill: slab.fill,
            lit: slab.lit,
            thick: slab.thick,
            radius: Radii.slab,
            sink: sink,
          ),
          child: Transform.translate(offset: Offset(0, sink), child: child),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            _padding,
            _padding,
            _padding,
            _padding + Sizes.keySide,
          ),
          child: Ground(
            zone: ground.zone,
            role: SurfaceRole.slab,
            room: ground.room - 2 * _padding - (isRow ? beside : 0),
            child: isRow
                ? Row(
                    children: [
                      SizedBox(
                        width: beside,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: Space.tight,
                          children: [
                            Room(
                              beside - Space.snug,
                              child: FittedLine(
                                '${reset.durationSeconds}',
                                size: 48,
                                ink: Ink.accent,
                              ),
                            ),
                            Words(
                              UiText.secondsUnit.text,
                              style: TypeStyles.stamp,
                              ink: Ink.accent,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          spacing: Space.snug,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: words,
                            ),
                            idea,
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    spacing: Space.snug,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: Space.snug,
                        children: [time, words],
                      ),
                      idea,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

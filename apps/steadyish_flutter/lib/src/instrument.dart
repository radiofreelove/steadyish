import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'chrome.dart';
import 'controls.dart';
import 'frame.dart';
import 'generated/design_tokens.g.dart';
import 'lettering.dart';
import 'look.dart';
import 'pocket_stone.dart';
import 'surfaces.dart';
import 'twin_model.dart';

/// An open reset. The stone is the page, and everything else waits around it.
final class Instrument extends StatelessWidget {
  /// Opens [reset].
  const Instrument({required this.model, required this.reset, super.key});

  /// State of the app.
  final TwinModel model;

  /// The reset.
  final ResetItem reset;

  @override
  Widget build(BuildContext context) {
    final pacer = model.pacer!;
    return ListenableBuilder(
      listenable: pacer,
      builder: (context, _) => ZonePage(
        name: 'reset.${reset.id}',
        zone: Look.of(context).colors.resets,
        // A thumb on the stone wanders a little. The page must not follow it.
        isLocked: pacer.isHeld,
        children: _page,
      ),
    );
  }

  List<Widget> _page(BuildContext context, double height) {
    final look = Look.of(context);
    final room = Ground.of(context).room;
    final isBeside = LayoutRules.stoneIsBeside(
      roomPt: room,
      heightPt: height,
      scaleMilli: look.scaleMilli,
    );
    final size = LayoutRules.stonePt(
      roomPt: room,
      heightPt: height - MediaQuery.paddingOf(context).bottom,
      scaleMilli: look.scaleMilli,
      isBeside: isBeside,
    );
    final stone = Center(
      child: PocketStone(pacer: model.pacer!, size: size),
    );
    const between = Space.section;
    final half = (room - between) / 2;
    final word = _PhaseWord(model.pacer!);
    final title = PaintedTitle(
      reset.title,
      size: LayoutRules.stageTitlePt(
        roomPt: isBeside ? room - between - size : room,
        heightPt: height,
        scaleMilli: look.scaleMilli,
      ),
    );
    final subtitle = Words(reset.subtitle, ink: Ink.soft);
    final subtitleIsAbove = LayoutRules.subtitleIsAbove(
      heightPt: height - MediaQuery.paddingOf(context).bottom,
      scaleMilli: look.scaleMilli,
    );
    const gap = SizedBox(height: Space.tight);
    return [
      if (isBeside)
        Row(
          spacing: between,
          children: look.towardThumb([
            Expanded(
              child: Room(
                room - between - size,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    title,
                    gap,
                    subtitle,
                    const SizedBox(height: Space.loose),
                    word,
                  ],
                ),
              ),
            ),
            SizedBox.square(dimension: size, child: stone),
          ]),
        )
      else ...[
        title,
        gap,
        if (subtitleIsAbove) subtitle,
        stone,
        const SizedBox(height: Space.hair),
        word,
        if (!subtitleIsAbove) ...[const SizedBox(height: Space.base), subtitle],
      ],
      const SizedBox(height: Space.base),
      if (isBeside)
        Room(
          half,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: between,
            children: [
              SizedBox(
                width: half,
                child: SpokenStrip(model: model, reset: reset),
              ),
              SizedBox(width: half, child: _Footnotes(model, reset)),
            ],
          ),
        )
      else ...[
        SpokenStrip(model: model, reset: reset),
        const SizedBox(height: Space.loose),
        _Footnotes(model, reset),
      ],
    ];
  }
}

/// What to do right now, large enough to read without looking for it, and how
/// far along the breaths are.
final class _PhaseWord extends StatelessWidget {
  const _PhaseWord(this.pacer);

  final TwinPacer pacer;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    const line = 0.8;
    final size = LayoutRules.phaseWordPt(scaleMilli: look.scaleMilli);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The stone says this to a screen reader. A long word is smaller, but
        // its line is not, so nothing below it moves.
        ExcludeSemantics(
          child: SizedBox(
            height: size * line,
            child: FittedLine(
              wordFor(pacer).text,
              size: size,
              lineHeight: line,
            ),
          ),
        ),
        const SizedBox(height: Space.snug),
        ExcludeSemantics(
          key: const ValueKey('marks'),
          child: look.isStill ? _PartsOfABreath(pacer) : _Pips(pacer),
        ),
        const SizedBox(height: Space.snug),
        StageControl(pacer),
      ],
    );
  }
}

/// Runs the pacer without a thumb. It has the shape of the lit tab, which is
/// gone while a reset is open.
final class StageControl extends StatelessWidget {
  /// Creates a control for [pacer].
  const StageControl(this.pacer, {super.key});

  /// What it starts and stops.
  final TwinPacer pacer;

  @override
  Widget build(BuildContext context) {
    if (Look.of(context).stacks) {
      final stage = pacer.stage;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.snug,
        children: [..._keys(stage).reversed, _note(stage)],
      );
    }
    // Every state takes up its room, and one of them is shown. So the key stays
    // under the thumb while the words beside it change.
    return IndexedStack(
      index: pacer.stage.index,
      children: [for (final stage in PacerStage.values) _row(context, stage)],
    );
  }

  Widget _row(BuildContext context, PacerStage stage) {
    final look = Look.of(context);
    final room = Ground.of(context).room;
    final all = _keys(stage);
    final main = [
      for (final key in all) key == all.last ? key : key.withoutWords(),
    ];
    final none = [for (final key in all) key.withoutWords()];
    double width(List<_StageKey> keys) => keys.fold<double>(
      0,
      (sum, key) => sum + key.width(context) + Space.tight,
    );
    // The first choice that leaves enough room for the words beside the keys.
    final keys = room - width(all) >= look.grown(120, 180)
        ? all
        : room - width(main) >= look.grown(76, 114)
        ? main
        : none;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: look.towardThumb([
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: Sizes.dockTab),
            alignment: Alignment.centerLeft,
            child: Room(room - width(keys), child: _note(stage)),
          ),
        ),
        ...keys,
      ]),
    );
  }

  /// What to do with the thumb, or how far along the breaths are.
  Widget _note(PacerStage stage) => ExcludeSemantics(
    excluding: stage == PacerStage.running,
    child: Words(
      stage == PacerStage.ready
          ? AppCopy.pocketStoneHold
          : UiText.breathCount.fill([pacer.frame.breath, pacer.pattern.cycles]),
      style: TypeStyles.note,
      ink: Ink.soft,
    ),
  );

  /// The keys in one state. The last one is what most people want next.
  List<_StageKey> _keys(PacerStage stage) {
    final again = _StageKey(
      title: UiText.startOver.text,
      glyph: Glyph.restart,
      onTap: pacer.startOver,
      isMain: stage == PacerStage.finished,
    );
    return switch (stage) {
      PacerStage.ready => [
        _StageKey(
          title: UiText.startPacer.text,
          label: UiText.startHandsFree.text,
          glyph: Glyph.play,
          onTap: pacer.startWithoutHolding,
        ),
      ],
      PacerStage.running => [
        _StageKey(
          title: UiText.pausePacer.text,
          glyph: Glyph.pause,
          onTap: pacer.pause,
        ),
      ],
      PacerStage.paused => [
        again,
        _StageKey(
          title: UiText.resumePacer.text,
          glyph: Glyph.play,
          onTap: pacer.startWithoutHolding,
        ),
      ],
      PacerStage.finished => [again],
    };
  }
}

final class _StageKey extends StatelessWidget {
  const _StageKey({
    required this.title,
    required this.glyph,
    required this.onTap,
    this.label,
    this.isMain = true,
    this.showsWords = true,
  });

  final String title;
  final String? label;
  final Glyph glyph;
  final VoidCallback onTap;
  final bool isMain;
  final bool showsWords;

  static const _padding = 22.0;

  _StageKey withoutWords() => _StageKey(
    title: title,
    label: label,
    glyph: glyph,
    onTap: onTap,
    isMain: isMain,
    showsWords: false,
  );

  static double _mark(Look look) => look.grown(22, 44);

  /// How wide it is with its words on one line.
  double width(BuildContext context) {
    if (!showsWords) return Sizes.dockTab;
    final look = Look.of(context);
    final extra = 2 * _padding + _mark(look) + Space.tight;
    final painter = TextPainter(
      text: TextSpan(
        text: title,
        style: fitted(
          title,
          style: TypeStyles.control,
          room: Ground.of(context).room - extra,
          look: look,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width.ceilToDouble() + extra;
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    final paint = isMain ? ground.zone.sign : ground.zone.quiet;
    return FlatTap(
      label: label ?? title,
      onTap: onTap,
      builder: (context, isPressed) => Container(
        constraints: const BoxConstraints(
          minWidth: Sizes.dockTab,
          minHeight: Sizes.dockTab,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: showsWords ? _padding : 0,
          vertical: Space.tight,
        ),
        decoration: BoxDecoration(
          color: isPressed ? paint.lit : paint.fill,
          borderRadius: BorderRadius.circular(Radii.dockTab),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: Space.tight,
          children: [
            GlyphIcon(glyph, size: _mark(look), color: paint.text),
            if (showsWords)
              Flexible(
                child: Room(
                  ground.room - 2 * _padding - _mark(look) - Space.tight,
                  child: Words(
                    title,
                    style: TypeStyles.control,
                    color: paint.text,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One mark for each breath. A finished one is tall and bright.
final class _Pips extends StatelessWidget {
  const _Pips(this.pacer);

  final TwinPacer pacer;

  @override
  Widget build(BuildContext context) {
    final done = switch (pacer.stage) {
      PacerStage.finished => pacer.pattern.cycles,
      PacerStage.ready => 0,
      PacerStage.running => pacer.frame.breath,
      PacerStage.paused => pacer.frame.breath - 1,
    };
    return _Bars([
      for (var breath = 1; breath <= pacer.pattern.cycles; breath++)
        (share: 1, isLit: breath <= done),
    ]);
  }
}

/// A row of marks, thin or bright.
final class _Bars extends StatelessWidget {
  const _Bars(this.bars);

  final List<({int share, bool isLit})> bars;

  @override
  Widget build(BuildContext context) {
    final zone = Ground.of(context).zone;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 5.0;
        final all = bars.fold<int>(0, (sum, bar) => sum + bar.share);
        final room = box.maxWidth - gap * (bars.length - 1);
        return SizedBox(
          height: 12,
          child: Row(
            spacing: gap,
            children: [
              for (final bar in bars)
                Container(
                  width: room * bar.share / all,
                  height: bar.isLit ? 12 : 4,
                  decoration: BoxDecoration(
                    color: bar.isLit ? zone.sign.fill : zone.field.edge,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// With Reduce Motion the stone holds still through each part of a breath. This
/// bar has a piece for each part, as wide as the part is long, and the current
/// one is bright.
final class _PartsOfABreath extends StatelessWidget {
  const _PartsOfABreath(this.pacer);

  final TwinPacer pacer;

  @override
  Widget build(BuildContext context) {
    final now = pacer.stage == PacerStage.running ? pacer.frame.phase : null;
    final pattern = pacer.pattern;
    return _Bars([
      for (final (phase, ms) in [
        (HapticPhase.inhale, pattern.inhaleMs),
        (HapticPhase.topUp, pattern.topUpInhaleMs),
        (HapticPhase.exhale, pattern.exhaleMs),
        (HapticPhase.pause, pattern.pauseMs),
      ])
        if (ms > 0) (share: ms, isLit: phase == now),
    ]);
  }
}

/// The same reset read out loud, and every word of it.
final class SpokenStrip extends StatelessWidget {
  /// Creates a strip.
  const SpokenStrip({required this.model, required this.reset, super.key});

  /// State of the app.
  final TwinModel model;

  /// The reset.
  final ResetItem reset;

  static String _clock(int seconds) =>
      '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Board(
    role: SurfaceRole.block,
    radius: Radii.panel,
    padding: const EdgeInsets.fromLTRB(14, 14, 14, Space.tight),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.snug,
      children: [
        ..._controls(),
        Fold(
          title: UiText.transcript.text,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.base,
            children: [for (final words in reset.paragraphs) Words(words)],
          ),
        ),
      ],
    ),
  );

  List<Widget> _controls() {
    final seconds = reset.audio?.durationSeconds ?? reset.durationSeconds;
    void playing() => model.say(SpokenStage.playing);
    void fetching() => model.say(SpokenStage.fetching);
    final readAloud = ActionKey(UiText.readAloud.text, onTap: playing);
    return switch (model.spoken) {
      SpokenStage.missing => [
        _MainPart(
          glyph: Glyph.speaker,
          title: UiText.readAloud.text,
          note: UiText.noRecording.text,
          onTap: playing,
        ),
      ],
      SpokenStage.idle => [
        _MainPart(
          glyph: Glyph.download,
          title: UiText.downloadAndPlay.text,
          note: AppCopy.audioDownloadNote,
          onTap: fetching,
        ),
        KeyRow(main: readAloud),
      ],
      SpokenStage.downloaded => [
        _MainPart(
          glyph: Glyph.play,
          title: UiText.play.text,
          note: _clock(seconds),
          onTap: playing,
        ),
        KeyRow(main: readAloud),
      ],
      SpokenStage.fetching => [
        _MainPart(
          glyph: Glyph.download,
          title: UiText.downloading.text,
          note: AppCopy.audioDownloadNote,
          onTap: null,
        ),
        KeyRow(main: readAloud),
      ],
      SpokenStage.playing || SpokenStage.paused => [
        model.spoken == SpokenStage.playing
            ? _MainPart(
                glyph: Glyph.pause,
                title: UiText.pause.text,
                note: UiText.playedOf.fill([
                  _clock(seconds ~/ 3),
                  _clock(seconds),
                ]),
                onTap: () => model.say(SpokenStage.paused),
              )
            : _MainPart(
                glyph: Glyph.play,
                title: UiText.play.text,
                note: UiText.playedOf.fill([
                  _clock(seconds ~/ 3),
                  _clock(seconds),
                ]),
                onTap: playing,
              ),
        const _Track(share: 1 / 3),
        KeyRow(
          main: ActionKey(
            UiText.startOver.text,
            glyph: Glyph.restart,
            onTap: playing,
          ),
        ),
      ],
      SpokenStage.offline => [
        _MainPart(
          glyph: Glyph.speaker,
          title: UiText.readAloud.text,
          note: UiText.audioOffline.text,
          onTap: playing,
        ),
        KeyRow(
          main: ActionKey(
            UiText.downloadAndPlay.text,
            glyph: Glyph.download,
            onTap: fetching,
          ),
        ),
      ],
      SpokenStage.refused => [
        _MainPart(
          glyph: Glyph.speaker,
          title: UiText.readAloud.text,
          note: UiText.audioRejected.text,
          onTap: playing,
        ),
      ],
    };
  }
}

/// The one key of the strip, with what it does and what to expect beside it.
final class _MainPart extends StatelessWidget {
  const _MainPart({
    required this.glyph,
    required this.title,
    required this.note,
    required this.onTap,
  });

  final Glyph glyph;
  final String title;
  final String note;

  /// Null while it is busy. The key stays down until then.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    const width = 64.0;
    final key = Tap(
      label: title,
      onTap: onTap,
      builder: (context, isPressed) => KeyCap(
        colors: ground.mainKey,
        isPressed: isPressed,
        isOn: onTap == null,
        minWidth: width,
        minHeight: 56,
        padding: EdgeInsets.zero,
        builder: (context, color) => GlyphIcon(glyph, size: 28, color: color),
      ),
    );
    final words = Room(
      look.stacks ? ground.room : ground.room - width - 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          ExcludeSemantics(child: Words(title, style: TypeStyles.label)),
          Words(note, style: TypeStyles.note, ink: Ink.soft),
        ],
      ),
    );
    return look.stacks
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.snug,
            children: [key, words],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              key,
              Expanded(child: words),
            ],
          );
  }
}

/// How much of the recording has played.
final class _Track extends StatelessWidget {
  const _Track({required this.share});

  final double share;

  @override
  Widget build(BuildContext context) {
    final block = Ground.of(context).zone.block;
    BoxDecoration bar(Color color) =>
        BoxDecoration(color: color, borderRadius: BorderRadius.circular(3));
    return Container(
      height: 6,
      decoration: bar(block.edge),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: share,
        child: DecoratedBox(decoration: bar(block.accent)),
      ),
    );
  }
}

/// What a skeptic wants to know, below everything a tired person needs.
final class _Footnotes extends StatelessWidget {
  const _Footnotes(this.model, this.reset);

  final TwinModel model;
  final ResetItem reset;

  @override
  Widget build(BuildContext context) {
    final isPinned = model.state.personal.favoriteResets.contains(reset.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.base,
      children: [
        Labeled(
          label: UiText.skepticNote.text,
          text: reset.skepticNote,
          ink: Ink.accent,
        ),
        KeyRow(
          main: ActionKey(
            UiText.whyItMightHelp.text,
            onTap: () => model.show(TwinSheet.glossary),
          ),
          other: ActionKey(
            UiText.seeStudy.text,
            label: '${UiText.seeStudy.text}, ${reset.evidenceMechanism.label}',
            isLink: true,
            onTap: () => model.opened.add(reset.citationUrl),
          ),
        ),
        KeyRow(
          main: ActionKey(
            (isPinned ? UiText.keptOnTop : UiText.keepOnTop).text,
            glyph: isPinned ? Glyph.pinFilled : Glyph.pin,
            isOn: isPinned,
            onTap: () => model.send(ToggleFavoriteReset(reset.id)),
          ),
        ),
      ],
    );
  }
}

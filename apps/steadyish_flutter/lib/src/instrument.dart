import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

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
      heightPt: height,
      isBeside: isBeside,
    );
    final stone = Center(
      child: PocketStone(pacer: model.pacer!, size: size),
    );
    final header = PageHeader(
      stamp:
          '${UiText.seconds.fill([reset.durationSeconds])}\n'
          '${reset.evidenceMechanism.label}',
      open: model.show,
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
    const gap = SizedBox(height: Space.tight);
    return [
      header,
      gap,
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
        // Large text would push the stone off the screen.
        if (!look.stacks) subtitle,
        stone,
        const SizedBox(height: Space.hair),
        word,
        if (look.stacks) ...[gap, subtitle],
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
    final runs = pacer.stage == PacerStage.running;
    final frame = pacer.frame;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The stone says this to a screen reader.
        ExcludeSemantics(
          child: FittedLine(wordFor(pacer).text, size: look.grown(60, 76)),
        ),
        const SizedBox(height: Space.snug),
        ExcludeSemantics(child: _Pips(pacer)),
        const SizedBox(height: Space.snug),
        if (look.isStill && runs)
          _PartsOfABreath(pacer)
        else
          ExcludeSemantics(
            excluding: runs,
            child: Words(
              runs
                  ? UiText.breathCount.fill([
                      frame.breath,
                      pacer.pattern.cycles,
                    ])
                  : AppCopy.pocketStoneHold,
              style: TypeStyles.note,
              ink: Ink.soft,
            ),
          ),
      ],
    );
  }
}

/// One mark for each breath. A finished one is tall and bright.
final class _Pips extends StatelessWidget {
  const _Pips(this.pacer);

  final TwinPacer pacer;

  @override
  Widget build(BuildContext context) {
    final zone = Ground.of(context).zone;
    final done = switch (pacer.stage) {
      PacerStage.finished => pacer.pattern.cycles,
      PacerStage.ready => 0,
      PacerStage.running => pacer.frame.breath,
      PacerStage.paused => pacer.frame.breath - 1,
    };
    return SizedBox(
      height: 12,
      child: Row(
        spacing: 5,
        children: [
          for (var breath = 1; breath <= pacer.pattern.cycles; breath++)
            Expanded(
              child: Container(
                height: breath <= done ? 12 : 4,
                decoration: BoxDecoration(
                  color: breath <= done ? zone.sign.fill : zone.field.edge,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// With Reduce Motion the stone holds still through each part of a breath, so
/// the parts are written out and the current one is marked.
final class _PartsOfABreath extends StatelessWidget {
  const _PartsOfABreath(this.pacer);

  final TwinPacer pacer;

  @override
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    final now = pacer.frame.phase;
    final pattern = pacer.pattern;
    return ExcludeSemantics(
      child: Wrap(
        spacing: Space.tight,
        runSpacing: Space.tight,
        children: [
          for (final (phase, ms) in [
            (HapticPhase.inhale, pattern.inhaleMs),
            (HapticPhase.topUp, pattern.topUpInhaleMs),
            (HapticPhase.exhale, pattern.exhaleMs),
            (HapticPhase.pause, pattern.pauseMs),
          ])
            if (ms > 0)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: phase == now
                      ? ground.zone.sign.fill
                      : ground.zone.well.fill,
                  borderRadius: BorderRadius.circular(Radii.plate),
                ),
                child: Room(
                  ground.room - 20,
                  child: Words(
                    wordForPhase(phase).text,
                    style: TypeStyles.status,
                    color: phase == now
                        ? ground.zone.sign.text
                        : ground.zone.well.text,
                  ),
                ),
              ),
        ],
      ),
    );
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

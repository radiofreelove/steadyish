import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'controls.dart';
import 'dock.dart';
import 'generated/design_tokens.g.dart';
import 'glyphs.dart';
import 'look.dart';
import 'paper.dart';
import 'pocket_stone.dart';
import 'twin_model.dart';

/// Tab 2: pick the moment, then slow down for a minute or three.
final class ResetsTab extends StatelessWidget {
  /// Creates the tab.
  const ResetsTab(this.model, {super.key});

  /// State of the app.
  final TwinModel model;

  @override
  Widget build(BuildContext context) => switch (model.openReset) {
    final reset? => ListenableBuilder(
      listenable: model.pacer!,
      builder: (context, _) => _page(context, reset, model.pacer!),
    ),
    null => _list(context),
  };

  Widget _list(BuildContext context) {
    final look = Look.of(context);
    final colors = look.colors;
    Widget row(ResetItem reset) {
      final isPinned = model.state.personal.favoriteResets.contains(reset.id);
      return Tap(
        key: ValueKey('reset.${reset.id}'),
        label: [
          reset.title,
          reset.subtitle,
          if (isPinned) UiText.keptOnTop.text,
        ].join(', '),
        onTap: () => model.open(reset),
        child: CardBody(
          gap: Space.hair,
          children: [
            Words(reset.title, kind: TextKind.cardTitle),
            Words(reset.subtitle, color: colors.textSecondary),
            if (isPinned)
              Row(
                spacing: Space.tight,
                children: [
                  GlyphIcon(
                    Glyph.pinFilled,
                    size: TextKind.status.size(look.scaleMilli) * 1.15,
                    color: colors.accentSecondary,
                  ),
                  Flexible(
                    child: Words(
                      UiText.keptOnTop.text,
                      kind: TextKind.status,
                      color: colors.accentSecondary,
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    }

    return ReadingPage(
      name: 'resets',
      children: [
        if (look.utilitiesInFlow) UtilityBar(open: model.show),
        PageTitle(title: AppCopy.tabResets, lead: UiText.resetsLead.text),
        PadCard(
          children: ruled(AppView.resets(model.edition, model.state).map(row)),
        ),
      ],
    );
  }

  Widget _page(BuildContext context, ResetItem reset, TwinPacer pacer) {
    final colors = Look.of(context).colors;
    final isPinned = model.state.personal.favoriteResets.contains(reset.id);
    return ReadingPage(
      name: 'reset.${reset.id}',
      // A thumb on the stone wanders a little. The page must not follow it.
      isLocked: pacer.isHeld,
      children: [
        ActionButton(
          UiText.allResets.text,
          glyph: Glyph.chevronBack,
          onTap: model.closeReset,
        ),
        PageTitle(title: reset.title, lead: reset.subtitle),
        PocketStone(pacer: pacer),
        _Spoken(model: model, reset: reset),
        MarginNote(
          label: UiText.skepticNote.text,
          text: reset.skepticNote,
          color: colors.accentSecondary,
        ),
        ActionRow(
          main: ActionButton(
            UiText.whyItMightHelp.text,
            onTap: () => model.show(TwinSheet.glossary),
          ),
          other: ActionButton(
            UiText.seeStudy.text,
            label: '${UiText.seeStudy.text}, ${reset.evidenceMechanism.label}',
            isLink: true,
            onTap: () => model.opened.add(reset.citationUrl),
          ),
        ),
        ActionButton(
          (isPinned ? UiText.keptOnTop : UiText.keepOnTop).text,
          glyph: isPinned ? Glyph.pinFilled : Glyph.pin,
          isSelected: isPinned,
          onTap: () => model.send(ToggleFavoriteReset(reset.id)),
        ),
      ],
    );
  }
}

/// A reset read out loud, with every word of it below.
final class _Spoken extends StatelessWidget {
  const _Spoken({required this.model, required this.reset});

  final TwinModel model;
  final ResetItem reset;

  @override
  Widget build(BuildContext context) => Section(
    title: UiText.spokenVersion.text,
    children: [
      PadCard(
        children: [
          CardBody(
            children: [
              ..._controls(context),
              Fold(
                title: UiText.transcript.text,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Space.base,
                  children: [for (final p in reset.paragraphs) Words(p)],
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  List<Widget> _controls(BuildContext context) {
    final colors = Look.of(context).colors;
    void playing() => model.say(SpokenStage.playing);
    ActionButton main(UiText title, VoidCallback onTap) =>
        ActionButton.main(title.text, onTap: onTap);
    ActionButton quiet(UiText title, VoidCallback onTap) =>
        ActionButton(title.text, onTap: onTap);
    final seconds = reset.audio?.durationSeconds ?? reset.durationSeconds;
    return switch (model.spoken) {
      SpokenStage.missing => [
        Words(UiText.noRecording.text),
        ActionRow(main: main(UiText.readAloud, playing)),
      ],
      SpokenStage.idle => [
        Words(AppCopy.audioDownloadNote, color: colors.textSecondary),
        ActionRow(
          main: main(
            UiText.downloadAndPlay,
            () => model.say(SpokenStage.fetching),
          ),
          other: quiet(UiText.readAloud, playing),
        ),
      ],
      SpokenStage.downloaded => [
        ActionRow(
          main: main(UiText.play, playing),
          other: quiet(UiText.readAloud, playing),
        ),
      ],
      SpokenStage.fetching => [
        Words(UiText.downloading.text),
        ActionRow(main: quiet(UiText.readAloud, playing)),
      ],
      SpokenStage.playing || SpokenStage.paused => [
        _ProgressLine(played: seconds ~/ 3, seconds: seconds),
        ActionRow(
          main: model.spoken == SpokenStage.playing
              ? main(UiText.pause, () => model.say(SpokenStage.paused))
              : main(UiText.play, playing),
          other: quiet(UiText.startOver, playing),
        ),
      ],
      SpokenStage.offline => [
        Words(UiText.audioOffline.text),
        ActionRow(
          main: main(UiText.readAloud, playing),
          other: quiet(
            UiText.downloadAndPlay,
            () => model.say(SpokenStage.fetching),
          ),
        ),
      ],
      SpokenStage.refused => [
        Words(UiText.audioRejected.text),
        ActionRow(main: main(UiText.readAloud, playing)),
      ],
    };
  }
}

final class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.played, required this.seconds});

  final int played;
  final int seconds;

  static String _clock(int seconds) =>
      '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: [
        ColoredBox(
          color: colors.hairline,
          child: SizedBox(
            width: double.infinity,
            height: 4,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: played / seconds,
              child: ColoredBox(color: colors.accent),
            ),
          ),
        ),
        Words(
          UiText.playedOf.fill([_clock(played), _clock(seconds)]),
          kind: TextKind.status,
        ),
      ],
    );
  }
}

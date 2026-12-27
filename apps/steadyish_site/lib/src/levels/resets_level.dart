import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../breath.dart';
import '../components/marks.dart';
import '../components/stone.dart';
import '../markup.dart';
import 'ask.dart';

/// Twelve moments and one stone. Whichever moment is chosen sets its rhythm.
final class ResetsLevel extends StatelessComponent {
  /// Offers [resets].
  const ResetsLevel(this.resets);

  /// The resets. The page puts the shortest first.
  final List<ResetItem> resets;

  @override
  Component build(BuildContext context) {
    final resets = shortestFirst(this.resets);
    return section(
      [
        div([
          const PaintedTitle([AppCopy.tabResets], paint: 'resets', level: 2),
          para(UiText.resetsLead.text, classes: 'lead'),
          choiceGroup(
            label: [t('Moments')],
            noteId: 'moments-note',
            note: 'Choosing a moment updates the breathing pacer and guide below.',
            classes: 'choices moments',
            children: [
              for (final reset in resets)
                ...choice(
                  'moment',
                  'moment-${reset.id}',
                  classes:
                      '${rhythmOf(reset.hapticPattern)} '
                      'times-${reset.hapticPattern.cycles}',
                  isChosen: reset == resets.first,
                  words: [
                    BigTime.seconds(reset.durationSeconds),
                    span([t(reset.title)], classes: 'moment-title'),
                  ],
                ),
            ],
          ),
          div([
            for (final reset in resets)
              Component.element(
                tag: 'input',
                id: 'moment-${reset.id}-run',
                classes:
                    'unseen run ${rhythmOf(reset.hapticPattern)} '
                    'times-${reset.hapticPattern.cycles}',
                attributes: const {'type': 'radio', 'name': 'moment'},
              ),
            div(
              [
                // In the order of `HapticPhase`, between waiting and done.
                for (final (name, words) in [
                  ('ready', 'Whenever you like'),
                  ('in', UiText.breatheIn.text),
                  ('more', UiText.topUp.text),
                  ('out', UiText.breatheOut.text),
                  ('rest', UiText.rest.text),
                  ('done', UiText.pacerDone.text),
                ])
                  span([t(words)], classes: 'word word-$name'),
              ],
              classes: 'words',
              attributes: const {'aria-hidden': 'true'},
            ),
            div([
              const Stone(),
              for (final reset in resets) ...[
                label(
                  const [],
                  htmlFor: 'moment-${reset.id}-run',
                  classes: 'stone-hit',
                  attributes: {'aria-label': 'Start ${reset.title}'},
                ),
                label(
                  const [],
                  htmlFor: 'moment-${reset.id}',
                  classes: 'stone-hit',
                  attributes: {'aria-label': 'Stop ${reset.title}'},
                ),
              ],
            ], classes: 'stage-stone'),
            p([t('Tap stone or press Start')], classes: 'stage-hint'),
            const div(
              [],
              classes: 'breaths',
              attributes: {'aria-hidden': 'true'},
            ),
            for (final reset in resets) ...[
              label(
                [
                  span([
                    const Mark(Glyph.play),
                    t(UiText.startPacer.text),
                  ], classes: 'when-off'),
                ],
                htmlFor: 'moment-${reset.id}-run',
                classes: 'key stage-key',
              ),
              label(
                [
                  span([t('Stop')], classes: 'when-on'),
                  span([t('Back to the start')], classes: 'when-done'),
                ],
                htmlFor: 'moment-${reset.id}',
                classes: 'key stage-key',
              ),
            ],
          ], classes: 'stage'),
          section(
            [for (final reset in resets) _script(reset)],
            classes: 'scripts',
            attributes: const {'aria-label': 'Selected reset guide'},
          ),
        ], classes: 'wall bench'),
      ],
      id: 'resets',
      classes: 'level resets',
    );
  }

  static Component _script(ResetItem reset) => article(
    [
      h3([t(reset.title)]),
      p([t(reset.subtitle)], classes: 'lead'),
      p([t(breathInWords(reset.hapticPattern))], classes: 'stamp'),
      if (reset.audio case final audio?) _audioPlayer(reset, audio),
      details([
        summary([t(UiText.transcript.text), const Mark(Glyph.down)]),
        for (final words in reset.paragraphs) para(words),
      ]),
      p([t(UiText.skepticNote.text)], classes: 'catch-label'),
      para(reset.skepticNote),
      p([
        a([t(UiText.seeStudy.text)], href: reset.citationUrl),
      ]),
    ],
    id: 'reset-${reset.id}',
    classes: 'script',
  );

  static Component _audioPlayer(
    ResetItem reset,
    AudioAsset audio,
  ) => Component.element(
    tag: 'figure',
    children: [
      Component.element(
        tag: 'figcaption',
        children: [
          span([t('Listen to this reset')]),
          span([t(_formatDuration(audio.durationSeconds))], classes: 'stamp'),
        ],
      ),
      Component.element(
        tag: 'audio',
        attributes: {
          'controls': '',
          'preload': 'none',
          'aria-label': 'Listen to ${reset.title}',
        },
        children: [
          Component.element(
            tag: 'source',
            attributes: {'src': Uri.parse(audio.url).path, 'type': 'audio/mp4'},
          ),
        ],
      ),
    ],
  );

  static String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return '$minutes:${remainder.toString().padLeft(2, '0')}';
  }
}

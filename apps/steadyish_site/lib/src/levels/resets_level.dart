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
          div([
            const PaintedTitle([AppCopy.tabResets], paint: 'resets', level: 2),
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
          ], classes: 'sign'),
          para(UiText.resetsLead.text, classes: 'lead'),
          fieldset([
            legend([t('Moments')], classes: 'unseen'),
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
          ], classes: 'choices moments'),
          div([
            const div(
              [Stone()],
              classes: 'stage-stone',
              attributes: {'aria-hidden': 'true'},
            ),
            const div(
              [],
              classes: 'breaths',
              attributes: {'aria-hidden': 'true'},
            ),
            button(
              [
                const Mark(Glyph.play),
                span([t(UiText.startPacer.text)]),
              ],
              type: ButtonType.button,
              classes: 'key stage-key',
              attributes: {
                'aria-pressed': 'false',
                'aria-describedby': 'pacer-cadence',
                'data-state': 'off',
                'data-label-off': UiText.startPacer.text,
                'data-label-on': 'Stop',
                'data-label-done': 'Back to the start',
              },
            ),
            const div(
              [],
              id: 'pacer-status',
              classes: 'unseen',
              attributes: {
                'role': 'status',
                'aria-live': 'polite',
                'aria-atomic': 'true',
              },
            ),
            p(
              [t(breathInWords(resets.first.hapticPattern))],
              id: 'pacer-cadence',
              classes: 'unseen',
            ),
          ], classes: 'stage'),
          div([for (final reset in resets) _script(reset)], classes: 'scripts'),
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
}

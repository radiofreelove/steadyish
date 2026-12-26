import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/dossier.dart';
import '../components/marks.dart';
import '../components/message.dart';
import '../markup.dart';

/// The question at the top of the site. The answer paints the whole page.
final class Ask extends StatelessComponent {
  /// Answers with something from [edition].
  const Ask(this.edition);

  /// Where the answers come from.
  final Edition edition;

  @override
  Component build(BuildContext context) {
    final program = edition.lifelines.reduce(
      (best, next) => next.applyMinutes < best.applyMinutes ? next : best,
    );
    final reset = shortestFirst(edition.resets).first;
    final script = edition.shieldScripts.firstWhere(
      (script) => script.id == 'update-still-waiting',
      orElse: () => edition.shieldScripts.first,
    );
    return section([
      const PaintedTitle(['Got a', 'minute?'], paint: 'ask'),
      para(AppCopy.tagline, classes: 'lead'),
      div([
        choiceGroup(
          label: [t('The time you have')],
          noteId: 'ask-note',
          note: 'Choosing an option updates the suggested step below.',
          classes: 'choices ask-keys',
          children: [
            ..._answerKey(
              'lifelines',
              BigTime.minutes(program.applyMinutes, isOnPlate: true),
              'Apply for something real',
              isChosen: true,
            ),
            ..._answerKey(
              'resets',
              BigTime.seconds(reset.durationSeconds, isOnPlate: true),
              'Get your shoulders down',
            ),
            ..._answerKey(
              'shield',
              BigTime.minutes(0, isOnPlate: true),
              'Not even. Send a text and be done',
            ),
          ],
        ),
        section(
          [
            div([
              Dossier.brief(program, heading: 2),
              p([
                a([
                  t('All ${edition.lifelines.length} programs'),
                ], href: '#lifelines'),
              ], classes: 'onward'),
            ], classes: 'answer answer-lifelines'),
            div([
              article([
                BigTime.seconds(reset.durationSeconds, isOnPlate: true),
                div([
                  h2([t(reset.title)]),
                  p([t(reset.subtitle)], classes: 'dossier-line'),
                  para(reset.paragraphs.first),
                ], classes: 'dossier-body'),
                div([
                  a(
                    [t('Breathe with the stone')],
                    href: '#resets',
                    classes: 'key',
                  ),
                ], classes: 'dossier-foot'),
              ], classes: 'slab dossier'),
            ], classes: 'answer answer-resets'),
            div([
              article([
                div([
                  h2([t(script.title)]),
                  p([t(script.promptHint)], classes: 'dossier-line'),
                  Message(script.body),
                ], classes: 'dossier-body'),
                div([
                  a(
                    [t('All ${edition.shieldScripts.length} texts')],
                    href: '#shield',
                    classes: 'key',
                  ),
                ], classes: 'dossier-foot'),
              ], classes: 'slab dossier'),
            ], classes: 'answer answer-shield'),
          ],
          classes: 'answers',
          attributes: const {'aria-label': 'Suggested first step'},
        ),
        div([
          para(
            'Someone you love is in cancer treatment, and you are the one '
            'holding the parking stub, the insurance card and the group '
            'chat. This is for you. It costs nothing and asks for no account.',
          ),
          fieldset([
            legend([t(UiText.light.text)], classes: 'unseen'),
            for (final (id, words) in [
              ('device', UiText.matchDevice.text),
              ('daylight', PaletteId.daylight.label),
              ('evening', PaletteId.evening.label),
            ])
              ...choice(
                'light',
                'light-$id',
                words: [t(words)],
                isChosen: id == 'device',
              ),
          ], classes: 'choices lights'),
        ], classes: 'ask-about'),
      ], classes: 'ask-grid'),
    ], classes: 'wall ask');
  }

  static List<Component> _answerKey(
    String zone,
    BigTime time,
    String words, {
    bool isChosen = false,
  }) => choice(
    'ask',
    'ask-$zone',
    classes: 'paint-$zone',
    isChosen: isChosen,
    words: [
      time,
      span([t(words)], classes: 'ask-key'),
    ],
  );
}

/// The [resets] by how long they take, so the first is the one to offer.
List<ResetItem> shortestFirst(List<ResetItem> resets) {
  final lengths = {for (final reset in resets) reset.durationSeconds}.toList()
    ..sort();
  return [
    for (final length in lengths)
      for (final reset in resets)
        if (reset.durationSeconds == length) reset,
  ];
}

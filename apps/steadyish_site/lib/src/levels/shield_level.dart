import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/marks.dart';
import '../components/message.dart';
import '../markup.dart';

/// Texts for other people, and five minutes for the two of you.
final class ShieldLevel extends StatelessComponent {
  /// Shows [scripts] and [prompts].
  const ShieldLevel(this.scripts, this.prompts);

  /// The boundary texts.
  final List<ShieldScript> scripts;

  /// The off-topic prompts.
  final List<StillUsPrompt> prompts;

  @override
  Component build(BuildContext context) => section(
    [
      div([
        const PaintedTitle([AppCopy.tabShield], paint: 'shield', level: 2),
        div([
          div([
            para(
              'For the cousin with the detox PDF, the group chat that wants '
              'news by noon, and the manager who needs one line about '
              'Thursday.',
              classes: 'lead',
            ),
            choiceGroup(
              label: [t('Texts by purpose')],
              noteId: 'kinds-note',
              note: 'Choosing a purpose updates the sample texts below.',
              classes: 'choices kinds',
              children: [
                for (final kind in ScriptCategory.values)
                  ...choice(
                    'kind',
                    'kind-${_slug(kind)}',
                    words: [t(kind.label)],
                    isChosen: kind == ScriptCategory.values.first,
                  ),
              ],
            ),
            para(
              'Click a text and all of it is selected, ready to copy. On a '
              'phone, press and hold.',
            ),
          ], classes: 'console-side'),
          for (final kind in ScriptCategory.values)
            section(
              [
                for (final script in scripts)
                  if (script.category == kind)
                    article([
                      h3([t(script.title)]),
                      p([t(script.promptHint)]),
                      Message(script.body),
                    ], classes: 'slab text'),
              ],
              classes: 'texts texts-${_slug(kind)}',
              attributes: {'aria-label': kind.label},
            ),
        ], classes: 'console'),
        div([
          div([
            h3([t(UiText.stillUsTitle.text)], id: 'still-us-heading'),
            para(UiText.stillUsLead.text, classes: 'lead'),
          ]),
          div([
            choiceGroup(
              label: [t('Still us prompts')],
              noteId: 'prompts-note',
              note: 'Choosing a prompt updates the card below.',
              classes: 'choices prompt-choices',
              children: [
                for (final (i, prompt) in prompts.indexed)
                  ...choice(
                    'prompt',
                    'prompt-${prompt.id}',
                    words: [t('${i + 1}')],
                    isChosen: i == 0,
                    attributes: {
                      'aria-label':
                          'Prompt ${i + 1} of ${prompts.length}: '
                          '${prompt.title}',
                    },
                  ),
              ],
            ),
            section(
              [for (final (i, prompt) in prompts.indexed) _prompt(i, prompt)],
              classes: 'prompts',
              attributes: const {'aria-labelledby': 'still-us-heading'},
            ),
          ], classes: 'prompt-deck'),
        ], classes: 'still-us'),
      ], classes: 'wall'),
    ],
    id: 'shield',
    classes: 'level shield',
  );

  /// One prompt card with its position indicator and previous/next controls.
  Component _prompt(int index, StillUsPrompt prompt) {
    final previous = prompts[(index - 1 + prompts.length) % prompts.length];
    final next = prompts[(index + 1) % prompts.length];
    return article(
      [
        div([
          BigTime.minutes(prompt.minutes),
          p([
            t('${index + 1} of ${prompts.length}'),
          ], classes: 'stamp prompt-count'),
        ], classes: 'prompt-head'),
        h4([t(prompt.title)]),
        p([t(prompt.body)]),
        div([
          label(
            [t('Previous')],
            htmlFor: 'prompt-${previous.id}',
            classes: 'key key-quiet',
          ),
          label(
            [t(UiText.anotherPrompt.text)],
            htmlFor: 'prompt-${next.id}',
            classes: 'key',
          ),
        ], classes: 'prompt-foot'),
      ],
      id: 'prompt-card-${prompt.id}',
      classes: 'slab prompt',
    );
  }

  static String _slug(ScriptCategory kind) => kind.wire.replaceAll('_', '-');
}

/// The part of the stylesheet that matches each Still us prompt radio button
/// to its sibling prompt card.
String promptCss(List<StillUsPrompt> prompts) => [
  '/* Written from the prompts in the edition. */',
  '@supports selector(:has(a)) {',
  [
    for (final prompt in prompts)
      '  .still-us:has(#prompt-${prompt.id}:checked) #prompt-card-${prompt.id}',
  ].join(',\n'),
  '  { display: grid; }',
  '}\n',
].join('\n');

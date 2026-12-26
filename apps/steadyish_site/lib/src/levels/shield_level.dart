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
          section(
            [for (final (i, prompt) in prompts.indexed) ..._prompt(i, prompt)],
            classes: 'prompts',
            attributes: const {'aria-labelledby': 'still-us-heading'},
          ),
        ], classes: 'still-us'),
      ], classes: 'wall'),
    ],
    id: 'shield',
    classes: 'level shield',
  );

  /// The key on each card chooses the next one.
  List<Component> _prompt(int index, StillUsPrompt prompt) => [
    Component.element(
      tag: 'input',
      id: 'prompt-${prompt.id}',
      classes: 'unseen',
      attributes: {
        'type': 'radio',
        'name': 'prompt',
        'aria-labelledby': 'about-${prompt.id}',
        if (index == 0) 'checked': '',
      },
    ),
    article([
      BigTime.minutes(prompt.minutes),
      h4([t(prompt.title)], id: 'about-${prompt.id}'),
      p([t(prompt.body)]),
      label(
        [t(UiText.anotherPrompt.text)],
        htmlFor: 'prompt-${prompts[(index + 1) % prompts.length].id}',
        classes: 'key',
      ),
    ], classes: 'slab prompt'),
  ];

  static String _slug(ScriptCategory kind) => kind.wire.replaceAll('_', '-');
}

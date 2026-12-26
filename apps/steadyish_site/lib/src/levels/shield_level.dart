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
            fieldset([
              legend([t('Texts by purpose')], classes: 'unseen'),
              for (final kind in ScriptCategory.values)
                ...choice(
                  'kind',
                  'kind-${_slug(kind)}',
                  words: [t(kind.label)],
                  isChosen: kind == ScriptCategory.values.first,
                ),
            ], classes: 'choices kinds'),
            para(
              'Click a text to select it, or tab to it and press Ctrl+A then '
              'Ctrl+C (Cmd+A then Cmd+C on a Mac). On a phone, press and hold.',
            ),
          ], classes: 'console-side'),
          for (final kind in ScriptCategory.values)
            div([
              for (final script in scripts)
                if (script.category == kind)
                  article([
                    h3([t(script.title)], id: 'script-${script.id}'),
                    p([t(script.promptHint)]),
                    Message(script.body, labelledBy: 'script-${script.id}'),
                  ], classes: 'slab text'),
            ], classes: 'texts texts-${_slug(kind)}'),
        ], classes: 'console'),
        div([
          div([
            h3([t(UiText.stillUsTitle.text)]),
            para(UiText.stillUsLead.text, classes: 'lead'),
          ]),
          fieldset([
            legend([t(UiText.stillUsTitle.text)], classes: 'unseen'),
            for (final (i, prompt) in prompts.indexed) ..._prompt(i, prompt),
          ], classes: 'prompts'),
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

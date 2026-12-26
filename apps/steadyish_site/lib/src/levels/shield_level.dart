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
              'Click a text and all of it is selected, ready to copy. On a '
              'phone, press and hold.',
            ),
          ], classes: 'console-side'),
          for (final kind in ScriptCategory.values)
            div([
              for (final script in scripts)
                if (script.category == kind)
                  article([
                    h3([t(script.title)]),
                    p([t(script.promptHint)]),
                    Message(script.body),
                  ], classes: 'slab text'),
            ], classes: 'texts texts-${_slug(kind)}'),
        ], classes: 'console'),
        div([
          div([
            h3([t(UiText.stillUsTitle.text)]),
            para(UiText.stillUsLead.text, classes: 'lead'),
          ]),
          div([
            for (final (i, prompt) in prompts.indexed) _prompt(i, prompt),
          ], classes: 'prompts'),
        ], classes: 'still-us'),
      ], classes: 'wall'),
    ],
    id: 'shield',
    classes: 'level shield',
  );

  /// The key on each card links to the next one.
  Component _prompt(int index, StillUsPrompt prompt) => article(
    [
      BigTime.minutes(prompt.minutes),
      h4([t(prompt.title)]),
      p([t(prompt.body)]),
      a(
        [t(UiText.anotherPrompt.text)],
        href: '#prompt-${prompts[(index + 1) % prompts.length].id}',
        classes: 'key',
      ),
    ],
    id: 'prompt-${prompt.id}',
    classes: 'slab prompt',
  );

  static String _slug(ScriptCategory kind) => kind.wire.replaceAll('_', '-');
}

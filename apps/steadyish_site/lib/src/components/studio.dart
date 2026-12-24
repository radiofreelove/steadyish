import 'dart:math';

import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../markup.dart';
import 'entry.dart';

/// A working preview of the app, made of radio buttons and CSS.
///
/// A browser without `:has()` shows all three panels, one after another.
final class DeviceStudio extends StatelessComponent {
  /// Fills the preview from [edition].
  const DeviceStudio(this.edition, {required this.note});

  /// Content to show.
  final Edition edition;

  /// A line under the phone.
  final Component note;

  static const _programs = [
    'cleaning-for-a-reason',
    'dollar-for',
    'corporate-angel-network',
  ];

  static const _scripts = [
    'update-no-questions',
    'cures-polite-wall',
    'boundary-no-visitors',
    'boundary-off-topic-night',
  ];

  static const _prompts = ['worst-movies', 'fake-trip-48h', 'dinner-draft'];

  @override
  Component build(BuildContext context) => section(
    [
      div([
        h2([t('Try it here')], id: 'try'),
        _choices('light', 'Light', const {
          'daylight': 'Daylight',
          'evening': 'Evening',
        }, 'light-switch'),
      ], classes: 'studio-head'),
      div([
        div([_lifelines(), _resets(), _shield()], classes: 'screen'),
        _choices('tab', 'Part of the app', const {
          'lifelines': AppCopy.tabLifelines,
          'resets': AppCopy.tabResets,
          'shield': AppCopy.tabShield,
        }, 'dock'),
      ], classes: 'device'),
      note,
    ],
    classes: 'studio',
    attributes: const {'aria-labelledby': 'try'},
  );

  /// A row of radio buttons that starts on the first choice.
  static Component _choices(
    String name,
    String title,
    Map<String, String> choices,
    String classes,
  ) => fieldset([
    legend([t(title)], classes: 'unseen'),
    for (final MapEntry(:key, :value) in choices.entries) ...[
      Component.element(
        tag: 'input',
        id: '$name-$key',
        classes: 'unseen',
        attributes: {
          'type': 'radio',
          'name': name,
          if (key == choices.keys.first) 'checked': '',
        },
      ),
      label([t(value)], htmlFor: '$name-$key'),
    ],
  ], classes: classes);

  Component _lifelines() => div([
    h3([t(AppCopy.tabLifelines)]),
    para(UiText.lifelinesLead.text, classes: 'panel-lead'),
    for (final id in _programs)
      for (final program in edition.lifelines)
        if (program.id == id) ProgramEntry.brief(program),
  ], classes: 'panel panel-lifelines');

  Component _resets() {
    final reset = edition.resets.first;
    final pattern = reset.hapticPattern;
    String seconds(int ms) =>
        ms % 1000 == 0 ? '${ms ~/ 1000}' : (ms / 1000).toStringAsFixed(1);
    return div([
      h3([t(reset.title)]),
      para(reset.subtitle, classes: 'panel-lead'),
      Component.element(
        tag: 'input',
        id: 'breathe',
        classes: 'unseen',
        attributes: const {'type': 'checkbox'},
      ),
      label(
        [
          RawText(
            '<svg class="ring" aria-hidden="true" viewBox="0 0 320 320">'
            '<circle class="ring-track" cx="160" cy="160" r="142"/>'
            '<circle class="ring-fill" cx="160" cy="160" r="142" '
            'pathLength="1000"/>'
            '<path class="ring-marks" d="${_marks(pattern)}"/>'
            '<circle class="ring-bubble" cx="160" cy="18" r="9"/>'
            '</svg>',
          ),
          span([
            span([t('Start')], classes: 'stone-start'),
            span([t('Stop')], classes: 'stone-stop'),
          ], classes: 'stone'),
        ],
        htmlFor: 'breathe',
        classes: 'pocket',
      ),
      p(
        [
          for (final (word, classes) in [
            (UiText.breatheIn, 'word word-in'),
            (UiText.topUp, 'word word-more'),
            (UiText.breatheOut, 'word word-out'),
            (UiText.rest, 'word word-rest'),
          ])
            span([t(word.text)], classes: classes),
        ],
        classes: 'words',
        attributes: const {'aria-hidden': 'true'},
      ),
      para(
        'In for ${seconds(pattern.inhaleMs)} seconds, a little more for '
        '${seconds(pattern.topUpInhaleMs)}, out for '
        '${seconds(pattern.exhaleMs)}, rest for ${seconds(pattern.pauseMs)}. '
        '${pattern.cycles} breaths. On an iPhone you feel it under your thumb '
        'instead, with no sound.',
        classes: 'steps',
      ),
      div([
        p([t(UiText.skepticNote.text)], classes: 'catch-label'),
        p([t(reset.skepticNote)]),
      ], classes: 'catch'),
      details([
        summary([t(UiText.transcript.text)]),
        div([
          for (final paragraph in reset.transcript.split('\n\n'))
            para(paragraph),
        ], classes: 'transcript'),
      ]),
    ], classes: 'panel panel-resets');
  }

  /// A tick on the ring wherever one part of the breath ends.
  static String _marks(HapticPattern pattern) {
    final out = StringBuffer();
    var ms = 0;
    for (final part in [
      0,
      pattern.inhaleMs,
      pattern.topUpInhaleMs,
      pattern.exhaleMs,
    ]) {
      ms += part;
      final angle = 2 * pi * ms / pattern.cycleMs;
      String point(int radius) =>
          '${(160 + radius * sin(angle)).toStringAsFixed(1)} '
          '${(160 - radius * cos(angle)).toStringAsFixed(1)}';
      out.write('M${point(154)}L${point(130)}');
    }
    return '$out';
  }

  Component _shield() => div([
    h3([t(AppCopy.tabShield)]),
    para(
      'Click or tap a text once to select all of it, then copy.',
      classes: 'panel-lead',
    ),
    for (final id in _scripts)
      for (final script in edition.shieldScripts)
        if (script.id == id)
          details(
            [
              summary([t(script.title)]),
              p([t(script.body)], classes: 'script-text'),
            ],
            open: id == _scripts.first,
            attributes: const {'name': 'script', 'data-quoted': ''},
          ),
    h4([t(UiText.stillUsTitle.text)]),
    para(UiText.stillUsLead.text, classes: 'panel-lead'),
    for (final id in _prompts)
      for (final prompt in edition.stillUsPrompts)
        if (prompt.id == id)
          details(
            [
              summary([t(prompt.title)]),
              p([t(prompt.body)], classes: 'prompt-text'),
            ],
            attributes: const {'name': 'prompt'},
          ),
  ], classes: 'panel panel-shield');
}

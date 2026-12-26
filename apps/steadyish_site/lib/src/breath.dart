import 'package:steadyish_core/steadyish_core.dart';

/// Class of a moment's radio button. Moments that breathe alike share it.
String rhythmOf(HapticPattern pattern) => [
  'breath',
  pattern.inhaleMs,
  pattern.topUpInhaleMs,
  pattern.exhaleMs,
  pattern.pauseMs,
].join('-');

/// The rhythm for somebody who only reads: `In for 4 seconds, out for 6, rest
/// for 2.`
String breathInWords(HapticPattern pattern) {
  final parts = [
    ('in for', pattern.inhaleMs),
    ('a little more for', pattern.topUpInhaleMs),
    ('out for', pattern.exhaleMs),
    ('rest for', pattern.pauseMs),
  ].where((part) => part.$2 > 0);
  final words = [
    for (final (i, (name, ms)) in parts.indexed)
      '$name ${_seconds(ms)}${i == 0 ? ' seconds' : ''}',
  ].join(', ');
  return '${words[0].toUpperCase()}${words.substring(1)}.';
}

String _seconds(int ms) => ms % 1000 == 0 ? '${ms ~/ 1000}' : '${ms / 1000}';

/// The part of the stylesheet that knows the [resets]: one set of keyframes
/// for each rhythm, and which moment belongs to which text.
String breathCss(List<ResetItem> resets) {
  final patterns = {
    for (final reset in resets)
      rhythmOf(reset.hapticPattern): reset.hapticPattern,
  };
  final counts = {
    for (final reset in resets) reset.hapticPattern.cycles,
  }.toList()..sort();
  return [
    '/* Written from the resets in the edition. */',
    for (final MapEntry(key: name, value: pattern) in patterns.entries) ...[
      _keyframes(name, pattern),
      '.bench:has(.$name:checked) {\n'
          '  --rhythm: $name;\n'
          '  --breath: ${pattern.cycleMs}ms;\n'
          '}',
    ],
    for (final count in counts)
      '.bench:has(.times-$count:checked) { --breaths: $count; }',
    [
      for (final reset in resets) ...[
        '.bench:has(#moment-${reset.id}:checked) #reset-${reset.id}',
        '.bench:has(#moment-${reset.id}-run:checked) #reset-${reset.id}',
      ],
    ].join(',\n'),
    '{ display: grid; }',
    [
      for (final reset in resets) ...[
        '.bench:has(#moment-${reset.id}:checked) '
            '.stage [for="moment-${reset.id}-run"]',
        '.bench:has(#moment-${reset.id}-run:checked) '
            '.stage [for="moment-${reset.id}"]',
      ],
    ].join(',\n'),
    '{ display: grid; }',
    [
      for (final reset in resets)
        '.bench:has(#moment-${reset.id}-run:checked) '
            '.moments > label[for="moment-${reset.id}"]',
    ].join(',\n'),
    '{\n'
        '  --face: var(--key);\n'
        '  --lit: var(--key-lit);\n'
        '  --thick: var(--key-thick);\n'
        '  background: var(--face);\n'
        '  box-shadow:\n'
        '    inset 0 2px 0 color-mix(in srgb, var(--thick) 55%, transparent),\n'
        '    0 1px 0 var(--thick);\n'
        '  color: var(--key-text);\n'
        '  translate: 0 var(--size-key-travel);\n'
        '}',
    [
      for (final reset in resets)
        '.bench:has(#moment-${reset.id}-run:checked) '
            '.moments > label[for="moment-${reset.id}"] .time',
    ].join(',\n'),
    '{ color: inherit; }\n',
  ].join('\n');
}

/// Follows `PacerFrame`: how full the lungs are, and which word is up.
String _keyframes(String name, HapticPattern pattern) {
  final out = StringBuffer('@keyframes $name {\n');
  var start = 0;
  for (final (phase, ms) in [
    (HapticPhase.inhale, pattern.inhaleMs),
    (HapticPhase.topUp, pattern.topUpInhaleMs),
    (HapticPhase.exhale, pattern.exhaleMs),
    (HapticPhase.pause, pattern.pauseMs),
  ]) {
    if (ms == 0) continue;
    final at = start * 100 / pattern.cycleMs;
    final full = PacerFrame.at(pattern, start).fullnessMilli / 1000;
    if (start > 0) {
      // The word changes at once, while the stone glides.
      out.writeln(
        '  ${_short(at - 0.01)}% { --word: ${_before(pattern, start)}; }',
      );
    }
    out.writeln(
      '  ${_short(at)}% { --full: ${_short(full)}; --word: ${phase.index}; '
      'animation-timing-function: cubic-bezier(0.3333, 0, 0.6667, 1); }',
    );
    start += ms;
  }
  out
    ..writeln('  100% { --full: 0; --word: ${HapticPhase.pause.index}; }')
    ..write('}');
  return '$out';
}

int _before(HapticPattern pattern, int ms) =>
    PacerFrame.at(pattern, ms - 1).phase.index;

/// A number without needless zeros.
String _short(double value) =>
    value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

/// The only thing that writes to the public build log.
///
/// It prints names, numbers and counts. A value with a space in it cannot get
/// through, so no draft, page text or reader message can leak by accident.
final class RunLog {
  /// Creates a log that hands each line to a writer. Any of [secrets] is
  /// blanked out wherever it turns up.
  RunLog(this._write, {Iterable<String> secrets = const []})
    : _secrets = [
        for (final s in secrets)
          if (s.length >= 8) s,
      ];

  final void Function(String line) _write;
  final List<String> _secrets;

  static final _token = RegExp(r'^[A-Za-z0-9@$][\w@$.:/+=,-]{0,159}$');

  /// Writes one line: the name of the event, then its facts.
  void event(String name, [Map<String, Object> facts = const {}]) => _write(
    [
      name,
      for (final MapEntry(:key, :value) in facts.entries)
        '$key=${_safe(value)}',
    ].join(' '),
  );

  /// Prints a sentence that the program itself wrote. Never pass a reply, a
  /// draft or page text here.
  void say(String ownWords) =>
      _write(_secrets.any(ownWords.contains) ? '(withheld)' : ownWords);

  String _safe(Object value) {
    final text = switch (value) {
      Enum(:final name) => name,
      int() || bool() => '$value',
      String() when _token.hasMatch(value) => value,
      _ => '(withheld)',
    };
    return _secrets.any(text.contains) ? '(withheld)' : text;
  }
}

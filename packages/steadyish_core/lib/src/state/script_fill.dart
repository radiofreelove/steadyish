/// A blank the reader can fill in a boundary text.
enum ScriptToken {
  /// Who the text goes to.
  name('name', '[Name]'),

  /// Who shares updates for you.
  helper('helper', '[Helper]'),

  /// The person in treatment.
  partner('partner', '[Partner]'),

  /// A day of the week.
  day('day', '[Day]');

  const ScriptToken(this.wire, this.placeholder);

  /// Name used in storage and test vectors.
  final String wire;

  /// How the blank looks inside a text.
  final String placeholder;
}

/// A run of text, or one blank.
final class ScriptPiece {
  /// Creates a piece.
  const ScriptPiece(this.text, {this.token, this.filled = false});

  /// Text to show.
  final String text;

  /// The blank this piece stands for, or null for ordinary text.
  final ScriptToken? token;

  /// Whether the reader filled the blank.
  final bool filled;
}

/// A boundary text after filling.
final class FilledScript {
  /// Creates a filled text.
  const FilledScript({required this.pieces, required this.missing});

  /// The text in order, cut at each blank.
  final List<ScriptPiece> pieces;

  /// Blanks still empty, in the order they first appear.
  final List<ScriptToken> missing;

  /// The whole text, ready to copy.
  String get text => pieces.map((p) => p.text).join();
}

/// Fills boundary texts on the device. Nothing here is ever sent anywhere.
abstract final class ScriptFill {
  /// Longest value kept, in Unicode scalars.
  static const maxValueScalars = 40;

  static final _token = RegExp(r'\[(?:Name|Helper|Partner|Day)\]');

  /// Replaces each blank once. A blank with no value stays as it is, so the
  /// reader can see it.
  static FilledScript fill(String body, Map<ScriptToken, String> values) {
    final cleaned = {
      for (final entry in values.entries) entry.key: clean(entry.value),
    };
    final pieces = <ScriptPiece>[];
    final missing = <ScriptToken>[];
    var end = 0;
    for (final match in _token.allMatches(body)) {
      if (match.start > end) {
        pieces.add(ScriptPiece(body.substring(end, match.start)));
      }
      final token = ScriptToken.values.firstWhere(
        (t) => t.placeholder == match[0],
      );
      final value = cleaned[token] ?? '';
      if (value.isEmpty && !missing.contains(token)) missing.add(token);
      pieces.add(
        ScriptPiece(
          value.isEmpty ? token.placeholder : value,
          token: token,
          filled: value.isNotEmpty,
        ),
      );
      end = match.end;
    }
    if (end < body.length) pieces.add(ScriptPiece(body.substring(end)));
    return FilledScript(pieces: pieces, missing: missing);
  }

  /// Folds spaces, drops invisible characters and trims to
  /// [maxValueScalars].
  static String clean(String value) {
    final folded = singleLine(value).trim().replaceAll(RegExp(' {2,}'), ' ');
    final scalars = folded.runes.take(maxValueScalars).toList();
    while (scalars.isNotEmpty &&
        (scalars.last == 0x200D || scalars.last == 0x20)) {
      scalars.removeLast();
    }
    return String.fromCharCodes(scalars);
  }

  /// Cuts [value] down to one safe line of at most [maxValueScalars] scalars.
  /// Spaces at the end survive, so typing feels normal.
  static String clipFill(String value) =>
      String.fromCharCodes(singleLine(value).runes.take(maxValueScalars));

  /// Turns any kind of white space into a plain space and drops control,
  /// zero-width and text-direction characters.
  static String singleLine(String value) {
    final out = <int>[];
    for (final c in value.runes) {
      if (_isSpace(c)) {
        out.add(0x20);
      } else if (!_isInvisible(c)) {
        out.add(c);
      }
    }
    return String.fromCharCodes(out);
  }

  static bool _isSpace(int c) =>
      (c >= 0x09 && c <= 0x0D) ||
      c == 0x20 ||
      c == 0x85 ||
      c == 0xA0 ||
      c == 0x1680 ||
      (c >= 0x2000 && c <= 0x200A) ||
      c == 0x2028 ||
      c == 0x2029 ||
      c == 0x202F ||
      c == 0x205F ||
      c == 0x3000;

  // Joiners U+200C and U+200D stay: some scripts and emoji need them.
  static bool _isInvisible(int c) =>
      c < 0x20 ||
      (c >= 0x7F && c <= 0x9F) ||
      c == 0xAD ||
      c == 0x200B ||
      c == 0x200E ||
      c == 0x200F ||
      (c >= 0x202A && c <= 0x202E) ||
      (c >= 0x2060 && c <= 0x2069) ||
      c == 0xFEFF;
}

/// Word, sentence and reading-level counts.
abstract final class TextMetrics {
  static final RegExp _word = RegExp(r"[A-Za-z0-9$%][A-Za-z0-9$%'.,:/&-]*");

  /// Counts words. A hyphenated word counts once.
  static int wordCount(String text) => _word.allMatches(text).length;

  /// Counts sentences, with a minimum of one.
  static int sentenceCount(String text) {
    final count = RegExp(r'[.?!:](?=\s|$)|\n+').allMatches(text.trim()).length;
    final endsOpen = !RegExp(r'[.?!:]\s*$').hasMatch(text.trim());
    final total = count + (endsOpen ? 1 : 0);
    return total < 1 ? 1 : total;
  }

  /// Estimates syllables in one English word.
  static int syllables(String raw) {
    final word = raw.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
    if (word.isEmpty) return 1;
    if (word.length <= 3) return 1;
    var trimmed = word
        .replaceFirst(RegExp(r'(?:[^laeiouy]es|[^dt]ed|[^laeiouy]e)$'), '')
        .replaceFirst(RegExp('^y'), '');
    if (trimmed.isEmpty) trimmed = word;
    final groups = RegExp('[aeiouy]{1,2}').allMatches(trimmed).length;
    return groups < 1 ? 1 : groups;
  }

  /// Flesch-Kincaid grade level.
  ///
  /// [properNames] are left out first, because a program's own name should
  /// not count against the sentence that explains it.
  static double fleschKincaidGrade(
    String text, {
    Iterable<String> properNames = const [],
  }) {
    var body = text;
    for (final name in properNames) {
      if (name.trim().isNotEmpty) body = body.replaceAll(name, 'it');
    }
    final words = _word.allMatches(body).map((m) => m[0]!).toList();
    if (words.isEmpty) return 0;
    var syllableTotal = 0;
    for (final word in words) {
      for (final part in word.split('-')) {
        syllableTotal += syllables(part);
      }
    }
    return 0.39 * (words.length / sentenceCount(body)) +
        11.8 * (syllableTotal / words.length) -
        15.59;
  }
}

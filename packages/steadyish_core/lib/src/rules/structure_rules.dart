import 'findings.dart';
import 'text_metrics.dart';

/// Rules 13 to 22: shape, length and reading level.
abstract final class StructureRules {
  /// Highest reading grade allowed in body text.
  static const maxReadingGrade = 9.0;

  /// Shortest spoken script, in words.
  static const minTranscriptWords = 120;

  /// Longest spoken script, in words.
  static const maxTranscriptWords = 450;

  /// Rule 13.
  static List<Finding> checkRequired(Map<String, String> fields) => [
    for (final MapEntry(:key, :value) in fields.entries)
      if (value.trim().isEmpty)
        Finding(RuleId.requiredField, field: key, detail: 'is empty'),
  ];

  /// Rule 14.
  static List<Finding> checkHttps(String field, String url) {
    final uri = Uri.tryParse(url);
    final ok =
        uri != null &&
        uri.scheme == 'https' &&
        uri.host.contains('.') &&
        uri.userInfo.isEmpty;
    return [
      if (!ok)
        Finding(RuleId.urlHttpsOnly, field: field, detail: 'not plain https'),
    ];
  }

  /// Rules 16 and 17, or any other set of word limits.
  static List<Finding> checkWordLimits(
    RuleId rule,
    Map<String, (String text, int limit)> fields,
  ) => [
    for (final MapEntry(key: field, value: (text, limit)) in fields.entries)
      if (TextMetrics.wordCount(text) > limit)
        Finding(
          rule,
          field: field,
          detail: '${TextMetrics.wordCount(text)} words, limit $limit',
        ),
  ];

  /// Rule 18.
  static List<Finding> checkTranscript(String transcript) {
    final count = TextMetrics.wordCount(transcript);
    return [
      if (count < minTranscriptWords || count > maxTranscriptWords)
        Finding(
          RuleId.resetScriptWordLimit,
          field: 'transcript',
          detail:
              '$count words, allowed $minTranscriptWords to $maxTranscriptWords',
        ),
    ];
  }

  /// Rule 19.
  static List<Finding> checkTakeawayCount(int count) => [
    if (count < 2 || count > 3)
      Finding(
        RuleId.takeawayCount,
        field: 'key_takeaways',
        detail: '$count, allowed 2 or 3',
      ),
  ];

  /// Rule 20.
  static List<Finding> checkReadability(
    String text, {
    String field = 'body',
    Iterable<String> properNames = const [],
  }) {
    final grade = TextMetrics.fleschKincaidGrade(
      text,
      properNames: properNames,
    );
    return [
      if (grade > maxReadingGrade)
        Finding(
          RuleId.readabilityCeiling,
          field: field,
          detail: 'grade ${grade.toStringAsFixed(1)}, limit $maxReadingGrade',
        ),
    ];
  }

  static final _emptyCatch = RegExp(
    r'^\s*(?:there(?:\s+is|\s*'
    "'"
    r's)\s+)?(?:no(?:ne|\s+(?:real\s+)?catch(?:es)?|thing)?|n/a)\b[\s.]*$',
    caseSensitive: false,
  );

  /// Rule 21. A catch must be a real sentence, not a shrug.
  static List<Finding> checkCatch(String? theCatch) => [
    if (theCatch == null ||
        _emptyCatch.hasMatch(theCatch) ||
        TextMetrics.wordCount(theCatch) < 4)
      const Finding(
        RuleId.mandatoryCatchPresent,
        field: 'the_catch',
        detail: 'no real limit stated',
      ),
  ];

  /// Rule 22.
  static List<Finding> checkTriage({
    required int urgent,
    required int delegated,
    required int dropped,
  }) => [
    if (urgent > 2 || delegated > 1 || dropped > 1)
      Finding(
        RuleId.triageCapExceeded,
        field: 'two_things',
        detail: '$urgent urgent, $delegated handed off, $dropped dropped',
      ),
  ];
}

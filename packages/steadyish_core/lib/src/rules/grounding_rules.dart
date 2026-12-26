import '../enums/wire_enums.dart';
import 'findings.dart';
import 'patterns.dart';
import 'source_rules.dart';

/// Pre-parsed view of source text reused across grounding checks on one card.
final class PreparedGroundingSource {
  /// Prepares [sourceText] for repeated grounding checks.
  PreparedGroundingSource(this.sourceText);

  /// The raw source text being checked against.
  final String sourceText;

  late final Set<String> _numbers = GroundingRules.numbersIn(sourceText);
  String? _squashed;
  final Map<String, bool> _outcomeMatches = {};

  String get _squashedText => _squashed ??= GroundingRules._squash(sourceText);

  bool _hasOutcome(String name, RegExp pattern) =>
      _outcomeMatches.putIfAbsent(name, () => pattern.hasMatch(sourceText));
}

/// Rules 41 to 47: the text may only say what the source says.
abstract final class GroundingRules {
  static const _numberWords = {
    'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, //
    'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12,
    'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16,
    'seventeen': 17, 'eighteen': 18, 'nineteen': 19, 'twenty': 20,
    'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70,
    'eighty': 80, 'ninety': 90, 'hundred': 100, 'thousand': 1000,
    'dozen': 12, 'half': 50, 'twice': 2,
  };

  static final _digits = RegExp(
    r'(?<![\w.])\$?(\d{1,3}(?:,\d{3})+|\d+)(\.\d+)?(s\b)?',
  );
  static final _trailingZeros = RegExp(r'\.0+$');
  static final _asciiWords = RegExp(r'[a-z]+');

  /// Every number in [text], written one way.
  ///
  /// Decades such as "40s", the word "one", and 988 are left out, because they
  /// are not claims about the source.
  static Set<String> numbersIn(String text) {
    final out = <String>{};
    for (final m in _digits.allMatches(text)) {
      if (m[3] != null) continue;
      final value = '${m[1]!.replaceAll(',', '')}${m[2] ?? ''}'.replaceFirst(
        _trailingZeros,
        '',
      );
      if (value != '1' && value != '988') out.add(value);
    }
    for (final m in _asciiWords.allMatches(text.toLowerCase())) {
      final value = _numberWords[m[0]];
      if (value != null) out.add('$value');
    }
    return out;
  }

  /// Rule 41. [alsoAllowed] covers facts from metadata, such as the year.
  ///
  /// Pass [preparedSource] built from [sourceText] to reuse parsed source
  /// numbers across fields.
  static List<Finding> checkNumbers({
    required String field,
    required String claim,
    required String sourceText,
    Set<String> alsoAllowed = const {},
    PreparedGroundingSource? preparedSource,
  }) {
    final sourceNumbers = preparedSource?._numbers ?? numbersIn(sourceText);
    return [
      for (final number in numbersIn(claim))
        if (!sourceNumbers.contains(number) && !alsoAllowed.contains(number))
          Finding(RuleId.numberNotInSource, field: field, detail: number),
    ];
  }

  static final _overclaim = RegExp(
    r'\b(?:every(?:one|body)\s+qualif(?:ies|y)|any(?:one|body)\s+(?:qualifies|can\s+(?:get|apply|use))'
    r'|all\s+(?:families|caregivers|patients|partners)\s+qualify|no\s+strings(?:\s+attached)?'
    r'|guaranteed|unlimited|always\s+(?:free|open)|no\s+limits?)\b',
    caseSensitive: false,
  );
  static final _free = RegExp(r'\bfree\b', caseSensitive: false);
  static final _limit = RegExp(
    r'\b(?:income|poverty|ages?\s+\d+|aged|years\s+old|between\s+\d+\s+and\s+\d+|under\s+\d+|over\s+\d+'
    r'|must\s+(?:be|have|live)|eligib\w*|qualif\w*|while\s+funds?\s+last|limited|wait\s?list|only\s+(?:if|for|in)'
    r'|depends?|limit|cap(?:ped)?|up\s+to|requires?)\b',
    caseSensitive: false,
  );

  /// Rule 42.
  static List<Finding> checkEligibility({
    required String claim,
    required String sourceText,
    String field = 'text',
  }) {
    if (!_limit.hasMatch(sourceText)) return const [];
    final over = _overclaim.firstMatch(claim);
    if (over != null) {
      return [
        Finding(
          RuleId.eligibilityOverclaim,
          field: field,
          detail: '"${over[0]}" but the source sets limits',
        ),
      ];
    }
    return [
      if (_free.hasMatch(claim) && !_limit.hasMatch(claim))
        Finding(
          RuleId.eligibilityOverclaim,
          field: field,
          detail: '"free" with no mention of the limits',
        ),
    ];
  }

  static final _relative = RegExp(
    r'\b\d+(?:\.\d+)?\s?(?:%|percent)\s+(?:lower|higher|less|more|fewer|better|worse|drop|reduction|increase|decrease|improvement|faster)'
    r'|\b(?:lower|higher|reduced|increased|improved|cut|dropped|fell|rose)\s+(?:\w+\s+){0,3}by\s+\d+(?:\.\d+)?\s?(?:%|percent)'
    r'|\b(?:doubled|halved|tripled|twice\s+as)\b',
    caseSensitive: false,
  );
  static final _absolute = RegExp(
    r'\bfrom\s+\$?[\d.,]+%?\s+(?:points?\s+)?to\s+\$?[\d.,]+|\b\d+\s+(?:out\s+)?of\s+(?:every\s+)?\d+\b|\b\d+(?:\.\d+)?\s+points?\b',
    caseSensitive: false,
  );

  /// Rule 43.
  static List<Finding> checkAbsoluteMeasure(String claim) {
    final match = _relative.firstMatch(claim);
    return [
      if (match != null && !_absolute.hasMatch(claim))
        Finding(
          RuleId.absoluteMeasureMissing,
          field: 'card',
          detail: '"${match[0]}" needs the actual numbers',
        ),
    ];
  }

  static final _effect = RegExp(
    r'\b(?:improv\w*|lower\w*|reduc\w*|eas(?:e|ed|es|ing)|cuts?|boost\w*|lift\w*|help\w*|fell|drop\w*|rais\w*|increas\w*|better|fewer|less|calm\w*|prevent\w*)\b',
    caseSensitive: false,
  );
  static final Map<String, RegExp> _outcomes = {
    for (final MapEntry(:key, :value) in const {
      'sleep': 'sleep|insomnia',
      'anxiety': r'anxi\w*|scanxiety',
      'depression': r'depress\w*',
      'mood': r'mood|positive\s+affect',
      'burden': 'burden',
      'fatigue': 'fatigue|exhaustion|tiredness',
      'pain': 'pain',
      'survival': r'surviv\w*|live\s+longer',
      'loneliness': r'lonel\w*|isolation',
      'heart rate': r'heart\s+rate|blood\s+pressure',
      'quality of life': r'quality\s+of\s+life|well-?being',
      'grief': r'grie(?:f|v\w*)',
      'costs': r'costs?|out-of-pocket|financial\s+toxicity',
    }.entries)
      key: RegExp('\\b(?:$value)\\b', caseSensitive: false),
  };

  static final _sentenceBreak = RegExp(r'(?<=[.?])\s+');

  /// Rule 44. Looks only at sentences that claim an effect.
  ///
  /// Pass [preparedSource] built from [sourceText] to reuse outcome matches
  /// across fields.
  static List<Finding> checkEndpoints({
    required String field,
    required String claim,
    required String sourceText,
    PreparedGroundingSource? preparedSource,
  }) {
    final out = <Finding>[];
    var prepared = preparedSource;
    for (final sentence in claim.split(_sentenceBreak)) {
      if (!_effect.hasMatch(sentence)) continue;
      for (final MapEntry(key: name, value: pattern) in _outcomes.entries) {
        if (pattern.hasMatch(sentence)) {
          final sourceHasOutcome = (prepared ??= PreparedGroundingSource(
            sourceText,
          ))._hasOutcome(name, pattern);
          if (!sourceHasOutcome) {
            out.add(
              Finding(
                RuleId.endpointMismatch,
                field: field,
                detail: '$name is not in the source',
              ),
            );
          }
        }
      }
    }
    return out;
  }

  static final _caregivers = RegExp(
    r'\b(?:caregiv\w*|care\s+partners?|spous\w*|partners?|couples?|dyad\w*|family\s+members?)\b',
    caseSensitive: false,
  );
  static final _populationNote = RegExp(
    r'\b(?:not|no|rather\s+than|instead\s+of)\b[^.]{0,60}\b(?:caregivers?|partners?|spouses?)\b'
    r'|\bhealthy\s+(?:adults?|volunteers?|people)\b|\b(?:college|university)\s+students\b|\bundergraduates?\b',
    caseSensitive: false,
  );

  /// Rule 45.
  static List<Finding> checkPopulation({
    required String claim,
    required SourceCandidate source,
  }) {
    final research =
        source.kind == SourceKind.study || source.kind == SourceKind.review;
    final enrolledCaregivers = _caregivers.hasMatch(
      '${source.title}\n${source.text}',
    );
    return [
      if (research && !enrolledCaregivers && !_populationNote.hasMatch(claim))
        const Finding(
          RuleId.studyPopulationHonesty,
          field: 'card',
          detail: 'the study did not enroll caregivers and the card is silent',
        ),
    ];
  }

  static final _whitespace = RegExp(r'\s+');
  static final _trailingPunct = RegExp(r'[.,]$');
  static final _quotedPhrase = RegExp('"([^"]+)"');

  static String _squash(String s) =>
      s.toLowerCase().replaceAll(_whitespace, ' ').trim();

  /// Whether [quote] stands in [sourceText] word for word.
  ///
  /// Letter case, spacing, and a closing period or comma do not count. Pass
  /// [preparedSource] built from [sourceText] to reuse normalized source text.
  static bool isQuoted(
    String quote,
    String sourceText, {
    PreparedGroundingSource? preparedSource,
  }) {
    final words = _squash(quote).replaceFirst(_trailingPunct, '');
    if (words.isEmpty) return false;
    final haystack = preparedSource?._squashedText ?? _squash(sourceText);
    return haystack.contains(words);
  }

  /// Rule 46.
  ///
  /// Pass [preparedSource] built from [sourceText] to reuse normalized source
  /// text across quoted phrases and fields.
  static List<Finding> checkQuotes({
    required String field,
    required String claim,
    required String sourceText,
    PreparedGroundingSource? preparedSource,
  }) {
    var prepared = preparedSource;
    return [
      for (final m in _quotedPhrase.allMatches(claim))
        if (!isQuoted(
          m[1]!,
          sourceText,
          preparedSource: prepared ??= PreparedGroundingSource(sourceText),
        ))
          Finding(
            RuleId.verbatimQuoteUnmatched,
            field: field,
            detail: 'quoted words are not in the source',
          ),
    ];
  }

  /// Rule 47.
  static List<Finding> checkLiveStatus({
    required LiveStatus status,
    required String pageText,
    RegExp? closedPattern,
  }) => [
    if (status == LiveStatus.open &&
        (closedPattern ?? GrantPatterns.closed).hasMatch(pageText))
      const Finding(
        RuleId.liveStatusContradiction,
        field: 'live_status',
        detail: 'marked open while the page says closed',
      ),
  ];
}

import 'findings.dart';
import 'patterns.dart';

/// Rules 23 to 40, which need nothing but the text itself.
abstract final class ToneRules {
  static final _typographyGate = RegExp(
    '${TonePatterns.longDash.pattern}'
    '|${TonePatterns.curlyQuote.pattern}'
    '|${TonePatterns.emoji.pattern}',
    unicode: true,
  );

  /// Checks one piece of text.
  ///
  /// Set [boundaryText] for texts that turn a bad pitch down. They have to be
  /// able to name the miracle berry, so only the crisis rule and house style
  /// (31 and 35 to 39) apply, and rule 56 judges their brackets.
  ///
  /// Rules in [skip] are omitted without running their patterns.
  static List<Finding> check(
    String text, {
    String field = 'text',
    bool boundaryText = false,
    Set<RuleId> skip = const {},
  }) {
    final out = <Finding>[];
    void flag(RuleId rule, Match? match) {
      if (match != null) {
        out.add(Finding(rule, field: field, detail: '"${match[0]!.trim()}"'));
      }
    }

    void flagMatch(RuleId rule, RegExp pattern) {
      if (!skip.contains(rule)) {
        flag(rule, pattern.firstMatch(text));
      }
    }

    void flagUnless(RuleId rule, RegExp pattern, RegExp exemptWhen) {
      if (!skip.contains(rule) && !exemptWhen.hasMatch(text)) {
        flag(rule, pattern.firstMatch(text));
      }
    }

    if (!boundaryText) {
      flagMatch(RuleId.wooMiracleOrCure, TonePatterns.miracle);
      flagMatch(RuleId.wooManifestOrEnergy, TonePatterns.energy);
      flagMatch(RuleId.toxicPositivityReason, TonePatterns.positivity);
      flagMatch(RuleId.toxicHeroWarrior, TonePatterns.hero);
      flagMatch(RuleId.patronizingSelfCareCliche, TonePatterns.selfCare);
      flagUnless(
        RuleId.patronizingSelfCareCliche,
        TonePatterns.oxygenMask,
        TonePatterns.realMask,
      );
      flagUnless(
        RuleId.geriatricFramingMismatch,
        TonePatterns.geriatric,
        TonePatterns.ageContext,
      );
      flagMatch(RuleId.unsolicitedMedicalAdvice, TonePatterns.medicalAdvice);
      if (!skip.contains(RuleId.therapyOrDiagnosisClaim)) {
        for (final match in TonePatterns.therapyClaim.allMatches(text)) {
          final before = text.substring(0, match.start);
          if (!TonePatterns.negationBefore.hasMatch(before)) {
            flag(RuleId.therapyOrDiagnosisClaim, match);
            break;
          }
        }
      }
      flagMatch(RuleId.hypeBreakthrough, TonePatterns.breakthrough);
      flagMatch(RuleId.hypeGameChanger, TonePatterns.gameChanger);
      flagMatch(RuleId.hypeRevolutionary, TonePatterns.revolutionary);
      flagMatch(RuleId.formStreakOrGuiltCopy, TonePatterns.streak);
    }
    if (!skip.contains(RuleId.crisisBypassUnsafe) && !text.contains('988')) {
      flag(RuleId.crisisBypassUnsafe, TonePatterns.crisis.firstMatch(text));
    }
    if (!skip.contains(RuleId.formExclamationMark) && text.contains('!')) {
      out.add(Finding(RuleId.formExclamationMark, field: field, detail: '"!"'));
    }
    flagMatch(RuleId.formLongDash, TonePatterns.longDash);
    flagMatch(RuleId.formCurlyQuote, TonePatterns.curlyQuote);
    if (!skip.contains(RuleId.formPlaceholder)) {
      final bare = boundaryText ? text.replaceAll(RegExp(r'[\[\]]'), '') : text;
      flag(RuleId.formPlaceholder, TonePatterns.placeholder.firstMatch(bare));
    }
    flagMatch(RuleId.formEmojiBanned, TonePatterns.emoji);
    return out;
  }

  /// Checks only the three typography rules (36, 37 and 39): long dashes,
  /// curly quotes and emoji.
  static List<Finding> checkTypography(String text, {String field = 'text'}) {
    if (!_typographyGate.hasMatch(text)) return <Finding>[];
    final out = <Finding>[];
    void flag(RuleId rule, Match? match) {
      if (match != null) {
        out.add(Finding(rule, field: field, detail: '"${match[0]!.trim()}"'));
      }
    }

    flag(RuleId.formLongDash, TonePatterns.longDash.firstMatch(text));
    flag(RuleId.formCurlyQuote, TonePatterns.curlyQuote.firstMatch(text));
    flag(RuleId.formEmojiBanned, TonePatterns.emoji.firstMatch(text));
    return out;
  }
}

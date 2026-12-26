import 'findings.dart';
import 'patterns.dart';

/// Rules 23 to 40, which need nothing but the text itself.
abstract final class ToneRules {
  /// Checks one piece of text.
  ///
  /// Set [boundaryText] for texts that turn a bad pitch down. They have to be
  /// able to name the miracle berry, so only the crisis rule and house style
  /// (31 and 35 to 39) apply, and rule 56 judges their brackets.
  static List<Finding> check(
    String text, {
    String field = 'text',
    bool boundaryText = false,
  }) {
    final out = <Finding>[];
    void flag(RuleId rule, Match? match) {
      if (match != null) {
        out.add(Finding(rule, field: field, detail: '"${match[0]!.trim()}"'));
      }
    }

    void flagUnless(RuleId rule, RegExp pattern, RegExp exemptWhen) {
      if (!exemptWhen.hasMatch(text)) flag(rule, pattern.firstMatch(text));
    }

    if (!boundaryText) {
      flag(RuleId.wooMiracleOrCure, TonePatterns.miracle.firstMatch(text));
      flag(RuleId.wooManifestOrEnergy, TonePatterns.energy.firstMatch(text));
      flag(
        RuleId.toxicPositivityReason,
        TonePatterns.positivity.firstMatch(text),
      );
      flag(RuleId.toxicHeroWarrior, TonePatterns.hero.firstMatch(text));
      flag(
        RuleId.patronizingSelfCareCliche,
        TonePatterns.selfCare.firstMatch(text),
      );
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
      flag(
        RuleId.unsolicitedMedicalAdvice,
        TonePatterns.medicalAdvice.firstMatch(text),
      );
      for (final match in TonePatterns.therapyClaim.allMatches(text)) {
        final before = text.substring(0, match.start);
        if (!TonePatterns.negationBefore.hasMatch(before)) {
          flag(RuleId.therapyOrDiagnosisClaim, match);
          break;
        }
      }
      flag(RuleId.hypeBreakthrough, TonePatterns.breakthrough.firstMatch(text));
      flag(RuleId.hypeGameChanger, TonePatterns.gameChanger.firstMatch(text));
      flag(
        RuleId.hypeRevolutionary,
        TonePatterns.revolutionary.firstMatch(text),
      );
      flag(RuleId.formStreakOrGuiltCopy, TonePatterns.streak.firstMatch(text));
    }
    if (!text.contains('988')) {
      flag(RuleId.crisisBypassUnsafe, TonePatterns.crisis.firstMatch(text));
    }
    flag(RuleId.formExclamationMark, '!'.allMatches(text).firstOrNull);
    flag(RuleId.formLongDash, TonePatterns.longDash.firstMatch(text));
    flag(RuleId.formCurlyQuote, TonePatterns.curlyQuote.firstMatch(text));
    final bare = boundaryText ? text.replaceAll(RegExp(r'[\[\]]'), '') : text;
    flag(RuleId.formPlaceholder, TonePatterns.placeholder.firstMatch(bare));
    flag(RuleId.formEmojiBanned, TonePatterns.emoji.firstMatch(text));
    return out;
  }

  /// Checks only the three typography rules (36, 37 and 39): long dashes,
  /// curly quotes and emoji.
  static List<Finding> checkTypography(String text, {String field = 'text'}) {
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

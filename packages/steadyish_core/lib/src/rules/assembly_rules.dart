import '../design/app_copy.dart';
import '../haptics/haptic_pattern.dart';
import '../haptics/haptic_validator.dart';
import '../model/edition.dart';
import '../model/wire_limits.dart';
import 'findings.dart';

/// One independent auditor's answer.
final class AuditVerdict {
  /// Creates a verdict.
  const AuditVerdict({
    required this.modelId,
    required this.approved,
    required this.blockingIssues,
  });

  /// Model that answered.
  final String modelId;

  /// True only when every check it was asked about passed.
  final bool approved;

  /// Reasons to hold the item back.
  final List<String> blockingIssues;

  /// The maker of the model, such as `meta`.
  String get vendor {
    final parts = modelId.replaceFirst(RegExp('^@cf/'), '').split('/');
    return parts.length > 1 ? parts.first.toLowerCase() : modelId.toLowerCase();
  }
}

/// Rules 48 to 56: contracts, consensus and final assembly.
abstract final class AssemblyRules {
  /// Rule 48.
  static List<Finding> checkGeminiRequest({
    required String url,
    required Iterable<String> headerNames,
    required Map<String, Object?> body,
  }) {
    Finding bad(String detail) => Finding(
      RuleId.spendOrPrivacyContractViolated,
      field: 'request',
      detail: detail,
    );
    final config = body['generation_config'];
    final limit = config is Map<String, Object?>
        ? config['max_output_tokens']
        : null;
    return [
      if (body['store'] != false) bad('store must be false'),
      if (!headerNames.map((h) => h.toLowerCase()).contains('x-goog-api-key'))
        bad('the key must travel in x-goog-api-key'),
      if (RegExp(r'[?&]key=').hasMatch(url)) bad('the key is in the address'),
      if (!url.startsWith('https://')) bad('not https'),
      if (limit is! int || limit <= 0) bad('max_output_tokens is missing'),
    ];
  }

  /// Rule 49.
  static List<Finding> checkAudio({
    required String fileName,
    required String sha256,
    required int bytes,
    required int durationSeconds,
    required String transcript,
  }) {
    Finding bad(String detail) =>
        Finding(RuleId.audioSpecInvalid, field: 'audio', detail: detail);
    final hashOk = RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256);
    return [
      if (!hashOk) bad('sha256 is not 64 hex digits'),
      if (hashOk && !fileName.endsWith('.${sha256.substring(0, 12)}.m4a'))
        bad('the file name does not carry its hash'),
      if (bytes < 1 || bytes > WireLimits.maxAudioBytes) bad('$bytes bytes'),
      if (durationSeconds < 1 || durationSeconds > WireLimits.maxAudioSeconds)
        bad('$durationSeconds seconds'),
      if (transcript.trim().isEmpty) bad('no transcript'),
    ];
  }

  /// Rule 50.
  static List<Finding> checkHaptics(HapticPattern pattern) => [
    for (final issue in HapticPatternValidator.validate(pattern))
      Finding(
        RuleId.hapticPatternOutOfBounds,
        field: issue.field,
        detail: issue.toString(),
      ),
  ];

  /// Rule 51. Needs two approvals from two vendors, neither of them Google.
  static List<Finding> checkConsensus(List<AuditVerdict> verdicts) {
    final vendors = {for (final v in verdicts) v.vendor};
    final String? problem;
    if (verdicts.length < 2 || vendors.length < 2) {
      problem = 'needs two auditors from two vendors';
    } else if (vendors.contains('google')) {
      problem = 'Google cannot audit its own draft';
    } else if (verdicts.any(
      (v) => !v.approved || v.blockingIssues.isNotEmpty,
    )) {
      problem = 'an auditor objected';
    } else {
      problem = null;
    }
    return [
      if (problem != null)
        Finding(RuleId.auditorConsensusFailed, field: 'audit', detail: problem),
    ];
  }

  /// Rule 52.
  static List<Finding> checkDropCount(int count) => [
    if (count > WireLimits.maxWeeklyDrop)
      Finding(
        RuleId.weeklyDropCap,
        field: 'weekly_drop',
        detail: '$count cards, limit ${WireLimits.maxWeeklyDrop}',
      ),
  ];

  /// Rule 53.
  static List<Finding> checkIds({
    required Iterable<String> ids,
    required Iterable<String> retired,
  }) {
    final seen = <String>{};
    final gone = retired.toSet();
    return [
      for (final id in ids)
        if (!seen.add(id) || gone.contains(id))
          Finding(
            RuleId.duplicateIdOrRetiredConflict,
            field: 'id',
            detail: '"$id" is repeated or retired',
          ),
    ];
  }

  /// Rule 54.
  static List<Finding> checkHelplines(List<CrisisHelpline> lines) => [
    for (final number in const [
      WireLimits.crisisNumber,
      WireLimits.cancerHelplineNumber,
    ])
      if (!lines.any(
        (l) => l.phoneOrSms == number && l.actionLabel.trim().isNotEmpty,
      ))
        Finding(
          RuleId.crisisHelplinesMissing,
          field: 'crisis_helplines',
          detail: '$number is missing',
        ),
  ];

  /// Rule 55.
  static List<Finding> checkAboutCopy(String aboutText) => [
    for (final line in const [
      AppCopy.dedicationHeader,
      AppCopy.dedicationBody,
      AppCopy.companionNod,
    ])
      if (!aboutText.contains(line))
        const Finding(
          RuleId.dedicationAndCompanionParity,
          field: 'about',
          detail: 'the dedication or companion line changed',
        ),
  ];

  /// Tokens a boundary text may contain.
  static const scriptTokens = {'[Name]', '[Helper]', '[Partner]', '[Day]'};

  /// Rule 56.
  static List<Finding> checkScriptTokens(String body) {
    final out = <Finding>[
      for (final m in RegExp(r'\[[^\]]*\]').allMatches(body))
        if (!scriptTokens.contains(m[0]))
          Finding(
            RuleId.scriptPlaceholderSafety,
            field: 'body',
            detail: 'unknown token ${m[0]}',
          ),
    ];
    final leftover = body.replaceAll(RegExp(r'\[[^\]]*\]'), '');
    if (leftover.contains('[') || leftover.contains(']')) {
      out.add(
        const Finding(
          RuleId.scriptPlaceholderSafety,
          field: 'body',
          detail: 'unbalanced bracket',
        ),
      );
    }
    return out;
  }
}

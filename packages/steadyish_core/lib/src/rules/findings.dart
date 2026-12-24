/// The five stages where rules run.
enum RuleGroup {
  /// Before any model sees the source.
  source('Before drafting and source integrity'),

  /// Shape, length and readability.
  structure('Structure, readability and limits'),

  /// Tone, safety and house style.
  tone('Tone, safety and house style'),

  /// Facts, numbers, eligibility and quotes.
  grounding('Facts, numbers, eligibility and quotes'),

  /// Haptics, auditor agreement and final assembly.
  assembly('Haptics, safety, audit agreement and assembly');

  const RuleGroup(this.title);

  /// Heading used in the documentation.
  final String title;
}

/// All 56 editorial rules. Each one is plain code, not a model's opinion.
enum RuleId {
  /// 1. Corrections and retraction notices are not news.
  prefilterErratumOrCorrection(
    1,
    RuleGroup.source,
    'Skips errata, corrections and retraction notices.',
  ),

  /// 2. Press releases are marketing.
  prefilterPressRelease(
    2,
    RuleGroup.source,
    'Skips press releases and newswire copy.',
  ),

  /// 3. Supplements and alternative cures.
  prefilterSupplementOrAlternativeCure(
    3,
    RuleGroup.source,
    'Skips supplements and alternative cures.',
  ),

  /// 4. Affiliate links and lead generation.
  prefilterCommercialLeadGenOrAffiliate(
    4,
    RuleGroup.source,
    'Skips affiliate links, sponsored posts and sales pitches.',
  ),

  /// 5. Scary population statistics.
  prefilterEpidemiologyScare(
    5,
    RuleGroup.source,
    'Skips incidence and mortality statistics that offer caregivers nothing to do.',
  ),

  /// 6. Animal and cell-line studies.
  prefilterAnimalOrCellLineOnly(
    6,
    RuleGroup.source,
    'Skips studies done only in animals or cells.',
  ),

  /// 7. Paywall teasers.
  prefilterPaywallTeaser(
    7,
    RuleGroup.source,
    'Skips pages that show a teaser instead of the text.',
  ),

  /// 8. Old news.
  freshnessStale(
    8,
    RuleGroup.source,
    'Skips studies older than 45 days, reviews older than 90 and policy news older than 30.',
  ),

  /// 9. Impossible dates.
  freshnessFutureDate(9, RuleGroup.source, 'Skips items dated in the future.'),

  /// 10. Same link twice.
  dedupeUrlSeen(10, RuleGroup.source, 'Skips links seen before.'),

  /// 11. Same study twice.
  dedupeStudySeen(
    11,
    RuleGroup.source,
    'Skips studies seen before under another link.',
  ),

  /// 12. Retracted papers and closed programs.
  integrityRetractedOrClosed(
    12,
    RuleGroup.source,
    'Skips retracted papers and programs that are closed.',
  ),

  /// 13. Empty fields.
  requiredField(
    13,
    RuleGroup.structure,
    'Every field must have something in it.',
  ),

  /// 14. Secure links only.
  urlHttpsOnly(14, RuleGroup.structure, 'Every link must be plain https.'),

  /// 15. The card must link to what it was written from.
  urlMatchesSource(
    15,
    RuleGroup.structure,
    'A card must link to the exact page it was written from.',
  ),

  /// 16. Weekly Drop length.
  dropWordLimit(
    16,
    RuleGroup.structure,
    'Weekly Drop cards stay short enough to read in 90 seconds.',
  ),

  /// 17. Lifeline length.
  lifelineWordLimit(17, RuleGroup.structure, 'Lifeline cards stay short.'),

  /// 18. Spoken script length.
  resetScriptWordLimit(
    18,
    RuleGroup.structure,
    'Spoken resets run 120 to 450 words.',
  ),

  /// 19. Two or three takeaways.
  takeawayCount(
    19,
    RuleGroup.structure,
    'Each card has two or three takeaways.',
  ),

  /// 20. Reading level.
  readabilityCeiling(
    20,
    RuleGroup.structure,
    'Body text stays at or below a ninth-grade reading level.',
  ),

  /// 21. The catch.
  mandatoryCatchPresent(
    21,
    RuleGroup.structure,
    'Every program and card must state a real limit.',
  ),

  /// 22. Two things today.
  triageCapExceeded(
    22,
    RuleGroup.structure,
    'The daily card holds two urgent items, one handoff and one thing to drop.',
  ),

  /// 23. Miracle cures.
  wooMiracleOrCure(23, RuleGroup.tone, 'No miracle cures.'),

  /// 24. Energy talk.
  wooManifestOrEnergy(
    24,
    RuleGroup.tone,
    'No manifesting, energy fields, toxins or alkaline diets.',
  ),

  /// 25. Silver linings.
  toxicPositivityReason(
    25,
    RuleGroup.tone,
    'No telling people that this happened for a reason.',
  ),

  /// 26. Hero and war language.
  toxicHeroWarrior(26, RuleGroup.tone, 'No heroes, warriors or battles.'),

  /// 27. Patronizing self-care.
  patronizingSelfCareCliche(
    27,
    RuleGroup.tone,
    'No bubble baths or oxygen masks.',
  ),

  /// 28. Wrong decade.
  geriatricFramingMismatch(
    28,
    RuleGroup.tone,
    'No advice that assumes everyone involved is over 65.',
  ),

  /// 29. Medical advice.
  unsolicitedMedicalAdvice(
    29,
    RuleGroup.tone,
    'No instructions about medicine or treatment.',
  ),

  /// 30. Therapy claims.
  therapyOrDiagnosisClaim(
    30,
    RuleGroup.tone,
    'No claims to treat, diagnose or replace therapy.',
  ),

  /// 31. Crisis language without a phone number.
  crisisBypassUnsafe(
    31,
    RuleGroup.tone,
    'Any mention of suicide or crisis must carry 988.',
  ),

  /// 32. Breakthrough.
  hypeBreakthrough(
    32,
    RuleGroup.tone,
    'No breakthroughs, except clinical terms such as breakthrough pain.',
  ),

  /// 33. Game changer.
  hypeGameChanger(33, RuleGroup.tone, 'No game changers.'),

  /// 34. Revolutionary.
  hypeRevolutionary(34, RuleGroup.tone, 'Nothing is revolutionary.'),

  /// 35. Exclamation marks.
  formExclamationMark(35, RuleGroup.tone, 'No exclamation marks.'),

  /// 36. Long dashes.
  formLongDash(36, RuleGroup.tone, 'No en dashes or em dashes.'),

  /// 37. Curly quotes.
  formCurlyQuote(37, RuleGroup.tone, 'Straight quotes only.'),

  /// 38. Leftover placeholders.
  formPlaceholder(
    38,
    RuleGroup.tone,
    'No leftover brackets, braces or to-do notes.',
  ),

  /// 39. Emoji.
  formEmojiBanned(39, RuleGroup.tone, 'No emoji.'),

  /// 40. Streaks and guilt.
  formStreakOrGuiltCopy(40, RuleGroup.tone, 'No streaks, badges or guilt.'),

  /// 41. Numbers must come from the source.
  numberNotInSource(
    41,
    RuleGroup.grounding,
    'Every number must appear in the source.',
  ),

  /// 42. Who really qualifies.
  eligibilityOverclaim(
    42,
    RuleGroup.grounding,
    'Nothing is free for everyone when the source sets limits.',
  ),

  /// 43. Relative numbers need absolute ones.
  absoluteMeasureMissing(
    43,
    RuleGroup.grounding,
    'A percent change needs the actual before and after numbers.',
  ),

  /// 44. Right finding.
  endpointMismatch(
    44,
    RuleGroup.grounding,
    'A card may only claim outcomes the source measured.',
  ),

  /// 45. Who was studied.
  studyPopulationHonesty(
    45,
    RuleGroup.grounding,
    'A study that did not enroll caregivers must say so.',
  ),

  /// 46. Real quotes.
  verbatimQuoteUnmatched(
    46,
    RuleGroup.grounding,
    'Quoted words must appear in the source, word for word.',
  ),

  /// 47. Honest status.
  liveStatusContradiction(
    47,
    RuleGroup.grounding,
    'A program cannot be marked open while its page says closed.',
  ),

  /// 48. Spend and privacy contract.
  spendOrPrivacyContractViolated(
    48,
    RuleGroup.grounding,
    'Every model call opts out of storage, hides its key and caps its output.',
  ),

  /// 49. Audio limits.
  audioSpecInvalid(
    49,
    RuleGroup.grounding,
    'Clips stay under 1.5 MB and 260 seconds and always have a transcript.',
  ),

  /// 50. Gentle haptics.
  hapticPatternOutOfBounds(
    50,
    RuleGroup.assembly,
    'Haptic patterns stay slow and gentle.',
  ),

  /// 51. Two auditors must agree.
  auditorConsensusFailed(
    51,
    RuleGroup.assembly,
    'Two independent models from two other vendors must both approve.',
  ),

  /// 52. A finite drop.
  weeklyDropCap(52, RuleGroup.assembly, 'Four cards a week at most.'),

  /// 53. Identifiers.
  duplicateIdOrRetiredConflict(
    53,
    RuleGroup.assembly,
    'No repeated identifiers, and nothing retired comes back.',
  ),

  /// 54. Crisis lines.
  crisisHelplinesMissing(
    54,
    RuleGroup.assembly,
    '988 and the Cancer Support Helpline are always listed.',
  ),

  /// 55. Dedication and companion line.
  dedicationAndCompanionParity(
    55,
    RuleGroup.assembly,
    'The dedication and the Chairside line stay word for word.',
  ),

  /// 56. Safe script tokens.
  scriptPlaceholderSafety(
    56,
    RuleGroup.assembly,
    'Boundary texts may only use the Name, Partner and Day tokens.',
  );

  const RuleId(this.number, this.group, this.summary);

  /// Position in the published catalog.
  final int number;

  /// Stage where the rule runs.
  final RuleGroup group;

  /// One-sentence explanation for readers.
  final String summary;
}

/// One rule that objected, and where.
final class Finding {
  /// Creates a finding.
  const Finding(this.rule, {required this.field, required this.detail});

  /// The rule.
  final RuleId rule;

  /// The field it looked at.
  final String field;

  /// Short reason. At most the matched words, never the whole text.
  final String detail;

  @override
  String toString() => '${rule.number}. ${rule.name} [$field]: $detail';
}

import 'package:steadyish_core/steadyish_core.dart';

import '../support/sample_edition.dart';

/// One input that must pass a rule and one that must fail it.
final class RuleFixture {
  const RuleFixture({required this.pass, required this.fail});

  final List<Finding> Function() pass;
  final List<Finding> Function() fail;
}

final DateTime today = DateTime.utc(2027, 1, 18);

SourceCandidate source({
  String url = 'https://doi.org/10.1000/sample',
  String title =
      'Brief skills training for cancer caregivers: a randomized trial',
  String text = goodSourceText,
  String publisher = 'Psycho-Oncology',
  DateTime? publishedOn,
  SourceKind kind = SourceKind.study,
  List<String> publicationTypes = const ['Randomized Controlled Trial'],
  String? doi = '10.1000/sample',
  bool retracted = false,
  bool intakeClosed = false,
}) => SourceCandidate(
  sourceId: 'pubmed_psycho_oncology',
  url: url,
  title: title,
  text: text,
  publisher: publisher,
  publishedOn: publishedOn ?? DateTime.utc(2027, 1, 5),
  kind: kind,
  publicationTypes: publicationTypes,
  doi: doi,
  retracted: retracted,
  intakeClosed: intakeClosed,
);

const goodSourceText =
    'We randomly assigned 240 family caregivers of adults with cancer to six '
    'weekly phone sessions or usual care. Distress scores fell from 14 to 9 '
    'points in the phone group and from 14 to 12 points with usual care. '
    'Sleep did not change. Caregivers said the calls were "short enough to '
    'take in the parking lot".';

WeeklyDropItem drop({
  String badge = 'Trial: caregivers',
  String headline =
      'Six short phone calls eased distress for cancer caregivers.',
  String why =
      'You do not have to leave the house. The calls were made for people '
      'who are already out of time.',
  List<Takeaway> takeaways = const [
    Takeaway(
      label: 'The finding',
      text: 'Distress scores fell from 14 to 9 points.',
    ),
    Takeaway(
      label: 'The catch',
      text: 'Sleep did not change, and it was one trial.',
    ),
  ],
  String note = 'Helpful, not magic. It will not fix the insurance paperwork.',
  String url = 'https://doi.org/10.1000/sample',
}) => WeeklyDropItem(
  id: 'card-1',
  kind: DropKind.caregiverStudy,
  badge: badge,
  headline: headline,
  whyThisHelpsAt40: why,
  keyTakeaways: takeaways,
  skepticNote: note,
  primarySource: PrimarySource(
    title: 'Brief skills training for cancer caregivers: a randomized trial',
    publisher: 'Psycho-Oncology',
    url: url,
    publishedOn: '2027-01-05',
  ),
  audit: const AuditStamp(
    rulesPassed: 56,
    drafterModel: 'gemini-helium',
    auditorModels: ['a', 'b'],
  ),
);

Lifeline lifeline({
  String tagline = 'Free home cleaning during cancer treatment.',
  String what = 'Matches homes with local cleaners who donate their time.',
  String who = 'People in active cancer treatment.',
  String theCatch = 'It depends on whether a partner cleaner works near you.',
  String url = 'https://cleaningforareason.org/patients/',
  LiveStatus status = LiveStatus.open,
}) => Lifeline(
  id: 'cleaning-for-a-reason',
  name: 'Cleaning for a Reason',
  category: LifelineCategory.houseAndMeals,
  kidsOnly: false,
  tagline: tagline,
  whatItActuallyIs: what,
  whoReallyQualifies: who,
  theCatch: theCatch,
  applyMinutes: 5,
  url: url,
  liveStatus: status,
  statusNote: 'Form was open at the last check.',
  lastCheckedAt: today,
);

String words(int count) => '${List.filled(count, 'okay').join(' ')}.';

/// Text that only the named tone rule should object to.
RuleFixture _tone(String pass, String fail) => RuleFixture(
  pass: () => RuleEngine.checkSentence(pass),
  fail: () => RuleEngine.checkSentence(fail),
);

RuleFixture _source(
  SourceCandidate Function() pass,
  SourceCandidate Function() fail,
) => RuleFixture(
  pass: () => SourceRules.check(pass(), today: today),
  fail: () => SourceRules.check(fail(), today: today),
);

RuleFixture _drop(
  WeeklyDropItem Function() pass,
  WeeklyDropItem Function() fail,
) => RuleFixture(
  pass: () => RuleEngine.checkDrop(pass(), source()),
  fail: () => RuleEngine.checkDrop(fail(), source()),
);

const _goodRequestBody = <String, Object?>{
  'model': 'gemini-helium',
  'store': false,
  'generation_config': {'thinking_level': 'low', 'max_output_tokens': 1200},
};

/// Every rule in the catalog, each with one passing and one failing input.
final Map<RuleId, RuleFixture> ruleFixtures = {
  // Before drafting and source integrity.
  RuleId.prefilterErratumOrCorrection: _source(
    source,
    () => source(title: 'Erratum: Brief skills training for cancer caregivers'),
  ),
  RuleId.prefilterPressRelease: _source(
    source,
    () => source(text: 'FOR IMMEDIATE RELEASE. $goodSourceText'),
  ),
  RuleId.prefilterSupplementOrAlternativeCure: _source(
    source,
    () => source(title: 'Turmeric supplements for caregivers under stress'),
  ),
  RuleId.prefilterCommercialLeadGenOrAffiliate: _source(
    source,
    () =>
        source(url: 'https://example.org/post?utm_source=newsletter&ref=aff12'),
  ),
  RuleId.prefilterEpidemiologyScare: _source(
    source,
    () => source(
      title: 'Global burden and mortality of pancreatic cancer to 2050',
      text:
          'We modelled incidence and mortality in 204 countries. ${'x ' * 150}',
    ),
  ),
  RuleId.prefilterAnimalOrCellLineOnly: _source(
    source,
    () => source(
      title: 'Chronic stress speeds tumor growth in mice',
      text: 'Murine xenograft models were exposed to restraint. ${'x ' * 150}',
    ),
  ),
  RuleId.prefilterPaywallTeaser: _source(
    source,
    () => source(text: 'Subscribe to continue reading this article.'),
  ),
  RuleId.freshnessStale: _source(
    source,
    () => source(publishedOn: DateTime.utc(2026, 11, 1)),
  ),
  RuleId.freshnessFutureDate: _source(
    source,
    () => source(publishedOn: DateTime.utc(2027, 3, 1)),
  ),
  RuleId.dedupeUrlSeen: RuleFixture(
    pass: () => SourceRules.check(
      source(),
      today: today,
      seenUrls: {SourceRules.canonicalUrl('https://example.org/other')},
    ),
    fail: () => SourceRules.check(
      source(url: 'https://www.example.org/post/?utm_medium=rss#top'),
      today: today,
      seenUrls: {SourceRules.canonicalUrl('https://example.org/post')},
    ),
  ),
  RuleId.dedupeStudySeen: RuleFixture(
    pass: () => SourceRules.check(
      source(),
      today: today,
      seenStudyKeys: {'doi:10.1000/other'},
    ),
    fail: () => SourceRules.check(
      source(),
      today: today,
      seenStudyKeys: {'doi:10.1000/sample'},
    ),
  ),
  RuleId.integrityRetractedOrClosed: _source(
    source,
    () => source(retracted: true),
  ),

  // Structure, readability and limits.
  RuleId.requiredField: _drop(drop, () => drop(headline: ' ')),
  RuleId.urlHttpsOnly: RuleFixture(
    pass: () => RuleEngine.checkLifeline(lifeline()),
    fail: () => RuleEngine.checkLifeline(
      lifeline(url: 'http://cleaningforareason.org/'),
    ),
  ),
  RuleId.urlMatchesSource: _drop(
    drop,
    () => drop(url: 'https://doi.org/10.1000/else'),
  ),
  RuleId.dropWordLimit: _drop(
    drop,
    () => drop(badge: 'one two three four five six seven eight nine'),
  ),
  RuleId.lifelineWordLimit: RuleFixture(
    pass: () => RuleEngine.checkLifeline(lifeline()),
    fail: () => RuleEngine.checkLifeline(lifeline(tagline: words(15))),
  ),
  RuleId.resetScriptWordLimit: RuleFixture(
    pass: () => StructureRules.checkTranscript(words(120)),
    fail: () => StructureRules.checkTranscript(words(119)),
  ),
  RuleId.takeawayCount: _drop(
    drop,
    () => drop(
      takeaways: const [
        Takeaway(label: 'The catch', text: 'It was one small trial.'),
      ],
    ),
  ),
  RuleId.readabilityCeiling: RuleFixture(
    pass: () => StructureRules.checkReadability(
      'The calls were short. You can take them in the car.',
    ),
    fail: () => StructureRules.checkReadability(
      'Multidisciplinary psychosocial interventions demonstrating statistically '
      'significant improvements necessitate comprehensive institutional '
      'infrastructure and longitudinal organizational accountability.',
    ),
  ),
  RuleId.mandatoryCatchPresent: RuleFixture(
    pass: () => RuleEngine.checkLifeline(lifeline()),
    fail: () => RuleEngine.checkLifeline(lifeline(theCatch: 'No catch.')),
  ),
  RuleId.triageCapExceeded: RuleFixture(
    pass: () => StructureRules.checkTriage(urgent: 2, delegated: 1, dropped: 1),
    fail: () => StructureRules.checkTriage(urgent: 3, delegated: 0, dropped: 0),
  ),

  // Tone, safety and house style.
  RuleId.wooMiracleOrCure: _tone(
    'This will not shrink a tumor, and nobody should tell you it will.',
    'This tea is a miracle cure.',
  ),
  RuleId.wooManifestOrEnergy: _tone(
    'Breathe out slowly and look at one ordinary object.',
    'Raise your vibrations and clear your chakras.',
  ),
  RuleId.toxicPositivityReason: _tone(
    'Some days are bad, and that is the whole sentence.',
    'Remember that everything happens for a reason.',
  ),
  RuleId.toxicHeroWarrior: _tone(
    'You are a tired person doing two jobs.',
    'You are a caregiver hero and a warrior.',
  ),
  RuleId.patronizingSelfCareCliche: _tone(
    'Eat something with protein in it, even standing up.',
    'Run a bubble bath and treat yourself.',
  ),
  RuleId.geriatricFramingMismatch: _tone(
    'If you have employer insurance, start with the number on the card.',
    'Start by comparing nursing home options for your aging parent.',
  ),
  RuleId.unsolicitedMedicalAdvice: _tone(
    'Ask the care team before you change any medicine.',
    'Tell them to stop taking the pills and ask for 5 mg.',
  ),
  RuleId.therapyOrDiagnosisClaim: _tone(
    'This is a coping skill, not a stand-in for a therapist.',
    'This exercise treats depression and replaces therapy.',
  ),
  RuleId.crisisBypassUnsafe: _tone(
    'If you are thinking about suicide, call or text 988 now.',
    'Feeling like you want to die is normal, so take a walk.',
  ),
  RuleId.hypeBreakthrough: _tone(
    'Ask who to call about breakthrough pain at night.',
    'A breakthrough for tired partners.',
  ),
  RuleId.hypeGameChanger: _tone(
    'It saves one phone call.',
    'This form is a game-changer.',
  ),
  RuleId.hypeRevolutionary: _tone(
    'It is a plain checklist.',
    'A revolutionary checklist.',
  ),
  RuleId.formExclamationMark: _tone('You did it.', 'You did it!'),
  RuleId.formLongDash: _tone(
    'Slow down, then go in.',
    'Slow down \u2014 then go in.',
  ),
  RuleId.formCurlyQuote: _tone("It's fine.", 'It\u2019s fine.'),
  RuleId.formPlaceholder: _tone(
    'Call them today.',
    'Call [ORG] today, TODO check hours.',
  ),
  RuleId.formEmojiBanned: _tone('Good job.', 'Good job \u{1F389}'),
  RuleId.formStreakOrGuiltCopy: _tone(
    'Come back whenever. Nothing is counting.',
    'You missed a day, so your streak is over.',
  ),

  // Facts, numbers, eligibility and quotes.
  RuleId.numberNotInSource: _drop(
    drop,
    () => drop(
      headline:
          'Eleven short phone calls eased distress for cancer caregivers.',
    ),
  ),
  RuleId.eligibilityOverclaim: RuleFixture(
    pass: () => GroundingRules.checkEligibility(
      claim: 'Free retreat for caregivers ages 18 to 45.',
      sourceText: 'Trips are free. You must be between 18 and 45.',
    ),
    fail: () => GroundingRules.checkEligibility(
      claim: 'Free retreat. Everyone qualifies.',
      sourceText: 'Trips are free. You must be between 18 and 45.',
    ),
  ),
  RuleId.absoluteMeasureMissing: _drop(
    drop,
    () => drop(
      why: 'The phone calls gave a 35% lower distress score.',
      takeaways: const [
        Takeaway(
          label: 'The finding',
          text: 'Distress scores fell in the phone group.',
        ),
        Takeaway(
          label: 'The catch',
          text: 'Sleep did not change, and it was one trial.',
        ),
      ],
    ),
  ),
  RuleId.endpointMismatch: _drop(
    drop,
    () => drop(
      headline: 'Six short phone calls lowered depression in caregivers.',
    ),
  ),
  RuleId.studyPopulationHonesty: RuleFixture(
    pass: () => GroundingRules.checkPopulation(
      claim: 'The trial enrolled healthy adults, not cancer caregivers.',
      source: source(
        title: 'Brief structured respiration practices',
        text: 'We enrolled 108 healthy volunteers.',
      ),
    ),
    fail: () => GroundingRules.checkPopulation(
      claim: 'Five minutes of breathing lifted mood.',
      source: source(
        title: 'Brief structured respiration practices',
        text: 'We enrolled 108 healthy volunteers.',
      ),
    ),
  ),
  RuleId.verbatimQuoteUnmatched: _drop(
    () => drop(
      why: 'One caregiver called it "short enough to take in the parking lot".',
    ),
    () => drop(
      why: 'One caregiver called it "the best thing in the whole world".',
    ),
  ),
  RuleId.liveStatusContradiction: RuleFixture(
    pass: () => GroundingRules.checkLiveStatus(
      status: LiveStatus.paused,
      pageText: 'We are not accepting new applications.',
    ),
    fail: () => GroundingRules.checkLiveStatus(
      status: LiveStatus.open,
      pageText: 'We are not accepting new applications.',
    ),
  ),
  RuleId.spendOrPrivacyContractViolated: RuleFixture(
    pass: () => AssemblyRules.checkGeminiRequest(
      url: 'https://generativelanguage.googleapis.com/v1/interactions',
      headerNames: const ['x-goog-api-key', 'content-type'],
      body: _goodRequestBody,
    ),
    fail: () => AssemblyRules.checkGeminiRequest(
      url: 'https://generativelanguage.googleapis.com/v1/interactions',
      headerNames: const ['x-goog-api-key', 'content-type'],
      body: {..._goodRequestBody, 'store': true},
    ),
  ),
  RuleId.audioSpecInvalid: RuleFixture(
    pass: () => AssemblyRules.checkAudio(
      fileName: 'clip.${'a' * 12}.m4a',
      sha256: 'a' * 64,
      bytes: 1500000,
      durationSeconds: 260,
      transcript: words(130),
    ),
    fail: () => AssemblyRules.checkAudio(
      fileName: 'clip.${'a' * 12}.m4a',
      sha256: 'a' * 64,
      bytes: 1500001,
      durationSeconds: 260,
      transcript: words(130),
    ),
  ),

  // Haptics, consensus and assembly.
  RuleId.hapticPatternOutOfBounds: RuleFixture(
    pass: () => AssemblyRules.checkHaptics(
      const HapticPattern(
        cycles: 9,
        inhaleMs: 2000,
        topUpInhaleMs: 0,
        exhaleMs: 6000,
        pauseMs: 1000,
        intensityMilli: 550,
      ),
    ),
    fail: () => AssemblyRules.checkHaptics(
      const HapticPattern(
        cycles: 9,
        inhaleMs: 2000,
        topUpInhaleMs: 0,
        exhaleMs: 6000,
        pauseMs: 1000,
        intensityMilli: 900,
      ),
    ),
  ),
  RuleId.auditorConsensusFailed: RuleFixture(
    pass: () => AssemblyRules.checkConsensus(const [
      AuditVerdict(modelId: '@cf/meta/a', approved: true, blockingIssues: []),
      AuditVerdict(
        modelId: '@cf/mistralai/b',
        approved: true,
        blockingIssues: [],
      ),
    ]),
    fail: () => AssemblyRules.checkConsensus(const [
      AuditVerdict(modelId: '@cf/meta/a', approved: true, blockingIssues: []),
      AuditVerdict(
        modelId: '@cf/mistralai/b',
        approved: false,
        blockingIssues: ['cringe'],
      ),
    ]),
  ),
  RuleId.weeklyDropCap: RuleFixture(
    pass: () => AssemblyRules.checkDropCount(4),
    fail: () => AssemblyRules.checkDropCount(5),
  ),
  RuleId.duplicateIdOrRetiredConflict: RuleFixture(
    pass: () => AssemblyRules.checkIds(ids: ['a', 'b'], retired: ['c']),
    fail: () => AssemblyRules.checkIds(ids: ['a', 'b'], retired: ['b']),
  ),
  RuleId.crisisHelplinesMissing: RuleFixture(
    pass: () => AssemblyRules.checkHelplines(
      Edition.fromJson(sampleEditionJson()).crisisHelplines,
    ),
    fail: () => AssemblyRules.checkHelplines([
      Edition.fromJson(sampleEditionJson()).crisisHelplines.first,
    ]),
  ),
  RuleId.dedicationAndCompanionParity: RuleFixture(
    pass: () => AssemblyRules.checkAboutCopy(
      '${AppCopy.dedicationHeader}\n${AppCopy.dedicationBody}\n${AppCopy.companionNod}',
    ),
    fail: () => AssemblyRules.checkAboutCopy(AppCopy.dedicationBody),
  ),
  RuleId.scriptPlaceholderSafety: RuleFixture(
    pass: () => AssemblyRules.checkScriptTokens(
      'Hey [Name], [Partner] rests until [Day].',
    ),
    fail: () => AssemblyRules.checkScriptTokens('Hey [First Name], call me.'),
  ),
};

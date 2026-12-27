import '../model/edition.dart';
import 'assembly_rules.dart';
import 'findings.dart';
import 'grounding_rules.dart';
import 'source_rules.dart';
import 'structure_rules.dart';
import 'tone_rules.dart';

/// Runs the right rules for each kind of content.
///
/// An empty list means the content passed. Nothing here calls a model.
abstract final class RuleEngine {
  /// Rules 23 to 40 on one sentence or paragraph.
  static List<Finding> checkSentence(
    String text, {
    Set<RuleId> skip = const {},
  }) => ToneRules.check(text, skip: skip);

  /// Rules 36, 37 and 39 (long dashes, curly quotes and emoji) on one piece of
  /// text.
  static List<Finding> checkTypography(String text) =>
      ToneRules.checkTypography(text);

  /// Every rule that applies to a Weekly Drop card.
  static List<Finding> checkDrop(WeeklyDropItem item, SourceCandidate source) {
    final fields = {
      'badge': item.badge,
      'headline': item.headline,
      'why_this_helps_at_40': item.whyThisHelpsAt40,
      for (var i = 0; i < item.keyTakeaways.length; i++) ...{
        'key_takeaways[$i].label': item.keyTakeaways[i].label,
        'key_takeaways[$i].text': item.keyTakeaways[i].text,
      },
      'skeptic_note': item.skepticNote,
    };
    final sourceText = '${source.title}\n${source.text}';
    final preparedSource = PreparedGroundingSource(sourceText);
    final alsoAllowed = {'${source.publishedOn.year}'};
    final claim = fields.values.join('\n');
    final claimFields = {...fields}..remove('badge');
    final catchLine = item.keyTakeaways
        .where((t) => t.label.toLowerCase().startsWith('the catch'))
        .firstOrNull;
    return [
      ...StructureRules.checkRequired(fields),
      ...StructureRules.checkHttps(
        'primary_source.url',
        item.primarySource.url,
      ),
      if (item.primarySource.url != source.url)
        const Finding(
          RuleId.urlMatchesSource,
          field: 'primary_source.url',
          detail: 'differs from the source link',
        ),
      ...StructureRules.checkWordLimits(RuleId.dropWordLimit, {
        'badge': (item.badge, 8),
        'headline': (item.headline, 18),
        'why_this_helps_at_40': (item.whyThisHelpsAt40, 65),
        for (var i = 0; i < item.keyTakeaways.length; i++) ...{
          'key_takeaways[$i].label': (item.keyTakeaways[i].label, 4),
          'key_takeaways[$i].text': (item.keyTakeaways[i].text, 22),
        },
        'skeptic_note': (item.skepticNote, 35),
      }),
      ...StructureRules.checkTakeawayCount(item.keyTakeaways.length),
      ...StructureRules.checkReadability(
        [
          item.whyThisHelpsAt40,
          for (final t in item.keyTakeaways) t.text,
          item.skepticNote,
        ].join(' '),
        field: 'body',
        properNames: [source.publisher],
      ),
      ...StructureRules.checkCatch(catchLine?.text),
      for (final MapEntry(:key, :value) in fields.entries)
        ...ToneRules.check(value, field: key),
      for (final MapEntry(:key, :value) in claimFields.entries) ...[
        ...GroundingRules.checkNumbers(
          field: key,
          claim: value,
          sourceText: sourceText,
          alsoAllowed: alsoAllowed,
          preparedSource: preparedSource,
        ),
        ...GroundingRules.checkEndpoints(
          field: key,
          claim: value,
          sourceText: sourceText,
          preparedSource: preparedSource,
        ),
        ...GroundingRules.checkQuotes(
          field: key,
          claim: value,
          sourceText: sourceText,
          preparedSource: preparedSource,
        ),
      ],
      ...GroundingRules.checkEligibility(
        claim: claim,
        sourceText: sourceText,
        field: 'card',
      ),
      ...GroundingRules.checkAbsoluteMeasure(claim),
      ...GroundingRules.checkPopulation(claim: claim, source: source),
    ];
  }

  /// Every rule that applies to a field guide entry.
  ///
  /// Pass [pageText] from the live check to catch a wrong "open" label.
  static List<Finding> checkLifeline(
    Lifeline item, {
    String? pageText,
    RegExp? closedPattern,
  }) {
    final fields = {
      'name': item.name,
      'tagline': item.tagline,
      'what_it_actually_is': item.whatItActuallyIs,
      'who_really_qualifies': item.whoReallyQualifies,
      'the_catch': item.theCatch,
      'status_note': item.statusNote,
    };
    return [
      ...StructureRules.checkRequired(fields),
      ...StructureRules.checkHttps('url', item.url),
      ...StructureRules.checkWordLimits(RuleId.lifelineWordLimit, {
        'tagline': (item.tagline, 14),
        'what_it_actually_is': (item.whatItActuallyIs, 55),
        'who_really_qualifies': (item.whoReallyQualifies, 45),
        'the_catch': (item.theCatch, 40),
      }),
      ...StructureRules.checkReadability(
        '${item.whatItActuallyIs} ${item.whoReallyQualifies} ${item.theCatch}',
        properNames: [item.name],
      ),
      ...StructureRules.checkCatch(item.theCatch),
      for (final MapEntry(:key, :value) in fields.entries)
        ...ToneRules.check(value, field: key),
      ...GroundingRules.checkEligibility(
        claim: '${item.tagline} ${item.whatItActuallyIs}',
        sourceText: '${item.whoReallyQualifies} ${item.theCatch}',
        field: 'card',
      ).where((f) => !f.detail.startsWith('"free"')),
      if (pageText != null)
        ...GroundingRules.checkLiveStatus(
          status: item.liveStatus,
          pageText: pageText,
          closedPattern: closedPattern,
        ),
    ];
  }

  /// Every rule that applies to a reset.
  static List<Finding> checkReset(ResetItem item) {
    final audio = item.audio;
    final fields = {
      'title': item.title,
      'subtitle': item.subtitle,
      'skeptic_note': item.skepticNote,
      'transcript': item.transcript,
    };
    return [
      ...StructureRules.checkRequired(fields),
      ...StructureRules.checkHttps('citation_url', item.citationUrl),
      ...StructureRules.checkTranscript(item.transcript),
      ...StructureRules.checkReadability(item.transcript, field: 'transcript'),
      for (final MapEntry(:key, :value) in fields.entries)
        ...ToneRules.check(value, field: key),
      ...AssemblyRules.checkHaptics(item.hapticPattern),
      if (audio != null)
        ...AssemblyRules.checkAudio(
          fileName: Uri.parse(audio.url).pathSegments.last,
          sha256: audio.sha256,
          bytes: audio.bytes,
          durationSeconds: audio.durationSeconds,
          transcript: item.transcript,
        ),
    ];
  }

  /// Every rule that applies to a boundary text.
  ///
  /// Claims and tone rules are off here on purpose: the script quotes the
  /// relative's bad idea in order to refuse it.
  static List<Finding> checkShieldScript(ShieldScript item) => [
    ...StructureRules.checkRequired({
      'title': item.title,
      'prompt_hint': item.promptHint,
      'body': item.body,
    }),
    ...ToneRules.check(item.title, field: 'title', boundaryText: true),
    ...ToneRules.check(
      item.promptHint,
      field: 'prompt_hint',
      boundaryText: true,
    ),
    ...ToneRules.check(item.body, field: 'body', boundaryText: true),
    ...AssemblyRules.checkScriptTokens(item.body),
  ];

  /// Every rule that applies to an off-topic prompt.
  static List<Finding> checkStillUs(StillUsPrompt item) => [
    ...StructureRules.checkRequired({'title': item.title, 'body': item.body}),
    ...ToneRules.check(item.title, field: 'title'),
    ...ToneRules.check(item.body, field: 'body'),
  ];

  /// The last look before signing.
  static List<Finding> checkEdition(Edition edition) => [
    ...AssemblyRules.checkDropCount(edition.weeklyDrop.length),
    ...AssemblyRules.checkIds(
      ids: [
        ...edition.weeklyDrop.map((i) => i.id),
        ...edition.lifelines.map((i) => i.id),
        ...edition.resets.map((i) => i.id),
        ...edition.shieldScripts.map((i) => i.id),
        ...edition.stillUsPrompts.map((i) => i.id),
      ],
      retired: edition.retiredIds,
    ),
    ...AssemblyRules.checkHelplines(edition.crisisHelplines),
    for (final item in edition.lifelines) ...checkLifeline(item),
    for (final item in edition.resets) ...checkReset(item),
    for (final item in edition.shieldScripts) ...checkShieldScript(item),
    for (final item in edition.stillUsPrompts) ...checkStillUs(item),
  ];
}

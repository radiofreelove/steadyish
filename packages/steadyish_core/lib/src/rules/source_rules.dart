import 'findings.dart';

/// What a source item is, which decides how old it may be.
enum SourceKind {
  /// One study.
  study(45),

  /// A systematic review or meta-analysis.
  review(90),

  /// A law, benefit or insurance change.
  policy(30),

  /// A change to a fund or program.
  grant(30);

  const SourceKind(this.maxAgeDays);

  /// Oldest an item may be, in days.
  final int maxAgeDays;
}

/// Raw material from one of the discovery sources. Untrusted.
final class SourceCandidate {
  /// Creates a candidate.
  const SourceCandidate({
    required this.sourceId,
    required this.url,
    required this.title,
    required this.text,
    required this.publisher,
    required this.publishedOn,
    required this.kind,
    this.publicationTypes = const [],
    this.doi,
    this.licenseTier = 'abstract_only',
    this.retracted = false,
    this.intakeClosed = false,
  });

  /// Which source found it.
  final String sourceId;

  /// Link to the original.
  final String url;

  /// Title as published.
  final String title;

  /// Abstract, feed excerpt or page text.
  final String text;

  /// Journal or organization.
  final String publisher;

  /// Publication day.
  final DateTime publishedOn;

  /// What it is.
  final SourceKind kind;

  /// PubMed publication types, when known.
  final List<String> publicationTypes;

  /// DOI, when known.
  final String? doi;

  /// How much of the text may be kept.
  final String licenseTier;

  /// True when Crossref or PubMed marks it retracted.
  final bool retracted;

  /// True when it describes a program that is closed.
  final bool intakeClosed;
}

/// Rules 1 to 12, which run before any model sees the source.
abstract final class SourceRules {
  static RegExp _i(String source) => RegExp(source, caseSensitive: false);

  static final _erratum = _i(
    r'\b(?:erratum|errata|corrigend(?:um|a)|(?:author|publisher)\s+correction|correction(?:\s+to|:)|retraction(?:\s+of|\s+note|:)|expression\s+of\s+concern)\b',
  );
  static final _pressRelease = _i(
    r'\b(?:press\s+release|for\s+immediate\s+release|pr\s?newswire|business\s?wire|globenewswire|eurekalert)\b',
  );
  static final _supplement = _i(
    r'\b(?:supplements?|supplementation|herbal|homeopath\w*|naturopath\w*|ivermectin|fenbendazole|turmeric|curcumin|mistletoe|essential\s+oils?|megadose\w*|alkaline|detox\w*|cbd\s+oil)\b',
  );
  static final _cureClaim = _i(
    r'\b(?:miracle\s+cure|natural\s+cure|cures?\s+cancer|alternative\s+cure)\b',
  );
  static final _commercial = _i(
    r'\b(?:affiliate\s+(?:link|commission|partner)|sponsored\s+(?:content|post)|promo\s+code|free\s+quote|limited-time\s+offer|book\s+(?:a|your)\s+(?:free\s+)?consultation|compare\s+plans)\b',
  );
  static final _trackingUrl = _i(r'[?&](?:utm_[a-z]+|ref|aff|affiliate|tag)=');
  static final _epidemiology = _i(
    r'\b(?:incidence|mortality|prevalence|global\s+burden|burden\s+of\s+disease|death\s+rates?|projected\s+deaths|trends\s+in)\b',
  );
  static final _caregiverWords = _i(
    r'\b(?:caregiv\w*|care\s+partners?|spous\w*|partners?|couples?|dyad\w*|famil(?:y|ies))\b',
  );
  static final _animal = _i(
    r'\b(?:mice|mouse|murine|rats?|zebrafish|xenografts?|in\s+vitro|cell\s+lines?)\b',
  );
  static final _human = _i(
    r'\b(?:patients?|participants?|caregivers?|adults|couples|spouses|volunteers|families)\b',
  );
  static final _paywall = _i(
    r'\b(?:subscribe\s+to\s+(?:read|continue)|log\s?in\s+to\s+(?:read|continue)|purchase\s+access|preview\s+of\s+subscription|to\s+continue\s+reading|buy\s+this\s+article)\b',
  );

  /// Shortest text worth drafting from.
  static const minimumTextLength = 200;

  /// Reduces a link to one form, so tracking tags cannot hide a repeat.
  static String canonicalUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return url.trim();
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    final kept = {
      for (final MapEntry(:key, :value) in uri.queryParameters.entries)
        if (!RegExp(r'^(?:utm_.*|ref|aff|affiliate|tag|fbclid|gclid)$')
            .hasMatch(key.toLowerCase()))
          key: value,
    };
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    final query = kept.isEmpty
        ? ''
        : '?${(kept.entries.map((e) => '${e.key}=${e.value}').toList()..sort()).join('&')}';
    return 'https://$host$path$query';
  }

  /// Names a study by DOI, or by its title when there is no DOI.
  static String studyKey({required String title, String? doi}) {
    final cleanDoi = doi?.trim().toLowerCase().replaceFirst(
      RegExp(r'^(?:https?://(?:dx\.)?doi\.org/|doi:)'),
      '',
    );
    if (cleanDoi != null && cleanDoi.startsWith('10.')) return 'doi:$cleanDoi';
    final words = title
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .trim();
    return 'title:$words';
  }

  /// Returns every reason to skip [candidate].
  static List<Finding> check(
    SourceCandidate candidate, {
    required DateTime today,
    Set<String> seenUrls = const {},
    Set<String> seenStudyKeys = const {},
  }) {
    final out = <Finding>[];
    void add(RuleId rule, String field, String detail) =>
        out.add(Finding(rule, field: field, detail: detail));
    final title = candidate.title;
    final text = candidate.text;
    final all = '$title\n$text';

    if (_erratum.hasMatch(title) ||
        candidate.publicationTypes.any(
          (t) => _i('erratum|retraction').hasMatch(t),
        )) {
      add(RuleId.prefilterErratumOrCorrection, 'title', 'correction notice');
    }
    if (_pressRelease.hasMatch(all) || _pressRelease.hasMatch(candidate.url)) {
      add(RuleId.prefilterPressRelease, 'text', 'press release');
    }
    if (_supplement.hasMatch(title) || _cureClaim.hasMatch(text)) {
      add(
        RuleId.prefilterSupplementOrAlternativeCure,
        'title',
        'supplement or cure claim',
      );
    }
    if (_trackingUrl.hasMatch(candidate.url) || _commercial.hasMatch(text)) {
      add(
        RuleId.prefilterCommercialLeadGenOrAffiliate,
        'url',
        'tracking link or sales pitch',
      );
    }
    if (_epidemiology.hasMatch(title) && !_caregiverWords.hasMatch(all)) {
      add(
        RuleId.prefilterEpidemiologyScare,
        'title',
        'population statistics with no caregiver angle',
      );
    }
    if (_animal.hasMatch(all) && !_human.hasMatch(all)) {
      add(RuleId.prefilterAnimalOrCellLineOnly, 'text', 'no people studied');
    }
    if (_paywall.hasMatch(text) || text.trim().length < minimumTextLength) {
      add(RuleId.prefilterPaywallTeaser, 'text', 'not enough text to check');
    }
    final age = DateTime.utc(today.year, today.month, today.day)
        .difference(
          DateTime.utc(
            candidate.publishedOn.year,
            candidate.publishedOn.month,
            candidate.publishedOn.day,
          ),
        )
        .inDays;
    if (age > candidate.kind.maxAgeDays) {
      add(RuleId.freshnessStale, 'published_on', '$age days old');
    }
    if (age < -1) {
      add(RuleId.freshnessFutureDate, 'published_on', 'dated in the future');
    }
    if (seenUrls.contains(canonicalUrl(candidate.url))) {
      add(RuleId.dedupeUrlSeen, 'url', 'link seen before');
    }
    if (seenStudyKeys.contains(studyKey(doi: candidate.doi, title: title))) {
      add(RuleId.dedupeStudySeen, 'doi', 'study seen before');
    }
    if (candidate.retracted || candidate.intakeClosed) {
      add(
        RuleId.integrityRetractedOrClosed,
        'source',
        candidate.retracted ? 'retracted' : 'closed',
      );
    }
    return out;
  }
}

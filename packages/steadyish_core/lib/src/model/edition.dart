import '../enums/wire_enums.dart';
import '../haptics/haptic_pattern.dart';
import '../haptics/haptic_validator.dart';
import '../json/json_reader.dart';
import 'wire_limits.dart';

/// The source a Weekly Drop card was written from.
final class PrimarySource {
  /// Creates a source reference.
  const PrimarySource({
    required this.title,
    required this.publisher,
    required this.url,
    required this.publishedOn,
  });

  /// Reads a source reference.
  factory PrimarySource.fromReader(JsonReader r) => PrimarySource(
    title: r.string('title', maxLength: 600),
    publisher: r.string('publisher', maxLength: 200),
    url: r.httpsUrl('url'),
    publishedOn: r.date('published_on'),
  );

  /// Title exactly as published.
  final String title;

  /// Journal, agency or organization.
  final String publisher;

  /// Link to the original.
  final String url;

  /// Publication day, `YYYY-MM-DD`.
  final String publishedOn;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'title': title,
    'publisher': publisher,
    'url': url,
    'published_on': publishedOn,
  };
}

/// Which checks a card passed, and which models did the work.
final class AuditStamp {
  /// Creates a stamp.
  const AuditStamp({
    required this.rulesPassed,
    required this.drafterModel,
    required this.auditorModels,
  });

  /// Reads a stamp.
  factory AuditStamp.fromReader(JsonReader r) => AuditStamp(
    rulesPassed: r.integer('rules_passed', min: 1, max: 999),
    drafterModel: r.string('drafter_model', maxLength: 120),
    auditorModels: r.strings('auditor_models', min: 2, max: 4),
  );

  /// Number of rules the card passed.
  final int rulesPassed;

  /// Model that wrote the draft.
  final String drafterModel;

  /// Independent models that checked it.
  final List<String> auditorModels;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'rules_passed': rulesPassed,
    'drafter_model': drafterModel,
    'auditor_models': auditorModels,
  };
}

/// One labelled line on a Weekly Drop card.
final class Takeaway {
  /// Creates a takeaway.
  const Takeaway({required this.label, required this.text});

  /// Reads a takeaway.
  factory Takeaway.fromReader(JsonReader r) => Takeaway(
    label: r.string('label', maxLength: 60),
    text: r.string('text', maxLength: 400),
  );

  /// Bold lead, such as "The catch".
  final String label;

  /// The point itself.
  final String text;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {'label': label, 'text': text};
}

/// One card in the finite Weekly Drop.
final class WeeklyDropItem {
  /// Creates a card.
  const WeeklyDropItem({
    required this.id,
    required this.kind,
    required this.badge,
    required this.headline,
    required this.whyThisHelpsAt40,
    required this.keyTakeaways,
    required this.skepticNote,
    required this.primarySource,
    required this.audit,
  });

  /// Reads a card.
  factory WeeklyDropItem.fromReader(JsonReader r) => WeeklyDropItem(
    id: r.slug('id'),
    kind: readWire(r, 'kind', DropKind.values),
    badge: r.string('badge', maxLength: 120),
    headline: r.string('headline', maxLength: 240),
    whyThisHelpsAt40: r.string('why_this_helps_at_40', maxLength: 900),
    keyTakeaways: [
      for (final t in r.objects('key_takeaways', min: 2, max: 3))
        Takeaway.fromReader(t),
    ],
    skepticNote: r.string('skeptic_note', maxLength: 500),
    primarySource: PrimarySource.fromReader(r.object('primary_source')),
    audit: AuditStamp.fromReader(r.object('audit')),
  );

  /// Stable identifier.
  final String id;

  /// What kind of news it is.
  final DropKind kind;

  /// Short tag above the headline.
  final String badge;

  /// Headline.
  final String headline;

  /// Why a partner in their thirties or forties might care.
  final String whyThisHelpsAt40;

  /// Two or three labelled lines, one of them "The catch".
  final List<Takeaway> keyTakeaways;

  /// The honest limit.
  final String skepticNote;

  /// The original source.
  final PrimarySource primarySource;

  /// Checks passed.
  final AuditStamp audit;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.wire,
    'badge': badge,
    'headline': headline,
    'why_this_helps_at_40': whyThisHelpsAt40,
    'key_takeaways': [for (final t in keyTakeaways) t.toJson()],
    'skeptic_note': skepticNote,
    'primary_source': primarySource.toJson(),
    'audit': audit.toJson(),
  };
}

/// One program in the field guide.
final class Lifeline {
  /// Creates a lifeline.
  const Lifeline({
    required this.id,
    required this.name,
    required this.category,
    required this.kidsOnly,
    required this.tagline,
    required this.whatItActuallyIs,
    required this.whoReallyQualifies,
    required this.theCatch,
    required this.applyMinutes,
    required this.url,
    required this.liveStatus,
    required this.statusNote,
    required this.lastCheckedAt,
  });

  /// Reads a lifeline.
  factory Lifeline.fromReader(JsonReader r) => Lifeline(
    id: r.slug('id'),
    name: r.string('name', maxLength: 120),
    category: readWire(r, 'category', LifelineCategory.values),
    kidsOnly: r.boolean('kids_only'),
    tagline: r.string('tagline', maxLength: 200),
    whatItActuallyIs: r.string('what_it_actually_is', maxLength: 700),
    whoReallyQualifies: r.string('who_really_qualifies', maxLength: 600),
    theCatch: r.string('the_catch', maxLength: 500),
    applyMinutes: r.integer('apply_minutes', min: 1, max: 600),
    url: r.httpsUrl('url'),
    liveStatus: readWire(r, 'live_status', LiveStatus.values),
    statusNote: r.string('status_note', maxLength: 300),
    lastCheckedAt: r.instant('last_checked_at'),
  );

  /// Stable identifier.
  final String id;

  /// Name of the organization or program.
  final String name;

  /// Which shelf it sits on.
  final LifelineCategory category;

  /// True when only useful with children at home.
  final bool kidsOnly;

  /// One-line summary.
  final String tagline;

  /// Plain description.
  final String whatItActuallyIs;

  /// Honest eligibility.
  final String whoReallyQualifies;

  /// The limit, always present.
  final String theCatch;

  /// Rough time to apply, in minutes.
  final int applyMinutes;

  /// Link to the program's own page.
  final String url;

  /// Result of the last check.
  final LiveStatus liveStatus;

  /// What the last check saw.
  final String statusNote;

  /// When the last check ran.
  final DateTime lastCheckedAt;

  /// Returns a copy with a new check result.
  Lifeline withStatus({
    required LiveStatus status,
    required String note,
    required DateTime checkedAt,
  }) => Lifeline(
    id: id,
    name: name,
    category: category,
    kidsOnly: kidsOnly,
    tagline: tagline,
    whatItActuallyIs: whatItActuallyIs,
    whoReallyQualifies: whoReallyQualifies,
    theCatch: theCatch,
    applyMinutes: applyMinutes,
    url: url,
    liveStatus: status,
    statusNote: note,
    lastCheckedAt: checkedAt,
  );

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'category': category.wire,
    'kids_only': kidsOnly,
    'tagline': tagline,
    'what_it_actually_is': whatItActuallyIs,
    'who_really_qualifies': whoReallyQualifies,
    'the_catch': theCatch,
    'apply_minutes': applyMinutes,
    'url': url,
    'live_status': liveStatus.wire,
    'status_note': statusNote,
    'last_checked_at': formatWireInstant(lastCheckedAt),
  };
}

/// A spoken clip, named after its own SHA-256 digest.
final class AudioAsset {
  /// Creates an asset record.
  const AudioAsset({
    required this.url,
    required this.sha256,
    required this.durationSeconds,
    required this.bytes,
    required this.voiceId,
    required this.codec,
  });

  /// Reads an asset record for the reset named [clipId].
  factory AudioAsset.fromReader(JsonReader r, {required String clipId}) {
    final sha256 = r.string('sha256', maxLength: 64);
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) {
      throw r.error('sha256', 'expected 64 lower-case hex digits');
    }
    final url = r.httpsUrl('url');
    if (url != urlFor(clipId: clipId, sha256: sha256)) {
      throw r.error('url', 'must be the clip name plus its own hash');
    }
    return AudioAsset(
      url: url,
      sha256: sha256,
      durationSeconds: r.integer(
        'duration_seconds',
        min: 1,
        max: WireLimits.maxAudioSeconds,
      ),
      bytes: r.integer('bytes', min: 1, max: WireLimits.maxAudioBytes),
      voiceId: r.string('voice_id', maxLength: 80),
      codec: r.constant('codec', WireLimits.audioCodec),
    );
  }

  /// File name of a clip: `<clip_id>.<first 12 hex digits>.m4a`.
  static String fileNameFor({required String clipId, required String sha256}) =>
      '$clipId.${sha256.substring(0, 12)}.m4a';

  /// Public address of a clip.
  static String urlFor({required String clipId, required String sha256}) =>
      '${WireLimits.audioUrlPrefix}${fileNameFor(clipId: clipId, sha256: sha256)}';

  /// Public address.
  final String url;

  /// SHA-256 of the file, checked before playback.
  final String sha256;

  /// Length in whole seconds.
  final int durationSeconds;

  /// Size in bytes.
  final int bytes;

  /// Label for the voice direction used.
  final String voiceId;

  /// Codec name.
  final String codec;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'url': url,
    'sha256': sha256,
    'duration_seconds': durationSeconds,
    'bytes': bytes,
    'voice_id': voiceId,
    'codec': codec,
  };
}

/// One brief reset: a silent pacer, a transcript, and maybe a spoken clip.
final class ResetItem {
  /// Creates a reset.
  const ResetItem({
    required this.id,
    required this.situation,
    required this.title,
    required this.subtitle,
    required this.durationSeconds,
    required this.evidenceMechanism,
    required this.skepticNote,
    required this.citationUrl,
    required this.hapticPattern,
    required this.audio,
    required this.transcript,
  });

  /// Reads a reset.
  factory ResetItem.fromReader(JsonReader r) {
    final id = r.slug('id');
    final situation = r.string('situation', maxLength: 80);
    if (!RegExp(r'^[a-z0-9]+(?:_[a-z0-9]+)*$').hasMatch(situation)) {
      throw r.error('situation', 'expected lower-case words with underscores');
    }
    final haptic = HapticPattern.fromReader(r.object('haptic_pattern'));
    final issues = HapticPatternValidator.validate(haptic);
    if (issues.isNotEmpty) {
      throw r.error('haptic_pattern', issues.first.toString());
    }
    final audio = r.optionalObject('audio');
    return ResetItem(
      id: id,
      situation: situation,
      title: r.string('title', maxLength: 120),
      subtitle: r.string('subtitle', maxLength: 160),
      durationSeconds: r.integer(
        'duration_seconds',
        min: 60,
        max: WireLimits.maxAudioSeconds,
      ),
      evidenceMechanism: readWire(
        r,
        'evidence_mechanism',
        EvidenceMechanism.values,
      ),
      skepticNote: r.string('skeptic_note', maxLength: 500),
      citationUrl: r.httpsUrl('citation_url'),
      hapticPattern: haptic,
      audio: audio == null ? null : AudioAsset.fromReader(audio, clipId: id),
      transcript: r.string('transcript'),
    );
  }

  /// Stable identifier, also the clip name.
  final String id;

  /// The moment it is for, such as `parked_car_before_clinic`.
  final String situation;

  /// Title.
  final String title;

  /// Supporting line.
  final String subtitle;

  /// Planned length in seconds.
  final int durationSeconds;

  /// Research mechanism it leans on.
  final EvidenceMechanism evidenceMechanism;

  /// What the research does and does not show.
  final String skepticNote;

  /// Link to the cited study.
  final String citationUrl;

  /// Silent pacing pattern.
  final HapticPattern hapticPattern;

  /// Spoken clip, or null until one has been recorded and checked.
  final AudioAsset? audio;

  /// Every spoken word, verbatim.
  final String transcript;

  /// The transcript in pieces that a screen reader can step through.
  List<String> get paragraphs => transcript.split('\n\n');

  /// Returns a copy carrying [audio].
  ResetItem withAudio(AudioAsset? audio) => ResetItem(
    id: id,
    situation: situation,
    title: title,
    subtitle: subtitle,
    durationSeconds: durationSeconds,
    evidenceMechanism: evidenceMechanism,
    skepticNote: skepticNote,
    citationUrl: citationUrl,
    hapticPattern: hapticPattern,
    audio: audio,
    transcript: transcript,
  );

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'id': id,
    'situation': situation,
    'title': title,
    'subtitle': subtitle,
    'duration_seconds': durationSeconds,
    'evidence_mechanism': evidenceMechanism.wire,
    'skeptic_note': skepticNote,
    'citation_url': citationUrl,
    'haptic_pattern': hapticPattern.toJson(),
    'audio': audio?.toJson(),
    'transcript': transcript,
  };
}

/// A boundary text the reader can copy.
final class ShieldScript {
  /// Creates a script.
  const ShieldScript({
    required this.id,
    required this.category,
    required this.title,
    required this.promptHint,
    required this.body,
  });

  /// Reads a script.
  factory ShieldScript.fromReader(JsonReader r) => ShieldScript(
    id: r.slug('id'),
    category: readWire(r, 'category', ScriptCategory.values),
    title: r.string('title', maxLength: 160),
    promptHint: r.string('prompt_hint', maxLength: 240),
    body: r.string('body', maxLength: 1200),
  );

  /// Stable identifier.
  final String id;

  /// Which kind of boundary.
  final ScriptCategory category;

  /// Title.
  final String title;

  /// When to use it.
  final String promptHint;

  /// The text, which may hold `[Name]`, `[Partner]` or `[Day]`.
  final String body;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'id': id,
    'category': category.wire,
    'title': title,
    'prompt_hint': promptHint,
    'body': body,
  };
}

/// A five-minute conversation that is not about cancer.
final class StillUsPrompt {
  /// Creates a prompt.
  const StillUsPrompt({
    required this.id,
    required this.title,
    required this.body,
    required this.minutes,
  });

  /// Reads a prompt.
  factory StillUsPrompt.fromReader(JsonReader r) => StillUsPrompt(
    id: r.slug('id'),
    title: r.string('title', maxLength: 120),
    body: r.string('body', maxLength: 500),
    minutes: r.integer('minutes', min: 1, max: 30),
  );

  /// Stable identifier.
  final String id;

  /// Title.
  final String title;

  /// The prompt.
  final String body;

  /// Rough length in minutes.
  final int minutes;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'minutes': minutes,
  };
}

/// A phone line that is always on the crisis card.
final class CrisisHelpline {
  /// Creates a helpline.
  const CrisisHelpline({
    required this.name,
    required this.actionLabel,
    required this.phoneOrSms,
    required this.url,
    required this.availability,
    this.chatUrl,
    this.supportsSms,
    this.smsBody,
    this.reassurance,
  });

  /// Reads a helpline.
  factory CrisisHelpline.fromReader(JsonReader r) {
    final phone = r.string('phone_or_sms', maxLength: 20);
    if (!RegExp(r'^\d[\d-]*\d$').hasMatch(phone)) {
      throw r.error('phone_or_sms', 'expected digits and hyphens');
    }
    return CrisisHelpline(
      name: r.string('name', maxLength: 120),
      actionLabel: r.string('action_label', maxLength: 80),
      phoneOrSms: phone,
      url: r.httpsUrl('url'),
      availability: r.string('availability', maxLength: 200),
      chatUrl: r.optionalHttpsUrl('chat_url'),
      supportsSms: r.optionalBoolean('supports_sms'),
      smsBody: r.optionalString('sms_body', maxLength: 80),
      reassurance: r.optionalString('reassurance', maxLength: 240),
    );
  }

  /// Name of the line.
  final String name;

  /// Button text.
  final String actionLabel;

  /// Number to dial, digits and hyphens.
  final String phoneOrSms;

  /// The line's own page.
  final String url;

  /// Hours, cost and place.
  final String availability;

  /// Direct online chat link, if the line offers one.
  final String? chatUrl;

  /// Whether the number accepts SMS texts.
  final bool? supportsSms;

  /// Optional prefilled SMS keyword or body.
  final String? smsBody;

  /// Calm reassurance line shown below availability.
  final String? reassurance;

  /// Writes the wire form.
  Map<String, Object?> toJson() => {
    'name': name,
    'action_label': actionLabel,
    'phone_or_sms': phoneOrSms,
    'url': url,
    'availability': availability,
    'chat_url': chatUrl,
    'supports_sms': supportsSms,
    'sms_body': smsBody,
    'reassurance': reassurance,
  };
}

/// Everything the app and website show, in one signed document.
final class Edition {
  /// Creates an edition. Use [Edition.fromJson] for untrusted input.
  const Edition({
    required this.editionDate,
    required this.publishedAt,
    required this.weeklyDrop,
    required this.lifelines,
    required this.resets,
    required this.shieldScripts,
    required this.stillUsPrompts,
    required this.crisisHelplines,
    required this.retiredIds,
  });

  /// Reads and checks a decoded payload.
  factory Edition.fromJson(Object? json) {
    final r = JsonReader(json, r'$');
    r
      ..constant('format', WireLimits.editionFormat)
      ..integer('version', min: WireLimits.version, max: WireLimits.version);
    final retired = r.strings('retired_ids', max: 2000);
    final edition = Edition(
      editionDate: r.date('edition_date'),
      publishedAt: r.instant('published_at'),
      weeklyDrop: [
        for (final item in r.objects(
          'weekly_drop',
          max: WireLimits.maxWeeklyDrop,
        ))
          WeeklyDropItem.fromReader(item),
      ],
      lifelines: [
        for (final item in r.objects('lifelines', min: 1, max: 200))
          Lifeline.fromReader(item),
      ],
      resets: [
        for (final item in r.objects('resets', min: 1, max: 100))
          ResetItem.fromReader(item),
      ],
      shieldScripts: [
        for (final item in r.objects('shield_scripts', min: 1, max: 200))
          ShieldScript.fromReader(item),
      ],
      stillUsPrompts: [
        for (final item in r.objects('still_us_prompts', min: 1, max: 200))
          StillUsPrompt.fromReader(item),
      ],
      crisisHelplines: [
        for (final item in r.objects('crisis_helplines', min: 1, max: 10))
          CrisisHelpline.fromReader(item),
      ],
      retiredIds: retired,
    );
    _requireUnique(r, 'weekly_drop', [
      for (final i in edition.weeklyDrop) i.id,
    ]);
    _requireUnique(r, 'lifelines', [for (final i in edition.lifelines) i.id]);
    _requireUnique(r, 'resets', [for (final i in edition.resets) i.id]);
    _requireUnique(r, 'shield_scripts', [
      for (final i in edition.shieldScripts) i.id,
    ]);
    _requireUnique(r, 'still_us_prompts', [
      for (final i in edition.stillUsPrompts) i.id,
    ]);
    final active = edition.activeIds;
    for (final id in retired) {
      if (active.contains(id)) {
        throw r.error('retired_ids', '"$id" is both live and retired');
      }
    }
    if (!edition.crisisHelplines.any(
      (h) => h.phoneOrSms == WireLimits.crisisNumber,
    )) {
      throw r.error('crisis_helplines', '988 must always be listed');
    }
    return edition;
  }

  static void _requireUnique(JsonReader r, String key, List<String> ids) {
    final seen = <String>{};
    for (var i = 0; i < ids.length; i++) {
      if (!seen.add(ids[i])) {
        throw r.error('$key[$i].id', '"${ids[i]}" appears twice');
      }
    }
  }

  /// Day this edition is for, `YYYY-MM-DD`.
  final String editionDate;

  /// When it was signed.
  final DateTime publishedAt;

  /// At most four cards.
  final List<WeeklyDropItem> weeklyDrop;

  /// The field guide.
  final List<Lifeline> lifelines;

  /// The resets.
  final List<ResetItem> resets;

  /// The boundary texts.
  final List<ShieldScript> shieldScripts;

  /// The off-topic prompts.
  final List<StillUsPrompt> stillUsPrompts;

  /// The crisis card.
  final List<CrisisHelpline> crisisHelplines;

  /// Identifiers that must not be shown again.
  final List<String> retiredIds;

  /// Every identifier in use across all sections.
  Set<String> get activeIds => {
    for (final i in weeklyDrop) i.id,
    for (final i in lifelines) i.id,
    for (final i in resets) i.id,
    for (final i in shieldScripts) i.id,
    for (final i in stillUsPrompts) i.id,
  };

  /// Writes the wire form, in the documented key order.
  Map<String, Object?> toJson() => {
    'format': WireLimits.editionFormat,
    'version': WireLimits.version,
    'edition_date': editionDate,
    'published_at': formatWireInstant(publishedAt),
    'weekly_drop': [for (final i in weeklyDrop) i.toJson()],
    'lifelines': [for (final i in lifelines) i.toJson()],
    'resets': [for (final i in resets) i.toJson()],
    'shield_scripts': [for (final i in shieldScripts) i.toJson()],
    'still_us_prompts': [for (final i in stillUsPrompts) i.toJson()],
    'crisis_helplines': [for (final i in crisisHelplines) i.toJson()],
    'retired_ids': retiredIds,
  };
}

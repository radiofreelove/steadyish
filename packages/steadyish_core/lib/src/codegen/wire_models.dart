import '../enums/wire_enums.dart';
import '../haptics/haptic_validator.dart';
import '../model/wire_limits.dart';

/// One field of a wire model, as the Swift generator needs it.
final class WireField {
  /// Creates a field. [read] is the Swift call that decodes it.
  const WireField(this.wire, this.type, this.read);

  /// Free text up to [max] characters.
  WireField.text(String wire, int max)
    : this(wire, 'String', 'text(.{}, max: $max)');

  /// Optional free text up to [max] characters.
  WireField.optionalText(String wire, int max)
    : this(wire, 'String?', 'optionalText(.{}, max: $max)');

  /// Lower-case words joined by hyphens.
  const WireField.slug(String wire) : this(wire, 'String', 'slug(.{})');

  /// A plain https link.
  const WireField.link(String wire) : this(wire, 'String', 'link(.{})');

  /// An optional plain https link.
  const WireField.optionalLink(String wire)
    : this(wire, 'String?', 'optionalLink(.{})');

  /// A calendar day.
  const WireField.day(String wire) : this(wire, 'String', 'day(.{})');

  /// A UTC instant.
  const WireField.instant(String wire) : this(wire, 'String', 'instant(.{})');

  /// A whole number in a range.
  WireField.whole(String wire, int min, int max)
    : this(wire, 'Int', 'whole(.{}, $min...$max)');

  /// True or false.
  const WireField.flag(String wire)
    : this(wire, 'Bool', 'decode(Bool.self, forKey: .{})');

  /// An optional true or false flag.
  const WireField.optionalFlag(String wire)
    : this(wire, 'Bool?', 'optionalFlag(.{})');

  /// A frozen name or a nested object of type [type].
  WireField.value(String wire, String type)
    : this(wire, type, 'decode($type.self, forKey: .{})');

  /// A nested object that may be null.
  WireField.optional(String wire, String type)
    : this(wire, '$type?', 'decodeIfPresent($type.self, forKey: .{})');

  /// A list of [type].
  WireField.list(String wire, String type, int min, int max)
    : this(wire, '[$type]', 'list(.{}, of: $type.self, $min...$max)');

  /// A list of text values.
  WireField.texts(String wire, int min, int max)
    : this(wire, '[String]', 'texts(.{}, $min...$max)');

  /// A fixed string.
  WireField.constant(String wire, String value)
    : this(wire, 'String', 'constant(.{}, "$value")');

  /// Name in JSON.
  final String wire;

  /// Swift type.
  final String type;

  /// Swift expression after `try c.`, with `{}` for the property name.
  final String read;

  /// Name in Swift.
  String get property =>
      wire.replaceAllMapped(RegExp('_([a-z0-9])'), (m) => m[1]!.toUpperCase());
}

/// One wire model.
final class WireModel {
  /// Creates a model.
  const WireModel(
    this.name,
    this.doc,
    this.fields, {
    this.checksItself = false,
  });

  /// Swift type name, same as in Dart.
  final String name;

  /// Doc comment.
  final String doc;

  /// Fields in wire order.
  final List<WireField> fields;

  /// Whether the Swift app adds a `validate()` for rules that span fields.
  final bool checksItself;
}

int get _anyInt => 1 << 31;

/// Every model in the payload, leaves first.
///
/// `codegen_test.dart` compares this table with the JSON the Dart models
/// write, and the shared invalid cases hold both decoders to one set of
/// answers.
final List<WireModel> wireModels = [
  WireModel('PrimarySource', 'The source a Weekly Drop card came from.', [
    WireField.text('title', 600),
    WireField.text('publisher', 200),
    const WireField.link('url'),
    const WireField.day('published_on'),
  ]),
  WireModel('AuditStamp', 'Which checks a card passed.', [
    WireField.whole('rules_passed', 1, 999),
    WireField.text('drafter_model', 120),
    WireField.texts('auditor_models', 2, 4),
  ]),
  WireModel('Takeaway', 'One labelled line on a Weekly Drop card.', [
    WireField.text('label', 60),
    WireField.text('text', 400),
  ]),
  WireModel('WeeklyDropItem', 'One card in the finite Weekly Drop.', [
    const WireField.slug('id'),
    WireField.value('kind', '$DropKind'),
    WireField.text('badge', 120),
    WireField.text('headline', 240),
    WireField.text('why_this_helps_at_40', 900),
    WireField.list('key_takeaways', 'Takeaway', 2, 3),
    WireField.text('skeptic_note', 500),
    WireField.value('primary_source', 'PrimarySource'),
    WireField.value('audit', 'AuditStamp'),
  ]),
  WireModel('Lifeline', 'One program in the field guide.', [
    const WireField.slug('id'),
    WireField.text('name', 120),
    WireField.value('category', '$LifelineCategory'),
    const WireField.flag('kids_only'),
    WireField.text('tagline', 200),
    WireField.text('what_it_actually_is', 700),
    WireField.text('who_really_qualifies', 600),
    WireField.text('the_catch', 500),
    WireField.whole('apply_minutes', 1, 600),
    const WireField.link('url'),
    WireField.value('live_status', '$LiveStatus'),
    WireField.text('status_note', 300),
    const WireField.instant('last_checked_at'),
  ]),
  WireModel('HapticPattern', 'Timing and strength of one silent pattern.', [
    WireField.whole('cycles', 0, _anyInt),
    WireField.whole('inhale_ms', 0, _anyInt),
    WireField.whole('top_up_inhale_ms', 0, _anyInt),
    WireField.whole('exhale_ms', 0, _anyInt),
    WireField.whole('pause_ms', 0, _anyInt),
    WireField.whole('intensity_milli', 0, _anyInt),
  ], checksItself: true),
  WireModel('AudioAsset', 'A spoken clip, named after its own digest.', [
    const WireField.link('url'),
    const WireField('sha256', 'String', 'sha256(.{})'),
    WireField.whole('duration_seconds', 1, WireLimits.maxAudioSeconds),
    WireField.whole('bytes', 1, WireLimits.maxAudioBytes),
    WireField.text('voice_id', 80),
    WireField.constant('codec', WireLimits.audioCodec),
  ]),
  WireModel('ResetItem', 'One brief reset.', [
    const WireField.slug('id'),
    const WireField('situation', 'String', 'situation(.{})'),
    WireField.text('title', 120),
    WireField.text('subtitle', 160),
    WireField.whole('duration_seconds', 60, WireLimits.maxAudioSeconds),
    WireField.value('evidence_mechanism', '$EvidenceMechanism'),
    WireField.text('skeptic_note', 500),
    const WireField.link('citation_url'),
    WireField.value('haptic_pattern', 'HapticPattern'),
    WireField.optional('audio', 'AudioAsset'),
    WireField.text('transcript', 6000),
  ], checksItself: true),
  WireModel('ShieldScript', 'A boundary text the reader can copy.', [
    const WireField.slug('id'),
    WireField.value('category', '$ScriptCategory'),
    WireField.text('title', 160),
    WireField.text('prompt_hint', 240),
    WireField.text('body', 1200),
  ]),
  WireModel('StillUsPrompt', 'A conversation that is not about cancer.', [
    const WireField.slug('id'),
    WireField.text('title', 120),
    WireField.text('body', 500),
    WireField.whole('minutes', 1, 30),
  ]),
  WireModel('CrisisHelpline', 'A phone line on the crisis card.', [
    WireField.text('name', 120),
    WireField.text('action_label', 80),
    const WireField('phone_or_sms', 'String', 'phone(.{})'),
    const WireField.link('url'),
    WireField.text('availability', 200),
    const WireField.optionalLink('chat_url'),
    const WireField.optionalFlag('supports_sms'),
    WireField.optionalText('sms_body', 80),
    WireField.optionalText('reassurance', 240),
  ]),
  WireModel('Edition', 'Everything the app shows, in one signed document.', [
    WireField.constant('format', WireLimits.editionFormat),
    WireField.whole('version', WireLimits.version, WireLimits.version),
    const WireField.day('edition_date'),
    const WireField.instant('published_at'),
    WireField.list(
      'weekly_drop',
      'WeeklyDropItem',
      0,
      WireLimits.maxWeeklyDrop,
    ),
    WireField.list('lifelines', 'Lifeline', 1, 200),
    WireField.list('resets', 'ResetItem', 1, 100),
    WireField.list('shield_scripts', 'ShieldScript', 1, 200),
    WireField.list('still_us_prompts', 'StillUsPrompt', 1, 200),
    WireField.list('crisis_helplines', 'CrisisHelpline', 1, 10),
    WireField.texts('retired_ids', 0, 2000),
  ], checksItself: true),
];

/// Haptic limits, repeated in Swift by name.
const hapticLimits = <String, int>{
  'minCycles': HapticPatternValidator.minCycles,
  'maxCycles': HapticPatternValidator.maxCycles,
  'minSegmentMs': HapticPatternValidator.minSegmentMs,
  'maxSegmentMs': HapticPatternValidator.maxSegmentMs,
  'minIntensityMilli': HapticPatternValidator.minIntensityMilli,
  'maxIntensityMilli': HapticPatternValidator.maxIntensityMilli,
};

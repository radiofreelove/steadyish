import '../design/crisis_helplines.dart';
import '../json/json_reader.dart';
import '../model/edition.dart';

/// The hand-checked content in `config/`, before any weekly news or live
/// status is added.
final class SeedContent {
  /// Creates seed content.
  const SeedContent({
    required this.lifelines,
    required this.resets,
    required this.shieldScripts,
    required this.stillUsPrompts,
  });

  /// Reads the three decoded config files.
  ///
  /// The files hold the same fields as the wire format, with two
  /// conveniences: a transcript is a list of paragraphs, and lifelines share
  /// one research date.
  factory SeedContent.fromConfig({
    required Object? lifelines,
    required Object? resets,
    required Object? shield,
  }) {
    final guide = JsonReader(lifelines, 'lifelines_seed');
    final researched = '${guide.date('researched_on')}T00:00:00Z';
    final tools = JsonReader(shield, 'shield_seed');
    return SeedContent(
      lifelines: [
        for (final item in _maps(lifelines, 'lifelines'))
          Lifeline.fromReader(
            JsonReader({
              ...item,
              'last_checked_at': researched,
            }, 'lifelines_seed.${item['id']}'),
          ),
      ],
      resets: [
        for (final item in _maps({'resets': resets}, 'resets'))
          ResetItem.fromReader(
            JsonReader({
              'audio': null,
              ...item,
              'transcript': joinParagraphs(item['transcript']),
            }, 'resets_seed.${item['id']}'),
          ),
      ],
      shieldScripts: [
        for (final r in tools.objects('shield_scripts', min: 1, max: 200))
          ShieldScript.fromReader(r),
      ],
      stillUsPrompts: [
        for (final r in tools.objects('still_us_prompts', min: 1, max: 200))
          StillUsPrompt.fromReader(r),
      ],
    );
  }

  static List<Map<String, Object?>> _maps(Object? json, String key) {
    final list = json is Map<String, Object?> ? json[key] : null;
    if (list is! List<Object?> || list.any((i) => i is! Map<String, Object?>)) {
      throw WireFormatException(key, 'expected a list of objects');
    }
    return list.cast<Map<String, Object?>>();
  }

  /// Joins transcript paragraphs with one blank line between them.
  static String joinParagraphs(Object? paragraphs) {
    if (paragraphs is! List<Object?> ||
        paragraphs.any((p) => p is! String || p.trim().isEmpty)) {
      throw const WireFormatException(
        'transcript',
        'expected a list of paragraphs',
      );
    }
    return paragraphs.join('\n\n');
  }

  /// The field guide.
  final List<Lifeline> lifelines;

  /// The resets, silent until their clips are recorded.
  final List<ResetItem> resets;

  /// The boundary texts.
  final List<ShieldScript> shieldScripts;

  /// The off-topic prompts.
  final List<StillUsPrompt> stillUsPrompts;

  /// Builds a complete edition around this content.
  Edition toEdition({
    required DateTime publishedAt,
    List<WeeklyDropItem> weeklyDrop = const [],
    List<Lifeline>? lifelines,
    List<ResetItem>? resets,
    List<String> retiredIds = const [],
  }) => Edition(
    editionDate: publishedAt.toUtc().toIso8601String().substring(0, 10),
    publishedAt: publishedAt.toUtc(),
    weeklyDrop: weeklyDrop,
    lifelines: lifelines ?? this.lifelines,
    resets: resets ?? this.resets,
    shieldScripts: shieldScripts,
    stillUsPrompts: stillUsPrompts,
    crisisHelplines: crisisHelplines,
    retiredIds: retiredIds,
  );
}

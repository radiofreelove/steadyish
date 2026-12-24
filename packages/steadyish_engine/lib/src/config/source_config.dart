import 'package:steadyish_core/steadyish_core.dart';

/// How a source is read.
enum SourceFormat {
  /// An RSS feed.
  rss('rss'),

  /// A saved PubMed search.
  pubmed('pubmed'),

  /// A saved Europe PMC search.
  europePmc('europe_pmc'),

  /// One fund's own page. The Monday sweep reads these.
  fundStatus('fund_status'),

  /// Every program in the field guide. The Monday sweep reads these.
  lifelinesProbe('lifelines_probe');

  const SourceFormat(this.wire);

  /// Name in the config file.
  final String wire;
}

/// One entry in `config/sources.json`.
final class SourceConfig {
  /// Creates an entry.
  const SourceConfig({
    required this.id,
    required this.format,
    required this.url,
    required this.publisher,
    required this.query,
    required this.days,
    required this.maxItems,
    required this.licenseTier,
    required this.itemKind,
    required this.mustMatchAny,
  });

  /// Reads the whole file.
  static List<SourceConfig> readAll(Object? json) => [
    for (final r in JsonReader(json, r'$').objects('sources', min: 1, max: 40))
      SourceConfig(
        id: r.string('id', maxLength: 60),
        format: SourceFormat.values.firstWhere(
          (f) => f.wire == r.string('kind', maxLength: 40),
          orElse: () => throw r.error('kind', 'unknown source kind'),
        ),
        url: Uri.parse(r.httpsUrl('url')),
        publisher: r.string('publisher', maxLength: 80),
        query: r.keys.contains('query')
            ? r.string('query', maxLength: 4000)
            : '',
        days: r.integer('days', min: 1, max: 90),
        maxItems: r.integer('max_items', min: 1, max: 50),
        licenseTier: r.string('license_tier', maxLength: 40),
        itemKind: SourceKind.values.byName(
          r.string('item_kind', maxLength: 20),
        ),
        mustMatchAny: r.strings('must_match_any'),
      ),
  ];

  /// Name in logs and in the database.
  final String id;

  /// How to read it.
  final SourceFormat format;

  /// Address of the feed or the API.
  final Uri url;

  /// Name shown as the publisher when a story names none.
  final String publisher;

  /// Search, for sources that take one.
  final String query;

  /// How far back to look.
  final int days;

  /// Most stories to read in one run.
  final int maxItems;

  /// How much of the text may be kept.
  final String licenseTier;

  /// What its stories are.
  final SourceKind itemKind;

  /// Words of which a story must hold at least one. Empty means any story.
  final List<String> mustMatchAny;

  /// Whether the drop run reads it. The Monday sweep covers the others.
  bool get isFeed => switch (format) {
    SourceFormat.rss || SourceFormat.pubmed || SourceFormat.europePmc => true,
    SourceFormat.fundStatus || SourceFormat.lifelinesProbe => false,
  };

  /// Whether [text] is on topic.
  bool matches(String text) {
    final lower = text.toLowerCase();
    return mustMatchAny.isEmpty || mustMatchAny.any(lower.contains);
  }
}

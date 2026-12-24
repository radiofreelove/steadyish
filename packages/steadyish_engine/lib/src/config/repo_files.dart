import 'dart:convert';
import 'dart:io';

import 'package:steadyish_core/steadyish_core.dart';

import 'source_config.dart';

/// The checked-out repository, which holds every setting the engine uses.
final class RepoFiles {
  /// Uses [root] as the repository folder.
  RepoFiles(this.root);

  /// Walks up from [from], or the current folder, to the repository root.
  factory RepoFiles.find([Directory? from]) {
    var dir = (from ?? Directory.current).absolute;
    while (!File('${dir.path}/config/site.json').existsSync()) {
      if (dir.parent.path == dir.path) {
        throw StateError('Run this from inside the steadyish repository.');
      }
      dir = dir.parent;
    }
    return RepoFiles(dir);
  }

  /// Repository folder.
  final Directory root;

  /// File at [path], which starts at the repository root.
  File file(String path) => File('${root.path}/$path');

  /// Folder at [path], which starts at the repository root.
  Directory folder(String path) => Directory('${root.path}/$path');

  /// Reads a text file.
  String text(String path) => file(path).readAsStringSync();

  /// Reads a JSON file.
  Object? json(String path) => jsonDecode(text(path));

  /// Every file in [path] whose name ends in [suffix], in name order.
  ///
  /// Paths come back relative to the repository root.
  List<String> list(String path, {String suffix = '', bool deep = true}) {
    final dir = folder(path);
    if (!dir.existsSync()) return const [];
    return [
      for (final entity in dir.listSync(recursive: deep, followLinks: false))
        if (entity is File && entity.path.endsWith(suffix))
          entity.path.substring(root.path.length + 1),
    ]..sort();
  }

  /// Names and addresses.
  late final SiteConfig site = SiteConfig.fromJson(json('config/site.json'));

  /// Models, prices and caps.
  late final AiModels models = AiModels.fromJson(json('config/ai_models.json'));

  /// Trusted public keys.
  late final EditionKeyring keyring = EditionKeyring.fromJson(
    json('config/edition_keys.json'),
  );

  /// Hand-checked content.
  late final SeedContent seed = SeedContent.fromConfig(
    lifelines: json('config/lifelines_seed.json'),
    resets: json('config/resets_seed.json'),
    shield: json('config/shield_seed.json'),
  );

  /// The eight places new stories come from.
  late final List<SourceConfig> sources = SourceConfig.readAll(
    json('config/sources.json'),
  );

  /// How to check each program.
  late final Map<String, WatchPlan> watchPlans = WatchPlan.readAll(
    json('config/lifelines_seed.json'),
  );
}

/// Optional hints for checking one program's page.
final class WatchPlan {
  /// Creates a plan.
  const WatchPlan({this.closedPhrases = const [], this.manyOffers = false});

  /// Reads the plan of every program in `config/lifelines_seed.json`.
  static Map<String, WatchPlan> readAll(Object? json) => {
    for (final r in JsonReader(
      json,
      'lifelines_seed',
    ).objects('lifelines', min: 1, max: 200))
      r.slug('id'): WatchPlan(
        closedPhrases: r.keys.contains('closed_phrases')
            ? r.strings('closed_phrases')
            : const [],
        manyOffers: r.keys.contains('many_offers') && r.boolean('many_offers'),
      ),
  };

  /// Extra wording that means "closed" on this page only.
  final List<String> closedPhrases;

  /// True when one page lists many funds, groups or dates. One closed entry
  /// says nothing about the others, and neither does one open entry.
  final bool manyOffers;

  /// Everything that means "closed" on this page.
  RegExp get closedPattern => closedPhrases.isEmpty
      ? GrantPatterns.closed
      : RegExp(
          [
            GrantPatterns.closedSource,
            ...closedPhrases.map(RegExp.escape),
          ].join('|'),
          caseSensitive: false,
        );
}

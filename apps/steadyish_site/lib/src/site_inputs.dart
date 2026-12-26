import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:steadyish_core/steadyish_core.dart';

import 'correction.dart';

/// Finds the repository root by walking up from the working directory.
Directory findRepositoryRoot() {
  var folder = Directory.current.absolute;
  while (!File('${folder.path}/config/site.json').existsSync()) {
    if (folder.parent.path == folder.path) {
      throw StateError('Run this inside the Steadyish repository.');
    }
    folder = folder.parent;
  }
  return folder;
}

/// Everything the website is made from.
final class SiteInputs {
  const SiteInputs._({
    required this.site,
    required this.tokens,
    required this.models,
    required this.keyring,
    required this.seed,
    required this.edition,
    required this.publishers,
    required this.corrections,
    required this.tokenCss,
    required this.css,
    required this.pacerScript,
    required this.assets,
  });

  /// Reads the repository at [root].
  factory SiteInputs.read(Directory root) {
    File file(String path) => File('${root.path}/$path');
    Object? json(String path) => jsonDecode(file(path).readAsStringSync());
    const web = 'apps/steadyish_site/web';

    final lifelines = json('config/lifelines_seed.json');
    final seed = SeedContent.fromConfig(
      lifelines: lifelines,
      resets: json('config/resets_seed.json'),
      shield: json('config/shield_seed.json'),
    );
    final sources = JsonReader(json('config/sources.json'), 'sources');
    final fixes = JsonReader(json('config/corrections.json'), 'corrections');
    return SiteInputs._(
      site: SiteConfig.fromJson(json('config/site.json')),
      tokens: DesignTokens.fromJson(json('config/design_tokens.json')),
      models: AiModels.fromJson(json('config/ai_models.json')),
      keyring: EditionKeyring.fromJson(json('config/edition_keys.json')),
      seed: seed,
      edition: seed.toEdition(publishedAt: seed.lifelines.first.lastCheckedAt),
      publishers: {
        for (final source in sources.objects('sources', min: 1, max: 40))
          source.string('publisher', maxLength: 120),
      },
      corrections: [
        for (final fix in fixes.objects('corrections', min: 0, max: 500))
          Correction.fromReader(fix),
      ],
      tokenCss: file('$web/styles/tokens.g.css').readAsStringSync(),
      css: file('$web/styles/site.css').readAsStringSync(),
      pacerScript: file('$web/scripts/pacer.js').readAsStringSync(),
      assets: {
        for (final name in const [
          'display/Anybody',
          'body/RadioCanada',
          'mono/MartianMono',
        ])
          'fonts/${name.split('/').last}.woff2': file(
            'assets/fonts/$name.woff2',
          ).readAsBytesSync(),
        for (final name in const [
          'icon.svg',
          'apple-touch-icon.png',
          'social-card.png',
        ])
          name: file('$web/$name').readAsBytesSync(),
      },
    );
  }

  /// Names and addresses.
  final SiteConfig site;

  /// Colors, for the browser's own toolbar.
  final DesignTokens tokens;

  /// Models and spending limits, for the methodology page.
  final AiModels models;

  /// Keys a live edition may be signed with.
  final EditionKeyring keyring;

  /// Hand-checked content.
  final SeedContent seed;

  /// What the pages show: the seed, or the live edition.
  final Edition edition;

  /// Everyone whose public pages get read for news.
  final Set<String> publishers;

  /// Things we got wrong.
  final List<Correction> corrections;

  /// Generated variables and palettes.
  final String tokenCss;

  /// The hand-written stylesheet.
  final String css;

  /// The local script for the home-page breathing pacer.
  final String pacerScript;

  /// Fonts and pictures, by the path they are served at.
  final Map<String, Uint8List> assets;

  SiteInputs _copy({Edition? edition, List<Correction>? corrections}) =>
      SiteInputs._(
        site: site,
        tokens: tokens,
        models: models,
        keyring: keyring,
        seed: seed,
        edition: edition ?? this.edition,
        publishers: publishers,
        corrections: corrections ?? this.corrections,
        tokenCss: tokenCss,
        css: css,
        pacerScript: pacerScript,
        assets: assets,
      );

  /// Shows the edition in [envelope] once its signature checks out.
  ///
  /// Throws [EditionVerificationException] when it does not.
  Future<SiteInputs> withLiveEdition(
    List<int> envelope, {
    EditionKeyring? keyring,
    DateTime? now,
  }) async {
    final verified =
        await EditionVerifier(trustedKeys: (keyring ?? this.keyring).keys)
            .verify(
              envelope,
              watermark: const WatermarkGuard(),
              now: now ?? DateTime.now().toUtc(),
            );
    return withEdition(verified.edition);
  }

  /// The same site showing [edition], which the caller has already checked.
  SiteInputs withEdition(Edition edition) => _copy(edition: edition);

  /// The same site with other [corrections].
  SiteInputs withCorrections(List<Correction> corrections) =>
      _copy(corrections: corrections);
}

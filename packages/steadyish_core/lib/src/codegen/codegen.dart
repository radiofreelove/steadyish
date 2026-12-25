import 'dart:convert';

import '../config/site_config.dart';
import '../crypto/signed_edition.dart';
import '../design/design_tokens.dart';
import '../json/json_reader.dart';
import '../seed/seed_content.dart';
import 'css_tokens.dart';
import 'flutter_tokens.dart';
import 'icon_art.dart';
import 'swift_contract.dart';
import 'vectors.dart';

/// Everything codegen reads.
final class CodegenInputs {
  const CodegenInputs._({
    required this.tokens,
    required this.site,
    required this.keyring,
    required this.seed,
    required this.seedDate,
  });

  /// Reads the decoded config files and refuses tokens that break a rule.
  factory CodegenInputs.fromConfig({
    required Object? tokens,
    required Object? site,
    required Object? keys,
    required Object? lifelines,
    required Object? resets,
    required Object? shield,
  }) {
    final design = DesignTokens.fromJson(tokens);
    final problems = design.problems();
    if (problems.isNotEmpty) {
      throw WireFormatException('design_tokens.json', problems.join('\n'));
    }
    return CodegenInputs._(
      tokens: design,
      site: SiteConfig.fromJson(site),
      keyring: EditionKeyring.fromJson(keys),
      seed: SeedContent.fromConfig(
        lifelines: lifelines,
        resets: resets,
        shield: shield,
      ),
      seedDate: DateTime.parse(
        '${JsonReader(lifelines, 'lifelines_seed').date('researched_on')}T00:00:00Z',
      ),
    );
  }

  /// Colors, type, sizes and the haptic envelope.
  final DesignTokens tokens;

  /// Names and addresses.
  final SiteConfig site;

  /// Trusted public keys.
  final EditionKeyring keyring;

  /// Hand-checked content.
  final SeedContent seed;

  /// Day the content was researched, which dates the bundled edition.
  final DateTime seedDate;
}

/// Turns config and core constants into committed files.
abstract final class Codegen {
  /// Returns file contents by repository path.
  static Future<Map<String, String>> build(CodegenInputs inputs) async {
    final seedEdition = inputs.seed.toEdition(publishedAt: inputs.seedDate);
    return {
      'apps/steadyish_flutter/lib/src/generated/design_tokens.g.dart':
          flutterTokens(inputs.tokens),
      'apps/steadyish_site/web/styles/tokens.g.css': cssTokens(inputs.tokens),
      for (final art in IconArt.values) art.path: iconSvg(inputs.tokens, art),
      'ios/Steadyish/Generated/SteadyishContract.swift': swiftContract(inputs),
      'ios/Steadyish/Resources/seed_edition.json': prettyJson(
        seedEdition.toJson(),
      ),
      for (final MapEntry(:key, :value) in (await sharedVectors(
        tokens: inputs.tokens,
        seedEdition: seedEdition,
      )).entries)
        'test_vectors/$key.json': prettyJson(value),
    };
  }
}

/// Indented JSON with a final newline.
String prettyJson(Object? value) =>
    '${const JsonEncoder.withIndent('  ').convert(value)}\n';

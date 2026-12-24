import 'dart:convert';
import 'dart:io';

import 'package:steadyish_core/codegen.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';
import 'support/sample_edition.dart';

CodegenInputs _inputs() => CodegenInputs.fromConfig(
  tokens: readJson('config/design_tokens.json'),
  site: readJson('config/site.json'),
  keys: readJson('config/edition_keys.json'),
  lifelines: readJson('config/lifelines_seed.json'),
  resets: readJson('config/resets_seed.json'),
  shield: readJson('config/shield_seed.json'),
);

void main() {
  late Map<String, String> files;
  setUpAll(() async => files = await Codegen.build(_inputs()));

  test('writes the documented files and nothing else', () {
    expect(files.keys.toList()..sort(), [
      'apps/steadyish_flutter/lib/src/generated/design_tokens.g.dart',
      'apps/steadyish_site/web/styles/tokens.g.css',
      'ios/Steadyish/Generated/SteadyishContract.swift',
      'ios/Steadyish/Resources/seed_edition.json',
      'test_vectors/audio_sha256_vectors.json',
      'test_vectors/design_wcag_vectors.json',
      'test_vectors/ed25519_rfc8032.json',
      'test_vectors/edition_invalid_cases.json',
      'test_vectors/edition_valid_triad.json',
      'test_vectors/haptic_pattern_vectors.json',
      'test_vectors/script_interpolation_vectors.json',
      'test_vectors/state_machine_vectors.json',
    ]);
  });

  test('gives the same bytes every time', () async {
    expect(await Codegen.build(_inputs()), files);
  });

  test('matches what is committed', () {
    for (final MapEntry(key: path, value: content) in files.entries) {
      final file = File('${repoRoot().path}/$path');
      expect(file.existsSync(), isTrue, reason: '$path is missing');
      expect(
        file.readAsStringSync() == content,
        isTrue,
        reason: '$path is out of date. Run: dart run steadyish_engine codegen',
      );
    }
  });

  test('CSS carries every color of every palette', () {
    final css = files['apps/steadyish_site/web/styles/tokens.g.css']!;
    final tokens = DesignTokens.fromJson(readJson('config/design_tokens.json'));
    for (final palette in tokens.palettes.values) {
      for (final role in ColorRole.values) {
        expect(
          css,
          contains('--${role.wire.replaceAll('_', '-')}: ${palette[role].hex}'),
          reason: '${palette.id.wire} ${role.wire}',
        );
      }
    }
    expect(css, contains('prefers-color-scheme: dark'));
    expect(css, contains('prefers-contrast: more'));
  });

  test('Flutter carries how each typeface is set', () {
    final dart =
        files['apps/steadyish_flutter/lib/src/generated/design_tokens.g.dart']!;
    final type = DesignTokens.fromJson(readJson('config/design_tokens.json'))
        .type;
    for (final (name, face) in [
      ('display', type.display),
      ('body', type.body),
      ('mono', type.mono),
    ]) {
      expect(dart, contains('static const $name = TypeFace('));
      expect(dart, contains("family: '${face.family}'"));
      expect(dart, contains('strongWeight: ${face.strongWeight},'));
      expect(dart, contains('trackingMilliEm: ${face.trackingMilliEm},'));
    }
  });

  test('Swift carries both keys, the fixed copy and every wire name', () {
    final swift = files['ios/Steadyish/Generated/SteadyishContract.swift']!;
    expect(swift, contains('R0i6h+rhvlTOWOPJ8mvmGQqfnwL6a2X6dIT8TvfCHEw='));
    expect(swift, contains('CC04FwesM/TYQdhEkOP0iL6lQJWDPUaRywD6l6jc4w0='));
    for (final MapEntry(:key, :value) in AppCopy.all.entries) {
      expect(
        swift,
        contains('static let $key = ${swiftString(value)}'),
        reason: key,
      );
    }
    for (final item in UiText.values) {
      expect(
        swift,
        contains('static let ${item.name} = ${swiftString(item.text)}'),
      );
    }
    for (final value in <WireEnum>[
      ...LifelineCategory.values,
      ...LiveStatus.values,
      ...EvidenceMechanism.values,
      ...ScriptCategory.values,
      ...DropKind.values,
    ]) {
      expect(swift, contains(' = "${value.wire}"'), reason: value.wire);
    }
    expect(swift, isNot(contains('import SwiftUI')));
  });

  test('Swift strings escape what Swift would misread', () {
    expect(swiftString(r'a "b" \(c)'), r'"a \"b\" \\(c)"');
    expect(swiftString('a\nb'), r'"a\nb"');
    expect(swiftString('a\u00A0b'), r'"a\u{00A0}b"');
  });

  test('the Swift model table lists exactly the fields Dart writes', () {
    void check(String model, Map<String, Object?> json) {
      final fields = wireModels.firstWhere((m) => m.name == model).fields;
      expect(fields.map((f) => f.wire), json.keys, reason: model);
    }

    Map<String, Object?> child(Map<String, Object?> json, String key) =>
        json[key]! as Map<String, Object?>;

    final edition = Edition.fromJson(sampleEditionJson()).toJson();
    check('Edition', edition);
    final drop = firstOf(edition, 'weekly_drop');
    check('WeeklyDropItem', drop);
    check('Takeaway', firstOf(drop, 'key_takeaways'));
    check('PrimarySource', child(drop, 'primary_source'));
    check('AuditStamp', child(drop, 'audit'));
    check('Lifeline', firstOf(edition, 'lifelines'));
    final reset = firstOf(edition, 'resets');
    check('ResetItem', reset);
    check('HapticPattern', child(reset, 'haptic_pattern'));
    check('AudioAsset', child(reset, 'audio'));
    check('ShieldScript', firstOf(edition, 'shield_scripts'));
    check('StillUsPrompt', firstOf(edition, 'still_us_prompts'));
    check('CrisisHelpline', firstOf(edition, 'crisis_helplines'));
    expect(wireModels, hasLength(12));
  });

  test('the bundled edition is valid and passes every rule', () {
    final edition = Edition.fromJson(
      jsonDecode(files['ios/Steadyish/Resources/seed_edition.json']!),
    );
    expect(edition.lifelines, hasLength(24));
    expect(edition.resets, hasLength(12));
    expect(edition.weeklyDrop, isEmpty);
    expect(edition.resets.every((r) => r.audio == null), isTrue);
    expect(RuleEngine.checkEdition(edition), isEmpty);
  });
}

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

String _folderOf(DesignTokens tokens, TypeFace face) => tokens
    .type
    .faces
    .entries
    .firstWhere((entry) => identical(entry.value, face))
    .key;

void main() {
  late Map<String, String> files;
  setUpAll(() async => files = await Codegen.build(_inputs()));

  test('writes the documented files and nothing else', () {
    expect(files.keys.toList()..sort(), [
      'apps/steadyish_flutter/lib/src/generated/design_tokens.g.dart',
      'apps/steadyish_site/web/icon.svg',
      'apps/steadyish_site/web/styles/tokens.g.css',
      'assets/brand/icon-dark.svg',
      'assets/brand/icon-tinted.svg',
      'assets/brand/icon.svg',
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

  test('writes Dart the way `dart format` would', () {
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    for (final MapEntry(key: path, value: code) in files.entries) {
      if (!path.endsWith('.dart')) continue;
      final file = File('${folder.path}/${path.split('/').last}')
        ..writeAsStringSync(code);
      final format = Process.runSync(Platform.resolvedExecutable, [
        'format',
        '--output=none',
        '--set-exit-if-changed',
        file.path,
      ]);
      expect(format.exitCode, 0, reason: '$path\n${format.stdout}');
    }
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

  group('colors and type', () {
    late DesignTokens tokens;
    setUpAll(
      () =>
          tokens = DesignTokens.fromJson(readJson('config/design_tokens.json')),
    );

    test('CSS carries every color of every palette', () {
      final css = files['apps/steadyish_site/web/styles/tokens.g.css']!;
      for (final (day, evening) in [
        (PaletteId.daylight, PaletteId.daylight),
        (PaletteId.daylight, PaletteId.evening),
        (PaletteId.daylightHighContrast, PaletteId.eveningHighContrast),
      ]) {
        final light = tokens.palettes[day]!.colors;
        final dark = tokens.palettes[evening]!.colors;
        for (final path in light.keys) {
          final (a, b) = (light[path]!.hex, dark[path]!.hex);
          expect(
            css,
            contains(a == b ? ': $a;' : ': light-dark($a, $b);'),
            reason: '${day.wire} and ${evening.wire}, $path',
          );
        }
      }
      expect(css, contains('@media (prefers-contrast: more)'));
      expect(css, contains('    --field-text: light-dark('));
      expect(css, contains('    --stone-warm-core: '));
      expect(css, contains('  --focus-ring: '));
      expect(css, contains('  --focus-halo: '));
    });

    test('a chosen radio button can paint the whole page', () {
      final css = files['apps/steadyish_site/web/styles/tokens.g.css']!;
      for (final zone in PaintZone.values) {
        expect(
          css,
          contains(
            '  .${zone.wire}, body:has(.paint-${zone.wire}:checked) {\n'
            '    --field: light-dark(',
          ),
        );
      }
    });

    test('an old browser gets plain daylight, whatever its contrast', () {
      final css = files['apps/steadyish_site/web/styles/tokens.g.css']!;
      const modern =
          '(color: light-dark(#111111, #EEEEEE)) and selector(:has(a))';
      final [_, old, normal, strong] = css.split('\n@supports ');
      expect(old, startsWith('not ($modern) {\n  :root {'));
      // One selector that a browser does not know drops the whole rule.
      expect(old.split('\n').skip(1).join(), isNot(contains(':has(')));
      expect(old.split('\n').skip(1).join(), isNot(contains('light-dark(')));
      expect(normal, startsWith('$modern {\n  :root {'));
      expect(
        strong,
        startsWith(
          '$modern {\n  @media (prefers-contrast: more) {\n    :root {',
        ),
      );
    });

    test('CSS loads each font with the axes it really has', () {
      final css = files['apps/steadyish_site/web/styles/tokens.g.css']!;
      for (final face in tokens.type.faces.values) {
        expect(css, contains('font-family: "${face.family}";'));
        expect(
          File(
            '${repoRoot().path}/assets/fonts/${_folderOf(tokens, face)}/'
            '${face.fileStem}.woff2',
          ).existsSync(),
          isTrue,
        );
        expect(css, contains('src: url("/fonts/${face.fileStem}.woff2")'));
        expect(
          css,
          contains('font-weight: ${face.minWeight} ${face.maxWeight};'),
        );
      }
      expect(css, contains('font-stretch: 50% 150%;'));
    });

    test('Flutter carries every color, typeface and style', () {
      final dart =
          files['apps/steadyish_flutter/lib/src/generated/design_tokens.g.dart']!;
      for (final palette in tokens.palettes.values) {
        expect(dart, contains('PaletteId.${palette.id.name}: PaletteColors('));
        for (final color in palette.colors.values) {
          expect(dart, contains('0xFF${color.hex.substring(1)}'));
        }
      }
      for (final face in tokens.type.faces.values) {
        expect(dart, contains("family: '${face.family}'"));
        expect(dart, contains("postscriptName: '${face.postscriptName}'"));
      }
      for (final style in tokens.type.styles.keys) {
        expect(dart, contains("name: '$style'"));
      }
    });

    test('Swift carries every color, typeface and style', () {
      final swift = files['ios/Steadyish/Generated/SteadyishContract.swift']!;
      for (final palette in tokens.palettes.values) {
        expect(
          swift,
          contains('static let ${palette.id.name} = PaletteColors('),
        );
        for (final color in palette.colors.values) {
          expect(swift, contains('0x${color.hex.substring(1)}'));
        }
      }
      for (final face in tokens.type.faces.values) {
        expect(swift, contains('postscriptName: "${face.postscriptName}"'));
      }
      expect(swift, contains('static let section = TypeStyle('));
      expect(
        RegExp(r'StoneStep\(centerX: ').allMatches(swift),
        hasLength(StoneShape.steps),
      );
    });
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

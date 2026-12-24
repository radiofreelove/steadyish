import 'dart:io';

import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/repo.dart';

void main() {
  group('color math', () {
    test('matches the WCAG reference ratios', () {
      final white = SrgbColor.parse('#FFFFFF');
      final black = SrgbColor.parse('#000000');
      final grey = SrgbColor.parse('#767676');
      expect(white.contrastWith(black), closeTo(21, 0.001));
      expect(white.contrastWith(grey), closeTo(4.54, 0.01));
      expect(grey.contrastWith(white), white.contrastWith(grey));
    });

    test('refuses anything but six hex digits', () {
      for (final bad in ['#FFF', 'FFFFFF', '#GGGGGG', '#FFFFFFFF', '']) {
        expect(() => SrgbColor.parse(bad), throwsFormatException, reason: bad);
      }
    });

    test('flags hospital blue and keeps warm greys', () {
      expect(SrgbColor.parse('#DCE8F5').isHospitalBlue, isFalse);
      expect(SrgbColor.parse('#BFD4EE').isHospitalBlue, isTrue);
      expect(SrgbColor.parse('#1D1A22').isHospitalBlue, isFalse);
    });
  });

  group('app copy', () {
    test('keeps the dedication and the companion line word for word', () {
      expect(
        AppCopy.dedicationBody,
        'For Amanda, and for everyone sitting in the second chair trying to '
        'hold the whole house together.',
      );
      expect(
        AppCopy.companionNod,
        'Looking for plain-language cancer research updates instead? Visit '
        'our companion project, Chairside, at readchairside.com.',
      );
      expect(AppCopy.dedicationHeader, 'A quiet note');
    });

    test('keeps the crisis lines word for word', () {
      expect(
        AppCopy.crisisPrimary,
        'Call or text 988 (Suicide & Crisis Lifeline, free, 24/7, US)',
      );
      expect(
        AppCopy.crisisSecondary,
        'Cancer Support Helpline: 888-793-9355 (free navigation, US)',
      );
    });

    test('never lets a wrapped line start with the dot', () {
      for (final MapEntry(:key, :value) in AppCopy.all.entries) {
        expect(value, isNot(contains(' \u00B7')), reason: key);
      }
      expect(
        AppCopy.disclaimer,
        'Educational resources and everyday coping skills\u00A0\u00B7 '
        'Not medical advice or therapy',
      );
      expect(
        AppCopy.verificationFooter,
        'Source-checked by code and cross-family AI audit\u00A0\u00B7 '
        'Not medical advice or therapy',
      );
    });

    test('has the 23 frozen keys and passes its own tone rules', () {
      expect(AppCopy.all, hasLength(23));
      for (final MapEntry(:key, :value) in AppCopy.all.entries) {
        expect(
          RuleEngine.checkSentence(value).map((f) => f.toString()),
          isEmpty,
          reason: key,
        );
      }
    });
  });

  group('design tokens', () {
    Map<String, Object?> config() =>
        readJsonObject('config/design_tokens.json');
    Map<String, Object?> palette(Map<String, Object?> json, String id) =>
        (json['palettes']! as Map<String, Object?>)[id]!
            as Map<String, Object?>;

    test('pass every contrast, color and size floor', () {
      final tokens = DesignTokens.fromJson(config());
      expect(tokens.problems(), isEmpty);
      expect(tokens.palettes.keys, PaletteId.values);
    });

    test('the check really looks at each palette', () {
      for (final id in PaletteId.values) {
        for (final (role, value, expected) in [
          ('text_primary', '#808080', 'text_primary'),
          ('text_secondary', '#7F7F7F', 'text_secondary'),
          ('accent', '#808080', 'accent'),
          ('cta_text', '#808080', 'cta_text'),
          ('card', '#BFD4EE', 'hospital blue'),
          ('canvas', '#FFFFFF', 'pure white'),
          ('inset', '#000000', 'pure black'),
          ('status_open', '#808080', 'status_open'),
        ]) {
          final broken = config();
          palette(broken, id.wire)[role] = value;
          expect(
            DesignTokens.fromJson(broken).problems().join('\n'),
            contains(expected),
            reason: '${id.wire} $role $value',
          );
        }
      }
    });

    test('a border too faint to see is caught', () {
      final broken = config();
      palette(broken, 'daylight')['control_border'] = '#C8D0BC';
      expect(
        DesignTokens.fromJson(broken).problems(),
        contains(contains('control_border')),
      );
    });

    test('touch targets cannot shrink', () {
      final broken = config();
      (broken['size']! as Map<String, Object?>)['dock_tab_pt'] = 44;
      expect(
        DesignTokens.fromJson(broken).problems(),
        contains(contains('dock_tab_pt')),
      );
    });

    test('a missing color or a stray one is refused', () {
      final missing = config();
      palette(missing, 'evening').remove('vial');
      final extra = config();
      palette(extra, 'evening')['lavender'] = '#E6E6FA';
      for (final bad in [missing, extra]) {
        expect(
          () => DesignTokens.fromJson(bad),
          throwsA(isA<WireFormatException>()),
        );
      }
    });

    test('keeps the haptic envelope in step with the timeline', () {
      final tokens = DesignTokens.fromJson(config());
      expect(tokens.haptics.exhalePercent, HapticTimeline.exhalePercent);
      final broken = config();
      (broken['haptics']! as Map<String, Object?>)['exhale_percent'] = 90;
      expect(
        DesignTokens.fromJson(broken).problems(),
        contains(contains('exhale_percent')),
      );
    });
  });

  group('bundled fonts', () {
    final manifest = readJsonObject('assets/fonts/fonts.json');
    final fonts = (manifest['fonts']! as List<Object?>)
        .cast<Map<String, Object?>>();

    test('match their pinned checksums and carry their licence', () {
      expect(fonts.map((f) => f['role']), ['display', 'body', 'mono']);
      for (final font in fonts) {
        expect(font['license'], 'OFL-1.1');
        final licence = File(
          '${repoRoot().path}/assets/fonts/${font['license_file']}',
        ).readAsStringSync();
        expect(licence, startsWith(font['copyright']! as String));
        expect(licence, contains('SIL OPEN FONT LICENSE Version 1.1'));
        final files = (font['files']! as List<Object?>)
            .cast<Map<String, Object?>>();
        expect(files.map((f) => (f['path']! as String).split('.').last), [
          'ttf',
          'woff2',
        ]);
        for (final file in files) {
          final bytes = File('${repoRoot().path}/assets/fonts/${file['path']}')
              .readAsBytesSync();
          expect(bytes, hasLength(file['bytes']! as int));
          expect(AudioDigest.sha256Hex(bytes), file['sha256']);
        }
      }
    });

    test('are the families the tokens name', () {
      final tokens = DesignTokens.fromJson(
        readJsonObject('config/design_tokens.json'),
      );
      expect(
        [
          tokens.type.display,
          tokens.type.body,
          tokens.type.mono,
        ].map((f) => (f.family, f.postscriptName)),
        fonts.map((f) => (f['family'], f['postscript_name'])),
      );
    });
  });

  group('layout rules', () {
    test('text scale multiplies system and comfort settings, then clamps', () {
      int scale(int dynamicType, int comfort) => LayoutRules.textScaleMilli(
        dynamicTypeMilli: dynamicType,
        comfortMilli: comfort,
      );
      expect(scale(1000, 1000), 1000);
      expect(scale(1000, 1400), 1400);
      expect(scale(3118, 1400), 3100);
      expect(scale(823, 1000), 850);
      expect(scale(1235, 1200), 1482);
    });

    test('goes to one column on narrow screens or with large text', () {
      expect(LayoutRules.singleColumn(widthPt: 320, scaleMilli: 1000), isTrue);
      expect(LayoutRules.singleColumn(widthPt: 340, scaleMilli: 1500), isFalse);
      expect(LayoutRules.singleColumn(widthPt: 1024, scaleMilli: 1501), isTrue);
    });

    test('headlines stop growing at 56 points, everything else keeps on', () {
      expect(LayoutRules.headlinePt(basePt: 34, scaleMilli: 1000), 34);
      expect(LayoutRules.headlinePt(basePt: 34, scaleMilli: 3100), 56);
      expect(
        LayoutRules.bodyPt(basePt: 17, scaleMilli: 3100),
        closeTo(52.7, 0.01),
      );
    });

    test('a headline gives up size before it breaks a word', () {
      double step(double word) =>
          LayoutRules.headlineStep(longestWordPt: word, widthPt: 100);
      expect(step(100), 1);
      expect(step(101), 0.94);
      expect(step(190), 0.52);
      expect(step(900), 0.52, reason: 'half size is where it stops');
    });

    test('moves Comfort and About into the page above double size', () {
      expect(LayoutRules.utilitiesInFlow(scaleMilli: 2000), isFalse);
      expect(LayoutRules.utilitiesInFlow(scaleMilli: 2001), isTrue);
      expect(LayoutRules.oneBar(widthPt: 639), isFalse);
      expect(LayoutRules.oneBar(widthPt: 667), isTrue);
    });

    test('three dock tabs always fit side by side, even at 320 points', () {
      final tokens = DesignTokens.fromJson(
        readJsonObject('config/design_tokens.json'),
      );
      final width = LayoutRules.dockTabWidthPt(widthPt: 320);
      expect(width, greaterThanOrEqualTo(tokens.size.dockTab));
      expect(
        LayoutRules.dockTabWidthPt(widthPt: 1024),
        lessThanOrEqualTo(LayoutRules.dockMaxWidthPt / 3),
      );
    });
  });
}

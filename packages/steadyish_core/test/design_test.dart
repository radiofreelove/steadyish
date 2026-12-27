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

    test('mixes channel by channel', () {
      final plum = SrgbColor.parse('#542040');
      final cream = SrgbColor.parse('#F4E0C0');
      expect(plum.mixedWith(cream, 0), plum);
      expect(plum.mixedWith(cream, 1), cream);
      expect(plum.mixedWith(cream, 0.5).hex, '#A48080');
    });

    test('finds the gray that is as bright as a color', () {
      expect(SrgbColor.gray(0).hex, '#000000');
      expect(SrgbColor.gray(1).hex, '#FFFFFF');
      final ember = SrgbColor.parse('#E06A3C');
      expect(
        SrgbColor.gray(ember.relativeLuminance).relativeLuminance,
        closeTo(ember.relativeLuminance, 0.005),
      );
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

    /// Changes one value, named the way the palette names its colors.
    Map<String, Object?> withValue(List<String> path, Object? value) {
      final json = config();
      var at = json;
      for (final key in path.take(path.length - 1)) {
        at = at[key]! as Map<String, Object?>;
      }
      value == null ? at.remove(path.last) : at[path.last] = value;
      return json;
    }

    String problemsWith(List<String> path, Object value) =>
        DesignTokens.fromJson(withValue(path, value)).problems().join('\n');

    test('pass every contrast, color, type and size floor', () {
      final tokens = DesignTokens.fromJson(config());
      expect(tokens.problems(), isEmpty);
      expect(tokens.palettes.keys, PaletteId.values);
    });

    test('hold every surface of every palette to the same floors', () {
      for (final palette in DesignTokens.fromJson(config()).palettes.values) {
        final strict = palette.id.isHighContrast;
        final pairs = {
          for (final pair in palette.contrastPairs)
            '${pair.foreground} on ${pair.background}': pair.minimum,
        };
        for (final zone in PaintZone.values) {
          for (final surface in SurfaceRole.values) {
            final at = '${zone.name}.${surface.name}';
            expect(pairs['$at.text on $at.fill'], 7);
            expect(pairs['$at.soft on $at.fill'], strict ? 7 : 6);
            expect(pairs['$at.accent on $at.fill'], strict ? 7 : 4.5);
            expect(pairs['$at.edge on $at.fill'], strict ? 4.5 : 3);
          }
          for (final key in ['key', 'quiet', 'sign']) {
            final at = '${zone.name}.$key';
            expect(pairs['$at.text on $at.fill'], 7);
          }
          // Stripes of slab and well, and a bay cut into a block.
          for (final (surface, ground) in [
            ('slab', 'well.fill'),
            ('block', 'block.thick'),
          ]) {
            final (at, on) = ('${zone.name}.$surface', '${zone.name}.$ground');
            expect(pairs['$at.text on $on'], 7);
            expect(pairs['$at.soft on $on'], strict ? 7 : 6);
            expect(pairs['$at.accent on $on'], strict ? 7 : 4.5);
          }
        }
        expect(pairs['dock.text on dock.lit'], strict ? 7 : 4.5);
        expect(pairs['help.text on help.fill'], 7);
        expect(pairs['help.fill on dock.fill'], 7, reason: 'it is never lost');
        expect(
          pairs['focus.ring on focus.halo'],
          7,
          reason: 'two-color focus ring',
        );
        for (final zone in ['lifelines', 'resets', 'shield']) {
          expect(pairs['$zone.sign.fill on dock.fill'], 3, reason: 'lit tab');
        }
        for (final status in LiveStatus.values) {
          final at = 'status.${status.name}';
          expect(pairs['$at.text on $at.fill'], 7);
        }
      }
    });

    test('the check really looks at each palette', () {
      for (final id in PaletteId.values) {
        for (final (path, value, expected) in [
          (['zones', 'lifelines', 'field', 'text'], '#808080', 'field.text'),
          (['zones', 'lifelines', 'field', 'low'], '#808080', 'field.low'),
          (['zones', 'house', 'slab', 'soft'], '#7F7F7F', 'house.slab.soft'),
          (['zones', 'resets', 'well', 'accent'], '#808080', 'well.accent'),
          (['zones', 'shield', 'block', 'edge'], '#5A5A5A', 'block.edge'),
          (['zones', 'shield', 'key', 'text'], '#808080', 'shield.key.text'),
          (['zones', 'house', 'slab', 'fill'], '#BFD4EE', 'hospital blue'),
          (['zones', 'resets', 'field', 'fill'], '#FFFFFF', 'pure white'),
          (['dock', 'fill'], '#000000', 'pure black'),
          (['dock', 'lit'], '#B79FAA', 'dock.lit'),
          (['dock', 'soft'], '#808080', 'dock.soft'),
          (['help', 'text'], '#808080', 'help.text'),
          (['help', 'fill'], '#6A4C58', 'help.fill'),
          (['focus', 'ring'], '#808080', 'focus.ring'),
          (['focus', 'halo'], '#808080', 'focus.halo'),
          (['status', 'open', 'text'], '#808080', 'status.open.text'),
          (['stone', 'warm_core'], '#2A1330', 'stone.warmCore'),
        ]) {
          expect(
            problemsWith(['palettes', id.wire, ...path], value),
            contains(expected),
            reason: '${id.wire} ${path.join('.')} $value',
          );
        }
      }
    });

    test('the clock that iOS draws can be read on every wall', () {
      final palettes = DesignTokens.fromJson(config()).palettes;
      for (final palette in palettes.values) {
        for (final MapEntry(key: zone, value: paint) in palette.zones.entries) {
          final clock = SrgbColor.parse(paint.isDark ? '#FFFFFF' : '#000000');
          for (final wall in [paint.field.fill, paint.field.low]) {
            expect(
              clock.contrastWith(wall),
              greaterThanOrEqualTo(4.5),
              reason: '${palette.id.wire}, ${zone.name}',
            );
          }
        }
      }
      final daylight = palettes[PaletteId.daylight]!.zones;
      expect(daylight[PaintZone.lifelines]!.isDark, isFalse);
      expect(daylight[PaintZone.resets]!.isDark, isTrue, reason: 'plum');
    });

    test('a key nobody could find on its surface is caught', () {
      final json = config();
      final life =
          (((json['palettes']! as Map<String, Object?>)['daylight']!
                      as Map<String, Object?>)['zones']!
                  as Map<String, Object?>)['lifelines']!
              as Map<String, Object?>;
      life['quiet'] = {
        'fill': '#FFEBC2',
        'text': '#24130A',
        'lit': '#FFF1D0',
        'thick': '#FFE0A8',
      };
      expect(
        DesignTokens.fromJson(json).problems(),
        contains(contains('lifelines.quiet')),
      );
    });

    test('touch targets cannot shrink', () {
      for (final (key, floor) in [
        ('primary_control_pt', 52),
        ('dock_tab_pt', 56),
        ('utility_pt', 48),
        ('help_pill_pt', 48),
        ('min_gap_pt', 8),
      ]) {
        final json = config();
        final size = json['size']! as Map<String, Object?>;
        expect(size[key], greaterThanOrEqualTo(floor));
        expect(problemsWith(['size', key], floor - 1), contains(key));
      }
    });

    test('Reduce Motion means no motion', () {
      final json = config();
      expect((json['motion_ms']! as Map<String, Object?>)['reduced'], 0);
      expect(problemsWith(['motion_ms', 'reduced'], 1), contains('reduced'));
    });

    test('a color is six hex digits, so nothing can be see-through', () {
      for (final value in ['#24130A80', '#24130', 'rgba(0, 0, 0, 0.5)']) {
        expect(
          () => DesignTokens.fromJson(
            withValue([
              'palettes',
              'evening',
              'zones',
              'house',
              'slab',
              'fill',
            ], value),
          ),
          throwsA(isA<WireFormatException>()),
          reason: value,
        );
      }
    });

    test('a missing color or a stray one is refused', () {
      for (final (path, value) in <(List<String>, Object?)>[
        (['palettes', 'evening', 'stone', 'shadow'], null),
        (['palettes', 'evening', 'focus', 'halo'], null),
        (['palettes', 'evening', 'focus', 'glow'], '#E6E6FA'),
        (['palettes', 'evening', 'zones', 'resets', 'slab', 'edge'], null),
        (['palettes', 'evening', 'zones', 'resets', 'slab', 'glow'], '#E6E6FA'),
        (['palettes', 'evening', 'lavender'], '#E6E6FA'),
        (['palettes', 'evening', 'zones', 'spa'], <String, Object?>{}),
      ]) {
        expect(
          () => DesignTokens.fromJson(withValue(path, value)),
          throwsA(isA<WireFormatException>()),
          reason: path.join('.'),
        );
      }
    });

    test('a surface without an edge of its own is flat', () {
      final palette = DesignTokens.fromJson(config())
          .palettes[PaletteId.daylight]!;
      final well = palette.zones[PaintZone.lifelines]!.well;
      expect([well.low, well.lit, well.thick], everyElement(well.fill));
      final slab = palette.zones[PaintZone.lifelines]!.slab;
      expect(slab.thick, isNot(slab.fill));
    });

    test('large type stops at 56 points and reading text never does', () {
      final type = DesignTokens.fromJson(config()).type;
      for (final style in type.styles.values) {
        if (style.face == 'display') {
          expect(style.stopsAtPt, lessThanOrEqualTo(56), reason: style.name);
        } else {
          expect(style.stopsAtPt, isNull, reason: style.name);
        }
      }
      expect(
        problemsWith(['type', 'styles', 'body', 'stops_at_pt'], 40),
        contains('type.styles.body'),
      );
      expect(
        problemsWith(['type', 'styles', 'section', 'stops_at_pt'], 60),
        contains('type.styles.section'),
      );
    });

    test('a style asks a typeface only for what it can do', () {
      expect(
        problemsWith(['type', 'styles', 'body', 'weight'], 900),
        contains('type.styles.body'),
      );
      expect(
        problemsWith(['type', 'styles', 'body', 'letter_width'], 60),
        contains('type.styles.body'),
      );
    });

    test('keeps the haptic envelope in step with the timeline', () {
      final tokens = DesignTokens.fromJson(config());
      expect(tokens.haptics.exhalePercent, HapticTimeline.exhalePercent);
      expect(
        problemsWith(['haptics', 'exhale_percent'], 90),
        contains('exhale_percent'),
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
        final stem = (font['family']! as String).replaceAll(' ', '');
        expect(files.map((f) => f['path']), [
          '${font['role']}/$stem.ttf',
          '${font['role']}/$stem.woff2',
        ]);
        for (final file in files) {
          final bytes = File('${repoRoot().path}/assets/fonts/${file['path']}')
              .readAsBytesSync();
          expect(bytes, hasLength(file['bytes']! as int));
          expect(AudioDigest.sha256Hex(bytes), file['sha256']);
        }
      }
    });

    test('are the faces the tokens name, as far as their axes reach', () {
      final faces = DesignTokens.fromJson(
        readJsonObject('config/design_tokens.json'),
      ).type.faces;
      for (final font in fonts) {
        final face = faces[font['role']]!;
        final axes = font['axes']! as Map<String, Object?>;
        List<Object?> ends(Object? axis) => switch (axis) {
          final List<Object?> limits => [limits.first, limits.last],
          _ => [axis, axis],
        };
        expect(face.family, font['family']);
        expect(face.postscriptName, font['postscript_name']);
        expect([face.minWeight, face.maxWeight], ends(axes['wght']));
        expect([face.minLetterWidth, face.maxLetterWidth], ends(axes['wdth']));
      }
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

    test('type grows with the reader until the style says stop', () {
      double size(int base, int scale, [int? stop]) =>
          LayoutRules.typePt(basePt: base, scaleMilli: scale, stopsAtPt: stop);
      expect(size(30, 1000, 56), 30);
      expect(size(30, 3100, 56), 56);
      expect(size(17, 3100), closeTo(52.7, 0.01));
    });

    test('letters narrow first, then shrink, and a word never breaks', () {
      // A word 200 points long at the normal width and 120 at the narrowest.
      LetterFit fit(double room) => LayoutRules.fitWord(
        roomPt: room,
        normalPt: 200,
        narrowestPt: 120,
        normalWidth: 100,
        narrowestWidth: 50,
      );
      expect(fit(220), const LetterFit(letterWidth: 100, share: 1));
      expect(fit(200), const LetterFit(letterWidth: 100, share: 1));
      expect(fit(160).letterWidth, closeTo(75, 1.01));
      expect(fit(160).share, 1);
      expect(fit(120), const LetterFit(letterWidth: 50, share: 1));
      expect(fit(60).letterWidth, 50);
      expect(fit(60).share, closeTo(0.5, 0.01));
      for (var room = 40.0; room < 220; room += 7) {
        final f = fit(room);
        final long = 120 + (f.letterWidth - 50) / 50 * 80;
        expect(long * f.share, lessThanOrEqualTo(room), reason: '$room');
      }
    });

    test('a line may end at a space or after a hyphen in a word', () {
      expect(LayoutRules.pieces('disaster-movie brain'), [
        'disaster-',
        'movie',
        'brain',
      ]);
      expect(LayoutRules.pieces('Call 888-793-9355'), ['Call', '888-793-9355']);
      expect(LayoutRules.pieces('skills\u00A0· Not'), ['skills\u00A0·', 'Not']);
      expect(LayoutRules.pieces('one\n\ntwo -'), ['one', 'two', '-']);
    });

    test('a typeface with one width goes straight to shrinking', () {
      expect(
        LayoutRules.fitWord(
          roomPt: 90,
          normalPt: 120,
          narrowestPt: 120,
          normalWidth: 75,
          narrowestWidth: 75,
        ).share,
        closeTo(0.75, 0.01),
      );
    });

    test('reading letters narrow in short lines, so words stay whole', () {
      int width(double room, double size) =>
          LayoutRules.readingWidth(roomPt: room, sizePt: size);
      expect(width(361, 17), 100, reason: 'a phone at the standard size');
      expect(width(296, 52.7), 75, reason: 'a small phone at 3.1');
      expect(width(115, 10), 87);
      expect(width(140, 10), 100);
      expect(width(90, 10), 75);
    });

    test('one line is stretched or squeezed to the width of its room', () {
      LetterFit fit(double room) => LayoutRules.fitLine(
        roomPt: room,
        narrowestWidth: 50,
        widestWidth: 150,
        // Ten letters that are 4 points wide at 100 percent.
        measure: (letterWidth) => 10 * 4 * letterWidth / 100,
      );
      expect(fit(40), const LetterFit(letterWidth: 100, share: 1));
      expect(fit(50.3), const LetterFit(letterWidth: 125, share: 1));
      expect(fit(20), const LetterFit(letterWidth: 50, share: 1));
      expect(fit(500), const LetterFit(letterWidth: 150, share: 1));
      expect(fit(10), const LetterFit(letterWidth: 50, share: 0.5));
    });

    test('the stone leaves room for its name, the word, the control and spoken audio', () {
      double stone(
        double room,
        double height, {
        int scale = 1000,
        bool isBeside = false,
      }) => LayoutRules.stonePt(
        roomPt: room,
        heightPt: height,
        scaleMilli: scale,
        isBeside: isBeside,
      );
      expect(stone(361, 695), closeTo(262.2, 0.1), reason: 'iPhone 17');
      expect(stone(343, 583), closeTo(201.9, 0.1), reason: 'iPhone SE');
      expect(stone(343, 583, scale: 1200), 180);
      expect(stone(288, 484), 180, reason: 'zoomed iPhone SE');
      expect(stone(288, 300), 180, reason: 'never too small for a thumb');
      expect(stone(712, 916), closeTo(410.5, 0.1), reason: 'iPad mini');
      expect(stone(296, 484, scale: 3100), 242, reason: 'large text scrolls');
      expect(stone(598, 372, isBeside: true), closeTo(275.1, 0.1));
      expect(stone(808, 1322, isBeside: true), closeTo(371.7, 0.1));
    });

    test('a short page keeps the sentence below the name for later', () {
      bool above(double height, int scale) =>
          LayoutRules.subtitleIsAbove(heightPt: height, scaleMilli: scale);
      expect(above(695, 1000), isTrue, reason: 'iPhone 17');
      expect(above(640, 1500), isTrue);
      expect(above(639, 1000), isFalse, reason: 'iPhone SE has 583');
      expect(above(695, 1501), isFalse, reason: 'large text');
    });

    test('the word for a part of a breath grows a little with the text', () {
      expect(LayoutRules.phaseWordPt(scaleMilli: 1000), 60);
      expect(LayoutRules.phaseWordPt(scaleMilli: 850), 51);
      expect(LayoutRules.phaseWordPt(scaleMilli: 3100), 76);
    });

    test('stone and words share a row where both have room', () {
      bool beside(double room, double height, [int scale = 1000]) =>
          LayoutRules.stoneIsBeside(
            roomPt: room,
            heightPt: height,
            scaleMilli: scale,
          );
      expect(beside(361, 677), isFalse);
      expect(beside(598, 372), isTrue, reason: 'a phone on its side');
      expect(beside(608, 980), isFalse, reason: 'a small tablet, upright');
      expect(beside(864, 1322), isTrue);
      expect(beside(864, 1322, 1501), isFalse, reason: 'large text');
    });

    test('margins give way to large text and grow on a tablet', () {
      int margin(int width, int scale) =>
          LayoutRules.marginPt(widthPt: width, scaleMilli: scale);
      expect(margin(393, 1000), 16);
      expect(margin(393, 2000), 16);
      expect(margin(320, 2001), 12);
      expect(margin(920, 1000), 28);
      expect(margin(920, 3100), 28);
    });

    test('the painted title grows with the page, never over a short one', () {
      double title(int width, int height) =>
          LayoutRules.paintedTitlePt(widthPt: width, heightPt: height);
      expect(title(296, 568), greaterThan(56));
      expect(title(361, 852), closeTo(86.6, 0.1));
      expect(title(860, 1376), greaterThan(180));
      expect(title(1180, 1376), LayoutRules.paintedTitleMaxPt);
      expect(title(600, 393), lessThan(80), reason: 'a phone on its side');
    });

    test('a longer title is painted in as few lines as fill the wall', () {
      List<int> lines(List<double> words, double room) =>
          LayoutRules.titleLines(wordsPt: words, gapPt: 10, roomPt: room);
      expect(lines([300], 200), [1], reason: 'one word never breaks');
      expect(lines([100, 100], 220), [2]);
      expect(lines([120, 120], 200), [2], reason: 'narrow letters do it');
      expect(lines([120, 150], 200), [1, 1]);
      expect(lines([139, 35, 126, 181, 142, 150], 296), [2, 2, 2]);
      expect(lines([90, 40, 40, 90], 120), [2, 2], reason: 'even lines');
    });

    test('the title of a sheet grows with the text, then with its room', () {
      double title(double room, double height, int scale) =>
          LayoutRules.sheetTitlePt(
            roomPt: room,
            heightPt: height,
            scaleMilli: scale,
          );
      expect(title(361, 852, 1000), closeTo(54.2, 0.1));
      expect(title(361, 852, 1200), 56);
      expect(title(296, 568, 3100), 56, reason: 'above the text around it');
      expect(title(524, 640, 1000), closeTo(78.6, 0.1));
      expect(title(678, 393, 1000), closeTo(62.9, 0.1), reason: 'on its side');
    });

    test('a large heading gets narrower letters before it gets more lines', () {
      int width(int normal, double room, double size, int scale) =>
          LayoutRules.headingWidth(
            normalWidth: normal,
            roomPt: room,
            sizePt: size,
            scaleMilli: scale,
          );
      expect(width(100, 361, 30, 1000), 100);
      expect(width(78, 140, 21, 1000), 78, reason: 'set to fit already');
      expect(width(100, 361, 54, 1800), 70);
      expect(width(88, 331, 39.6, 1800), 73);
      expect(width(100, 604, 56, 3100), 100, reason: 'a wide page has room');
      expect(width(100, 296, 56, 3100), 70, reason: 'and no narrower');
    });

    test('the title of an open reset leaves the page to the stone', () {
      double title(double room, double height, int scale) =>
          LayoutRules.stageTitlePt(
            roomPt: room,
            heightPt: height,
            scaleMilli: scale,
          );
      expect(title(361, 759, 1000), closeTo(36.1, 0.1));
      expect(title(361, 759, 1300), closeTo(46.9, 0.1));
      expect(title(296, 548, 3100), 48);
      expect(title(632, 1000, 1000), closeTo(63.2, 0.1));
      expect(title(632, 1000, 2000), closeTo(63.2, 0.1), reason: 'has room');
      expect(title(700, 372, 1000), closeTo(59.5, 0.1), reason: 'on its side');
    });

    test('the dock moves to the side when the window is wide or short', () {
      bool rail(int width, int height) =>
          LayoutRules.usesRail(widthPt: width, heightPt: height);
      expect(rail(393, 852), isFalse);
      expect(rail(320, 568), isFalse);
      expect(rail(699, 1000), isFalse);
      expect(rail(700, 1000), isTrue);
      expect(rail(1032, 1376), isTrue);
      expect(rail(667, 375), isTrue, reason: 'a phone on its side');
      expect(rail(393, 380), isFalse, reason: 'too narrow to give up a side');
    });

    group('the dock', () {
      final tokens = DesignTokens.fromJson(
        readJsonObject('config/design_tokens.json'),
      );
      final size = tokens.size;

      test('is as wide as the cards above it, and its tabs are equal', () {
        double tab(int width, int scale) =>
            LayoutRules.dockTabWidthPt(widthPt: width, scaleMilli: scale);
        for (final (width, scale) in [
          (320, 1000),
          (320, 3100),
          (393, 1000),
          (440, 1000),
          (699, 1000),
        ]) {
          expect(tab(width, scale), greaterThanOrEqualTo(size.dockTab));
          expect(
            3 * tab(width, scale) +
                2 * LayoutRules.dockGapPt +
                2 * LayoutRules.dockPadPt,
            closeTo(
              width -
                  2 * LayoutRules.marginPt(widthPt: width, scaleMilli: scale),
              0.001,
            ),
          );
        }
        expect(LayoutRules.dockGapPt, greaterThanOrEqualTo(size.minGap));
      });

      test('has corners that share a center with those of the lit tab', () {
        final (outer, inner) = (
          tokens.radius['dock']!,
          tokens.radius['dock_tab']!,
        );
        expect(outer - inner, LayoutRules.dockPadPt);
        expect(LayoutRules.dockPt, size.dockTab + 2 * LayoutRules.dockPadPt);
        expect(2 * outer, LayoutRules.dockPt, reason: 'a full round end');
        expect(2 * inner, size.dockTab);
      });

      test('at the side is a short pill, not a wall', () {
        expect(LayoutRules.railTabPt, greaterThanOrEqualTo(size.dockTab));
        expect(
          LayoutRules.railPt - 2 * LayoutRules.dockPadPt,
          greaterThanOrEqualTo(size.dockTab),
        );
        // It has to fit under the keys at the top of a phone on its side.
        expect(LayoutRules.railHeightPt + LayoutRules.headerPt, lessThan(320));
      });

      test('floats clear of the edges and of the home indicator', () {
        expect(LayoutRules.dockBottomPt(insetPt: 0, marginPt: 16), 16);
        expect(LayoutRules.dockBottomPt(insetPt: 34, marginPt: 16), 34);
        expect(LayoutRules.dockBottomPt(insetPt: 0, marginPt: 12), 12);
      });
    });

    test('988, Comfort and About stay in one row beside the way back', () {
      final size = DesignTokens.fromJson(
        readJsonObject('config/design_tokens.json'),
      ).size;
      expect(size.helpPill, greaterThanOrEqualTo(48));
      expect(
        LayoutRules.clusterPt,
        size.helpPill +
            2 * size.utility +
            2 * LayoutRules.dockGapPt +
            2 * LayoutRules.clusterPadPt,
      );
      expect(LayoutRules.headerPt, greaterThanOrEqualTo(size.utility));
      for (final scale in [1000, 3100]) {
        expect(
          320 -
              2 * LayoutRules.marginPt(widthPt: 320, scaleMilli: scale) -
              LayoutRules.clusterPt -
              LayoutRules.dockGapPt,
          greaterThanOrEqualTo(88),
          reason: 'room for "All resets" in two lines',
        );
      }
    });

    test('small print goes to the top only where it fits in a few lines', () {
      bool onTop(double room, int scale) =>
          LayoutRules.stampIsOnTop(roomPt: room, scaleMilli: scale);
      expect(onTop(169, 1000), isTrue);
      expect(onTop(151, 1000), isTrue, reason: 'iPhone SE');
      expect(onTop(96, 1000), isFalse, reason: '320 points');
      expect(onTop(169, 1190), isTrue);
      expect(onTop(169, 1200), isFalse, reason: 'two lines instead of three');
      expect(onTop(224, 1400), isTrue);
      expect(onTop(900, 1500), isTrue);
      expect(onTop(900, 1501), isFalse, reason: 'large text');
    });

    test('cards share a row only where each has the room it needs', () {
      int resets(int width, int scale) => LayoutRules.columns(
        widthPt: width,
        scaleMilli: scale,
        cellPt: LayoutRules.resetCellPt,
        atLeast: 2,
        atMost: 4,
      );
      int cards(int width, int scale) => LayoutRules.columns(
        widthPt: width,
        scaleMilli: scale,
        cellPt: LayoutRules.cardCellPt,
        atLeast: 1,
        atMost: 3,
      );
      expect([resets(288, 1000), cards(288, 1000)], [1, 1]);
      expect([resets(361, 1000), cards(361, 1000)], [2, 1]);
      expect([resets(361, 1501), cards(361, 1501)], [1, 1]);
      expect([resets(872, 1000), cards(872, 1000)], [3, 2]);
      expect([resets(1180, 1000), cards(1180, 1000)], [4, 3]);
      expect([resets(1180, 3100), cards(1180, 3100)], [1, 1]);
    });
  });

  group('glyphs', () {
    test('stay inside their grid, line ends included', () {
      for (final glyph in Glyph.values) {
        final points = [
          for (final step in glyph.steps)
            for (final (x, y) in step.points) ...[x, y],
        ];
        expect(points, isNotEmpty, reason: glyph.name);
        for (final at in points) {
          expect(
            at,
            inInclusiveRange(Glyph.stroke / 2, 24 - Glyph.stroke / 2),
            reason: '${glyph.name}: ${glyph.path}',
          );
        }
      }
    });

    test('are written with four commands that every platform can draw', () {
      for (final glyph in Glyph.values) {
        expect(glyph.path, matches(RegExp(r'^[MLCZ0-9. ]+$')));
        expect(glyph.steps.first.command, 'M', reason: glyph.name);
      }
      expect(Glyph.check.steps.map((step) => step.command).join(), 'MLL');
      expect(Glyph.check.steps.last.points, [(19, 7)]);
    });

    test('that are filled differ from the outline only by that', () {
      expect(Glyph.bookmarkFilled.path, Glyph.bookmark.path);
      expect(Glyph.pinFilled.path, Glyph.pin.path);
      expect(Glyph.values.where((glyph) => glyph.isFilled), [
        Glyph.play,
        Glyph.bookmarkFilled,
        Glyph.pinFilled,
      ]);
    });

    test('tell the four statuses apart without color', () {
      final marks = {for (final s in LiveStatus.values) Glyph.of(s).path};
      expect(marks, hasLength(LiveStatus.values.length));
    });
  });

  group('the Pocket Stone', () {
    test('is a well when empty and a mound when full', () {
      double lift(int step, int fullness) =>
          StoneShape.relief(step, fullnessMilli: fullness).lift;
      for (var step = 1; step < StoneShape.steps; step++) {
        expect(lift(step, 0), -1, reason: 'step $step, empty');
        expect(lift(step, 1000), 1, reason: 'step $step, full');
      }
      for (final fullness in [0, 500, 1000]) {
        expect(lift(0, fullness), 1, reason: 'the body keeps its shape');
      }
    });

    test('fills from the middle, and a rising breath never sinks a step', () {
      for (var step = 1; step < StoneShape.steps; step++) {
        var before = StoneShape.relief(step, fullnessMilli: 0);
        for (var fullness = 25; fullness <= 1000; fullness += 25) {
          final now = StoneShape.relief(step, fullnessMilli: fullness);
          expect(now.lift, greaterThanOrEqualTo(before.lift));
          expect(now.warmth, greaterThanOrEqualTo(before.warmth));
          if (step > 1) {
            final outer = StoneShape.relief(step - 1, fullnessMilli: fullness);
            expect(now.lift, greaterThanOrEqualTo(outer.lift));
          }
          before = now;
        }
      }
    });

    test('has steps that lie inside each other', () {
      for (final side in ThumbSide.values) {
        for (var step = 1; step < StoneShape.steps; step++) {
          final outer = StoneShape.step(step - 1, thumbSide: side);
          for (final (x, y) in StoneShape.step(
            step,
            thumbSide: side,
          ).outline(90)) {
            expect(outer.contains(x, y), isTrue, reason: '$side $step');
          }
        }
        for (final (x, y) in StoneShape.step(0, thumbSide: side).outline(90)) {
          expect(x, inInclusiveRange(0, 1));
          expect(y, inInclusiveRange(0, 1));
        }
      }
    });

    test('leans toward the thumb that rests on it', () {
      final right = StoneShape.step(7, thumbSide: ThumbSide.right);
      final left = StoneShape.step(7, thumbSide: ThumbSide.left);
      expect(right.centerX, greaterThan(0.5));
      expect(left.centerX, closeTo(1 - right.centerX, 1e-9));
      expect(left.turn, -right.turn);
      expect(left.centerY, right.centerY);
    });
  });
}

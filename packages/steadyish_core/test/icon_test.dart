import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:steadyish_core/codegen.dart';
import 'package:steadyish_core/steadyish_core.dart';
import 'package:test/test.dart';

import 'support/png.dart';
import 'support/repo.dart';

void main() {
  final tokens = DesignTokens.fromJson(readJson('config/design_tokens.json'));
  final drawings = {
    for (final art in IconArt.values) art: iconSvg(tokens, art),
  };

  Map<int, List<(double, double)>> outlines(String svg) => {
    for (final m in RegExp(
      r'<path id="step-(\d)" d="M([^"]+)Z"/>',
    ).allMatches(svg))
      int.parse(m[1]!): [
        for (final point in m[2]!.split('L'))
          switch (point.split(' ')) {
            [final x, final y] => (double.parse(x), double.parse(y)),
            _ => throw FormatException('Not a point', point),
          },
      ],
  };

  group('the icon', () {
    test('is cut from the stone that the apps draw', () {
      for (final MapEntry(key: art, value: svg) in drawings.entries) {
        final steps = outlines(svg);
        expect(
          steps.keys,
          art == IconArt.tab ? [0, 2, 4, 6] : [0, 1, 2, 3, 4, 5, 6, 7],
          reason: art.path,
        );
        for (final MapEntry(key: index, value: points) in steps.entries) {
          final edge = StoneShape.step(
            index,
            thumbSide: ThumbSide.right,
          ).outline(points.length);
          for (final (i, (x, y)) in points.indexed) {
            expect(x / 1000, closeTo(edge[i].$1, 0.0006));
            expect(y / 1000, closeTo(edge[i].$2, 0.0006));
          }
        }
      }
    });

    test('is opaque and square, and only the browser tab gets corners', () {
      for (final MapEntry(key: art, value: svg) in drawings.entries) {
        expect(
          svg,
          startsWith(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">',
          ),
        );
        expect(
          svg,
          contains('<rect width="1024" height="1024" fill="url(#wall)"/>'),
        );
        expect(
          svg.contains('<rect width="1024" height="1024" rx="230"/>'),
          art == IconArt.tab,
          reason: art.path,
        );
      }
    });

    test('is a plain drawing with nothing to run or to fetch', () {
      for (final svg in drawings.values) {
        expect(svg, isNot(matches(RegExp(r'<script|<style|<image|\son\w+='))));
        for (final link in RegExp('href="([^"]*)"').allMatches(svg)) {
          expect(link[1], startsWith('#'));
        }
      }
    });

    test('uses the paint of its palette, and gray where the system tints', () {
      Iterable<SrgbColor> used(IconArt art) =>
          RegExp('#[0-9A-F]{6}')
              .allMatches(drawings[art]!)
              .map((m) => SrgbColor.parse(m[0]!));
      for (final (art, id) in [
        (IconArt.daylight, PaletteId.daylight),
        (IconArt.tab, PaletteId.daylight),
        (IconArt.evening, PaletteId.evening),
      ]) {
        final wall = tokens.palettes[id]!.zones[PaintZone.lifelines]!.field;
        expect(used(art), containsAll([wall.fill, wall.low]));
      }
      for (final color in used(IconArt.tinted)) {
        expect({color.red, color.green, color.blue}, hasLength(1));
      }
      expect(
        used(IconArt.tinted)
            .map((c) => c.relativeLuminance)
            .reduce((a, b) => a > b ? a : b),
        greaterThan(0.95),
      );
    });

    test('is small enough for a browser tab', () {
      expect(
        gzip.encode(utf8.encode(drawings[IconArt.tab]!)).length,
        lessThan(2048),
      );
    });
  });

  test('the pictures in the repository were drawn from these drawings', () {
    const icons = 'ios/Steadyish/Resources/Assets.xcassets/AppIcon.appiconset';
    for (final (path, art, size) in [
      ('$icons/icon.png', IconArt.daylight, 1024),
      ('$icons/icon-dark.png', IconArt.evening, 1024),
      ('$icons/icon-tinted.png', IconArt.tinted, 1024),
      ('apps/steadyish_site/web/apple-touch-icon.png', IconArt.daylight, 180),
    ]) {
      final png = PngFacts.read(
        File('${repoRoot().path}/$path').readAsBytesSync(),
      );
      expect((png.width, png.height), (size, size), reason: path);
      expect((png.bits, png.colorType), (8, 2), reason: '$path is not opaque');
      expect(
        png.notes['Drawn from'],
        '${sha256.convert(utf8.encode(drawings[art]!))}',
        reason: '$path is out of date. Run tool/draw_art.py.',
      );
    }
  });
}

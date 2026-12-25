import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'generated/design_tokens.g.dart';
import 'look.dart';

/// The three strengths of text on any surface.
enum Ink {
  /// Normal.
  text,

  /// Less important.
  soft,

  /// Important.
  accent;

  /// Its color on [paint].
  Color on(SurfaceColors paint) => switch (this) {
    text => paint.text,
    soft => paint.soft,
    accent => paint.accent,
  };
}

/// Measures text before it is laid out.
abstract final class Ruler {
  static final _lengths = <(String, int, int, String), double>{};

  /// Length of one line of [text].
  static double line(
    String text, {
    required TypeFace face,
    required int weight,
    required int letterWidth,
    required double size,
  }) =>
      size *
      _lengths.putIfAbsent((face.family, weight, letterWidth, text), () {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: lettering(
              face: face,
              weight: weight,
              letterWidth: letterWidth,
              size: 100,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final length = painter.width / 100;
        painter.dispose();
        return length;
      });
}

/// The bare style behind every text.
TextStyle lettering({
  required TypeFace face,
  required int weight,
  required int letterWidth,
  required double size,
  double? lineHeight,
  Color? color,
}) => TextStyle(
  fontFamily: face.family,
  fontSize: size,
  height: lineHeight,
  leadingDistribution: TextLeadingDistribution.even,
  fontVariations: [
    FontVariation.weight(weight.toDouble()),
    FontVariation.width(letterWidth.toDouble()),
  ],
  color: color,
);

/// Sets [text] so that its longest word fits in [room]. Letters get narrower
/// first, and only then smaller.
TextStyle fitted(
  String text, {
  required TypeStyle style,
  required double room,
  required Look look,
  Color? color,
}) {
  final face = TypeFaces.all[style.face]!;
  final size = LayoutRules.typePt(
    basePt: style.sizePt,
    scaleMilli: look.scaleMilli,
    stopsAtPt: style.stopsAtPt,
  );
  final weight = look.isBold
      ? math.min(style.weight + 200, face.maxWeight)
      : style.weight;
  final width = switch (face) {
    TypeFaces.body => LayoutRules.readingWidth(roomPt: room, sizePt: size),
    TypeFaces.display => LayoutRules.headingWidth(
      normalWidth: style.letterWidth,
      roomPt: room,
      sizePt: size,
      scaleMilli: look.scaleMilli,
    ),
    _ => style.letterWidth,
  };
  var fit = LetterFit(letterWidth: width.toDouble(), share: 1);
  final words = LayoutRules.pieces(text);
  final letters = words.fold(0, (most, word) => math.max(most, word.length));
  // Nearly everything fits. Then there is nothing to measure.
  if (letters * size * 0.95 > room) {
    double longest(int letterWidth) => words.fold(
      0,
      (most, word) => math.max(
        most,
        Ruler.line(
          word,
          face: face,
          weight: weight,
          letterWidth: letterWidth,
          size: size,
        ),
      ),
    );
    fit = LayoutRules.fitWord(
      roomPt: room - 0.5,
      normalPt: longest(width),
      narrowestPt: longest(face.minLetterWidth),
      normalWidth: width,
      narrowestWidth: face.minLetterWidth,
    );
  }
  return lettering(
    face: face,
    weight: weight,
    letterWidth: fit.letterWidth.toInt(),
    size: size * fit.share,
    lineHeight: style.lineHeightPercent / 100,
    color: color,
  );
}

/// Text in one of the app's styles.
final class Words extends StatelessWidget {
  /// Creates a text.
  const Words(
    this.text, {
    this.style = TypeStyles.body,
    this.ink = Ink.text,
    this.color,
    this.isHeading = false,
    this.isCentered = false,
    super.key,
  });

  /// What it says.
  final String text;

  /// How it is set.
  final TypeStyle style;

  /// Its strength on the surface below it.
  final Ink ink;

  /// Its color on a key or a plate, which are no surfaces.
  final Color? color;

  /// Whether screen readers can jump to it.
  final bool isHeading;

  /// Whether its lines are centered.
  final bool isCentered;

  @override
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    final words = Text(
      text,
      textAlign: isCentered ? TextAlign.center : TextAlign.start,
      style: fitted(
        text,
        style: style,
        room: ground.room,
        look: Look.of(context),
        color: color ?? ink.on(ground.paint),
      ),
    );
    return isHeading ? Semantics(header: true, child: words) : words;
  }
}

/// One line that is as wide as its room. Short words get wide letters, long
/// ones get narrow letters.
final class FittedLine extends StatelessWidget {
  /// Creates a line.
  const FittedLine(
    this.text, {
    required this.size,
    this.lineHeight = 0.8,
    this.ink = Ink.text,
    this.color,
    super.key,
  });

  /// What it says.
  final String text;

  /// Height of the letters, unless even the narrowest ones are too wide.
  final double size;

  /// Height of the line as a share of [size].
  final double lineHeight;

  /// Its strength on the surface below it.
  final Ink ink;

  /// Its color on a plate.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    const face = TypeFaces.display;
    final ground = Ground.of(context);
    final fit = LayoutRules.fitLine(
      roomPt: ground.room - 0.5,
      narrowestWidth: face.minLetterWidth,
      widestWidth: face.maxLetterWidth,
      measure: (letterWidth) => Ruler.line(
        text,
        face: face,
        weight: face.maxWeight,
        letterWidth: letterWidth,
        size: size,
      ),
    );
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      style: lettering(
        face: face,
        weight: face.maxWeight,
        letterWidth: fit.letterWidth.toInt(),
        size: size * fit.share,
        lineHeight: lineHeight,
        color: color ?? ink.on(ground.paint),
      ),
    );
  }
}

/// The name of a page, painted from wall to wall. A long one takes a few lines,
/// and each of them fills the wall.
final class PaintedTitle extends StatelessWidget {
  /// Creates a title.
  const PaintedTitle(this.text, {required this.size, super.key});

  /// What it says.
  final String text;

  /// Height of the letters.
  final double size;

  @override
  Widget build(BuildContext context) {
    const face = TypeFaces.display;
    double length(String word) => Ruler.line(
      word,
      face: face,
      weight: face.maxWeight,
      letterWidth: 100,
      size: size,
    );
    final words = text.split(' ');
    final counts = LayoutRules.titleLines(
      wordsPt: [for (final word in words) length(word)],
      gapPt: length(' '),
      roomPt: Ground.of(context).room,
    );
    final lines = <String>[];
    for (final count in counts) {
      final start = lines.fold(0, (n, line) => n + line.split(' ').length);
      lines.add(words.skip(start).take(count).join(' '));
    }
    final lineHeight = lines.length == 1 ? 0.8 : 0.94;
    return Semantics(
      container: true,
      excludeSemantics: true,
      header: true,
      label: text,
      child: Padding(
        // A line this low ends at the top of a capital. Letters like l and d
        // are taller.
        padding: EdgeInsets.only(top: size * (1.015 - lineHeight) / 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in lines)
              FittedLine(line, size: size, lineHeight: lineHeight),
          ],
        ),
      ),
    );
  }
}

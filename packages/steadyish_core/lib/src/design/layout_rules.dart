import 'dart:math' as math;

/// How one piece of text is set so that its longest word fits.
final class LetterFit {
  /// Creates a fit.
  const LetterFit({required this.letterWidth, required this.share});

  /// Value for the font's width axis, in percent.
  final double letterWidth;

  /// Size as a share of the full size.
  final double share;

  @override
  bool operator ==(Object other) =>
      other is LetterFit &&
      other.letterWidth == letterWidth &&
      other.share == share;

  @override
  int get hashCode => Object.hash(letterWidth, share);

  @override
  String toString() => 'LetterFit($letterWidth %, $share)';
}

/// Layout decisions that Flutter and SwiftUI must make the same way.
abstract final class LayoutRules {
  /// Smallest text scale.
  static const minScaleMilli = 850;

  /// Largest text scale.
  static const maxScaleMilli = 3100;

  /// Section and card headings stop growing here. Reading text never stops.
  static const headlineCapPt = 56;

  /// The name of an open reset stops growing at this size.
  static const stageTitleCapPt = 48;

  /// Above this scale everything stacks in one column.
  static const singleColumnAboveMilli = 1500;

  /// Below this width everything stacks in one column.
  static const singleColumnBelowPt = 340;

  /// From this width the dock stands at the side.
  static const railFromPt = 700;

  /// A window shorter than this puts the dock at the side too, if it is wide
  /// enough to give up [railPt].
  static const railBelowHeightPt = 480;

  /// Narrowest short window with the dock at the side.
  static const railNeedsPt = 480;

  /// Space between the edge of the dock and the tabs in it. The corners inside
  /// are rounder by just this much, so both curves share a center.
  static const dockPadPt = 6;

  /// Space between two tabs, and between the keys at the top of a page.
  static const dockGapPt = 8;

  /// Height of the dock along the bottom.
  static const dockPt = 68;

  /// Width of the dock at the side.
  static const railPt = 84;

  /// Height of a tab in the dock at the side.
  static const railTabPt = 64;

  /// Height of the dock at the side.
  static const railHeightPt = 3 * railTabPt + 2 * dockGapPt + 2 * dockPadPt;

  /// Space around the keys at the top of a page, which share a tray.
  static const clusterPadPt = 4;

  /// Width of 988, Comfort and About together.
  static const clusterPt = 184;

  /// Height of the row at the top, which stays while the page scrolls.
  static const headerPt = 56;

  /// Room for small print beside the keys at the top, at the standard text
  /// size. There are three lines for it, and with larger text two.
  static const stampNeedsPt = 130;

  /// The same when it has two lines.
  static const stampNeedsInTwoLinesPt = 160;

  /// Largest text scale with three lines.
  static const threeStampLinesUpToMilli = 1190;

  /// Space between cards that share a row.
  static const gridGapPt = 12;

  /// Room a reset needs beside its neighbor at the standard text size.
  static const resetCellPt = 250;

  /// Room a program needs beside its neighbor at the standard text size.
  static const cardCellPt = 340;

  /// Widest content, so a large iPad keeps its lines short.
  static const contentMaxPt = 1180;

  /// Widest column of plain text.
  static const readingPt = 620;

  /// Space at the sides of a page on a phone.
  static const normalMarginPt = 16;

  /// The same with very large text, which needs the room itself.
  static const tightMarginPt = 12;

  /// Text scale above which the margin gives way.
  static const tightMarginAboveMilli = 2000;

  /// The same on a tablet.
  static const wideMarginPt = 28;

  /// From this width the stone and its words stand side by side.
  static const stoneBesideFromPt = 760;

  /// Largest stone on a phone.
  static const stoneNormalPt = 318;

  /// Largest stone on a tablet.
  static const stoneWidePt = 460;

  /// Smallest stone a thumb can rest on without covering all of it.
  static const stoneSmallestPt = 180;

  /// Above and below the stone: the marks for each breath, the pacer control,
  /// the primary spoken audio row, and the space between them.
  static const aroundStonePt = 248;

  /// The word that says what to do right now, at the standard text size.
  static const phaseWordNormalPt = 60;

  /// The same word stops growing at this size.
  static const phaseWordCapPt = 76;

  /// A page shorter than this has no room for a sentence above the stone.
  static const subtitleAboveFromPt = 640;

  /// Height of two lines of that sentence at the standard text size.
  static const subtitlePt = 48;

  /// Height of a line of painted letters as a share of their size.
  static const paintedLine = 1.035;

  /// How much longer than its room a line of a painted title may be before
  /// its letters are narrowed.
  static const titleSqueeze = 1.3;

  /// Largest painted title.
  static const paintedTitleMaxPt = 200.0;

  /// System text size times the Comfort setting, kept in range.
  static int textScaleMilli({
    required int dynamicTypeMilli,
    required int comfortMilli,
  }) => (dynamicTypeMilli * comfortMilli ~/ 1000).clamp(
    minScaleMilli,
    maxScaleMilli,
  );

  /// Whether side-by-side content should stack.
  static bool singleColumn({required int widthPt, required int scaleMilli}) =>
      scaleMilli > singleColumnAboveMilli || widthPt < singleColumnBelowPt;

  /// Size of a text style at a text scale.
  static double typePt({
    required int basePt,
    required int scaleMilli,
    int? stopsAtPt,
  }) {
    final size = basePt * scaleMilli / 1000;
    return stopsAtPt == null ? size : math.min(size, stopsAtPt.toDouble());
  }

  /// Finds how to set text whose longest word is [normalPt] long at the
  /// normal letter width and [narrowestPt] at the narrowest.
  ///
  /// Letters get narrower first. Only when they cannot, the whole text gets
  /// smaller. So a word never has to break in two.
  static LetterFit fitWord({
    required double roomPt,
    required double normalPt,
    required double narrowestPt,
    required int normalWidth,
    required int narrowestWidth,
  }) {
    if (normalPt <= roomPt) {
      return LetterFit(letterWidth: normalWidth.toDouble(), share: 1);
    }
    if (narrowestPt <= roomPt && normalPt > narrowestPt) {
      final part = (roomPt - narrowestPt) / (normalPt - narrowestPt);
      final width = narrowestWidth + (normalWidth - narrowestWidth) * part;
      return LetterFit(letterWidth: width.floorToDouble(), share: 1);
    }
    return LetterFit(
      letterWidth: narrowestWidth.toDouble(),
      share: roomPt / narrowestPt,
    );
  }

  /// Letter width of reading text, in percent. Short lines get narrow letters,
  /// so a column of large text still holds a few words in every line.
  static int readingWidth({required double roomPt, required double sizePt}) =>
      (30 + 5 * roomPt / sizePt).clamp(75, 100).floor();

  /// Letter width of a heading. With large text it is as narrow as 70 percent
  /// of [normalWidth], so that a heading does not fill a whole phone.
  static int headingWidth({
    required int normalWidth,
    required double roomPt,
    required double sizePt,
    required int scaleMilli,
  }) => scaleMilli > singleColumnAboveMilli
      ? (normalWidth * (roomPt / sizePt / 10).clamp(0.7, 1)).floor()
      : normalWidth;

  /// Finds the letter width at which one line is as wide as its room.
  ///
  /// [measure] gives the length of the line at a letter width.
  static LetterFit fitLine({
    required double roomPt,
    required int narrowestWidth,
    required int widestWidth,
    required double Function(int letterWidth) measure,
  }) {
    final shortest = measure(narrowestWidth);
    if (shortest > roomPt) {
      return LetterFit(
        letterWidth: narrowestWidth.toDouble(),
        share: roomPt / shortest,
      );
    }
    var (fits, limit) = (narrowestWidth, widestWidth);
    while (fits < limit) {
      final middle = (fits + limit + 1) ~/ 2;
      if (measure(middle) <= roomPt) {
        fits = middle;
      } else {
        limit = middle - 1;
      }
    }
    return LetterFit(letterWidth: fits.toDouble(), share: 1);
  }

  /// Size of the painted title of a page. It is fitted to the page and stays
  /// larger than any text, so it does not follow the text scale.
  static double paintedTitlePt({required int widthPt, required int heightPt}) =>
      math.min(math.min(widthPt * 0.24, heightPt * 0.19), paintedTitleMaxPt);

  /// Size of the painted title of a sheet, which can run over a few lines.
  static double sheetTitlePt({
    required double roomPt,
    required double heightPt,
    required int scaleMilli,
  }) => _titlePt(
    math.min(roomPt * 0.15, heightPt * 0.16),
    scaleMilli: scaleMilli,
    capPt: headlineCapPt,
  );

  /// Size of the painted title of an open reset. The stone is the largest thing
  /// on that page, so its name is a third smaller than that of a sheet.
  static double stageTitlePt({
    required double roomPt,
    required double heightPt,
    required int scaleMilli,
  }) => _titlePt(
    math.min(roomPt * 0.1, heightPt * 0.16),
    scaleMilli: scaleMilli,
    capPt: stageTitleCapPt,
  );

  /// A title grows with the text up to [capPt]. One that is larger already
  /// stays as it is.
  static double _titlePt(
    double size, {
    required int scaleMilli,
    required int capPt,
  }) => math.min(size * scaleMilli / 1000, math.max(size, capPt.toDouble()));

  /// Everything in [text] that has to stay on one line. A line may end after a
  /// hyphen in a word, but not at one in a phone number or at a non-breaking
  /// space.
  static List<String> pieces(String text) => [
    for (final piece in text.split(RegExp(r'[ \n]|(?<=-)(?=[^0-9 \n])')))
      if (piece.isNotEmpty) piece,
  ];

  /// How many words of a painted title go in each of its lines.
  ///
  /// [wordsPt] are the lengths of the words at the normal letter width, and
  /// [gapPt] is the space between two of them. It takes the fewest lines that
  /// narrower letters can still fill, and then the most even ones.
  static List<int> titleLines({
    required List<double> wordsPt,
    required double gapPt,
    required double roomPt,
  }) {
    for (var count = 1; count < wordsPt.length; count++) {
      final (longest, lines) = _evenLines(wordsPt, gapPt, count);
      if (longest <= roomPt * titleSqueeze) return lines;
    }
    return List.filled(wordsPt.length, 1);
  }

  /// The split into [count] lines whose longest line is shortest.
  static (double, List<int>) _evenLines(
    List<double> words,
    double gap,
    int count,
  ) {
    double length(int end) =>
        words.take(end).reduce((a, b) => a + b) + gap * (end - 1);
    if (count == 1) return (length(words.length), [words.length]);
    var best = (double.infinity, const <int>[]);
    for (var first = 1; first <= words.length - count + 1; first++) {
      final (rest, lines) = _evenLines(words.sublist(first), gap, count - 1);
      final longest = math.max(length(first), rest);
      if (longest < best.$1) best = (longest, [first, ...lines]);
    }
    return best;
  }

  /// Whether the dock stands at the side instead of the bottom.
  static bool usesRail({required int widthPt, required int heightPt}) =>
      widthPt >= railFromPt ||
      (heightPt < railBelowHeightPt && widthPt >= railNeedsPt);

  /// Space at both sides of a page that is [widthPt] wide.
  static int marginPt({required int widthPt, required int scaleMilli}) =>
      widthPt >= railFromPt
      ? wideMarginPt
      : (scaleMilli > tightMarginAboveMilli ? tightMarginPt : normalMarginPt);

  /// Whether the open reset puts its stone beside the words instead of above
  /// them. [heightPt] is what the page shows without scrolling.
  static bool stoneIsBeside({
    required double roomPt,
    required double heightPt,
    required int scaleMilli,
  }) =>
      scaleMilli <= singleColumnAboveMilli &&
      (roomPt >= stoneBesideFromPt ||
          (heightPt < railBelowHeightPt && roomPt >= railNeedsPt));

  /// Size of the word below the stone.
  static double phaseWordPt({required int scaleMilli}) => math.min(
    phaseWordNormalPt * scaleMilli / 1000,
    phaseWordCapPt.toDouble(),
  );

  /// Whether the sentence below the name of an open reset stays above the
  /// stone. On a short page, and with large text, it goes below the control.
  static bool subtitleIsAbove({
    required double heightPt,
    required int scaleMilli,
  }) => heightPt >= subtitleAboveFromPt && scaleMilli <= singleColumnAboveMilli;

  /// Size of the Pocket Stone.
  ///
  /// The name above it, the word below it and the control stay on the first
  /// screen, so nobody has to look for them. With large text there is no room
  /// for that, and the stone takes half of the page.
  static double stonePt({
    required double roomPt,
    required double heightPt,
    required int scaleMilli,
    required bool isBeside,
  }) {
    final room = isBeside ? roomPt * 0.46 : roomPt;
    final height = isBeside
        ? heightPt * 0.76
        : scaleMilli > singleColumnAboveMilli
        ? heightPt * 0.5
        : heightPt - _aroundStonePt(roomPt, heightPt, scaleMilli);
    final largest = roomPt >= railNeedsPt ? stoneWidePt : stoneNormalPt;
    return math.max(
      math.min(math.min(room, height), largest.toDouble()),
      stoneSmallestPt.toDouble(),
    );
  }

  static double _aroundStonePt(double roomPt, double heightPt, int scaleMilli) {
    final name = stageTitlePt(
      roomPt: roomPt,
      heightPt: heightPt,
      scaleMilli: scaleMilli,
    );
    final sentence = subtitleIsAbove(heightPt: heightPt, scaleMilli: scaleMilli)
        ? subtitlePt * scaleMilli / 1000
        : 0.0;
    final word = phaseWordPt(scaleMilli: scaleMilli);
    return aroundStonePt + (2 * name + word) * paintedLine + sentence;
  }

  /// Width of each of the three equal tabs in the dock along the bottom. The
  /// dock is as wide as the cards above it.
  static double dockTabWidthPt({
    required int widthPt,
    required int scaleMilli,
  }) =>
      (widthPt -
          2 * marginPt(widthPt: widthPt, scaleMilli: scaleMilli) -
          2 * dockPadPt -
          2 * dockGapPt) /
      3;

  /// Space below the dock. It floats as far from the bottom edge as from the
  /// sides, and never over the home indicator.
  static double dockBottomPt({
    required double insetPt,
    required double marginPt,
  }) => math.max(insetPt, marginPt);

  /// Whether the small print of a page fits in the [roomPt] beside the keys at
  /// the top. If not, it goes below the first sentence.
  static bool stampIsOnTop({required double roomPt, required int scaleMilli}) {
    final needsPt = scaleMilli <= threeStampLinesUpToMilli
        ? stampNeedsPt
        : stampNeedsInTwoLinesPt;
    return scaleMilli <= singleColumnAboveMilli &&
        roomPt * 1000 >= needsPt * scaleMilli;
  }

  /// How many cards share a row that is [widthPt] wide, when each needs
  /// [cellPt] at the standard text size.
  static int columns({
    required int widthPt,
    required int scaleMilli,
    required int cellPt,
    required int atLeast,
    required int atMost,
  }) => singleColumn(widthPt: widthPt, scaleMilli: scaleMilli)
      ? 1
      : ((widthPt + gridGapPt) * 1000 ~/ ((cellPt + gridGapPt) * scaleMilli))
            .clamp(atLeast, atMost);
}

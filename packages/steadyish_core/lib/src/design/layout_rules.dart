/// Layout decisions that Flutter and SwiftUI must make the same way.
abstract final class LayoutRules {
  /// Smallest text scale.
  static const minScaleMilli = 850;

  /// Largest text scale.
  static const maxScaleMilli = 3100;

  /// Headlines stop here so a long word still fits a 320-point screen.
  static const headlineCapPt = 56.0;

  /// Above this scale everything stacks in one column.
  static const singleColumnAboveMilli = 1500;

  /// Below this width everything stacks in one column.
  static const singleColumnBelowPt = 340;

  /// Above this scale Comfort and About leave the top strip for the page.
  static const utilitiesInFlowAboveMilli = 2000;

  /// Widest column of text.
  static const readingWidthPt = 680;

  /// Widest dock, so tabs stay under a thumb on an iPad.
  static const dockMaxWidthPt = 460;

  /// Space between the dock and the screen edges.
  static const dockMarginPt = 14;

  /// From this width the dock and the utilities share one row at the bottom.
  /// With dock labels at their largest, that row needs 654 points.
  static const oneBarFromPt = 660;

  /// Dock labels stop here. Holding a tab shows the large version.
  static const dockLabelCapPt = 21.0;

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

  /// Size of a headline.
  static double headlinePt({required int basePt, required int scaleMilli}) {
    final size = basePt * scaleMilli / 1000;
    return size > headlineCapPt ? headlineCapPt : size;
  }

  /// Sizes a headline may take, as shares of its full size.
  static const headlineSteps = [
    1.0,
    0.94,
    0.88,
    0.82,
    0.76,
    0.7,
    0.64,
    0.58,
    0.52,
  ];

  /// Largest of the [headlineSteps] at which a word that is [longestWordPt]
  /// long at full size still fits into [widthPt].
  static double headlineStep({
    required double longestWordPt,
    required double widthPt,
  }) => headlineSteps.firstWhere(
    (step) => longestWordPt * step <= widthPt,
    orElse: () => headlineSteps.last,
  );

  /// Size of anything that is not a headline.
  static double bodyPt({required int basePt, required int scaleMilli}) =>
      basePt * scaleMilli / 1000;

  /// Size of a dock label.
  static double dockLabelPt({required int basePt, required int scaleMilli}) {
    final size = basePt * scaleMilli / 1000;
    return size > dockLabelCapPt ? dockLabelCapPt : size;
  }

  /// Whether Comfort and About sit in the page instead of the top strip.
  static bool utilitiesInFlow({required int scaleMilli}) =>
      scaleMilli > utilitiesInFlowAboveMilli;

  /// Whether the dock and the utilities fit in one row.
  static bool oneBar({required int widthPt}) => widthPt >= oneBarFromPt;

  /// Width of one dock tab on a screen this wide.
  static double dockTabWidthPt({required int widthPt}) {
    final available = widthPt - 2 * dockMarginPt;
    return (available > dockMaxWidthPt ? dockMaxWidthPt : available) / 3;
  }
}

import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../generated/design_tokens.g.dart';

/// Every kind of text in the app.
enum TextKind {
  /// Name of a page or a sheet.
  screenTitle(TypeFaces.display, TypeSizes.screenTitle),

  /// Name of a section.
  sectionTitle(TypeFaces.display, TypeSizes.sectionTitle),

  /// Name of a card.
  cardTitle(TypeFaces.display, TypeSizes.cardTitle),

  /// Larger reading text.
  lead(TypeFaces.body, TypeSizes.lead),

  /// Reading text.
  body(TypeFaces.body, TypeSizes.body),

  /// Emphasis inside reading text.
  strong(TypeFaces.body, TypeSizes.body),

  /// Words on a button.
  control(TypeFaces.body, TypeSizes.control),

  /// Words on the dock.
  dock(TypeFaces.body, TypeSizes.dock),

  /// Small print.
  note(TypeFaces.body, TypeSizes.note),

  /// Statuses, times and prices.
  status(TypeFaces.mono, TypeSizes.status);

  const TextKind(this.face, this.points);

  /// Typeface.
  final TypeFace face;

  /// Size at the standard setting.
  final double points;

  /// Size at [scaleMilli]. Headlines and dock labels stop at a size that still
  /// fits a 320-point screen. Everything else follows the reader all the way.
  double size(int scaleMilli) {
    final base = points.toInt();
    return switch (this) {
      screenTitle ||
      sectionTitle ||
      cardTitle => LayoutRules.headlinePt(basePt: base, scaleMilli: scaleMilli),
      dock => LayoutRules.dockLabelPt(basePt: base, scaleMilli: scaleMilli),
      _ => LayoutRules.bodyPt(basePt: base, scaleMilli: scaleMilli),
    };
  }

  bool get _isStrong => this == strong || this == control || this == dock;

  bool get _isHeadline => face == TypeFaces.display;
}

/// Everything a widget needs to know to draw itself.
@immutable
final class Look {
  /// Creates a look.
  const Look({
    required this.palette,
    required this.scaleMilli,
    required this.thumbSide,
    required this.isBold,
    required this.isStill,
  });

  /// Combines the reader's choices with the device's settings.
  factory Look.from(ComfortSettings comfort, MediaQueryData device) => Look(
    palette: comfort.resolvePalette(
      systemDark: device.platformBrightness == Brightness.dark,
      systemHighContrast: device.highContrast,
    ),
    scaleMilli: LayoutRules.textScaleMilli(
      dynamicTypeMilli: (device.textScaler.scale(17) / 17 * 1000).round(),
      comfortMilli: comfort.scaleMilli,
    ),
    thumbSide: comfort.thumbSide,
    isBold: device.boldText,
    isStill: device.disableAnimations,
  );

  /// The look around [context].
  static Look of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LookScope>()!.look;

  /// Which of the four palettes.
  final PaletteId palette;

  /// Text size in thousandths.
  final int scaleMilli;

  /// Side the one-handed controls sit on.
  final ThumbSide thumbSide;

  /// Whether the device asks for bold text.
  final bool isBold;

  /// Reduce Motion: things change at once, and nothing drifts.
  final bool isStill;

  /// Colors of the palette.
  PaletteColors get colors => steadyishPalettes[palette]!;

  /// Large text stacks everything that normally sits side by side.
  bool get stacks => scaleMilli > LayoutRules.singleColumnAboveMilli;

  /// Whether 988, Comfort and About are part of the page.
  bool get utilitiesInFlow =>
      LayoutRules.utilitiesInFlow(scaleMilli: scaleMilli);

  /// Very large text gets the room that margins would take.
  double get margin => utilitiesInFlow ? Space.snug : Space.page;

  /// Room inside a card.
  double get cardPadding => utilitiesInFlow ? Space.snug : Space.base;

  /// Whether the thumb is on the right.
  bool get isRightHanded => thumbSide == ThumbSide.right;

  /// Color of a program's status.
  Color status(LiveStatus status) => switch (status) {
    LiveStatus.open => colors.statusOpen,
    LiveStatus.waitlistOrSeasonal => colors.statusWaitlist,
    LiveStatus.paused => colors.statusPaused,
    LiveStatus.verifyOnSite => colors.statusVerify,
  };

  /// How [kind] is set.
  TextStyle text(TextKind kind, {Color? color}) {
    final face = kind.face;
    final size = kind.size(scaleMilli);
    final weight = kind._isStrong || isBold ? face.strongWeight : face.weight;
    return TextStyle(
      fontFamily: face.family,
      fontSize: size,
      height: face.lineHeightPercent / 100,
      letterSpacing: size * face.trackingMilliEm / 1000,
      fontVariations: [FontVariation.weight(weight.toDouble())],
      leadingDistribution: TextLeadingDistribution.even,
      color: color ?? colors.textPrimary,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Look &&
      other.palette == palette &&
      other.scaleMilli == scaleMilli &&
      other.thumbSide == thumbSide &&
      other.isBold == isBold &&
      other.isStill == isStill;

  @override
  int get hashCode =>
      Object.hash(palette, scaleMilli, thumbSide, isBold, isStill);
}

/// Hands a [Look] to everything below.
final class LookScope extends InheritedWidget {
  /// Creates a scope.
  const LookScope({required this.look, required super.child, super.key});

  /// The look.
  final Look look;

  @override
  bool updateShouldNotify(LookScope oldWidget) => oldWidget.look != look;
}

/// Text in one of the app's styles.
final class Words extends StatelessWidget {
  /// Creates a text.
  const Words(
    this.text, {
    this.kind = TextKind.body,
    this.color,
    this.isHeading = false,
    this.isCentered = false,
    super.key,
  });

  /// What it says.
  final String text;

  /// How it is set.
  final TextKind kind;

  /// Color, or the normal text color.
  final Color? color;

  /// Whether screen readers can jump to it.
  final bool isHeading;

  /// Whether it is centered.
  final bool isCentered;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final style = look.text(kind, color: color);
    return Semantics(
      header: isHeading ? true : null,
      child: kind._isHeadline && look.stacks
          ? LayoutBuilder(
              builder: (context, box) => _text(_shrunk(style, box.maxWidth)),
            )
          : _text(style),
    );
  }

  Text _text(TextStyle style) => Text(
    text,
    style: style,
    textAlign: isCentered ? TextAlign.center : TextAlign.start,
  );

  /// Large headlines give up size before they break a word in two.
  TextStyle _shrunk(TextStyle style, double width) {
    final words = TextPainter(
      text: TextSpan(text: text.replaceAll(' ', '\n'), style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final step = LayoutRules.headlineStep(
      longestWordPt: words.width,
      widthPt: width,
    );
    words.dispose();
    return style.apply(fontSizeFactor: step, letterSpacingFactor: step);
  }
}

import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'generated/design_tokens.g.dart';

/// Everything that the reader or the device decides.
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

  /// The look around [context], or null if there is none.
  static Look? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LookScope>()?.look;

  /// The look around [context].
  static Look of(BuildContext context) => maybeOf(context)!;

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

  /// Large text stacks what normally sits side by side, and nothing leans.
  bool get stacks => scaleMilli > LayoutRules.singleColumnAboveMilli;

  /// Whether the thumb is on the right.
  bool get isRightHanded => thumbSide == ThumbSide.right;

  /// The side of the thumb.
  Alignment get thumbEdge =>
      isRightHanded ? Alignment.centerRight : Alignment.centerLeft;

  /// Puts the last of [children] where the thumb is.
  List<Widget> towardThumb(List<Widget> children) =>
      isRightHanded ? children : children.reversed.toList();

  /// How long an answer to a touch takes.
  Duration get answer => isStill ? Motion.reduced : Motion.answer;

  /// How long something takes to move to a new place.
  Duration get settle => isStill ? Motion.reduced : Motion.settle;

  /// A size that grows with the text, up to [most].
  double grown(double points, double most) =>
      (points * scaleMilli / 1000).clamp(0, most).toDouble();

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

/// What a widget stands on.
///
/// Text takes its colors from here, so it can only have one that is readable on
/// its surface. It also reads how much [room] there is, because a word that is
/// too long is fitted before it is laid out.
final class Ground extends InheritedWidget {
  /// Creates a ground.
  const Ground({
    required this.zone,
    required this.role,
    required this.room,
    required super.child,
    super.key,
  });

  /// The paint of this part of the app.
  final ZoneColors zone;

  /// Which of its surfaces.
  final SurfaceRole role;

  /// Width for text, in points.
  final double room;

  /// Colors of the surface.
  SurfaceColors get paint => zone.surface(role);

  /// Paint of the main key. On a dark block it has the color of a sign, because
  /// the usual one can be as dark as the block.
  KeyColors get mainKey => role == SurfaceRole.block ? zone.sign : zone.key;

  /// Paint of a key that is on. It is a sign, except on the painted wall, which
  /// can have the same color as the sign.
  KeyColors get onKey => role == SurfaceRole.field ? zone.key : zone.sign;

  /// The ground around [context].
  static Ground of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Ground>()!;

  @override
  bool updateShouldNotify(Ground oldWidget) =>
      oldWidget.zone != zone ||
      oldWidget.role != role ||
      oldWidget.room != room;
}

/// Changes how much room there is, and nothing else.
final class Room extends StatelessWidget {
  /// Creates a room that is [points] wide.
  const Room(this.points, {required this.child, super.key});

  /// Its width.
  final double points;

  /// What stands in it.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    return Ground(
      zone: ground.zone,
      role: ground.role,
      room: points,
      child: child,
    );
  }
}

/// Finds a surface by its role.
extension ZoneSurfaces on ZoneColors {
  /// The colors of [role].
  SurfaceColors surface(SurfaceRole role) => switch (role) {
    SurfaceRole.field => field,
    SurfaceRole.slab => slab,
    SurfaceRole.well => well,
    SurfaceRole.block => block,
  };
}

/// Finds the colors of a status.
extension StatusPlates on StatusColors {
  /// The plate for [status].
  PlateColors plate(LiveStatus status) => switch (status) {
    LiveStatus.open => open,
    LiveStatus.waitlistOrSeasonal => waitlistOrSeasonal,
    LiveStatus.paused => paused,
    LiveStatus.verifyOnSite => verifyOnSite,
  };
}

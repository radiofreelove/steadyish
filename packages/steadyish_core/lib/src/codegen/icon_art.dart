import '../design/color.dart';
import '../design/design_tokens.dart';
import '../design/stone_shape.dart';
import '../state/app_state.dart' show ThumbSide;

/// The icons, each with the file it is written to.
enum IconArt {
  /// The app icon by day.
  daylight('assets/brand/icon.svg'),

  /// The app icon on a dark Home Screen.
  evening('assets/brand/icon-dark.svg'),

  /// The gray one that iOS tints itself.
  tinted('assets/brand/icon-tinted.svg'),

  /// The tiny one in a browser tab. Half the steps, cut deeper.
  tab('apps/steadyish_site/web/icon.svg');

  const IconArt(this.path);

  /// Path from the root of the repository.
  final String path;
}

/// Draws [art]: the Pocket Stone in the middle of a breath, on the wall of
/// the Lifelines level.
String iconSvg(DesignTokens tokens, IconArt art) =>
    _IconPen(tokens, art).draw();

final class _IconPen {
  _IconPen(DesignTokens tokens, this.art)
    : palette =
          tokens.palettes[art == IconArt.evening
              ? PaletteId.evening
              : PaletteId.daylight]!;

  /// Three steps lie low and cold, four stand up warm.
  static const _fullness = 571;

  final IconArt art;
  final SteadyishPalette palette;
  final _defs = StringBuffer();
  final _body = StringBuffer();

  bool get _isTiny => art == IconArt.tab;

  /// The stone's share of the icon.
  double get _share => _isTiny ? 0.95 : 0.91;

  /// How far a step stands out, in thousandths of the stone.
  double get _rise => _isTiny ? 40 : 27;

  StonePaint get _stone => palette.stone;

  String draw() {
    final steps = [
      for (var i = 0; i < StoneShape.steps; i += _isTiny ? 2 : 1) i,
    ];
    for (final (at, index) in steps.indexed) {
      _define(index);
      _cut(index, under: at == 0 ? null : steps[at - 1]);
    }
    final wall = palette.zones[PaintZone.lifelines]!.field;
    final scale = _share * 1.024;
    final left = 512 - 500 * scale;
    final top = 512 - (512.6 + _rise / 2) * scale;
    final picture =
        '<rect width="1024" height="1024" fill="url(#wall)"/>\n'
        '<g transform="translate(${_n(left)} ${_n(top)}) '
        'scale(${_n(scale, 4)})">\n$_body</g>\n';
    final black = SrgbColor.gray(0);
    final (from, to) = art == IconArt.tinted
        ? (black, black)
        : (wall.fill, wall.low);
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">\n'
        '<defs>\n'
        '<linearGradient id="wall" x2="0" y2="1">'
        '<stop stop-color="$from"/><stop offset="1" stop-color="$to"/>'
        '</linearGradient>\n'
        '${_isTiny ? '<clipPath id="tile"><rect width="1024" height="1024" rx="230"/></clipPath>\n' : ''}'
        '$_defs</defs>\n'
        '${_isTiny ? '<g clip-path="url(#tile)">\n$picture</g>\n' : picture}'
        '</svg>\n';
  }

  /// The outline of a step, a thousand units to the stone.
  void _define(int index) {
    final edge = StoneShape.step(
      index,
      thumbSide: ThumbSide.right,
    ).outline(_isTiny ? 48 : 96);
    final digits = _isTiny ? 0 : 1;
    final points = [
      for (final (x, y) in edge)
        '${_n(x * 1000, digits)} ${_n(y * 1000, digits)}',
    ];
    _defs
      ..writeln('<path id="step-$index" d="M${points.join('L')}Z"/>')
      ..writeln(
        '<clipPath id="cut-$index"><use href="#step-$index"/></clipPath>',
      );
  }

  /// One lamp, up and to the left, falls across a step.
  void _light(String id, List<(SrgbColor, double)> stops) {
    _defs.write(
      '<linearGradient id="$id" x1=".14" y1=".02" x2=".81" y2=".98">',
    );
    for (final (i, (color, alpha)) in stops.indexed) {
      final offset = i / (stops.length - 1);
      _defs.write(
        '<stop offset="${_n(offset, 1)}" stop-color="${_tone(color)}"'
        '${alpha < 1 ? ' stop-opacity="${_n(alpha)}"' : ''}/>',
      );
    }
    _defs.writeln('</linearGradient>');
  }

  void _cut(int index, {required int? under}) {
    final StoneRelief(:lift, :warmth) = StoneShape.relief(
      index,
      fullnessMilli: _fullness,
    );
    final t = index / (StoneShape.steps - 1);
    final face = _stone.coldRim
        .mixedWith(_stone.coldCore, t)
        .mixedWith(_stone.warmRim.mixedWith(_stone.warmCore, t), warmth);
    final side = _stone.coldWall.mixedWith(_stone.warmWall, warmth);
    final glow = face.mixedWith(_stone.light, 0.85);
    final step = 'href="#step-$index"';
    final line = 'stroke="url(#edge-$index)" stroke-width="${_isTiny ? 9 : 5}"';
    if (lift > 0) {
      _light('face-$index', [
        (face.mixedWith(_stone.light, 0.24), 1),
        (face, 1),
        (face.mixedWith(side, 0.26), 1),
      ]);
      _light('side-$index', [(face.mixedWith(side, 0.65), 1), (side, 1)]);
      _light('edge-$index', [(glow, 0.95), (glow, 0.15), (glow, 0)]);
      final shade = _tone(_stone.shadow.mixedWith(_stone.warmShade, warmth));
      final cast =
          '<use $step x="${_n(_rise * 0.5)}" y="${_n(_rise * 1.8)}" '
          'fill="$shade" fill-opacity="${under == null ? '.36' : '.5'}"/>'
          '<use $step y="${_n(_rise)}" fill="url(#side-$index)"/>';
      _body
        ..writeln(
          under == null ? cast : '<g clip-path="url(#cut-$under)">$cast</g>',
        )
        ..writeln('<use $step fill="url(#face-$index)" $line/>');
    } else {
      _light('face-$index', [
        (face.mixedWith(_stone.shadow, 0.2), 1),
        (face, 1),
        (face.mixedWith(_stone.light, 0.07), 1),
      ]);
      _light('edge-$index', [(glow, 0), (glow, 0.1), (glow, 0.7)]);
      _body
        ..writeln(
          '<g clip-path="url(#cut-$index)">'
          '<use $step fill="${_tone(_stone.shadow)}"/>'
          '<use $step x="${_n(_rise * 0.42)}" y="${_n(_rise * 0.95)}" '
          'fill="url(#face-$index)"/></g>',
        )
        ..writeln('<use $step fill="none" $line/>');
    }
  }

  /// The system tints by brightness, so its icon gets the gray that is as
  /// bright as each color, with the warm middle turned up to white.
  SrgbColor _tone(SrgbColor color) => art == IconArt.tinted
      ? SrgbColor.gray(
          color.relativeLuminance / _stone.warmCore.relativeLuminance,
        )
      : color;

  static String _n(double value, [int digits = 2]) => digits == 0
      ? value.round().toString()
      : value.toStringAsFixed(digits).replaceFirst(RegExp(r'\.?0+$'), '');
}

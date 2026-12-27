import '../enums/wire_enums.dart';
import '../haptics/haptic_pattern.dart';
import '../json/json_reader.dart';
import 'color.dart';
import 'layout_rules.dart';

/// The four palettes.
enum PaletteId {
  /// Paint in the light.
  daylight('daylight', 'Daylight', isDark: false, isHighContrast: false),

  /// The same paint at half past nine in the evening.
  evening('evening', 'Evening', isDark: true, isHighContrast: false),

  /// Daylight with stronger contrast.
  daylightHighContrast(
    'daylight_high_contrast',
    'Daylight, high contrast',
    isDark: false,
    isHighContrast: true,
  ),

  /// Evening with stronger contrast.
  eveningHighContrast(
    'evening_high_contrast',
    'Evening, high contrast',
    isDark: true,
    isHighContrast: true,
  );

  const PaletteId(
    this.wire,
    this.label, {
    required this.isDark,
    required this.isHighContrast,
  });

  /// Key in the tokens file.
  final String wire;

  /// Name shown in the Comfort sheet.
  final String label;

  /// Light text on dark surfaces.
  final bool isDark;

  /// Meets the stricter text floors.
  final bool isHighContrast;
}

/// The parts of the app. Each is painted its own color, like the levels of a
/// parking garage.
enum PaintZone {
  /// Sheets, the website's plain pages, and anything outside the three tabs.
  house('house'),

  /// Practical programs.
  lifelines('lifelines'),

  /// Brief resets.
  resets('resets'),

  /// Boundary texts, today's list and off-topic prompts.
  shield('shield');

  const PaintZone(this.wire);

  /// Key in the tokens file.
  final String wire;
}

/// The surfaces every zone has.
enum SurfaceRole {
  /// The painted wall. The page itself.
  field('field'),

  /// A raised card.
  slab('slab'),

  /// A place cut into a card.
  well('well'),

  /// A plate in the opposite tone: numerals, the weekly deck, today's slate.
  block('block');

  const SurfaceRole(this.wire);

  /// Key in the tokens file.
  final String wire;
}

/// A surface, and the only colors that may be used on it.
///
/// Every surface brings its own ink, so readable text is a property of the
/// surface and not something each screen has to remember.
final class SurfacePaint {
  SurfacePaint._(JsonReader r)
    : fill = _color(r, 'fill'),
      low = _color(r, 'low', orElse: 'fill'),
      lit = _color(r, 'lit', orElse: 'fill'),
      thick = _color(r, 'thick', orElse: 'fill'),
      text = _color(r, 'text'),
      soft = _color(r, 'soft'),
      accent = _color(r, 'accent'),
      edge = _color(r, 'edge') {
    _refuseStrays(r, names.toSet());
  }

  /// The colors in order.
  static const names = [
    'fill',
    'low',
    'lit',
    'thick',
    'text',
    'soft',
    'accent',
    'edge',
  ];

  /// The surface.
  final SrgbColor fill;

  /// Where the light falls off. The same as [fill] on a small surface.
  final SrgbColor low;

  /// The top edge that catches the light. The same as [fill] when flat.
  final SrgbColor lit;

  /// The side below a raised surface. The same as [fill] when flat.
  final SrgbColor thick;

  /// Main text.
  final SrgbColor text;

  /// Quieter text.
  final SrgbColor soft;

  /// Links, labels and numerals.
  final SrgbColor accent;

  /// Outlines of fields, switches and marks.
  final SrgbColor edge;

  /// The colors by name.
  Map<String, SrgbColor> get colors => {
    'fill': fill,
    'low': low,
    'lit': lit,
    'thick': thick,
    'text': text,
    'soft': soft,
    'accent': accent,
    'edge': edge,
  };
}

/// Anything you press. It stands on its surface and goes down under a thumb.
final class KeyPaint {
  KeyPaint._(JsonReader r)
    : fill = _color(r, 'fill'),
      text = _color(r, 'text'),
      lit = _color(r, 'lit'),
      thick = _color(r, 'thick') {
    _refuseStrays(r, names.toSet());
  }

  /// The colors in order.
  static const names = ['fill', 'text', 'lit', 'thick'];

  /// Top of the key.
  final SrgbColor fill;

  /// Words and icons on it.
  final SrgbColor text;

  /// The edge that catches the light.
  final SrgbColor lit;

  /// The side you can feel for.
  final SrgbColor thick;

  /// The colors by name.
  Map<String, SrgbColor> get colors => {
    'fill': fill,
    'text': text,
    'lit': lit,
    'thick': thick,
  };
}

/// A small sign with an icon and a word on it.
final class PlatePaint {
  PlatePaint._(JsonReader r)
    : fill = _color(r, 'fill'),
      text = _color(r, 'text') {
    _refuseStrays(r, names.toSet());
  }

  /// The colors in order.
  static const names = ['fill', 'text'];

  /// The sign.
  final SrgbColor fill;

  /// What is on it.
  final SrgbColor text;

  /// The colors by name.
  Map<String, SrgbColor> get colors => {'fill': fill, 'text': text};
}

/// A two-color keyboard focus indicator that stays readable on any paint.
final class FocusPaint {
  FocusPaint._(JsonReader r)
    : ring = _color(r, 'ring'),
      halo = _color(r, 'halo') {
    _refuseStrays(r, names.toSet());
  }

  /// The colors in order.
  static const names = ['ring', 'halo'];

  /// The primary focus outline.
  final SrgbColor ring;

  /// The contrasting halo beside the outline.
  final SrgbColor halo;

  /// The colors by name.
  Map<String, SrgbColor> get colors => {'ring': ring, 'halo': halo};
}

/// The colors of one zone.
final class ZonePaint {
  ZonePaint._(JsonReader r)
    : field = SurfacePaint._(r.object('field')),
      slab = SurfacePaint._(r.object('slab')),
      well = SurfacePaint._(r.object('well')),
      block = SurfacePaint._(r.object('block')),
      key = KeyPaint._(r.object('key')),
      quiet = KeyPaint._(r.object('quiet')),
      sign = KeyPaint._(r.object('sign')) {
    _refuseStrays(r, {
      for (final role in SurfaceRole.values) role.wire,
      ...keyNames,
    });
  }

  /// The three kinds of key.
  static const keyNames = ['key', 'quiet', 'sign'];

  /// The painted wall.
  final SurfacePaint field;

  /// A raised card.
  final SurfacePaint slab;

  /// A place cut into a card.
  final SurfacePaint well;

  /// A plate in the opposite tone.
  final SurfacePaint block;

  /// The main thing to press. Not for use on [block].
  final KeyPaint key;

  /// Any other thing to press.
  final KeyPaint quiet;

  /// The main thing to press on [block], and the lit tab in the dock.
  final KeyPaint sign;

  /// The surface for [role].
  SurfacePaint operator [](SurfaceRole role) => switch (role) {
    SurfaceRole.field => field,
    SurfaceRole.slab => slab,
    SurfaceRole.well => well,
    SurfaceRole.block => block,
  };

  /// The keys by name.
  Map<String, KeyPaint> get keys => {'key': key, 'quiet': quiet, 'sign': sign};

  /// Whether the wall is dark, so that a clock drawn over it has to be light.
  bool get isDark =>
      field.fill.relativeLuminance < field.text.relativeLuminance;
}

/// What the Pocket Stone is made of. Cold steps lie low, warm steps stand up.
final class StonePaint {
  StonePaint._(JsonReader r)
    : coldRim = _color(r, 'cold_rim'),
      coldCore = _color(r, 'cold_core'),
      coldWall = _color(r, 'cold_wall'),
      warmRim = _color(r, 'warm_rim'),
      warmCore = _color(r, 'warm_core'),
      warmWall = _color(r, 'warm_wall'),
      warmShade = _color(r, 'warm_shade'),
      shadow = _color(r, 'shadow'),
      light = _color(r, 'light') {
    _refuseStrays(r, names.toSet());
  }

  /// The colors in order.
  static const names = [
    'cold_rim',
    'cold_core',
    'cold_wall',
    'warm_rim',
    'warm_core',
    'warm_wall',
    'warm_shade',
    'shadow',
    'light',
  ];

  /// Outermost step, cold.
  final SrgbColor coldRim;

  /// Innermost step, cold.
  final SrgbColor coldCore;

  /// Side of a cold step.
  final SrgbColor coldWall;

  /// Outermost step, warm.
  final SrgbColor warmRim;

  /// Innermost step, warm.
  final SrgbColor warmCore;

  /// Side of a warm step.
  final SrgbColor warmWall;

  /// Shadow a warm step throws.
  final SrgbColor warmShade;

  /// Every other shadow.
  final SrgbColor shadow;

  /// The one lamp, from the upper left.
  final SrgbColor light;

  /// The colors by name, in the order of [names].
  Map<String, SrgbColor> get colors => {
    'coldRim': coldRim,
    'coldCore': coldCore,
    'coldWall': coldWall,
    'warmRim': warmRim,
    'warmCore': warmCore,
    'warmWall': warmWall,
    'warmShade': warmShade,
    'shadow': shadow,
    'light': light,
  };
}

SrgbColor _color(JsonReader r, String key, {String? orElse}) {
  final from = orElse != null && !r.keys.contains(key) ? orElse : key;
  try {
    return SrgbColor.parse(r.string(from, maxLength: 9));
  } on FormatException {
    throw r.error(from, 'expected #RRGGBB');
  }
}

void _refuseStrays(JsonReader r, Set<String> known) {
  for (final key in r.keys) {
    if (!known.contains(key)) throw r.error(key, 'is not a color role');
  }
}

/// One complete set of colors.
final class SteadyishPalette {
  SteadyishPalette._(this.id, JsonReader r)
    : mood = r.string('mood', maxLength: 200),
      zones = {
        for (final zone in PaintZone.values)
          zone: ZonePaint._(r.object('zones').object(zone.wire)),
      },
      dock = SurfacePaint._(r.object('dock')),
      help = PlatePaint._(r.object('help')),
      focus = FocusPaint._(r.object('focus')),
      status = {
        for (final status in LiveStatus.values)
          status: PlatePaint._(r.object('status').object(status.wire)),
      },
      stone = StonePaint._(r.object('stone')) {
    _refuseStrays(r, const {
      'mood',
      'zones',
      'dock',
      'help',
      'focus',
      'status',
      'stone',
    });
    _refuseStrays(r.object('zones'), {
      for (final zone in PaintZone.values) zone.wire,
    });
    _refuseStrays(r.object('status'), {
      for (final status in LiveStatus.values) status.wire,
    });
  }

  /// Which palette this is.
  final PaletteId id;

  /// One line about where it comes from.
  final String mood;

  /// The four painted parts of the app.
  final Map<PaintZone, ZonePaint> zones;

  /// What floats over a page: the dock with the three tabs, and the row of
  /// 988, Comfort and About.
  final SurfacePaint dock;

  /// The 988 pill. It looks the same everywhere.
  final PlatePaint help;

  /// The two-color keyboard focus indicator.
  final FocusPaint focus;

  /// The four status signs.
  final Map<LiveStatus, PlatePaint> status;

  /// The Pocket Stone.
  final StonePaint stone;

  /// Every color by its path, as in `lifelines.slab.text`. The generated code
  /// of the apps uses the same names.
  Map<String, SrgbColor> get colors => {
    for (final MapEntry(key: zone, value: paint) in zones.entries) ...{
      for (final role in SurfaceRole.values)
        for (final MapEntry(:key, :value) in paint[role].colors.entries)
          '${zone.name}.${role.name}.$key': value,
      for (final MapEntry(key: name, value: button) in paint.keys.entries)
        for (final MapEntry(:key, :value) in button.colors.entries)
          '${zone.name}.$name.$key': value,
    },
    for (final MapEntry(:key, :value) in dock.colors.entries)
      'dock.$key': value,
    for (final MapEntry(:key, :value) in help.colors.entries)
      'help.$key': value,
    for (final MapEntry(:key, :value) in focus.colors.entries)
      'focus.$key': value,
    for (final MapEntry(key: sign, value: plate) in status.entries)
      for (final MapEntry(:key, :value) in plate.colors.entries)
        'status.${sign.name}.$key': value,
    for (final MapEntry(:key, :value) in stone.colors.entries)
      'stone.$key': value,
  };

  /// Pairs that must be readable, with the lowest ratio each may have.
  ///
  /// Codegen writes the same list into the shared test vectors, so Swift
  /// checks the colors it really compiled.
  Iterable<ContrastPair> get contrastPairs sync* {
    final strict = id.isHighContrast;

    Iterable<ContrastPair> inkOn(String at, String ground) sync* {
      yield ContrastPair('$at.text', ground, 7);
      yield ContrastPair('$at.soft', ground, strict ? 7 : 6);
      yield ContrastPair('$at.accent', ground, strict ? 7 : 4.5);
      yield ContrastPair('$at.edge', ground, strict ? 4.5 : 3);
    }

    Iterable<ContrastPair> ink(String at, SurfacePaint surface) sync* {
      yield* inkOn(at, '$at.fill');
      if (surface.low != surface.fill) yield* inkOn(at, '$at.low');
    }

    // A key has to be found before it can be read. Its top, its lit edge or
    // its side has to stand out from every surface it is used on.
    Iterable<ContrastPair> button(
      String at,
      KeyPaint key,
      Map<String, SrgbColor> grounds,
    ) sync* {
      yield ContrastPair('$at.text', '$at.fill', 7);
      for (final MapEntry(key: ground, value: color) in grounds.entries) {
        final clearest = ['fill', 'lit', 'thick'].reduce(
          (a, b) =>
              key.colors[a]!.contrastWith(color) >=
                  key.colors[b]!.contrastWith(color)
              ? a
              : b,
        );
        yield ContrastPair('$at.$clearest', ground, 3);
      }
    }

    for (final MapEntry(key: zone, value: paint) in zones.entries) {
      final at = zone.name;
      for (final role in SurfaceRole.values) {
        yield* ink('$at.${role.name}', paint[role]);
      }
      // The slot for what stays undone has stripes of slab and well.
      yield* inkOn('$at.slab', '$at.well.fill');
      // A bay cut into a block is as dark as the side of the block.
      yield* inkOn('$at.block', '$at.block.thick');
      final open = {
        '$at.field.fill': paint.field.fill,
        '$at.field.low': paint.field.low,
        '$at.slab.fill': paint.slab.fill,
        '$at.well.fill': paint.well.fill,
      };
      final onBlock = {'$at.block.fill': paint.block.fill};
      yield* button('$at.key', paint.key, open);
      yield* button('$at.quiet', paint.quiet, {...open, ...onBlock});
      yield* button('$at.sign', paint.sign, onBlock);
      // The lit tab lies flat in the dock, so its paint has to do it alone.
      yield ContrastPair('$at.sign.fill', 'dock.fill', 3);
    }
    yield* ink('dock', dock);
    yield ContrastPair('dock.text', 'dock.lit', strict ? 7 : 4.5);
    // Whoever looks for 988 finds it before anything else.
    yield const ContrastPair('help.text', 'help.fill', 7);
    yield const ContrastPair('help.fill', 'dock.fill', 7);
    // Two contrasting focus rings stay visible over every painted surface.
    yield const ContrastPair('focus.ring', 'focus.halo', 7);
    for (final sign in status.keys) {
      final at = 'status.${sign.name}';
      yield ContrastPair('$at.text', '$at.fill', 7);
      for (final zone in const [PaintZone.house, PaintZone.lifelines]) {
        yield ContrastPair('$at.fill', '${zone.name}.slab.fill', 3);
      }
    }
    // A breath is a change from cold to warm that anyone can see.
    yield const ContrastPair('stone.warmCore', 'stone.coldCore', 3);
    yield const ContrastPair('stone.light', 'resets.field.fill', 3);
  }

  /// Everything wrong with this palette, or an empty list.
  List<String> problems() {
    final colors = this.colors;
    return [
      for (final MapEntry(key: at, value: color) in colors.entries) ...[
        if (color.hex == '#FFFFFF') '${id.wire}: $at is pure white',
        if (color.hex == '#000000') '${id.wire}: $at is pure black',
        if (color.isHospitalBlue) '${id.wire}: $at is hospital blue',
      ],
      for (final pair in contrastPairs)
        if (colors[pair.foreground]!.contrastWith(colors[pair.background]!)
            case final ratio when ratio < pair.minimum)
          '${id.wire}: ${pair.foreground} on ${pair.background} is '
              '${ratio.toStringAsFixed(2)}, needs ${pair.minimum}',
    ];
  }
}

/// Two colors that meet on screen and the contrast they need.
final class ContrastPair {
  /// Creates a pair.
  const ContrastPair(this.foreground, this.background, this.minimum);

  /// Text, icon or edge, by its path.
  final String foreground;

  /// What it sits on, by its path.
  final String background;

  /// Lowest allowed ratio.
  final double minimum;
}

/// One typeface and how far its axes reach.
final class TypeFace {
  /// Creates a typeface token.
  const TypeFace({
    required this.family,
    required this.postscriptName,
    required this.minWeight,
    required this.maxWeight,
    required this.minLetterWidth,
    required this.maxLetterWidth,
  });

  factory TypeFace._read(JsonReader r) {
    final weights = r.integers('weights', min: 100, max: 900);
    final widths = r.integers('letter_widths', min: 50, max: 200);
    if (weights.length != 2) throw r.error('weights', 'expected two numbers');
    if (widths.length != 2) {
      throw r.error('letter_widths', 'expected two numbers');
    }
    return TypeFace(
      family: r.string('family', maxLength: 60),
      postscriptName: r.string('postscript_name', maxLength: 60),
      minWeight: weights.first,
      maxWeight: weights.last,
      minLetterWidth: widths.first,
      maxLetterWidth: widths.last,
    );
  }

  /// Family name.
  final String family;

  /// Name of its files, without the ending.
  String get fileStem => family.replaceAll(' ', '');

  /// Name iOS loads it by.
  final String postscriptName;

  /// Lightest weight in the file.
  final int minWeight;

  /// Heaviest weight in the file.
  final int maxWeight;

  /// Narrowest letters, in percent.
  final int minLetterWidth;

  /// Widest letters, in percent.
  final int maxLetterWidth;
}

/// One way to set text.
final class TypeStyle {
  /// Creates a style.
  const TypeStyle({
    required this.name,
    required this.face,
    required this.sizePt,
    required this.weight,
    required this.letterWidth,
    required this.lineHeightPercent,
    required this.stopsAtPt,
  });

  factory TypeStyle._read(JsonReader styles, String name) {
    final r = styles.object(name);
    return TypeStyle(
      name: name,
      face: r.string('face', maxLength: 10),
      sizePt: r.integer('size_pt', min: 12, max: 60),
      weight: r.integer('weight', min: 100, max: 900),
      letterWidth: r.integer('letter_width', min: 50, max: 200),
      lineHeightPercent: r.integer('line_height_percent', min: 100, max: 200),
      stopsAtPt: r.keys.contains('stops_at_pt')
          ? r.integer('stops_at_pt', min: 12, max: 100)
          : null,
    );
  }

  /// Name in the tokens file.
  final String name;

  /// `display`, `body` or `mono`.
  final String face;

  /// Size at the standard text size.
  final int sizePt;

  /// Weight.
  final int weight;

  /// Letter width in percent, before anything has to be fitted.
  final int letterWidth;

  /// Line height as a share of the size.
  final int lineHeightPercent;

  /// Size where it stops growing, or null when it follows the reader all the
  /// way.
  final int? stopsAtPt;
}

/// Typefaces and styles.
final class TypeTokens {
  TypeTokens._(JsonReader r)
    : faces = {
        for (final role in const ['display', 'body', 'mono'])
          role: TypeFace._read(r.object('faces').object(role)),
      },
      styles = {
        for (final name in r.object('styles').keys)
          name: TypeStyle._read(r.object('styles'), name),
      } {
    for (final style in styles.values) {
      if (!faces.containsKey(style.face)) {
        throw r.error('styles.${style.name}', 'names an unknown face');
      }
    }
  }

  /// The three typefaces by role.
  final Map<String, TypeFace> faces;

  /// The styles by name.
  final Map<String, TypeStyle> styles;

  /// Everything a style asks for that its typeface or the reader cannot give.
  Iterable<String> problems() sync* {
    for (final style in styles.values) {
      final face = faces[style.face]!;
      final at = 'type.styles.${style.name}';
      if (style.weight < face.minWeight || style.weight > face.maxWeight) {
        yield '$at: ${face.family} has no weight ${style.weight}';
      }
      if (style.letterWidth < face.minLetterWidth ||
          style.letterWidth > face.maxLetterWidth) {
        yield '$at: ${face.family} has no letter width ${style.letterWidth}';
      }
      final stop = style.stopsAtPt;
      if (style.face == 'display') {
        if (stop == null || stop > LayoutRules.headlineCapPt) {
          yield '$at must stop growing at ${LayoutRules.headlineCapPt} or below';
        }
      } else if (stop != null) {
        yield '$at must grow with the reader all the way';
      }
    }
  }
}

/// Sizes that touch depends on.
final class SizeTokens {
  /// Creates size tokens.
  const SizeTokens(this.values);

  /// All sizes in points, by key.
  final Map<String, int> values;

  /// Height of a tab in the dock.
  int get dockTab => values['dock_tab_pt']!;

  /// Width of the 988 pill.
  int get helpPill => values['help_pill_pt']!;

  /// Smallest main button.
  int get primaryControl => values['primary_control_pt']!;

  /// Smallest secondary button.
  int get utility => values['utility_pt']!;

  /// Smallest gap between controls.
  int get minGap => values['min_gap_pt']!;
}

/// Shape of the silent haptics, relative to a pattern's own peak.
final class HapticEnvelope {
  /// Creates an envelope.
  const HapticEnvelope({
    required this.exhalePercent,
    required this.inhaleStartMilli,
    required this.topUpStartMilli,
    required this.middleMilli,
    required this.exhaleEndMilli,
    required this.sharpnessMilli,
    required this.tapPercent,
    required this.tapSharpnessMilli,
  });

  factory HapticEnvelope._read(JsonReader r) {
    int milli(String key) => r.integer(key, min: 0, max: 1000);
    return HapticEnvelope(
      exhalePercent: r.integer('exhale_percent', min: 1, max: 100),
      inhaleStartMilli: milli('inhale_start_milli'),
      topUpStartMilli: milli('top_up_start_milli'),
      middleMilli: milli('middle_milli'),
      exhaleEndMilli: milli('exhale_end_milli'),
      sharpnessMilli: milli('sharpness_milli'),
      tapPercent: r.integer('tap_percent', min: 0, max: 100),
      tapSharpnessMilli: milli('tap_sharpness_milli'),
    );
  }

  /// Exhale peak as a share of the inhale peak.
  final int exhalePercent;

  /// Level where an inhale starts.
  final int inhaleStartMilli;

  /// Level where a second, shorter inhale starts.
  final int topUpStartMilli;

  /// Level halfway through a rise or fall.
  final int middleMilli;

  /// Level where an exhale ends.
  final int exhaleEndMilli;

  /// Sharpness of the long swells. Low feels round.
  final int sharpnessMilli;

  /// Strength of the soft tap that marks a change, as a share of the peak.
  final int tapPercent;

  /// Sharpness of that tap.
  final int tapSharpnessMilli;
}

/// Everything in `config/design_tokens.json`.
final class DesignTokens {
  DesignTokens._({
    required this.concept,
    required this.palettes,
    required this.type,
    required this.space,
    required this.radius,
    required this.size,
    required this.motionMs,
    required this.haptics,
    required this.comfortScaleMilli,
    required this.web,
  });

  /// Reads the tokens file. Call [problems] to judge it.
  factory DesignTokens.fromJson(Object? json) {
    final root = JsonReader(json, r'$')..integer('version', min: 2, max: 2);
    final palettes = root.object('palettes');
    return DesignTokens._(
      concept: root.string('concept', maxLength: 400),
      palettes: {
        for (final id in PaletteId.values)
          id: SteadyishPalette._(id, palettes.object(id.wire)),
      },
      type: TypeTokens._(root.object('type')),
      space: _ints(root.object('space_pt')),
      radius: _ints(root.object('radius_pt')),
      size: SizeTokens(_ints(root.object('size'))),
      motionMs: _ints(root.object('motion_ms')),
      haptics: HapticEnvelope._read(root.object('haptics')),
      comfortScaleMilli: root.integers(
        'comfort_scale_milli',
        min: 500,
        max: 2000,
      ),
      web: _ints(root.object('web')),
    );
  }

  static Map<String, int> _ints(JsonReader r) => {
    for (final key in r.keys) key: r.integer(key, min: 0, max: 4000),
  };

  /// The idea behind the look, in two sentences.
  final String concept;

  /// All four palettes.
  final Map<PaletteId, SteadyishPalette> palettes;

  /// Typefaces and styles.
  final TypeTokens type;

  /// Spacing by name.
  final Map<String, int> space;

  /// Corner radii by name.
  final Map<String, int> radius;

  /// Control sizes.
  final SizeTokens size;

  /// Durations by name.
  final Map<String, int> motionMs;

  /// Haptic envelope.
  final HapticEnvelope haptics;

  /// Steps offered in the Comfort sheet.
  final List<int> comfortScaleMilli;

  /// Website-only numbers.
  final Map<String, int> web;

  /// Everything that breaks a design rule, or an empty list.
  List<String> problems() => [
    for (final palette in palettes.values) ...palette.problems(),
    ...type.problems(),
    for (final (key, minimum) in const [
      ('primary_control_pt', 52),
      ('dock_tab_pt', 56),
      ('help_pill_pt', 48),
      ('utility_pt', 48),
      ('min_gap_pt', 8),
    ])
      if ((size.values[key] ?? 0) < minimum)
        'size.$key is ${size.values[key]}, needs $minimum',
    if (motionMs['reduced'] != 0) 'motion_ms.reduced must be 0',
    if (haptics.exhalePercent != HapticTimeline.exhalePercent)
      'haptics.exhale_percent is ${haptics.exhalePercent}, '
          'the timeline uses ${HapticTimeline.exhalePercent}',
    if (comfortScaleMilli.first != 1000 ||
        comfortScaleMilli.last > LayoutRules.maxScaleMilli)
      'comfort_scale_milli must start at 1000',
  ];
}

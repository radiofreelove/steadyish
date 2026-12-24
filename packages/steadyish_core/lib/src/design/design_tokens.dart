import '../haptics/haptic_pattern.dart';
import '../json/json_reader.dart';
import 'color.dart';
import 'layout_rules.dart';

/// The four palettes.
enum PaletteId {
  /// Computation-pad green.
  daylight('daylight', 'Daylight', isDark: false, isHighContrast: false),

  /// Parking garage at night.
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

/// What a color is for. Every palette fills every role.
enum ColorRole {
  /// Page background.
  canvas('canvas'),

  /// Sheets of paper on the page.
  card('card'),

  /// Wells inside a card.
  inset('inset'),

  /// The dock.
  dock('dock'),

  /// Main text.
  textPrimary('text_primary'),

  /// Quieter text.
  textSecondary('text_secondary'),

  /// Edges of controls.
  controlBorder('control_border'),

  /// Rules inside a card. Decorative.
  hairline('hairline'),

  /// The printed grid. Decorative, and gone in high contrast.
  gridLine('grid_line'),

  /// Links and "The catch".
  accent('accent'),

  /// Second accent, for permission and done marks.
  accentSecondary('accent_secondary'),

  /// Main button.
  ctaFill('cta_fill'),

  /// Text on the main button.
  ctaText('cta_text'),

  /// Fluid in the level.
  vial('vial'),

  /// Edge of the fluid.
  vialEdge('vial_edge'),

  /// Marks and text on the fluid.
  vialMark('vial_mark'),

  /// The bubble.
  bubble('bubble'),

  /// Open.
  statusOpen('status_open'),

  /// Waitlist or seasonal.
  statusWaitlist('status_waitlist'),

  /// Paused.
  statusPaused('status_paused'),

  /// Check the site.
  statusVerify('status_verify'),

  /// Crisis button.
  crisisFill('crisis_fill'),

  /// Text on the crisis button.
  crisisText('crisis_text'),

  /// Lit side of the stone.
  stoneHigh('stone_high'),

  /// Shaded side of the stone.
  stoneLow('stone_low');

  const ColorRole(this.wire);

  /// Key in the tokens file.
  final String wire;

  /// The backgrounds that text and controls sit on.
  static const surfaces = [canvas, card, inset, dock];
}

/// One complete set of colors.
final class SteadyishPalette {
  SteadyishPalette._(this.id, this.mood, this._colors);

  factory SteadyishPalette._read(JsonReader palettes, PaletteId id) {
    final r = palettes.object(id.wire);
    final known = {'mood', for (final role in ColorRole.values) role.wire};
    for (final key in r.keys) {
      if (!known.contains(key)) throw r.error(key, 'is not a color role');
    }
    return SteadyishPalette._(id, r.string('mood', maxLength: 200), {
      for (final role in ColorRole.values) role: _color(r, role.wire),
    });
  }

  static SrgbColor _color(JsonReader r, String key) {
    try {
      return SrgbColor.parse(r.string(key, maxLength: 7));
    } on FormatException {
      throw r.error(key, 'expected #RRGGBB');
    }
  }

  /// Which palette this is.
  final PaletteId id;

  /// One line about where it comes from.
  final String mood;

  final Map<ColorRole, SrgbColor> _colors;

  /// The color for [role].
  SrgbColor operator [](ColorRole role) => _colors[role]!;

  /// Pairs that must be readable, with the lowest ratio each may have.
  ///
  /// Codegen writes the same list into the shared test vectors, so Swift
  /// checks the colors it really compiled.
  Iterable<ContrastPair> get contrastPairs sync* {
    final strict = id.isHighContrast;
    for (final surface in ColorRole.surfaces) {
      yield ContrastPair(ColorRole.textPrimary, surface, 7);
      yield ContrastPair(ColorRole.textSecondary, surface, strict ? 7 : 6);
      yield ContrastPair(ColorRole.controlBorder, surface, 3);
      for (final role in const [
        ColorRole.accent,
        ColorRole.accentSecondary,
        ColorRole.statusOpen,
        ColorRole.statusWaitlist,
        ColorRole.statusPaused,
        ColorRole.statusVerify,
      ]) {
        yield ContrastPair(role, surface, strict ? 7 : 4.5);
      }
      yield ContrastPair(ColorRole.vialEdge, surface, 3);
      yield ContrastPair(ColorRole.ctaFill, surface, 3);
      yield ContrastPair(ColorRole.crisisFill, surface, 3);
    }
    yield const ContrastPair(ColorRole.ctaText, ColorRole.ctaFill, 7);
    yield const ContrastPair(ColorRole.crisisText, ColorRole.crisisFill, 7);
    yield const ContrastPair(ColorRole.vialMark, ColorRole.vial, 7);
  }

  /// Everything wrong with this palette, or an empty list.
  List<String> problems() => [
    for (final role in ColorRole.values)
      if (this[role].hex == '#FFFFFF' || this[role].hex == '#000000')
        '${id.wire}: ${role.wire} is ${this[role].hex == '#FFFFFF' ? 'pure white' : 'pure black'}',
    for (final surface in ColorRole.surfaces)
      if (this[surface].isHospitalBlue)
        '${id.wire}: ${surface.wire} is hospital blue',
    for (final pair in contrastPairs)
      if (this[pair.foreground].contrastWith(this[pair.background]) <
          pair.minimum)
        '${id.wire}: ${pair.foreground.wire} on ${pair.background.wire} is '
            '${this[pair.foreground].contrastWith(this[pair.background]).toStringAsFixed(2)}, '
            'needs ${pair.minimum}',
  ];
}

/// Two roles that meet on screen and the contrast they need.
final class ContrastPair {
  /// Creates a pair.
  const ContrastPair(this.foreground, this.background, this.minimum);

  /// Text, icon or edge.
  final ColorRole foreground;

  /// What it sits on.
  final ColorRole background;

  /// Lowest allowed ratio.
  final double minimum;
}

/// One typeface and how it is set.
final class TypeFace {
  /// Creates a typeface token.
  const TypeFace({
    required this.family,
    required this.postscriptName,
    required this.weight,
    required this.strongWeight,
    required this.lineHeightPercent,
    required this.trackingMilliEm,
  });

  factory TypeFace._read(JsonReader r) {
    final weight = r.integer('weight', min: 400, max: 800);
    return TypeFace(
      family: r.string('family', maxLength: 60),
      postscriptName: r.string('postscript_name', maxLength: 60),
      weight: weight,
      strongWeight: r.keys.contains('strong_weight')
          ? r.integer('strong_weight', min: weight, max: 800)
          : weight,
      lineHeightPercent: r.integer('line_height_percent', min: 100, max: 200),
      trackingMilliEm: r.integer('tracking_milli_em', min: -50, max: 50),
    );
  }

  /// Family name.
  final String family;

  /// Name iOS loads it by.
  final String postscriptName;

  /// Normal weight.
  final int weight;

  /// Weight for emphasis.
  final int strongWeight;

  /// Line height as a share of the size.
  final int lineHeightPercent;

  /// Letter spacing in thousandths of the size.
  final int trackingMilliEm;
}

/// Typefaces and sizes.
final class TypeTokens {
  /// Creates type tokens.
  const TypeTokens({
    required this.display,
    required this.body,
    required this.mono,
    required this.sizes,
  });

  /// Headlines.
  final TypeFace display;

  /// Everything people read.
  final TypeFace body;

  /// Statuses, durations and minutes.
  final TypeFace mono;

  /// Sizes in points by role.
  final Map<String, int> sizes;
}

/// Sizes that touch depends on.
final class SizeTokens {
  /// Creates size tokens.
  const SizeTokens(this.values);

  /// All sizes in points, by key.
  final Map<String, int> values;

  /// Smallest dock tab.
  int get dockTab => values['dock_tab_pt']!;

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
    final root = JsonReader(json, r'$')..integer('version', min: 1, max: 1);
    final palettes = root.object('palettes');
    final type = root.object('type');
    return DesignTokens._(
      concept: root.string('concept', maxLength: 400),
      palettes: {
        for (final id in PaletteId.values)
          id: SteadyishPalette._read(palettes, id),
      },
      type: TypeTokens(
        display: TypeFace._read(type.object('display')),
        body: TypeFace._read(type.object('body')),
        mono: TypeFace._read(type.object('mono')),
        sizes: _ints(type.object('size_pt')),
      ),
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

  /// Typefaces and sizes.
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
    for (final (key, minimum) in const [
      ('primary_control_pt', 52),
      ('dock_tab_pt', 56),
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
    if ((type.sizes['screen_title'] ?? 0) > LayoutRules.headlineCapPt)
      'screen_title starts above the headline cap',
  ];
}

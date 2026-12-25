import 'dart:math' as math;

/// An opaque sRGB color, with the WCAG 2.2 contrast math.
final class SrgbColor {
  const SrgbColor._(this.hex, this.red, this.green, this.blue);

  /// Reads `#RRGGBB`. Nothing shorter, longer or translucent is accepted.
  factory SrgbColor.parse(String hex) {
    if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) {
      throw FormatException('Expected a color as #RRGGBB', hex);
    }
    int channel(int at) => int.parse(hex.substring(at, at + 2), radix: 16);
    return SrgbColor._(hex.toUpperCase(), channel(1), channel(3), channel(5));
  }

  factory SrgbColor._of(int red, int green, int blue) {
    String pair(int c) => c.toRadixString(16).padLeft(2, '0').toUpperCase();
    return SrgbColor._(
      '#${pair(red)}${pair(green)}${pair(blue)}',
      red,
      green,
      blue,
    );
  }

  /// The gray that is as bright as [luminance], from 0 to 1.
  factory SrgbColor.gray(double luminance) {
    final y = luminance.clamp(0.0, 1.0);
    final c = y <= 0.0031308 ? y * 12.92 : 1.055 * math.pow(y, 1 / 2.4) - 0.055;
    final channel = (c * 255).round();
    return SrgbColor._of(channel, channel, channel);
  }

  /// Upper-case `#RRGGBB`.
  final String hex;

  /// Red, 0 to 255.
  final int red;

  /// Green, 0 to 255.
  final int green;

  /// Blue, 0 to 255.
  final int blue;

  static double _linear(int channel) {
    final c = channel / 255;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  /// Relative luminance as WCAG 2.2 defines it.
  double get relativeLuminance =>
      0.2126 * _linear(red) + 0.7152 * _linear(green) + 0.0722 * _linear(blue);

  /// Contrast ratio with [other], from 1 to 21.
  double contrastWith(SrgbColor other) {
    final a = relativeLuminance;
    final b = other.relativeLuminance;
    return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
  }

  /// A mix with [other], channel by channel. A [share] of 0 changes nothing
  /// and 1 gives [other].
  SrgbColor mixedWith(SrgbColor other, double share) {
    int mix(int a, int b) => (a + (b - a) * share).round();
    return SrgbColor._of(
      mix(red, other.red),
      mix(green, other.green),
      mix(blue, other.blue),
    );
  }

  /// How far blue may rise above the stronger of red and green.
  static const blueCeiling = 0.08;

  /// True for the cold blue of a hospital pamphlet.
  bool get isHospitalBlue =>
      blue / 255 > math.max(red, green) / 255 + blueCeiling + 1e-9;

  /// `0xFFRRGGBB` as an integer, the form Flutter wants.
  int get argb => 0xFF000000 | red << 16 | green << 8 | blue;

  @override
  bool operator ==(Object other) => other is SrgbColor && other.argb == argb;

  @override
  int get hashCode => argb;

  @override
  String toString() => hex;
}

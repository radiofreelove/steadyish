import 'package:flutter/widgets.dart';

/// Small drawings, on a grid of 24.
enum Glyph {
  /// A check mark.
  check,

  /// A clock.
  clock,

  /// Two bars.
  pause,

  /// A magnifying glass.
  search,

  /// An empty bookmark.
  bookmark,

  /// A filled bookmark.
  bookmarkFilled,

  /// An empty pin.
  pin,

  /// A filled pin.
  pinFilled,

  /// Points down.
  chevronDown,

  /// Points back.
  chevronBack,

  /// Points up and down.
  chevronUpDown,
}

/// Draws a [Glyph]. Screen readers skip it, because the words are beside it.
final class GlyphIcon extends StatelessWidget {
  /// Creates an icon.
  const GlyphIcon(
    this.glyph, {
    required this.size,
    required this.color,
    super.key,
  });

  /// Which drawing.
  final Glyph glyph;

  /// Width and height.
  final double size;

  /// Color.
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _Pen(glyph, color)),
  );
}

final class _Pen extends CustomPainter {
  const _Pen(this.glyph, this.color);

  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    void draw(List<(double, double)> points, {bool isClosed = false}) =>
        canvas.drawPath(
          Path()
            ..addPolygon([for (final (x, y) in points) Offset(x, y)], isClosed),
          line,
        );
    const bookmark = [
      Offset(6.5, 4),
      Offset(17.5, 4),
      Offset(17.5, 20),
      Offset(12, 15.5),
      Offset(6.5, 20),
    ];
    const pin = [
      Offset(8.5, 3.5),
      Offset(15.5, 3.5),
      Offset(14.5, 9.5),
      Offset(18, 13.5),
      Offset(6, 13.5),
      Offset(9.5, 9.5),
    ];
    void shape(List<Offset> points, {required bool isFilled}) {
      final path = Path()..addPolygon(points, true);
      if (isFilled) canvas.drawPath(path, fill);
      canvas.drawPath(path, line);
    }

    switch (glyph) {
      case Glyph.check:
        draw([(5, 13), (10, 18), (19, 7)]);
      case Glyph.clock:
        canvas.drawCircle(const Offset(12, 12), 9, line);
        draw([(12, 7), (12, 12), (15.5, 14)]);
      case Glyph.pause:
        draw([(8.5, 6), (8.5, 18)]);
        draw([(15.5, 6), (15.5, 18)]);
      case Glyph.search:
        canvas.drawCircle(const Offset(10.5, 10.5), 6.5, line);
        draw([(15.5, 15.5), (20, 20)]);
      case Glyph.bookmark || Glyph.bookmarkFilled:
        shape(bookmark, isFilled: glyph == Glyph.bookmarkFilled);
      case Glyph.pin || Glyph.pinFilled:
        shape(pin, isFilled: glyph == Glyph.pinFilled);
        draw([(12, 13.5), (12, 21)]);
      case Glyph.chevronDown:
        draw([(6, 9), (12, 15), (18, 9)]);
      case Glyph.chevronBack:
        draw([(15, 5), (8, 12), (15, 19)]);
      case Glyph.chevronUpDown:
        draw([(8, 9.5), (12, 5.5), (16, 9.5)]);
        draw([(8, 14.5), (12, 18.5), (16, 14.5)]);
    }
  }

  @override
  bool shouldRepaint(_Pen oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color;
}

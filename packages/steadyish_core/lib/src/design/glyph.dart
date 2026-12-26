import 'dart:math' as math;

import '../enums/wire_enums.dart';

/// One command of a drawing.
final class GlyphStep {
  /// Creates a step.
  const GlyphStep(this.command, this.points);

  /// `M` moves, `L` draws a line, `C` draws a curve and `Z` closes the shape.
  final String command;

  /// Where it goes. A curve has two control points and then its end.
  final List<(double, double)> points;
}

/// Small drawings on a grid of 24.
///
/// They are kept as path data, so the apps and the website draw the same lines.
/// None of them stands alone: there are words beside it, or a screen reader
/// says them.
enum Glyph {
  /// The Lifelines tab: a note with a folded corner.
  lifelines,

  /// The Resets tab: the stone from above.
  resets,

  /// The Shield tab.
  shield,

  /// Comfort settings: two sliders.
  comfort,

  /// About: a letter i in a circle.
  about,

  /// Done.
  check,

  /// Closes a page.
  close,

  /// Goes back.
  back,

  /// Opens a fold.
  down,

  /// Opens a menu.
  choose,

  /// Plays.
  play,

  /// Pauses.
  pause,

  /// Starts over.
  restart,

  /// Downloads.
  download,

  /// The device reads aloud.
  speaker,

  /// Not saved.
  bookmark,

  /// Saved.
  bookmarkFilled,

  /// Not kept on top.
  pin,

  /// Kept on top.
  pinFilled,

  /// A program takes people.
  statusOpen,

  /// A program has a waiting list or a season.
  statusWaitlist,

  /// A program is paused.
  statusPaused,

  /// Look at the program's own site.
  statusVerify,

  /// The short list for today.
  today,

  /// Texts to send.
  texts,

  /// The two of you.
  stillUs,

  /// Calls.
  phone,

  /// Searches programs.
  search,

  /// Shares a program or text.
  share;

  /// The mark that goes with [status].
  static Glyph of(LiveStatus status) => switch (status) {
    LiveStatus.open => statusOpen,
    LiveStatus.waitlistOrSeasonal => statusWaitlist,
    LiveStatus.paused => statusPaused,
    LiveStatus.verifyOnSite => statusVerify,
  };

  /// Width of the line on the grid. Its ends and corners are round.
  static const stroke = 2.4;

  /// Whether the shape is filled as well.
  bool get isFilled =>
      this == play || this == bookmarkFilled || this == pinFilled;

  /// Path data with absolute numbers. Only `M`, `L`, `C` and `Z` occur, so a
  /// few lines of code can read it anywhere.
  String get path => switch (this) {
    lifelines =>
      'M5 4.5L19 4.5L19 15.5L15 19.5L5 19.5ZM8.5 9L15.5 9M8.5 13L12.5 13',
    resets =>
      '${_box(3, 3, 18, 18, 7)}${_box(7.5, 7.5, 9, 9, 4)}M11.8 12L12.2 12',
    shield =>
      'M12 3L20 5.5L20 11.5C20 16.5 16.5 19.5 12 21C7.5 19.5 4 16.5 4 11.5'
          'L4 5.5ZM8.5 12L11 14.5L15.5 9.5',
    comfort =>
      'M4 7L13 7M19 7L20 7M4 17L5 17M11 17L20 17'
          '${_circle(16, 7, 2.6)}${_circle(8, 17, 2.6)}',
    about => '${_circle(12, 12, 9)}M12 11L12 16.5M12 7.4L12 7.6',
    check => 'M5 13L10 18L19 7',
    close => 'M6 6L18 18M18 6L6 18',
    back => 'M14.5 5L7.5 12L14.5 19',
    down => 'M6 9L12 15L18 9',
    choose => 'M8 9.5L12 5.5L16 9.5M8 14.5L12 18.5L16 14.5',
    play => 'M8 5.5L18.5 12L8 18.5Z',
    pause => 'M8 5.5L8 18.5M16 5.5L16 18.5',
    restart => '${_arc(12, 12.5, 7.8, -145, 160)}M5.2 3.6L5.2 8.2L9.8 8.2',
    download => 'M12 4L12 14.5M7.5 10.5L12 15L16.5 10.5M5 19.5L19 19.5',
    speaker =>
      'M4 9.5L4 14.5L7.5 14.5L12 18.5L12 5.5L7.5 9.5Z'
          'M15.5 9C17 10.5 17 13.5 15.5 15M18 6.5C21 9.5 21 14.5 18 17.5',
    bookmark || bookmarkFilled => 'M6.5 4L17.5 4L17.5 20L12 15.5L6.5 20Z',
    pin || pinFilled =>
      'M8.5 3.5L15.5 3.5L14.5 9.5L18 13.5L6 13.5L9.5 9.5ZM12 13.5L12 21',
    statusOpen => '${_circle(12, 12, 9)}M8 12.5L11 15.5L16.5 9.5',
    statusWaitlist => '${_circle(12, 12, 9)}M12 7L12 12L15.5 14',
    statusPaused => '${_circle(12, 12, 9)}M9.6 9L9.6 15M14.4 9L14.4 15',
    statusVerify =>
      '${_circle(12, 12, 9)}M9.4 9.8C9.4 6.4 14.8 6.6 14.8 9.6'
          'C14.8 11.6 12.1 11.6 12.1 13.6M12.1 16.9L12.1 17',
    today =>
      'M4.5 7L6.5 9L10 5.5M13.5 7.5L20 7.5'
          'M4.5 16L6.5 18L10 14.5M13.5 16.5L20 16.5',
    texts => 'M4 5L20 5L20 16L12 16L7.5 20L7.5 16L4 16Z',
    stillUs => '${_circle(8.6, 12, 5.6)}${_circle(15.4, 12, 5.6)}',
    phone =>
      'M6 4L9.5 4L11 8.5L8.8 10.2C9.8 12.4 11.6 14.2 13.8 15.2L15.5 13'
          'L20 14.5L20 18C20 19.1 19.1 20 18 20C10.8 19.6 4.4 13.2 4 6'
          'C4 4.9 4.9 4 6 4Z',
    search => '${_circle(10.5, 10.5, 6.5)}M15.2 15.2L20 20',
    share =>
      'M12 3.5L12 14.5M8 7.5L12 3.5L16 7.5M5.5 12.5L5.5 19.5L18.5 19.5'
          'L18.5 12.5',
  };

  /// [path], ready to draw.
  List<GlyphStep> get steps => [
    for (final match in RegExp('([MLCZ])([^MLCZ]*)').allMatches(path))
      GlyphStep(match[1]!, _points(match[2]!)),
  ];

  static List<(double, double)> _points(String numbers) {
    final all = [
      for (final number in numbers.split(' '))
        if (number.isNotEmpty) double.parse(number),
    ];
    return [for (var i = 0; i < all.length; i += 2) (all[i], all[i + 1])];
  }

  static String _number(double value) {
    final text = value.toStringAsFixed(2);
    return text.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static String _write(String command, List<(double, double)> points) =>
      command +
      [for (final (x, y) in points) '${_number(x)} ${_number(y)}'].join(' ');

  static String _circle(double x, double y, double radius) =>
      '${_arc(x, y, radius, 0, 360)}Z';

  /// Part of a circle, clockwise from the right, in curves of up to 90
  /// degrees.
  static String _arc(double x, double y, double radius, int from, int to) {
    final count = ((to - from) / 90).ceil();
    final turn = (to - from) / count * math.pi / 180;
    final reach = 4 / 3 * math.tan(turn / 4) * radius;
    (double, double) at(double angle, [double along = 0]) => (
      x + radius * math.cos(angle) - along * math.sin(angle),
      y + radius * math.sin(angle) + along * math.cos(angle),
    );
    var angle = from * math.pi / 180;
    final out = StringBuffer(_write('M', [at(angle)]));
    for (var i = 0; i < count; i++) {
      final next = angle + turn;
      out.write(_write('C', [at(angle, reach), at(next, -reach), at(next)]));
      angle = next;
    }
    return '$out';
  }

  /// A rectangle with round corners.
  static String _box(double x, double y, double w, double h, double r) {
    final k = r * 0.4477;
    final (right, bottom) = (x + w, y + h);
    return [
      _write('M', [(x + r, y)]),
      _write('L', [(right - r, y)]),
      _write('C', [(right - k, y), (right, y + k), (right, y + r)]),
      _write('L', [(right, bottom - r)]),
      _write('C', [
        (right, bottom - k),
        (right - k, bottom),
        (right - r, bottom),
      ]),
      _write('L', [(x + r, bottom)]),
      _write('C', [(x + k, bottom), (x, bottom - k), (x, bottom - r)]),
      _write('L', [(x, y + r)]),
      _write('C', [(x, y + k), (x + k, y), (x + r, y)]),
      'Z',
    ].join();
  }
}

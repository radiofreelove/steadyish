import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../markup.dart';

/// The name. Its second half hangs a little crooked.
final class Wordmark extends StatelessComponent {
  /// Creates the wordmark.
  const Wordmark();

  @override
  Component build(BuildContext context) => span([
    t('steady'),
    span([t('ish')], classes: 'ish'),
  ], classes: 'wordmark');
}

/// One of the small drawings that the apps use as well.
final class Mark extends StatelessComponent {
  /// Creates a mark.
  const Mark(this.glyph);

  /// What it shows. The words are beside it.
  final Glyph glyph;

  @override
  Component build(BuildContext context) => RawText(
    '<svg class="mark" aria-hidden="true" viewBox="0 0 24 24">'
    '<path d="${glyph.path}"/></svg>',
  );
}

/// A title painted from wall to wall.
///
/// The stylesheet has a class for each one, which sets how large it is and how
/// wide the letters of each part are.
final class PaintedTitle extends StatelessComponent {
  /// Creates a title. A line may break between two [parts].
  const PaintedTitle(this.parts, {required this.paint, this.level = 1});

  /// The title in the pieces that get their own letter width.
  final List<String> parts;

  /// End of the class name, as in `painted-guide`.
  final String paint;

  /// Heading level, one or two.
  final int level;

  @override
  Component build(BuildContext context) {
    final words = [
      for (final (i, part) in parts.indexed) ...[
        if (i > 0) t(' '),
        span([t(part)]),
      ],
    ];
    final classes = 'painted painted-$paint';
    return level == 1
        ? h1(words, classes: classes)
        : h2(words, classes: classes);
  }
}

/// A large number and its unit.
final class BigTime extends StatelessComponent {
  /// Any time in minutes.
  BigTime.minutes(this.number, {this.isOnPlate = false})
    : unit = UiText.minutesUnit,
      spoken = UiText.minutes.fill([number]);

  /// How long applying takes, on a dark plate.
  BigTime.toApply(this.number)
    : unit = UiText.minutesUnit,
      spoken = UiText.minutesToApply.fill([number]),
      isOnPlate = true;

  /// How long a reset takes.
  BigTime.seconds(this.number, {this.isOnPlate = false})
    : unit = UiText.secondsUnit,
      spoken = UiText.seconds.fill([number]);

  /// The number.
  final int number;

  /// `MIN` or `SEC`.
  final UiText unit;

  /// What a screen reader says.
  final String spoken;

  /// Whether it has a dark plate of its own.
  final bool isOnPlate;

  @override
  Component build(BuildContext context) => span([
    span(
      [t('$number')],
      classes: 'number digits-${'$number'.length}',
      attributes: const {'aria-hidden': 'true'},
    ),
    span(
      [t(unit.text)],
      classes: 'unit',
      attributes: const {'aria-hidden': 'true'},
    ),
    span([t(spoken)], classes: 'unseen'),
  ], classes: isOnPlate ? 'time plate' : 'time');
}

/// Where a program stands, as an icon and words.
final class StatusPlate extends StatelessComponent {
  /// Creates a plate for [status].
  const StatusPlate(this.status);

  /// The status.
  final LiveStatus status;

  @override
  Component build(BuildContext context) => span([
    Mark(Glyph.of(status)),
    t(status.label),
  ], classes: 'status status-${status.wire.replaceAll('_', '-')}');
}

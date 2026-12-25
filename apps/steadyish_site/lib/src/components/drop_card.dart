import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../markup.dart';

/// One card of the weekly news.
final class DropCard extends StatelessComponent {
  /// Shows [item].
  const DropCard(this.item);

  /// The card.
  final WeeklyDropItem item;

  @override
  Component build(BuildContext context) => article([
    p([
      t('${item.kind.label}, '),
      timeOf(DateTime.parse('${item.primarySource.publishedOn}T00:00:00Z')),
    ], classes: 'stamp'),
    h3([t(item.headline)]),
    p([t(item.whyThisHelpsAt40)]),
    for (final line in item.keyTakeaways) ...[
      p([t(line.label)], classes: 'catch-label'),
      p([t(line.text)]),
    ],
    p([t(UiText.skepticNote.text)], classes: 'catch-label'),
    p([t(item.skepticNote)]),
    p([
      a([t(item.primarySource.title)], href: item.primarySource.url),
      t(', ${item.primarySource.publisher}'),
    ]),
  ], classes: 'block');
}

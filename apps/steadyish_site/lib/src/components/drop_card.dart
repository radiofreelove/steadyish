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
  Component build(BuildContext context) => div([
    div([
      span([t(item.kind.label)]),
      span([
        t('From '),
        timeOf(DateTime.parse('${item.primarySource.publishedOn}T00:00:00Z')),
      ], classes: 'entry-minutes'),
    ], classes: 'entry-block'),
    div([
      h3([t(item.headline)]),
      p([t(item.whyThisHelpsAt40)]),
      ul([
        for (final line in item.keyTakeaways)
          li([
            strong([t('${line.label}: ')]),
            t(line.text),
          ]),
      ], classes: 'lines'),
      div([
        p([t(UiText.skepticNote.text)], classes: 'catch-label'),
        p([t(item.skepticNote)]),
      ], classes: 'catch'),
      p([
        a([t(item.primarySource.title)], href: item.primarySource.url),
        t(' ${item.primarySource.publisher}.'),
      ], classes: 'entry-link'),
    ], classes: 'entry-body'),
  ], classes: 'entry');
}

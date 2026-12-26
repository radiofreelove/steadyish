import 'package:jaspr/dom.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/dossier.dart';
import '../components/drop_card.dart';
import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

const _statusMeaning = {
  LiveStatus.open: 'Their own page says they are taking people.',
  LiveStatus.waitlistOrSeasonal:
      'It exists, but there is a line, or it opens at certain times of year.',
  LiveStatus.paused: 'Closed for now, or out of money for now.',
  LiveStatus.verifyOnSite:
      'We could not tell from the outside. Look before you plan around it.',
};

/// All programs, with a filter that needs no script.
SitePage fieldGuidePage(SiteInputs inputs) {
  final edition = inputs.edition;
  final groups = {
    for (final category in LifelineCategory.values)
      category: [
        for (final program in edition.lifelines)
          if (program.category == category) program,
      ],
  }..removeWhere((_, programs) => programs.isEmpty);
  var position = 0;
  return SitePage(
    route: '/field-guide',
    title: 'Field guide: help for the partner of someone with cancer',
    description:
        'Free programs for people looking after a partner with cancer: rent, '
        'copays, meals, flights, leave from work. Each with its catch.',
    type: 'CollectionPage',
    zone: PaintZone.lifelines,
    body: [
      div([
        const PaintedTitle(['Field guide'], paint: 'guide'),
        div([
          para(
            '${edition.lifelines.length} programs for the person doing the '
            'driving. Each entry gives you the honest catch and roughly how '
            'long applying takes. The minutes are our estimates.',
            classes: 'lead',
          ),
          section(
            [
              h2([t('What the labels mean')]),
              dl([
                for (final status in LiveStatus.values) ...[
                  dt([StatusPlate(status)]),
                  dd([t(_statusMeaning[status]!)]),
                ],
              ]),
            ],
            id: 'statuses',
            classes: 'statuses',
          ),
        ], classes: 'guide-top'),
        if (edition.weeklyDrop.isNotEmpty)
          section([
            h2([t(UiText.weeklyDrop.text)]),
            div([
              for (final item in edition.weeklyDrop) DropCard(item),
            ], classes: 'drop-cards'),
            para(AppCopy.verificationFooter, classes: 'stamp'),
          ], classes: 'drop'),
        // Dynamic live-region count announcements (WCAG 2.2 SC 4.1.3 / ARIA22)
        // cannot fire without JavaScript, so each radio label includes its
        // item count and the group links to an explicit instruction note.
        choiceGroup(
          label: [t('Show')],
          hideLegend: false,
          noteId: 'filter-note',
          note:
              'Choosing a category filters the program list below. Each label '
              'shows the number of programs.',
          classes: 'choices filter',
          children: [
            for (final (id, words) in [
              (
                'all',
                '${UiText.allCategories.text} (${edition.lifelines.length})',
              ),
              for (final MapEntry(key: category, value: programs)
                  in groups.entries)
                (_slug(category), '${category.label} (${programs.length})'),
            ])
              ...choice(
                'show',
                'show-$id',
                words: [t(words)],
                isChosen: id == 'all',
              ),
          ],
        ),
        section(
          [
            property('numberOfItems', '${edition.lifelines.length}'),
            for (final MapEntry(key: category, value: programs)
                in groups.entries)
              section(
                [
                  h2([t(category.label)], id: 'group-${_slug(category)}'),
                  for (final program in programs)
                    Dossier(program, position: ++position),
                ],
                classes: 'group group-${_slug(category)}',
                attributes: {'aria-labelledby': 'group-${_slug(category)}'},
              ),
          ],
          attributes: {
            ...scope('ItemList', property: 'mainEntity'),
            'aria-label': 'Programs by category',
          },
        ),
        para(
          'Know one that belongs here, or one that has closed? Write to '
          '[${inputs.site.editorialContact}]'
          '(mailto:${inputs.site.editorialContact}).',
          classes: 'onward',
        ),
      ], classes: 'wall guide'),
    ],
  );
}

String _slug(LifelineCategory category) => category.wire.replaceAll('_', '-');

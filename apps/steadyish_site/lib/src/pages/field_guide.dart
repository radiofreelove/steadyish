import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/drop_card.dart';
import '../components/entry.dart';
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
    classes: 'page guide',
    body: [
      h1([t('Field guide')]),
      para(
        '${edition.lifelines.length} programs for the person doing the '
        'driving. Each entry gives you the honest catch and roughly how long '
        'applying takes. The minutes are our estimates.',
        classes: 'lead',
      ),
      if (edition.weeklyDrop.isNotEmpty)
        section([
          h2([t(UiText.weeklyDrop.text)]),
          for (final item in edition.weeklyDrop) DropCard(item),
          para(AppCopy.verificationFooter, classes: 'dated'),
        ], classes: 'drop'),
      section(
        [
          h2([t('What the labels mean')]),
          dl([
            for (final status in LiveStatus.values) ...[
              dt([StatusPill(status)]),
              dd([t(_statusMeaning[status]!)]),
            ],
          ]),
        ],
        id: 'statuses',
        classes: 'statuses',
      ),
      fieldset([
        legend([t('Show')]),
        for (final (id, words) in [
          ('all', UiText.allCategories.text),
          for (final category in groups.keys) (_slug(category), category.label),
        ]) ...[
          Component.element(
            tag: 'input',
            id: 'show-$id',
            classes: 'unseen',
            attributes: {
              'type': 'radio',
              'name': 'show',
              if (id == 'all') 'checked': '',
            },
          ),
          label([t(words)], htmlFor: 'show-$id'),
        ],
      ], classes: 'filter'),
      div([
        property('numberOfItems', '${edition.lifelines.length}'),
        for (final MapEntry(key: category, value: programs) in groups.entries)
          section([
            h2([t(category.label)]),
            for (final program in programs)
              ProgramEntry(program, position: ++position),
          ], classes: 'group group-${_slug(category)}'),
      ], attributes: scope('ItemList', property: 'mainEntity')),
      para(
        'Know one that belongs here, or one that has closed? Write to '
        '[${inputs.site.editorialContact}]'
        '(mailto:${inputs.site.editorialContact}).',
      ),
    ],
  );
}

String _slug(LifelineCategory category) => category.wire.replaceAll('_', '-');

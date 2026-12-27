import 'package:jaspr/dom.dart';

import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// Shown for every address that does not exist.
SitePage notFoundPage(SiteInputs inputs) => SitePage(
  route: '/404.html',
  title: 'Page not found, Steadyish',
  description:
      'There is no page at this address. Pick the field guide, resets, '
      'shield, or 988 crisis support.',
  inSearch: false,
  body: wall([
    const PaintedTitle(['There is', 'no page', 'here'], paint: 'nowhere'),
    para(
      'The link may be old, or we moved something. Pick where you need to go:',
      classes: 'lead',
    ),
    section(
      [
        a(
          [
            h2([t('Field guide')]),
            p([
              t(
                '${inputs.edition.lifelines.length} real programs, '
                'each with its catch',
              ),
            ]),
          ],
          href: '/field-guide',
          classes: 'recovery-card lifelines',
        ),
        a(
          [
            h2([t('Resets')]),
            p([
              t(
                '${inputs.edition.resets.length} short exercises for '
                'named bad moments',
              ),
            ]),
          ],
          href: '/#resets',
          classes: 'recovery-card resets',
        ),
        a(
          [
            h2([t('Shield')]),
            p([t('Texts that say no, ready to copy')]),
          ],
          href: '/#shield',
          classes: 'recovery-card shield',
        ),
      ],
      classes: 'recovery-cards',
      attributes: const {'aria-label': 'Suggested destinations'},
    ),
    para(
      'Or start at the [front page](/), or go straight to '
      '[988 crisis support](/support#crisis).',
    ),
  ]),
);

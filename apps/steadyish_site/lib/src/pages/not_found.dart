import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// Shown for every address that does not exist.
SitePage notFoundPage(SiteInputs inputs) => SitePage(
  route: '/404.html',
  title: 'Page not found, Steadyish',
  description:
      'There is no page at this address. The field guide and the front page '
      'are still where they were.',
  inSearch: false,
  body: wall([
    const PaintedTitle(['There is', 'no page', 'here'], paint: 'nowhere'),
    para(
      'The link may be old, or we moved something. The '
      '[field guide](/field-guide) and the [front page](/) are still where '
      'they were.',
      classes: 'lead',
    ),
  ]),
);

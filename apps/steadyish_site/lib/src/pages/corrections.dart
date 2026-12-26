import 'package:jaspr/dom.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// What we got wrong.
SitePage correctionsPage(SiteInputs inputs) {
  final fixes = [...inputs.corrections]
    ..sort((one, two) => two.on.compareTo(one.on));
  final mail = inputs.site.editorialContact;
  return SitePage(
    route: '/corrections',
    title: 'Corrections at Steadyish',
    description:
        'Everything Steadyish got wrong, what changed and on which day, with '
        'the newest correction first.',
    body: wall([
      const PaintedTitle(['Corrections'], paint: 'corrections'),
      para(
        'When something here is wrong, we fix it and write it down on this '
        'page, newest first.',
        classes: 'lead',
      ),
      if (fixes.isEmpty) para('Nothing yet. Give it time.'),
      for (final fix in fixes)
        article([
          h2([t(fix.title)]),
          div([
            p([timeOf(parseWireDate(fix.on))], classes: 'day'),
            para(fix.detail),
          ], classes: 'part-body'),
        ], classes: 'part'),
      part('Seen a mistake?', [
        para(
          'Write to [$mail](mailto:$mail) with the name of the card or the '
          'program and what looks wrong. A link to a better source helps. '
          'Please leave out names and medical details.',
        ),
      ]),
    ]),
  );
}

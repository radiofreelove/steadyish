import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../levels/ask.dart';
import '../levels/lifelines_level.dart';
import '../levels/resets_level.dart';
import '../levels/shield_level.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// The front page: a question, and one level for each part.
SitePage homePage(SiteInputs inputs) {
  final edition = inputs.edition;
  return SitePage(
    route: '/',
    title: 'Steadyish: lifelines and short resets for cancer partners',
    description:
        'For the partner of someone in cancer treatment. Real programs with '
        'the catch spelled out, short resets, and texts you can copy.',
    type: 'WebSite',
    zone: PaintZone.lifelines,
    body: [
      property('url', '${inputs.site.canonicalOrigin}/'),
      Ask(edition),
      LifelinesLevel(edition.lifelines),
      ResetsLevel(edition.resets),
      ShieldLevel(edition.shieldScripts, edition.stillUsPrompts),
      section([
        div([
          div([
            h2([t('Why you might believe any of this')]),
            div([
              para(
                'You should be suspicious of health content made with AI. So '
                'are we. Google Gemini drafts the weekly cards. Then '
                '${RuleId.values.length} rules written as plain code get to '
                'say no, and two models from other companies check the facts '
                'and the tone against the source. One objection and the card '
                'does not run.',
              ),
              para(
                'Programs get looked up every week. When we cannot tell '
                'whether one is open, the label says so. When we get '
                'something wrong, it goes on the [corrections page]'
                '(/corrections). The [full method](/methodology) and [all of '
                'the code](${inputs.site.repositoryUrl}) are public.',
              ),
            ]),
          ], classes: 'part'),
          div([
            h2([t('On your phone')]),
            div([
              para(
                'In the app the stone taps the rhythm against your thumb '
                'without a sound, so nobody in the waiting room has to know. '
                'It keeps a list for today with room for two things. The '
                'crisis card opens with no signal.',
              ),
              _appNote(inputs.site),
            ]),
          ], classes: 'part'),
        ], classes: 'wall'),
      ], classes: 'level house'),
    ],
  );
}

Component _appNote(SiteConfig site) => switch (site.appStoreUrl) {
  final url? => p([
    a([t('Get the iPhone and iPad app')], href: url),
    t(', free, with nothing to sign up for.'),
  ], classes: 'app-note'),
  null => para(
    'The iPhone and iPad app is not in the App Store yet. Everything on this '
    'page works today.',
    classes: 'app-note',
  ),
};

import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/studio.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// The front page.
SitePage homePage(SiteInputs inputs) {
  final edition = inputs.edition;
  final programs = edition.lifelines;
  final script = edition.shieldScripts.firstWhere(
    (script) => script.id == 'cures-polite-wall',
    orElse: () => edition.shieldScripts.first,
  );
  return SitePage(
    route: '/',
    title: 'Steadyish: lifelines and short resets for cancer partners',
    description:
        'For the partner of someone in cancer treatment. Real programs with '
        'the catch spelled out, short resets, and texts you can copy.',
    type: 'WebSite',
    classes: null,
    body: [
      property('url', '${inputs.site.canonicalOrigin}/'),
      div([
        div([
          h1([t('For the person in the second chair.')]),
          para(AppCopy.tagline, classes: 'lead'),
          para(
            'Someone you love is in cancer treatment, and you are the one '
            'holding the parking stub, the insurance card and the group chat. '
            'This is for you. It costs nothing, asks for no account, and will '
            'not tell you how brave you are.',
          ),
          p([
            a(
              [t('Browse the field guide')],
              href: '/field-guide',
              classes: 'button',
            ),
            a([t('See how we check it')], href: '/methodology'),
          ], classes: 'actions'),
        ], classes: 'hero-words'),
        DeviceStudio(edition, note: _appNote(inputs.site)),
        const Component.element(
          tag: 'div',
          classes: 'level',
          attributes: {'aria-hidden': 'true'},
          children: [
            Component.element(
              tag: 'span',
              classes: 'level-vial',
              children: [
                Component.element(tag: 'span', classes: 'level-bubble'),
              ],
            ),
          ],
        ),
        section([
          h2([t('Programs that exist, and who they turn away')]),
          para(
            'There are ${programs.length} in the field guide. Someone will '
            'clean your house. Someone will help you use the hospital\'s own '
            'discount policy. Every entry says who qualifies, how long the '
            'form takes, and the catch, because there is always a catch.',
          ),
          p([
            for (final (i, program) in programs.indexed) ...[
              a([t(program.name)], href: '/field-guide#${program.id}'),
              t(i == programs.length - 1 ? '.' : ', '),
            ],
          ], classes: 'name-run'),
        ], classes: 'hero-more'),
      ], classes: 'hero'),
      section([
        div([
          h2([t('Resets filed under the moment you are in')]),
          para(
            'Each one takes one to three minutes. An iPhone can tap the rhythm '
            'against your thumb without a sound, so nobody in the waiting room '
            'has to know. There is a voice if you want one, and every word it '
            'says is written out.',
          ),
          blockquote([
            para("You don't have to feel calm. Nobody is grading this."),
          ]),
        ], classes: 'row-words'),
        ul([
          for (final reset in edition.resets)
            li([
              span([t(reset.title)]),
              span([t(_clock(reset.durationSeconds))], classes: 'length'),
            ]),
        ], classes: 'moments'),
      ], classes: 'row row-resets'),
      section([
        div([
          h2([t('Texts you can send without writing them')]),
          para(
            'For the cousin with the detox PDF, the group chat that wants news '
            'by noon, and the manager who needs one line about Thursday. Put '
            'in a name, copy it, send it, drink the coffee while it is hot.',
          ),
          para(
            'The same tab keeps a list for today with room for two things, and '
            'five-minute questions for the two of you with medical words '
            'banned.',
          ),
        ], classes: 'row-words'),
        figure(
          [
            blockquote([
              p([t(script.body.replaceAll('[Partner]', 'Sam'))]),
            ], classes: 'bubble'),
            figcaption([t(script.promptHint)]),
          ],
          attributes: const {'data-quoted': ''},
        ),
      ], classes: 'row row-shield'),
      section([
        h2([t('Why you might believe any of this')]),
        para(
          'You should be suspicious of health content made with AI. So are we. '
          'Google Gemini drafts the weekly cards. Then ${RuleId.values.length} '
          'rules written as plain code get to say no, and two models from '
          'other companies check the facts and the tone against the source. '
          'One objection and the card does not run.',
        ),
        para(
          'Programs get looked up every week. When we cannot tell whether one '
          'is open, the label says so. When we get something wrong, it goes on '
          'the [corrections page](/corrections). The [full method]'
          '(/methodology) and [all of the code](${inputs.site.repositoryUrl}) '
          'are public.',
        ),
      ], classes: 'plain'),
    ],
  );
}

/// `1:35`, the way a player shows it.
String _clock(int seconds) =>
    '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';

Component _appNote(SiteConfig site) => switch (site.appStoreUrl) {
  final url? => p([
    a([t('Get the iPhone and iPad app')], href: url),
    t(', free, with nothing to sign up for.'),
  ], classes: 'app-note'),
  null => para(
    'The iPhone and iPad app is not in the App Store yet. The field guide '
    'works today.',
    classes: 'app-note',
  ),
};

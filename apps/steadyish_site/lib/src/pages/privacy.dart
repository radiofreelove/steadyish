import 'package:jaspr/dom.dart';

import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// Last time the promises on this page changed.
final _changed = DateTime.utc(2026, 12, 26);

/// What is kept, and where.
SitePage privacyPage(SiteInputs inputs) {
  final mail = inputs.site.privacyContact;
  return SitePage(
    route: '/privacy',
    title: 'Privacy at Steadyish',
    description:
        'No account, no tracking, and nothing you type leaves your device. '
        'What Steadyish fetches, what it keeps and where, in plain words.',
    body: wall([
      const PaintedTitle(['Privacy'], paint: 'privacy'),
      para(
        'There is no account and no tracking, and nothing you type leaves '
        'your device. The long version is not much longer.',
        classes: 'lead',
      ),
      part('The app', [
        para(
          'The app collects no data. It fetches one public file with this '
          'week\'s guide, the same file for everybody, and a voice recording '
          'when you ask for one.',
        ),
        para(
          'The programs you save, your two things for today and any names you '
          'put into a text stay on your device. They are locked while the '
          'device is locked, and they are left out of backups. Delete the app '
          'and they are gone.',
        ),
        para(
          'If you copy or share a text, what happens next is up to the app you '
          'send it with.',
        ),
      ]),
      part('This website', [
        para(
          'It sets no cookies and loads nothing from another company: no '
          'analytics, no fonts, no pictures. The home page runs one small '
          'local script for the breathing pacer, and it sends no data off '
          'your device.',
        ),
      ]),
      part('Delivery', [
        para(
          'Cloudflare delivers this site, the weekly file and the recordings. '
          'Like any web host, it handles the network address each request '
          'comes from. We have turned off the logging of single requests. '
          'Cloudflare still shows us totals, such as how many requests came in '
          'on a day.',
        ),
      ]),
      part('AI', [
        para(
          'Nothing you type, save or play goes to an AI model. That work '
          'happens earlier, on public articles and our own scripts. '
          '[How we check](/methodology) says which models and why.',
        ),
      ]),
      part('If you write to us', [
        para(
          'We use your email to answer you, and it goes on no list. Please '
          'leave out medical details and other people\'s names. Questions '
          'about privacy go to [$mail](mailto:$mail).',
        ),
      ]),
      p([
        t('Last changed on '),
        timeOf(_changed),
        t('. '),
        a(
          [t('Older versions are in the public history')],
          href:
              '${inputs.site.repositoryUrl}/commits/main/apps/steadyish_site/'
              'lib/src/pages/privacy.dart',
        ),
        t('.'),
      ], classes: 'dated'),
    ]),
  );
}

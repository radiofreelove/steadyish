import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// People first, then questions about the app.
SitePage supportPage(SiteInputs inputs) {
  final site = inputs.site;
  final [lifeline, helpline] = inputs.edition.crisisHelplines;
  String mail(String address) => '[$address](mailto:$address)';
  return SitePage(
    route: '/support',
    title: 'Support, and a real human right now',
    description:
        'Call or text 988 at any hour, or the Cancer Support Helpline on '
        'weekdays. Below that, answers about the Steadyish app and site.',
    type: 'ContactPage',
    body: wall([
      const PaintedTitle(['Support'], paint: 'support'),
      section(
        [
          h2([t(AppCopy.crisisLinkLabel)]),
          div([
            p([t(UiText.crisisShort.text)], classes: 'giant'),
            para('${AppCopy.crisisPrimary}.'),
            div([
              a(
                [const Mark(Glyph.phone), t(UiText.call988.text)],
                href: 'tel:988',
                classes: 'key',
              ),
              a(
                [t(UiText.text988.text)],
                href: 'sms:988',
                classes: 'key key-quiet',
              ),
              a([t('Chat at 988lifeline.org')], href: lifeline.url),
            ], classes: 'keys'),
          ], classes: 'block helpline'),
          div([
            p([t(helpline.phoneOrSms)], classes: 'giant giant-long'),
            para('${AppCopy.crisisSecondary}. Weekdays, 9 AM to 9 PM Eastern.'),
            div([
              a(
                [t(UiText.callHelpline.text)],
                href: 'tel:+1${helpline.phoneOrSms.replaceAll('-', '')}',
                classes: 'key',
              ),
              a([t('About the helpline')], href: helpline.url),
            ], classes: 'keys'),
          ], classes: 'block helpline'),
          para(UiText.emergency.text, classes: 'lead'),
        ],
        id: 'crisis',
        classes: 'crisis',
      ),
      part('Questions we expect', [
        ..._answer(
          'A program says Verify on Site. Is it open?',
          'We could not tell from the outside. Open their page and look for '
              'the date, or call them. The entry will say Open once their own '
              'page does.',
        ),
        ..._answer(
          'A program turned me down, or its page is gone.',
          'Tell us which one at ${mail(site.editorialContact)} and we will '
              'look at it. Then try the next entry in the same group. Several '
              'of these funds open and close within days.',
        ),
        ..._answer(
          'The recording will not play.',
          'It needs a connection the first time. After that it stays on your '
              'device. If the download fails, tap Read aloud on this device, or '
              'read the transcript. It is the same words.',
        ),
        ..._answer(
          'I got a new phone and my list is empty.',
          'It stayed on the old one. We keep no copy, which is good for '
              'privacy and bad for new phones.',
        ),
        ..._answer(
          'How do I delete everything?',
          'Delete the app. There is no account and nothing stored anywhere '
              'else.',
        ),
        ..._answer(
          'Can you help with a treatment decision?',
          'No. That one is for the care team. Ask them, too, whether there is '
              'a social worker or a nurse navigator you can talk to.',
        ),
      ]),
      part('Write to us', [
        para(
          'Mistakes and ideas go to ${mail(site.editorialContact)}. Privacy '
          'goes to ${mail(site.privacyContact)}, and security problems go to '
          '${mail(site.securityContact)}. If you use GitHub, you can also '
          '[open an issue](${site.repositoryUrl}/issues). Please leave out '
          'names and medical details.',
        ),
      ]),
    ]),
  );
}

List<Component> _answer(String question, String answer) => [
  h3([t(question)]),
  para(answer),
];

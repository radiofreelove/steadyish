import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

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
    body: [
      h1([t('Support')]),
      section(
        [
          h2([t(AppCopy.crisisLinkLabel)]),
          para('${AppCopy.crisisPrimary}.'),
          p([
            a([t(UiText.call988.text)], href: 'tel:988', classes: 'button'),
            a([t(UiText.text988.text)], href: 'sms:988', classes: 'button'),
            a([t('Chat at 988lifeline.org')], href: lifeline.url),
          ], classes: 'actions'),
          para('${AppCopy.crisisSecondary}. Weekdays, 9 AM to 9 PM Eastern.'),
          p([
            a(
              [t(UiText.callHelpline.text)],
              href: 'tel:+1${helpline.phoneOrSms.replaceAll('-', '')}',
              classes: 'button',
            ),
            a([t('About the helpline')], href: helpline.url),
          ], classes: 'actions'),
          para(UiText.emergency.text),
        ],
        id: 'crisis',
        classes: 'crisis',
      ),
      section([
        h2([t('Questions we expect')]),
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
          'No. That one is for the care team. Most cancer centers also have a '
              'social worker or a nurse navigator, and asking for them is free.',
        ),
      ]),
      section([
        h2([t('Write to us')]),
        para(
          'Mistakes and ideas go to ${mail(site.editorialContact)}. Privacy '
          'goes to ${mail(site.privacyContact)}, and security problems go to '
          '${mail(site.securityContact)}. If you use GitHub, you can also '
          '[open an issue](${site.repositoryUrl}/issues). Please leave out '
          'names and medical details.',
        ),
      ]),
    ],
  );
}

List<Component> _answer(String question, String answer) => [
  h3([t(question)]),
  para(answer),
];

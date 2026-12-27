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
  final helplines = inputs.edition.crisisHelplines;
  String mail(String address) => '[$address](mailto:$address)';
  return SitePage(
    route: '/support',
    title: 'Support, and a real human right now',
    description:
        'Call, text, or chat with 988 day or night, text 741741, or call the '
        'Cancer Support Helpline on weekdays. Below that, answers about '
        'Steadyish.',
    type: 'ContactPage',
    body: wall([
      const PaintedTitle(['Support'], paint: 'support'),
      section(
        [
          h2([t(AppCopy.crisisLinkLabel)]),
          for (final line in helplines) _helplineBlock(line),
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

Component _helplineBlock(CrisisHelpline line) {
  final isCrisisLine = line.phoneOrSms == WireLimits.crisisNumber;
  final isCancerHelpline = line.phoneOrSms == WireLimits.cancerHelplineNumber;
  final supportsSms = line.supportsSms ?? isCrisisLine;
  final lowerAction = line.actionLabel.toLowerCase();
  final isTextOnly =
      supportsSms &&
      !isCrisisLine &&
      lowerAction.contains('text') &&
      !lowerAction.contains('call');
  final smsHref = line.smsBody == null
      ? 'sms:${line.phoneOrSms}'
      : 'sms:${line.phoneOrSms}&body=${Uri.encodeComponent(line.smsBody!)}';
  final telDigits = line.phoneOrSms.replaceAll('-', '');
  final telHref = telDigits.length == 10
      ? 'tel:+1$telDigits'
      : 'tel:$telDigits';
  final summary = isCrisisLine
      ? '${AppCopy.crisisPrimary}.'
      : isCancerHelpline
      ? '${AppCopy.crisisSecondary}. Weekdays, 9 AM to 9 PM Eastern.'
      : '${line.name}. ${line.availability}.';
  final keys = <Component>[
    if (isTextOnly) ...[
      a([t(line.actionLabel)], href: smsHref, classes: 'key'),
      if (line.chatUrl case final chatUrl?)
        a([t(UiText.chatOnline.text)], href: chatUrl, classes: 'key key-quiet'),
      if (line.chatUrl == null || line.chatUrl != line.url)
        a([t('About the helpline')], href: line.url),
    ] else ...[
      a(
        [
          if (isCrisisLine) const Mark(Glyph.phone),
          t(
            isCrisisLine
                ? UiText.call988.text
                : isCancerHelpline
                ? UiText.callHelpline.text
                : line.actionLabel,
          ),
        ],
        href: telHref,
        classes: 'key',
      ),
      if (supportsSms)
        a(
          [
            t(
              isCrisisLine
                  ? UiText.text988.text
                  : UiText.textHelpline.fill([line.phoneOrSms]),
            ),
          ],
          href: smsHref,
          classes: 'key key-quiet',
        ),
      if (line.chatUrl case final chatUrl?)
        a([t(UiText.chatOnline.text)], href: chatUrl),
      if (!isCrisisLine || line.chatUrl == null)
        a([
          t(isCrisisLine ? 'Chat at 988lifeline.org' : 'About the helpline'),
        ], href: line.url),
    ],
  ];
  return div([
    p([
      t(isCrisisLine ? UiText.crisisShort.text : line.phoneOrSms),
    ], classes: line.phoneOrSms.length <= 4 ? 'giant' : 'giant giant-long'),
    para(summary),
    if (line.reassurance case final reassurance?) para(reassurance),
    div(keys, classes: 'keys'),
  ], classes: 'block helpline');
}

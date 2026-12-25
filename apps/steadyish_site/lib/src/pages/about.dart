import 'package:jaspr/dom.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// Why this exists, what it leaves out and who pays for it.
SitePage aboutPage(SiteInputs inputs) {
  final site = inputs.site;
  return SitePage(
    route: '/about',
    title: 'About Steadyish',
    description:
        'Why there is a guide for people in their thirties and forties whose '
        'partner has cancer, who pays for it, and what it leaves out.',
    type: 'AboutPage',
    body: wall([
      const PaintedTitle(['Why this exists'], paint: 'exists'),
      para(
        'Most of what gets handed to the partner of someone with cancer was '
        'written for somebody else. Often it is a retired couple. Sometimes '
        'it is a person with a free afternoon and strong feelings about '
        'candles.',
        classes: 'lead',
      ),
      para(
        'If you are in your thirties or forties, you probably still have a '
        'job. There may be a kid, or a dog, or a landlord. You sit in the '
        'chair beside the infusion chair, the one that does not recline, and '
        'you answer the texts.',
      ),
      para(
        'So this is what a skeptical friend might put together for you. It '
        'lists programs that exist and says who they turn away. It keeps the '
        'calming-down part to three minutes. It lends you words for the group '
        'chat when you have run out of your own.',
      ),
      part('What it leaves out', [
        lines(const [
          'Notifications. The app never sends one.',
          'Counting. Nothing keeps score of how often you open it.',
          'Medical advice. That belongs to the care team.',
          'Lotus flowers.',
        ]),
      ]),
      part('Money', [
        para(
          'It is free. There are no ads, no affiliate links and no sponsors, '
          'and no program can pay to be listed. It is an independent project, '
          'not run by a hospital, a charity or a drug company, and it is built '
          'to cost only a few dollars a month.',
        ),
      ]),
      part('See for yourself', [
        para(
          'All of the code is [on GitHub](${site.repositoryUrl}), including '
          'the rules, the prompts and the mistakes. [How we check]'
          '(/methodology) has the version in plain words. To reach a person, '
          'write to [${site.editorialContact}](mailto:${site.editorialContact}).',
        ),
        para(
          AppCopy.companionNod.replaceFirst(
            'readchairside.com',
            '[readchairside.com](${site.companionUrl})',
          ),
        ),
      ]),
      aside([
        para(AppCopy.dedicationHeader),
        para(AppCopy.dedicationBody),
      ], classes: 'quiet-note'),
    ]),
  );
}

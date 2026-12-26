import '../components/marks.dart';
import '../markup.dart';
import '../site_inputs.dart';
import '../site_page.dart';

/// What works, and what nobody has tested yet.
SitePage accessibilityPage(SiteInputs inputs) {
  final mail = inputs.site.editorialContact;
  return SitePage(
    route: '/accessibility',
    title: 'Accessibility at Steadyish',
    description:
        'What Steadyish does for tired eyes, large text, screen readers and '
        'keyboards, and what has not been tested by people yet.',
    body: wall([
      const PaintedTitle(['Accessibility'], paint: 'accessibility'),
      para(
        'People read this at two in the morning, with one hand, on not enough '
        'sleep. We aim for WCAG 2.2 at level AA, and past it for reading text.',
        classes: 'lead',
      ),
      part('What you can count on', [
        lines(const [
          'Main text has a contrast of at least 7 to 1 in every color scheme.',
          'In the app, text grows to about three times its usual size.',
          'A status is always a word and an icon, never only a color.',
          'Every recording has a full transcript, and your device can read it aloud.',
          'If your device asks for less motion, the stone holds still and the '
              'words keep time.',
          'This website works with a keyboard alone. Timed screen-reader cues '
              'for the breathing pacer use one small local script, and the '
              'written cadence stays readable without JavaScript.',
        ]),
      ]),
      part('What we have not done', [
        para(
          'Automated checks run on every change to the app and the site. That '
          'is not the same as being used by people who rely on VoiceOver or '
          'Switch Control every day, and so far it has not been.',
        ),
      ]),
      part('If something gets in your way', [
        para(
          'Write to [$mail](mailto:$mail) and say what you were trying to do '
          'and which device you use. Please leave out medical details.',
        ),
      ]),
    ]),
  );
}

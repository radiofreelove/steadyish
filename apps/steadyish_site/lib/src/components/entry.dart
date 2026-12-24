import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../markup.dart';
import 'marks.dart';

/// One program, drawn like the title block on an engineer's sheet.
final class ProgramEntry extends StatelessComponent {
  /// The full entry of the field guide, at [position] in the list.
  const ProgramEntry(this.program, {required int this.position})
    : brief = false;

  /// Name, one line and the catch.
  const ProgramEntry.brief(this.program) : position = null, brief = true;

  /// The program.
  final Lifeline program;

  /// Place in the list, for search engines.
  final int? position;

  /// Leaves out everything but the essentials.
  final bool brief;

  @override
  Component build(BuildContext context) => article(
    [
      if (position case final position?) property('position', '$position'),
      div([
        StatusPill(program.liveStatus),
        span([
          t(
            (brief ? UiText.minutes : UiText.minutesToApply).fill([
              program.applyMinutes,
            ]),
          ),
        ], classes: 'entry-minutes'),
      ], classes: 'entry-block'),
      div(
        [
          h3([t(program.name)], attributes: {if (!brief) 'itemprop': 'name'}),
          p(
            [t(program.tagline)],
            classes: 'entry-tagline',
            attributes: {if (!brief) 'itemprop': 'description'},
          ),
          if (!brief)
            dl([
              dt([t(UiText.whatItIs.text)]),
              dd([t(program.whatItActuallyIs)]),
              dt([t(UiText.whoQualifies.text)]),
              dd([t(program.whoReallyQualifies)]),
            ]),
          div([
            p([t(UiText.theCatch.text)], classes: 'catch-label'),
            p([t(program.theCatch)]),
          ], classes: 'catch'),
          if (!brief) ...[
            p([t(program.statusNote)], classes: 'entry-note'),
            p([
              a(
                [t('Visit ${_host(program.url)}')],
                href: program.url,
                attributes: const {'itemprop': 'url'},
              ),
              t(' '),
              span([
                t('Last checked '),
                timeOf(program.lastCheckedAt),
              ], classes: 'entry-checked'),
            ], classes: 'entry-link'),
          ],
        ],
        classes: 'entry-body',
        attributes: brief ? null : scope('Organization', property: 'item'),
      ),
    ],
    id: brief ? null : program.id,
    classes: 'entry',
    attributes: brief ? null : scope('ListItem', property: 'itemListElement'),
  );

  static String _host(String url) =>
      Uri.parse(url).host.replaceFirst('www.', '');
}

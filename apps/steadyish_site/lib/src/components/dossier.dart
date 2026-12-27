import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../markup.dart';
import 'marks.dart';

/// One program on a card: how long applying takes, where it stands, and the
/// catch.
final class Dossier extends StatelessComponent {
  /// The full entry of the field guide, at [position] in the list.
  const Dossier(this.program, {required int this.position}) : heading = 3;

  /// The essentials, with a link to the full entry.
  const Dossier.brief(this.program, {this.heading = 3}) : position = null;

  /// The program.
  final Lifeline program;

  /// Place in the list, for search engines. Null on a brief card.
  final int? position;

  /// Heading level of the name.
  final int heading;

  bool get _isFull => position != null;

  @override
  Component build(BuildContext context) => article(
    [
      if (position case final position?) property('position', '$position'),
      BigTime.toApply(program.applyMinutes),
      div(
        [
          if (_isFull) property('url', program.url),
          Component.element(
            tag: 'h$heading',
            attributes: _isFull ? const {'itemprop': 'name'} : null,
            children: [t(program.name)],
          ),
          StatusPlate(program.liveStatus),
          p(
            [t(program.tagline)],
            classes: 'dossier-line',
            attributes: _isFull ? const {'itemprop': 'description'} : null,
          ),
          dl([
            if (_isFull) ...[
              dt([t(UiText.whatItIs.text)]),
              dd([t(program.whatItActuallyIs)]),
            ],
            dt([t(UiText.whoQualifies.text)]),
            dd([t(program.whoReallyQualifies)]),
          ]),
        ],
        classes: 'dossier-body',
        attributes: _isFull ? scope('Organization', property: 'item') : null,
      ),
      div([
        p([t(UiText.theCatch.text)], classes: 'catch-label'),
        p([t(program.theCatch)]),
        if (_isFull) p([t(program.statusNote)], classes: 'dossier-note'),
      ], classes: 'catch'),
      div([
        a(
          [t('Visit ${_host(program.url)}')],
          href: program.url,
          classes: 'key',
        ),
        if (_isFull) ...[
          p([
            t('Last checked '),
            timeOf(program.lastCheckedAt),
          ], classes: 'dossier-note'),
          a([t('Link to this program')], href: '#${program.id}'),
        ] else ...[
          a([t('The whole entry')], href: '/field-guide#${program.id}'),
          a([t('Link to this program')], href: '#case-${program.id}'),
        ],
      ], classes: 'dossier-foot'),
    ],
    id: _isFull ? program.id : null,
    classes: _isFull ? 'slab dossier dossier-full' : 'slab dossier',
    attributes: _isFull ? scope('ListItem', property: 'itemListElement') : null,
  );

  static String _host(String url) =>
      Uri.parse(url).host.replaceFirst('www.', '');
}

import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../components/dossier.dart';
import '../components/marks.dart';
import '../markup.dart';

/// Every program, filed under the minutes it takes to apply.
final class LifelinesLevel extends StatelessComponent {
  /// Lists [programs].
  const LifelinesLevel(this.programs);

  /// The programs in the order of the edition.
  final List<Lifeline> programs;

  @override
  Component build(BuildContext context) {
    final minutes = {
      for (final program in programs) program.applyMinutes,
    }.toList()..sort();
    final first = programs.firstWhere(
      (program) => program.applyMinutes == minutes.first,
    );
    return section(
      [
        div([
          const PaintedTitle(
            [AppCopy.tabLifelines],
            paint: 'lifelines',
            level: 2,
          ),
          div([
            choiceGroup(
              label: [
                span([
                  t(
                    '${programs.length} programs that exist, and who they turn '
                    'away. The number is how many minutes the form takes.',
                  ),
                ], classes: 'lead'),
              ],
              hideLegend: false,
              noteId: 'lifelines-note',
              note:
                  'Choosing a program updates the program details beside or '
                  'below the list.',
              classes: 'index',
              children: [
                div([
                  for (final minute in minutes)
                    div([
                      BigTime.toApply(minute),
                      for (final program in programs)
                        if (program.applyMinutes == minute)
                          ...choice(
                            'program',
                            'program-${program.id}',
                            words: [t(program.name)],
                            isChosen: program == first,
                          ),
                    ], classes: 'floor'),
                ], classes: 'floors'),
              ],
            ),
            section(
              [
                for (final minute in minutes)
                  for (final program in programs)
                    if (program.applyMinutes == minute)
                      div(
                        [Dossier.brief(program)],
                        id: 'case-${program.id}',
                        classes: 'case',
                      ),
              ],
              classes: 'cases',
              attributes: const {'aria-label': 'Selected lifeline program'},
            ),
          ], classes: 'lifelines-grid'),
          p([
            a([t('Read the field guide')], href: '/field-guide'),
            t(' for the long version of each one, sorted by kind of help.'),
          ], classes: 'onward'),
        ], classes: 'wall'),
      ],
      id: 'lifelines',
      classes: 'level lifelines',
    );
  }
}

/// The part of the stylesheet that matches each program radio button to its
/// sibling dossier panel.
String lifelineCss(List<Lifeline> programs) => [
  '/* Written from the programs in the edition. */',
  '@supports selector(:has(a)) {',
  [
    for (final program in programs)
      '  .lifelines-grid:has(#program-${program.id}:checked) #case-${program.id}',
  ].join(',\n'),
  '  { display: block; }',
  '}\n',
].join('\n');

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
          fieldset([
            legend([
              span([
                t(
                  '${programs.length} programs that exist, and who they turn '
                  'away. The number is how many minutes the form takes.',
                ),
              ], classes: 'lead'),
            ]),
            for (final minute in minutes)
              div([
                BigTime.toApply(minute),
                for (final program in programs)
                  if (program.applyMinutes == minute) ...[
                    ...choice(
                      'program',
                      'program-${program.id}',
                      words: [t(program.name)],
                      isChosen: program == first,
                    ),
                    div([Dossier.brief(program)], classes: 'case'),
                  ],
              ], classes: 'floor'),
          ], classes: 'index'),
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

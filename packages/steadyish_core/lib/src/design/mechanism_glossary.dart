import '../enums/wire_enums.dart';

/// Plain words about one research mechanism.
final class MechanismEntry {
  /// Creates an entry.
  const MechanismEntry({
    required this.mechanism,
    required this.whatItIs,
    required this.whatStudiesShow,
    required this.citationUrl,
  });

  /// Mechanism explained here.
  final EvidenceMechanism mechanism;

  /// What you actually do.
  final String whatItIs;

  /// What the evidence says, limits included.
  final String whatStudiesShow;

  /// Link to the study.
  final String citationUrl;
}

/// One entry per mechanism, in the frozen order.
///
/// Numbers come from the PubMed abstracts, read on 2026-12-24.
const mechanismGlossary = <MechanismEntry>[
  MechanismEntry(
    mechanism: EvidenceMechanism.cyclicSighingRct,
    whatItIs:
        'Two inhales through the nose, the second one short, then one long, '
        'slow exhale. That is all there is to it.',
    whatStudiesShow:
        'In a 2023 Stanford trial, breathing drills for five minutes a day '
        'over a month, this one most of all, lifted mood and slowed breathing '
        'more than mindfulness meditation did. The volunteers were mostly '
        'healthy adults, not people sitting in an infusion bay.',
    citationUrl: 'https://doi.org/10.1016/j.xcrm.2022.100895',
  ),
  MechanismEntry(
    mechanism: EvidenceMechanism.actCognitiveDefusion,
    whatItIs:
        'A piece of acceptance and commitment therapy, or ACT. You notice a '
        'thought as a thought, the way you would notice a car alarm, and then '
        'do the next thing anyway.',
    whatStudiesShow:
        'A 2025 review of eight trials with 675 cancer caregivers found that '
        'ACT eased anxiety and depression. Those were full courses. A few '
        'minutes in a parked car is one borrowed piece.',
    citationUrl: 'https://doi.org/10.1038/s41598-025-07280-3',
  ),
  MechanismEntry(
    mechanism: EvidenceMechanism.threatSystemCompassion,
    whatItIs:
        'Talking to yourself the way you would talk to a friend who had the '
        'same day. It cools the argument in your head. It does not hand out '
        'gold stars.',
    whatStudiesShow:
        'In a 2026 survey of 312 cancer caregivers, people who were easier on '
        'themselves also reported a lighter load. A survey can show that link. '
        'It cannot show which one came first.',
    citationUrl: 'https://doi.org/10.1186/s12912-026-04584-1',
  ),
  MechanismEntry(
    mechanism: EvidenceMechanism.dyadicCoping,
    whatItIs:
        'Treating the stress as something the two of you have, instead of one '
        'person hiding it from the other.',
    whatStudiesShow:
        'A 2021 analysis of ten studies and 1,727 couples facing cancer linked '
        'shared coping with steadier moods and a better relationship. The '
        'authors urge caution, because ten studies is not many.',
    citationUrl: 'https://doi.org/10.3389/fpsyg.2020.594015',
  ),
  MechanismEntry(
    mechanism: EvidenceMechanism.cbtIStimulusControl,
    whatItIs:
        'One rule from CBT-I, a sleep program: the bed is for sleep. If you '
        'are wide awake and scrolling, get up, do something dull in low light, '
        'and go back when you are sleepy.',
    whatStudiesShow:
        'A small 2020 trial offered cancer caregivers with insomnia either '
        'the full eight-session program or acupuncture, and called the '
        'support preliminary. This is one step from it, so expect a modest '
        'nudge.',
    citationUrl: 'https://doi.org/10.1017/s1478951520001017',
  ),
  MechanismEntry(
    mechanism: EvidenceMechanism.somaticPmr,
    whatItIs:
        'Progressive muscle relaxation. Squeeze one set of muscles for a few '
        'seconds, let go, and notice the difference.',
    whatStudiesShow:
        'A 2022 review of 12 trials found that it eased anxiety in people with '
        'cancer, with evidence rated moderate to very low. For caregivers we '
        'found one small pilot, 38 people, where those who practiced it felt '
        'more able to use it.',
    citationUrl: 'https://doi.org/10.1016/j.ctcp.2022.101676',
  ),
];

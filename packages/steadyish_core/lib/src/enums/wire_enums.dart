import '../json/json_reader.dart';

/// An enum whose names on the wire are frozen for format version 1.
abstract interface class WireEnum {
  /// The exact name used in JSON.
  String get wire;

  /// The words a reader sees.
  String get label;
}

/// The seven Lifeline categories.
enum LifelineCategory implements WireEnum {
  /// Grants, co-pay help and bill relief.
  moneyAndBills('money_and_bills', 'Money and bills'),

  /// Cleaning, meals and porch drops.
  houseAndMeals('house_and_meals', 'House and meals'),

  /// Leave, insurance appeals and workplace rights.
  workAndLegal('work_and_legal', 'Work and legal'),

  /// Flights, lodging and trial travel.
  travelAndFlights('travel_and_flights', 'Travel and flights'),

  /// Trips and retreats.
  resetsAndRetreats('resets_and_retreats', 'Resets and retreats'),

  /// Peer support without a circle of folding chairs.
  peerLowPressure('peer_low_pressure', 'Low-pressure peers'),

  /// Programs for children, hidden until the reader turns them on.
  kidsAtHome('kids_at_home', 'Kids at home');

  const LifelineCategory(this.wire, this.label);

  @override
  final String wire;

  @override
  final String label;
}

/// What the watchdog last saw on a program's intake page.
enum LiveStatus implements WireEnum {
  /// The page loaded and showed no sign of being closed.
  open('open', 'Open', 'Their own page says they are taking people.'),

  /// The program runs a waitlist or opens by season.
  waitlistOrSeasonal(
    'waitlist_or_seasonal',
    'Waitlist / Seasonal',
    'It exists, but there is a line, or it opens at certain times of year.',
  ),

  /// The page says applications are closed or paused.
  paused('paused', 'Paused', 'Closed for now, or out of money for now.'),

  /// The check could not tell. The reader should look.
  verifyOnSite(
    'verify_on_site',
    'Verify on Site',
    'We could not tell from the outside. Look before you plan around it.',
  );

  const LiveStatus(this.wire, this.label, this.meaning);

  @override
  final String wire;

  @override
  final String label;

  /// Plain-language explanation shown in the status legend.
  final String meaning;
}

/// The six research mechanisms a reset may cite.
enum EvidenceMechanism implements WireEnum {
  /// Double inhale, long exhale breathing.
  cyclicSighingRct('cyclic_sighing_rct', 'Cyclic sighing'),

  /// Noticing a thought as a thought.
  actCognitiveDefusion('act_cognitive_defusion', 'Unhooking from thoughts'),

  /// Aiming ordinary kindness at yourself.
  threatSystemCompassion('threat_system_compassion', 'Self-compassion'),

  /// Handling stress as a pair.
  dyadicCoping('dyadic_coping', 'Coping as a team'),

  /// Keeping bed for sleep.
  cbtIStimulusControl('cbt_i_stimulus_control', 'Bed is for sleep'),

  /// Tensing, then letting go.
  somaticPmr('somatic_pmr', 'Tense and release');

  const EvidenceMechanism(this.wire, this.label);

  @override
  final String wire;

  @override
  final String label;
}

/// The four kinds of boundary text.
enum ScriptCategory implements WireEnum {
  /// Updates that do not start an interrogation.
  updatesNoInterrogation('updates_no_interrogation', 'Updates, no questions'),

  /// Turning vague offers into errands.
  concreteErrandDelegation('concrete_errand_delegation', 'Concrete errands'),

  /// Closing the door on cure advice.
  shuttingDownUnsolicitedCures(
    'shutting_down_unsolicited_cures',
    'No cures, thanks',
  ),

  /// Protecting rest.
  holdingBoundariesRest('holding_boundaries_rest', 'Holding the line');

  const ScriptCategory(this.wire, this.label);

  @override
  final String wire;

  @override
  final String label;
}

/// The three kinds of Weekly Drop card.
enum DropKind implements WireEnum {
  /// A fund or program changed.
  grantAlert('grant_alert', 'Grant alert'),

  /// A right or policy changed.
  rightsOrPolicy('rights_or_policy', 'Rights and policy'),

  /// A study about caregivers or couples.
  caregiverStudy('caregiver_study', 'Caregiver study');

  const DropKind(this.wire, this.label);

  @override
  final String wire;

  @override
  final String label;
}

/// Finds the value named [wire], or returns null.
T? tryParseWire<T extends WireEnum>(List<T> values, String wire) {
  for (final value in values) {
    if (value.wire == wire) return value;
  }
  return null;
}

/// Reads an enum from [reader], failing on names outside the frozen list.
T readWire<T extends WireEnum>(JsonReader reader, String key, List<T> values) {
  final raw = reader.string(key, maxLength: 64);
  return tryParseWire(values, raw) ??
      (throw reader.error(key, '"$raw" is not in the frozen list'));
}

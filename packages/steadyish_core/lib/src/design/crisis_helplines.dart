import '../model/edition.dart';

/// The crisis card, built into every app so it works with no signal.
///
/// The second line keeps weekday hours, so the card says so. Someone reading
/// it at three in the morning should call the first one.
const crisisHelplines = <CrisisHelpline>[
  CrisisHelpline(
    name: '988 Suicide & Crisis Lifeline',
    actionLabel: 'Call or text 988',
    phoneOrSms: '988',
    url: 'https://988lifeline.org',
    availability: 'Free, confidential, 24/7, English & Spanish (US)',
  ),
  CrisisHelpline(
    name: 'Cancer Support Helpline',
    actionLabel: 'Call 888-793-9355',
    phoneOrSms: '888-793-9355',
    url: 'https://www.cancersupportcommunity.org/cancer-support-helpline',
    availability: 'Free. Weekdays, 9 AM to 9 PM Eastern, not overnight (US)',
  ),
];

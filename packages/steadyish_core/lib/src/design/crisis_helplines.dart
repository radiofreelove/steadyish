import '../model/edition.dart';

/// The crisis card, built into every app so it works with no signal.
///
/// 988 comes first so its call key stays on the first screen at the largest
/// text size. Crisis Text Line covers 24/7 non-suicide text support, and the
/// Cancer Support Helpline keeps weekday hours, so the card says so.
const crisisHelplines = <CrisisHelpline>[
  CrisisHelpline(
    name: '988 Suicide & Crisis Lifeline',
    actionLabel: 'Call or text 988',
    phoneOrSms: '988',
    url: 'https://988lifeline.org',
    availability: 'Free, confidential, 24/7, English & Spanish (US)',
    chatUrl: 'https://988lifeline.org/chat/',
    supportsSms: true,
    reassurance:
        '988 is for any rough night or emotional distress, not only suicide.',
  ),
  CrisisHelpline(
    name: 'Crisis Text Line',
    actionLabel: 'Text 741741',
    phoneOrSms: '741741',
    url: 'https://www.crisistextline.org/',
    availability:
        'Free, confidential, 24/7 text support for any tough moment (US)',
    chatUrl: 'https://www.crisistextline.org/',
    supportsSms: true,
    smsBody: 'HOME',
  ),
  CrisisHelpline(
    name: 'Cancer Support Helpline',
    actionLabel: 'Call 888-793-9355',
    phoneOrSms: '888-793-9355',
    url: 'https://www.cancersupportcommunity.org/cancer-support-helpline',
    availability: 'Free. Weekdays, 9 AM to 9 PM Eastern, not overnight (US)',
    supportsSms: false,
  ),
];

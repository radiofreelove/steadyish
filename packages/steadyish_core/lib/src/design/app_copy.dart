/// Every fixed string the apps and the website share.
///
/// Swift gets the same strings through codegen, so there is one source.
abstract final class AppCopy {
  /// Home Screen name.
  static const appName = 'Steadyish';

  /// One-line description.
  static const tagline =
      'Practical lifelines and brief resets for skeptical partners and caregivers.';

  /// Shown wherever content could be mistaken for care.
  static const disclaimer =
      'Educational resources and everyday coping skills\u00A0\u00B7 Not medical advice or therapy';

  /// First tab.
  static const tabLifelines = 'Lifelines';

  /// Second tab.
  static const tabResets = 'Resets';

  /// Third tab.
  static const tabShield = 'Shield';

  /// End of the Weekly Drop.
  static const weeklyDropEnd =
      "You're caught up on this week's drop. Close the phone when you're ready.";

  /// Pocket Stone prompt.
  static const pocketStoneHold = 'Rest your thumb here. Eyes can stay open.';

  /// Pocket Stone prompt on a device without haptics.
  static const pocketStoneFallback =
      'Follow the pacing ring slowly. Mute can stay on.';

  /// Beside the download button.
  static const audioDownloadNote =
      'Downloads once (under 1.2 MB). Stays on this device. Zero tracking.';

  /// Title of the daily card.
  static const triageTitle = 'Two things today, drop the rest';

  /// Label of the one thing to leave undone.
  static const triageDropLabel = 'Permission to leave undone today';

  /// Shown after a script is copied.
  static const scriptCopied = 'Copied to paste wherever you need it.';

  /// Toggle for family programs.
  static const kidsToggleLabel = 'Include programs for kids in the house';

  /// Link that opens the crisis card.
  static const crisisLinkLabel = 'Need a real human right now?';

  /// First line of the crisis card.
  static const crisisPrimary =
      'Call or text 988 (Suicide & Crisis Lifeline, free, 24/7, US)';

  /// Second line of the crisis card.
  static const crisisSecondary =
      'Cancer Support Helpline: 888-793-9355 (free navigation, US)';

  /// Small heading above the dedication.
  static const dedicationHeader = 'A quiet note';

  /// The dedication. Never edited.
  static const dedicationBody =
      'For Amanda, and for everyone sitting in the second chair trying to hold the whole house together.';

  /// The companion line. Never edited.
  static const companionNod =
      'Looking for plain-language cancer research updates instead? Visit our companion project, Chairside, at readchairside.com.';

  /// Footer under checked content.
  static const verificationFooter =
      'Source-checked by code and cross-family AI audit\u00A0\u00B7 Not medical advice or therapy';

  /// Offline banner.
  static const offlineCached =
      "You're offline. Showing the latest verified guide saved on this device.";

  /// Banner after a failed check.
  static const verifyFailed =
      "This week's update couldn't be verified. Showing your last checked guide.";

  /// Every string by key, in the documented order.
  static const all = <String, String>{
    'appName': appName,
    'tagline': tagline,
    'disclaimer': disclaimer,
    'tabLifelines': tabLifelines,
    'tabResets': tabResets,
    'tabShield': tabShield,
    'weeklyDropEnd': weeklyDropEnd,
    'pocketStoneHold': pocketStoneHold,
    'pocketStoneFallback': pocketStoneFallback,
    'audioDownloadNote': audioDownloadNote,
    'triageTitle': triageTitle,
    'triageDropLabel': triageDropLabel,
    'scriptCopied': scriptCopied,
    'kidsToggleLabel': kidsToggleLabel,
    'crisisLinkLabel': crisisLinkLabel,
    'crisisPrimary': crisisPrimary,
    'crisisSecondary': crisisSecondary,
    'dedicationHeader': dedicationHeader,
    'dedicationBody': dedicationBody,
    'companionNod': companionNod,
    'verificationFooter': verificationFooter,
    'offlineCached': offlineCached,
    'verifyFailed': verifyFailed,
  };
}

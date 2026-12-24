/// Phrases that show whether a fund or program is taking applications.
abstract final class GrantPatterns {
  /// Closed, paused or out of money.
  static final RegExp closed = RegExp(closedSource, caseSensitive: false);

  /// Source of [closed], shared with the documentation.
  static const closedSource =
      r'\b(?:fund(?:s|ing)?\s+(?:is|are)?\s*(?:currently\s+)?(?:closed|paused|exhausted|depleted)'
      r'|not\s+(?:currently\s+)?accepting\s+(?:new\s+)?applications'
      r'|applications?\s+(?:are|is)?\s*(?:currently\s+)?closed'
      r'|wait\s?list\s+is\s+(?:closed|full)'
      r'|check\s+back\s+(?:next\s+(?:month|year|quarter)|later)'
      r'|temporarily\s+(?:suspended|unavailable|paused|closed)'
      r'|funding\s+capacity\s+reached)\b';

  /// A waitlist, or a season that opens and closes.
  static final RegExp waitlist = RegExp(
    r'\b(?:join\s+(?:our|the)\s+wait\s?list'
    r'|(?:placed|added)\s+(?:on|to)\s+(?:a|our|the)\s+wait\s?list'
    r'|wait\s?list\s+only'
    r'|registration\s+(?:opens|will\s+open)'
    r'|applications?\s+(?:open|will\s+open|reopen)s?\s+(?:in|on)\s+'
    r'(?:january|february|march|april|may|june|july|august|september|october|november|december|spring|summer|fall|winter)'
    r'|check\s+back\s+next\s+(?:month|year|quarter|season))\b',
    caseSensitive: false,
  );
}

/// Banned and guarded phrases used by the tone rules.
abstract final class TonePatterns {
  static RegExp _i(String source) => RegExp(source, caseSensitive: false);

  /// Rule 23.
  static final miracle = _i(
    r'\b(?:miracle\s+(?:cures?|remed(?:y|ies)|drugs?|supplements?|healing)'
    r'|cures?\s+cancer|curing\s+cancer|cure-all'
    r'|silver\s+bullet|magic\s+bullet|detox(?:ify)?\s+cancer)\b',
  );

  /// Rule 24.
  static final energy = _i(
    r'\b(?:manifest(?:ing|ation)?|vibrations?|chakras?|toxins?'
    r'|universe\s+will\s+provide|trust\s+the\s+universe|law\s+of\s+attraction'
    r'|(?:healing|positive|negative|good|bad)\s+energy|energy\s+(?:field|healing|work)'
    r'|(?:healing|energy)\s+crystals?|alkaline\s+(?:diet|water))\b',
  );

  /// Rule 25.
  static final positivity = _i(
    r'\b(?:everything\s+happens\s+for\s+a\s+reason|blessings?\s+in\s+disguise'
    r'|good\s+vibes(?:\s+only)?|(?:stay|stays|staying|be|think)\s+positive'
    r'|positive\s+vibes|silver\s+lining|god\s+never\s+gives'
    r'|stay(?:s|ing)?\s+strong|hang\s+in\s+there'
    r"|you(?:'ve|\s+have)?\s+got\s+this"
    r'|(?:cancer|illness|diagnosis|journey|caregiving|struggle|pain)\s+(?:is|was|can\s+be)\s+an?\s+(?:gift|blessing))\b',
  );

  /// Rule 26.
  static final hero = _i(
    r'\b(?:(?:caregiver|cancer|everyday|unsung|real|true)\s+hero(?:es)?|superhero(?:es)?|warriors?'
    r'|battl(?:e|es|ed|ing)|fight(?:ing)?\s+harder|strongest\s+soldiers?'
    r'|(?:brave|courageous|heroic|selfless|inspiring|amazing)\s+(?:caregivers?|partners?|spouses?|souls?|hearts?)'
    r'|so\s+(?:brave|inspiring|selfless))\b',
  );

  /// Rule 27, without the oxygen mask.
  static final selfCare = _i(
    r'\b(?:bubble\s+baths?|treat\s+yourself|self-?\s?care\s+sunday|just\s+relax'
    r'|let\s+go\s+and\s+let\s+god|pamper\s+yourself|me[-\s]time'
    r'|(?:practi[cs](?:e|ing)|prioriti[sz](?:e|ing)|remember(?:\s+your)?)\s+(?:some\s+)?self-?\s?care'
    r'|empty\s+cup|fill\s+your\s+(?:own\s+)?cup|recharge\s+your\s+batter(?:y|ies)'
    r'|(?:your|this|the|our|their|her|his|cancer|caregiving|caregiver|healing|wellness)\s+journey)\b',
  );

  /// Rule 27, the oxygen mask.
  static final oxygenMask = _i(r'\boxygen\s+masks?\b');

  /// Contexts where an oxygen mask is a real one.
  static final realMask = _i(
    r'\b(?:cabin|flight\s+attendant|airplane|aircraft|aviation|hospital|respiratory)\b',
  );

  /// Rule 28.
  static final geriatric = _i(
    r'\b(?:medicare\s+part\s+d|nursing\s+homes?|assisted\s+living|elderly'
    r'|senior\s+citizens?|golden\s+years|aging\s+parents?|retirees?)\b',
  );

  /// Words that show an age-related term is being put in context.
  static final ageContext = _i(
    r'\b(?:under\s+65|over\s+65|65\s+or\s+older|younger|any\s+age|whatever\s+your\s+age'
    r'|disability|not\s+just)\b',
  );

  /// Rule 29.
  static final medicalAdvice = _i(
    r'\b(?:stop\s+taking|ask\s+for\s+\d+(?:\.\d+)?\s?(?:mg|mcg|ml)'
    r'|take\s+\d+(?:\.\d+)?\s?(?:mg|mcg|ml)|switch\s+(?:your|their|her|his)\s+(?:regimen|meds?|medications?|treatment)'
    r'|skip(?:ping)?\s+(?:chemo|radiation|treatment)'
    r"|skip(?:ping)?\s+(?:a|the|your|their|her|his|tonight's|today's|this)\s+(?:dose|infusion|pills?|meds?)"
    r'|(?:double|halve|increase|lower|raise)\s+(?:the|your|their|her|his)\s+dose'
    r'|essential\s+(?:meds?|medications?|pills?))\b',
  );

  /// Rule 30.
  static final therapyClaim = _i(
    r'\b(?:(?:treats?|cures?|heals?|fix(?:es)?)\s+(?:your\s+)?(?:depression|anxiety|ptsd|insomnia|trauma)'
    r'|clinical\s+therapy|replaces?\s+(?:counseling|therapy|a\s+therapist|your\s+therapist)'
    r'|diagnos(?:e|ing))\b',
  );

  /// Negations that make rule 30 a disclaimer instead of a claim.
  static final negationBefore = _i(
    r"(?:\b(?:not|never|cannot|no|nor|without)\b|n't)[^.;:]{0,30}$",
  );

  /// Rule 31.
  static final crisis = _i(
    r'\b(?:suicid(?:e|al)|kill(?:ing)?\s+(?:myself|yourself|themselves|himself|herself)'
    r'|end(?:ing)?\s+(?:my|your|their)\s+(?:own\s+)?life|wants?\s+to\s+die|wanting\s+to\s+die'
    r'|self-?\s?harm|not\s+worth\s+living|better\s+off\s+without\s+me)\b',
  );

  /// Rule 32.
  static final breakthrough = _i(
    r'\bbreakthroughs?\b(?!\s+(?:cancer\s+)?(?:pain|bleeding|infections?|seizures?|nausea|therapy\s+designation))',
  );

  /// Rule 33.
  static final gameChanger = _i(r'\bgame[-\s]?chang(?:er|ers|ing)\b');

  /// Rule 34.
  static final revolutionary = _i(r'\brevolution(?:ary|ize[sd]?|izing)\b');

  /// Rule 40.
  static final streak = _i(
    r"\b(?:streaks?|missed\s+a\s+day|don't\s+break|badges?\s+unlocked|unlock(?:ed)?\s+a\s+badge"
    r'|daily\s+goal|keep\s+it\s+going)\b',
  );

  /// Rule 36: every dash from U+2012 to U+2015.
  static final longDash = RegExp('[\u2012-\u2015]');

  /// Rule 37: curly and low quotes, U+2018 to U+201F.
  static final curlyQuote = RegExp('[\u2018-\u201F]');

  /// Rule 38.
  static final placeholder = RegExp(
    r'[\[\]{}]|\b(?:TODO|TBD|FIXME|XXX)\b|lorem ipsum',
  );

  /// Rule 39.
  static final emoji = RegExp(
    '[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}]',
    unicode: true,
  );
}

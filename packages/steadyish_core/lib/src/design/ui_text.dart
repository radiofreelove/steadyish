/// Every other word in the app's interface.
///
/// `AppCopy` holds the strings the launch plan fixed word for word. These are
/// the rest. Codegen turns both into Swift, so the two apps cannot drift.
/// `{}` marks a blank for [fill].
enum UiText {
  /// Opens the crisis card.
  crisisShort('988'),

  /// Opens the Comfort sheet.
  comfort('Comfort'),

  /// Opens the About sheet.
  about('About'),

  /// Closes a sheet.
  close('Close'),

  /// State of a folded section, for screen readers.
  folded('Folded'),

  /// State of an unfolded section, for screen readers.
  unfolded('Unfolded'),

  /// Takes something back.
  undo('Undo'),

  /// Date line under the page title.
  editionOf('Checked guide from {}'),

  /// Shown until the first download.
  bundledGuide('Showing the guide that came with the app.'),

  /// Retries fetching the guide.
  tryAgain('Try again'),

  /// While the app checks for a newer guide.
  checking('Checking'),

  /// Opens Comfort to clear downloaded audio.
  openComfort('Open Comfort'),

  /// One saved thing was retired.
  retiredOne(
    'Something you saved has closed for good, so it is off your list.',
  ),

  /// Several saved things were retired.
  retiredMany(
    '{} things you saved have closed for good, so they are off your list.',
  ),

  /// Closes a notice.
  gotIt('Got it'),

  /// Under the Lifelines title.
  lifelinesLead(
    'Real programs, the honest catch, and roughly how long applying takes.',
  ),

  /// Section of news cards.
  weeklyDrop("This week's drop"),

  /// Name of a card in the week's deck, for screen readers.
  cardOf('Card {} of {}'),

  /// A card is read, for screen readers.
  cardDone('done'),

  /// Marks a card read.
  markRead('Done with this one'),

  /// Brings read cards back.
  showDropAgain("Show this week's cards"),

  /// Link to a card's source.
  readSource('Read the source'),

  /// Heading over the honest limit.
  skepticNote("Skeptic's note"),

  /// Heading over the program list.
  fieldGuide('Field guide'),

  /// Label for the program search field.
  searchPrograms('Search programs'),

  /// Placeholder inside the program search field.
  searchHint('Search rent, meals, flights'),

  /// Clears the program search field.
  clearSearch('Clear search'),

  /// Filters the field guide to programs currently open.
  openOnly('Open now'),

  /// Filters the field guide to programs currently open, with live count.
  openOnlyCount('Open now ({})'),

  /// Shown when the edition has no confirmed open programs.
  noConfirmedOpen(
    'Live status is not confirmed in this edition. Check each site before applying.',
  ),

  /// Name of the apply-time filter where the choices are a menu.
  applyTime('Time to apply'),

  /// Clears the apply-time filter.
  anyApplyTime('Any time'),

  /// Filters to programs taking 10 minutes or less to apply.
  applyTenMin('10 min or less'),

  /// Filters to programs taking 20 minutes or less to apply.
  applyTwentyMin('20 min or less'),

  /// Clears the category filter.
  allCategories('All'),

  /// A category label with its matching program count.
  categoryCount('{} ({})'),

  /// Name of the filter where the categories are a menu.
  category('Category'),

  /// Heading over the status badge legend.
  statusLegend('What the labels mean'),

  /// Summary above matching programs when one field guide filter is active.
  activeFilterOne('Showing {} of {} programs · 1 filter active'),

  /// Summary above matching programs when multiple field guide filters are active.
  activeFilterMany('Showing {} of {} programs · {} filters active'),

  /// Shown when active filters match no programs.
  noMatchingPrograms('No programs match these filters.'),

  /// Resets all active field guide filters.
  clearFilters('Clear filters'),

  /// Label over what a program is.
  whatItIs('What it actually is'),

  /// Label over eligibility.
  whoQualifies('Who really qualifies'),

  /// Label over the limit.
  theCatch('The catch'),

  /// Time to apply.
  minutesToApply('{} min to apply'),

  /// Unit under a large number of minutes.
  minutesUnit('MIN'),

  /// Unit under a large number of seconds.
  secondsUnit('SEC'),

  /// Unfolds the rest of a program.
  programDetails('What it is and who qualifies'),

  /// When the page was last checked.
  lastChecked('Last checked {}'),

  /// Opens a program's page.
  openSite('Visit their site'),

  /// Saves a program.
  save('Save'),

  /// The program is saved.
  saved('Saved'),

  /// Heading over the local status picker on a saved program.
  lifelineStatus('Your status'),

  /// Heading over the private note field on a saved program.
  lifelineNote('Your note'),

  /// Placeholder inside the private note field on a saved program.
  lifelineNoteHint('Case number, social worker, or deadline'),

  /// Opens a prefilled mail draft to report a closed or broken program.
  reportProgram('Report closed or broken link'),

  /// Title of the saved list.
  savedTitle('Saved programs'),

  /// Name of the status filter in the saved list when shown as a menu.
  savedStatusFilter('Status'),

  /// Opens the saved list.
  openSaved('Saved ({})'),

  /// The saved list is empty.
  savedEmpty('Nothing here yet. Tap Save on a program and it will wait here.'),

  /// Shown in the saved list when a status filter matches nothing.
  noSavedMatchingFilter('No saved programs with this status.'),

  /// Clears the status filter in the saved list.
  showAllSaved('Show all saved'),

  /// Shown when a program is removed inside the saved list.
  removedProgram('Removed {}.'),

  /// Small print above the Resets title.
  noScore('Nothing here keeps score.'),

  /// Under the Resets title.
  resetsLead(
    'Pick the moment you are in. Each one takes one to three minutes.',
  ),

  /// Name of the control where the reset order is a menu.
  resetOrder('Order'),

  /// Shows all resets in guide order.
  resetOrderAll('All'),

  /// Sorts resets shortest first.
  resetOrderShortest('Shortest first'),

  /// Filters resets to two minutes or less.
  resetOrderTwoMinutes('2 min or less'),

  /// Length of a reset.
  seconds('{} seconds'),

  /// Length in minutes.
  minutes('{} min'),

  /// Goes back to the list of moments.
  allResets('All resets'),

  /// Label of the pacer for screen readers.
  pacerLabel('Breathing pacer'),

  /// On the stone before the first breath.
  holdToStart('Hold to start'),

  /// On the stone after the thumb lifts.
  paused('Paused'),

  /// The key that starts the pacer.
  startPacer('Start'),

  /// What that key does, for screen readers.
  startHandsFree('Start without holding'),

  /// Pauses the pacer.
  pausePacer('Pause'),

  /// Goes on after a pause.
  resumePacer('Carry on'),

  /// Starts the pacer over.
  startOver('Start over'),

  /// First inhale.
  breatheIn('Breathe in'),

  /// Second short inhale.
  topUp('A little more'),

  /// Exhale.
  breatheOut('Breathe out'),

  /// Rest.
  rest('Rest'),

  /// Progress through the pattern.
  breathCount('Breath {} of\u00A0{}'),

  /// The pattern is over.
  pacerDone('Done. Steady-ish.'),

  /// Downloads and plays a clip.
  downloadAndPlay('Download and play'),

  /// While a clip downloads.
  downloading('Downloading'),

  /// Cancels an active audio download.
  cancel('Cancel'),

  /// Plays a clip.
  play('Play'),

  /// Pauses a clip.
  pause('Pause'),

  /// How far a clip has played.
  playedOf('{} of {}'),

  /// Accessibility label for the audio seek bar.
  audioProgress('Audio progress'),

  /// Label for built-in device speech playback.
  deviceVoice('Device voice'),

  /// Paragraph progress during device speech playback.
  paragraphOf('Paragraph {} of {}'),

  /// No clip exists yet.
  noRecording('No recording yet. Your device can read this one aloud.'),

  /// The clip could not be fetched.
  audioOffline(
    'The recording did not download. Your device can read it aloud.',
  ),

  /// The clip's hash was wrong.
  audioRejected(
    'The recording did not match its signature, so it was not played. Your device can read it aloud.',
  ),

  /// Audio playback could not start on this device.
  audioUnavailable(
    'Audio could not start right now. Try again when the speaker is free.',
  ),

  /// Tries starting audio again.
  retry('Retry'),

  /// Uses the built-in voice.
  readAloud('Read aloud on this device'),

  /// Heading over the transcript.
  transcript('Every word of it'),

  /// Pins a reset.
  keepOnTop('Keep on top'),

  /// The reset is pinned.
  keptOnTop('Kept on top'),

  /// Link to the cited study.
  seeStudy('See the study'),

  /// Opens the glossary.
  whyItMightHelp('Why this might help'),

  /// Under the Shield title.
  shieldLead(
    'A short list for today, texts for the group chat, and five minutes about anything else.',
  ),

  /// Where the card is kept.
  staysHere('Stays on this device.'),

  /// Saving failed.
  notKept('This device is full, so what you add now will not be saved.'),

  /// Short name of the card for today.
  partToday('Today'),

  /// Short name of the boundary texts.
  partTexts('Texts'),

  /// Empty first line.
  urgentFirst('Something that cannot wait'),

  /// Empty second line.
  urgentSecond('One more, if you must'),

  /// Label of the handed-off line.
  delegateLabel('Hand this one off'),

  /// Empty handed-off line.
  delegateHint('Something somebody else can do'),

  /// Jumps to the errand texts.
  findText('Find a text to send'),

  /// Empty leave-undone line.
  leaveHint('The laundry can wait'),

  /// Clears the card.
  resetTomorrow('Reset for tomorrow'),

  /// The card is cleared.
  cardCleared('Cleared for tomorrow.'),

  /// Heading over the boundary texts.
  textsTitle('Texts you can copy'),

  /// Heading over the blanks card.
  blanksTitle('Blanks'),

  /// Empties every blank at once.
  clearBlanks('Clear blanks'),

  /// Reminds the reader what they delegated on Today.
  fromToday('From Today: {}'),

  /// Label of the recipient blank.
  theirName('Their name'),

  /// Label of the partner blank.
  partnerName("Your partner's name"),

  /// Label of the day blank.
  whichDay('Which day'),

  /// Opens the inline editor on a text card.
  editBeforeSending('Edit before sending'),

  /// Reopens the inline editor when a text card already has custom edits.
  editText('Edit text'),

  /// Exits inline editing while keeping custom edits, or dismisses the keyboard.
  done('Done'),

  /// Discards inline edits and restores the template.
  resetText('Reset text'),

  /// Shown when a text card draft has no text to copy or share.
  emptyDraftNote('Add text before copying or sharing.'),

  /// Copies a text.
  copyText('Copy text'),

  /// Confirms copying a text that still has blanks.
  copyAnyway('Copy anyway'),

  /// The text is on the clipboard.
  copied('Copied'),

  /// Opens the share sheet.
  shareText('Share'),

  /// Confirms sharing a text that still has blanks.
  shareAnyway('Share anyway'),

  /// The text was handed to the share sheet.
  scriptShared('Ready to share.'),

  /// A blank is still empty.
  stillBlank('Still says {}. Fill it in above, or fix it after you paste.'),

  /// A blank is still empty while editing inline.
  stillBlankEditing('Still says {}. Fill it in above or edit here.'),

  /// Heading over the off-topic prompts.
  stillUsTitle('Still us'),

  /// Under that heading.
  stillUsLead('Five minutes off-topic. Medical words are banned.'),

  /// Shows another prompt.
  anotherPrompt('Another one'),

  /// Returns to the previous prompt.
  previousPrompt('Previous'),

  /// Heading over the palettes.
  light('Light'),

  /// Follows the system setting.
  matchDevice('Match this device'),

  /// Heading over the text sizes.
  textSize('Text size'),

  /// Smallest step.
  sizeStandard('Standard'),

  /// Middle step.
  sizeLarger('Larger'),

  /// Largest step.
  sizeLargest('Largest'),

  /// Heading over the thumb setting.
  thumbSide('Thumb side'),

  /// Left thumb.
  leftThumb('Left'),

  /// Right thumb.
  rightThumb('Right'),

  /// Heading over the haptics setting.
  haptics('Haptics'),

  /// Haptics enabled.
  hapticsOn('On'),

  /// Visual pacing without haptics.
  hapticsOff('Visual only'),

  /// Heading over the audio storage.
  downloadedAudio('Downloaded audio'),

  /// Space used by clips.
  audioStorage('{} MB on this device'),

  /// Deletes downloaded clips.
  clearAudio('Clear downloaded audio'),

  /// Nothing to delete.
  noAudio('Nothing downloaded.'),

  /// Why the app exists.
  aboutWhy(
    'Steadyish is for partners in their thirties and forties who got handed a second job nobody applied for. It lists programs that exist, says who they turn away, and keeps the calm-down stuff short.',
  ),

  /// Who writes it.
  aboutMaking(
    'Weekly cards and new scripts are drafted with Google Gemini, then checked against 56 written rules and by two AI models from other companies. The first set of programs, resets and texts was written with Claude and checked against public sources.',
  ),

  /// Where medical questions belong.
  aboutCare(
    'Nothing here is medical advice. Before you two change anything about treatment, ask the care team.',
  ),

  /// Privacy in one breath.
  aboutPrivacy(
    'No account, no ads, no tracking. The app fetches one public file, and a recording when you ask for it. What you save or type stays on this device.',
  ),

  /// Opens the methods page.
  howWeCheck('How things get checked'),

  /// Opens the site.
  visitSite('Visit the website'),

  /// Opens a mail draft.
  writeUs('Write to the editor'),

  /// Shown when no mail app handles the editor address.
  mailFailed('No mail app opened. The address is copied to this device.'),

  /// Copies the editorial email address.
  copyAddress('Copy address'),

  /// Announced when the editorial email address is copied.
  addressCopied('Address copied to this device.'),

  /// Opens Chairside.
  visitChairside('Visit Chairside'),

  /// Version line.
  version('Version {}'),

  /// Credits the typefaces.
  fontCredit(
    'Set in Anybody, Radio Canada and Martian Mono, all under the SIL Open Font License 1.1.',
  ),

  /// Opens the repository.
  readTheCode('Read the source code'),

  /// Always on the crisis card.
  emergency('If someone is in danger right now, call\u00A0911.'),

  /// Calls 911.
  call911('Call 911'),

  /// Shown when the device cannot place a 911 call.
  call911Failed('This device cannot place calls. Dial 911 from a phone.'),

  /// Calls 988.
  call988('Call 988'),

  /// Texts 988.
  text988('Text 988'),

  /// Opens the 988 website.
  open988Site('Open 988lifeline.org'),

  /// Shown when the device cannot place a 988 call.
  call988Failed(
    'This device cannot place calls. 988 is copied, or open 988lifeline.org.',
  ),

  /// Shown when the device cannot send a 988 text.
  text988Failed(
    'This device cannot send texts. 988 is copied, or open 988lifeline.org.',
  ),

  /// Calls the cancer helpline.
  callHelpline('Call 888-793-9355'),

  /// Opens a helpline website.
  openWebsite('Open website'),

  /// Shown when the device cannot place a helpline call.
  callHelplineFailed(
    'This device cannot place calls. {} is copied, or open the website.',
  ),

  /// Why the card is always there.
  crisisOffline('This card is built into the app, so it opens with no signal.'),

  /// Title of the glossary.
  glossaryTitle('Why these might help'),

  /// Under that title.
  glossaryLead(
    'Six ideas with studies behind them, and what those studies cannot tell you.',
  ),

  /// Label over a glossary answer.
  whatStudiesShow('What studies show');

  const UiText(this.text);

  /// The words, with `{}` where a value goes.
  final String text;

  /// Puts [values] into the blanks, in order.
  String fill(List<Object> values) {
    final parts = text.split('{}');
    if (parts.length != values.length + 1) {
      throw ArgumentError.value(values, 'values', '$name has other blanks');
    }
    final out = StringBuffer(parts.first);
    for (var i = 0; i < values.length; i++) {
      out
        ..write(values[i])
        ..write(parts[i + 1]);
    }
    return out.toString();
  }
}

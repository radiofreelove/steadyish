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

  /// Clears the category filter.
  allCategories('All'),

  /// Name of the filter where the categories are a menu.
  category('Category'),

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

  /// Title of the saved list.
  savedTitle('Saved programs'),

  /// Opens the saved list.
  openSaved('Saved ({})'),

  /// The saved list is empty.
  savedEmpty('Nothing here yet. Tap Save on a program and it will wait here.'),

  /// Small print above the Resets title.
  noScore('Nothing here keeps score.'),

  /// Under the Resets title.
  resetsLead(
    'Pick the moment you are in. Each one takes one to three minutes.',
  ),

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

  /// Plays a clip.
  play('Play'),

  /// Pauses a clip.
  pause('Pause'),

  /// How far a clip has played.
  playedOf('{} of {}'),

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

  /// Label of the recipient blank.
  theirName('Their name'),

  /// Label of the partner blank.
  partnerName("Your partner's name"),

  /// Label of the day blank.
  whichDay('Which day'),

  /// Copies a text.
  copyText('Copy text'),

  /// The text is on the clipboard.
  copied('Copied'),

  /// Opens the share sheet.
  shareText('Share'),

  /// A blank is still empty.
  stillBlank('Still says {}. Fill it in above, or fix it after you paste.'),

  /// Heading over the off-topic prompts.
  stillUsTitle('Still us'),

  /// Under that heading.
  stillUsLead('Five minutes off-topic. Medical words are banned.'),

  /// Shows another prompt.
  anotherPrompt('Another one'),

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

  /// Heading over the audio storage.
  downloadedAudio('Downloaded audio'),

  /// Space used by clips.
  audioStorage('{} MB on this device'),

  /// Deletes downloaded clips.
  clearAudio('Clear downloaded audio'),

  /// Nothing to delete.
  noAudio('Nothing downloaded.'),

  /// Heading over local backup and clear controls.
  deviceData('Your data on this device'),

  /// Explains what stays on this device and why to export before switching phones.
  deviceDataLead(
    'Saved programs, pinned resets, Today notes, and text names stay only on this device. Export a copy before switching phones.',
  ),

  /// Exports a local backup file.
  exportBackup('Export backup'),

  /// Imports a local backup file.
  importBackup('Import backup'),

  /// Clears saved personal data on this device.
  clearSavedData('Clear saved data'),

  /// Explains that clearing removes saved items without uninstalling.
  clearSavedDataNote(
    'Removes saved items on this phone without deleting the app.',
  ),

  /// Title of the clear-data confirmation dialog.
  clearDataConfirmTitle('Clear saved data on this device?'),

  /// Message of the clear-data confirmation dialog.
  clearDataConfirmMessage(
    'This removes your saved programs, pinned resets, Today notes, and text names from this device. Comfort settings and downloaded audio stay.',
  ),

  /// Cancels a confirmation dialog.
  cancel('Cancel'),

  /// Shown after exporting a backup file.
  backupExported('Backup saved.'),

  /// Shown after importing a backup file.
  backupImported('Backup imported.'),

  /// Shown after clearing saved data.
  savedDataCleared('Saved data cleared.'),

  /// Shown when exporting a backup fails.
  backupExportFailed('Could not export the backup.'),

  /// Shown when importing a backup fails.
  backupImportFailed('That file is not a valid Steadyish backup.'),

  /// Shown when clearing saved data fails.
  clearDataFailed('Could not clear saved data.'),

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

  /// Calls 988.
  call988('Call 988'),

  /// Texts 988.
  text988('Text 988'),

  /// Calls the cancer helpline.
  callHelpline('Call 888-793-9355'),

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

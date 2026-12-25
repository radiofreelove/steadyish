# 0013: Where the build differs from the plan

Status: accepted

Date: 2026-12-24

## Context

Steadyish was built from a launch plan of about 1,700 lines, written before any code existed. Some of its details turned out to be wrong, and many were left open on purpose. The plan asked the builder to decide such things and to write them down here.

## Decision

The eight constraints in [CLAUDE.md](../../CLAUDE.md) stand unchanged. Where a detail got in their way, the smaller change won.

### The design

The plan suggested a field notebook on warm paper. The build has painted levels, for the reasons in [decision 6](0006-modern-2027-design-system.md). These details came with it:

- 988, Comfort and About share a tray at the top of every page, and it stays there while the page scrolls. The row costs 64 points of height. Among the tabs, 988 looked like a fourth part of the app, and nobody should have to scroll back up to find it.
- The painted name of a page may be larger than the 56 points at which headlines stop. It is made from the width of the page, so it cannot run off the edge.
- When a word does not fit, its letters get narrower first and smaller second. At large text sizes a heading goes down to 70 percent of its width before it takes another line.
- An open reset puts the tabs away and has one key below the stone for starting and pausing. The way back is at the top.
- With Reduce Motion the stone goes straight to the end of each part of a breath and stays there. A bar with one field for each part shows how far along you are.
- When a download failed or a guide was refused, the app says so in reading size below the first sentence of the page. The small print at the top is only for good news.
- The keyboard and the menus follow the wall and not the clock. On Resets and Shield they are dark by day as well.
- The plan's sentence "Follow the pacing ring slowly" stays word for word, although the pacer is a stone with steps now. VoiceOver says it on devices that cannot pulse.
- The icon is drawn by code from the shape of the stone. Apple's tinted version is gray on black, because iOS adds the color, and a browser tab gets half of the steps, because more would turn to mush.

### Facts and texts

| The plan | The build | Why |
| --- | --- | --- |
| Five skeptic notes on resets | Reworded | The study behind each note does not say what the note said. One trial compared two treatments for sleep over weeks and did not test a single evening. |
| "Five-year survival medians" | "Survival numbers" | A five-year figure is a rate and has no median |
| 12 breaths for the reset about scan results | 15 | Twelve end half a minute before the promised three minutes are over |
| Epic Experience takes caregivers to camp | Only to local day events | Their own pages limit the week-long camps to people with a diagnosis |
| PAF and PAN are two charities | Two cards that say they merged in 2026 | Readers know both names, and the money now comes from one place |
| Culinary Care delivers to infusion days and homes | Only Chicago and Dallas, only during chemo, at the hospital | Their own pages |
| A Saturday "in two years" | A Saturday | A date in the future can hurt somebody who has a bad prognosis |
| `[Name]` for two different people in one text | The first one became "Hey all" | One blank would have filled both |
| `[Friend]` as a blank | Not used | Rule 56 allows three blanks, and this was a fourth |
| Links only to `.org` and `.gov` | One `.com` | Take Them A Meal lives there |

### Money and models

| The plan | The build | Why |
| --- | --- | --- |
| Any answer in the 400s costs nothing | 408 and 499 keep their worst case | Both can arrive after the work was billed |
| One bit rate for all clips, up to 260 seconds and 1.5 MB | A lower one from about three minutes on | At the planned rate a clip reaches the size limit near 180 seconds |
| PubMed's publication type `erratum` | `published erratum` | The first one does not exist there, so it filtered nothing |
| After a leaked key: update the app, then change the secret | Change the secret first | Every app already trusts the second key, so readers keep getting guides while Apple reviews |

### The app

| The plan | The build | Why |
| --- | --- | --- |
| Speech that mixes with other audio | It does not mix | An app that mixes gets no controls on the lock screen, and those are the reason to allow audio in the background |
| A subtle sound where there is no haptic motor | No sound. VoiceOver speaks each breath, and the spoken version is the sound. | A chime in a waiting room is what our readers left other apps for |
| All button text grows 3.1 times | Dock labels stop at 20 points and show a large preview while you hold them | Three tabs have to fit next to each other on 320 points. Apple's tab bars do the same. |
| A fallback for Reduce Transparency | Nothing to change, because every surface is solid | Fewer looks to test, and better contrast |
| StoreKit among the frameworks | Not used | There is nothing to buy, and we do not ask for stars |
| Age rating 12+ or 16+ | 13+ expected | Apple's list no longer has 12+ |
| An app of about 4.5 MB | A check that stops at 8 MB | The limit should catch a mistake and not a font |

### The website

| The plan | The build | Why |
| --- | --- | --- |
| "Source-checked by code and cross-family AI audit" as a footer | Only under the weekly cards | No model audits the other pages |
| Open and Waitlist marks in the demonstration | The real status of each program | A sample would be a claim |
| A model of a phone with a preview of the app | The programs, the pacer and the texts themselves, on three painted levels | The owner wanted a page that stands on its own feet, and a picture of an app helps nobody at 2 in the morning |
| A moving preview of the breath for everybody | With less motion the stone holds still, and the words and the count keep time | A pacer that does nothing is no help, and a word that changes is no motion |

### Running it

| The plan | The build | Why |
| --- | --- | --- |
| The engine as a compiled program | `dart run` | One step less, and a run spends its time waiting for other computers anyway |
| Security reports to `editorial@` | `security@` | The mailbox exists |
| Xcode 27 before April 2027 | When Apple names a date | Apple's page had none on December 24, 2026 |
| Four commands less | `migrate`, `publish-edition`, `fetch-edition` and `draft-reset` | The workflows and the website need the first three |

### Choices the plan left open

What the app does:

- "Reset for tomorrow" can be undone, a retired program leaves with a notice, favorites come first, and paused programs come last.
- The pacer and the voice pause each other. The voice also stops when headphones are unplugged and when VoiceOver moves.
- Copied texts stay on the device and do not travel to a Mac, because they can contain a name.
- About asks readers to take questions about treatment to the care team, as Apple's guideline 1.4.1 wants.
- In the App Store it is listed under Lifestyle and Reference. The health categories ask whether an app is a medical device.
- File dates and system uptime are never read, so Apple's privacy file needs only one reason.
- Unknown fields in the guide are skipped. An unknown status or category refuses the whole guide, so a new one needs a new version of the format.

What readers get to see:

- All 24 programs ship as "Verify on site". Nobody could open their pages from the build machine, so the first live sweep and a person have to confirm them. The minutes on each card are our own estimate.
- A program counts as open only when its page invites applications. "Closed" beats "waitlist", and "waitlist" beats "open". A blocked page keeps the last answer for 21 days.
- Eight stories are sorted in a run, two cards may go live, and a card stays for seven days.
- An audit has to quote at least four words from the source, and our own code looks them up.
- A retracted study takes its card down at once. A reset stays up and opens an issue, because a person has to find a better study.
- A quarantined card stays quarantined. A trial card can be put on show by hand.
- The Cancer Support Helpline appears with its weekday hours, so nobody calls it at night.
- The website says that the trial has not run yet, until it has.
- On the website one click selects a text, because copying needs JavaScript. The light switch forgets its position from page to page for the same reason.
- The headline of the website is "Got a minute?". The first idea was "How long have you got?", until it became clear in what other room these readers have heard that question.

What keeps it safe:

- The config does not load when a price in it differs from the price in the code. Nobody can count too little by editing a file.
- Requests that carry a key refuse every redirect.
- Logs contain names and numbers and never a text.
- Jobs that hold a key use no cache.
- Pictures from the Mac also travel in the log, so a maintainer without a Mac can look at them.
- Documentation may break the rules about medical words, because it has to say what the app refuses to do.
- The authorship of the first texts is disclosed as Claude, without a version.

## Consequences

When the plan and this page disagree, this page and the code are right. A maintainer who finds a new difference adds a row here, or writes a new decision when it is a large one.

Many of these calls are matters of taste and easy to undo. Three deserve a second look after the launch: the strict test for open programs, which may leave too many cards at "Verify on site", the two cards for one merged charity, and the dock labels that stop growing.

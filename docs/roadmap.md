# Roadmap

The build has eight phases. Each one had to prove something before the next one started. Phases 0 to 3 and 5 are code, and tests cover all of it. The rest needs the live services, a phone in a hand, or Apple.

Current test results are on the [Actions page](https://github.com/radiofreelove/steadyish/actions). Workflows that need a key run only on `main`, so the "Live" column starts after the first merge.

| Phase | Built and tested | Live |
| --- | --- | --- |
| 0. Foundation | Workspace, strict analysis, documentation, ten checks | "Test every service once" passes, and the wiki holds 16 pages |
| 1. Design and core | Four palettes, three fonts, the wire format, 56 rules with a passing and a failing case each, spending math, haptics | Nothing |
| 2. Website | Nine routes without JavaScript, and an uploader in Dart | The site answers with every security header, and only the preview asks search engines to stay away |
| 3. Engine | Sources, watchdog, writer, auditors, voice, signing, publishing, and a stop at every cap | Covered by phase 4 |
| 4. Trial run | Nothing | All 24 programs looked at, 12 recordings heard, 15 cards read by a person |
| 5. Apps | The iPhone and iPad app, and its test twin | A walk through TestFlight on a real iPhone and iPad |
| 6. App Store | Listing, review notes, privacy manifest, release workflow | Apple says yes |
| 7. Handoff | Runbooks and three skills | The first month under a new maintainer |

## What is left, in order

1. Merge the first pull request. The website and the wiki publish themselves.
2. Run "Bootstrap audio" with "Test every service once". It costs less than a cent.
3. Run "Grant watchdog" once, and compare all 24 labels with the programs' own pages.
4. Run "Bootstrap audio" with "Print the price", then "Record the next three clips" four times. All twelve cost about $0.64.
5. Let "Weekly Drop" run in trial mode until 15 cards exist. Nothing goes out while `AUTOPUBLISH_ENABLED` is off.
6. A person listens to the 12 recordings and reads the 15 cards against the six questions below.
7. Print the score on [the methodology page](https://readsteadyish.com/methodology#trial) and in the wiki, whatever it is.
8. Set `AUTOPUBLISH_ENABLED` to `true`.
9. Send a build to TestFlight and walk through it with [the list for a real device](app-store.md#what-only-a-real-device-can-show).
10. Submit to the App Store, and put its address into `config/site.json` once the app is there.

## The six questions of the trial run

A card or a recording passes only with six times yes.

1. Is every fact in the source?
2. Does it name a real limit?
3. Is it free of woo and toxic positivity?
4. Is it free of medical and therapy claims?
5. Does it sound like a calm, dry friend?
6. Does the link work?

The trial succeeds when all 24 labels are right, all 12 recordings and all 15 cards pass, and the signature check in [Verify an edition](verify-an-edition.md) works on the live files.

## Dates to keep in mind

| When | What |
| --- | --- |
| January 1, 2027 | Google's price for recordings doubles. The ledger already uses the new one. |
| Spring 2027 | Apple may ask for Xcode 27. It has asked for Xcode 26 since April 28, 2026, and [its page](https://developer.apple.com/support/upcoming-requirements/) named no new date when we read it on December 24, 2026. |
| December 2027 | `security.txt` expires, and the signing key moves from `2027-01` to `2027-02`. |

## Ideas that need an owner's yes

Spanish, a guide for another country, a widget, and a page that prints the crisis card. None of them has a date. An Android app, accounts and a chat are [not ideas we are collecting](../CONTRIBUTING.md#what-we-will-not-accept).

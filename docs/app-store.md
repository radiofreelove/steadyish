# App Store

The texts for the store are in [`config/app_store_listing.json`](../config/app_store_listing.json): name, subtitle, keywords, description and the notes for the reviewer. A check compares their length with Apple's limits on every change. Copy them into App Store Connect as they are.

Apple's rules on this page were read on December 24, 2026.

## Settings for the first submission

| Field | Value | Why |
| --- | --- | --- |
| Bundle id | `com.readsteadyish.app` | Fixed. It cannot change after the first upload. |
| Category | Lifestyle, then Reference | Steadyish teaches and points. It measures nothing. |
| Price | Free, United States | The programs are American. |
| App privacy | Data Not Collected | [Nothing leaves the device](privacy-and-security.md#what-we-tell-apple) |
| Encryption | No | The app only verifies signatures and hashes. `ITSAppUsesNonExemptEncryption` is already `false`. |
| Support, marketing and privacy pages | In the listing file | All three exist on the website. |

Two answers need care:

- Age rating. Answer yes to health or wellness topics, and "infrequent" to medical or treatment information, because the cards summarize studies about caregivers. Apple's [list of ratings](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/) turns that into 13+.
- Medical device. Apple asks this of every app in Health & Fitness or Medical, and of apps with frequent medical information ([the rule](https://developer.apple.com/help/app-store-connect/manage-app-information/declare-regulated-medical-device-status/)). In Lifestyle the question should not come up. If it does, the answer is no.

Apple also has voluntary accessibility labels. Leave them empty until people who use VoiceOver and the like have tried the app, as [the accessibility page](accessibility.md#what-we-have-not-done) explains.

## What a reviewer may ask

The numbers refer to the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/), last updated by Apple on October 16, 2026.

| Guideline | The worry | Our answer |
| --- | --- | --- |
| 1.4.1 Medical apps | Is this therapy or treatment? | It is educational. No diagnosis, no scores, a study behind every reset, a reminder to ask the care team, and a crisis card that works offline. |
| 1.2 User content | Is there a chat, or AI that answers? | Everything is read-only and the same for everybody. No text field leads to a model. |
| 2.5.4 Background modes | Why `audio`? | A recording that somebody started goes on with the screen locked. Haptics stop. |
| 2.5.19 Hidden features | Can it change after review? | The weekly file holds content only. There are no remote switches. |
| 4.2 Minimum functionality | Is it a list of links? | Core Haptics, verified offline content, lock screen audio with full text, a card for the day, and texts filled in on the device. |
| 5.1.1 and 5.1.2(i) Privacy and AI | Who gets the data? | Nobody. Models work on our server, on public articles and our own scripts, before anything is published. |

If a reviewer rejects the app, answer in App Store Connect with the matching row and a link to [the methodology page](https://readsteadyish.com/methodology). Change the app only when the reviewer is right.

## Screenshots

Every full test run makes ten pictures from the real app: `testTenScreenshots` in `ios/SteadyishUITests`. Apple wants a set for the 6.9-inch iPhone and one for the 13-inch iPad, and scales them for smaller devices. The iPhone 17 Pro Max and the iPad Pro 13-inch in our test matrix have those sizes. Open the latest "iOS" run on `main` and download the artifacts called "screens".

## Sending a build

1. On App Store Connect, create the app with the bundle id and the name from the listing.
2. Under Users and Access, Integrations, create a key with the role Admin. A key with a lower role also needs permission for certificates, because Apple signs the build for us.
3. Put four secrets into the GitHub environment `ios-release`: `APP_STORE_CONNECT_API_KEY` (the text of the `.p8` file), `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` and `APPLE_TEAM_ID`.
4. Run the workflow "iOS" on `main` with the box for TestFlight ticked. It repeats every test, checks the archive and uploads it.
5. Try the build on a phone with the list below.
6. Fill in the texts and screenshots, and submit.
7. When the app is live, put its address into `app_store_url` in `config/site.json`. The website then offers the app.

For a later version, raise `MARKETING_VERSION` in `ios/project.yml` and write `whats_new` for readers: what is different and what was wrong before.

## What only a real device can show

Simulators cannot pulse, and build machines have no speaker. Before each release, one person takes ten minutes with an iPhone:

- Hold the stone for three breaths with the mute switch on. The pulses should rise and fade. A buzz means that something is wrong.
- Lift the thumb. It stops at once.
- Play a recording, lock the phone, and use the buttons on the lock screen.
- Let somebody call while it plays. It pauses and waits.
- Turn on VoiceOver and play a recording. Moving to another button pauses it.
- Turn on airplane mode and open the app. The guide, the texts and the crisis card are there.
- Set the largest text size and read one program card to the end.

## Xcode and iOS versions

Apple has required Xcode 26 or later for uploads since April 28, 2026 and has not published a date for Xcode 27 ([upcoming requirements](https://developer.apple.com/support/upcoming-requirements/)). In past years the change came in April. The plan is to move before April 2027: raise `xcodeVersion` in `ios/project.yml` and the runner in the workflow, run all screens, and look at the pictures.

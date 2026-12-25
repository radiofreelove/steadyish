# Reader app

The app is written in Swift 6 and SwiftUI for iPhone and iPad, from iOS 17 on. It contains no code from anyone but Apple and us, and it stays under 8 MB.

## What is where

| Folder in `ios/Steadyish` | What it holds |
| --- | --- |
| `Generated` | Everything that Dart wrote: types, limits, colors, texts, keys |
| `Core` | The logic that has a twin in Dart: decoding, signatures, app state, the pacer's timing, layout rules, filling in texts |
| `Services` | Everything that touches the device: network, files, motor, sound |
| `App` | The one model that connects the two, and the start |
| `Theme` | Paint, lettering, surfaces and keys |
| `Views` | The three parts, the open reset with its stone, the dock and the tray, and the five sheets |
| `Resources` | The icon, Apple's privacy file and the guide that ships with the app |

`Core` has no imports beyond Foundation and CryptoKit, so it can be compiled and tested without a phone. The Xcode project itself is not in the repository. XcodeGen makes it from `ios/project.yml`.

## What happens at the start

1. The app shows the newest guide it has: the last download if it still passes every check, or else the one that came with the app. The first start needs no connection.
2. If that copy is older than 6 hours, it asks for a new one in the background.
3. A new guide goes through five checks in this order: format, key, signature, contents, age. Nothing inside is read until the signature has passed.
4. A guide that is older than the last one shown is refused.
5. Fields that this version does not know are skipped, so an old app can read a guide with something new in it.

The app never asks for a notification, a location or contacts.

## What the reader sees

Three pages with walls of their own color: Lifelines, Resets and Shield. The dock with the three tabs floats over the bottom of a page, and on an iPad or a phone lying on its side it stands at the edge. It holds the tabs and nothing else.

A small tray at the top holds 988, Comfort and About. It stays there while the page scrolls. 988 opens the crisis card, which is part of the app and needs no signal, and it is also on every sheet that lies over a page.

Opening a reset puts the tabs away. The stone gets the page, the way back is at the top, and one key below the stone starts and pauses it for a free hand.

What a reader saves or types is one small file on the device. [Privacy and security](privacy-and-security.md#what-stays-on-the-device) says how it is protected.

## Hardware behind protocols

A simulator cannot pulse, and a build machine has no speaker. `HapticMotor` and `SoundSystem` are small protocols with one real version each. Tests hand in a stand-in that writes down what it was asked to do.

## Tests

| Tests | What they cover |
| --- | --- |
| `SteadyishCoreParityTests.swift` and `DesignParityTests.swift` in `SteadyishTests` | The shared cases from `test_vectors/`, which Dart has to pass too |
| The rest of `SteadyishTests` | Downloads and what gets refused, files on the device, the pacer, the player, the hardware protocols, the contents of the finished app |
| `SteadyishUITests` | Eleven walks a reader might take, three accessibility passes over every screen, and the ten store pictures |

GitHub runs them on `macos-26` with Xcode 26. A push to a `claude/*` branch runs the unit tests and one walk on an iPhone 17. A pull request that touches the app adds a full walk on four screens: two iPhones, a 13-inch iPad and a window of 320 x 568 points. `tool/ios_scope.sh` decides, so a change to a document costs no Mac time.

After every run the log prints each failure and a small copy of each picture. To look at the pictures:

```bash
gh run view RUN_ID --log > run.log
python3 tool/ios_report.py --pictures-from run.log pictures
```

UI tests use switches such as a fixed window size. They exist only in debug builds, and `tool/ios_release_check.sh` searches the release build for them on every run.

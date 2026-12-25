# 0003: A native app, and a Flutter twin to test it on Linux

Status: accepted

Date: 2026-12-24

## Context

The app has to feel right under a thumb, speak with VoiceOver, and play a recording with the screen locked. Apple's own frameworks do these things best. But the agents that build and maintain it work on Linux, and a full run on a Mac takes most of an hour.

## Decision

`ios/Steadyish` is a native app in Swift 6 and SwiftUI for iPhone and iPad, iOS 17 and later, with no third-party package. It is thin: colors, texts, limits and layout rules are generated from Dart.

`apps/steadyish_flutter` draws the same screens from the same colors, texts and layout rules. It exists for tests: seven screen sizes, five text sizes, four palettes, in about a minute on Linux. It never ships.

GitHub's Mac runner builds the real app, runs its unit tests, and walks through it like a reader would.

## What else we looked at

Shipping Flutter. One code base would be less work. It adds several megabytes and a rendering engine to an app that is mostly text, and it stands between us and Apple's accessibility features.

Only Swift, without a twin. Every mistake in a layout would need a Mac to find.

## Consequences

Two versions of each screen have to agree. The shared rules keep sizes and words the same, and pictures of the twin are compared with approved ones, but a person still has to look at both now and then. Haptics and sound cannot be tested on any machine we have, so a real iPhone stays part of every release.

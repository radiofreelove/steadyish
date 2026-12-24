# 0001: One Dart workspace for the logic

Status: accepted

Date: 2026-12-24

## Context

The same facts and limits are needed in five places: the tool that publishes the guide, the website, the iPhone app, its test twin, and the tests. If a word limit or a color is written down five times, one of the copies is wrong after a month. The first builder works on Linux and has no Mac.

## Decision

All logic lives in `packages/steadyish_core`, in plain Dart 3.14 without network access. The engine, the website and the twin import it. They are members of one pub workspace, with one `pubspec.lock` at the root.

Swift cannot import Dart, so the engine writes `ios/Steadyish/Generated/SteadyishContract.swift` and CSS for the website from the same sources ([the pipeline](../design-token-pipeline.md)). Behavior that has to match, such as checking a signature or filling a name into a text, is written twice, and both versions read the same cases from `test_vectors/`.

## What else we looked at

Four separate packages with their own lock files. Versions would drift, and a change to the core would need four updates.

Dart inside the iOS app. That means shipping Flutter, which [decision 3](0003-native-swiftui-plus-flutter-harness.md) rules out.

## Consequences

One command tests everything, and one update from Dependabot covers all four members. In return every package has to agree on one version of each dependency. That is why the website uses Jaspr without its code generator, `jaspr_builder`: the generator and the current `test` package want different versions of `analyzer`.

If a second platform ever needs the logic, the core is ready for it.

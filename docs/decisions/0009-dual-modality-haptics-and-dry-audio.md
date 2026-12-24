# 0009: A pacer for the thumb and a dry voice for the ear

Status: accepted

Date: 2026-12-24

## Context

A reader in a waiting room cannot play sound. One in the car does not want to look at a screen. Meditation recordings tend to come with a whisper and a chime, and both make our readers leave.

## Decision

Every reset works in two ways that do not need each other.

The Pocket Stone paces breathing with Core Haptics. It is silent, works with the mute switch on, and stops when the app leaves the screen. Patterns are gentle by rule 50: no fast pulses and no strong ones for long.

The spoken version is recorded once by `gemini-3.8-flash-tts` in one dry voice, leveled to -16 LUFS, and served as a file. It keeps playing with the screen locked. Its full text is on the screen. When there is no recording, or no connection, the device reads the text.

The two pause each other. A pacer in the hand and a voice with a different rhythm would be worse than either.

[Audio and haptics](../audio-and-haptics.md) has the numbers.

## What else we looked at

Generating speech on demand. It costs money for each reader, sends a request that says what somebody is listening to, and cannot be checked before it is heard.

A human voice. It would be better, and every new reset would wait for a studio.

Only the voice of the device. It works, and it stays as the fallback. It is hard to listen to for three minutes.

Mixing with other audio, as the launch plan suggested. Then iOS does not show controls on the lock screen, and those are the reason to allow audio in the background at all.

## Consequences

The voice is synthetic, and we say so wherever it can be heard. iPads have no motor for haptics, so they show the pacer on screen. No simulator can feel a pulse or hear a voice, so protocols stand in for the hardware in tests, and a person checks both on a real phone.

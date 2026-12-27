# Audio and haptics

A reset comes in two forms. The Pocket Stone paces your breath against your thumb and makes no sound. The spoken version is a dry voice that explains why the thing may work. You can use either one alone. The reasons are in [decision 9](decisions/0009-dual-modality-haptics-and-dry-audio.md).

## The Pocket Stone

It is the large stone in the middle of an open reset, a soft block with seven steps cut into it. While a thumb rests on it, the phone pulses with the breath: stronger as you breathe in, fading as you breathe out, still while you rest. A soft tap marks each change of direction. Lift the thumb and it stops.

The eyes can follow the same rhythm. The steps rise and turn warm as the air comes in and sink back as it goes out, and below them stands what to do right now, in letters you can read from the passenger seat. So it also paces on an iPad, which has nothing to pulse with.

People who cannot or would rather not hold a thumb down can start it with the key below the stone. The same key pauses it.

| Setting | Allowed range | In our 12 resets |
| --- | --- | --- |
| Breaths | 3 to 24 | 6 to 15 |
| Breathing in | 500 to 8,000 ms | 2 to 4 seconds |
| A second, short breath in | None, or 500 to 8,000 ms | 1 second, in four resets |
| Breathing out | 500 to 8,000 ms | 6 or 7 seconds |
| Rest | 500 to 8,000 ms | 1 to 3 seconds |
| Strength at the peak | 200 to 850 thousandths | 360 to 650 |

The way out is played at 60 percent of the strength of the way in. These numbers and the shape of each curve come from [`config/design_tokens.json`](../config/design_tokens.json), and the patterns come from [`config/resets_seed.json`](../config/resets_seed.json). Rule 50 checks every pattern, and a test of the resets checks that all breaths together take as long as the reset promises, give or take six seconds.

One clock drives the stone, the words and the motor. When the phone has no motor, or iOS takes it away for a call, the stone and the words go on. After a break the pacer starts again at the beginning of a breath.

`TapticMotor` plays the pattern with Core Haptics. It is set to haptics only, so it works with the mute switch on and leaves music alone. It stops when the app leaves the screen. You can turn haptics off in Comfort and still follow the stone visually.

## The spoken version

Each reset has a script of 120 to 450 words. Google's `gemini-3.8-flash-tts` reads it once, on the build server, in the voice Charon. The direction is in [`config/ai_models.json`](../config/ai_models.json): "warm, dry, grounded podcast host speaking quietly to a smart 40-year-old friend", without spa whispering and without cheerleading. It travels as `speech_metadata`, apart from the words, so it can never be read out.

What happens to a take:

1. The engine checks that the reply is a complete WAV file.
2. `ffmpeg` brings it to -16 LUFS with peaks below -1.5 dBTP and turns it into a mono AAC file at 48 kHz and 64 kbit/s, with the index in front and without tags. If the result is larger than 1.5 MB, it gets a slightly lower rate.
3. The length has to fit the words: 100 to 200 words a minute, plus up to four seconds of quiet between paragraphs. A take outside that range was cut off or padded, and it is thrown away.
4. The file is named after its SHA-256 hash and listed in the signed guide with its size.

A two-minute file is about 1 MB. The app downloads it when a reader presses play for the first time, checks the hash and keeps it.

The same words are always on screen, one paragraph at a time. When there is no recording, or no connection, the device reads the text with its own voice.

## What the sound does, and what stops it

| Event | What happens |
| --- | --- |
| The mute switch is on | It plays, because somebody pressed play. |
| The screen locks or the app goes to the background | It keeps playing, with title and controls on the lock screen. |
| Other music is playing | The music pauses, and it comes back when we are done. |
| A call or an alarm | We pause and wait for a person to go on. |
| Headphones come out | We pause. |
| VoiceOver starts, or moves to something else | We pause, so two voices never talk at once. |

Apple's guideline 2.5.4 allows background audio only for its purpose. The app declares that one mode, `audio`, and uses it only for a recording that a reader started. Haptics stop in the background.

The session does not mix with other apps, because iOS gives lock screen controls only to sessions that do not mix.

## How it is tested

Simulators have no motor and build machines have no speaker, so both sit behind small protocols. The tests check the exact pattern sent to the motor, that a file with a wrong hash never plays, and that calls and VoiceOver pause the sound. The Dart tests run the real `ffmpeg` on a made-up take.

How it feels in a hand and how it sounds in a car can only be judged [on a real phone](app-store.md#what-only-a-real-device-can-show).

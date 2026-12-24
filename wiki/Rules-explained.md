56 rules decide whether you see a sentence. They are ordinary code, they never ask a model, and every one has a test that passes and a test that fails.

## Try them

Our tests run every sentence in this table. If a rule changes and an answer is no longer true, the change is refused.

| The sentence | The answer |
| --- | --- |
| Battery at four percent, parking stub in your teeth. | Passes |
| This oil is a miracle cure. | Stopped by rule 23 |
| Flush the toxins out with alkaline water. | Stopped by rule 24 |
| Everything happens for a reason. | Stopped by rule 25 |
| Your cancer journey is a gift. | Stopped by rules 25 and 27 |
| You are such a brave caregiver. | Stopped by rule 26 |
| Put on your own oxygen mask first. | Stopped by rule 27 |
| The flight attendant is right: put your own oxygen mask on first in a cabin. | Passes |
| Caring for an elderly loved one takes patience. | Stopped by rule 28 |
| Medicare Part D rarely applies if you are under 65. | Passes |
| Skip tonight's dose if you are tired. | Stopped by rule 29 |
| Ask the pharmacist what to do about a missed dose. | Passes |
| This cures anxiety. | Stopped by rule 30 |
| This does not treat depression, and it does not replace therapy. | Passes |
| If you think about suicide, take a walk. | Stopped by rule 31 |
| If you think about suicide, call or text 988. | Passes |
| A breakthrough in caregiver sleep. | Stopped by rule 32 |
| Breakthrough pain at night is worth a call to the team. | Passes |
| This app is a game changer. | Stopped by rule 33 |
| A revolutionary way to breathe. | Stopped by rule 34 |
| You can do this! | Stopped by rule 35 |
| It works — mostly. | Stopped by rule 36 |
| Say “no” today. | Stopped by rule 37 |
| Call [name of hospital] today. | Stopped by rule 38 |
| Good job today 🎉 | Stopped by rule 39 |
| Badge unlocked. Keep your streak. | Stopped by rule 40 |
| Stay strong, warrior! | Stopped by rules 25, 26 and 35 |

To check a sentence of your own, get the code and run:

```bash
dart run steadyish_engine check-sentence "Your sentence."
```

The rules are blunt. They stop some harmless sentences and miss some clever ones. If a sentence in Steadyish made you roll your eyes, [send it to us](https://github.com/radiofreelove/steadyish/issues/new?template=tone_or_woo_flag.yml).

## Before anything is written

These run on every story before a model sees it.

| Rule | What it does |
| --- | --- |
| 1 | Skips errata, corrections and retraction notices. |
| 2 | Skips press releases and newswire copy. |
| 3 | Skips supplements and alternative cures. |
| 4 | Skips affiliate links, sponsored posts and sales pitches. |
| 5 | Skips incidence and mortality statistics that offer caregivers nothing to do. |
| 6 | Skips studies done only in animals or cells. |
| 7 | Skips pages that show a teaser instead of the text. |
| 8 | Skips studies older than 45 days, reviews older than 90 and policy news older than 30. |
| 9 | Skips items dated in the future. |
| 10 | Skips links seen before. |
| 11 | Skips studies seen before under another link. |
| 12 | Skips retracted papers and programs that are closed. |

## Shape and length

These run on cards, programs and resets.

| Rule | What it does |
| --- | --- |
| 13 | Every field must have something in it. |
| 14 | Every link must be plain https. |
| 15 | A card must link to the exact page it was written from. |
| 16 | Weekly Drop cards stay short enough to read in 90 seconds. |
| 17 | Lifeline cards stay short. |
| 18 | Spoken resets run 120 to 450 words. |
| 19 | Each card has two or three takeaways. |
| 20 | Body text stays at or below a ninth-grade reading level. |
| 21 | Every program and card must state a real limit. |
| 22 | The daily card holds two urgent items, one handoff and one thing to drop. |

## Tone and safety

These run on nearly everything, including this page. The examples below show them at work.

| Rule | What it does |
| --- | --- |
| 23 | No miracle cures. |
| 24 | No manifesting, energy fields, toxins or alkaline diets. |
| 25 | No telling people that this happened for a reason. |
| 26 | No heroes, warriors or battles. |
| 27 | No bubble baths or oxygen masks. |
| 28 | No advice that assumes everyone involved is over 65. |
| 29 | No instructions about medicine or treatment. |
| 30 | No claims to treat, diagnose or replace therapy. |
| 31 | Any mention of suicide or crisis must carry 988. |
| 32 | No breakthroughs, except clinical terms such as breakthrough pain. |
| 33 | No game changers. |
| 34 | Nothing is revolutionary. |
| 35 | No exclamation marks. |
| 36 | No en dashes or em dashes. |
| 37 | Straight quotes only. |
| 38 | No leftover brackets, braces or to-do notes. |
| 39 | No emoji. |
| 40 | No streaks, badges or guilt. |

## Facts and numbers

These compare a draft with its source.

| Rule | What it does |
| --- | --- |
| 41 | Every number must appear in the source. |
| 42 | Nothing is free for everyone when the source sets limits. |
| 43 | A percent change needs the actual before and after numbers. |
| 44 | A card may only claim outcomes the source measured. |
| 45 | A study that did not enroll caregivers must say so. |
| 46 | Quoted words must appear in the source, word for word. |
| 47 | A program cannot be marked open while its page says closed. |
| 48 | Every model call opts out of storage, hides its key and caps its output. |
| 49 | Clips stay under 1.5 MB and 260 seconds and always have a transcript. |

## Haptics, audits and the finished guide

These run last.

| Rule | What it does |
| --- | --- |
| 50 | Haptic patterns stay slow and gentle. |
| 51 | Two independent models from two other vendors must both approve. |
| 52 | Four cards a week at most. |
| 53 | No repeated identifiers, and nothing retired comes back. |
| 54 | 988 and the Cancer Support Helpline are always listed. |
| 55 | The dedication and the Chairside line stay word for word. |
| 56 | Boundary texts may only use the Name, Partner and Day tokens. |

## Exceptions on purpose

Rules 23 to 30, 32 to 34 and 40 are off for the texts in [Shield](Bandwidth-shield.md), because a text that turns down a `miracle cure` has to name it.

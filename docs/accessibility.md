# Accessibility

Steadyish gets read at two in the morning, with one hand, by somebody who has not slept. Large text, high contrast and big buttons are the normal case here. We aim for WCAG 2.2 at level AA, and past it for reading text.

## What a reader can count on

| Need | What Steadyish does |
| --- | --- |
| Eyes stay open, or closed | The Pocket Stone paces by touch. Nobody has to look at the screen, close their eyes or make a sound. |
| Larger text | Reading text grows up to 3.1 times. Headings stop at 56 points. A long word gets narrower letters before it gets smaller ones, so it is never cut in two. |
| More contrast | Two more palettes, chosen by the system setting or in Comfort. All words there have at least 7 to 1. |
| No color vision needed | A status is a word and a mark. |
| Hearing | Every recording has its full text on the same page, as WCAG 1.2.1 asks. |
| Seeing | Every control has a name. The device can read any reset aloud, with or without VoiceOver. |
| VoiceOver and a recording at once | The recording pauses when VoiceOver starts or moves on, so two voices never talk over each other. |
| Less motion | Nothing glides. In the app the stone goes straight to where each part of a breath ends and holds still. On the website it does not move at all, and the words and the count keep time. |
| Less transparency | Nothing in the app is see-through, so the setting has nothing to change. |
| Shaky or tired hands | Main buttons are 52 points high, the smallest control is 48, and 8 points lie between them. The stone can run without holding it. |
| One hand | The tabs are at the bottom of a phone. Comfort says which thumb it is, and the main keys, the tray with 988 and the stone move toward that side. On an iPad the tabs do too. |
| A keyboard | The website works without a mouse and without JavaScript, and every control shows where the focus is. |

## How we check it

On every change:

- The core tests compute every pair of colors that meet on a screen, 188 pairs in each of the four palettes, and refuse one below its floor.
- The Flutter twin lays out every screen on seven devices, from a 320 x 568 phone to a 13-inch iPad and a phone on its side, at five text sizes. It fails when something runs off the edge, overlaps, gets cut off or stops growing.
- The twin also checks headings, reading order, names of controls, and that a page behind a sheet cannot be reached.
- On a Mac, Apple's own accessibility audit runs three times over every screen: at the usual size, at the largest text, and in the dark palette with high contrast and no motion. Our tests also measure every control and look for overlaps.
- The website's tests check headings, labels, and that only the words and the count of the breathing pacer change when the browser asks for less motion.

Apple's audit has blind spots. It cannot tell that text grows when an app sizes its own font, so our tests compare the size of the same text in two runs.

## What we have not done

No person who relies on VoiceOver, Voice Control or Switch Control every day has used the app yet. Automated checks find missing names and small buttons. They do not find a page that is correct and still tiring. Until that has happened, we do not claim more than "tested by machines".

VoiceOver, the feel of the pulses, and the lock screen also need [a check on a real phone](app-store.md#what-only-a-real-device-can-show) before each release.

## If something gets in your way

[Open an issue](https://github.com/radiofreelove/steadyish/issues/new?template=accessibility_barrier.yml), or write to [editorial@readsteadyish.com](mailto:editorial@readsteadyish.com) if you would rather not do that in public. Say what you were trying to do and which device you use. An accessibility barrier blocks the next release.

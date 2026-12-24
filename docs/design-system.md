# Design system

The one idea is a spirit level whose bubble sits slightly off center. Steady-ish. [Decision 6](decisions/0006-modern-2027-design-system.md) says how it won and what lost.

The values live in [`config/design_tokens.json`](../config/design_tokens.json), and [the token pipeline](design-token-pipeline.md) carries them into the app, the twin and the website. Change them there and nowhere else.

## Where the level appears

There are four places, and there will not be a fifth: the icon, the top of the website, the dock, and the ring around the Pocket Stone. In the dock the selected tab is the bubble. It slides when you switch.

Everything else stays quiet: a faint grid like the paper engineers calculate on, plain cards, and one copper rule beside "The catch".

## Four palettes

| Palette | The picture behind it | Page | Ink | Accent |
| --- | --- | --- | --- | --- |
| Daylight | An engineer's computation pad and the yellow-green fluid in a level | `#E4E9DA` | `#1C211A` | `#8A3A14` |
| Evening | Parking level P3 after dark, under one sodium lamp | `#17151A` | `#F2EDE4` | `#EBA877` |
| Daylight, high contrast | The same pad without the grid, ink pressed harder | `#F1F4E8` | `#0A0D08` | `#6A2708` |
| Evening, high contrast | The same garage with the lights up on the words | `#0B0A0D` | `#FFFAF1` | `#FFC79E` |

Each palette has 25 named colors. The app follows the system setting for light and dark and for more contrast, and Comfort can override the first.

Two rules keep the palettes honest, and tests in `packages/steadyish_core/test/design_test.dart` enforce them:

- Contrast. Ink needs 7:1 on every background, second ink 6:1, accents and status words 4.5:1, and the outline of a control 3:1. In the two high contrast palettes all words need 7:1.
- A blue ceiling. On page, card, inset and dock, blue may exceed the stronger of red and green by 0.08 at most. That keeps the dark palette away from navy, the color of hospital portals.

| Pair | Daylight | Evening | High contrast, day and evening |
| --- | --- | --- | --- |
| Ink on the page | 13.2 | 15.5 | 17.5 and 19.0 |
| Second ink on a card | 8.9 | 9.5 | 14.7 and 14.8 |
| Accent on a card | 7.2 | 8.1 | 10.7 and 12.3 |
| Main button | 12.2 | 9.1 | 17.8 and 12.0 |
| Crisis button | 8.7 | 10.5 | 12.0 and 13.5 |
| Status words on a card, lowest | 7.0 | 7.6 | 10.7 and 11.6 |
| Control outline on a card | 4.5 | 4.6 | 10.2 and 10.5 |

A status is always a word and a mark, never a color alone.

## Three typefaces

| Role | Typeface | Why |
| --- | --- | --- |
| Headlines | Besley | A sturdy slab serif with round shoulders. It can be dry without looking like a law firm. |
| Text | Atkinson Hyperlegible Next | Drawn for the Braille Institute, so that similar letters stay apart. |
| Numbers and codes | Atkinson Hyperlegible Mono | The same shapes with digits that line up |

All three are under the SIL Open Font License and ship inside the app and on our own server. [The notices](../THIRD_PARTY_NOTICES.md) list where each file came from. Body text is 17 points with a line height of 145 percent.

## Layout

These rules live in `packages/steadyish_core/lib/src/design/layout_rules.dart`, and Swift has to match them case by case.

- Text scales from 0.85 to 3.1 times. The system setting is multiplied by the Comfort setting of 100, 120 or 140 percent.
- Headlines stop at 56 points. When a long word still does not fit, the headline shrinks in nine steps down to 52 percent.
- Above 1.5 times, or below 340 points of width, everything stacks in one column.
- Reading columns are at most 680 points wide.
- The dock is at most 460 points wide, so the tabs stay under a thumb on an iPad. Its labels stop at 21 points, and holding a tab shows a large version.
- A phone has a dock at the bottom and a slim strip on top for Comfort and About. From 660 points of width both sit in one row at the bottom. Above twice the text size, Comfort and About move into the page.
- Main buttons are 52 points high, dock tabs 56 and small ones 48, with at least 8 points between them.

## Motion

An answer to a tap takes 160 ms. The bubble settles in 420 ms. With "Reduce Motion" on, both take zero. The only thing that moves by itself is the ring, and only while somebody uses it.

## Words

Every sentence that the app shows lives in `packages/steadyish_core/lib/src/design/`, in `app_copy.dart` and `ui_text.dart`, so the tone rules read all of them. How they should sound:

- Like a friend of about forty who has been there. Dry is fine. Mean is not.
- Say what a button does. "Hold to start" and "Start without holding" are better than "Begin".
- State the limit before the benefit.
- When something fails, say what happened and what still works.
- No exclamation marks, no emoji and no praise for opening the app.

Two lines are fixed, [word for word](overview.md#two-lines-that-stay-word-for-word).

## What we avoid

Lotus flowers, stacked pebbles, sunrise gradients, hospital blue, awareness ribbons, stock photos of hands, streaks and confetti. Also the things that make a page look generated: cream paper with a terracotta accent, near-black with one acid color, rows of identical rounded cards, labels in capitals over every heading, and one accented word in a headline.

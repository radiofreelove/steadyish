# Design system

The picture behind Steadyish is a hospital garage that somebody finally labeled properly. Every level has its own paint, the numbers on the walls are huge, and you can find your way out when you are tired. [Decision 6](decisions/0006-modern-2027-design-system.md) says how it came to that and what lost.

All values live in [`config/design_tokens.json`](../config/design_tokens.json), and [the token pipeline](design-token-pipeline.md) carries them into the app, the twin and the website. Change them there and nowhere else.

## Four sets of paint

| Paint | Where it is used | Wall in daylight | Wall in the evening |
| --- | --- | --- | --- |
| Lifelines | The first tab, and the field guide on the website | Marigold, `#F2A51F` | Umber, `#2C1B08` |
| Resets | The second tab, and every open reset | Plum, `#54224C` | Aubergine, `#28132B` |
| Shield | The third tab | Brick, `#962612` | Oxblood, `#34100A` |
| House | The five sheets of the app, and the inner pages of the website | Mauve gray, `#E2D9DF` | Soot, `#21171C` |

Daylight and evening each have a twin with more contrast, which makes four palettes. The app follows the phone's settings for light and dark and for contrast, and Comfort can overrule the first one. Because a paint stands for a part of the app, it is never used as decoration somewhere else.

## Surfaces and keys

A wall can carry three kinds of surface. Each one comes with its own colors for text, second text, accents and thin lines, so a color is never borrowed from the surface next door.

| Surface | What it looks like | What it is for |
| --- | --- | --- |
| Slab | A pale card with an edge 5 points thick | A thing on its own: a program, a reset, a text to send |
| Well | A recess in a card, a little darker | What must not be missed, such as "The catch", and the words of a message |
| Block | The darkest paint | What stands apart from the list: the Weekly Drop, the two things for today, the helplines, the voice |

The main key does the one thing a card is for, and a quiet key does something else on the same card. A key that is switched on lights up like a sign and stays pressed in. On a dark block the main key wears the paint of the sign too, because a dark key would vanish there.

The things that float above a page are flat. The dock holds the three tabs, and the tray in the top corner holds 988, Comfort and About. Both are dark in every palette. Only the tab you are on is lit, in the paint of its level, and only 988 is lit in the tray.

## How contrast is kept

The tests in `packages/steadyish_core/test/design_test.dart` compute 188 pairs of colors in each palette and refuse one that falls below its floor. Codegen passes the same list on to Swift, which checks the colors it was really compiled with.

| What meets what | Floor | Lowest by day and in the evening | Lowest with more contrast |
| --- | --- | --- | --- |
| Text on any surface | 7 | 7.1 and 10.6 | 10.0 and 15.4 |
| Second text | 6, or 7 with more contrast | 6.1 and 7.9 | 9.0 and 12.9 |
| Accents | 4.5, or 7 with more contrast | 4.9 and 6.9 | 7.9 and 10.6 |
| Thin lines | 3, or 4.5 with more contrast | 3.0 and 4.2 | 5.8 and 7.1 |
| Words on a key | 7 | 7.2 and 7.2 | 9.4 and 9.8 |
| A key and whatever it lies on | 3 | 3.4 and 5.3 | 5.0 and 9.7 |
| 988 and its tray | 7 | 14.0 and 14.6 | 17.1 and 17.5 |
| The words of a status | 7 | 7.8 and 8.8 | 11.9 and 11.7 |

Three more rules go with these. No color is pure white or pure black. In no color may blue exceed the stronger of red and green by more than 0.08, which keeps the plum away from the navy of patient portals. And a status is always a word with a mark, so nobody has to tell green from red.

## Three typefaces

| Role | Typeface | Why |
| --- | --- | --- |
| Titles, names and big numbers | Anybody, by Etcetera Type | It looks painted on a wall, and its letters go from half to one and a half times their normal width |
| Text and keys | Radio Canada | Made for the Canadian public broadcaster, for continuous reading, and it can get narrower too |
| Small print, units and statuses | Martian Mono | Digits that line up, and a voice that is clearly not the one telling the story |

All three are under the SIL Open Font License and ship inside the app and on our own server. [The notices](../THIRD_PARTY_NOTICES.md) list where each file came from. Reading text is 17 points with a line height of 142 percent.

## How text grows

These rules, like the ones for layout, live in `packages/steadyish_core/lib/src/design/layout_rules.dart`. Swift has to match them case by case.

- Reading text follows the phone's text size times the setting in Comfort, from 0.85 to 3.1 times. It never stops growing before that.
- Headings stop at 56 points, the labels in the dock at 20. Holding a tab shows a large version of it.
- The name of a page is fitted from one side to the other. It is larger than any text to begin with, so it does not grow along.
- When a word does not fit, its letters first get narrower and only then smaller. No word is ever broken in two.
- Above 1.5 times, or below 340 points of width, everything stands in one column. Lines of large text use narrower letters, so that a line still holds a few words.

## Where things go

A phone has a row at the top that stays while the page scrolls: a line of small print on one side, the tray with 988, Comfort and About on the other. The dock floats above the bottom edge and is as wide as the cards. From 700 points of width, or on a phone that lies on its side, the dock stands upright at the edge where the thumb is.

Cards share a row when each one gets the width it needs, 250 points for a reset and 340 for a program. The content is at most 1,180 points wide and a column of plain text at most 620, so lines stay short on a large iPad.

Main keys are 52 points high, the tabs 56, and the smallest control 48. At least 8 points lie between two of them.

When a reset is open, the tabs step aside. The way back is at the top, the stone has the page to itself, and one key below the breaths starts, pauses and starts over, for people who would rather not hold a thumb down.

## The Pocket Stone

The outline is a formula in `packages/steadyish_core/lib/src/design/stone_shape.dart`, and the app, the twin, the website and the icon all draw it from there. It is a soft block with seven steps. Each step has one job, which is to be up and warm or down and cold, and they take turns from the middle outward as the lungs fill. The middle stays warm at all times. The whole block leans toward the thumb that Comfort is set to.

The word for what to do right now is painted under it, so nobody has to interpret a picture. With Reduce Motion the stone goes straight to the end of each part of a breath and holds still there, and a bar with one field for each part shows where you are.

## Motion

An answer to a touch takes 120 ms. Something that settles into place takes 320 ms. With Reduce Motion both take zero. The only thing that moves on its own is the stone, and only after somebody has started it.

## Words

Every sentence that the app shows lives in `packages/steadyish_core/lib/src/design/`, in `app_copy.dart` and `ui_text.dart`, so the tone rules read all of them. How they should sound:

- Like a friend of about forty who has been there. Dry is fine. Mean is not.
- Say what a button does. "Hold to start" and "Start without holding" are better than "Begin".
- State the limit before the benefit.
- When something fails, say what happened and what still works.
- No exclamation marks, no emoji and no praise for opening the app.

Two lines are fixed, [word for word](overview.md#two-lines-that-stay-word-for-word).

## What we avoid

Lotus flowers, stacked pebbles, sunrise gradients, hospital blue, awareness ribbons, stock photos of hands, streaks and confetti. We also avoid what makes a page look generated: cream paper with a serif and a terracotta accent, near-black with one acid color, rows of identical rounded cards, a label in capitals over every heading, and a headline with one word in another color.

A new screen starts with two questions. Which level is it on, and what is the one thing on it that deserves to be huge? If there are two answers to the second question, it is two screens.

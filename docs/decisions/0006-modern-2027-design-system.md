# 0006: Painted levels

Status: accepted

Date: 2026-12-25

## Context

The readers are about forty, skeptical and tired. They open the app in a hospital garage between two appointments, or on the couch at 9:30 at night. Most of what is made for people in their situation looks like a spa or like a patient portal, and they close both.

The owner looked at the finished screens of the first version and turned it down. A slab serif, one narrow column and thin outlines around everything made it look like a relative of our sibling project. Every screen could have been the same settings form, and the Pocket Stone, which is supposed to be the center of a reset, was a flat square in a thin circle. The assignment for the second version was to start over: rich color, bold type, a stone worth looking at, and three parts that each have a face of their own.

## Decision

The picture behind the design is a hospital garage that somebody finally labeled properly. Anyone who drives a partner to treatment knows the other kind. In a good one, every level has its own paint, the numbers on the walls are taller than the people, and you can find your way out on four hours of sleep.

Each part of the app is a level. Lifelines has marigold walls, Resets plum and Shield brick. Whatever belongs to none of them, such as the crisis card, Comfort, About and the quieter pages of the website, stands in a mauve gray called the house. In the evening the lights go down: the same walls turn to umber, aubergine and oxblood, and only the signs keep their color.

How long something takes is painted larger than anything else on a card. Five minutes for a form, 90 seconds for a reset. Time is what these readers are short of, so it is the first thing they get to see.

What you press on a page is a key with a visible edge, 5 points thick, and it goes down under a thumb. What floats above the page is flat: the dock with the three tabs, and the tray in the top corner with 988, Comfort and About. Those two are on every screen, and they are not supposed to compete with what is on it.

The Pocket Stone is the one sculpture in the system: a soft block with seven steps cut into it, like a hill on a contour map. With empty lungs the steps lead down into a cold well. As you breathe in they rise from the middle and turn warm, until the well has become a mound, and as you breathe out they sink again. The same stone, stopped halfway through a breath, is the icon of the app.

The type is Anybody for everything that is painted on a wall, Radio Canada for reading, and Martian Mono for small print. The first two can get narrower without getting smaller, and that is why they won: at three times the normal size on a small phone, a long word still fits in one piece.

[The design system](../design-system.md) has the values and the rules, and [`config/design_tokens.json`](../../config/design_tokens.json) has every color.

## What else we looked at

A repair of the first version, with better colors and a rounder stone. The owner ruled it out, and rightly. The trouble was in the bones: one column, one kind of box and one tone of voice for three different needs.

A field notebook on warm paper, which was the example in the launch plan. It is pleasant, and by now it is what a page looks like when nobody has decided anything.

Glass panels in the style of iOS 26. Text on moving, see-through surfaces is hard work for tired eyes, and with Reduce Transparency switched on the design would disappear.

A dark page with one bright color. It looks like a tool for programmers.

## Consequences

It is loud for something that has to do with cancer. Some people will want it quieter, and for them there is the evening, which Comfort can switch on at noon. Every wall is solid paint, so Reduce Transparency has nothing to change, and Reduce Motion leaves a stone that is just as clear when it holds still.

Four sets of paint, each with its walls, cards and keys, come to 173 colors in a palette, and there are four palettes. Nobody can keep that in step by hand. So the tests compute the contrast of every two colors that can meet, and codegen writes the values for CSS, Flutter and Swift.

A level's paint now carries meaning. Marigold says Lifelines wherever it appears, which rules it out as decoration. A fourth part of the app would need a fourth wall, and [decision 10](0010-equal-triad-product-architecture.md) says there will not be one.

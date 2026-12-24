---
name: steadyish-design-sync
description: Changes a color, a size, a font or a shared interface text of Steadyish on every surface at once. Use for issues about contrast, text size or layout, and before editing config/design_tokens.json, ui_text.dart or anything called generated.
---

# Design sync

Colors, sizes and interface texts exist once. The website, the twin and the app get generated copies, and a check compares them.

| You want to change | Edit this |
| --- | --- |
| A color, a size, a space, a corner | `config/design_tokens.json` |
| A word in the interface | `packages/steadyish_core/lib/src/design/ui_text.dart` |
| A font | `assets/fonts/`, with `tool/subset_fonts.py` |
| The icon, the banner, the share picture | `tool/draw_art.py` |
| How a screen is put together | The view itself, in the app and in the twin |

Read [the design system](../../../docs/design-system.md) before you pick a color. The bubble that sits slightly off center belongs in four places and nowhere else.

## Steps

1. Change the source, then run the generator:

   ```bash
   dart run steadyish_engine codegen
   ```

2. Run the contrast and wording tests. They measure 51 pairs in each of the four palettes:

   ```bash
   dart test packages/steadyish_core
   ```

3. Look at the twin on Linux:

   ```bash
   flutter test apps/steadyish_flutter/test
   ```

   When a golden picture differs, open the old one and the new one next to each other. Only when the new one is right, run the same command with `--update-goldens`, and say in the pull request what changed.

4. Build the website and look at it, narrow and wide, by day and by night:

   ```bash
   dart run steadyish_site
   dart test apps/steadyish_site
   ```

5. Push. The Mac runs Apple's accessibility audit at the standard size, at the largest size, and in the evening palette, and measures contrast and clipping in its own pictures. To look at them, save the job's log and run:

   ```bash
   python3 tool/ios_report.py --pictures-from run.log FOLDER
   ```

## Floors that do not move

- Text reaches 7 to 1 on every surface, and second text 6 to 1.
- Nothing depends on color alone. A status has a word and a mark.
- Every control is at least 48 points high, with 8 points between two of them.
- Text grows to 3.1 times its size without being cut off. Headlines stop at 56 points.
- With Reduce Motion the stone stands still and shows numbers. With Reduce Transparency the dock is solid.
- On page, card, inset and dock, blue may exceed the stronger of red and green by 0.08 at most. That keeps the evening palette away from navy.

## Fonts

All three are under the SIL Open Font License. `assets/fonts/fonts.json` has a digest for every file, and `THIRD_PARTY_NOTICES.md` has the same digests. If you make a new subset, change both.

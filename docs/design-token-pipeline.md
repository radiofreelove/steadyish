# Design token pipeline

Colors, sizes, texts, limits and keys are written down once, in `config/` and in the Dart code of `steadyish_core`. One command turns them into 16 files that CSS, Flutter, Swift and the icons are made of:

```bash
dart run steadyish_engine codegen
```

## What goes in and what comes out

| Comes out | Made from |
| --- | --- |
| `apps/steadyish_site/web/styles/tokens.g.css` | The design tokens |
| `apps/steadyish_flutter/lib/src/generated/design_tokens.g.dart` | The design tokens |
| `ios/Steadyish/Generated/SteadyishContract.swift` | Tokens, `edition_keys.json`, `site.json`, every enum and limit, the haptic envelope, the layout rules, the interface texts and the crisis numbers |
| `ios/Steadyish/Resources/seed_edition.json` | The programs, resets and texts that ship with the app |
| `assets/brand/*.svg`, three files, and `apps/steadyish_site/web/icon.svg` | The outline of the Pocket Stone and the colors of the Lifelines wall |
| `test_vectors/*.json`, eight files | The Dart code itself, as cases for Swift |

The Swift file also holds the data types of the guide. A new field in Dart shows up in Swift by itself.

Never edit a generated file. The first line says so, and CI runs `codegen --check`, which fails when a file differs from what the config would produce.

## Change a color

1. Edit `config/design_tokens.json`. A color that breaks a contrast floor or the blue ceiling stops the next step with a message that names the pair.
2. Run `dart run steadyish_engine codegen`.
3. Run `dart test packages/steadyish_core`. If the color belongs to the stone or to the Lifelines wall, a test will say that the icon is out of date. `tool/draw_art.py` makes the pictures again.
4. Run `flutter test apps/steadyish_flutter/test`. The twin's pictures will differ. Look at the differences, then accept them with `flutter test --update-goldens apps/steadyish_flutter/test/goldens_test.dart`.
5. Build the site with `dart run steadyish_site` and look at it.
6. Open a pull request. GitHub builds the app and walks through every screen.

[The design sync skill](../.agents/skills/steadyish-design-sync/SKILL.md) has the same steps for an agent.

## Change a sentence in the app

The texts are in `packages/steadyish_core/lib/src/design/ui_text.dart`. Change one there and run `codegen`. Site, twin and app all get it. A sentence that breaks a tone rule fails a test.

## Change the icon

The icon is the Pocket Stone, so it changes when the stone does. `packages/steadyish_core/lib/src/codegen/icon_art.dart` draws it four times: for the day, for a dark Home Screen, in grays for iOS to tint, and with half the steps for a browser tab. Apple wants pictures without transparency, and link previews need pictures as well. A browser takes them:

```bash
dart run steadyish_engine codegen
python3 -m venv /tmp/fonts-venv
/tmp/fonts-venv/bin/pip install fonttools==4.69.1 pillow==13.0.0
/tmp/fonts-venv/bin/python tool/draw_art.py google-chrome
```

Each icon file carries the checksum of the drawing it was made from. When the two stop matching, a test in `packages/steadyish_core/test/icon_test.dart` fails.

## Add a signing key

The keys are in `config/edition_keys.json`, and the app carries every key that is listed there. A new key only reaches readers with an app update, so list it long before it is needed. [Operations](operations.md#playbook-5-the-signing-key-leaked) has the order of steps.

## Add a new kind of value

Write the Dart type first and a test for it. Then teach `packages/steadyish_core/lib/src/codegen/` to print it, and add a case to `vectors.dart` if Swift has to compute anything with it. A value that only one of the three needs does not belong in the pipeline.

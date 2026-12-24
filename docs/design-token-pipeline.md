# Design token pipeline

Colors, sizes, texts, limits and keys are written down once, in `config/` and in the Dart code of `steadyish_core`. One command turns them into the files that CSS, Flutter and Swift read:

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
| `test_vectors/*.json`, eight files | The Dart code itself, as cases for Swift |

The Swift file also holds the data types of the guide. A new field in Dart shows up in Swift by itself.

Never edit a generated file. The first line says so, and CI runs `codegen --check`, which fails when a file differs from what the config would produce.

## Change a color

1. Edit `config/design_tokens.json`. A color that breaks a contrast floor or the blue ceiling stops the next step with a message that names the pair.
2. Run `dart run steadyish_engine codegen`.
3. Run `dart test packages/steadyish_core` and `flutter test apps/steadyish_flutter/test`. The twin's pictures will differ. Look at the differences, then accept them with `flutter test --update-goldens apps/steadyish_flutter/test/goldens_test.dart`.
4. Build the site with `dart run steadyish_site` and look at it.
5. Open a pull request. GitHub builds the app and walks through every screen.

[The design sync skill](../.agents/skills/steadyish-design-sync/SKILL.md) has the same steps for an agent.

## Change a sentence in the app

The texts are in `packages/steadyish_core/lib/src/design/ui_text.dart`. Change one there and run `codegen`. Site, twin and app all get it. A sentence that breaks a tone rule fails a test.

## Add a signing key

The keys are in `config/edition_keys.json`, and the app carries every key that is listed there. A new key only reaches readers with an app update, so list it long before it is needed. [Operations](operations.md#playbook-5-the-signing-key-leaked) has the order of steps.

## Add a new kind of value

Write the Dart type first and a test for it. Then teach `packages/steadyish_core/lib/src/codegen/` to print it, and add a case to `vectors.dart` if Swift has to compute anything with it. A value that only one of the three needs does not belong in the pipeline.

# Development

## Setup

You need Flutter 3.50.4, which brings Dart 3.14.4. The workspace has a Flutter member, so plain Dart is not enough for `dart pub get`. The audio tests also need FFmpeg, and one test uses OpenSSL 3 and `jq`.

```bash
git clone https://github.com/radiofreelove/steadyish.git
cd steadyish
git config core.hooksPath .githooks
dart pub get
dart test
```

Setting `core.hooksPath` enables the versioned hooks in `.githooks/`: `pre-commit` runs `./tool/check.sh --fast`, and `pre-push` runs the full local CI suite with `./tool/check.sh`. Pass `--no-verify` to `git commit` or `git push` when you need to bypass a hook.

Every command runs from the root of the repository. None of the ones above needs a key.

For the iOS app you need a Mac with Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49. If you have no Mac, GitHub builds and tests the app on every push that touches it.

## Before you push

Run the unified check script:

```bash
./tool/check.sh
```

For quick offline checks while iterating, run `./tool/check.sh --fast` (formatting, static analysis, codegen parity, and repository checks). The full `./tool/check.sh` command runs all local CI steps:

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart run steadyish_engine codegen --check
dart run steadyish_engine check
dart run steadyish_engine check-sentence --example
./tool/api_docs.sh
dart test
dart run steadyish_site
dart test apps/steadyish_site
python3 tool/check_text_resize.py
flutter test apps/steadyish_flutter/test
for script in tool/*.sh .githooks/*; do bash -n "$script"; done
shellcheck tool/*.sh .githooks/*
PYTHONPYCACHEPREFIX=/tmp/pycache python3 -m py_compile tool/*.py
ruff check --select E,F --ignore E501 tool/*.py
```

`dart test` covers the core and the engine. The website and the twin have their own commands, because the website's tests build it first and the twin needs Flutter. `python3 tool/check_text_resize.py` verifies 200% text scaling and horizontal overflow in headless Chromium; it needs Python `playwright` and Chromium (`./tool/check.sh` runs it when Playwright is installed and skips it otherwise). `./tool/check.sh` skips iOS Xcode checks so it works on Linux as well as macOS.

On a Mac, add:

```bash
xcodegen generate --spec ios/project.yml
./tool/ios_test.sh "iPhone 17"
```

## Commands

`dart run steadyish_engine help` prints this list with every option.

Without a key and without a network:

| Command | What it does |
| --- | --- |
| `check-sentence "Some text."` | Runs the tone rules on a sentence. `--example` shows six. |
| `check` | Runs the ten checks on the repository |
| `codegen` | Writes the Swift, CSS, Dart, icon and test files from `config/`. `--check` only compares. |
| `wiki-export --out FOLDER` | Copies `wiki/` with links that work on GitHub's wiki |
| `bootstrap-resets --dry-run` | Prints what the missing recordings would cost |

With a network:

| Command | What it does |
| --- | --- |
| `fetch-edition` | Downloads the live guide and checks its signature |
| `draft-reset` | Asks the model for a new reset script on your own computer. Needs `GEMINI_API_KEY` and `CLOUDFLARE_API_TOKEN`, because it uses the same ledger. |

These run in GitHub Actions, where the keys are. [Operations](operations.md) says when.

| Command | What it does |
| --- | --- |
| `migrate` | Creates the database tables and copies the field guide into them |
| `smoke` | Sends each service one tiny real request |
| `run` | Looks for stories and writes cards. Pick `--intake-only`, `--shadow` or `--live`. |
| `sweep` | Looks at every program's page and every citation |
| `bootstrap-resets` | Records up to three missing clips |
| `override` | Retires, corrects, records again or changes the status of one item |
| `publish-edition` | Signs and publishes what is in the database |
| `deploy-site` | Uploads the website and reads every page back |
| `spend-report` | Compares the ledger with the caps |

The website has its own program. `dart run steadyish_site` writes 19 files to `build/site`, and `--edition FILE` builds with a signed guide in place of the seeds.

## How the tests are arranged

| Where | What it covers |
| --- | --- |
| `packages/steadyish_core/test` | Formats, signatures, rules, money, haptics and app state. `rules/rule_coverage_test.dart` demands a passing and a failing case for each of the 56 rules. |
| `packages/steadyish_engine/test` | The whole pipeline against an invented internet, a fake Cloudflare with a real SQLite database, and a fake Gemini. The audio tests run the real FFmpeg. |
| `packages/steadyish_engine/test/docs_test.dart` | Runs what these pages tell you to run |
| `apps/steadyish_site/test` | Every page as a browser would get it |
| `apps/steadyish_flutter/test` | Every screen of the twin on seven devices at five text sizes, contrast in the four palettes, and seven golden pictures |
| `ios/SteadyishTests` | The Swift half of the shared cases, the services and the hardware seams |
| `ios/SteadyishUITests` | A reader's walk through the app, three accessibility audits and the store pictures |

`test_vectors/` holds eight files of cases that Dart and Swift both read. `codegen` writes them, so change the generator and never the files.

## Changing something

Write the test first and watch it fail. Then look at this table for what has to move along with it.

| You change | Also |
| --- | --- |
| A file in `config/` | Run `codegen` |
| A color, size or font | Run `codegen`, redraw the twin's pictures with `flutter test --update-goldens apps/steadyish_flutter/test/goldens_test.dart`, and look at them |
| A rule | A sentence in `rule_edges_test.dart`, [editorial rules](editorial-rules.md) and `wiki/Rules-explained.md` |
| A price or a cap | `spend.dart`, [spending caps](spending-caps.md) and `wiki/Spending-caps-and-costs.md` |
| A program | [Lifelines](lifelines-and-watchdog.md), `wiki/Underground-lifelines.md` and [the corrections file](../config/corrections.json) if it was wrong |
| A workflow | [Operations](operations.md), and pin every action to a full commit |
| The icon, or a picture for link previews | Run `codegen`, then `tool/draw_art.py`, which needs Chrome, fonttools and Pillow. [The token pipeline](design-token-pipeline.md#change-the-icon) has the commands. |
| The words of a title on the website | Run `tool/fit_titles.py` between two builds. It needs fonttools. [Website](website.md#painted-titles) says why. |
| The characters a font has to cover | Run `tool/subset_fonts.py`, which needs fonttools |

## The wiki

The pages live in `wiki/`. Edit them there, open a pull request, and the "Wiki sync" workflow copies them after the merge. It overwrites anything typed into the wiki by hand.

## When something is odd

- `dart doc` fails at the root of a workspace. `tool/api_docs.sh` runs it once per member.
- `flutter test` may create `ios/Flutter` and `ios/Runner`. Git ignores both. They have nothing to do with our app.
- The twin's pictures can differ by a hair between Flutter versions. If a picture test fails after an upgrade, look at the images in `apps/steadyish_flutter/test/failures` before you accept new ones.
- Tests never touch the network. If one does, that is a bug.

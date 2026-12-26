# Contributing

You do not need to write code to help. The most useful thing anyone can send is a program that closed, a link that died, or a card that made you roll your eyes. The [issue forms](https://github.com/radiofreelove/steadyish/issues/new/choose) take about two minutes. Please leave out names and medical details, because issues are public.

## Changing the code

[Development](docs/development.md) covers the setup and every command. The short version:

1. Fork the repository, make a branch, and run `git config core.hooksPath .githooks` once to enable local pre-commit and pre-push checks.
2. Write the test first and watch it fail.
3. Make it pass, then run `./tool/check.sh` and review the checklist in the [pull request template](.github/pull_request_template.md).
4. Open the pull request. It needs a green `All checks`, and files listed in [CODEOWNERS](.github/CODEOWNERS) need the owner's review.

Four rules decide most reviews:

- Every one of the 56 rules has a test that passes and a test that fails. A new rule, or a change to one, brings both.
- A bug fix starts with a test that shows the bug.
- A change to a rule, a cap, a voice, a workflow or a program changes the pages that describe it in the same pull request. `dart run steadyish_engine check` finds most of what you forgot.
- A choice that would surprise the next person gets a decision record. Copy [the template](docs/decisions/0000-template.md).

The wiki is a copy of the `wiki/` folder. Change it there with a pull request, because edits on the wiki itself are overwritten.

## Suggesting a program

[Lifelines and the watchdog](docs/lifelines-and-watchdog.md#what-earns-a-place) lists what earns a place. We need a link to the page where people apply, who it turns away, and the catch. Nothing is listed for money, and we do not use affiliate links.

## Writing for readers

Write to a tired, smart friend who has heard every platitude. Say who a program turns away before you say how nice it is. A little dry humor is welcome, as long as the joke is never on the person reading.

Use straight quotes. Leave out long dashes, exclamation marks and emoji. Run new sentences through `check-sentence` before you fall in love with them.

## What we will not accept

- Supplements, alternative cures, miracle diets, or links to people who sell them.
- Toxic positivity, such as `hero`, `warrior`, `battle`, or `everything happens for a reason`.
- Streaks, badges, scores, reminders, or anything else that makes a person feel behind.
- Analytics, ads, Firebase, tracking of any kind, or third-party code in the iOS app.
- Accounts, cloud sync, journals, chat, or a place to type to an AI model.
- An Android app or a wrapper around the website. The Flutter twin is a test bench.
- An API key in an address, such as `?key=`.
- A model request without `"store": false`.
- Recordings in git. They are made on the build server and live on the website.
- Advice about medicine, or a claim to treat anything.

By sending a change you agree to publish it under the [MIT license](LICENSE).

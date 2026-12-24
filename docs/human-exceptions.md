# Human exceptions

Steadyish publishes without anybody's approval. That only works if it is clear when a person has to step in, and if stepping in takes minutes.

## What happens without a person

| Event | What the system does | What a person does |
| --- | --- | --- |
| A normal Weekly Drop | Drafts, checks, audits, signs and publishes | Nothing |
| A program closes or gets a waitlist | Changes the card and opens `grant-status-change` | A glance, if it is a big one |
| A draft fails a rule or an audit | Holds it back for good | Nothing |
| A program's page is gone two Mondays in a row | Sets "Verify on site" and opens `broken-lifeline` | Finds the new address and opens a pull request |
| The study behind a card is retracted | Takes the card down and opens `retraction` | Nothing |
| The study behind a reset is retracted | Opens `retraction` | Decides whether the reset stays |
| Spending passes $8.00 or stops | Opens `spend-warning` or `spend-halted` | Reads the spend report |
| A reader writes in | Nothing | Reads it, and uses the override if the reader is right |

## The override

Open the repository on GitHub, then Actions, "Editorial override", "Run workflow". It publishes at once and takes a few minutes. Each action needs an id and a note.

| Action | What it does | Example of an id |
| --- | --- | --- |
| `status` | Sets the status of a program. The note appears on the card, 140 characters at most. | `lazarex-cancer-foundation` |
| `status` with `active` | Puts a card from a trial run on show | `drop-` and 12 letters and digits |
| `correct` | Replaces the skeptic note of a Weekly Drop card, 500 characters at most | the same |
| `retire` | Removes a card, program, reset, script or prompt from this and every later guide. There is no way back except a new id. | `epic-experience` |
| `rerender-audio` | Records one reset again. This costs up to $0.15. | `before-sleep` |
| `publish-edition` | Signs and publishes what is there. Needs no id. | |

The same thing works from a terminal on a machine that has the keys, with `dart run steadyish_engine override --help`.

Notes that readers will see go through the tone rules first. If a note breaks one, nothing is published and the log names the rule.

A status set by hand holds until the next Monday, because nothing should call itself open for longer than a week without a look. If the watchdog keeps misreading a page, give it a hint in [`config/lifelines_seed.json`](../config/lifelines_seed.json): `closed_phrases` for wording that means closed on that page, or `many_offers` when one page lists many funds. Then it says "Verify on site" and stops guessing.

When a reader saw something wrong, add an entry to [`config/corrections.json`](../config/corrections.json) with a pull request. It appears on [the corrections page](https://readsteadyish.com/corrections) and stays there.

## The off switch

Set the repository variable `AUTOPUBLISH_ENABLED` to `false`. The scheduled runs go on checking and drafting, and publish nothing. The override still works. This is also the state at launch, until [the trial run](roadmap.md#the-six-questions-of-the-trial-run) has passed.

To stop paid requests as well, use [playbook 4](operations.md#playbook-4-freeze-all-spending).

## What only the owner decides

An agent that maintains Steadyish can do most things alone. For these it stops and asks:

- Spending above a cap, raising a cap, or paying anybody new
- A new company that would see any of our data, or a new model from one of the current ones
- A new kind of request from the app, or anything new that it stores
- The dedication and the line about Chairside
- A complaint about law, medicine or privacy, and any letter from a lawyer or an agency
- A leaked key
- Deleting data that cannot be made again, such as the ledgers
- App Store Connect: submissions, answers to reviewers, prices and countries
- A reset whose study was retracted
- Anything that speaks for Steadyish outside this repository and its mailboxes

The question should fit into one message: what happened, what the choices are, and what the agent would do.

## What a person should not do

- Edit a card to make it nicer. Correct facts, or retire it.
- Turn off a rule to get a story out. A rule that is wrong gets [a test and a pull request](../.agents/skills/steadyish-rule-tuning/SKILL.md).
- Publish something that both auditors turned down.

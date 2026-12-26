# Operations

Steadyish runs by itself. A maintainer reads the issues it opens, and the owner needs about 15 minutes a month.

## What runs when

| Workflow | Starts | What it does |
| --- | --- | --- |
| `daily-drop.yml`, "Weekly Drop" | `13 11 * * 2,5` | Looks for stories and writes up to two cards. Publishes only when `AUTOPUBLISH_ENABLED` is `true`. |
| `grant-watchdog.yml` | `17 10 * * 1` | Reads every program's page and checks every study for a retraction |
| `spend-watchdog.yml` | `15 22 * * *` | Compares the ledger with the caps and opens an issue when money runs low |
| `site-deploy.yml` | After a merge that touches the site, and after the first two or an override | Builds the website from the live guide and puts it online |
| `wiki-sync.yml` | After a merge that touches `wiki/` | Copies the wiki |
| `ci.yml` | On pushes to `main`, pull requests, and manual runs | Tests everything that runs on Linux. Its last job is `All checks`. |
| `ios-ci-release.yml`, "iOS" | On pushes and pull requests that touch the app, and by hand | Tests the app on a Mac. By hand it can also send a build to TestFlight. |
| `bootstrap-audio.yml` | By hand | Prints the price, tests every service, or records the next three clips |
| `editorial-override.yml` | By hand | Pauses, retires, corrects or records one thing. See [human exceptions](human-exceptions.md). |

The times are UTC: Tuesday and Friday at 11:13, Monday at 10:17, and every day at 22:15. GitHub may start a schedule a few minutes late, and it skips one now and then.

The four workflows that can spend money share one queue, so they never overlap. Every run that touches the database first creates missing tables and copies the seeds, which changes nothing the second time.

## The calendar

| When | What | Who |
| --- | --- | --- |
| When an issue opens | Read it, act on it or close it with a reason | Maintainer |
| Every week | Look through Dependabot's pull requests and merge the green ones | Maintainer |
| On the 1st of each month | Compare Google AI Studio with both ledgers. Open three programs and compare them with their cards. See that the schedules still ran, because GitHub switches them off after 60 days without activity in a public repository. Search the last log of "Weekly Drop" for `source_down`, because a run goes on without a source that stopped answering. | Maintainer, and the owner for five minutes |
| Every quarter | Read what Apple, Google and Cloudflare are about to retire: Xcode versions and model names | Maintainer |
| Every year | Renew the domain and the Cloudflare token, move `security.txt` to a new date before December 1, 2027, and change the signing key | Owner and maintainer |

To see the month's money:

```bash
dart run steadyish_engine spend-report --month 2027-01
```

Steadyish should stay under $2.50 a month and both apps together under $12.00.

## Reading a run

Open Actions and choose the run. The log is a list of events with names and numbers, such as `checked id=dollar-for verdict=open status=open failures=0`. It never shows the text of a draft, a page or a key, because anyone can read the logs of a public repository.

A red run has published nothing, or it published and then found something a person should know: the new files did not show up, or the models failed twice in a row and no more cards were written. Run it again once. If it fails the same way, look at the last event, and at the status pages of Cloudflare and Google.

Cards from a trial run are in the database. Cloudflare's dashboard has a console for it under Storage and databases, D1, `steadyish-state`:

```sql
SELECT item_id, item_json, audit_json FROM published_items WHERE status = 'shadow';
```

To put one on show, run "Editorial override" with the action `status`, the id, and the status `active`.

### Verifying release checksums and provenance

Both release workflows (`ios-ci-release.yml` job `testflight` and `site-deploy.yml` job `deploy`) upload a SHA-256 checksum file (`ios-sha256sums` or `site-sha256sums`) and record a SLSA build provenance attestation on GitHub.

Download the checksum file from a release run and verify its attestation with the GitHub CLI:

```bash
gh run download <run-id> --name site-sha256sums --dir release-check
gh attestation verify release-check/site-sha256sums.txt --repo radiofreelove/steadyish
```

For an iOS TestFlight build, download `ios-sha256sums` and verify `ios-sha256sums.txt` the same way:

```bash
gh run download <run-id> --name ios-sha256sums --dir release-check
gh attestation verify release-check/ios-sha256sums.txt --repo radiofreelove/steadyish
```

If you also have a local copy of an exported IPA or a built site file, pass that file directly to `gh attestation verify <file> --repo radiofreelove/steadyish` and compare its SHA-256 digest against the checksum file.

## The issues that the system opens

| Label | What happened | What to do |
| --- | --- | --- |
| `grant-status-change` | A program opened, closed or started a waitlist | Compare with its page. Close the issue if the card is right. |
| `broken-lifeline` | A program's page was gone two Mondays in a row | Find the new address, change `config/lifelines_seed.json`, open a pull request |
| `retraction` | A study behind a card or a reset was retracted | A card is already gone. For a reset, find another study or retire it. |
| `spend-warning` | The month passed $8.00 | Read the spend report. A normal month never gets there. |
| `spend-halted` | Paid work stopped until next month | Find out why before the month ends |

These labels and the ones for the readers' forms have to exist. [The accounts page](setup/accounts.md#labels) has the command that makes them.

## Playbook 1: a program closed or a link broke

Time: five minutes.

1. Look at the program's own page.
2. If it closed, run "Editorial override" with the action `status`, the id of the program, the status `paused`, and a note such as "Paused, says their own page". The note appears on the card.
3. If the program is gone for good, use the action `retire`.
4. If only the address changed, correct `url` in `config/lifelines_seed.json` with a pull request.
5. If a reader found it, add an entry to `config/corrections.json` in the same pull request.

## Playbook 2: a bad recording

Time: ten minutes, and up to $0.15.

1. Listen to it in the app, with the text next to you.
2. If the text is fine and the voice is not, run "Editorial override" with the action `rerender-audio` and the id of the reset. A new file with a new hash replaces the old one.
3. If a word is always read wrong, change the text in `config/resets_seed.json` with a pull request, and then record again. A clip whose text has changed is taken down by itself, and the device reads the new text until there is a recording.

## Playbook 3: pause publishing

Time: one minute.

1. On GitHub open Settings, Secrets and variables, Actions, Variables.
2. Set `AUTOPUBLISH_ENABLED` to `false`.

Scheduled runs go on in trial mode and publish nothing, and what is online stays online. The override still works. Set the variable back to `true` when the reason is gone.

## Playbook 4: freeze all spending

Time: five minutes.

1. In Google AI Studio, open the API keys of the project `gen-lang-client-0965078933` and delete the key named `Steadyish`. Leave the key named `Chairside` alone, because the other app needs it.
2. In Actions, open the workflow "Weekly Drop" and choose "Disable workflow" from its menu. Without that it runs red twice a week, because Google turns every request away.
3. Read `spend-report` and the requests in AI Studio to find out what happened.
4. To start again, create a new key with the same name, restrict it to the Gemini API, and paste it into the secret `GEMINI_API_KEY` of the environment `publish`. Never paste it into a chat or an issue. Then enable the workflow.

Lowering the $20.00 cap in AI Studio stops both apps, so use that only when both have to stop.

## Playbook 5: the signing key leaked

Time: an hour, and then Apple's review. The app trusts two public keys, so readers keep getting guides while you fix this.

1. Put the private key of `2027-02` into the secret `EDITION_SIGNING_KEY`. The owner keeps it offline.
2. Create a third pair on a computer you trust: `openssl genpkey -algorithm ED25519 -out next.pem`. Store the file offline. Print its public half with `openssl pkey -in next.pem -pubout -outform DER | tail -c 32 | base64`.
3. In `config/edition_keys.json`, make `2027-02` the active key, add the new one as the next key, and delete `2027-01`. Run `codegen`, correct the test that pins the keys, and open a pull request.
4. After the merge, run "Editorial override" with the action `publish-edition`. The guide now carries the new signature, and today's app accepts it. Until then the website's deploy is red, because the live guide still has the old one.
5. Send the new build to TestFlight and to Apple, and ask for an expedited review.
6. Write down what happened in `config/corrections.json`.

Until readers have the update, an old app would still accept a guide signed with the leaked key. Whoever has it would also need control of our address, so change the Cloudflare password and token at the same time.

The yearly change is the same without the hurry. Ship an app that knows the third key first, and do steps 1 to 4 a month later.

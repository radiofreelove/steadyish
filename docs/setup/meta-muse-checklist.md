# Setup checklist

Meta Muse guided the owner through this list on December 23, 2026, before any code existed. The boxes without a tick are still open. All of them need the owner's hands, because they are behind a sign-in.

## Done

- [x] Repository `radiofreelove/steadyish`, public, with the MIT license
- [x] Environments `site`, `publish` and `ios-release`, for `main` only
- [x] The wiki, with a first page so that the sync has something to update
- [x] Rules for `main`: pull requests, linear history, no force push
- [x] Private vulnerability reports, secret scanning, push protection, Dependabot
- [x] Google: an own key named `Steadyish` in the shared project, restricted to the Gemini API
- [x] Google: a cap of $20.00 a month, automatic reload off, budget alerts
- [x] Cloudflare: both Workers, their addresses, the database, and the token `steadyish-shared-engine`
- [x] Two signing keys, with the public halves in the launch plan
- [x] Three mailboxes, with a test message to `editorial@` that arrived

## Open before the first live run

- [x] Put the Cloudflare token into the environment `site` as well
- [x] Make sure that the variable `AUTOPUBLISH_ENABLED` exists and is `false`
- [x] Create [the 14 labels](accounts.md#labels)
- [ ] Make `All checks` a required check for `main`
- [x] Cloudflare: turn on Always Use HTTPS, and set the minimum TLS version to 1.2
- [ ] If the service test answers with status 403 on Workers AI, add Workers AI Edit to the token

## Open before the App Store

- [ ] Four secrets in the environment `ios-release`
- [ ] The app record in App Store Connect
- [ ] Ten minutes with a real iPhone, and [this list](../app-store.md#what-only-a-real-device-can-show)

## Rules for whoever guides the owner

- One screen at a time, with the exact words on the button.
- Never ask for a key in the chat. Say where to paste it.
- Say what a setting costs before the owner clicks it.
- After each step, say how to see that it worked.

# Security

## How to report a problem

Use [GitHub's private report form](https://github.com/radiofreelove/steadyish/security/advisories/new), or write to [security@readsteadyish.com](mailto:security@readsteadyish.com). Please do not open a public issue.

You will get an answer within five working days. It will say whether we can reproduce the problem and what happens next. We will agree on a date for making it public, and we will name you in the notice if you want that.

Leave personal and medical details out of the report. We never need them.

## What we worry about

| Risk | What stands in the way |
| --- | --- |
| Someone changes the guide on its way to a phone | The app checks an Ed25519 signature over the exact bytes before it reads them, and refuses an old guide dressed up as a new one. |
| Someone swaps a recording | The signed guide names the SHA-256 digest of every clip. A clip that does not match never reaches the disk or the player. |
| A program's address is taken over | The weekly check treats a move to another site as a dead link. After the second one it tells readers to look first and opens an issue. A stranger who keeps the same address could still fool it, which is one reason a person looks at three programs every month. |
| A web page talks to the model | Source text goes into a fenced block that prompts call untrusted. Links, dates and publishers never come from a model. Rules and two auditors from other vendors read the result. |
| A paid key leaks or a loop runs wild | Keys live in GitHub environments that only `main` can read, and travel in a header, never in an address. A ledger counts the worst case before each request and refuses the next one at the cap. |
| A dependency or an action turns bad | Actions are pinned to full commits, packages to a lockfile, and the iOS app has no third-party code at all. Jobs that hold a secret use no cache. |
| The engine is tricked into calling an inside address | The web client speaks https on port 443 only, checks every address and redirect against the public ranges, and connects to the address it checked. |

[Privacy and security](docs/privacy-and-security.md) has the details and [verify an edition](docs/verify-an-edition.md) lets you check the first two yourself.

## Which versions get fixes

The newest app in the App Store, the live website and `main`. There are no older branches.

## If the signing key leaks

[Operations](docs/operations.md#playbook-5-the-signing-key-leaked) has the steps. The app trusts two public keys, so the second one can take over while an update is in review.

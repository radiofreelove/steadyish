# Accounts and keys

What Steadyish needs from each company, which setting belongs where, and what a key may do. No key is ever pasted into a chat, an issue or a file. Each one goes straight from where it was made into GitHub's secrets.

## GitHub

The repository is `radiofreelove/steadyish`. It is public, and the history is meant to stay that way.

Three environments hold the keys. Each allows only the branch `main`, so a pull request can never read one.

| Environment | Secret | What it is |
| --- | --- | --- |
| `publish` | `GEMINI_API_KEY` | The key named `Steadyish` in the shared Google project |
| `publish` | `CLOUDFLARE_API_TOKEN` | The token named `steadyish-shared-engine` |
| `publish` | `EDITION_SIGNING_KEY` | The private key of `2027-01`, as the PEM text that `openssl genpkey -algorithm ED25519` writes |
| `site` | `CLOUDFLARE_API_TOKEN` | The same token again. Environments do not share secrets. |
| `ios-release` | `APP_STORE_CONNECT_API_KEY` | The whole text of the `.p8` file |
| `ios-release` | `APP_STORE_CONNECT_KEY_ID` | The key's id |
| `ios-release` | `APP_STORE_CONNECT_ISSUER_ID` | The issuer id above the list of keys |
| `ios-release` | `APPLE_TEAM_ID` | The ten characters under Membership on Apple's developer site |

There is one variable for the whole repository: `AUTOPUBLISH_ENABLED`, which is `false` until [the trial run](../roadmap.md#the-six-questions-of-the-trial-run) has passed.

Rules for `main` (tracked in [`config/branch_protection.json`](../../config/branch_protection.json) and checked with `tool/branch_protection.sh --check`): only through a pull request with one approving review, `CODEOWNERS` review, stale reviews dismissed on push, an up-to-date branch, the checks `All checks` and `iOS checks` required, a linear history, and no force push. A Repository Admin pull-request bypass lets the owner merge self-authored pull requests once checks are green. Secret scanning with push protection, Dependabot and private vulnerability reports are on. The default token of a workflow may only read.

### Labels

The forms and the engine use 14 labels. This command creates them, or leaves them alone when they exist:

```bash
for label in bug lifelines rules tone a11y release-blocker task spend operations \
  grant-status-change broken-lifeline retraction spend-warning spend-halted; do
  gh label create "$label" --repo radiofreelove/steadyish --force
done
```

## Google

| Setting | Value |
| --- | --- |
| Project | `gen-lang-client-0965078933`, shared with Chairside |
| Billing | Prepaid, with automatic reload off |
| Key | `Steadyish`, restricted to the Gemini API |
| Cap in AI Studio | $20.00 a month for both apps |
| Rate | 15 requests a minute for both apps |

Chairside's key in the same project is named `Chairside`. Leave it alone.

## Cloudflare

| Setting | Value |
| --- | --- |
| Account | `92589f29386406d94475e596ed8c09b8` |
| Database | `steadyish-state`, `fc261345-08e9-4b28-996d-ee11d4a0d070` |
| Worker `steadyish-site` | Serves `readsteadyish.com` and `preview.readsteadyish.com` |
| Worker `steadyish-edition` | Serves `/edition/*` and `/audio/*` on `readsteadyish.com` |
| Token `steadyish-shared-engine` | Workers AI Read, D1 Edit, Workers Scripts Edit |
| Zone settings | Always Use HTTPS on, minimum TLS version 1.2 |
| Email Routing | `editorial@`, `security@` and `privacy@` go to the owner. Everything else is dropped. |

The addresses above are not secrets. An account id and a database id open nothing without the token.

The token may upload code to the two Workers, but it cannot connect a Worker to an address. If a route is ever lost, the owner sets it again in the dashboard. If the auditors answer with status 403, add Workers AI Edit to the token.

## Apple

One membership covers Steadyish and Chairside. The key for uploads comes from App Store Connect, Users and Access, Integrations. Give it the role Admin, because a lower role needs one more permission before Apple signs a build in the cloud ([roles](https://developer.apple.com/help/account/access/roles/), read on December 24, 2026). [App Store](../app-store.md#sending-a-build) has the steps.

## Signing keys

There are two pairs. The public halves are in [`config/edition_keys.json`](../../config/edition_keys.json) and inside the app. The private half of `2027-01` is in the environment `publish`, and the owner keeps the private half of `2027-02` offline. [Playbook 5](../operations.md#playbook-5-the-signing-key-leaked) says how to change over.

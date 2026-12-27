# Privacy and security

Steadyish knows nothing about its readers. There is no account, no analytics and no server of ours that could learn anything. [The privacy page](https://readsteadyish.com/privacy) says so in a few paragraphs. Here is how it works underneath.

## What the app fetches

The app makes two kinds of requests by itself:

| Request | When | What it reveals |
| --- | --- | --- |
| `https://readsteadyish.com/edition/v1/latest.json` | When the app opens or comes back, if its copy is older than 6 hours | Nothing. Everybody gets the same file. |
| `https://readsteadyish.com/audio/v1/<clip>.<hash>.m4a` | When a reader presses play on a recording that is not on the device yet | Which recording |

Both go out without cookies, a cache, saved passwords or extra parameters, and a redirect counts as an error. Cloudflare delivers the files and sees the network address of each request, like any web host. Logging of single requests is switched off in the settings that our own uploader sends, so there are only daily totals. The website works the same way: no cookies, no scripts, nothing from another company.

Links to programs and studies open in the browser. From there on, the other site's rules apply.

## What stays on the device

| What | Where | How it is protected |
| --- | --- | --- |
| Saved programs and their status, favorite resets, today's card, names for texts, the kids switch | `Application Support/Steadyish/personal_state_v1.json` | Unreadable while the device is locked, and left out of backups |
| Anti-rollback timestamp and digest of the newest verified guide | `Application Support/Steadyish/edition_watermark_v1.json` | Readable after the first unlock, and left out of backups |
| Palette, text size, thumb side, haptics | The app's settings | Not personal |
| The guide | `Caches/edition_cache_v1.json` | Its signature is checked again every time it is read |
| Downloaded recordings | `Caches/audio/` | Checked against the hash in the guide. One button in Comfort deletes them. |

Deleting the app deletes all of it. There is no journal and no mood log, so there is nothing of that kind to lose. A copied text stays off the shared clipboard of the reader's other devices.

## What we tell Apple

The App Store label says "Data Not Collected". Apple counts data as collected when it leaves the device and stays readable for longer than it takes to answer the request ([App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/), read on December 24, 2026). Nothing here does. Apple's privacy file, `PrivacyInfo.xcprivacy`, names one system interface, the settings store, with the reason `CA92.1`: the app reads only what it wrote itself.

## From our build server to your ear

1. The engine writes the guide and signs its exact bytes with an Ed25519 key that only GitHub's `publish` environment holds.
2. The app has both of our public keys inside. It checks the signature before it reads a single field.
3. The guide names every recording with its SHA-256 hash and its size. The app hashes a download and compares it before it plays anything.
4. A guide older than the one the app already has is refused, so an attacker cannot serve last year's file.

You can do [the same checks](verify-an-edition.md) in a terminal.

## What could go wrong

| If somebody | Then |
| --- | --- |
| changes the guide or a recording on the way | The signature or the hash does not fit, and the app keeps its last good copy. |
| takes over the Cloudflare account | They can put up a different website, and they can stop updates. They cannot sign a guide that the app accepts. |
| steals the signing key | They could sign a guide, but they would also have to get it onto our address. [Playbook 5](operations.md#playbook-5-the-signing-key-leaked) moves everybody to the second key. |
| hides instructions in an article we read | The text reaches the model as marked, untrusted data. Then 56 rules and two auditors look at what the model wrote. Links and dates come from the source, never from the model. |
| makes a source point at a private address | The engine looks names up itself, refuses private addresses and connects only to what it has checked. |
| opens a pull request with bad code | Secrets exist only in jobs that run on `main`. A pull request cannot read them. |
| opens an unlocked phone | They can read the saved names and today's card. The app has no lock of its own. |

The last row is a real limit. Whoever shares a phone should keep names out of the texts.

## What our own database holds

Cloudflare D1 holds the machinery: which links were seen, what each program's page said, drafts and their audits, hashes of recordings, past editions, and two ledgers. It has no table about readers. The text of a source is deleted 14 days after the last decision about it, unless it is in the public domain. Drafts that failed are never printed in the public build log.

## AI

No request to a model contains anything about a reader. [AI use](ai-use.md) says what the models see and how long Google keeps it.

## Report a problem

Write to [security@readsteadyish.com](mailto:security@readsteadyish.com). [The security policy](../SECURITY.md) says what to expect.

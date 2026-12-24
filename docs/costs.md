# Costs

Steadyish is free for readers. It has no ads, sponsors, affiliate links or donations. This is what it costs to run.

| What | What we use of it | Adds to the owner's bills |
| --- | --- | --- |
| Cloudflare, static files | About 20 files and up to 30 recordings, under 20 MB. Requests are free and unlimited. A site may have 20,000 files of up to 25 MiB. | $0.00 |
| Cloudflare D1, the database | One database under 15 MB. The free plan allows ten, of 500 MB each. | $0.00 |
| Cloudflare Workers AI, the two auditors | At most 8,000 neurons a day of 10,000 free ones | $0.00 |
| Google Gemini API, drafts and voice | Under $2.50 a month expected and $10.00 at most, out of a credit of $40.00 that the owner already has | $0.00 |
| GitHub Actions | Linux and Mac runners. Standard runners are free for public repositories. | $0.00 |
| Apple Developer Program | $99 a year, already paid for Chairside. One membership covers both apps. | $0.00 |
| The domain readsteadyish.com | One renewal a year | About $10 to $14 a year |

The domain is the only bill that exists because of Steadyish.

## Where the numbers come from

All of these were read on December 24, 2026:

- Cloudflare: [static assets](https://developers.cloudflare.com/workers/static-assets/billing-and-limitations/), [limits](https://developers.cloudflare.com/workers/platform/limits/), [D1 prices](https://developers.cloudflare.com/d1/platform/pricing/)
- Google: [Gemini prices](https://aistudio.google.com/docs/pricing). [Spending caps](spending-caps.md) has the math.
- GitHub: [Actions billing](https://github.com/github/docs/blob/main/data/reusables/actions/actions-billing.md), in the source of its documentation
- Apple: [the program](https://developer.apple.com/programs/)

The price of the domain is an estimate, because registrars differ.

## What could change this

- Google doubles the price of the voice on January 1, 2027. Our numbers already include that.
- If the $40.00 credit ends, set `AUTOPUBLISH_ENABLED` to `false` and make no new recordings. Everything that is published stays up.
- If the repository went private, its runs would count against a limited allowance. It is meant to stay public anyway, so that anyone can check how it works.
- If Cloudflare changed its free plan, any other host could take over. The site is a folder of files, and the app checks the signature of the guide wherever it comes from. Only the address is fixed.
- Many more readers would change nothing. Every request is for a static file.

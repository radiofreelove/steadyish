# Steadyish

![Steadyish. Below the name are three painted bays: 5 minutes to apply for something real, 65 seconds to get your shoulders down, 0 minutes to send a text and be done.](docs/assets/github-social-preview.png)

Steadyish is a free iPhone and iPad app and a website for people in their 30s and 40s whose partner has cancer. It lists real programs with the catch spelled out, offers short resets that take about three minutes, and lends you texts for the group chat. It is not medical advice or therapy.

If you need a person right now, call or text 988 in the US. [SUPPORT.md](SUPPORT.md) has a second number.

## Try the part that says no

An AI model drafts the weekly cards, and 56 plain rules look for a reason to throw each one out. You can run the tone rules on your own computer. They need no keys and no network.

```bash
git clone https://github.com/radiofreelove/steadyish.git
cd steadyish
dart pub get
dart run steadyish_engine check-sentence --example
```

```text
"You can sit in the parked car for four minutes. Nobody is timing you."
  passes
"The form asks for two pay stubs and a letter from the clinic."
  passes
"Stay strong, warrior! Your cancer journey is a gift."
  rule 25 toxicPositivityReason: "Stay strong"
  rule 26 toxicHeroWarrior: "warrior"
  rule 27 patronizingSelfCareCliche: "cancer journey"
  rule 35 formExclamationMark: "!"
"Trust the universe and breathe in healing energy."
  rule 24 wooManifestOrEnergy: "Trust the universe"
"Don't forget to practice self-care, brave caregiver."
  rule 26 toxicHeroWarrior: "brave caregiver"
  rule 27 patronizingSelfCareCliche: "practice self-care"
"This miracle supplement cures scan anxiety."
  rule 23 wooMiracleOrCure: "miracle supplement"
```

You need [Flutter 3.50](https://docs.flutter.dev/get-started/install), which brings Dart 3.14 with it. Then try a sentence of your own:

```bash
dart run steadyish_engine check-sentence "Your sentence here."
```

## What is in the app

| Part | What it does |
| --- | --- |
| Lifelines | 24 US programs, from free house cleanings to flights, each with who it turns away and how long applying takes. A weekly check of their own pages sets the status. Up to four new cards a week, and then the list ends. |
| Resets | 12 short exercises for places like a parked car or a hold queue. A thumb rest on the screen paces your breathing with pulses you can feel and nobody hears. A recording or your device can read each one aloud, and every word is printed. |
| Shield | Two things for today and one to drop. Texts that answer a detox PDF politely. A question for the two of you that has nothing to do with cancer. |

A crisis card with 988 and the Cancer Support Helpline works without a connection.

There are no accounts, notifications, streaks, ads or analytics. What you save and type stays on your device. [How that is enforced](docs/privacy-and-security.md).

## Which AI does what

| Job | Model | Made by |
| --- | --- | --- |
| Picks stories and drafts the weekly cards | `gemini-helium` | Google |
| Reads the resets aloud | `gemini-3.8-flash-tts` | Google |
| Looks for quotes and numbers the source does not back up | `@cf/meta/llama-4-scout-17b-16e-instruct` | Meta |
| Looks for bad advice and bad tone | `@cf/mistralai/mistral-small-3.1-24b-instruct` | Mistral AI |

A card goes out only if every rule and both auditors let it through. Every request to Google says not to store it. Google still keeps the prompts and answers of paying customers for 55 days to look for misuse, and offers no switch for that. No request ever holds anything about a reader.

Claude, an AI model made by Anthropic, wrote the code and the first programs, resets and texts, and checked them against public sources. [More about the AI](docs/ai-use.md).

## What it may cost

Steadyish shares one Google credit with a sibling app, Chairside. Each layer is smaller than the one above it.

| Layer | Monthly limit | Who enforces it |
| --- | --- | --- |
| Google AI Ultra credit, both apps | $40 | Google |
| AI Studio project, both apps | $20 | Google |
| Steadyish alone | $10, with a warning at $8 | Our own ledger, before each request |

The website, the signed guide, the recordings, the database and the auditors run on free plans. [The caps](docs/spending-caps.md) and [the full bill](docs/costs.md).

## Where things are

| Folder | Holds |
| --- | --- |
| `packages/steadyish_core` | Wire format, signatures, the 56 rules, spending math, haptics, and the generator that keeps Swift, CSS and Dart in step |
| `packages/steadyish_engine` | The command line tool behind every workflow |
| `apps/steadyish_site` | The website, built as plain HTML and CSS without a line of JavaScript |
| `ios/Steadyish` | The app in the App Store: Swift and SwiftUI, no third-party code |
| `apps/steadyish_flutter` | A twin of the app for testing layouts on Linux. It is never shipped. |
| `config`, `prompts`, `edge`, `migrations` | Everything that decides what gets published |
| `test_vectors` | Cases that the Dart and the Swift tests both have to pass |
| `docs`, `wiki` | [Reference pages](docs/README.md) and [the shorter wiki](https://github.com/radiofreelove/steadyish/wiki) |

## Check us

- [Verify the signature of the live guide](docs/verify-an-edition.md) with `curl` and OpenSSL.
- [Read all 56 rules](docs/editorial-rules.md).
- [See what the plan said and what we did instead](docs/decisions/0013-where-the-build-differs-from-the-plan.md).
- [Report a closed program, a dead link or a card that sounds like a pamphlet](https://github.com/radiofreelove/steadyish/issues/new/choose).

[CONTRIBUTING.md](CONTRIBUTING.md) says how to help. The code has an [MIT license](LICENSE), and the fonts have [their own](THIRD_PARTY_NOTICES.md).

---

For Amanda, and for everyone sitting in the second chair trying to hold the whole house together.

Looking for plain-language cancer research updates instead? Visit our companion project, [Chairside](https://readchairside.com), at readchairside.com.

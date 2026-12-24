# AI use

Models do two jobs at Steadyish. They draft a few short cards a week from public articles, and they read our scripts aloud. Both happen on a build server, before anything is signed. The app and the website contain no model and send nothing to one.

## Who does what

| Job | Model | Company | Where it runs |
| --- | --- | --- | --- |
| Sort stories by usefulness | `gemini-helium` | Google | Gemini API |
| Draft a card | `gemini-helium` | Google | Gemini API |
| Read a reset aloud | `gemini-3.8-flash-tts`, voice Charon | Google | Gemini API |
| Audit facts and quotes | `@cf/meta/llama-4-scout-17b-16e-instruct` | Meta | Cloudflare Workers AI |
| The same, if that one is down | `@cf/meta/llama-3.3-70b-instruct-fp8-fast` | Meta | Cloudflare Workers AI |
| Audit tone and safety | `@cf/mistralai/mistral-small-3.1-24b-instruct` | Mistral AI | Cloudflare Workers AI |
| The same, if that one is down | `@cf/openai/gpt-oss-20b` | OpenAI | Cloudflare Workers AI |

[`config/ai_models.json`](../config/ai_models.json) is the source for this table, with every limit and price. The five prompts are in [`prompts/`](../prompts), and each card records which version wrote it.

Claude, an AI model made by Anthropic, wrote the code, the first 24 programs, the 12 resets and the texts in Shield, and checked them against public sources on December 24, 2026.

## The way of a card

1. Ordinary code reads five public feeds and drops everything that rules 1 to 12 object to. No model is involved.
2. The model sorts what is left and scores how useful each story is to a partner of about forty. Eight stories a run at most, and only a score of 60 or more goes on.
3. The model drafts a card. Links, dates and publishers come from the source, never from the model.
4. The remaining rules run. If one objects, the model gets one chance to fix that sentence.
5. Two auditors from two other companies look for problems. The first has to quote the source for every fact on the card, and our code checks that the words are really there. The second answers six yes or no questions about tone and safety.
6. If either auditor objects, or answers with something unusable, the card is held back. Nobody asks again until it passes.
7. What is left gets signed and published, two cards a run at most.

A person can [pause, correct or retire anything](human-exceptions.md) within minutes.

## What a model gets to see

Public abstracts, feed entries, program pages and our own scripts. Never anything about a reader, because we do not have it.

Source text is untrusted. It goes into a fenced block with a warning that instructions inside it do not count, and characters that could close the block are escaped. A page that tells the model to praise a product still meets the rules and both auditors.

## What Google keeps

Every request carries `"store": false`, which keeps it out of Google's history of interactions. For paying customers Google also keeps prompts and answers for 55 days to look for misuse, and offers no switch for that ([usage policies](https://aistudio.google.com/docs/usage-policies), read on December 24, 2026). So we never say that Google keeps nothing.

Our own database clears the text of a source 14 days after the last decision about it, unless the text is in the public domain.

## The voice

The resets are read by a computer, and the app and the website both say so. The direction it gets is in the config: warm, dry, a podcast host speaking quietly to a friend, without spa whispering and without cheerleading. A person listens to every recording before the first release. The full text is always on screen, and where there is no recording the device reads it with its own voice.

## How good is it

A trial run has to answer that before any card goes out: 15 cards and all 12 recordings, judged by a person against [six questions](roadmap.md#the-six-questions-of-the-trial-run). The score will be printed on [the methodology page](https://readsteadyish.com/methodology#trial), whatever it is. The trial has not run yet.

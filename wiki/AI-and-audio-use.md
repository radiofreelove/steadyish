Models draft a few cards a week from public articles and read our scripts aloud. They do it before the guide is signed. The app has no model in it, and nothing you type or tap reaches one.

| Job | Model | Company |
| --- | --- | --- |
| Sorts stories and drafts cards | `gemini-helium` | Google |
| Reads the resets | `gemini-3.8-flash-tts` | Google |
| Checks facts and quotes | `@cf/meta/llama-4-scout-17b-16e-instruct` | Meta |
| Stands in for it | `@cf/meta/llama-3.3-70b-instruct-fp8-fast` | Meta |
| Checks tone and safety | `@cf/mistralai/mistral-small-3.1-24b-instruct` | Mistral AI |
| Stands in for it | `@cf/openai/gpt-oss-20b` | OpenAI |

The checkers run at Cloudflare. They come from other companies than the writer, because models from one family tend to miss the same things.

Claude, an AI model made by Anthropic, wrote the code and the first set of programs, resets and texts, and checked them against public sources.

## What the models see

Public abstracts, feeds, program pages and our own scripts. Nothing about readers, because we have nothing about readers.

Google keeps what we send for 55 days to look for misuse, and nobody can switch that off. We do ask it to keep our requests out of its history.

## The voice

It is synthetic. It was told to sound like a podcast host speaking quietly to a friend, without whispering. The words are always on the screen, and if a recording is missing, your device reads them with its own voice.

## Mistakes

There will be some. Links, dates and publishers come from the source and never from a model, which rules out the worst kind. For the rest there is [a form](https://github.com/radiofreelove/steadyish/issues/new?template=tone_or_woo_flag.yml).

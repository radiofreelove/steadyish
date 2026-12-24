# 0005: One company writes, two others audit

Status: accepted

Date: 2026-12-24

## Context

Somebody has to read new studies and policy pages every week and boil them down to cards that take 90 seconds. No person will do that for years. A model will, and it will sometimes be wrong in a way that sounds right. The owner already has a credit with Google that nobody uses up.

## Decision

`gemini-helium` sorts stories and drafts cards. `gemini-3.8-flash-tts` reads the resets aloud. Every request says `"store": false`.

Then the draft has to survive three things. The 56 rules run in code. After them two auditors get the draft and the source: Llama 4 Scout looks for claims that the source does not support, and Mistral Small 3.1 looks for anything that could hurt a skeptical or frightened reader. Both run at Cloudflare. Both have to say yes, and both have to quote the source. Our own code then looks up the quote.

If an auditor does not answer, a second model takes its place, and the pair never comes from one company. [AI use](../ai-use.md) names them all.

## What else we looked at

Letting the writer check itself. Models from one family tend to share their mistakes.

One auditor. Two cost nothing extra on the free plan, and they look for different things.

No model at all, only a list of programs. The guide would work, and the Weekly Drop would not exist.

## Consequences

Fewer cards get through, and some good ones are set aside. That is the price we picked. Google keeps prompts and answers for 55 days to look for abuse, even with storage off. That is acceptable only because no reader's words are ever in a prompt.

A new model needs a price, a source, a date and the owner's yes.

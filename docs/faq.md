# FAQ

## Isn't this one more app where an AI talks to sad people?

No model talks to you. A model drafts a few cards a week from public articles, long before you open the app, and everybody gets the same signed file. [AI use](ai-use.md) lists every model and what it sees.

## Why should I believe a card that an AI wrote?

You should not have to. Every card links to its source, names a real limit, and has passed 56 rules in ordinary code plus two auditors from other companies that try to find something wrong with it. If either one objects, the card is held back. [Editorial rules](editorial-rules.md) has the list, and you can run the tone rules on your own computer.

## Why not use one of the therapy or meditation apps?

If one of them helps you, keep it. We made something smaller: three minutes, no account, no chime, and nothing that remembers whether you came back. Steadyish cannot replace a therapist and does not try to.

## How do you keep out toxic positivity?

With a list and a test for each entry. Rules 23 to 40 stop miracle talk, energy talk, `everything happens for a reason`, hero talk and advice to take a `bubble bath`. The pattern lists are in `packages/steadyish_core/lib/src/rules/patterns.dart`. The rules will miss things, so there is [a form](https://github.com/radiofreelove/steadyish/issues/new?template=tone_or_woo_flag.yml) for sentences that got through.

## Do the resets work?

Some of them, for some people, a little. Each reset names the kind of study behind it, links to it and says what is weak about it. Some of the studies did not test caregivers, and none tested our short versions. None of this treats anxiety, insomnia or depression.

## Why both touch and sound?

Because you may be in a waiting room with one free hand, or in a car with both eyes on the windshield. The pacer works in silence with your eyes open. The recording works with the screen locked. Every word is also printed. [Decision 9](decisions/0009-dual-modality-haptics-and-dry-audio.md) has the reasoning.

## Why does a program say Verify on Site?

Our weekly check could not tell. The page may have turned automated visitors away, or its wording was unclear. We say so instead of guessing, because an evening spent on a closed application is worse than a vague label. [Lifelines and the watchdog](lifelines-and-watchdog.md) explains all four labels.

## Why is my favorite program missing?

We may not know about it. [Tell us](https://github.com/radiofreelove/steadyish/issues/new?template=closed_grant_or_broken_link.yml), with a link to the page where people apply. [What earns a place](lifelines-and-watchdog.md#what-earns-a-place) has the criteria.

## Why only the US?

The leave laws, the copay funds and the insurance appeals are American, and so are the two phone numbers. A guide for another country would need its own programs, its own laws and somebody who knows them.

## What do you know about me?

Nothing you type, save or play leaves your device. Cloudflare delivers the files and sees the network address of each request, as any host does. We turned off the logging of single requests and get totals. [Privacy and security](privacy-and-security.md) has the details.

## Does Google keep what you send it?

Yes, for 55 days, to look for misuse. We ask Google not to store our requests, and it honors that for its history feature, but paying customers cannot switch off the misuse log. It holds public articles and our own scripts, and nothing about readers.

## How do two apps share one $40 credit?

The owner pays for a Google AI plan that includes $40 a month for the API. Steadyish and Chairside use it through one Google project with a limit of $20. Steadyish stops itself at $10. [Spending caps](spending-caps.md) has the arithmetic, including what happens if one app misbehaves.

## Who is behind this?

An independent project with one owner. It is not run by a hospital, a charity or a drug company. Claude, an AI model made by Anthropic, wrote the first version of the code, the programs, the resets and the texts. Google Antigravity looks after it.

## Can I copy it?

The code has an MIT license, so yes. Please replace the name, the dedication and the signing keys, and check every program yourself before you publish a list that people will rely on.

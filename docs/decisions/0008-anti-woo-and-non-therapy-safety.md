# 0008: Tone and safety as code

Status: accepted

Date: 2026-12-24

## Context

The people we write for hear `stay positive` from everyone they know. One sentence of that kind and they close the app. A sentence that sounds like medical advice can do worse. "Write in a sensitive tone" is an instruction that a model follows most of the time.

## Decision

56 rules in plain Dart decide what may appear. 18 of them are about tone and safety: no `miracle cure`, no energy talk, no `everything happens for a reason`, no `hero` and no `battle`, no advice about medicine, no claim to treat or diagnose. Any text that mentions suicide or a crisis has to carry 988.

Every rule has a number, a sentence that passes and a sentence that fails, and a test counts them. The rules run on the drafts, on the seeds, on every text in the interface, on the website and on this documentation. [Editorial rules](../editorial-rules.md) lists them all.

The numbers for a crisis do not depend on a rule alone. A guide without 988 is not a valid guide, and every reader refuses it. The engine also refuses to sign one without the Cancer Support Helpline. The app carries both from the first start.

## What else we looked at

A model that judges tone. We have one, as the second auditor. It comes after the rules, because it can be talked into things and a pattern cannot.

A human editor for each card. There is none at 11:13 on a Tuesday.

## Consequences

The rules are blunt. They stop some harmless sentences, and the documentation has to put a banned phrase in backticks to talk about it. They miss clever ones, which is why there is a public form for sentences that got through. The texts in Shield are exempt from most of the tone rules, because a text that turns down a miracle has to name it.

Steadyish cannot become a therapy app by accident. It would have to delete tests first.

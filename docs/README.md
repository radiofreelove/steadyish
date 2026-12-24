# Documentation

New here? Read the [overview](overview.md), then whichever question is nagging you.

## Start here

- [Overview](overview.md): who this is for, the three parts, and what we decided against
- [FAQ](faq.md): the hard questions first
- [Roadmap](roadmap.md): the phases, what each one has to prove, and what is still open

## Check our claims

- [Verify an edition](verify-an-edition.md): test the signature and a recording yourself
- [Editorial rules](editorial-rules.md): all 56, with where they apply
- [AI use](ai-use.md): which model does what, and what it gets to see
- [Spending caps](spending-caps.md): four layers, and the math behind them
- [Privacy and security](privacy-and-security.md): what is stored where, and what could go wrong
- [Costs](costs.md): every bill, including the ones that are zero

## How it works

- [Architecture](architecture.md)
- [Edition format](edition-format.md)
- [Lifelines and the watchdog](lifelines-and-watchdog.md)
- [Audio and haptics](audio-and-haptics.md)
- [Human exceptions](human-exceptions.md): the few things a person has to decide

## Product and design

- [Design system](design-system.md)
- [Design token pipeline](design-token-pipeline.md)
- [Accessibility](accessibility.md)
- [Reader app](reader-app.md)
- [Website](website.md)
- [App Store](app-store.md)

## Running it

- [Development](development.md): setup, commands and tests
- [Operations](operations.md): the calendar and five emergency playbooks
- [Agent handoff](agent-handoff.md): what a new maintainer has to know
- [Accounts and keys](setup/accounts.md)
- [Setup checklist](setup/meta-muse-checklist.md)
- [Going public checklist](setup/going-public.md)

## Decisions

Each one says what we chose, why, and what it costs us.

| Number | Decision |
| --- | --- |
| [0001](decisions/0001-dart-pub-workspace.md) | One Dart workspace for the logic |
| [0002](decisions/0002-static-signed-edition-and-hashed-audio.md) | One signed file, and recordings named by their hash |
| [0003](decisions/0003-native-swiftui-plus-flutter-harness.md) | A native app, and a Flutter twin to test it on Linux |
| [0004](decisions/0004-cloudflare-free-edge-and-d1.md) | Static files and one small database on Cloudflare |
| [0005](decisions/0005-gemini-helium-tts-with-cross-family-audit.md) | One company writes, two others audit |
| [0006](decisions/0006-modern-2027-design-system.md) | The spirit level |
| [0007](decisions/0007-coordinated-two-app-spend-caps.md) | Caps for two apps that share one credit |
| [0008](decisions/0008-anti-woo-and-non-therapy-safety.md) | Tone and safety as code |
| [0009](decisions/0009-dual-modality-haptics-and-dry-audio.md) | A pacer for the thumb and a dry voice for the ear |
| [0010](decisions/0010-equal-triad-product-architecture.md) | Three equal parts |
| [0011](decisions/0011-jaspr-zero-js-site-and-direct-upload.md) | A website without JavaScript, uploaded by our own code |
| [0012](decisions/0012-claude-to-antigravity-handoff.md) | Who builds and who maintains |
| [0013](decisions/0013-where-the-build-differs-from-the-plan.md) | Where the build differs from the plan |

[The template](decisions/0000-template.md) is for the next one.

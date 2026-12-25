# Overview

Steadyish is a free app and website for the partner of someone with cancer. It assumes you are about forty, still have a job, and close the tab when a page starts to whisper.

## Who it is for

You may be the one who drives to the clinic, keeps the insurance folder and answers the family texts, while also parenting, working or walking a dog. Most of what you get handed was written for a retired couple, or by somebody with strong feelings about candles.

Steadyish is written for one tired, skeptical reader. A sentence that would make that person roll their eyes gets cut, and a good part of the code exists to catch such sentences.

## Three equal parts

| Part | The problem | What it does |
| --- | --- | --- |
| Lifelines | Help exists, but you find out about it too late and learn who it turns away after the form. | Lists 24 US programs with the limits first, and checks their own pages every week. |
| Resets | You have three minutes in a parked car and no patience for a gong. | Offers 12 short exercises based on published studies, each with a note on how weak or strong the study is. |
| Shield | Forty people want an update, and one of them sent a PDF. | Lends you texts to send, a slate for today with room for two things, and questions about anything but cancer. |

No part is the main one. The tabs, the space on the website and the share of the work are meant to stay even, for reasons in [decision 10](decisions/0010-equal-triad-product-architecture.md).

## What it will not do

- Give medical advice, or stand in for therapy or crisis care. A card with 988 and the Cancer Support Helpline is always one tap away and works offline.
- Send notifications, keep streaks, or count how often you open it.
- Ask for an account, an email address or a diagnosis.
- Let you type to an AI model, or show you anything a model wrote for you alone. Everybody gets the same guide.
- List a program for money. There are no ads, sponsors or affiliate links.
- Run on Android. The Flutter app in this repository exists so that layouts can be tested on Linux.

## Two lines that stay word for word

One is the small print at the end of the About page and of the app's About sheet. The other points to a sibling project:

> Looking for plain-language cancer research updates instead? Visit our companion project, Chairside, at readchairside.com.

Both live in `packages/steadyish_core/lib/src/design/app_copy.dart`. Rule 55 refuses an edition when they change, and a check looks for them on the website, in the app and in the twin.

## Where to go next

[Architecture](architecture.md) shows how the pieces fit. [AI use](ai-use.md) says which model does what. [The FAQ](faq.md) starts with the questions we would ask.

# Architecture

Steadyish is one signed file and a few recordings, served as static files. Everything complicated happens before they are published, on GitHub's runners. The app downloads the file, checks the signature and shows it.

## The whole thing

```mermaid
flowchart LR
  SOURCES["Public feeds<br/>and program pages"]

  subgraph GITHUB["1. GitHub Actions, public and free"]
    ENGINE["steadyish_engine<br/>cards, watchdog, recordings"]
    SITE["steadyish_site<br/>website without JavaScript"]
    TESTS["Linux and Mac tests<br/>rules, layouts, screens"]
  end

  subgraph GOOGLE["2. Google Gemini, capped"]
    TEXT["gemini-helium<br/>sorts and drafts"]
    VOICE["gemini-3.8-flash-tts<br/>reads the resets"]
  end

  subgraph CLOUDFLARE["3. Cloudflare, free plan"]
    AUDIT["Workers AI<br/>two auditors"]
    D1["D1 database<br/>state and ledgers"]
    EDITION["Worker steadyish-edition<br/>guide and recordings"]
    WEB["Worker steadyish-site<br/>web pages"]
  end

  subgraph READER["4. The reader's device"]
    APP["Swift app<br/>checks, then shows"]
    BROWSER["Any browser"]
  end

  SOURCES --> ENGINE
  ENGINE --> TEXT
  ENGINE --> VOICE
  ENGINE --> AUDIT
  ENGINE <--> D1
  ENGINE -- "signed" --> EDITION
  SITE --> WEB
  EDITION --> APP
  WEB --> BROWSER
```

Neither Worker contains a program. They serve files, so there is nothing to attack and nothing to pay for.

## What is in the repository

| Folder | What it is |
| --- | --- |
| `packages/steadyish_core` | The logic, in plain Dart without network access: data types, signatures, 56 rules, spending math, haptic patterns, app state, colors |
| `packages/steadyish_engine` | The command line tool that finds, drafts, checks, records, signs and publishes. It also checks this repository. |
| `apps/steadyish_site` | The website, built with Jaspr into plain HTML and CSS |
| `apps/steadyish_flutter` | A twin of the app for tests on Linux. It never ships. |
| `ios/Steadyish` | The app: Swift 6 and SwiftUI, for iPhone and iPad |
| `config/` | The facts: programs, resets, texts, colors, models, prices, keys |
| `test_vectors/` | Eight files of cases that Dart and Swift both have to get right |

The first four are members of [one Dart workspace](decisions/0001-dart-pub-workspace.md) with one lock file.

## One set of rules in two languages

The app has to be Swift, and the engine is Dart. Two things keep them from drifting apart.

First, Dart writes a Swift file. `dart run steadyish_engine codegen` turns the config and the Dart types into [`SteadyishContract.swift`](../ios/Steadyish/Generated/SteadyishContract.swift), with every enum, limit, color, text and key. [The token pipeline](design-token-pipeline.md) has the details. CI fails when the file is stale.

Second, both languages run the same cases. The files in `test_vectors/` hold signatures, damaged editions, haptic patterns, filled-in texts, color contrasts, layout rules and app events, each with the expected result. Dart writes them, and the Swift tests have to agree with every one.

## A guide from start to finish

1. The seed files in `config/` hold the 24 programs, 12 resets and the texts. `migrate` copies them into D1.
2. Every Monday the [watchdog](lifelines-and-watchdog.md) reads the programs' pages and sets their status.
3. On Tuesdays and Fridays the engine looks for news and [drafts up to two cards](ai-use.md#the-way-of-a-card).
4. The publisher puts the current state together, runs the rules over all of it, signs the bytes, uploads them in one step and reads them back from the public address.
5. The app fetches the file when its copy is older than 6 hours. If anything fails, it keeps the copy it has. A guide also ships inside the app, so the first start needs no connection.

## When something fails

| What fails | What a reader notices |
| --- | --- |
| A model, a prompt or an auditor | Nothing. There is no new card this week. |
| The database | Nothing. No paid request goes out without the ledger, and nothing is published. |
| GitHub or the schedule | The guide gets older. The app always shows the date it carries. |
| Cloudflare | The app shows its last copy, and the website is away. |
| The network on the phone | The guide, the texts, the pacer and the crisis card work. New recordings do not. |

A failed run never publishes half a guide. A deploy swaps the whole folder at once, and a wrong read-back fails the run.

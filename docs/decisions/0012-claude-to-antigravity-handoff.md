# 0012: One builder, then one maintainer

Status: accepted

Date: 2026-12-24

## Context

The owner has a job and a life, and about 15 minutes a month for this. Several AI agents can each do part of the work. If all of them change things at once, nobody knows why something is the way it is.

## Decision

The agents take turns. Meta Muse guided the owner through the accounts. Claude built the first version on a branch and stops at the pull request. After the owner's yes, Google Antigravity launches it and maintains it from then on.

Nothing important lives in a conversation. The standing orders are in `AGENTS.md`, the reasons are in these decisions, the routines are in three skills, and ten checks compare the documents with the code. When `CLAUDE.md` and `AGENTS.md` disagree, `AGENTS.md` wins.

No agent asks for a key. Keys go from their source straight into GitHub, where only `main` can use them, so the builder has never seen one.

## What else we looked at

One agent for everything. The builder is good at the first version, and the maintainer already sits where the schedules, the issues and the Google bill are.

A human maintainer. There is none.

## Consequences

The builder could not try a single live request, so the first run after the merge is a real test. [Agent handoff](../agent-handoff.md) lists what has never happened yet.

Any agent that can read these files can take over. If Antigravity goes away, the next one starts with the same page.

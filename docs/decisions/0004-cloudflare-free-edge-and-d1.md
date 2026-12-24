# 0004: Static files and one small database on Cloudflare

Status: accepted

Date: 2026-12-24

## Context

Steadyish may not add to the owner's bills. The engine needs a place for its files, and it has to remember what it has seen, what it has published and what it has spent.

## Decision

Two Workers on Cloudflare's free plan serve files. `steadyish-site` has the website, and `steadyish-edition` has the guide and the recordings. Neither contains a program. Cloudflare does not charge for requests to static files.

The engine remembers things in one D1 database, `steadyish-state`, which it reaches over the REST API. No reader's request ever touches the database.

If the database does not answer, the engine makes no paid call and publishes nothing.

## What else we looked at

- GitHub Pages. It cannot set the security headers that the website promises.
- An object store for the recordings. They fit into the limits for static files, so a store would be one more bill to watch.
- A file in the repository in place of the database. Two runs could overwrite each other, and everybody could read the drafts.

## Consequences

An upload always names every file, so the engine first downloads the recordings that are already online and checks them. If one is missing, the upload stops and the old version stays.

The free plan has limits: 20,000 files, 25 MB a file, 100,000 rows written a day. We use a small part of each. If Cloudflare ends the free plan, the files can move to any static host in an afternoon, and the database can move to any SQLite.

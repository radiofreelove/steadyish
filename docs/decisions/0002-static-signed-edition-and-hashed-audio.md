# 0002: One signed file, and recordings named by their hash

Status: accepted

Date: 2026-12-24

## Context

Readers rely on the guide for money and travel, so a changed link does damage. The guide is about 60 KB and changes two or three times a week. We want no server that could learn who reads it.

## Decision

The whole guide is one JSON file, the edition. It is signed with Ed25519 and served as a static file at `/edition/v1/latest.json`. The app verifies the signature over the exact bytes before it parses them.

Recordings are static files too. Their names contain their SHA-256 digest, and the signed guide lists each digest. One signature therefore covers every recording. A clip whose bytes do not match is thrown away.

The app contains two public keys, one in use and one waiting. [Edition format](../edition-format.md) has the details, and [Verify an edition](../verify-an-edition.md) lets anybody repeat the check.

## What else we looked at

An API with a database behind it. It could send smaller answers, but it would see every request, it would cost money, and it could fail at 3 in the morning.

Trusting HTTPS alone. HTTPS protects the way from the server to the phone. A signature also protects against a server that has been taken over.

## Consequences

Any static host could serve Steadyish, and every reader gets the same file. The app works from its last copy when there is no connection.

Each update downloads the whole guide again. Two private keys have to be kept safe. A new kind of status or category needs a new version of the format, because an old app refuses a guide that contains a value it does not know.

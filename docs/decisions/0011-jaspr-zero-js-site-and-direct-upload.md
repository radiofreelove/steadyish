# 0011: A website without JavaScript, uploaded from Dart

Status: accepted

Date: 2026-12-24

## Context

The website shows all 24 programs to people who do not want an app or do not have an iPhone, and tells everybody else what the app is. It has to load on hospital wifi, work with a screen reader, and keep the promise that nobody is counted. The rest of the project is Dart, and nobody wants to maintain a second toolchain for nine pages.

## Decision

Jaspr renders nine pages to plain HTML and CSS with one command, `dart run steadyish_site`. There is no script, and the header `Content-Security-Policy` forbids any. Choosing, filtering and the breathing pacer on the front page work with radio buttons, `:has()`, `details` and CSS animations.

`steadyish_engine deploy-site` uploads the files with Cloudflare's Direct Upload. It hashes each file with BLAKE3, sends what is new, and then fetches the live pages to see that each one arrived with its headers.

## What else we looked at

A generator from the JavaScript world. It brings hundreds of packages for pages that need none of them.

Cloudflare's own command line tool, Wrangler. It needs Node, which nothing else here does.

Copying the pages by hand. There are nine, and they show live data.

## Consequences

Some things are harder. There is no button that copies a text, so one click selects it. The pacer can be started and stopped, but it cannot pause in the middle of a breath and go on from there.

The uploader is about 260 lines of our own Dart, and BLAKE3 comes from the package `hashlib`. If Cloudflare changes the upload interface, the deploy turns red and the old website stays online.

# Website

[readsteadyish.com](https://readsteadyish.com/) has nine pages, no JavaScript, no cookies, and nothing from another company. Jaspr turns Dart into plain HTML on our build server, and Cloudflare serves the files. [Decision 11](decisions/0011-jaspr-zero-js-site-and-direct-upload.md) has the reasons.

## Pages

| Address | What is there |
| --- | --- |
| `/` | What Steadyish is, and a preview of the app that works, with a few programs, one reset and a few texts |
| `/field-guide` | All 24 programs with their limits and labels, and the cards of the Weekly Drop |
| `/methodology` | How a card gets made, all 56 rules, the models and the limits, and the score of the trial run |
| `/about` | Who it is for, who writes it, the dedication |
| `/corrections` | What we got wrong, newest first |
| `/accessibility` | What a reader can count on, and what nobody has tested yet |
| `/privacy` | What is fetched and what is stored |
| `/support` | People to call first, then help with the app |
| `/edition/v1/latest.json` | The signed guide, served by a second Worker |
| `/.well-known/security.txt` | Where to report a security problem |

The ninth page is the one for wrong addresses. Recordings are under `/audio/v1/`.

## The preview without JavaScript

The front page has a small model of the app. Its tabs and its light switch are real radio buttons, and the CSS selector `:has()` shows the part that belongs to the chosen one. Keyboards and screen readers treat them as what they are. In a browser that does not know `:has()`, all three parts are shown one after another. The programs and texts inside come from the same guide as the app, and the breathing preview takes its timing from the first reset.

The filters on the field guide work the same way. In the preview, longer texts use `details`, so they open and close without a script. The field guide shows everything at once and prints well.

## Building and looking at it

```bash
dart run steadyish_site
dart test apps/steadyish_site
```

The first command writes 19 files to `build/site`. It reads `config/` and, with `--edition FILE`, a signed guide, so the pages show the current status of each program. The same input always gives the same bytes. The name of the stylesheet contains its hash.

The largest page is the field guide, at about 57 KB before compression. The three fonts are 82 KB together, limited to Latin letters, and come from our own server.

## Putting it online

`site-deploy.yml` runs after a merge that touches the site, and after every run that may have changed the guide. It

1. runs the site's tests,
2. downloads the live guide, checks its signature and builds the pages from it,
3. refuses to go on if any page contains a script,
4. uploads the files that changed with Cloudflare's Direct Upload, named by their BLAKE3 hash, and switches to the new version in one step,
5. reads every file back from `readsteadyish.com` and every page from the preview address, and compares the bytes and the headers.

There is no Node.js and no Wrangler in any of this. The uploader is a few hundred lines of Dart in `packages/steadyish_engine/lib/src/deploy/`.

[`edge/site_headers`](../edge/site_headers) holds the security headers. The strictest one is a content policy of `default-src 'none'` with `script-src 'none'`: even if somebody managed to put a script on a page, a browser would not run it.

## Changing a page

Pages are in `apps/steadyish_site/lib/src/pages/`, and styles are in `web/styles/site.css`. The tests refuse a color that is not a design token, a class that nothing uses, and a page that loads anything from elsewhere. The tone rules read every sentence.

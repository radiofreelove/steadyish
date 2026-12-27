# Website

[readsteadyish.com](https://readsteadyish.com/) has nine pages, no JavaScript, no cookies, and nothing from another company. Jaspr turns Dart into plain HTML on our build server, and Cloudflare serves the files. [Decision 11](decisions/0011-jaspr-zero-js-site-and-direct-upload.md) has the reasons.

## Pages

| Address | What is there |
| --- | --- |
| `/` | A question, three painted levels with the things themselves, and a breathing pacer that works |
| `/field-guide` | All 24 programs with their limits and labels, and the cards of the Weekly Drop |
| `/methodology` | How a card gets made, all 56 rules, the models and the limits, and the score of the trial run |
| `/about` | Who it is for, what it leaves out and who pays for it |
| `/corrections` | What we got wrong, newest first |
| `/accessibility` | What a reader can count on, and what nobody has tested yet |
| `/privacy` | What is fetched and what is stored |
| `/support` | People to call first, then help with the app |
| `/edition/v1/latest.json` | The signed guide, served by a second Worker |
| `/.well-known/security.txt` | Where to report a security problem |

The ninth page is the one for wrong addresses. Recordings are under `/audio/v1/`.

## The front page

It opens with "Got a minute?" and three answers in huge numbers: 5 minutes to apply for something real, 65 seconds to get your shoulders down, or none at all, for a text you can send and be done with. Below that the page goes down through the levels of the app, each with its own paint.

The visitor gets the things themselves here and no pictures of an app. The Lifelines level files all 24 programs under the minutes their forms take, and picking one opens its card, catch included. The Resets level lists all 12 moments beside a Pocket Stone that paces real breaths. The Shield level has all the texts and all the questions of Still Us. Everything comes from the same guide that the app reads.

## How it works without JavaScript

Every choice is a real radio button or checkbox, and the CSS selector `:has()` shows what belongs to it. Keyboards and screen readers treat them as what they are. The filters on the field guide work the same way, and long passages use `details`.

The pacer is a checkbox and an animation. `apps/steadyish_site/lib/src/breath.dart` turns the pattern of each reset into keyframes: the steps of the stone rise and sink, the word changes, and a counter runs along. For a visitor whose browser asks for less motion the stone holds still, and the word and the count keep time.

The light switch on the front page has three positions: like the device, day, or evening. It changes the colors through the tokens file and stores nothing, so the next page follows the device again. A browser that knows neither `:has()` nor `light-dark()` shows everything one after another, in plain daylight.

## Painted titles

The title of a page runs from one side of the wall to the other. CSS cannot fit a line to a width, so the widths of the letters are measured beforehand. `tool/fit_titles.py` takes the words from the built pages, looks up their outlines in the font, and writes the result between two marks in `site.css`:

```bash
dart run steadyish_site
/tmp/fonts-venv/bin/python tool/fit_titles.py
dart run steadyish_site
```

Run it whenever the words of a title change. The first lines of the script say how to install what it needs. On a phone each part of a title has a line of its own, and on a wider window the whole title is one line.

## Building and looking at it

```bash
dart run steadyish_site
dart test apps/steadyish_site
```

The first command writes 20 files to `build/site`. It reads `config/` and, with `--edition FILE`, a signed guide, so the pages show the current status of each program. The same input always gives the same bytes. Each stylesheet contains its hash in its name.

The front page is the largest one: 26 KB on the way to the browser, and 129 KB unpacked, because all programs, moments and texts are in it. Non-home pages load only the shared stylesheet (`assets/site.<hash>.css`, under 10 KB compressed), while the front page also loads `assets/home.<hash>.css` for the three levels and breathing pacer. The tests stop a page at 30 KB, the shared stylesheet at 10 KB, and both stylesheets together at 18 KB, all compressed. The three fonts are 139 KB together, limited to Latin letters, and come from our own server.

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

Pages are in `apps/steadyish_site/lib/src/pages/`, the three levels of the front page in `lib/src/levels/`, and styles in `web/styles/site.css` (shared) and `web/styles/home.css` (front page). The tests refuse a color that is not a design token, a class that nothing uses, and a page that loads anything from elsewhere. The tone rules read every sentence.

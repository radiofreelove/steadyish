# Third-party notices

The code in this repository has an [MIT license](LICENSE). The parts below belong to other people.

## Fonts

The three font families have the SIL Open Font License 1.1. The full license sits next to each font in this repository, and the app carries a copy of each one.

### Besley

Copyright 2020 The Besley Project Authors (https://github.com/indestructible-type/Besley)

License: [OFL-1.1](assets/fonts/display/OFL.txt). Source: [github.com/indestructible-type/Besley](https://github.com/indestructible-type/Besley), commit `eb8b1b7f62f9`, taken from the [Google Fonts repository](https://github.com/google/fonts/blob/main/ofl/besley/Besley%5Bwght%5D.ttf) on 2026-12-24.

| File | SHA-256 |
| --- | --- |
| `assets/fonts/display/Besley-Display.ttf` | `c047496b896096154cadc5d07ac0c245a553f9ba770a6461ad19493e90f4b27e` |
| `assets/fonts/display/Besley-Display.woff2` | `11274d58a5069c232d6809caf57806c0390fe3ef1e5bb068f2b55fb654252c31` |

### Atkinson Hyperlegible Next

Copyright 2020-2024 The Atkinson Hyperlegible Next Project Authors (https://github.com/googlefonts/atkinson-hyperlegible-next)

License: [OFL-1.1](assets/fonts/body/OFL.txt). Source: [github.com/googlefonts/atkinson-hyperlegible-next](https://github.com/googlefonts/atkinson-hyperlegible-next), commit `7925f50f649b`, taken from the [Google Fonts repository](https://github.com/google/fonts/blob/main/ofl/atkinsonhyperlegiblenext/AtkinsonHyperlegibleNext%5Bwght%5D.ttf) on 2026-12-24.

| File | SHA-256 |
| --- | --- |
| `assets/fonts/body/AtkinsonHyperlegibleNext.ttf` | `57e1a4308051899a7b64b2101b11cad6d276dd25f46be1e68b8c34c68861f40f` |
| `assets/fonts/body/AtkinsonHyperlegibleNext.woff2` | `fc7e7a94c3d459daf3d43895b2ea039a5ec8c99220692ddffb3473022cfb7535` |

### Atkinson Hyperlegible Mono

Copyright 2020-2024 The Atkinson Hyperlegible Mono Project Authors (https://github.com/googlefonts/atkinson-hyperlegible-next-mono)

License: [OFL-1.1](assets/fonts/mono/OFL.txt). Source: [github.com/googlefonts/atkinson-hyperlegible-next-mono](https://github.com/googlefonts/atkinson-hyperlegible-next-mono), commit `154d50362016`, taken from the [Google Fonts repository](https://github.com/google/fonts/blob/main/ofl/atkinsonhyperlegiblemono/AtkinsonHyperlegibleMono%5Bwght%5D.ttf) on 2026-12-24.

| File | SHA-256 |
| --- | --- |
| `assets/fonts/mono/AtkinsonHyperlegibleMono.ttf` | `fa669143e0f0130f24477bd9f7052477fd7ffc3b8efb34557bffdf6b5cb2ca66` |
| `assets/fonts/mono/AtkinsonHyperlegibleMono.woff2` | `6c4be8ccbe92bc59b9db590e59297b54e01546e32f84cfaf337e7fca6c7f7305` |

We changed the files: fewer weights, Latin characters only, and a default style named Regular. The app's copy of Besley also has a tighter line box. The outlines are untouched. [`tool/subset_fonts.py`](tool/subset_fonts.py) makes the same files again from the originals. None of the three licenses reserves a font name.

## The iOS app

The app has zero third-party Swift packages, frameworks or scripts. Apart from the fonts, everything in it is our own code or part of iOS.

## Dart packages

These run on a developer's computer or a build server. None of them ships in the app, and none of their code reaches the website, which is plain HTML and CSS. The exact versions are in [`pubspec.lock`](pubspec.lock).

| Package | License | Used for |
| --- | --- | --- |
| `args` | BSD-3-Clause | Command line options |
| `crypto` | BSD-3-Clause | SHA-256 |
| `cryptography` | Apache-2.0 | Ed25519 signatures |
| `hashlib` | BSD-3-Clause | BLAKE3, the hash Cloudflare names files by |
| `html` | MIT | Reading web pages |
| `jaspr` | MIT | Building the website |
| `lints` | BSD-3-Clause | Code style |
| `path` | BSD-3-Clause | File paths |
| `test` | BSD-3-Clause | Tests |
| `xml` | MIT | Reading feeds |
| `yaml` | MIT | Reading workflow files |

The test twin of the app uses Flutter, which has a BSD-3-Clause license.

## Tools on the build server

FFmpeg turns recordings into small files, and XcodeGen writes the Xcode project. Both run as separate programs and are not part of what we ship.

## Studies and programs

Cards and resets describe studies and programs in our own words and link to them. Titles and names belong to their owners. We are not connected to any program in the field guide, and being listed is not an endorsement by either side.

# Third-party notices

The code in this repository has an [MIT license](LICENSE). The parts below belong to other people.

## Fonts

The three font families have the SIL Open Font License 1.1. The full license sits next to each font in this repository, and the app carries a copy of each one.

### Anybody

Copyright 2020 The Anybody Project Authors (https://github.com/Etcetera-Type-Co/Anybody)

License: [OFL-1.1](assets/fonts/display/OFL.txt). Source: [github.com/googlefonts/Anybody](https://github.com/googlefonts/Anybody), commit `fe7b55cf9d15`, taken from the [Google Fonts repository](https://github.com/google/fonts/blob/main/ofl/anybody/Anybody%5Bwdth,wght%5D.ttf) on 2026-12-25.

| File | SHA-256 |
| --- | --- |
| `assets/fonts/display/Anybody.ttf` | `a7537bd3fa6ad07e25a22da251548c90b5c3199f58eead1738d6c9d7568c151c` |
| `assets/fonts/display/Anybody.woff2` | `ec999e2fbaa1441d74f3040d8a2b63f14267deb186e7d1e4b53d1fd1fc1802e6` |

### Radio Canada

Copyright 2019 The Radio-Canada Project Authors (https://github.com/cbcrc/radiocanadafonts)

License: [OFL-1.1](assets/fonts/body/OFL.txt). Source: [github.com/googlefonts/radiocanadafonts](https://github.com/googlefonts/radiocanadafonts), commit `61a4efa847d6`, taken from the [Google Fonts repository](https://github.com/google/fonts/blob/main/ofl/radiocanada/RadioCanada%5Bwdth,wght%5D.ttf) on 2026-12-25.

| File | SHA-256 |
| --- | --- |
| `assets/fonts/body/RadioCanada.ttf` | `2270baf098b2acfa3be2860f1a6ff40a12a62b3b13637062a141a1aab449f58c` |
| `assets/fonts/body/RadioCanada.woff2` | `2661b9e4e45ec7e072fbf6b1aca5155832f4175147031443537faf5fa1241b6d` |

### Martian Mono

Copyright 2021 The Martian Mono Project Authors (https://github.com/evilmartians/mono)

License: [OFL-1.1](assets/fonts/mono/OFL.txt). Source: [github.com/googlefonts/mono](https://github.com/googlefonts/mono), commit `17865aac562a`, taken from the [Google Fonts repository](https://github.com/google/fonts/blob/main/ofl/martianmono/MartianMono%5Bwdth,wght%5D.ttf) on 2026-12-25.

| File | SHA-256 |
| --- | --- |
| `assets/fonts/mono/MartianMono.ttf` | `69dce4826705cca5898181d3f7622026ab4b8cde4d8fb1f6ca70faf02d4371e5` |
| `assets/fonts/mono/MartianMono.woff2` | `27f73b488a43b5b18fe0edd82ed70968060beab8a17eaf1f212a8b08b3c87d05` |

We changed the files. Each one keeps only the weights and widths the design uses and only Latin characters, and its default style is named Regular. The outlines and the line spacing are as their designers drew them. [`tool/subset_fonts.py`](tool/subset_fonts.py) makes the same files again from the originals. None of the three licenses reserves a font name.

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

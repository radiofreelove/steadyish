#!/usr/bin/env python3
"""Turns the drawings into pictures: the app icons and the two link previews.

`steadyish_engine codegen` writes the icon as SVG, from the design tokens and
the shape of the Pocket Stone. This script photographs those drawings and lays
out the previews in the same paint and letters. Run it after changing a color,
the stone or the words on a preview:

    dart run steadyish_engine codegen
    python3 -m venv /tmp/fonts-venv
    /tmp/fonts-venv/bin/pip install fonttools==4.69.1 pillow==13.0.0
    /tmp/fonts-venv/bin/python tool/draw_art.py [path to Chrome]

The pictures are committed, so nobody needs this to build anything. Each icon
remembers which drawing it was made from, and a test compares the two.
"""

import hashlib
import json
import pathlib
import subprocess
import sys
import tempfile

from PIL import Image
from PIL.PngImagePlugin import PngInfo

from fit_titles import fit

ROOT = pathlib.Path(__file__).resolve().parent.parent
BRAND = ROOT / "assets/brand"
WEB = ROOT / "apps/steadyish_site/web"
APP_ICON = ROOT / "ios/Steadyish/Resources/Assets.xcassets/AppIcon.appiconset"
CHROME = sys.argv[1] if len(sys.argv) > 1 else "chromium"

PAINT = json.loads((ROOT / "config/design_tokens.json").read_text())["palettes"]["daylight"]["zones"]

# The three answers of the front page, each in the paint of its level. The last
# number is the width of the letters, so that all three have one height.
BAYS = [
    ("lifelines", 5, "MIN", "Apply for something real", 150),
    ("resets", 65, "SEC", "Get your shoulders down", 100),
    ("shield", 0, "MIN", "Send a text and be done", 150),
]

STYLE = f"""
@font-face {{ font-family: Display; font-weight: 600 900; font-stretch: 50% 150%;
  src: url({(ROOT / "assets/fonts/display/Anybody.ttf").as_uri()}) }}
@font-face {{ font-family: Body; font-weight: 400 700; font-stretch: 75% 100%;
  src: url({(ROOT / "assets/fonts/body/RadioCanada.ttf").as_uri()}) }}
@font-face {{ font-family: Mono; font-weight: 400 800;
  src: url({(ROOT / "assets/fonts/mono/MartianMono.ttf").as_uri()}) }}
* {{ box-sizing: border-box; margin: 0 }}
body {{ display: grid; grid-template: 41% 59% / repeat(3, 1fr); overflow: hidden }}
.title, b {{ font: 900 1em / .88 Display; white-space: nowrap }}
.title {{ grid-column: 1 / -1; align-self: center; margin-left: var(--pad); line-height: 1 }}
.painted {{ font-size: calc(var(--wall) / var(--em)); font-stretch: var(--w);
  text-indent: calc(var(--l) * -1em) }}
.name {{ position: relative; z-index: 1; display: flex; font-size: calc(var(--wall) / 6.4); translate: 0 32px }}
.ish {{ margin-left: .06em; padding: .07em .2em .16em; border-radius: .24em;
  rotate: -6deg; translate: 0 -.04em; transform-origin: 0 100% }}
.bay {{ padding: 6.4% 0 0 var(--pad); font-size: calc(var(--wall) * .172) }}
.bay > div {{ display: flex; align-items: baseline; gap: 12px }}
.bay i {{ font: 700 33px / 1 Mono }}
.bay p {{ width: 290px; margin-top: 26px; font: 650 31px / 1.2 Body; text-wrap: balance }}
"""


def painted(words: str, length: float) -> str:
    """A title from wall to wall, its ink length em long."""
    return f'<h1 class="title painted" style="--em: {length}; {fit(words, length)}">{words}</h1>'


def name() -> str:
    """The name the way it stands on the website."""
    wall = PAINT["lifelines"]["field"]
    return (
        '<h1 class="title name">steady<span class="ish" '
        f'style="background: {wall["text"]}; color: {wall["fill"]}">ish</span></h1>'
    )


def preview(width: int, height: int, title: str) -> str:
    """A title over the three bays of the garage."""

    def wall(zone: str) -> str:
        paint = PAINT[zone]["field"]
        return f'background: linear-gradient({paint["fill"]}, {paint["low"]}); color: {paint["text"]}'

    bays = "".join(
        f'<div class="bay" style="{wall(zone)}"><div>'
        f'<b style="font-stretch: {letters}%">{number}</b><i>{unit}</i></div><p>{words}</p></div>'
        for zone, number, unit, words, letters in BAYS
    )
    paint = PAINT["lifelines"]["field"]
    return (
        f'<!DOCTYPE html><meta charset="utf-8"><style>{STYLE}</style>'
        f'<body style="--pad: 48px; --wall: {width - 96}px; width: {width}px; height: {height}px; '
        f'background: {paint["fill"]}; color: {paint["text"]}">{title}{bays}'
    )


def photograph(page: str, out: pathlib.Path, width: int, height: int, note: str | None = None) -> None:
    """Saves a page as a PNG without transparency, which Apple insists on."""
    with tempfile.TemporaryDirectory() as folder:
        source, raw = pathlib.Path(folder) / "page.html", pathlib.Path(folder) / "raw.png"
        source.write_text(page)
        subprocess.run(
            [
                CHROME, "--headless", "--no-sandbox", "--hide-scrollbars",
                "--allow-file-access-from-files", "--force-device-scale-factor=1",
                "--disable-background-networking", "--disable-component-update",
                f"--window-size={max(width, 500)},{height + 200}",
                "--virtual-time-budget=2000", f"--screenshot={raw}", source.as_uri(),
            ],
            check=True,
            capture_output=True,
        )
        info = PngInfo()
        if note:
            info.add_text("Drawn from", note)
        with Image.open(raw) as image:
            image.convert("RGB").crop((0, 0, width, height)).save(out, optimize=True, pnginfo=info)
    print(out.relative_to(ROOT))


def icon(drawing: str, out: pathlib.Path, size: int) -> None:
    """Photographs one of the icons in assets/brand."""
    svg = (BRAND / drawing).read_bytes()
    page = (
        '<!DOCTYPE html><meta charset="utf-8"><body style="margin: 0">'
        f'<img src="{(BRAND / drawing).as_uri()}" style="display: block; width: {size}px">'
    )
    photograph(page, out, size, size, note=hashlib.sha256(svg).hexdigest())


def main() -> None:
    """Writes every picture."""
    icon("icon.svg", APP_ICON / "icon.png", 1024)
    icon("icon-dark.svg", APP_ICON / "icon-dark.png", 1024)
    icon("icon-tinted.svg", APP_ICON / "icon-tinted.png", 1024)
    icon("icon.svg", WEB / "apple-touch-icon.png", 180)
    photograph(preview(1200, 630, painted("Got a minute?", 5.75)), WEB / "social-card.png", 1200, 630)
    photograph(preview(1280, 640, name()), ROOT / "docs/assets/github-social-preview.png", 1280, 640)


if __name__ == "__main__":
    main()

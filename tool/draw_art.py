#!/usr/bin/env python3
"""Draws the icon and the two social pictures from the design tokens.

The mark is the window of a spirit level. The vial runs off both edges, since a
whole vial would look like a pill, and the bubble sits a little off center.

Usage: tool/draw_art.py [path to Chromium]
Needs Python 3 and a Chromium or Chrome program. The output is committed, so
nobody has to run this to build anything.
"""

import json
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOKENS = json.loads((ROOT / "config/design_tokens.json").read_text())["palettes"]
CHROMIUM = sys.argv[1] if len(sys.argv) > 1 else "chromium"
GRAY = {
    "bubble": "#FFFFFF",
    "vial": "#B4B4B4",
    "vial_edge": "#7C7C7C",
    "vial_mark": "#000000",
    "background": "#000000",
}


def colors(name):
    """The five colors of the mark in one palette."""
    p = TOKENS[name]
    dark = name.startswith("evening")
    keys = ("bubble", "vial", "vial_edge", "vial_mark")
    return {k: p[k] for k in keys} | {
        "background": p["canvas"] if dark else p["cta_fill"]
    }


def mark(c, radius=0, small=False):
    """The mark on a 1024-point square. `small` is bolder, for browser tabs."""
    top, bottom, line = (222, 802, 52) if small else (312, 712, 28)
    left, right, tick = (290, 734, 62) if small else (318, 706, 34)
    x, y, w, h = (404, 324, 412, 270) if small else (396, 384, 356, 178)
    corner = f' rx="{radius}"' if radius else ""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<defs>
<linearGradient id="fluid" x1="0" y1="0" x2="0" y2="1">
<stop offset="0" stop-color="{c['bubble']}"/>
<stop offset=".16" stop-color="{c['vial']}"/>
<stop offset=".78" stop-color="{c['vial']}"/>
<stop offset="1" stop-color="{c['vial_edge']}"/>
</linearGradient>
<clipPath id="edge"><rect width="1024" height="1024"{corner}/></clipPath>
</defs>
<g clip-path="url(#edge)" stroke="{c['vial_mark']}">
<rect width="1024" height="1024" fill="{c['background']}" stroke="none"/>
<rect y="{top}" width="1024" height="{bottom - top}" fill="url(#fluid)" stroke="none"/>
<path d="M0 {top}H1024M0 {bottom}H1024" stroke-width="{line}"/>
<path d="M{left} {top}V{bottom}M{right} {top}V{bottom}" stroke-width="{tick}"/>
<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{h // 2}" fill="{c['bubble']}" stroke-width="{line - 4}"/>
</g>
</svg>
"""


def picture(width, height):
    """The front page's headline over its level, for link previews."""
    p = TOKENS["daylight"]
    step = 40
    bar = height - 150
    font = (ROOT / "assets/fonts/display/Besley-Display.ttf").as_uri()
    body = (ROOT / "assets/fonts/body/AtkinsonHyperlegibleNext.ttf").as_uri()
    middle = 400
    return f"""<!DOCTYPE html><meta charset="utf-8"><style>
@font-face {{ font-family: D; src: url({font}); font-weight: 500 800 }}
@font-face {{ font-family: B; src: url({body}); font-weight: 400 700 }}
* {{ box-sizing: border-box; margin: 0 }}
body {{ width: {width}px; height: {height}px; overflow: hidden; position: relative;
  color: {p['text_primary']}; background: {p['canvas']};
  background-image: linear-gradient({p['grid_line']} 2px, transparent 2px),
    linear-gradient(90deg, {p['grid_line']} 2px, transparent 2px);
  background-size: {step}px {step}px }}
h1 {{ position: absolute; left: 80px; top: 84px; width: 1040px;
  font: 600 104px/.98 D; letter-spacing: -.022em }}
p {{ position: absolute; left: 84px; top: 316px; width: 900px; font: 400 35px/1.35 B;
  color: {p['text_secondary']} }}
b {{ position: absolute; right: 80px; top: {bar + 42}px; font: 700 50px/1 D;
  color: {p['text_primary']}; letter-spacing: -.012em }}
.bar {{ position: absolute; left: 0; right: 0; top: {bar}px; height: 130px;
  border-block: 2px solid {p['vial_mark']};
  background: linear-gradient({p['stone_high']} 0 12%, {p['stone_low']} 12% 88%, {p['control_border']} 88%) }}
.vial {{ position: absolute; left: 80px; top: 28px; width: {middle * 2 - 160}px; height: 74px;
  border: 5px solid {p['vial_mark']}; border-radius: 14px; overflow: hidden;
  background: linear-gradient({p['bubble']} 0 8%, {p['vial']} 30% 74%, {p['vial_edge']}) }}
.vial i {{ position: absolute; top: 0; bottom: 0; width: 5px; background: {p['vial_mark']} }}
.vial u {{ position: absolute; left: calc(50% - 46px); top: 9px; width: 124px; height: 36px;
  border: 4px solid {p['vial_mark']}; border-radius: 22px; background: {p['bubble']} }}
</style><h1>For the person in the second chair.</h1>
<p>Practical lifelines and brief resets for skeptical partners and caregivers.</p>
<div class="bar"><div class="vial"><i style="left:calc(50% - 76px)"></i>
<i style="left:calc(50% + 72px)"></i><u></u></div></div><b>Steadyish</b>"""


def shoot(content, suffix, out, width, height):
    """Turns SVG or HTML into an opaque PNG."""
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        page = pathlib.Path(folder) / f"page{suffix}"
        page.write_text(content)
        html = page
        if suffix == ".svg":
            html = pathlib.Path(folder) / "wrap.html"
            html.write_text(
                f'<!DOCTYPE html><body style="margin:0"><img src="{page.name}" '
                f'style="display:block;width:{width}px;height:{height}px">'
            )
        raw = pathlib.Path(folder) / "raw.png"
        subprocess.run(
            [
                CHROMIUM, "--headless", "--no-sandbox", "--hide-scrollbars",
                "--allow-file-access-from-files", "--force-device-scale-factor=1",
                "--disable-background-networking", "--disable-component-update",
                f"--window-size={width},{height + 200}",
                "--virtual-time-budget=2000", f"--screenshot={raw}", html.as_uri(),
            ],
            check=True,
            capture_output=True,
        )
        # App Store icons and link previews must have no transparency.
        from PIL import Image

        with Image.open(raw) as image:
            image.convert("RGB").crop((0, 0, width, height)).save(out, optimize=True)
    print(out.relative_to(ROOT))


def main():
    """Writes every picture."""
    web = ROOT / "apps/steadyish_site/web"
    (web / "icon.svg").write_text(mark(colors("daylight"), radius=230, small=True))
    shoot(mark(colors("daylight")), ".svg", web / "apple-touch-icon.png", 180, 180)
    shoot(picture(1200, 630), ".html", web / "social-card.png", 1200, 630)
    shoot(picture(1280, 640), ".html", ROOT / "docs/assets/github-social-preview.png", 1280, 640)
    icons = ROOT / "ios/Steadyish/Resources/Assets.xcassets/AppIcon.appiconset"
    for name, palette in {
        "icon": colors("daylight"),
        "icon-dark": colors("evening"),
        "icon-tinted": GRAY,
    }.items():
        shoot(mark(palette), ".svg", icons / f"{name}.png", 1024, 1024)


if __name__ == "__main__":
    main()

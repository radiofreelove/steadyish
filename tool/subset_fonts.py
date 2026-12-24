#!/usr/bin/env python3
"""Rebuilds assets/fonts from the upstream files named in fonts.json.

Run it only to add characters or change a weight range:

    python3 -m venv /tmp/fonts-venv
    /tmp/fonts-venv/bin/pip install fonttools==4.69.1 brotli
    /tmp/fonts-venv/bin/python tool/subset_fonts.py

It refuses an upstream file whose SHA-256 differs from the one in fonts.json.
The output is the same, byte for byte, every time.
"""

import hashlib
import json
import pathlib
import urllib.request

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

FONTS = pathlib.Path(__file__).resolve().parent.parent / "assets" / "fonts"

# Basic Latin, Latin-1, Latin Extended-A, Romanian, quotes, dashes, arrows and
# a few signs. Names people type fall back to the system font beyond this.
RANGES = [
    (0x20, 0x7E), (0xA0, 0x17F), (0x218, 0x21B), (0x2010, 0x2015),
    (0x2018, 0x201F), (0x2022, 0x2022), (0x2026, 0x2026), (0x2032, 0x2033),
    (0x2039, 0x203A), (0x2044, 0x2044), (0x20AC, 0x20AC), (0x2122, 0x2122),
    (0x2190, 0x2193), (0x2212, 0x2212), (0x2248, 0x2248), (0x2260, 0x2260),
    (0x2264, 0x2265),
]


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def raw_url(page: str) -> str:
    return page.replace("github.com", "raw.githubusercontent.com").replace(
        "/blob/", "/"
    )


def name_regular(font: TTFont, family: str, postscript: str) -> None:
    """Names the default style Regular, because the weight range moved it."""
    table = font["name"]
    for name_id in (16, 17, 21, 22, 25):
        table.removeNames(nameID=name_id)
    for name_id, value in (
        (1, family), (2, "Regular"), (4, f"{family} Regular"), (6, postscript),
    ):
        table.removeNames(nameID=name_id)
        table.setName(value, name_id, 3, 1, 0x409)


def set_line(font: TTFont, ascent: int, descent: int) -> None:
    """Tightens the line box, because SwiftUI cannot before iOS 26."""
    font["hhea"].ascent, font["hhea"].descent = ascent, descent
    table = font["OS/2"]
    table.sTypoAscender, table.sTypoDescender = ascent, descent


def build(entry: dict) -> list[dict]:
    with urllib.request.urlopen(raw_url(entry["upstream_file"])) as reply:
        upstream = reply.read()
    if digest(upstream) != entry["upstream_sha256"]:
        raise SystemExit(f"{entry['family']}: the upstream file has changed")
    ttf = FONTS / entry["files"][0]["path"]
    woff2 = FONTS / entry["files"][1]["path"]
    scratch = ttf.with_suffix(".tmp")
    scratch.write_bytes(upstream)

    font = TTFont(scratch, recalcTimestamp=False)
    known = font.getBestCmap()
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.glyph_names = False
    options.hinting = False
    options.recalc_timestamp = False
    options.drop_tables += ["DSIG"]
    cutter = subset.Subsetter(options)
    cutter.populate(
        unicodes=[c for a, b in RANGES for c in range(a, b + 1) if c in known]
    )
    cutter.subset(font)
    font.save(scratch)

    font = TTFont(scratch, recalcTimestamp=False)
    low, high = entry["weight_min"], entry["weight_max"]
    default = max(low, min(high, int(font["fvar"].axes[0].defaultValue)))
    font = instancer.instantiateVariableFont(
        font, {"wght": (low, default, high)}
    )
    name_regular(font, entry["family"], entry["postscript_name"])
    font.save(scratch)

    font = TTFont(scratch, recalcTimestamp=False)
    font.flavor = "woff2"
    font.save(woff2)
    font = TTFont(scratch, recalcTimestamp=False)
    if "app_line" in entry:
        set_line(font, *entry["app_line"])
    font.save(ttf)
    scratch.unlink()
    return [
        {
            "path": str(path.relative_to(FONTS)),
            "sha256": digest(path.read_bytes()),
            "bytes": path.stat().st_size,
        }
        for path in (ttf, woff2)
    ]


def main() -> None:
    manifest = json.loads((FONTS / "fonts.json").read_text())
    for entry in manifest["fonts"]:
        entry["files"] = build(entry)
        print(entry["family"], [f["bytes"] for f in entry["files"]])
    (FONTS / "fonts.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
    )


if __name__ == "__main__":
    main()

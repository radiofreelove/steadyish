#!/usr/bin/env python3
"""Fits the painted titles of the website, so that each runs from wall to wall.

A line touches both sides when its ink is as long as the wall is wide. The size
of the letters is chosen by hand below. Their width is what gives, so this
script looks for the width at which every line comes out right, and writes it
into the stylesheet. Run it after changing a title:

    dart run steadyish_site
    python3 -m venv /tmp/fonts-venv
    /tmp/fonts-venv/bin/pip install fonttools==4.69.1
    /tmp/fonts-venv/bin/python tool/fit_titles.py
    dart run steadyish_site

It takes the words from the built pages.
"""

import functools
import html
import pathlib
import re

from fontTools.pens.boundsPen import BoundsPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = pathlib.Path(__file__).resolve().parent.parent
FONT = ROOT / "assets" / "fonts" / "display" / "Anybody.ttf"
PAGES = ROOT / "build" / "site"
SHEET = ROOT / "apps" / "steadyish_site" / "web" / "styles" / "site.css"

# How long the ink of a title is, in em. Fewer em make larger letters. The first
# number is for phones, where every part of a title gets a line of its own. The
# second is for everything wider, where the whole title stands on one line.
LENGTH = {
    "ask": (3.75, 7.3),
    "lifelines": (3.8, 7.1),
    "resets": (3.8, 6.05),
    "shield": (3.8, 5.14),
    "guide": (4.15, 7.1),
    "checked": (4.15, 9.15),
    "exists": (4.8, 7.15),
    "corrections": (4.15, 7.1),
    "accessibility": (4.15, 7.15),
    "privacy": (4.15, 6.45),
    "support": (4.15, 7.05),
    "nowhere": (4.1, 7.95),
}

# The words of the pacer are all one size. A short one ends where it ends.
WORD_LENGTH = 5.95

START = "/* Fitted by tool/fit_titles.py */"
END = "/* End of the fitted lines */"

NARROWEST, WIDEST, WEIGHT = 50, 150, 900


@functools.cache
def font(width: float) -> TTFont:
    """The display face at one width."""
    return instancer.instantiateVariableFont(TTFont(FONT), {"wght": WEIGHT, "wdth": width})


def kerning(face: TTFont, first: str, second: str) -> int:
    """How far the second letter moves toward the first."""
    table = face["GPOS"].table
    for feature in table.FeatureList.FeatureRecord:
        if feature.FeatureTag != "kern":
            continue
        for index in feature.Feature.LookupListIndex:
            for part in table.LookupList.Lookup[index].SubTable:
                part = getattr(part, "ExtSubTable", part)
                if first not in part.Coverage.glyphs:
                    continue
                if part.Format == 1:
                    pairs = part.PairSet[part.Coverage.glyphs.index(first)]
                    for pair in pairs.PairValueRecord:
                        if pair.SecondGlyph == second:
                            return getattr(pair.Value1, "XAdvance", 0)
                else:
                    row = part.Class1Record[part.ClassDef1.classDefs.get(first, 0)]
                    pair = row.Class2Record[part.ClassDef2.classDefs.get(second, 0)]
                    return getattr(pair.Value1, "XAdvance", 0)
    return 0


@functools.cache
def ink(line: str, width: float) -> tuple[float, float]:
    """The air before the ink of a line, and the length of the ink, in em."""
    face = font(width)
    letters, shapes, names = face["hmtx"], face.getGlyphSet(), face.getBestCmap()
    glyphs = [names[ord(letter)] for letter in line]

    def sides(glyph: str) -> tuple[float, float]:
        pen = BoundsPen(shapes)
        shapes[glyph].draw(pen)
        return pen.bounds[0], pen.bounds[2]

    start = sides(glyphs[0])[0]
    end = sum(letters[glyph][0] for glyph in glyphs[:-1]) + sides(glyphs[-1])[1]
    end += sum(kerning(face, *pair) for pair in zip(glyphs, glyphs[1:]))
    unit = face["head"].unitsPerEm
    return start / unit, (end - start) / unit


def fit(line: str, length: float) -> str:
    """The two numbers for a line whose ink has to be length em long."""
    low, high = NARROWEST, WIDEST
    shortest, longest = ink(line, low)[1], ink(line, high)[1]
    if not shortest <= length <= longest:
        raise SystemExit(f'"{line}" is {shortest:.2f} to {longest:.2f} em long, not {length}.')
    width = low
    for _ in range(6):
        width = low + (high - low) * (length - shortest) / (longest - shortest or 1)
        width = round(min(max(width, NARROWEST), WIDEST), 1)
        now = ink(line, width)[1]
        if abs(now - length) < 0.001 * length:
            break
        if now > length:
            high, longest = width, now
        else:
            low, shortest = width, now
    return f"--w: {width:g}%; --l: {ink(line, width)[0]:.3f};"


def fit_word(word: str) -> str:
    return fit(word, min(WORD_LENGTH, ink(word, WIDEST)[1]))


def titles() -> dict[str, list[str]]:
    """The painted titles of all pages, in parts."""
    found = {}
    for page in sorted(PAGES.rglob("*.html")):
        text = page.read_text()
        for name, body in re.findall(r'<h[12] class="painted painted-(\w+)">(.*?)</h[12]>', text, re.S):
            found[name] = [html.unescape(part) for part in re.findall(r"<span>(.*?)</span>", body)]
    return found


def words() -> dict[str, str]:
    """The words that the pacer shows."""
    text = (PAGES / "index.html").read_text()
    return dict(re.findall(r'<span class="word word-(\w+)">(.*?)</span>', text))


def rules() -> str:
    found = titles()
    if set(found) != set(LENGTH):
        raise SystemExit(f"LENGTH and the pages differ: {set(found) ^ set(LENGTH)}")
    phone, wide = [], []
    for name, (short, long) in LENGTH.items():
        parts = found[name]
        phone.append(f"  .painted-{name} {{ --em: {short:g}; }}")
        for i, part in enumerate(parts, 1):
            phone.append(f"  .painted-{name} > :nth-child({i}) {{ {fit(part, short)} }}")
        wide.append(f"  .painted-{name} {{ --em: {long:g}; {fit(' '.join(parts), long)} }}")
    return "\n".join([
        START,
        "",
        *(f".word-{name} {{ {fit_word(word)} }}" for name, word in words().items()),
        "",
        "@media (max-width: 619.98px) {",
        *phone,
        "}",
        "",
        "@media (min-width: 620px) {",
        *wide,
        "}",
        "",
        END,
    ])


def main() -> None:
    sheet = SHEET.read_text()
    before, rest = sheet.split(START)
    SHEET.write_text(before + rules() + rest.split(END)[1])


if __name__ == "__main__":
    main()

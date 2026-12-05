#!/usr/bin/env python3
"""Cut each shipped font down to the characters the game can actually draw, before import.

The five faces in assets/fonts are full Latin families, 421 KB for the display face and about
342 KB each for the four UI faces, and their .import files preload no glyph ranges, so every
one of them ships whole. The game draws English and Spanish: 356 keys of strings, headings,
button labels and numbers. Everything else in those files, Cyrillic, Greek, Vietnamese, the
symbol blocks, is weight no text in the game can reach.

This rewrites the .ttf files in place, so it runs on the CI checkout before --import, the same
way tools/strip_clips.py trims the models. The repository keeps the full fonts; only the build
is trimmed. Running it twice is a no-op because the second pass collects the same characters.

The character set is collected from the files that hold text, not typed in by hand:

  - data/i18n/strings.csv, every locale column
  - the text of every .tscn and .tres under the project
  - every string literal in every .gd file
  - printable ASCII, so numbers, prices, wave counts and the like always have glyphs
  - a small set of symbols the UI uses or may use (ellipsis, dashes, the multiplication sign,
    arrows, stars, currency signs)

If a string ever needs a character that is not in this set, the fix is to put the character in
the text and rerun: the collector reads it from there.
"""

import csv
import glob
import os
import re
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Only the display face. The four UI faces draw every label, number and translated string in
# the game, and they are left whole on purpose: they are the ones a missing glyph would hurt.
FONTS = [
    "assets/fonts/font_display.ttf",
]

# symbols the UI draws or may draw that are not in any string literal
EXTRA = "\u00a0\u00b7\u00a1\u00bf\u2026\u2013\u2014\u2018\u2019\u201c\u201d\u00ab\u00bb" \
        "\u00d7\u00f7\u00b0\u2022\u2190\u2192\u2191\u2193\u2713\u2605\u2665\u20ac\u00a3\u00a2"

GD_STRING = re.compile(r'"(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'')
TSCN_TEXT = re.compile(r'^text\s*=\s*"(.*)"\s*$', re.M)


def _unescape(s: str) -> str:
    return s.replace('\\n', '\n').replace('\\t', '\t').replace('\\"', '"').replace("\\'", "'")


def collect() -> str:
    chars = set(chr(c) for c in range(0x20, 0x7F))

    path = os.path.join(ROOT, "data/i18n/strings.csv")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            for row in csv.reader(f):
                for cell in row:
                    chars |= set(cell)

    for pattern in ("**/*.tscn", "**/*.tres"):
        for path in glob.glob(os.path.join(ROOT, pattern), recursive=True):
            with open(path, encoding="utf-8", errors="ignore") as f:
                for m in TSCN_TEXT.finditer(f.read()):
                    chars |= set(_unescape(m.group(1)))

    for path in glob.glob(os.path.join(ROOT, "**/*.gd"), recursive=True):
        with open(path, encoding="utf-8", errors="ignore") as f:
            for m in GD_STRING.finditer(f.read()):
                chars |= set(_unescape(m.group(0)[1:-1]))

    chars |= set(EXTRA)
    chars.discard("\x00")
    return "".join(sorted(chars))


def main() -> int:
    glyphs = collect()
    codepoints = sorted({ord(c) for c in glyphs})
    print("subset_fonts: %d characters" % len(codepoints))
    non_ascii = "".join(c for c in glyphs if ord(c) > 0x7E)
    print("subset_fonts: beyond ASCII: %s" % (non_ascii if non_ascii else "(none)"))

    total_before = total_after = 0
    for rel in FONTS:
        path = os.path.join(ROOT, rel)
        before = os.path.getsize(path)
        font = TTFont(path)
        options = subset.Options()
        options.layout_features = ["kern", "liga", "calt", "ccmp", "mark", "mkmk"]
        options.name_IDs = ["*"]
        options.name_legacy = True
        options.notdef_outline = True
        options.recalc_bounds = True
        subsetter = subset.Subsetter(options=options)
        subsetter.populate(unicodes=codepoints)
        subsetter.subset(font)
        tmp = path + ".subset"
        font.save(tmp)
        font.close()
        os.replace(tmp, path)
        after = os.path.getsize(path)
        total_before += before
        total_after += after
        print("  %-34s %8d -> %7d  (%+d)" % (rel, before, after, after - before))

    print("subset_fonts: %d -> %d bytes (%+d)" % (total_before, total_after, total_after - total_before))
    return 0


if __name__ == "__main__":
    sys.exit(main())

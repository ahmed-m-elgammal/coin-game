#!/usr/bin/env python3
"""Re-tint the coinkeep icon set from the Kenney CC0 packs.

Every icon under assets/icons/{cards,heroes,enemies,towers,tools,ui} is a pack silhouette
recoloured to one flat colour with its alpha kept. This script reproduces that, so a change to
the gold is one command instead of 120 hand edits.

    python3 tools/tint_icons.py --packs ~/kenney-icons --colour FFC94A

--packs is a folder holding the three unpacked packs (Board Game Icons, Game Icons, Game Icons
Expansion); each icon is found by name anywhere inside it. --map is assets/icons/ICON-MAP.json,
the map from path under assets/icons to pack icon name. Needs Pillow.

The packs are CC0 1.0 and are not committed. Download them from the OpenGameArt pages named in
docs/ASSETS.md 3.5, unpack them, and point --packs at the folder above the unpacked packs.
"""
import argparse
import json
import os
import sys

from PIL import Image


def find(root, name):
    for dirpath, _dirs, files in os.walk(root):
        if name + '.png' in files:
            return os.path.join(dirpath, name + '.png')
    return None


def recolour(path, rgb):
    im = Image.open(path).convert('RGBA')
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            _r, _g, _b, a = px[x, y]
            if a:
                px[x, y] = (rgb[0], rgb[1], rgb[2], a)
    return im


def main():
    ap = argparse.ArgumentParser(description='Re-tint the coinkeep icon set.')
    ap.add_argument('--packs', required=True, help='folder holding the unpacked Kenney packs')
    ap.add_argument('--map', default='assets/icons/ICON-MAP.json')
    ap.add_argument('--out', default='assets/icons')
    ap.add_argument('--colour', default='FFC94A', help='hex RGB, no leading hash')
    a = ap.parse_args()

    rgb = tuple(int(a.colour[i:i + 2], 16) for i in (0, 2, 4))
    slots = json.load(open(a.map))
    missing = []
    written = 0
    for slot, icon in sorted(slots.items()):
        src = find(a.packs, icon)
        if not src:
            missing.append('%s -> %s' % (slot, icon))
            continue
        dst = os.path.join(a.out, slot + '.png')
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        recolour(src, rgb).save(dst, optimize=True)
        written += 1

    print('wrote %d of %d icons at #%s' % (written, len(slots), a.colour.upper()))
    for m in missing:
        print('  missing from --packs:', m)
    return 1 if missing else 0


if __name__ == '__main__':
    sys.exit(main())

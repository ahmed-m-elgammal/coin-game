#!/usr/bin/env python3
"""Flatten rendered unit PNGs to the token gold and write them at icon size.

    python3 tools/icon_flatten.py --in /tmp/units --out assets/icons --colour FFC94A

Reads <in>/<category>/<name>.png at 512, maps the blurred luminance to three tone steps of the
given colour, crops to the figure, squares it and writes <out>/<category>/<name>.png at 256.
`tools/icon_render.gd` produces the input. Needs Pillow.
"""
import argparse
import glob
import os

from PIL import Image, ImageFilter


def steps(colour):
    r, g, b = colour
    return [(int(r * 0.62), int(g * 0.62), int(b * 0.62)),
            (int(r * 0.93), int(g * 0.93), int(b * 0.93)),
            (r, g, b)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--in', dest='src', required=True)
    ap.add_argument('--out', dest='dst', default='assets/icons')
    ap.add_argument('--colour', default='FFC94A')
    ap.add_argument('--size', type=int, default=256)
    a = ap.parse_args()
    h = a.colour.lstrip('#')
    deep, mid, bright = steps(tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)))
    n = 0
    for path in sorted(glob.glob(os.path.join(a.src, '*', '*.png'))):
        rel = os.path.relpath(path, a.src)
        im = Image.open(path).convert('RGBA')
        lum = im.convert('L').filter(ImageFilter.GaussianBlur(1.6)).load()
        px = im.load()
        out = Image.new('RGBA', im.size, (0, 0, 0, 0))
        op = out.load()
        for y in range(im.height):
            for x in range(im.width):
                if px[x, y][3] > 90:
                    v = lum[x, y] / 255.0
                    c = deep if v < 0.26 else (mid if v < 0.55 else bright)
                    op[x, y] = (c[0], c[1], c[2], 255)
        bb = out.getbbox()
        if bb:
            out = out.crop(bb)
        side = max(out.size)
        sq = Image.new('RGBA', (side, side), (0, 0, 0, 0))
        sq.paste(out, ((side - out.width) // 2, (side - out.height) // 2))
        dst = os.path.join(a.dst, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        sq.resize((a.size, a.size), Image.LANCZOS).save(dst)
        n += 1
    print('flattened %d units at #%s' % (n, a.colour.upper()))


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Build labeled screenshot grids and the audit report from tools/qa_grid.sh output."""
import json, os, sys
from PIL import Image, ImageDraw

out, sizes = sys.argv[1], sys.argv[2:]
SCREENS = ["title", "meta-daily", "meta-collection", "meta-upgrade", "meta-heroes", "meta-bestiary", "more", "settings", "hud", "pause", "pause-quit", "sheet", "sheet-worst-desc", "sheet-worst-name", "sheet-worst-walls", "end", "end-chest"]
CELL = 360  # cell height for landscape-ish grids


def load(size, screen):
    p = f"{out}/{size}/shot-{screen}.png"
    return Image.open(p).convert("RGB") if os.path.exists(p) else None


def labeled(img, text, h):
    if img is None:
        img = Image.new("RGB", (h, h), (60, 0, 0))
        ImageDraw.Draw(img).text((8, 8), "MISSING", fill="white")
    w = max(1, int(img.width * h / img.height))
    img = img.resize((w, h))
    bar = Image.new("RGB", (w, 18), (20, 20, 20))
    ImageDraw.Draw(bar).text((4, 3), text, fill=(255, 220, 80))
    cell = Image.new("RGB", (w, h + 18))
    cell.paste(bar, (0, 0)); cell.paste(img, (0, 18))
    return cell


def sheet(cells, path, cols):
    rows = [cells[i:i + cols] for i in range(0, len(cells), cols)]
    rw = [sum(c.width + 6 for c in r) for r in rows]
    rh = [max(c.height for c in r) + 6 for r in rows]
    s = Image.new("RGB", (max(rw), sum(rh)), (0, 0, 0))
    y = 0
    for r, h in zip(rows, rh):
        x = 0
        for c in r:
            s.paste(c, (x, y)); x += c.width + 6
        y += h
    s.save(path)


for screen in SCREENS:
    cells = [labeled(load(sz, screen), f"{screen} {sz}", 300) for sz in sizes]
    sheet(cells, f"{out}/grid-{screen}.png", 4)
for sz in sizes:
    cells = [labeled(load(sz, sc), f"{sz} {sc}", 280) for sc in SCREENS]
    sheet(cells, f"{out}/grid-{sz}.png", 3)

lines = ["# QA audit", ""]
total = {}
for sz in sizes:
    for sc in SCREENS:
        p = f"{out}/{sz}/shot-{sc}.audit.json"
        if not os.path.exists(p):
            continue
        d = json.load(open(p))
        for i in d["issues"]:
            k = i["kind"]; total[k] = total.get(k, 0) + 1
            extra = i.get("text", "")
            if k == "touch_small":
                extra = f"short side {i['short_side']:.0f} pt ({i['short_side_px']:.0f} px)"
            lines.append(f"- {sz} {sc}: {k} {i['node']} {extra}".rstrip())
lines.insert(2, "Totals: " + (", ".join(f"{k} {v}" for k, v in sorted(total.items())) or "none"))
open(f"{out}/report.md", "w").write("\n".join(lines) + "\n")
print("\n".join(lines[:3]))

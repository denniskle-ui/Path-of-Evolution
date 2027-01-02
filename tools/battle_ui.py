#!/usr/bin/env python3
"""Draws the paper, the red seal and the icons of the battle controls into assets/ui/battle/.

Look: docs/entwuerfe/menue_stil_final.jpg. Every art pixel is two interface pixels wide.
Run from the repository: python3 tools/battle_ui.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/ui/battle"
ICONS = ROOT / "assets/sprites/weapons/icons"
CELL = 40
rng = np.random.default_rng(4)

COLORS = {"k": "#2a1a14", "r": "#b5432e", "w": "#f3dfae", "b": "#7a4a26", "B": "#a86c38", "y": "#ffd75e",
          "G": "#d5d8e2", "R": "#e0694a", "d": "#7f2c22", "W": "#d2b27a", "o": "#5a3620"}
HOURGLASS = ["kkkkkkkkkkk", "kByyyyyyyBk", ".kkkkkkkkk.", "..kGwwwGk..", "..kGyyyGk..", "...kGyGk...", "....kyk....",
             "...kGyGk...", "..kGwywGk..", "..kGyyyGk..", ".kkkkkkkkk.", "kByyyyyyyBk", "kkkkkkkkkkk"]
BAG = [".....kkkkkk.....", "....kBBBBBBk....", "....kBkkkkBk....", "...kkBk..kBkk...", "..kBBBBBBBBBBk..", ".kBBBBBBBBBBbbk.",
       ".kBkkkkkkkkkkbk.", ".kBBkBBBBBBkbbk.", ".kBBBkkyykkbbbk.", ".kBBBBkyykbbbbk.", ".kBBBBBkkbbbbbk.", ".kBbbbbbbbbbbok.",
       ".kBbbbbbbbbbbok.", ".kbbbbbbbbbbook.", "..kooooooooook..", "...kkkkkkkkkk..."]
AUTO = ["....kkkkk....", "..kkyyyyykk..", ".kyykkkkkyyk.", ".kyk.....kkk.", "kyk...k......", "kyk..kyk...kk", "kyk.kyyyk.kyk",
        "kk...kyk..kyk", "......k...kyk", ".kkk.....kyk.", ".kyykkkkkyyk.", "..kkyyyyykk..", "....kkkkk...."]
DOTS = [".kkk...kkk...kkk.", "kwwwk.kwwwk.kwwwk", "kwwwk.kwwwk.kwwwk", "kwwwk.kwwwk.kwwwk", ".kkk...kkk...kkk."]
CROSS = ["..kk.....kk..", ".krrk...krrk.", ".krrrk.krrrk.", "..krrrkrrrk..", "...krrrrrk...", "....krrrk....", "...krrrrrk...",
         "..krrrkrrrk..", ".krrrk.krrrk.", ".krrk...krrk.", "..kk.....kk.."]
HOUSE = [".......kk.......", "......kRRk..kk..", ".....kRRrrk.kbk.", "....kRRrrrrkkbk.", "...kRRrrrrrrkbk.", "..kRRrrrrrrrrdk.",
         ".kRRrrrrrrrrrddk", "kkkkkkkkkkkkkkkk", ".kwwbwwwwwwbwWk.", ".kwwbkkkwkkkbWk.", ".kwwbkyykbBkbWk.", ".kbbbkyykbBkbbk.",
         ".kwwbkkkkbBkbWk.", ".kwwbwwwkbykbWk.", ".kwwbwwwkbBkbWk.", ".kkkkkkkkkkkkkk."]


def rgb(code):
    return np.array([int(code[i:i + 2], 16) for i in (1, 3, 5)], float)


def smooth(h, w, step):
    grid = (rng.random((h // step + 2, w // step + 2)) * 255).astype("uint8")
    return np.array(Image.fromarray(grid).resize((w + step, h + step), 2).crop((0, 0, w, h))) / 255 - .5


def inside(w, h, r):
    """Distance of every pixel to the edge of a rounded rectangle, positive inside."""
    y, x = np.mgrid[0:h, 0:w] + .5
    qx, qy = np.abs(x - w / 2) - w / 2 + r, np.abs(y - h / 2) - h / 2 + r
    return r - np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) - np.minimum(np.maximum(qx, qy), 0)


def finish(a, mask):
    im = Image.fromarray(np.dstack([np.clip(a, 0, 255), mask * 255.]).astype("uint8"))
    return im.resize((im.width * 2, im.height * 2), 0)


def paper(width, height, r, base="#eddfba"):
    """A sheet with a torn, darker edge."""
    w, h = width // 2, height // 2
    d = inside(w, h, r) - .8 * (smooth(h, w, 9) + .5) - rng.random((h, w)) * .2
    n = smooth(h, w, 26) * .12 + smooth(h, w, 8) * .08 + rng.normal(0, .012, (h, w)) - .28 * np.exp(-np.maximum(d, 0) / 3)
    a = rgb(base) * (1 + np.round(n * 30)[..., None] / 30)
    a[(d > 0) & (d < 1.1)] = rgb("#3b2616")
    return finish(a, d > 0)


def seal(size):
    """Round red leather with a stitched rim."""
    w = size // 2
    d = inside(w, w, w / 2)
    n = smooth(w, w, 30) * .2 + smooth(w, w, 3) * .13 + rng.normal(0, .02, (w, w)) - .35 * np.exp(-np.maximum(d, 0) / 7)
    a = rgb("#8a2c21") * (1 + np.round(n * 26)[..., None] / 26)
    a[(d > 0) & (d < 1.2)] = rgb("#160d08")
    y, x = np.mgrid[0:w, 0:w]
    turn = np.floor((np.arctan2(y - w / 2, x - w / 2) + np.pi) / (2 * np.pi) * 24)
    a[(d >= 3) & (d < 4) & (turn % 2 == 0)] = rgb("#e7b98a")
    return finish(a, d > 0)


def pixels(rows):
    im = Image.new("RGBA", (max(map(len, rows)), len(rows)))
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c in COLORS:
                im.putpixel((x, y), tuple(int(v) for v in rgb(COLORS[c])) + (255,))
    return im.resize((im.width * 2, im.height * 2), 0)


def item(name):
    im = Image.open(ICONS / f"{name}.png").convert("RGBA")
    im = im.crop(im.getbbox())
    s = min(1, 34 / max(im.size))
    return im.resize((round(im.width * s), round(im.height * s)), 1)


def icon(im):
    """In the middle of a cell, with a light line around it."""
    cell = Image.new("RGBA", (CELL, CELL))
    cell.alpha_composite(im, ((CELL - im.width) // 2, (CELL - im.height) // 2))
    solid = cell.split()[3].point(lambda v: 255 if v > 90 else 0)
    wide = solid
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        wide = ImageChops.lighter(wide, ImageChops.offset(solid, dx, dy))
    out = Image.new("RGBA", cell.size)
    out.paste((250, 240, 214, 255), (0, 0), wide)
    out.alpha_composite(cell)
    return out


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    paper(344, 64, 13).save(OUT / "bar.png")
    paper(344, 36, 8, "#f3e7c6").save(OUT / "strip.png")
    paper(260, 180, 11, "#f3e7c6").save(OUT / "sheet.png")
    seal(54).save(OUT / "seal.png")
    # Order of the cells: BattleBar.ICONS
    cells = [pixels(HOURGLASS), item("iron_cap"), pixels(BAG), pixels(AUTO), pixels(DOTS), item("storm_tome"), pixels(CROSS), pixels(HOUSE)]
    atlas = Image.new("RGBA", (CELL * len(cells), CELL))
    for i, im in enumerate(cells):
        atlas.paste(im if im.height < 12 else icon(im), (i * CELL + (0 if im.height >= 12 else (CELL - im.width) // 2), 0 if im.height >= 12 else (CELL - im.height) // 2))
    atlas.save(OUT / "icons.png")

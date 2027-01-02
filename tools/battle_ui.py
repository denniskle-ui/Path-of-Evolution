#!/usr/bin/env python3
"""Draws the icons of the battle controls into assets/ui/battle/ (paper and seal: tools/menu_style.py).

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
    # Order of the cells: BattleBar.ICONS
    cells = [pixels(HOURGLASS), item("iron_cap"), pixels(BAG), pixels(AUTO), pixels(DOTS), item("storm_tome"), pixels(CROSS), pixels(HOUSE)]
    atlas = Image.new("RGBA", (CELL * len(cells), CELL))
    for i, im in enumerate(cells):
        atlas.paste(im if im.height < 12 else icon(im), (i * CELL + (0 if im.height >= 12 else (CELL - im.width) // 2), 0 if im.height >= 12 else (CELL - im.height) // 2))
    atlas.save(OUT / "icons.png")

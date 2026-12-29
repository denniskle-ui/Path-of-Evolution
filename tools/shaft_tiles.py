#!/usr/bin/env python3
"""Cuts the 8 sheets of the collapsed shaft (assets/terrain/source/collapsed_shaft_*.jpg) into
assets/terrain/collapsed_shaft_{tiles,cliffs,deco,deco_big}.png and prints the matching "tiles",
"cliffs", "deco" and "deco_big" entries for data/areas/collapsed_shaft.json.

Usage: python3 tools/shaft_tiles.py [debug.png]
"""
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ai_sheet_import  # noqa: E402
from ai_sheet_import import downscale, magenta_mask, runs, shared_palette  # noqa: E402
from ai_tiles_import import defringe, left_corner_y  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = ROOT + "/assets/terrain/source/collapsed_shaft_%s.jpg"
OUT = "assets/terrain/collapsed_shaft_%s.png"

FLOORS = [
    ("ground_blocks", 4, 4, "earth earth_light earth_bricks rubble gravel rock roots cobble_edge "
     "cobble_dust slabs roots_planks earth_confetti earth_dark rock_crack light_spot sand".split()),
    ("floor", 4, 2, "cobble cobble_sunk cobble_cracked cobble_gap slab slab_broken slab_paint slab_star".split()),
    ("transitions", 4, 4, "- t_rubble_ur t_rubble_ll t_rubble_lr - - - - t_rubble_front t_rubble_left "
     "t_rubble_back t_rubble_right - t_gravel_ur t_gravel_ll t_gravel_lr".split()),
]
# Tall blocks: wall_* carry raised ground, block_* stand on a cell as obstacles.
WALLS = "wall_earth wall_roots wall_festival block_corner block_ledge block_cellar wall_cave wall_dust".split()
# Objects with their height in the game (figures are about 40 px high).
OBJECTS = [
    ("props", 4, 3, {"stall": 60, "table": 36, "bench": 30, "barrel_broken": 28, "barrel": 28, "crates": 42,
                     "bunting": 46, "drum": 34, "torch": 38, "fire_bowl": 24, "junk": 32, "ladder": 54}),
    ("ruins", 5, 2, {"pillar": 66, "pillar_broken": 46, "pillar_fallen": 38, "wall_corner": 38, "wall_x": 44,
                     "wall_y": 42, "arch": 68, "statue": 42, "fountain": 36, "pillar_foot": 48}),
    ("special", 5, 2, {"rubble_heap": 44, "root_arch": 54, "flag_rock": 50, "cart": 42, "chandelier": 46,
                       "road_slab": 44, "barricade": 46, "root_dome": 46, "festival_cart": 48, "boulders": 50}),
]
SMALL = ("stones rubble_small planks plate_shards spoons apples lantern ribbons confetti mask nails rope candles "
         "root_small mushrooms cup slabs_small gravel_small planks_painted shards streamers pennant root_thin "
         "mushrooms_stones").split()


def grid(name: str, cols: int, rows: int) -> list:
    """The pieces of a sheet in reading order: [rgb, mask], cut to their outline."""
    rgb = np.array(Image.open(SRC % name).convert("RGB")).astype(np.int16)
    h, w = rgb.shape[:2]
    fg = ~magenta_mask(rgb)
    out = []
    for i in range(cols * rows):
        y0, y1 = h * (i // cols) // rows, h * (i // cols + 1) // rows
        x0, x1 = w * (i % cols) // cols, w * (i % cols + 1) // cols
        part, m = rgb[y0:y1, x0:x1], fg[y0:y1, x0:x1]
        ys = np.where(m.sum(1) > 2)[0]
        xs = np.where(m.sum(0) > 2)[0]
        out.append([part[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1], m[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1].copy()])
    return out


def no_pink(img: np.ndarray) -> np.ndarray:
    """Clears what is left of the magenta background inside and around a piece."""
    img = defringe(img, 3)
    r, g, b = (img[..., c].astype(int) for c in range(3))
    img[(r - g > 60) & (b - g > 60) & (abs(r - b) < 70), 3] = 0
    return img


def block(rgb: np.ndarray, m: np.ndarray, cube: bool) -> list:
    """A ground block 32 px wide: [picture, row of the left diamond corner]."""
    widest = m.shape[1]
    cy = left_corner_y(m[:, :], cube)
    top = int(cy - widest / 4)  # back corner of the diamond
    if top > widest * 0.04:  # something rises above the block (light beam, trunk): cut it off
        rgb, m, cy = rgb[top:], m[top:].copy(), cy - top
        yy, xx = np.mgrid[0:m.shape[0], 0:m.shape[1]]
        m &= yy >= cy - (widest / 2 - abs(xx - widest / 2)) / 2 - 2
    f = widest / 32
    return [no_pink(downscale(rgb, m, f)), cy / f]


def sheet(name: str, pics: list, cell: tuple, anchor: tuple, cols: int = 8) -> dict:
    """Puts [name, picture, foot x, foot y] into cells and returns the terrain entry."""
    ai_sheet_import.PALETTE_COLORS = 128
    small = shared_palette([p[1] for p in pics])
    out = Image.new("RGBA", (cols * cell[0], -(-len(pics) // cols) * cell[1]))
    items = {}
    for i, (img, p) in enumerate(zip(small, pics)):
        box = Image.new("RGBA", cell)
        pic = Image.fromarray(img, "RGBA")
        box.paste(pic, (round(anchor[0] - p[2]), round(anchor[1] - p[3])), pic)
        out.paste(box, ((i % cols) * cell[0], (i // cols) * cell[1]))
        items[p[0]] = i
    out.save(ROOT + "/" + OUT % name)
    return {"file": "res://" + OUT % name, "cell": list(cell), "anchor": list(anchor), "columns": cols, "items": items}


def borrowed(name: str, area: dict, kind: str) -> np.ndarray:
    """A piece from the Greenwood sheets (stairs, chest)."""
    s = area["terrain"][kind]
    i = s["items"][name]
    x, y = i % s["columns"] * s["cell"][0], i // s["columns"] * s["cell"][1]
    im = Image.open(ROOT + "/" + s["file"][6:]).convert("RGBA")
    return np.array(im.crop((x, y, x + s["cell"][0], y + s["cell"][1])))


def main() -> None:
    forest = json.load(open(ROOT + "/data/areas/stage1.json"))[0]
    tiles, cliffs, big, small = [], [], [], []
    for name, cols, rows, names in FLOORS:
        for n, (rgb, m) in zip(names, grid(name, cols, rows)):
            if n != "-":
                img, cy = block(rgb, m, True)
                tiles.append([n, img, img.shape[1] / 2, cy])
    for n, (rgb, m) in zip(WALLS, grid("walls", 4, 2)):
        img, cy = block(rgb, m, True)
        if n.startswith("wall_"):
            cliffs.append([n, img, img.shape[1] / 2, cy])
        if not n.startswith("wall_") or n == "wall_cave":
            big.append([n.replace("wall_", "block_"), img, img.shape[1] / 2, img.shape[0] - 5])
    for n in ("stairs_stone", "ramp_earth", "stairs_wood"):
        cliffs.append([n, borrowed(n, forest, "cliffs"), 16, 12])
    for name, cols, rows, heights in OBJECTS:
        for (n, h), (rgb, m) in zip(heights.items(), grid(name, cols, rows)):
            img = no_pink(downscale(rgb, m, m.shape[0] / h))
            big.append([n, img, img.shape[1] / 2, img.shape[0]])
    chest = borrowed("chest", forest, "deco")
    big.append(["chest", chest, 32, 60])
    for n, (rgb, m) in zip(SMALL, grid("ground_deco", 6, 4)):
        img = no_pink(downscale(rgb, m, max(m.shape[1] / 20, m.shape[0] / 15)))
        small.append([n, img, img.shape[1] / 2, img.shape[0]])
    t = {"tiles": sheet("tiles", tiles, (32, 32), (16, 12)), "cliffs": sheet("cliffs", cliffs, (32, 48), (16, 12)),
         "deco": sheet("deco", small, (32, 32), (16, 28)), "deco_big": sheet("deco_big", big, (96, 100), (48, 96))}
    print(json.dumps(t))
    if len(sys.argv) > 1:
        ims = [Image.open(ROOT + "/" + OUT % n) for n in ("tiles", "cliffs", "deco", "deco_big")]
        out = Image.new("RGBA", (1400, 1500), (40, 60, 90, 255))
        for im, at, z in zip(ims, ((0, 0), (0, 420), (0, 760), (620, 0)), (2, 2, 2, 1)):
            im = im.resize((im.width * z, im.height * z), 0)
            out.alpha_composite(im, at)
        out.save(sys.argv[1])


if __name__ == "__main__":
    main()

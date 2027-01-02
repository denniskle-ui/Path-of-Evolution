#!/usr/bin/env python3
"""Cuts the 9 sheets of the waterfall grotto (assets/terrain/source/waterfall_grotto_*.jpg) into
assets/terrain/waterfall_grotto_{tiles,cliffs,deco,deco_big}.png and prints the matching "tiles",
"cliffs", "deco" and "deco_big" entries for data/areas/waterfall_grotto.json.

Usage: python3 tools/grotto_tiles.py [debug.png]
"""
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shaft_tiles as st  # noqa: E402
from ai_sheet_import import downscale  # noqa: E402

ROOT = st.ROOT
st.SRC = ROOT + "/assets/terrain/source/waterfall_grotto_%s.jpg"
st.OUT = "assets/terrain/waterfall_grotto_%s.png"

FLOORS = [
    ("ground_blocks", 4, 4, "rock rock_shine rock_puddle rock_smooth gravel gravel_shells sand rock_moss "
     "moss rock_algae rock_cracked lime lime_ripple - planks planks_moss".split()),
    # named after the sides that show sand or moss on a rock block (UL = back left ... LR = front right)
    ("transitions", 4, 4, "t_sand_ul t_sand_ur t_sand_ll t_sand_lr - - - - "
     "t_sand_lr_ll t_sand_ul_ll t_sand_ul_ur t_sand_ur_lr t_moss_ul t_moss_ur t_moss_ll t_moss_lr".split()),
]
# s_* = shore: land with water on those sides, c_* = land with water only across that corner.
WATER = [
    ("water", 4, 3, "water s_lr s_ll - s_ul s_lr_ll s_ul_ur bridge_x bridge_y water_stones water_rings water_lilies".split()),
    ("shore_corners", 4, 2, "c_front c_left c_back c_right - s_ul_ll - s_ur_lr".split()),
]
WALLS = "wall_rock wall_moss wall_drip wall_corner wall_ledge wall_cave wall_fall_small wall_fall".split()
# Objects with their height in the game (figures are about 40 px high).
OBJECTS = [
    ("props", 4, 3, {"boat": 40, "fishing_rod": 40, "fish_basket": 26, "bucket": 26, "lantern_post": 48, "rope": 20,
                     "net": 44, "planks_stack": 32, "sign": 40, "shrine": 46, "barrel": 30, "camp": 44}),
    ("special", 5, 2, {"stalagmite": 52, "stalagmites": 54, "dripstone_column": 68, "terrace": 38, "boulder_moss": 42,
                       "snail_shell": 42, "spring": 40, "pillar_stone": 58, "column_fallen": 40, "crystals": 50}),
    ("plants", 4, 4, {"moss_hanging": 26, "moss_hanging_big": 38, "fern": 22, "fern_big": 36, "leafy": 24, "leafy_big": 38,
                      "lily": 13, "lilies": 18, "reeds": 28, "reeds_big": 42, "mushrooms": 20, "mushrooms_big": 34,
                      "algae": 12, "algae_big": 18, "rock_liverwort": 24, "rock_liverwort_big": 36}),
]
SMALL = ("pebbles stones_wet puddle snails mussels crab_claws moss_patch algae_threads drops dripstones driftwood "
         "fish_bones mushrooms_small boot hook coin pebbles_shells puddle_round moss_tuft driftwood_moss "
         "mushrooms_few stones_round shells drops_small").split()


def watery(c) -> bool:
    return bool(c[3]) and int(c[1]) > int(c[0]) + 25 and int(c[2]) > int(c[0]) + 25


def calm_water(img: np.ndarray, cy: float, rings: bool) -> np.ndarray:
    """The water blocks are drawn as glass cubes whose light edges would show as a grid on the map.
    The top is therefore filled with an enlarged piece from the middle of the tile."""
    out = img.copy()
    for y in range(img.shape[0]):
        for x in range(img.shape[1]):
            if abs(x - 15.5) / 16 + abs(y - cy) / 8 <= 1.15 and img[y, x, 3]:
                f = 0.5 if not rings else 0.62
                out[y, x] = img[int(round(cy + (y - cy) * f)), int(round(15.5 + (x - 15.5) * f))]
    return out


def same_water(img: np.ndarray, cy: float, water: np.ndarray, wy: float) -> np.ndarray:
    """Water on shore and bridge tiles becomes the plain water; only the foam next to the rock stays."""
    out = img.copy()
    h, w = img.shape[:2]
    solid = np.array([[bool(img[y, x, 3]) and not watery(img[y, x]) and int(img[y, x, :3].max()) < 170 for x in range(w)] for y in range(h)])
    for y in range(h):
        for x in range(w):
            p = img[y, x]
            d = abs(x - 15.5) / 16 + abs(y - cy) / 8
            light = int(p[:3].max()) >= 170 and int(p[2]) > int(p[0])
            if d > 1.15 or not p[3] or not (watery(p) or light):
                continue
            near = solid[max(0, y - 2):y + 3, max(0, x - 2):x + 3].any()
            if light and near and d < 0.95:
                continue
            q = water[min(water.shape[0] - 1, max(0, int(round(y - cy + wy)))), min(31, x)]
            if q[3]:
                out[y, x] = q
    return out


def soft_edge(img: np.ndarray, cy: float) -> np.ndarray:
    """Moss has dark outlines around every block; its top is filled from further in."""
    out = img.copy()
    for y in range(img.shape[0]):
        for x in range(img.shape[1]):
            d = abs(x - 15.5) / 16 + abs(y - cy) / 8
            if 0.75 < d <= 1.15 and img[y, x, 3]:
                f = max(0.3, 1.45 - d) / d
                q = img[int(round(cy + (y - cy) * f)), int(round(15.5 + (x - 15.5) * f))]
                if q[3]:
                    out[y, x] = q
    return out


def main() -> None:
    forest = json.load(open(ROOT + "/data/areas/stage1.json"))[0]
    tiles, cliffs, big, small = [], [], [], []
    plain = ()
    for name, cols, rows, names in FLOORS + WATER:
        for n, (rgb, m) in zip(names, st.grid(name, cols, rows)):
            if n == "-":
                continue
            if n.startswith("bridge"):  # the posts stand above the block: the water line is the widest part
                f = m.shape[1] / 32
                img, cy = st.no_pink(downscale(rgb, m, f)), (m.shape[0] - m.shape[1] * 0.75 + m.shape[1] / 4) / f
            else:
                img, cy = st.block(rgb, m, True)
            if (name, cols, rows, names) in WATER:
                if n.startswith("water"):
                    img = calm_water(img, cy, n != "water")
                    plain = plain or (img, cy)
                else:
                    img = same_water(img, cy, *plain)
            elif n == "moss":
                img = soft_edge(img, cy)
            tiles.append([n, img, img.shape[1] / 2, cy])
    for n, (rgb, m) in zip(WALLS, st.grid("walls", 4, 2)):
        img, cy = st.block(rgb, m, True)
        cliffs.append([n, img, img.shape[1] / 2, cy])
        if n in ("wall_corner", "wall_ledge", "wall_cave", "wall_drip"):
            big.append([n.replace("wall_", "block_"), img, img.shape[1] / 2, img.shape[0] - 5])
    for n in ("stairs_stone", "ramp_earth"):
        cliffs.append([n, st.borrowed(n, forest, "cliffs"), 16, 12])
    for name, cols, rows, heights in OBJECTS:
        for (n, h), (rgb, m) in zip(heights.items(), st.grid(name, cols, rows)):
            img = st.no_pink(downscale(rgb, m, m.shape[0] / h))
            big.append([n, img, img.shape[1] / 2, img.shape[0]])
    big.append(["chest", st.borrowed("chest", forest, "deco"), 32, 60])
    for n, (rgb, m) in zip(SMALL, st.grid("ground_deco", 6, 4)):
        img = st.no_pink(downscale(rgb, m, max(m.shape[1] / 20, m.shape[0] / 15)))
        small.append([n, img, img.shape[1] / 2, img.shape[0]])
    t = {"tiles": st.sheet("tiles", tiles, (32, 32), (16, 12)), "cliffs": st.sheet("cliffs", cliffs, (32, 48), (16, 12)),
         "deco": st.sheet("deco", small, (32, 32), (16, 28)), "deco_big": st.sheet("deco_big", big, (96, 100), (48, 96))}
    print(json.dumps(t))
    if len(sys.argv) > 1:
        out = Image.new("RGBA", (1560, 1100), (120, 60, 50, 255))
        for n, at, z in zip(("tiles", "cliffs", "deco", "deco_big"), ((0, 0), (0, 660), (0, 860), (780, 0)), (3, 2, 2, 1)):
            im = Image.open(ROOT + "/" + st.OUT % n)
            out.alpha_composite(im.resize((im.width * z, im.height * z), 0), at)
        out.save(sys.argv[1])


if __name__ == "__main__":
    main()

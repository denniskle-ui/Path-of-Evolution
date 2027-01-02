#!/usr/bin/env python3
"""Draws the calm ground of an area: one large repeating meadow instead of single tiles with edges, and
patches, ways and water with soft outlines on top of it.

Usage: python3 tools/calm_ground.py [<area> ...]

Writes assets/terrain/<area>_calm.png. Rows of 8 cells (32 x 32, diamond centre at 16,12):
  rows 0 to 7      the ground, a piece of 8 x 8 map cells that repeats without a seam (row = y, column = x)
  then, 2 rows per material ("way", "soil", "moss", "water"): 16 shapes, number = sides that go on
                   (1 upper left, 2 upper right, 4 lower right, 8 lower left)
  last row         bridge along x, bridge along y, shade below a higher cell on the upper left, upper right,
                   light on the edge lower left, lower right
BattleView puts them together (terrain "calm" in data/areas). Colours of each area: AREAS.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
N = 8  # cells per side of the repeating ground
MATERIALS = ["way", "soil", "moss", "water"]
# tones from dark to light; "blades" = marks on the ground, "side" = what shows below the surface
AREAS = {
    "green_forest": {
        "ground": ["#3d6b3a", "#43743d", "#497c40", "#508443"],
        "blades": ["#36613a", "#5c9149"],
        "side": ["#6a4630", "#573827"],
        "way": ["#94704a", "#9d784f", "#a68156"], "way_edge": "#6f5236",
        "soil": ["#604934", "#69503a", "#725840"], "soil_edge": "#4b3a2b",
        "moss": ["#5a8a41", "#619245", "#689a49"], "moss_edge": "",
        "water": ["#2f6f88", "#3a8098", "#4891a6"], "water_edge": "#8ec3c4",
        "planks": ["#7d5a3c", "#8c6644", "#5b402b"],
    },
    # soil = wet sand, moss = light dry sand
    "beach": {
        "ground": ["#dfb679", "#e3bb7e", "#e7c084", "#ebc58a"],
        "blades": ["#d3a86c", "#f3d5a2"],
        "side": ["#c2955c", "#a97e4c"],
        "way": ["#bd9661", "#c49c67", "#cba36d"], "way_edge": "#a98353",
        "soil": ["#c09a68", "#c8a270", "#cfa977"], "soil_edge": "#ae8858",
        "moss": ["#eecb93", "#f1d09b", "#f4d6a5"], "moss_edge": "",
        "water": ["#4f9fa8", "#62aeb0", "#83c2b9"], "water_edge": "#d8efdc",
        "planks": ["#8a6a48", "#9c7a54", "#62482f"],
    },
    # soil = scorched ground, moss = cooled lava, water = lava
    "volcano": {
        "ground": ["#47414a", "#4c464e", "#524b52", "#575056"],
        "blades": ["#3d3841", "#676066"],
        "side": ["#39323b", "#2d2730"],
        "way": ["#766d70", "#7e7577", "#877e7f"], "way_edge": "#5f5659",
        "soil": ["#383139", "#3d353d", "#423a42"], "soil_edge": "#2c262e",
        "moss": ["#5c3a3d", "#663e40", "#704343"], "moss_edge": "",
        "water": ["#cf4a22", "#dd6029", "#ec8638"], "water_edge": "#ffc45c",
        "planks": ["#5f5a63", "#6d6770", "#3a353e"],
    },
    # soil = bare rock, moss = dry grass
    "stone_hills": {
        "ground": ["#5f7a38", "#66813c", "#6d8840", "#748e45"],
        "blades": ["#566f35", "#84994f"],
        "side": ["#77736a", "#605c56"],
        "way": ["#96704a", "#9f794f", "#a88257"], "way_edge": "#745639",
        "soil": ["#7f7c72", "#88857a", "#918e82"], "soil_edge": "#5f5c55",
        "moss": ["#82904a", "#8b974e", "#949f54"], "moss_edge": "",
        "water": ["#4d8a8c", "#5b9898", "#6ba7a3"], "water_edge": "#a8d0c4",
        "planks": ["#7d5f42", "#8d6c4b", "#58422e"],
    },
    # way = old street, soil = rubble, moss = damp earth
    "collapsed_shaft": {
        "ground": ["#7c5038", "#82553c", "#885a40", "#8e5f44"],
        "blades": ["#704733", "#a06f50"],
        "side": ["#5f3c2b", "#4b2f23"],
        "way": ["#85807a", "#8e8982", "#98928a"], "way_edge": "#5d534c",
        "soil": ["#6f6159", "#786a61", "#817369"], "soil_edge": "#52443c",
        "moss": ["#6a4431", "#6f4834", "#744c37"], "moss_edge": "",
        "water": ["#3a5f6b", "#456e79", "#548089"], "water_edge": "#8db0b0",
        "planks": ["#7d5a3c", "#8c6644", "#5b402b"],
    },
    # way and soil = sand
    "waterfall_grotto": {
        "ground": ["#3d4d61", "#425368", "#48596e", "#4e6075"],
        "blades": ["#36455a", "#5d7188"],
        "side": ["#334154", "#283445"],
        "way": ["#8a8574", "#938e7c", "#9c9785"], "way_edge": "#5f5f5c",
        "soil": ["#766f62", "#7f786a", "#888172"], "soil_edge": "#4b4d52",
        "moss": ["#3f6a58", "#45735d", "#4c7c63"], "moss_edge": "",
        "water": ["#1f6f83", "#2a8294", "#3d9aa8"], "water_edge": "#8fd6d4",
        "planks": ["#6f5a48", "#7f6853", "#4b3c31"],
    },
}


def rgb(c: str) -> np.ndarray:
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)])


def noise(rng, size: int, step: int) -> np.ndarray:
    """Smooth noise 0..1 that repeats after `size`."""
    g = rng.random((size // step, size // step))
    p = np.arange(size) / step
    i = p.astype(int)
    f = p - i
    f = f * f * (3 - 2 * f)
    j = (i + 1) % g.shape[0]
    a = g[i][:, i] * (1 - f) + g[i][:, j] * f
    b = g[j][:, i] * (1 - f) + g[j][:, j] * f
    return a * (1 - f[:, None]) + b * f[:, None]


def cell_pixels():
    """For every pixel of a cell picture: place inside the map cell (x to the lower right, y to the lower left)."""
    yy, xx = np.mgrid[0:32, 0:32]
    dx, dy = (xx + 0.5 - 16) / 16, (yy + 0.5 - 12) / 8
    return (dx + dy) / 2 + 0.5, (dy - dx) / 2 + 0.5, abs(dx) + abs(dy), dx


def main(area: str) -> None:
    col = AREAS[area]
    rng = np.random.default_rng(7)
    x, y, d, dx = cell_pixels()
    top = d <= 1.12  # a little more than the diamond, so no gaps show between cells
    out = np.zeros(((N + 2 * len(MATERIALS) + 1) * 32, 256, 4), np.uint8)

    def put(i: int, pic: np.ndarray) -> None:
        out[i // 8 * 32:i // 8 * 32 + 32, i % 8 * 32:i % 8 * 32 + 32] = pic

    # The ground is drawn on the screen grid of pixels: a map cell moves 16 px / 8 px, so a field of
    # 256 x 128 px that also repeats after a step of 128, 64 fits together every 8 cells in both directions.
    field = 0.65 * noise(rng, 256, 64) + 0.35 * noise(rng, 256, 32)
    field = (field + np.roll(field, (128, 128), (0, 1))) / 2
    field = (field - field.min()) / (field.max() - field.min())
    field = field[::2]
    grain = rng.random((64, 256))
    field = field + (np.vstack([grain, np.roll(grain, 128, 1)]) - 0.5) * 0.07
    tones = np.array([rgb(c) for c in col["ground"]])
    meadow = tones[np.clip((field * len(tones)).astype(int), 0, len(tones) - 1)]
    for k in range(110):  # tufts: a few pixels each, thinly spread
        px, py = rng.integers(256), rng.integers(128)
        for ox, oy in ((0, 0), (1, 1), (2, 0)) if k % 3 else ((0, 0), (1, -1)):
            for step in (0, 1):
                meadow[(py + oy + 64 * step) % 128, (px + ox + 128 * step) % 256] = rgb(col["blades"][k % 2])
    yy, xx = np.mgrid[0:32, 0:32]
    side = (~top) & (yy >= 12) & (abs(xx + 0.5 - 16) < 16) & (yy - 12 - (8 - abs(xx + 0.5 - 16) / 2) < 9)
    for cy in range(N):
        for cx in range(N):
            pic = np.zeros((32, 32, 4), np.uint8)
            sx, sy = (cx - cy) * 16 + xx, (cx + cy) * 8 + yy
            pic[top, :3] = meadow[sy % 128, sx % 256][top]
            tone = (rng.random((32, 32)) < 0.25).astype(int)
            pic[side, :3] = np.array([rgb(c) for c in col["side"]])[np.where(dx < 0, tone, 1)][side]
            pic[top | side, 3] = 255
            put(cy * 8 + cx, pic)

    for m, name in enumerate(MATERIALS):
        tones = np.array([rgb(c) for c in col[name]])
        inset = {"way": 0.2, "soil": 0.16, "moss": 0.12, "water": 0.1}[name]
        edge = 1.0 / 16
        for shape in range(16):
            # Distance to the outline: sides without a neighbour are drawn in, wavy, with round corners.
            far = []
            for bit, dist, along in ((1, x, y), (2, y, x), (4, 1 - x, y), (8, 1 - y, x)):
                if not shape & bit:
                    wave = 0.035 * np.sin(along * 2 * np.pi * 2 + bit) + 0.03 * np.sin(along * 2 * np.pi * 3 + 2 * bit)
                    wave *= np.clip(np.minimum(along, 1 - along) * 5, 0, 1)
                    far.append(dist - inset - wave)
            f = np.full((32, 32), 9.0)
            r = 0.3
            for a in far:
                f = np.minimum(f, a)
            for a, b in zip(far, far[1:] + far[:1]):
                if len(far) > 1:
                    near = (a < r) & (b < r)
                    f = np.where(near, np.minimum(f, r - np.hypot(r - a, r - b)), f)
            # Corners between two open sides can have grass diagonally behind them: round them off a little.
            inside = top & (f > 0)
            tone = np.clip(((noise(rng, 32, 8) * 0.8 + rng.random((32, 32)) * 0.3) * len(tones)).astype(int), 0, len(tones) - 1)
            if name == "water":  # darker away from the bank, a few light ripples
                tone = np.where(f < 0.22, 2, np.where(f < 0.42, 1, 0))
                tone = np.where((rng.random((32, 32)) < 0.05) & (f > 0.3), tone + 1, tone).clip(0, 2)
            pic = np.zeros((32, 32, 4), np.uint8)
            pic[inside, :3] = tones[tone][inside]
            pic[inside, 3] = 255
            if name == "moss":  # thins out at the edge instead of an outline
                pic[inside & (f < 0.16) & (rng.random((32, 32)) < 0.5), 3] = 0
            else:
                back = inside & (f < edge * (2.2 if name == "water" else 1.5))
                pic[back, :3] = rgb(col[name + "_edge"])
            if name == "water":  # the bank: a dark rim of earth around the light line
                bank = top & (f <= 0) & (f > -edge * 1.5)
                pic[bank] = [*rgb(col["soil_edge"]), 255]
            put(64 + m * 16 + shape, pic)

    last = 64 + 16 * len(MATERIALS)
    wood = [rgb(c) for c in col["planks"]]
    for i, (along, across) in enumerate(((x, y), (y, x))):
        pic = np.zeros((32, 32, 4), np.uint8)
        deck = (d <= 1.3) & (abs(across - 0.5) < 0.3) & (along > -0.08) & (along < 1.08)
        plank = (along * 6).astype(int) % 2
        pic[deck, :3] = np.array(wood[:2])[plank][deck]
        pic[deck & (abs(abs(across - 0.5) - 0.3) < 0.07), :3] = wood[2]
        pic[deck & ((along * 6) % 1 < 0.14), :3] = wood[2]
        pic[deck, 3] = 255
        low = np.roll(pic[..., 3] > 0, 2, 0) & (pic[..., 3] == 0) & top
        pic[low] = [20, 40, 50, 110]
        put(last + i, pic)
    for i, dist in enumerate((x, y)):  # falls off in three steps, like the shading of the pixel art
        pic = np.zeros((32, 32, 4), np.uint8)
        pic[..., 2] = 24
        reach = (0.16, 0.34, 0.6) if i == 0 else (0.12, 0.24, 0.36)
        pic[..., 3] = np.where(~top, 0, np.where(dist < reach[0], 105, np.where(dist < reach[1], 66, np.where(dist < reach[2], 30, 0))))
        put(last + 2 + i, pic)
    for i, dist in enumerate((1 - y, 1 - x)):
        pic = np.zeros((32, 32, 4), np.uint8)
        pic[..., :3] = (255, 250, 200)
        pic[..., 3] = np.where((d <= 1.0) & (dist < 0.07), 70, 0)
        put(last + 4 + i, pic)
    Image.fromarray(out, "RGBA").save(os.path.join(ROOT, "assets", "terrain", area + "_calm.png"))


if __name__ == "__main__":
    for a in sys.argv[1:] or AREAS:
        main(a)

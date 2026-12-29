#!/usr/bin/env python3
"""Makes assets/terrain/{stone_hills,beach,volcano}_cliffs.png out of pictures we already have:
walls for raised ground, stairs, bridges and way pieces. The shapes of the ways, stairs and bridges come from the
forest (green_forest_cliffs.png), the surfaces from the area's own tiles. Prints the "items" of the sheets.

Usage: python3 tools/area_ways.py
"""
import json
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/"
OUT = "assets/terrain/%s_cliffs.png"
COLUMNS = 8
CELL = (32, 48)

AREAS = {
    # base = tile beside the way, way = its surface, shade = brightness of the way and its rim,
    # stairs / bridge: piece of the forest and how its colours change (None = as they are)
    "stone_hills": {"base": "grass", "way": "dirt", "shade": (1.08, 0.72), "walls": ["stone_rough", "stone_cracked", "stone_mossy", "dirt_stones", "cliff_stone", "cliff_grass"],
                    "stairs": {"stairs_stone": None, "ramp_earth": None}, "bridges": True},
    "beach": {"base": "sand", "way": "sand_wet", "shade": (0.86, 0.72), "walls": ["sandstone", "cliff_rock", "cliff_dune", "sand", "rock_barnacle"],
              "stairs": {"ramp_earth": (1.55, (1.0, 0.86, 0.62)), "stairs_stone": (1.15, (1.0, 0.86, 0.64))}, "bridges": False},
    "volcano": {"base": "scorched", "way": "ash", "shade": (1.4, 0.7), "walls": ["basalt", "rock_layered", "rock_red", "cliff_basalt", "obsidian"],
                "stairs": {"stairs_stone": (0.55, (1.0, 0.94, 1.02))}, "bridges": True, "lava": "lava"},
}


def sheet(area, name):
    if area == "green_forest":
        items = json.load(open(ROOT + "data/areas/stage1.json"))[0]["terrain"][name]
    else:
        items = json.load(open(ROOT + "data/areas/%s.json" % area))[0]["terrain"][name]
    return np.array(Image.open(ROOT + items["file"].replace("res://", "")).convert("RGBA")).astype(float), items


def cut(pic, desc, name, up=0):
    """One picture; up = moved up by that many pixels (the forest's blocks lie 4 lower in their cells)."""
    i = desc["items"][name]
    i = i[0] if isinstance(i, list) else i["index"] if isinstance(i, dict) else i
    w, h = desc["cell"]
    x, y = i % desc["columns"] * w, i // desc["columns"] * h
    out = np.zeros((CELL[1], CELL[0], 4))
    out[:min(h, CELL[1])] = pic[y:y + h, x:x + w][:CELL[1]]
    return np.roll(out, -up, axis=0)


def top_face(tile):
    """Pixels of the upper diamond (32 x 16 around 16, 8)."""
    y, x = np.mgrid[0:CELL[1], 0:CELL[0]]
    return (np.abs(x + 0.5 - 16) / 16 + np.abs(y + 0.5 - 8) / 8 <= 1.04) & (tile[..., 3] > 0)


def tint(tile, how):
    if how is None:
        return tile
    out = tile.copy()
    grey = tile[..., :3] @ [0.35, 0.5, 0.15]
    for i in range(3):
        out[..., i] = np.clip(grey * how[0] * how[1][i], 0, 255)
    return out


def grown(mask):
    out = mask.copy()
    out[1:] |= mask[:-1]
    out[:-1] |= mask[1:]
    out[:, 1:] |= mask[:, :-1]
    out[:, :-1] |= mask[:, 1:]
    return out


def without_specks(mask):
    """Keeps patches of at least 12 pixels: single brown pixels of the grass are no way."""
    out, seen = np.zeros_like(mask), np.zeros_like(mask)
    for start in zip(*np.where(mask)):
        if seen[start]:
            continue
        patch, queue = [], [start]
        seen[start] = True
        while queue:
            y, x = queue.pop()
            patch.append((y, x))
            for q in [(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)]:
                if 0 <= q[0] < mask.shape[0] and 0 <= q[1] < mask.shape[1] and mask[q] and not seen[q]:
                    seen[q] = True
                    queue.append(q)
        if len(patch) >= 12:
            for q in patch:
                out[q] = True
    return out


def main():
    forest, fd = sheet("green_forest", "cliffs")
    for area, cfg in AREAS.items():
        own, od = sheet(area, "tiles")
        pieces = [(n, cut(own, od, n)) for n in cfg["walls"]]
        pieces += [(n, tint(cut(forest, fd, n, 4), how)) for n, how in cfg["stairs"].items()]
        base, way = cut(own, od, cfg["base"]), cut(own, od, cfg["way"])
        for n in ["path_wide"] + ["p%d" % i for i in range(12)]:
            shape = cut(forest, fd, n, 4)
            brown = (shape[..., 0] > shape[..., 1] * 1.1) & top_face(base) & (shape[..., 3] > 0)
            brown = without_specks(brown)
            tile = base.copy()
            rim = grown(brown) & ~brown & top_face(base)
            tile[brown, :3] = np.clip(way[brown, :3] * cfg["shade"][0], 0, 255)
            tile[rim, :3] = tile[rim, :3] * cfg["shade"][1]
            pieces.append((n, tile))
        if cfg["bridges"]:
            for n in ["bridge_a", "bridge_b"]:
                tile = cut(forest, fd, n, 4)
                if "lava" in cfg:
                    lava = cut(own, od, cfg["lava"])
                    wet = (tile[..., 2] > tile[..., 0]) & (tile[..., 3] > 0)
                    tile = tint(tile, (0.75, (1.0, 0.93, 0.95)))
                    ok = wet & (lava[..., 3] > 0)
                    tile[ok, :3] = lava[ok, :3]
                pieces.append((n, tile))
        out = Image.new("RGBA", (COLUMNS * CELL[0], -(-len(pieces) // COLUMNS) * CELL[1]))
        items = {}
        for i, (n, tile) in enumerate(pieces):
            out.paste(Image.fromarray(np.clip(tile, 0, 255).astype(np.uint8)), (i % COLUMNS * CELL[0], i // COLUMNS * CELL[1]))
            items[n] = i
            if n[0] == "p" and n != "path_wide":
                items[n + "m"] = {"index": i, "flip": True}
        out.save(ROOT + OUT % area)
        print(area, json.dumps(items))


if __name__ == "__main__":
    main()

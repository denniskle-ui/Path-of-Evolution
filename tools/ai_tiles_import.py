#!/usr/bin/env python3
"""Imports AI-generated isometric terrain tiles and decoration objects (magenta background, objects
in rows, not touching) into game-ready sheets for BattleView's terrain.

Usage:
  python3 tools/ai_tiles_import.py tiles <ai_tiles.jpg> <out.png> <names> [--tile 32] [--debug <dir>]
  python3 tools/ai_tiles_import.py deco  <ai_deco.jpg>  <out.png> <names> [--factor F] [--debug <dir>]
  extra options: --rows a-b (only rows a..b of the sheet), --cell-h H (tiles: taller cells for cube blocks),
                 --cube 1 (tiles are tall cubes: diamond corner = top of the vertical left edge)
  deco only:     --cell WxH (bigger cells, anchor bottom centre at (W/2, H-4)),
                 --heights <json> (name -> target height in px: only these objects are imported,
                 each scaled to its own height, e.g. a sheet of big trees and logs)

  <names>  one name per object, rows separated by "/", objects by ","; "-" skips an object
           (e.g. tiles that are not full blocks, like stairs). If a row has fewer separate objects
           than names (objects touching), the row is split evenly.

tiles: every block is scaled so its top face is --tile pixels wide (2:1 diamond, so tile/2 high) and
       placed in a cell of tile x tile with the diamond centre at (tile/2, tile*3/8). The diamond is
       found by its left corner (widest point), so grass tufts sticking out on top do not shift it.
       Blocks with a taller side wall than the usual one (cliffs) get a "lift": the number of pixels
       the renderer raises them so the top face sits higher instead of the wall hanging lower.
deco:  all objects share one scale factor (keeps trees taller than bushes; default 4 per 1248 px of
       sheet width), placed in 64x64 cells
       with the bottom centre of the object at (32, 60).

Prints the JSON for data/areas (terrain "tiles" / "deco": name -> [index, lift]).
"""
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ai_sheet_import import downscale, magenta_mask, runs, shared_palette  # noqa: E402


def cut_objects(path: str, names: list, rows: str = "") -> list:
    rgb = np.array(Image.open(path).convert("RGB")).astype(np.int16)
    fg = ~magenta_mask(rgb)
    bands = runs(fg.sum(1) > 2, 20)
    if rows:
        # --rows a-b: only use rows a..b (1-based) of the sheet, e.g. to import one row as tiles.
        a, b = (int(v) for v in rows.split("-"))
        bands = bands[a - 1:b]
    if len(bands) != len(names):
        sys.exit(f"expected {len(names)} rows, found {len(bands)}")
    out = []
    for (y0, y1), row in zip(bands, names):
        cols = runs(fg[y0:y1].sum(0) > 2, 10)
        if len(cols) != len(row):
            # Objects touching each other (AI ignored "not touching"): split the row evenly.
            xs = np.where(fg[y0:y1].sum(0) > 2)[0]
            edges = np.linspace(xs.min(), xs.max() + 1, len(row) + 1).round().astype(int)
            cols = []
            for a, b in zip(edges[:-1], edges[1:]):
                inner = np.where(fg[y0:y1, a:b].sum(0) > 2)[0]
                cols.append((a + inner.min(), a + inner.max() + 1))
            print(f"  row {row[0]}...: objects touch, split evenly into {len(row)}", file=sys.stderr)
        for (x0, x1), name in zip(cols, row):
            if name == "-":
                continue
            m = fg[y0:y1, x0:x1]
            ys = np.where(m.any(1))[0]
            out.append((name, rgb[y0 + ys.min():y0 + ys.max() + 1, x0:x1], m[ys.min():ys.max() + 1]))
    return out


def left_corner_y(m: np.ndarray, cube: bool = False) -> int:
    """Row of the leftmost opaque pixel: the diamond's left corner (middle of the leftmost run).
    For cubes (--cube) the left edge is a vertical wall line; its top row is the corner."""
    lefts = np.array([np.where(r)[0].min() if r.any() else 10 ** 6 for r in m])
    rows = np.where(lefts <= lefts.min() + 1)[0]
    return int(rows.min()) if cube else int(rows.mean())


def defringe(img: np.ndarray, passes: int = 2) -> np.ndarray:
    """Removes pink edge pixels left where a glow or thin line blended into the magenta background:
    opaque pixels next to transparency whose red and blue both stand clearly above green."""
    img = img.copy()
    for _ in range(passes):
        a = img[..., 3] > 0
        pad = np.pad(a, 1)
        edge = a & ~(pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
        r, g, b = (img[..., c].astype(int) for c in range(3))
        pink = (r - g > 40) & (b - g > 15)
        img[edge & pink, 3] = 0
    return img


def main() -> None:
    args = sys.argv[1:]
    opts = {"--tile": "32", "--factor": "", "--debug": None, "--colors": "128", "--cell-h": "", "--rows": "", "--cube": "", "--cell": "", "--heights": ""}
    for k in list(opts):
        if k in args:
            i = args.index(k)
            opts[k] = args[i + 1]
            del args[i:i + 2]
    kind, src, out_path, names_spec = args
    names = [r.split(",") for r in names_spec.split("/")]
    objs = cut_objects(src, names, opts["--rows"])
    heights = {}
    if opts["--heights"]:
        with open(opts["--heights"]) as f:
            heights = json.load(f)
        objs = [o for o in objs if o[0] in heights]

    small, anchors = [], []
    if kind == "tiles":
        tile = int(opts["--tile"])
        walls = []
        for name, rgb, m in objs:
            factor = m.shape[1] / tile
            cy = left_corner_y(m, opts["--cube"] != "")
            walls.append((m.shape[0] - cy) / factor)
            img = downscale(rgb, m, factor)
            small.append(img)
            anchors.append((img.shape[1] / 2, cy / factor))
        usual = float(np.median(walls))
        lifts = [int(round(w - usual)) if w - usual > 2.5 else 0 for w in walls]
        # --cell-h: taller cells for cube blocks (cliff walls) whose wall would not fit a square cell.
        cell_w, cell_h, ax, ay = tile, int(opts["--cell-h"] or tile), tile / 2, tile * 3 / 8
    else:
        # Default: 4 for a 1248 px wide sheet, scaled with the sheet size (AI tools deliver 1x or 2x).
        width = Image.open(src).size[0]
        factor = float(opts["--factor"]) if opts["--factor"] else 4.0 * width / 1248
        for name, rgb, m in objs:
            img = defringe(downscale(rgb, m, m.shape[0] / heights[name] if name in heights else factor))
            ys, xs = np.where(img[..., 3] > 0)
            small.append(img)
            anchors.append(((xs.min() + xs.max() + 1) / 2, ys.max() + 1))
        lifts = [0] * len(objs)
        cell_w, cell_h = (int(v) for v in (opts["--cell"] or "64x64").split("x"))
        ax, ay = cell_w // 2, cell_h - 4

    import ai_sheet_import
    ai_sheet_import.PALETTE_COLORS = int(opts["--colors"])
    small = shared_palette(small)

    cols = 8
    rows = (len(small) + cols - 1) // cols
    sheet = np.zeros((rows * cell_h, cols * cell_w, 4), np.uint8)
    entries = {}
    for i, (f, (fx, fy)) in enumerate(zip(small, anchors)):
        ox = (i % cols) * cell_w + int(round(ax - fx))
        oy = (i // cols) * cell_h + int(round(ay - fy))
        for y in range(f.shape[0]):
            for x in range(f.shape[1]):
                ty, tx = oy + y, ox + x
                cy0, cx0 = (i // cols) * cell_h, (i % cols) * cell_w
                if f[y, x, 3] and cy0 <= ty < cy0 + cell_h and cx0 <= tx < cx0 + cell_w:
                    sheet[ty, tx] = f[y, x]
        entries[objs[i][0]] = [i, lifts[i]] if lifts[i] else i
    Image.fromarray(sheet, "RGBA").save(out_path)
    print(json.dumps({"cell": [cell_w, cell_h], "anchor": [ax, ay], "columns": cols, "items": entries}))

    if opts["--debug"]:
        os.makedirs(opts["--debug"], exist_ok=True)
        bg = Image.new("RGBA", (sheet.shape[1], sheet.shape[0]), (40, 40, 48, 255))
        bg.alpha_composite(Image.fromarray(sheet, "RGBA"))
        bg.resize((sheet.shape[1] * 4, sheet.shape[0] * 4), Image.NEAREST).save(
            os.path.join(opts["--debug"], kind + "_x4.png"))


if __name__ == "__main__":
    main()

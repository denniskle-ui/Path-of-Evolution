#!/usr/bin/env python3
"""Turns an AI-generated sprite sheet (figures on a flat magenta background, one animation per row,
frames left to right, facing right) into a clean battle sheet for BattleView's sheet units.

Usage:
  python3 tools/ai_sheet_import.py <ai_sheet.png> <out.png> --rows idle:2,walk:4,attack:5,cast:4,hit:2,death:4
                                   [--height 51] [--cell 96x64] [--debug <dir>]

  --rows    animation names and frame counts in the order of the rows in the image. The counts are
            checked against what the script detects, so a broken AI sheet fails loudly.
  --height  target height in pixels of the first frame (the standing pose); every frame gets the
            same scale factor, so crouching or lying frames stay smaller. 51 matches the LPC figures.
  --cell    output cell size; the figure is anchored at the cell's horizontal centre, feet on the
            bottom pixel row.

What it does:
  1. Keys out magenta (#FF00FF and the off shades AI images use).
  2. Finds the rows (horizontal background bands) and the frames inside each row (background
     columns). Cell sizes in AI sheets are never exact, so frames are found by content, not by grid.
  3. Downscales every frame with one common factor (area average, alpha-weighted), then thresholds
     alpha so edges stay hard, and reduces all frames to one shared palette (no colour flicker).
  4. Aligns frames: feet on one baseline, horizontally on the body's centre line (median of the
     chest/belt band), so the figure does not jump between frames or animations.
  5. Writes one row per animation and prints the "sprite" entry for data/ (sheet, cell, rows, frames, foot).
"""
import json
import os
import sys

import numpy as np
from PIL import Image

PALETTE_COLORS = 32


def magenta_mask(rgb: np.ndarray) -> np.ndarray:
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    return (r > 150) & (b > 150) & (g < 120) & (np.abs(r - b) < 90)


def runs(mask_1d: np.ndarray, min_len: int) -> list:
    """Start/end pairs of True runs at least min_len long."""
    out, start = [], None
    for i, v in enumerate(mask_1d):
        if v and start is None:
            start = i
        elif not v and start is not None:
            if i - start >= min_len:
                out.append((start, i))
            start = None
    if start is not None and len(mask_1d) - start >= min_len:
        out.append((start, len(mask_1d)))
    return out


def downscale(rgb: np.ndarray, alpha: np.ndarray, factor: float) -> np.ndarray:
    """Alpha-weighted area downscale with a hard alpha edge. Returns RGBA uint8."""
    h, w = alpha.shape
    nh, nw = max(1, round(h / factor)), max(1, round(w / factor))
    a = alpha.astype(np.float32)
    pre = rgb.astype(np.float32) * a[..., None]
    a_s = np.array(Image.fromarray(a, "F").resize((nw, nh), Image.BOX))
    col = np.dstack([np.array(Image.fromarray(np.ascontiguousarray(pre[..., c]), "F").resize((nw, nh), Image.BOX))
                     for c in range(3)]) / np.maximum(a_s, 1e-6)[..., None]
    out = np.zeros((nh, nw, 4), np.uint8)
    on = a_s >= 0.5
    out[on, :3] = np.clip(col[on], 0, 255).astype(np.uint8)
    out[on, 3] = 255
    return out


def crop_alpha(a: np.ndarray) -> np.ndarray:
    ys, xs = np.where(a[..., 3] > 0)
    return a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def anchor_x(f: np.ndarray, height: int) -> float:
    """Body centre line: median x of the chest/belt band (measured up from the feet)."""
    h = f.shape[0]
    lo, hi = max(0, h - int(height * 0.62)), max(1, h - int(height * 0.35))
    ys, xs = np.where(f[lo:hi, :, 3] > 0)
    if len(xs) == 0:
        ys, xs = np.where(f[..., 3] > 0)
    return float(np.median(xs))


def shared_palette(frames: list) -> list:
    hmax = max(f.shape[0] for f in frames)
    padded = [np.pad(f, ((0, hmax - f.shape[0]), (0, 0), (0, 0))) for f in frames]
    strip = np.concatenate(padded, axis=1)
    q = Image.fromarray(np.ascontiguousarray(strip[..., :3]), "RGB").quantize(
        colors=PALETTE_COLORS, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    qa = np.dstack([np.array(q.convert("RGB")), strip[..., 3]])
    out, x = [], 0
    for f in frames:
        out.append(qa[:f.shape[0], x:x + f.shape[1]])
        x += f.shape[1]
    return out


def main() -> None:
    args = sys.argv[1:]
    opts = {"--rows": None, "--height": "51", "--cell": "96x64", "--debug": None}
    for k in list(opts):
        if k in args:
            i = args.index(k)
            opts[k] = args[i + 1]
            del args[i:i + 2]
    src_path, out_path = args
    rows_spec = [(n, int(c)) for n, c in (p.split(":") for p in opts["--rows"].split(","))]
    target_h = int(opts["--height"])
    cell_w, cell_h = (int(v) for v in opts["--cell"].split("x"))

    rgb = np.array(Image.open(src_path).convert("RGB")).astype(np.int16)
    fg = ~magenta_mask(rgb)
    row_bands = runs(fg.sum(1) > 2, 20)
    if len(row_bands) != len(rows_spec):
        sys.exit(f"expected {len(rows_spec)} rows, found {len(row_bands)}: {row_bands}")

    # Cut frames (source resolution), tight to their content.
    src_frames = []
    for (y0, y1), (name, count) in zip(row_bands, rows_spec):
        cols = runs(fg[y0:y1].sum(0) > 2, 20)
        if len(cols) != count:
            sys.exit(f"row '{name}': expected {count} frames, found {len(cols)}: {cols}")
        for x0, x1 in cols:
            m = fg[y0:y1, x0:x1]
            ys = np.where(m.any(1))[0]
            src_frames.append((rgb[y0 + ys.min():y0 + ys.max() + 1, x0:x1], m[ys.min():ys.max() + 1]))

    factor = src_frames[0][1].shape[0] / target_h
    print(f"scale 1/{factor:.2f} (standing pose {src_frames[0][1].shape[0]} px -> {target_h} px)")
    small = shared_palette([crop_alpha(downscale(r, m, factor)) for r, m in src_frames])

    sheet = np.zeros((cell_h * len(rows_spec), cell_w * max(c for _, c in rows_spec), 4), np.uint8)
    i = 0
    for row, (name, count) in enumerate(rows_spec):
        for col in range(count):
            f = small[i]
            i += 1
            fh, fw = f.shape[:2]
            dx = int(round(cell_w / 2 - anchor_x(f, target_h)))
            dy = cell_h - fh
            if dx < 0 or dx + fw > cell_w or dy < 0:
                print(f"  warning: {name} {col + 1} ({fw}x{fh}) is clipped by the {cell_w}x{cell_h} cell")
            for y in range(fh):
                for x in range(fw):
                    ty, tx = y + dy, x + dx
                    if f[y, x, 3] and 0 <= ty < cell_h and 0 <= tx < cell_w:
                        sheet[row * cell_h + ty, col * cell_w + tx] = f[y, x]
            print(f"  {name} {col + 1}: {fw}x{fh}")
    Image.fromarray(sheet, "RGBA").save(out_path)

    sprite = {"sheet": os.path.splitext(os.path.basename(out_path))[0], "cell": [cell_w, cell_h],
              "rows": [n for n, _ in rows_spec], "frames": {n: c for n, c in rows_spec}, "foot": cell_h}
    print("sprite entry:", json.dumps(sprite))

    if opts["--debug"]:
        os.makedirs(opts["--debug"], exist_ok=True)
        bg = Image.new("RGBA", (sheet.shape[1], sheet.shape[0]), (68, 117, 65, 255))
        bg.alpha_composite(Image.fromarray(sheet, "RGBA"))
        bg.resize((sheet.shape[1] * 3, sheet.shape[0] * 3), Image.NEAREST).save(
            os.path.join(opts["--debug"], "sheet_x3.png"))


if __name__ == "__main__":
    main()

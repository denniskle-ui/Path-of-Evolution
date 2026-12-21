#!/usr/bin/env python3
"""Turns an AI-generated sprite strip (frames side by side on a flat magenta background,
upscaled "fake" pixel art) into clean native-resolution frames for an LPC-style sheet.

Usage:
  python3 tools/ai_sheet_import.py <strip.png> <target sheet.png> [--stand <n>] [--debug <dir>]

  --stand <n>  also use walk frame n (1-based) as the left/right standing pose (column 0), so idle
               and walk come from the same drawing. Default 4 (the AI's "feet together" frame);
               0 keeps the existing standing pose.

What it does:
  1. Keys out the magenta background (#FF00FF and the slightly off shades AI images use).
  2. Splits the strip into frames at fully transparent columns.
  3. Finds the fake pixel grid (AI "pixels" are ~12 px, not an exact integer) and samples one
     colour per grid cell (median of the cell centre), which gives the figure at native size.
  4. Reduces all frames to one shared palette so colours do not flicker between frames.
  5. Aligns every frame on a common baseline (feet) and on the head's horizontal centre,
     using the standing pose already in the target sheet (row "right", column 0) as reference.
  6. Writes the walk cycle into columns 1-8 of the "right" row (frames repeated in order)
     and the mirrored frames into the "left" row. Up/down rows stay untouched.

The target sheet uses the LPC layout of LayeredSprite: 9 columns x 4 rows of 64x64,
rows = up, left, down, right.
"""
import os
import sys

import numpy as np
from PIL import Image

FRAME = 64
ROW_LEFT = 1
ROW_RIGHT = 3
WALK_COLUMNS = 8
PALETTE_COLORS = 32
ALPHA_MIN_SHARE = 0.5  # a cell is opaque when at least half of its centre is not background


def magenta_mask(rgb: np.ndarray) -> np.ndarray:
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    return (r > 150) & (b > 150) & (g < 120) & (np.abs(r - b) < 90)


def split_frames(fg: np.ndarray) -> list:
    cols = fg.sum(0) > 2
    segs, start = [], None
    for x, v in enumerate(cols):
        if v and start is None:
            start = x
        elif not v and start is not None:
            if x - start > 20:
                segs.append((start, x))
            start = None
    if start is not None:
        segs.append((start, len(cols)))
    return segs


def grid_fit(rgb: np.ndarray, axis: int) -> tuple:
    """Returns (period, phase) of the fake pixel grid along one axis (edges line up on it)."""
    d = np.abs(np.diff(rgb, axis=axis)).sum(2).sum(1 - axis).astype(float)
    idx = np.arange(len(d)) + 0.5  # an edge sits between pixel i and i+1
    best = (0.0, 12.0, 0.0)
    for period in np.arange(8.0, 16.0, 0.05):
        for phase in np.arange(0.0, period, 0.25):
            off = (idx - phase) % period
            on = (off < 0.75) | (off > period - 0.75)
            score = d[on].mean() / (d.mean() + 1e-9)
            if score > best[0]:
                best = (score, period, phase)
    return best[1], best[2]


def sample_grid(rgb: np.ndarray, bg: np.ndarray, px: tuple, py: tuple) -> np.ndarray:
    """Samples one RGBA pixel per grid cell (median of the inner half of the cell)."""
    (per_x, ph_x), (per_y, ph_y) = px, py
    h, w = bg.shape
    nx = int((w - ph_x) // per_x)
    ny = int((h - ph_y) // per_y)
    out = np.zeros((ny, nx, 4), np.uint8)
    for j in range(ny):
        y0 = ph_y + j * per_y
        ya, yb = int(round(y0 + per_y * 0.25)), int(round(y0 + per_y * 0.75))
        for i in range(nx):
            x0 = ph_x + i * per_x
            xa, xb = int(round(x0 + per_x * 0.25)), int(round(x0 + per_x * 0.75))
            cell_bg = bg[ya:yb, xa:xb]
            if cell_bg.size == 0 or (~cell_bg).mean() < ALPHA_MIN_SHARE:
                continue
            px_ = rgb[ya:yb, xa:xb][~cell_bg]
            out[j, i, :3] = np.median(px_, axis=0)
            out[j, i, 3] = 255
    return out


def crop_alpha(a: np.ndarray) -> np.ndarray:
    ys, xs = np.where(a[..., 3] > 0)
    return a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def head_center_x(a: np.ndarray) -> float:
    """Horizontal centre of the top 35% (head/hair): stable while legs and arms swing."""
    ys, xs = np.where(a[..., 3] > 0)
    top = ys.min() + (ys.max() - ys.min()) * 0.35
    return float(xs[ys <= top].mean())


def shared_palette(frames: list) -> list:
    strip = np.concatenate([f for f in frames], axis=1)
    img = Image.fromarray(strip, "RGBA")
    rgb = Image.fromarray(strip[..., :3], "RGB")
    q = rgb.quantize(colors=PALETTE_COLORS, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    qa = np.array(q.convert("RGB"))
    out = np.dstack([qa, np.array(img)[..., 3]])
    result, x = [], 0
    for f in frames:
        result.append(out[:, x:x + f.shape[1]])
        x += f.shape[1]
    return result


def main() -> None:
    args = sys.argv[1:]
    debug = None
    stand = 4
    if "--stand" in args:
        i = args.index("--stand")
        stand = int(args[i + 1])
        del args[i:i + 2]
    if "--debug" in args:
        i = args.index("--debug")
        debug = args[i + 1]
        del args[i:i + 2]
    src_path, target_path = args

    rgb = np.array(Image.open(src_path).convert("RGB")).astype(np.int16)
    bg = magenta_mask(rgb)
    segs = split_frames(~bg)
    print(f"{len(segs)} frames found: {segs}")

    frames = []
    for s, e in segs:
        x0, x1 = max(0, s - 20), min(rgb.shape[1], e + 20)
        sub, sub_bg = rgb[:, x0:x1], bg[:, x0:x1]
        gx, gy = grid_fit(sub, 1), grid_fit(sub, 0)
        a = crop_alpha(sample_grid(sub, sub_bg, gx, gy))
        print(f"  frame x{s}-{e}: grid {gx[0]:.2f}x{gy[0]:.2f} px -> {a.shape[1]}x{a.shape[0]}")
        frames.append(a)

    # Common height for all frames (pad shorter ones at the top), then shared palette.
    hmax = max(f.shape[0] for f in frames)
    frames = [np.pad(f, ((hmax - f.shape[0], 0), (0, 0), (0, 0))) for f in frames]
    frames = shared_palette(frames)

    sheet = np.array(Image.open(target_path).convert("RGBA"))
    ref = sheet[ROW_RIGHT * FRAME:(ROW_RIGHT + 1) * FRAME, 0:FRAME]
    ref_bottom = int(np.where(ref[..., 3] > 0)[0].max())
    ref_cx = head_center_x(ref)

    cells = []
    for f in frames:
        cell = np.zeros((FRAME, FRAME, 4), np.uint8)
        ys, _ = np.where(f[..., 3] > 0)
        dy = ref_bottom - ys.max()
        dx = int(round(ref_cx - head_center_x(f)))
        h, w = f.shape[:2]
        for y in range(h):
            for x in range(w):
                ty, tx = y + dy, x + dx
                if f[y, x, 3] and 0 <= ty < FRAME and 0 <= tx < FRAME:
                    cell[ty, tx] = f[y, x]
        cells.append(cell)

    for col in range(WALK_COLUMNS):
        c = cells[col % len(cells)]
        x = (col + 1) * FRAME
        sheet[ROW_RIGHT * FRAME:(ROW_RIGHT + 1) * FRAME, x:x + FRAME] = c
        sheet[ROW_LEFT * FRAME:(ROW_LEFT + 1) * FRAME, x:x + FRAME] = c[:, ::-1]
    if stand > 0:
        c = cells[stand - 1]
        sheet[ROW_RIGHT * FRAME:(ROW_RIGHT + 1) * FRAME, 0:FRAME] = c
        sheet[ROW_LEFT * FRAME:(ROW_LEFT + 1) * FRAME, 0:FRAME] = c[:, ::-1]
    Image.fromarray(sheet, "RGBA").save(target_path)
    print(f"wrote walk cycle into {target_path}")

    if debug:
        os.makedirs(debug, exist_ok=True)
        strip = np.concatenate([ref] + cells, axis=1)
        Image.fromarray(strip, "RGBA").resize((strip.shape[1] * 6, FRAME * 6), Image.NEAREST).save(
            os.path.join(debug, "walk_frames_x6.png"))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Turns an AI-generated sprite sheet (figures on a flat magenta background, one animation per row,
frames left to right, facing right) into a clean battle sheet for BattleView's sheet units.

Usage:
  python3 tools/ai_sheet_import.py <out.png> <ai_sheet.png> <rows> [<ai_sheet2.png> <rows2> ...]
                                   [--height 51] [--cell 96x64] [--sample smooth|crisp] [--colors 32] [--bg magenta|magenta-edge|flat]
                                   [--debug <dir>]
  e.g. ... out.png side.png idle:2,walk:4,attack:5 iso.jpg walk_front:4,walk_back:4:2.3.4

  <rows>    animation names and frame counts in the order of the rows in that image. The counts are
            checked against what the script detects, so a broken AI sheet fails loudly. An optional
            third part keeps only some frames (1-based, dot-separated), e.g. drop a frame where the
            AI swapped the weapon hand; "-" skips the row. Several source images (or the same image
            twice, to split a row into e.g. idle + walk) go into one output sheet. "2m" mirrors frame 2
            (figure facing left). "4+" as count: at least 4 frames (crumbs at the end of a row fall apart).
  --height  target height in pixels of each source's first frame (top-left, its standing pose, even
            when that frame is not kept); all frames of a source share that scale
            factor, so crouching or lying frames stay smaller. Import at the size the game shows
            and draw at scale 1.0: scaling pixel art at runtime by a non-integer factor makes it look
            uneven and soft. Below ~50 px the AI figures lose their faces.
  --sample  smooth (default): area average, clean but slightly soft. crisp: median colour per pixel,
            harder edges but noisier on detailed AI art.
  --colors  shared palette size (default 32).
  --bg      magenta (default), magenta-edge for purple clothing on bright magenta, or flat for a
            plain grey/light background keyed by the corner colour (needs scipy).
  --cell    output cell size; the figure is anchored at the cell's horizontal centre, feet on the
            bottom pixel row.

What it does:
  1. Keys out magenta (#FF00FF and the off shades AI images use).
  2. Finds the rows (horizontal background bands) and the frames inside each row (background
     columns). Cell sizes in AI sheets are never exact, so frames are found by content, not by grid.
  3. Downscales every frame with one common factor (see --sample; hard alpha edge either way),
     and reduces all frames to one shared palette (no colour flicker).
  4. Aligns frames: feet on one baseline, horizontally on the body's centre line (median of the
     chest/belt band), so the figure does not jump between frames or animations.
  5. Writes one row per animation and prints the "sprite" entry for data/ (sheet, cell, rows, frames, foot).
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

PALETTE_COLORS = 32


def magenta_mask(rgb: np.ndarray, edge_only: bool = False) -> np.ndarray:
    """Magenta and magenta blends (JPEG noise, dark-outline-to-magenta edges): red and blue both well
    above green and close to each other."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    magenta = (r - g > 55) & (b - g > 55) & (np.abs(r - b) < 70)
    if edge_only:
        # A violet scarf can pass the blend test too. Only remove blends within two source
        # pixels of strong magenta, including in the gaps between arms and torso.
        bright = magenta & (r - g > 160) & (b - g > 160)
        nearby = Image.fromarray(bright.astype(np.uint8)).filter(ImageFilter.MaxFilter(5))
        magenta &= np.asarray(nearby) > 0
    return magenta


def flat_background_mask(rgb: np.ndarray, tol: int = 22) -> np.ndarray:
    """For sheets on a flat grey/light background instead of magenta: pixels close to the corner
    colour that are connected to the image border, plus enclosed pockets of exactly that colour
    (gaps between arm and body). Silver hair and light cloth have shading, so they survive."""
    from scipy import ndimage
    bg = np.median(np.concatenate([rgb[:8, :8].reshape(-1, 3), rgb[-8:, -8:].reshape(-1, 3)]), 0)
    near = (np.abs(rgb - bg).max(-1) <= tol)
    labels, n = ndimage.label(near)
    border = set(np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))) - {0}
    keep = np.zeros(n + 1, bool)
    keep[list(border)] = True
    sizes = ndimage.sum(np.ones_like(labels), labels, range(n + 1))
    for i in range(1, n + 1):
        if not keep[i] and sizes[i] >= 150:
            px = rgb[labels == i]
            keep[i] = np.abs(px.mean(0) - bg).max() <= 6 and px.std(0).max() <= 7
    return keep[labels]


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


def downscale_crisp(rgb: np.ndarray, alpha: np.ndarray, factor: float) -> np.ndarray:
    """Point-sampled downscale: each target pixel takes the median colour of the centre of its source
    block (no blending with neighbours, so edges and outlines stay hard instead of turning into
    in-between colours). Alpha comes from the coverage of the whole block."""
    h, w = alpha.shape
    nh, nw = max(1, round(h / factor)), max(1, round(w / factor))
    fy, fx = h / nh, w / nw
    out = np.zeros((nh, nw, 4), np.uint8)
    for j in range(nh):
        y0, y1 = int(j * fy), max(int(j * fy) + 1, int((j + 1) * fy))
        cy0, cy1 = int(j * fy + fy * 0.25), max(int(j * fy + fy * 0.25) + 1, int(j * fy + fy * 0.75))
        for i in range(nw):
            x0, x1 = int(i * fx), max(int(i * fx) + 1, int((i + 1) * fx))
            if alpha[y0:y1, x0:x1].mean() < 0.5:
                continue
            cx0, cx1 = int(i * fx + fx * 0.25), max(int(i * fx + fx * 0.25) + 1, int(i * fx + fx * 0.75))
            centre = rgb[cy0:cy1, cx0:cx1][alpha[cy0:cy1, cx0:cx1]]
            if len(centre) == 0:
                centre = rgb[y0:y1, x0:x1][alpha[y0:y1, x0:x1]]
            out[j, i, :3] = np.median(centre, axis=0)
            out[j, i, 3] = 255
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


def cut_frames(src_path: str, rows_spec: list, bg: str = "magenta", split: bool = False) -> tuple:
    """Returns ([(row name, [(rgb, mask), ...]), ...], height of the first frame) at source
    resolution, frames tight to their content. `split`: one pair of frames in a row may touch, it is
    divided at its emptiest column."""
    rgb = np.array(Image.open(src_path).convert("RGB")).astype(np.int16)
    fg = ~(flat_background_mask(rgb) if bg == "flat" else magenta_mask(rgb, edge_only=bg == "magenta-edge"))
    row_bands = runs(fg.sum(1) > 2, 20)
    if len(row_bands) != len(rows_spec):
        sys.exit(f"{src_path}: expected {len(rows_spec)} rows, found {len(row_bands)}: {row_bands}")
    out = []
    first_h = 0
    for (y0, y1), (name, count, keep) in zip(row_bands, rows_spec):
        cols = runs(fg[y0:y1].sum(0) > 2, 20)
        if split and len(cols) == abs(count) - 1:
            i = max(range(len(cols)), key=lambda n: cols[n][1] - cols[n][0])
            x0, x1 = cols[i]
            third = (x1 - x0) // 3
            at = x0 + third + int(np.argmin(fg[y0:y1, x0 + third:x1 - third].sum(0)))
            cols[i:i + 1] = [(x0, at), (at, x1)]
        if len(cols) < abs(count) if count < 0 else len(cols) != count:
            sys.exit(f"{src_path} row '{name}': expected {abs(count)} frames, found {len(cols)}: {cols}")
        frames = []
        for n, (x0, x1) in enumerate(cols, 1):
            m = fg[y0:y1, x0:x1]
            ys = np.where(m.any(1))[0]
            first_h = first_h or int(ys.max() - ys.min() + 1)
            if keep == "-" or (keep and n not in keep):
                continue
            frame = (rgb[y0 + ys.min():y0 + ys.max() + 1, x0:x1], m[ys.min():ys.max() + 1])
            frames.append(tuple(part[:, ::-1] for part in frame) if keep and keep[n] else frame)
        if keep != "-":
            out.append((name, frames))
    return out, first_h


def parse_rows(spec: str) -> list:
    rows = []
    for part in spec.split(","):
        bits = part.split(":")
        keep = bits[2] if len(bits) > 2 and bits[2] == "-" else (
            {int(k.rstrip("m")): k.endswith("m") for k in bits[2].split(".")} if len(bits) > 2 else {})
        rows.append((bits[0], -int(bits[1][:-1]) if bits[1].endswith("+") else int(bits[1]), keep))
    return rows


def main(argv=None) -> None:
    args = sys.argv[1:] if argv is None else list(argv)
    opts = {"--height": "51", "--cell": "96x64", "--debug": None, "--sample": "smooth", "--colors": "32", "--bg": "magenta"}
    for k in list(opts):
        if k in args:
            i = args.index(k)
            opts[k] = args[i + 1]
            del args[i:i + 2]
    out_path, pairs = args[0], args[1:]
    if not pairs or len(pairs) % 2:
        sys.exit(__doc__)
    target_h = int(opts["--height"])
    scaler = downscale_crisp if opts["--sample"] == "crisp" else downscale
    global PALETTE_COLORS
    PALETTE_COLORS = int(opts["--colors"])
    cell_w, cell_h = (int(v) for v in opts["--cell"].split("x"))

    rows = []  # (name, [small RGBA frames])
    for src_path, spec in zip(pairs[0::2], pairs[1::2]):
        cut, first_h = cut_frames(src_path, parse_rows(spec), opts["--bg"])
        factor = first_h / target_h
        print(f"{src_path}: scale 1/{factor:.2f}")
        for name, frames in cut:
            rows.append((name, [crop_alpha(scaler(r, m, factor)) for r, m in frames]))

    # One palette across every frame of every source, so colours match between animations.
    flat = shared_palette([f for _, frames in rows for f in frames])
    i = 0
    for r, (name, frames) in enumerate(rows):
        rows[r] = (name, flat[i:i + len(frames)])
        i += len(frames)

    sheet = np.zeros((cell_h * len(rows), cell_w * max(len(f) for _, f in rows), 4), np.uint8)
    for row, (name, frames) in enumerate(rows):
        for col, f in enumerate(frames):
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
              "rows": [n for n, _ in rows], "frames": {n: len(f) for n, f in rows}, "foot": cell_h}
    print("sprite entry:", json.dumps(sprite))

    if opts["--debug"]:
        os.makedirs(opts["--debug"], exist_ok=True)
        bg = Image.new("RGBA", (sheet.shape[1], sheet.shape[0]), (68, 117, 65, 255))
        bg.alpha_composite(Image.fromarray(sheet, "RGBA"))
        bg.resize((sheet.shape[1] * 3, sheet.shape[0] * 3), Image.NEAREST).save(
            os.path.join(opts["--debug"], "sheet_x3.png"))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Imports an AI-generated weapon sheet (items on a flat magenta background, in rows, not touching)
into separate weapon images: one in-hand sprite per weapon plus an inventory icon.

Usage:
  python3 tools/ai_weapon_import.py <ai_sheet.jpg> <names> --size 20 [--grip diagonal|bow|center|top] [--icon 18]
  e.g. ... swords.jpg old_sword,iron_sword,steel_sword,short_sword/sabre,knight_sword,crystal_sword,golden_sword --size 22

  <names>  one name per item, rows separated by "/", items by ","; "-" skips an item.
           A name ending in "_drawn" (bows) or "_back" (inner side of a shield) gets no icon: it is a
           second state or view of the item above it.
  --size   largest side in pixels of the BIGGEST item on the sheet. All items share one scale factor,
           so a short sword stays shorter than a long one. This is the size drawn in the hand (1:1).
  --grip   where the hand holds it, as a first guess (fine-tuned later per frame):
           diagonal = weapons drawn handle bottom-left, tip top-right: 18 % along the weapon from
                      the pommel; bow = bows drawn upright with the string on the left: middle of the
                      bow body (right edge, half height); center = shields (handle in the middle),
           flasks; top = lanterns, held by the ring. "diagonal:0.4" grips further up the shaft
           (staves, spears).
  --colors shared palette size (default 64).
  --icon   largest side of the inventory icon; each icon is scaled on its own to fill that size.

Writes assets/sprites/weapons/<name>.png and assets/sprites/weapons/icons/<name>.png and prints the
"art" entries for data/items: { "sprite": res path, "icon": res path, "size": [w, h], "grip": [x, y] }.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ai_sheet_import  # noqa: E402
from ai_sheet_import import crop_alpha, downscale, shared_palette  # noqa: E402
import ai_tiles_import  # noqa: E402
from ai_tiles_import import cut_objects  # noqa: E402


def weapon_magenta_mask(rgb: np.ndarray) -> np.ndarray:
    """Background = "almost no green" magenta (also in holes), plus every lighter magenta connected to it:
    that is the glow some sheets have around the items. Violet gems and liquids are close to magenta too,
    but have more green and an outline between them and the background, so they stay."""
    wide = ai_sheet_import.magenta_mask(rgb)
    pure = wide & (rgb[..., 1] < 30)
    labels, _ = ndimage.label(wide)
    solid = np.bincount(labels[pure], minlength=labels.max() + 1) > 400  # not just a few dark violet pixels
    solid[0] = False
    glow = solid[labels]
    # Inside the item the wide key may only follow the glow for a few pixels, never fill a violet area.
    return pure | (glow & ndimage.binary_dilation(pure, iterations=GLOW_REACH))


def remove_spill(rgb: np.ndarray, m: np.ndarray) -> np.ndarray:
    """Takes the magenta tint out of the pixels next to the cut edge: red and blue may both exceed green
    only as far as the smaller excess of the item's inside allows, so brown and violet keep their hue."""
    edge = m & ~ndimage.binary_erosion(m, iterations=SPILL_WIDTH)
    out = rgb.copy()
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    spill = np.where(edge, np.clip(np.minimum(r, b) - g, 0, None), 0)
    out[..., 0] = r - spill
    out[..., 2] = b - spill
    return out


GLOW_REACH = 40  # source pixels
SPILL_WIDTH = 7

ai_tiles_import.magenta_mask = weapon_magenta_mask

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "sprites", "weapons")


def opt(name: str, default: str) -> str:
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else default


def grip_point(img: np.ndarray, mode: str) -> list:
    ys, xs = np.where(img[..., 3] > 0)
    if mode == "center":
        return [img.shape[1] // 2, img.shape[0] // 2]
    if mode == "top":
        return [img.shape[1] // 2, 1]
    if mode == "bow":
        mid = img.shape[0] // 2
        row = np.where(img[mid, :, 3] > 0)[0]
        return [int(row.max()) - 1 if len(row) else img.shape[1] // 2, mid]
    # Pommel = most bottom-left pixel, tip = most top-right pixel (along the 45 degree diagonal).
    pommel = np.argmax(ys - xs)
    tip = np.argmax(xs - ys)
    p = np.array([xs[pommel], ys[pommel]], float)
    t = np.array([xs[tip], ys[tip]], float)
    g = p + (t - p) * float((mode.split(":") + ["0.18"])[1])
    return [int(round(g[0])), int(round(g[1]))]


def main() -> None:
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    src, names_arg = sys.argv[1], sys.argv[2]
    size = int(opt("--size", "20"))
    icon = int(opt("--icon", "18"))
    mode = opt("--grip", "diagonal")
    # Gems and crystals are small but colourful: more colours than for figures, or they turn grey.
    ai_sheet_import.PALETTE_COLORS = int(opt("--colors", "64"))
    names = [row.split(",") for row in names_arg.split("/")]
    objects = [(name, remove_spill(rgb, m), m) for name, rgb, m in cut_objects(src, names)]
    biggest = max(max(rgb.shape[:2]) for _, rgb, _ in objects)
    factor = biggest / size
    sprites = [crop_alpha(downscale(rgb, m, factor)) for _, rgb, m in objects]
    sprites = shared_palette(sprites)
    os.makedirs(os.path.join(OUT_DIR, "icons"), exist_ok=True)
    art = {}
    for (name, rgb, m), img in zip(objects, sprites):
        img = crop_alpha(img)
        Image.fromarray(np.ascontiguousarray(img), "RGBA").save(os.path.join(OUT_DIR, name + ".png"))
        entry = {"sprite": f"res://assets/sprites/weapons/{name}.png", "size": [img.shape[1], img.shape[0]],
                 "grip": grip_point(img, mode)}
        if not name.endswith(("_drawn", "_back")):
            ic = crop_alpha(downscale(rgb, m, max(rgb.shape[:2]) / icon))
            Image.fromarray(np.ascontiguousarray(ic), "RGBA").save(os.path.join(OUT_DIR, "icons", name + ".png"))
            entry["icon"] = f"res://assets/sprites/weapons/icons/{name}.png"
        art[name] = entry
    print(json.dumps(art, indent=1))


if __name__ == "__main__":
    main()

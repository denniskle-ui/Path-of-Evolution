#!/usr/bin/env python3
"""Cuts the people sheets (assets/terrain/source/people_*.jpg, prompts IN-PA to IN-PE) into game pictures.

assets/town/keepers/<id>.png           three pictures side by side: standing, two of the working motion
assets/town/keepers/<id>_portrait.png  head and shoulders for the talk window
assets/town/guests/<id>.png            a seated guest: facing down-left, facing up-right
Usage: python3 tools/people_import.py
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SOURCE = os.path.join(ROOT, "assets/terrain/source/people_%s.jpg")
KEEPERS = {"inn": ["tavern", "guild", "healer", "waitress"], "crafts": ["library", "herbalist", "smithy", "workshop"],
           "market": ["shop", "tailor", "tannery", "stable"],
           "helpers": ["cook", "gardener", "apprentice", "gem_cutter"]}
# Nobody talks to them, so they need no portrait.
HELPERS = ["cook", "gardener", "apprentice", "gem_cutter", "waitress"]
GUESTS = ["warrior", "knight", "herb_child", "archer", "old_man", "orc", "hooded", "girl"]
PIXEL = 8  # one game pixel is this big in the sheets
SEATED = 9  # guests on chairs are drawn a little too large
# Rows above the face that the round frame of the talk window may cut off.
TRIM = {"herbalist": 9, "healer": 1, "library": 7, "tavern": 1}


def key(image):
    """Colours and mask without the magenta background."""
    a = np.asarray(image.convert("RGB")).astype(np.float32)
    pink = np.minimum(a[..., 0], a[..., 2]) - a[..., 1]
    return a, pink < 70


def small(a, q, factor=PIXEL, loose=False):
    h, w = q.shape[0] // factor, q.shape[1] // factor
    a, q = a[:h * factor, :w * factor], q[:h * factor, :w * factor]
    boxes = lambda m: m.reshape(h, factor, w, factor, -1).swapaxes(1, 2).reshape(h, w, factor * factor, -1)
    am, qm = boxes(a), boxes(q.astype(np.float32))
    # The middle of each pixel is free of JPEG noise and of the neighbour's colour.
    n = qm.sum(2)
    col = (am * qm).sum(2) / np.maximum(n, 1)
    alpha = n[..., 0] > factor * factor * 0.5
    p = col.astype(int)
    edge = alpha & ~nd.binary_erosion(np.pad(alpha, 1))[1:-1, 1:-1]
    alpha &= ~(edge & (np.minimum(p[..., 0], p[..., 2]) - p[..., 1] > 40))
    lab, k = nd.label(alpha, np.ones((3, 3)))
    if k:
        sizes = nd.sum(alpha, lab, range(1, k + 1))
        alpha &= np.isin(lab, 1 + np.nonzero(sizes >= (1 if loose else 3))[0])
    return np.dstack([col * alpha[..., None], alpha * 255]).clip(0, 255).astype(np.uint8)


def cells(name, factor=PIXEL):
    image = Image.open(SOURCE % name)
    w, h = image.width // 4, image.height // 4
    for row in range(4):
        out = []
        for col in range(4):
            a, q = key(image.crop((col * w, row * h, col * w + w, row * h + h)))
            out.append(small(a, q, factor, name == "helpers" and row == 1))
        yield out


def feet(p):
    """Middle of the feet, lowest row."""
    ys, xs = np.nonzero(p[..., 3])
    low = xs[ys > ys.max() - 7]
    return (low.min() + low.max() + 1) // 2, ys.max() + 1


def body(p):
    """Middle of head and chest, lowest row."""
    ys, xs = np.nonzero(p[..., 3])
    return int(np.median(xs[ys < ys.min() + 26])), ys.max() + 1


def portrait(p, name):
    """Without loose pixels, the head in the middle."""
    lab, _ = nd.label(p[..., 3] > 0, np.ones((3, 3)))
    p = p * (lab == 1 + np.argmax(np.bincount(lab.ravel())[1:]))[..., None]
    ys, xs = np.nonzero(p[..., 3])
    p = p[ys.min() + TRIM.get(name, 0):ys.max() + 1]
    ys, xs = np.nonzero(p[..., 3])
    middle = int(np.median(xs[(ys > 4) & (ys < 30)]))
    half = max(middle - xs.min(), xs.max() + 1 - middle)
    wide = np.zeros((p.shape[0], half * 2, 4), np.uint8)
    cut = p[:, xs.min():xs.max() + 1]
    at = half - (middle - xs.min())
    wide[:, at:at + cut.shape[1]] = cut
    return Image.fromarray(wide)


def strip(pictures, feet=feet):
    """Equal cells with the feet in the middle of the lowest row."""
    left = up = 0
    for p in pictures:
        ys, xs = np.nonzero(p[..., 3])
        x, y = feet(p)
        left = max(left, x - xs.min(), xs.max() + 1 - x)
        up = max(up, y - ys.min())
    sheet = np.zeros((up, left * 2 * len(pictures), 4), np.uint8)
    for i, p in enumerate(pictures):
        ys, xs = np.nonzero(p[..., 3])
        x, y = feet(p)
        cut = p[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
        at = i * left * 2 + left - (x - xs.min())
        sheet[up - cut.shape[0]:, at:at + cut.shape[1]] = cut
    return Image.fromarray(sheet)


def main():
    keepers = os.path.join(ROOT, "assets/town/keepers")
    guests = os.path.join(ROOT, "assets/town/guests")
    os.makedirs(guests, exist_ok=True)
    for sheet, names in KEEPERS.items():
        for name, row in zip(names, cells(sheet)):
            strip(row[:3]).save(os.path.join(keepers, name + ".png"), optimize=True)
            if name not in HELPERS:
                portrait(row[3], name).save(os.path.join(keepers, name + "_portrait.png"), optimize=True)
    for i, row in enumerate(cells("guests", SEATED)):
        for k in range(2):
            strip(row[k * 2:k * 2 + 2], body).save(os.path.join(guests, GUESTS[i * 2 + k] + ".png"), optimize=True)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Imports LPC sprite layers listed in tools/lpc_manifest.json.

Usage: python3 tools/lpc_import.py <path to Universal-LPC-Spritesheet-Character-Generator checkout>

For each layer it writes assets/sprites/lpc/<id>.png as a normalized walk sheet
(9 columns x 4 rows of 64x64 frames; rows = up, left, down, right; column 0 = standing),
and assets/sprites/lpc/<anim>/<id>.png for the action animations in ANIMS
(128x128 cells, figure centred, so oversized weapon swings fit; missing ones = standing pose),
and data/sprite_layers/lpc.json (id, z) plus data/credits/lpc.json (authors and licenses
from the generator's CREDITS.csv). Needs Pillow.
"""
import colorsys
import csv
import json
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FRAME, COLS, ROWS = 64, 9, 4
BIG = 128
# animation -> frame count (LPC standard). "hurt" has a single row in LPC.
ANIMS = {"slash": 6, "thrust": 8, "shoot": 13, "spellcast": 7, "hurt": 6}


def normalize_anim(img, frames, rows_in, walk_sheet):
    out = Image.new("RGBA", (BIG * frames, BIG * ROWS))
    off = (BIG - FRAME) // 2
    if img is None:
        for row in range(ROWS):
            stand = walk_sheet.crop((0, row * FRAME, FRAME, row * FRAME + FRAME))
            for col in range(frames):
                out.paste(stand, (col * BIG + off, row * BIG + off))
        return out
    img = img.convert("RGBA")
    cell = img.height // rows_in
    pad = (BIG - cell) // 2
    for row in range(ROWS):
        src_row = 0 if rows_in == 1 else row
        for col in range(frames):
            src_col = min(col, img.width // cell - 1)
            f = img.crop((src_col * cell, src_row * cell, src_col * cell + cell, src_row * cell + cell))
            if cell > BIG:
                f = f.crop(((cell - BIG) // 2,) * 2 + ((cell + BIG) // 2,) * 2)
                out.paste(f, (col * BIG, row * BIG))
            else:
                out.paste(f, (col * BIG + pad, row * BIG + pad))
    return out


def normalize(img):
    img = img.convert("RGBA")
    w, h = img.size
    cell = 128 if (w, h) == (1024, 512) else 64  # some bow sheets use 128px cells
    out = Image.new("RGBA", (FRAME * COLS, FRAME * ROWS))
    for row in range(ROWS):
        for col in range(COLS):
            src_col = min(col, w // cell - 1)
            f = img.crop((src_col * cell, row * cell, src_col * cell + cell, row * cell + cell))
            if cell == 128:
                f = f.crop((32, 32, 96, 96))
            out.paste(f, (col * FRAME, row * FRAME))
    return out


def recolor(img, hue=0.0, sat=1.0, val=1.0):
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            h = (h + hue / 360.0) % 1.0
            s = min(1.0, s * sat)
            v = min(1.0, v * val)
            r, g, b = colorsys.hsv_to_rgb(h, s, v)
            px[x, y] = (round(r * 255), round(g * 255), round(b * 255), a)
    return img


def credit_for(rows, src):
    # Colour variants (".../walk/blue.png") are credited under their base sheet.
    candidates = [src, os.path.dirname(src) + ".png"]
    for c in candidates:
        if c in rows:
            return rows[c]
    prefix = os.path.dirname(src)
    while prefix:
        for k, r in rows.items():
            if k.startswith(prefix + "/"):
                return r
        prefix = os.path.dirname(prefix)
    return None


def main():
    lpc = sys.argv[1]
    manifest = json.load(open(os.path.join(ROOT, "tools", "lpc_manifest.json")))
    rows = {r["filename"].strip(): r for r in csv.DictReader(open(os.path.join(lpc, "CREDITS.csv"), encoding="utf-8"))}
    out_dir = os.path.join(ROOT, "assets", "sprites", "lpc")
    os.makedirs(out_dir, exist_ok=True)
    layers, credits = [], {}
    for layer in manifest["layers"]:
        img = normalize(Image.open(os.path.join(lpc, "spritesheets", layer["src"])))
        if "recolor" in layer:
            img = recolor(img, **layer["recolor"])
        img.save(os.path.join(out_dir, layer["id"] + ".png"))
        used_sources = [layer["src"]]
        for anim, frames in ANIMS.items():
            src = layer.get("anims", {}).get(anim) or layer["src"].replace("/walk", "/" + anim)
            path = os.path.join(lpc, "spritesheets", src)
            sheet = None
            if os.path.exists(path):
                sheet = Image.open(path)
                used_sources.append(src)
                if "recolor" in layer:
                    sheet = recolor(sheet.convert("RGBA"), **layer["recolor"])
            os.makedirs(os.path.join(out_dir, anim), exist_ok=True)
            normalize_anim(sheet, frames, 1 if anim == "hurt" else ROWS, img).save(os.path.join(out_dir, anim, layer["id"] + ".png"))
        layers.append({"id": layer["id"], "z": layer["z"]})
        for src in used_sources:
            c = credit_for(rows, src)
            if c is None:
                sys.exit("No credits found for " + src)
            key = c["filename"].strip()
            entry = credits.setdefault(key, {
                "id": key,
                "authors": [a.strip() for a in c["authors"].split(",") if a.strip()],
                "licenses": [l.strip() for l in c["licenses"].split(",") if l.strip()],
                "urls": [u.strip() for u in c["urls"].split(",") if u.strip()],
                "used_as": [],
            })
            if layer["id"] not in entry["used_as"]:
                entry["used_as"].append(layer["id"])
    for sub, data in (("sprite_layers", layers), ("credits", list(credits.values()))):
        os.makedirs(os.path.join(ROOT, "data", sub), exist_ok=True)
        with open(os.path.join(ROOT, "data", sub, "lpc.json"), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent="\t")
            f.write("\n")
    print("Imported %d layers, %d credit entries" % (len(layers), len(credits)))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Imports single-sheet monster sprites (not layered) into assets/sprites/monsters/.

Usage: python3 tools/monster_import.py <download dir>
The download dir must contain the files named in SOURCES (from opengameart.org, see URLs).
Output per monster: one PNG with one row per animation (idle, walk, attack, death),
frames left to right, all facing right. Frame size and counts go into data/monsters (sprite).
"""
import json
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# animation -> (x, y of first frame, frame count, mirror) in the source sheet
SOURCES = {
    "slime": {
        "file": "lpc-monsters/slime.png",
        "cell": (64, 64),
        "anims": {"idle": (0, 128, 6, False), "walk": (0, 128, 6, False), "attack": (0, 192, 8, False)},
        "credit": {
            "authors": ["Charles Sanchez (CharlesGabriel)", "bluecarrot16"],
            "licenses": ["CC-BY-SA 3.0", "GPL 3.0"],
            "urls": ["https://opengameart.org/content/lpc-monsters"],
        },
    },
    "wolf": {
        "file": "wolfsheet1.png",
        "cell": (64, 32),
        "anims": {"idle": (320, 0, 1, False), "walk": (320, 96, 5, False), "attack": (320, 160, 5, False),
                  "death": (320, 0, 4, False)},
        "credit": {
            "authors": ["Stephen \"Redshrike\" Challener", "William.Thompsonj"],
            "licenses": ["CC-BY 3.0", "GPL 3.0", "OGA-BY 3.0"],
            "urls": ["https://opengameart.org/content/lpc-wolf-animation"],
        },
    },
}
ORDER = ["idle", "walk", "attack", "death"]


def main():
    src_dir = sys.argv[1]
    out_dir = os.path.join(ROOT, "assets", "sprites", "monsters")
    os.makedirs(out_dir, exist_ok=True)
    credits = []
    for mid, cfg in SOURCES.items():
        img = Image.open(os.path.join(src_dir, cfg["file"])).convert("RGBA")
        cw, ch = cfg["cell"]
        max_frames = max(a[2] for a in cfg["anims"].values())
        out = Image.new("RGBA", (cw * max_frames, ch * len(ORDER)))
        for row, anim in enumerate(ORDER):
            if anim not in cfg["anims"]:
                continue
            x0, y0, n, mirror = cfg["anims"][anim]
            for i in range(n):
                f = img.crop((x0 + i * cw, y0, x0 + i * cw + cw, y0 + ch))
                if mirror:
                    f = f.transpose(Image.FLIP_LEFT_RIGHT)
                out.paste(f, (i * cw, row * ch))
        out.save(os.path.join(out_dir, mid + ".png"))
        credits.append(dict(id="monsters/" + mid, used_as=[mid], **cfg["credit"]))
    with open(os.path.join(ROOT, "data", "credits", "monsters.json"), "w", encoding="utf-8") as f:
        json.dump(credits, f, ensure_ascii=False, indent="\t")
        f.write("\n")
    print("Imported", ", ".join(SOURCES))


if __name__ == "__main__":
    main()

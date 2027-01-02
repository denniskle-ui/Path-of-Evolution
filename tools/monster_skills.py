#!/usr/bin/env python3
"""Adds drawn skill moves to the battle sheets of monsters: two rows named after the skill, <skill>_front and <skill>_back.
BattleView plays them by itself when the monster uses this skill, otherwise the basic attack.

Usage: python3 tools/monster_skills.py [<id> ...] [--debug <dir>]      (run tools/monster_sheets.py before, never after)

Every delivered skill sheet (source/ai_<id>_skills.jpg) has six rows: three kinds of moves (A, B, C), each from the front and from
behind, with the standing pose in the first and last cell. SKILLS says which one shows the skill. "m" mirrors a frame that
faces left. The size comes from the standing pose, which is as high as in the battle sheet.
"""
import json
import os
import re
import sys

import numpy as np
from PIL import Image

import ai_sheet_import as cutter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "assets", "sprites", "monsters")
DATA = [os.path.join(ROOT, "data", "monsters", f) for f in ("stage1.json", "stage2.json")]
MIRRORED = "2m.3m.4m"

# monster -> (move, frames from the front, frames from behind, True = two frames touch each other)
SKILLS = {
    "wolf": ("B",), "crow": ("C",), "mushroom": ("A",), "spider": ("C",), "slime_teal": ("A",),
    "boar": ("A", MIRRORED), "horn_beetle": ("A", MIRRORED), "gill_mushroom": ("B",), "puddle_slime": ("C",), "dust_moth": ("A",),
    "root_horror": ("B",), "rubble_golem": ("B",), "storm_ram": ("A", MIRRORED), "stone_basilisk": ("A",), "field_hippogriff": ("C",),
    "cliff_harpy": ("B",), "drowned": ("A",), "gull": ("C",), "rock_crab": ("A", MIRRORED), "sand_crab": ("A", MIRRORED),
    "angler_sahuagin": ("B",), "ember_lizard": ("A",), "fire_newt": ("A",), "cave_newt": ("A", "2.3.4m"),
    "tower_chimera": ("B", "2.3.4", "2.3.4", True), "puffer_sahuagin": ("C",),
}


def frames(mid: str, sheet: np.ndarray, sprite: dict) -> list:
    """The cells of both rows at the size and in the cells of the battle sheet."""
    given = SKILLS[mid]
    move, front, back, touch = (*given, *("2.3.4", "2.3.4", False)[len(given) - 1:])
    w, h = sprite["cell"]
    still = np.nonzero(sheet[:h, :w, 3].any(1))[0]
    height = int(still.max() - still.min() + 1)
    first = "ABC".index(move) * 2
    keep = {first: front, first + 1: back}
    spec = ",".join("%d:5+:%s" % (r, keep[r]) if r in keep else "%d:1+:-" % r for r in range(6))
    rows, first_h = cutter.cut_frames(os.path.join(DIR, "source", "ai_%s_skills.jpg" % mid), cutter.parse_rows(spec), split=touch)
    small = [[cutter.crop_alpha(cutter.downscale(rgb, m, first_h / height)) for rgb, m in fr] for _, fr in rows]
    flat = cutter.shared_palette([f for row in small for f in row])
    out = np.zeros((2 * h, sheet.shape[1], 4), np.uint8)
    for n, f in enumerate(flat):
        fh, fw = f.shape[:2]
        x = min(max(round(w / 2 - cutter.anchor_x(f, height)), 0), w - fw)
        if fw > w or fh > h:
            sys.exit("%s: frame %d is larger than the cell" % (mid, n))
        y0, x0 = (n // 3 + 1) * h - fh, n % 3 * w + x
        on = f[..., 3] > 0
        out[y0:y0 + fh, x0:x0 + fw][on] = f[on]
    return out


def enter(mid: str, skill: str) -> None:
    """Writes the two rows into data/monsters, the rest of the file stays as it is."""
    for path in DATA:
        text = open(path, encoding="utf-8").read()
        at = text.find('"sheet": "ai_%s"' % mid)
        if at < 0:
            continue
        end = text.index('"scale"', at)
        part = text[at:end]
        part = re.sub(r'(, "%s_(front|back)"(: 3)?)' % skill, "", part)
        part = part.replace('"death_front"]', '"death_front", "%s_front", "%s_back"]' % (skill, skill))
        part = re.sub(r'("death_front": \d)( ?\})', r'\1, "%s_front": 3, "%s_back": 3\2' % (skill, skill), part)
        open(path, "w", encoding="utf-8").write(text[:at] + part + text[end:])


def main() -> None:
    args = sys.argv[1:]
    debug = args[args.index("--debug") + 1] if "--debug" in args else None
    monsters = {m["id"]: m for path in DATA for m in json.load(open(path, encoding="utf-8"))}
    shown = []
    for mid in [a for a in args if a in SKILLS] or SKILLS:
        sprite = monsters[mid]["sprite"]
        path = os.path.join(DIR, "ai_%s.png" % mid)
        sheet = np.array(Image.open(path).convert("RGBA"))[:8 * sprite["cell"][1]]
        skill = monsters[mid]["skills"][0]
        skill = skill if isinstance(skill, str) else skill["skill"]
        rows = frames(mid, sheet, sprite)
        Image.fromarray(np.vstack([sheet, rows])).save(path)
        enter(mid, skill)
        shown.append(np.hstack([sheet[:sprite["cell"][1], :sprite["cell"][0]], rows[:sprite["cell"][1], :3 * sprite["cell"][0]], rows[sprite["cell"][1]:, :3 * sprite["cell"][0]]]))
        print(mid, skill)
    if debug:
        half = -(-len(shown) // 2)
        both = [np.vstack(shown[:half]), np.vstack(shown[half:])]
        both[1] = np.pad(both[1], ((0, both[0].shape[0] - both[1].shape[0]), (0, 0), (0, 0)))
        im = Image.fromarray(np.hstack(both))
        ground = Image.new("RGBA", im.size, (68, 117, 65, 255))
        ground.alpha_composite(im)
        ground.resize((im.width * 3 // 2, im.height * 3 // 2), Image.NEAREST).save(os.path.join(debug, "skills.png"))


if __name__ == "__main__":
    main()

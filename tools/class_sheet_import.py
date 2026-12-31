#!/usr/bin/env python3
"""Rebuild the class portraits and battle sheets from assets/sprites/custom/source/.

  python3 tools/class_sheet_import.py build/figures [healer fluffling_archer ...]

With no names, build the full set below. Inspect the result before copying it into
assets/sprites/custom/. If the poses change, adjust the grips with grip_tool.py.
The reference JPG guides generation only. The walk and combat JPGs supply the frames.
"""
import sys
from pathlib import Path

from PIL import Image

import ai_sheet_import

SOURCE = Path(__file__).resolve().parents[1] / "assets/sprites/custom/source"

# Preferred take for each direction. The walk sheet has front A/B, then back A/B.
WALKS = {
    "healer": "AB", "spearman": "AA", "brawler": "BB", "thief": "AB", "herbalist": "AA",
    "fencer": "BB", "shieldbearer": "BB", "axeman": "AB", "trapper": "BB",
    "greatswordsman": "AA", "knight": "BB", "arcane_archer": "BA", "elementalist": "BA",
    "blood_mage": "AA", "spellblade": "BA", "duelist": "BA", "dragoon": "BB",
    "monk": "AA", "poisoner": "AB", "guardian": "AB", "shadow_runner": "BA",
    "naturalist": "AA", "spirit_seer": "BB", "summoner": "AA", "acrobat": "BA",
    "smith_apprentice": "BA", "scholar": "AB", "mechanic": "BA", "tailor": "BB",
    "leatherworker": "AB", "monster_breeder": "AA", "cook": "AB", "gem_cutter": "BA",
    "fluffling_warrior": "AA", "fluffling_mage": "BB", "fluffling_archer": "BA",
    "lanternling_warrior": "BA", "lanternling_mage": "AB", "lanternling_archer": "BB",
}
PURPLE = {"thief", "spellblade", "elementalist", "shadow_runner", "spirit_seer", "tailor"}
LUNGES = {"spearman", "fencer", "duelist", "dragoon", "shadow_runner", "spellblade"}


def walk_rows(takes, action, frames):
    rows = ["skip:5:-"] * 4
    for i, direction in enumerate(("front", "back")):
        rows[2 * i + "AB".index(takes[i])] = f"{action}_{direction}:5:{frames}"
    return ",".join(rows)


def combat_rows(name, direction):
    # A lunge holds the extended pose twice. Use the recovery pose for its last frame.
    attack = "2.3.5" if name in LUNGES else "2.3.4"
    casts = 5 if name == "elementalist" or (name == "blood_mage" and direction == "front") else 4
    return (f"attack_{direction}:5:{attack},cast_{direction}:{casts}:2.3.4,"
            f"hit_{direction}:3:2.3,death_{direction}:4:2.3.4")


def portrait(battle, target):
    """Pack LayeredSprite's up/left/down/right rows with idle + two four-step cycles."""
    sheet = Image.new("RGBA", (9 * 64, 4 * 64))
    for direction in range(4):
        for column in range(9):
            row = (1 if direction == 0 else 0) + (2 if column else 0)
            x = 16 + (96 * ((column - 1) % 4) if column else 0)
            y = row * 64
            frame = battle.crop((x, y + 2, x + 64, y + 64))
            if direction == 1:
                frame = frame.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            sheet.paste(frame, (column * 64, direction * 64))
    sheet.save(target)


def build(name, out):
    layer = f"ai_{name}_m"
    walk = str(SOURCE / f"{layer}_walk.jpg")
    battle = out / f"{layer}_battle.png"
    args = [str(battle), walk, walk_rows(WALKS[name], "idle", "1"),
            walk, walk_rows(WALKS[name], "walk", "2.3.4.5")]
    for side in ("front", "back"):
        args.extend([str(SOURCE / f"{layer}_combat_{side}.jpg"), combat_rows(name, side)])
    height = "44" if name.startswith(("fluffling_", "lanternling_")) else "51"
    bg = "magenta-edge" if name in PURPLE else "magenta"
    ai_sheet_import.main(args + ["--height", height, "--colors", "48", "--bg", bg])
    with Image.open(battle) as image:
        portrait(image, out / f"{layer}.png")


if __name__ == "__main__":
    if len(sys.argv) < 2 or set(sys.argv[2:]) - WALKS.keys():
        sys.exit(__doc__)
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for figure in sys.argv[2:] or WALKS:
        build(figure, folder)

#!/usr/bin/env python3
"""Cuts the delivered "basic moves" sheets of monsters into battle sheets (assets/sprites/monsters/ai_<id>.png).

Usage: python3 tools/monster_sheets.py [<id> ...] [--debug <dir>]

Every sheet has the same six rows: standing (3), walking front (still + 4), walking back (still + 4),
attack front (still + 3), attack back (still + 3), then still / hit / two frames of falling / crumbs.
The game wants front views facing down-right and back views facing up-right, so frames that face left are
mirrored ("m"). HEIGHT = height of the standing figure in pixels. Cutting itself: ai_sheet_import.py.
"""
import os
import sys

import ai_sheet_import

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "assets", "sprites", "monsters")

# output row -> (row in the sheet, frames)
ROWS = {"idle_front": (0, "1.2.3"), "idle_back": (2, "1"), "walk_front": (1, "2.3.4.5"), "walk_back": (2, "2.3.4.5"),
        "attack_front": (3, "2.3.4"), "attack_back": (4, "2.3.4"), "hit_front": (5, "2"), "death_front": (5, "3.4")}
COUNTS = ["3", "5", "5", "4", "4", "4+"]
LEFT = {"idle_front": "1m.2m.3m", "attack_front": "2m.3m.4m", "hit_front": "2m", "death_front": "3m.4m"}

# id -> (height, frames that differ from ROWS)
MONSTERS = {
    "boar": (32, {**LEFT, "walk_front": "2m.3m.4m.5m"}),
    "horn_beetle": (38, {**LEFT, "walk_front": "2m.3.4.5"}),
    "gill_mushroom": (38, {}),
    "puddle_slime": (22, {}),
    "dust_moth": (34, {}),
    "root_horror": (46, {}),
    "rubble_golem": (44, {"attack_front": "2m.3m.4m"}),
    "storm_ram": (40, {**LEFT, "walk_front": "2m.3.4.5", "death_front": "3m.4"}),
    "stone_basilisk": (30, {}),
    "field_hippogriff": (50, {}),
    "cliff_harpy": (44, {}),
    "drowned": (48, {"death_front": "4.5"}),
    "gull": (30, {}),
    "rock_crab": (38, {**LEFT, "walk_front": "2m.3m.4.5"}),
    "sand_crab": (30, {**LEFT, "idle_back": "1m", "walk_front": "2m.3m.4m.5m", "walk_back": "2m.3m.4m.5m"}),
    "angler_sahuagin": (46, {"idle_back": "1m", "walk_back": "2m.3m.4m.5m", "attack_back": "2m.3m.4m"}),
    "ember_lizard": (36, {}),
    "fire_newt": (34, {**LEFT, "walk_front": "2m.3m.4m.5m"}),
    "cave_newt": (30, {**LEFT, "walk_front": "2m.3m.4m.5m", "death_front": "3.4"}),
    "tower_chimera": (54, {}),
    "puffer_sahuagin": (46, {**LEFT, "walk_front": "2m.3m.4m.5m", "attack_front": "2.3.4m", "death_front": "3.4"}),
}


def main():
    args = sys.argv[1:]
    debug = args[args.index("--debug") + 1] if "--debug" in args else None
    ids = [a for a in args if a in MONSTERS] or list(MONSTERS)
    for mid in ids:
        height, other = MONSTERS[mid]
        src = os.path.join(DIR, "source", "ai_%s.jpg" % mid)
        call = [os.path.join(DIR, "ai_%s.png" % mid)]
        for name, (row, frames) in ROWS.items():
            call += [src, ",".join("%s:%s:%s" % (name, c, other.get(name, frames) if i == row else "-")
                                   for i, c in enumerate(COUNTS))]
        ai_sheet_import.main(call + ["--height", str(height)] + (["--debug", os.path.join(debug, mid)] if debug else []))


if __name__ == "__main__":
    main()

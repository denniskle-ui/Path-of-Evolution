#!/usr/bin/env python3
"""Builds a standalone web page for setting weapon grip points on a battle sheet drawn without weapon.

Usage:
  python3 tools/grip_tool.py <sprite_layer_id> <out.html> [weapon item ids ...]
  e.g. python3 tools/grip_tool.py ai_warrior_aron_bare /tmp/grips.html old_sword knight_sword buckler tower_shield

Items with a "back" image (shields) go to the left hand ("offgrips", angle 0 = upright); with any of
them the page gets a right/left hand switch and copies { "grips": ..., "offgrips": ... }.

The page shows every frame of the sheet (data/sprite_layers "battle_sheet"). Tap the fist to set the
grip point, turn the weapon with the angle buttons, choose in front of / behind the body, or "no weapon"
for a frame. A small preview plays the whole animation with the chosen weapon. "Copy" gives the
"grips" JSON to paste into the sheet's entry in data/sprite_layers. Images are embedded, so the page
works offline and can be published as is.

Grip format (same as BattleView): { row: [[x, y, angle, "front"|"back"] or null, ...] }; x/y in cell
pixels, angle in degrees clockwise from the weapon image's own pose (diagonal, tip up-right).
"""
import base64
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load_entries(folder: str) -> dict:
    out = {}
    d = os.path.join(ROOT, "data", folder)
    for f in sorted(os.listdir(d)):
        if f.endswith(".json"):
            for e in json.load(open(os.path.join(d, f), encoding="utf-8")):
                out[e["id"]] = e
    return out


def data_uri(res_path: str) -> str:
    path = os.path.join(ROOT, res_path.replace("res://", ""))
    return "data:image/png;base64," + base64.b64encode(open(path, "rb").read()).decode()


def main() -> None:
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    layer_id, out_path = sys.argv[1], sys.argv[2]
    sheet = load_entries("sprite_layers")[layer_id]["battle_sheet"]
    items = load_entries("items")
    weapon_ids = sys.argv[3:] or [i for i, e in items.items() if "art" in e][:4]
    weapons, offhands = [], []
    for w in weapon_ids:
        art = items[w]["art"]
        entry = {"id": w, "src": data_uri(art["sprite"]), "grip": art["grip"]}
        if "back" in art:  # shields: front + inner side, held in the left hand
            entry.update({"back": data_uri(art["back"]), "back_grip": art.get("back_grip", art["grip"])})
            offhands.append(entry)
        else:
            weapons.append(entry)
    config = {
        "layer": layer_id, "sheet": data_uri(sheet["file"]), "cell": sheet["cell"], "rows": sheet["rows"],
        "frames": sheet["frames"], "grips": sheet.get("grips", {}), "weapons": weapons,
        "offgrips": sheet.get("offgrips", {}), "offhands": offhands,
    }
    html = open(os.path.join(ROOT, "tools", "grip_tool_template.html"), encoding="utf-8").read()
    html = html.replace("/*CONFIG*/null", json.dumps(config))
    open(out_path, "w", encoding="utf-8").write(html)
    print(f"wrote {out_path} ({len(html) // 1024} KB)")


if __name__ == "__main__":
    main()

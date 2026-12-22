#!/usr/bin/env python3
"""Builds a standalone web page for setting grip points on battle sheets drawn without weapon.

Usage:
  python3 tools/grip_tool.py <out.html> <sprite_layer_id>=<item ids, comma separated> [...]
  e.g. python3 tools/grip_tool.py /tmp/grips.html ai_warrior_aron_bare=old_sword,knight_sword,buckler \
           ai_mage_edrin_bare=oak_wand,arcane_wand

One page holds several figures (a list switches between them; "Copy" only takes the chosen one).
The page shows every frame of a sheet (data/sprite_layers "battle_sheet"), each animation from the
front and then from behind. Tap the fist to set the grip point, turn the item with the angle
buttons, choose in front of / behind the body, or "nothing" for a frame. The same frame of the other
view (front <-> back) shows faintly, so both can be matched. A small preview plays the animation.
Items with a "back" image (shields, quivers) go to the second slot ("offgrips", angle 0 = upright),
hats and helmets (item_type helmet / hat) to the head anchor ("headgrips");
bows with a "drawn" image show it when the weapon's side is set to "in" (gespannt);
then the page has a weapon / off-hand switch and copies { "grips": ..., "offgrips": ... }.
Images are embedded, so the page works offline and can be published as is. Apply the copied JSON
with tools/apply_grips.py.

Grip format (same as BattleView): { row: [[x, y, angle, "front"|"back", face, width %, height %] or
null, ...] }; x/y in cell pixels, angle in degrees clockwise from the item image's own pose; the last
three are optional (face "out"/"in" = which side of a shield shows; width/height squash, < 0 mirrors).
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


def figure(layer_id: str, item_ids: list, layers: dict, items: dict, chars: dict) -> dict:
    sheet = layers[layer_id]["battle_sheet"]
    target = sheet.get("grips_from", layer_id)  # pairs share one set of grip points
    grip_sheet = layers[target]["battle_sheet"]
    weapons, offhands, heads = [], [], []
    for w in item_ids:
        art = items[w]["art"]
        entry = {"id": w, "src": data_uri(art["sprite"]), "grip": art["grip"]}
        if "back" in art:  # shields, quivers: outer + inner side, second slot
            entry.update({"back": data_uri(art["back"]), "back_grip": art.get("back_grip", art["grip"])})
            (heads if items[w].get("item_type") in ("helmet", "hat") else offhands).append(entry)
        else:
            if "drawn" in art:  # bows: drawn state, shown with face "in"
                entry.update({"drawn": data_uri(art["drawn"]["sprite"]), "drawn_grip": art["drawn"].get("grip", art["grip"])})
            weapons.append(entry)
    name, char_class = layer_id, ""
    for c in chars.values():
        for cls, alt in c.get("alt_sprites", {}).items():
            if alt == target:
                name, char_class = f"{c.get('name', c['id'])} ({cls})", cls
    if target != layer_id:
        name = f"{layers[layer_id].get('name', layer_id)} – teilt Griffe mit {name}"
    return {
        "layer": target, "store": target + "|" + grip_sheet.get("sheet", ""), "name": name, "cls": char_class, "sheet": data_uri(sheet["file"]), "cell": sheet["cell"],
        "rows": sheet["rows"], "frames": sheet["frames"], "grips": grip_sheet.get("grips", {}),
        "offgrips": grip_sheet.get("offgrips", {}), "weapons": weapons, "offhands": offhands, "heads": heads,
        "headgrips": grip_sheet.get("headgrips", {}),
    }


def main() -> None:
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    out_path = sys.argv[1]
    layers, items, chars = load_entries("sprite_layers"), load_entries("items"), load_entries("characters")
    figures = []
    for spec in sys.argv[2:]:
        layer_id, _, ids = spec.partition("=")
        figures.append(figure(layer_id, [i for i in ids.split(",") if i], layers, items, chars))
    html = open(os.path.join(ROOT, "tools", "grip_tool_template.html"), encoding="utf-8").read()
    html = html.replace("/*CONFIG*/null", json.dumps({"chars": figures}))
    open(out_path, "w", encoding="utf-8").write(html)
    print(f"wrote {out_path} ({len(html) // 1024} KB)")


if __name__ == "__main__":
    main()

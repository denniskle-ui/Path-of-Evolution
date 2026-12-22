#!/usr/bin/env python3
"""Builds the prompt page: all AI image prompts for characters and items, with their state in the game.

Usage: python3 tools/prompt_tool.py <out.html>

Prompts live in tools/prompt_library.json. The state of each entry is read from the repository, so the
ticks always match the code:
  eingebaut      characters: every sprite layer in "check.layers" exists in data/sprite_layers;
                 items: every type in "types" has at least one item with art (sprite or icon)
  Bild da        the source images listed in "sources" are in the repository, not built in yet
  offen          neither
Item entries are filtered like the inventory (group > subgroup > type, data/item_categories); an entry
that covers several types (one sheet for gloves, boots, earrings ...) shows under each of them.
Characters: main branch (class "branch", default its own id) > class, plus a male / female switch.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load(rel: str):
    return json.load(open(os.path.join(ROOT, rel), encoding="utf-8"))


def load_all(folder: str) -> list:
    out = []
    path = os.path.join(ROOT, "data", folder)
    for name in sorted(os.listdir(path)):
        if name.endswith(".json"):
            out += json.load(open(os.path.join(path, name), encoding="utf-8"))
    return out


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    lib = load("tools/prompt_library.json")
    de = {e["id"]: e.get("de", e.get("en", "")) for f in ("content.json", "ui.json") for e in load("data/i18n/" + f)}
    layers = {l["id"] for l in load_all("sprite_layers")}
    items = load_all("items")
    cats = [c for c in load_all("item_categories") if "id" in c]
    classes = load_all("classes")

    def has_sources(entry):
        src = entry.get("sources", [])
        return bool(src) and all(os.path.exists(os.path.join(ROOT, s)) for s in src)

    for c in lib["characters"]:
        built = all(l in layers for l in c.get("check", {}).get("layers", []))
        c["state"] = "built" if built else ("received" if has_sources(c) else "open")
    with_art = {}
    for it in items:
        t = it.get("weapon_type") or it.get("item_type")
        art = it.get("art", {})
        if art.get("icon") or art.get("sprite"):
            with_art[t] = with_art.get(t, 0) + 1
    for e in lib["items"]:
        built = all(with_art.get(t, 0) > 0 for t in e["types"])
        e["state"] = "built" if built else ("received" if has_sources(e) else "open")
    config = {
        "lib": lib,
        "cats": [{"id": c["id"], "parent": c.get("parent", ""), "name": de.get("item_categories." + c["id"], c["id"])} for c in cats],
        "classes": [{"id": c["id"], "branch": c.get("branch", c["id"]), "name": de.get("classes." + c["id"], c["id"])} for c in classes],
    }
    page = open(os.path.join(ROOT, "tools", "prompt_tool_template.html"), encoding="utf-8").read()
    page = page.replace("/*CONFIG*/null", json.dumps(config, ensure_ascii=False).replace("<", "\\u003c"))
    open(sys.argv[1], "w", encoding="utf-8").write(page)
    print("wrote", sys.argv[1], "(%d KB)" % (len(page) // 1024))


if __name__ == "__main__":
    main()

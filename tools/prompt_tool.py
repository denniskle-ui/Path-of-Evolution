#!/usr/bin/env python3
"""Builds the prompt page: all AI image prompts for characters and items, with their state in the game.

Usage: python3 tools/prompt_tool.py <out.html>        copy-only page (Claude artifact)
       python3 tools/prompt_tool.py --site <web dir>  page with "Generieren" button for the web deployment:
                                                      <web dir>/prompts/index.html (no prompts inside, asks for the
                                                      password) and <web dir>/api/ (function + prompts + references)

Prompts live in tools/prompt_library.json. The state of each entry is read from the repository, so the
ticks always match the code:
  eingebaut      characters: every sprite layer in "check.layers" exists in data/sprite_layers;
                 items: every type in "types" has at least one item with art (sprite or icon)
  Bild da        the source images listed in "sources" are in the repository, not built in yet
  offen          neither
Item entries are filtered like the inventory (group > subgroup > type, data/item_categories); an entry
that covers several types (one sheet for gloves, boots, earrings ...) shows under each of them.
"refs" of a step are the images sent to Gemini with its prompt: "file" from the repository, "from"
"<character id>/<step index>" = the result generated in that step, which wins over "file"; "en" tells the
model what the image is.
Characters: main branch (class "branch", default its own id) > class, plus a male / female switch.
"""
import json
import os
import shutil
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


def build_config() -> dict:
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
    return {
        "lib": lib,
        "cats": [{"id": c["id"], "parent": c.get("parent", ""), "name": de.get("item_categories." + c["id"], c["id"])} for c in cats],
        "classes": [{"id": c["id"], "branch": c.get("branch", c["id"]), "name": de.get("classes." + c["id"], c["id"])} for c in classes],
    }


def write_page(out: str, config) -> None:
    page = open(os.path.join(ROOT, "tools", "prompt_tool_template.html"), encoding="utf-8").read()
    if config is not None:
        page = page.replace("/*CONFIG*/null", json.dumps(config, ensure_ascii=False).replace("<", "\\u003c"))
    open(out, "w", encoding="utf-8").write(page)
    print("wrote", out, "(%d KB)" % (len(page) // 1024))


def write_site(web: str, config: dict) -> None:
    api = os.path.join(web, "api")
    refs_dir = os.path.join(api, "_data", "refs")
    os.makedirs(refs_dir, exist_ok=True)
    os.makedirs(os.path.join(web, "prompts"), exist_ok=True)
    shutil.copy(os.path.join(ROOT, "web", "api", "prompt-tool.mjs"), api)
    lib = config["lib"]
    entries = lib["characters"] + lib["items"]
    refs = {}
    for step in [s for e in entries for s in e.get("steps", [])] + [lib["design"]]:
        for ref in step.get("refs", []):
            path = ref.get("file")
            if not path:
                continue
            if os.path.exists(os.path.join(ROOT, path)):
                refs[path] = os.path.basename(path)
            elif "from" in ref:
                del ref["file"]  # not in the repository yet, the page uses the generated image
            else:
                sys.exit("missing reference image: " + path)
    if len(set(refs.values())) != len(refs):
        sys.exit("two reference images share a file name")
    for path, name in refs.items():
        shutil.copy(os.path.join(ROOT, path), os.path.join(refs_dir, name))
    with open(os.path.join(api, "_data", "config.json"), "w", encoding="utf-8") as f:
        json.dump({**config, "refs": refs}, f, ensure_ascii=False)
    write_page(os.path.join(web, "prompts", "index.html"), None)
    print("wrote", api, "(%d reference images)" % len(refs))


def main() -> None:
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "--site":
        write_site(args[1], build_config())
    elif len(args) == 1 and not args[0].startswith("-"):
        write_page(args[0], build_config())
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()

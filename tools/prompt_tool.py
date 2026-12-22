#!/usr/bin/env python3
"""Builds the prompt page: all AI image prompts for characters and items, with their state in the game.

Usage: python3 tools/prompt_tool.py <out dir>         page in use (Claude artifact): copy the prompt, download its
                                                      reference images. Writes index.html and refs/*.jpg
       python3 tools/prompt_tool.py --site <web dir>  switched off for now: page with "Generieren" button that calls
                                                      Gemini. Writes <web dir>/prompts/index.html (asks for the
                                                      password) and <web dir>/api/ (function + prompts + references).
                                                      The workflow runs it only if the repository variable
                                                      PROMPT_TOOL_GEMINI is "on"

Prompts live in tools/prompt_library.json. The state of each entry is read from the repository, so the
ticks always match the code:
  eingebaut      characters: every sprite layer in "check.layers" exists in data/sprite_layers;
                 items: every type in "types" has at least one item with art (sprite or icon), placeholders
                 from tools/standin_art.py ("standin") don't count
  Bild da        the source images listed in "sources" are in the repository, not built in yet
  offen          neither
Item entries are filtered like the inventory (group > subgroup > type, data/item_categories); an entry
that covers several types (one sheet for gloves, boots, earrings ...) shows under each of them.
"refs" of a step are the images that belong to its prompt: "file" from the repository, "from"
"<character id>/<step index>" = the result of that step, newer than "file"; "en" tells the
model what the image is.
Layout (map building): tools/prompt_library.json "layout" has one prompt per kind (tiles / objects /
obstacles) that is filled in for every area; state per area from check.files / sources there.
"planned" lists classes and item types that have prompts but are not in data/ yet, so they can be picked.
"races": every race gets the figure prompts of all classes, built here from the human ones plus the race
texts (expand_races). Every step 1 that designs a new figure also gets a stand-alone prompt for an
alternative design (add_alternatives, code "<code>.1B"); {wish} in it is filled in on the page.
Characters: main branch (class "branch", default its own id) > class, plus a male / female switch.
"""
import copy
import json
import os
import re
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

    # classes and item types that only have prompts so far; the ones in data/ win
    planned = lib.pop("planned", {})
    planned_cats = [c for c in planned.get("types", []) if c["id"] not in {x["id"] for x in cats}]
    planned_classes = [c for c in planned.get("classes", []) if c["id"] not in {x["id"] for x in classes}]

    def has_sources(entry):
        src = entry.get("sources", [])
        return bool(src) and all(os.path.exists(os.path.join(ROOT, s)) for s in src)

    expand_races(lib)
    add_alternatives(lib)
    for c in lib["characters"]:
        built = all(l in layers for l in c.get("check", {}).get("layers", []))
        c["state"] = "built" if built else ("received" if has_sources(c) else "open")
    with_art = {}
    for it in items:
        t = it.get("weapon_type") or it.get("item_type")
        art = it.get("art", {})
        if (art.get("icon") or art.get("sprite")) and not art.get("standin"):
            with_art[t] = with_art.get(t, 0) + 1
    for e in lib["items"]:
        built = all(with_art.get(t, 0) > 0 for t in e["types"])
        e["state"] = "built" if built else ("received" if has_sources(e) else "open")
    lib["layout_items"] = expand_layout(lib.get("layout", {}), de)
    add_codes(lib)
    return {
        "lib": lib,
        "cats": [{"id": c["id"], "parent": c.get("parent", ""), "name": de.get("item_categories." + c["id"], c["id"])} for c in cats] + planned_cats,
        "classes": [{"id": c["id"], "branch": c.get("branch", c["id"]), "name": de.get("classes." + c["id"], c["id"])} for c in classes]
                   + [{"id": c["id"], "branch": c.get("branch", c["id"]), "name": c["name"] + " (geplant)"} for c in planned_classes],
    }


DESIGN = "design a NEW original character: "
DESIGN_END = " A clearly different person from the attached one, but obviously from the same game.\n"
ONE_IMAGE = "Using the attached character ONLY"
FIRST_IMAGE = "Using the character in the FIRST attached image ONLY"  # when a second image may be attached
HEADS = "About 3 heads tall"
STYLE_START = HEADS + ", classic 16-bit pixel art"
SAME_BODY = [", pixel size, head-to-body proportions and body height,", ", same height as the attached character."]  # step 1


def insert_before(text: str, anchor: str, extra: str) -> str:
    if text.count(anchor) != 1:
        sys.exit("prompt text needs exactly one '" + anchor + "': " + text[:120])
    return text.replace(anchor, extra + anchor)


def expand_races(lib: dict) -> None:
    """Adds one figure per race and class to lib["characters"]; leaves id and name of the races for the page."""
    races = lib.pop("races", {})
    humans = {c["id"]: c for c in lib["characters"]}
    templates = races.get("templates", [])
    known = {t["id"] for t in templates}
    templates = templates + [c for c in lib["characters"] if c["id"] not in known and c.get("steps") and DESIGN in c["steps"][0]["text"]]
    for race in races.get("list", []):
        for t in templates:
            c = copy.deepcopy(t)
            c["id"] = race["id"] + "_" + t["id"]
            c["race"] = race["id"]
            c["code"] = race["code"] + "-" + t["code"]
            c["name"] = race["name"] + ", " + t["name"]
            name = "ai_" + race["id"] + "_" + t["id"]
            c["check"] = {"layers": [name]}
            c["sources"] = ["assets/sprites/custom/source/" + name + "_" + s + ".jpg" for s in ("reference", "walk", "combat_front", "combat_back")]
            c["note"] = "Rasse in Planung, noch nicht im Spiel. Die weibliche Figur folgt, wenn die männliche fertig ist."
            trial = race.get("stage") == "design"
            if trial:
                c["steps"] = c["steps"][:1]
                c["note"] = "Rasse zum Testen. Gefällt sie dir, schick den Entwurf, dann kommen Laufen, Kampf und die weibliche Figur dazu."
            for i, s in enumerate(c["steps"]):
                for ref in s["refs"]:
                    if "from" in ref:
                        ref["from"] = race["id"] + "_" + ref["from"]
                        ref.pop("file", None)
                if i == 0:
                    s["text"] = s["text"].replace(DESIGN_END, DESIGN_END + race["design"] + "\n"
                        + "If a second image is attached, it shows the human version of this class: take over its outfit and outfit colors, but give this character a different face.\n")
                    human = {"name": "Mensch dieser Klasse", "en": "the human version of this class (outfit only)", "optional": True}
                    path = next((p for p in reference_files(humans[t["id"]]) if os.path.exists(os.path.join(ROOT, p))), "")
                    if path:
                        human["file"] = path
                    if path != s["refs"][0]["file"]:
                        s["refs"].append(human)
                        s["text"] = s["text"].replace(ONE_IMAGE, FIRST_IMAGE)
                else:
                    s["text"] = insert_before(s["text"], STYLE_START, race["frames"] + "\n")
                if "body" in race:
                    s["text"] = other_body(s["text"], race["body"], i == 0)
            lib["characters"].append(c)
    lib["races"] = [{"id": "", "name": "Mensch"}] + [{"id": r["id"], "name": r["name"]} for r in races.get("list", [])]


def other_body(text: str, body: dict, design: bool) -> str:
    """Small or tall races: replaces the size and proportions of the human figures."""
    changes = [(HEADS, body["heads"])]
    if design:
        changes += [(SAME_BODY[0], " and pixel size (NOT for body size and proportions),"), (SAME_BODY[1], ", " + body["height"] + ".")]
    for old, new in changes:
        if text.count(old) != 1:
            sys.exit("prompt text needs exactly one '" + old + "': " + text[:120])
        text = text.replace(old, new)
    return text


def reference_files(human: dict) -> list:
    """Images that show the finished human figure standing, best first: "figure_ref", else its first source."""
    return ([human["figure_ref"]] if "figure_ref" in human else []) + human.get("sources", [])[:1]


def add_alternatives(lib: dict) -> None:
    """A step 1 that designs a new figure gets a stand-alone sibling: same rules, new look. It is the last
    entry in "steps" (the indexes in "from" stay valid) and shown right after step 1 ("place")."""
    for c in lib["characters"]:
        steps = c.get("steps", [])
        if not steps or DESIGN not in steps[0]["text"]:
            continue
        first = steps[0]
        head, rest = first["text"].split(DESIGN)
        look, rules = rest.split(DESIGN_END)
        human_note = "If a second image is attached, it shows the human version"
        rules = "\n".join(l for l in rules.split("\n") if not l.startswith(human_note))
        steps.append({
            "title": "Anderes Design", "number": "1B", "place": 0.5, "wish": True,
            "attach": "Arons Referenz + dein bisheriger Entwurf",
            "text": head.replace(ONE_IMAGE, FIRST_IMAGE) + "design an ALTERNATIVE new original character for the class described here.\n"
                + "First idea, only to understand the class: " + look + "\n"
                + "KEEP: the class, its mood" + (", the race" if c.get("race") else "") + " and all rules below.\n"
                + "CHANGE clearly: face, hairstyle, cut and layers of the clothing, main colors and accessories. "
                + "If a second image is attached, it shows my earlier design: do NOT copy it, the new one must look different at first glance.\n"
                + "My wishes for the new design (they win over the first idea): {wish}\n"
                + DESIGN_END.strip() + "\n" + rules,
            "refs": [first["refs"][0], {"name": "bisheriger Entwurf", "en": "my earlier design (make the new one different)", "from": c["id"] + "/0", "optional": True}],
            "after": "Eigenständig, also am besten in einem neuen Chat." + (" Gefällt dir das Ergebnis, nimm es ab Schritt 2 als Referenz aus Schritt 1." if len(steps) > 1 else ""),
        })


def add_codes(lib: dict) -> None:
    """Short ids to talk about prompts: entry "code" (layout: area code + "-" + entry code), each step
    "<code>.<n>" counted from 1. Single objects of a sheet are "<code>.<n>" read row by row (layout)."""
    seen = set()
    entries = lib["characters"] + lib["items"] + lib["layout_items"] + [lib["design"]]
    for e in entries:
        code = e.get("code", "")
        if not code or code in seen:
            sys.exit("prompt code missing or used twice: " + str(code) + " (" + str(e.get("id", e.get("title"))) + ")")
        seen.add(code)
        steps = e.get("steps", [])
        for i, s in enumerate(steps):
            s["title"] = re.sub(r"^\d+\.\s*", "", s["title"])
            s["code"] = code + "." + (s.pop("number", "") or str(i + 1)) if len(steps) > 1 else code
    lib["design"]["title"] = re.sub(r"^\d+\.\s*", "", lib["design"]["title"])


def expand_layout(layout: dict, de: dict) -> list:
    """One concrete entry per layout prompt and area: {desc}, {ground} ... filled in from the area,
    the area's tile sheet as style reference, state from the area's files (check.files / sources)."""
    out = []
    for e in layout.get("entries", []):
        for area_id, area in layout.get("areas", {}).items():
            name = de.get("areas." + area_id, area_id)
            files = e.get("check", {}).get("files", {}).get(area_id, [])
            sources = e.get("sources", {}).get(area_id, [])
            exists = lambda paths: bool(paths) and all(os.path.exists(os.path.join(ROOT, f)) for f in paths)
            state = "built" if exists(files) else ("received" if exists(sources) else "open")
            text = e["text"]
            for key, value in area.items():
                if key == "code":
                    continue
                text = text.replace("{" + key + "}", value)
            out.append({"id": area_id + "_" + e["id"], "code": area.get("code", area_id) + "-" + e.get("code", e["id"]), "kind": e["kind"], "area": area_id, "area_name": name,
                        "title": e["title"], "state": state, "sources": sources,
                        "steps": [{"title": "Sheet", "attach": "Tile-Sheet " + name, "text": text,
                                   "refs": [{"name": "Tile-Sheet " + name, "en": "the tile sheet of this area (style, palette and scale reference)",
                                             "file": area["ref"]}]}]})
    return out


def write_page(out: str, config) -> None:
    page = open(os.path.join(ROOT, "tools", "prompt_tool_template.html"), encoding="utf-8").read()
    if config is not None:
        page = page.replace("/*CONFIG*/null", json.dumps(config, ensure_ascii=False).replace("<", "\\u003c"))
    open(out, "w", encoding="utf-8").write(page)
    print("wrote", out, "(%d KB)" % (len(page) // 1024))


def copy_refs(config: dict, folder: str) -> dict:
    """Copies the reference images of all steps to folder; returns {repository path: file name}."""
    os.makedirs(folder, exist_ok=True)
    lib = config["lib"]
    entries = lib["characters"] + lib["items"] + lib.get("layout_items", [])
    refs = {}
    for step in [s for e in entries for s in e.get("steps", [])] + [lib["design"]]:
        for ref in step.get("refs", []):
            path = ref.get("file")
            if not path:
                continue
            if os.path.exists(os.path.join(ROOT, path)):
                refs[path] = os.path.basename(path)
            elif "from" in ref:
                del ref["file"]  # not in the repository yet, only the result of the earlier step exists
            else:
                sys.exit("missing reference image: " + path)
    if len(set(refs.values())) != len(refs):
        sys.exit("two reference images share a file name")
    for path, name in refs.items():
        shutil.copy(os.path.join(ROOT, path), os.path.join(folder, name))
    print("copied", len(refs), "reference images to", folder)
    return refs


def write_copy_page(out: str, config: dict) -> None:
    config["refs"] = copy_refs(config, os.path.join(out, "refs"))
    write_page(os.path.join(out, "index.html"), config)


def write_site(web: str, config: dict) -> None:
    api = os.path.join(web, "api")
    config["refs"] = copy_refs(config, os.path.join(api, "_data", "refs"))
    os.makedirs(os.path.join(web, "prompts"), exist_ok=True)
    shutil.copy(os.path.join(ROOT, "web", "api", "prompt-tool.mjs"), api)
    with open(os.path.join(api, "_data", "config.json"), "w", encoding="utf-8") as f:
        json.dump(config, f, ensure_ascii=False)
    write_page(os.path.join(web, "prompts", "index.html"), None)
    vercel = load("web/vercel.json")
    vercel["functions"] = {"api/prompt-tool.mjs": {"maxDuration": 300, "includeFiles": "api/_data/**"}}
    with open(os.path.join(web, "vercel.json"), "w", encoding="utf-8") as f:
        json.dump(vercel, f, indent=2)


def main() -> None:
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "--site":
        write_site(args[1], build_config())
    elif len(args) == 1 and not args[0].startswith("-"):
        write_copy_page(args[0], build_config())
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()

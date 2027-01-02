#!/usr/bin/env python3
"""Builds the prompt page: all AI image prompts for characters and items, with their state in the game.

Usage: python3 tools/prompt_tool.py --pages <out dir> GitHub Pages copy page, data feed and Claude package.
       python3 tools/prompt_tool.py <out dir>         standalone copy page with local reference images.
       python3 tools/prompt_tool.py --site <web dir>  optional Gemini version for a separate Node.js server.
                                                      Serve prompts/index.html and mount api/prompt-tool.mjs
                                                      at POST /api/prompt-tool. Keep api/_data/ private.

The data for the prompts lives in tools/prompt_library.json, the wording and the order of the sections in
tools/prompt_format.py: every prompt has the same structure. The state of each entry is read from the repository, so the
ticks always match the code:
  eingebaut      characters: every sprite layer in "check.layers" exists in data/sprite_layers
                 (races: and all four source sheets are there);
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
Monsters: "monsters" in tools/prompt_library.json, one entry per kind, inside it the monsters (expand_monsters).
Every monster has its own prompts, codes and uploads for basic form, rare form and sub-boss; only the sheets
with four designs each belong to the kind (page "Designs"). tools/monster_ideas.json holds the ideas of the further sheets with names and animations. Den adds and renames monsters on the page (collection "monsters" of its database).
Skill animations (figures and monsters): tools/skill_anims.json says which animation types the skills of a class or
monster need ("stars" of a monster = the most important ones), "covers" of a class which ones its combat sheets already show. The page writes the rows of the other
ones into {skill_rows}; they can be switched there. The file changes only when Den asks for a sync with the class tree.
"planned" lists classes and item types that have prompts but are not in data/ yet, so they can be picked.
"races": every race gets the figure prompts of all classes, built here from the human ones plus the race
texts (expand_figures). Every step 1 that designs a new figure also gets a stand-alone prompt for an
alternative design (code "<code>.1B"); {wish} in it is filled in on the page.
The page also has a set of properties to click and a free text (tools/prompt_traits.json); they are written
into all steps of the figure where "{traits}" stands.
Proposals for races (tools/race_ideas.json) are not multiplied with the classes here: one figure per class
with {design}, {heads} ... ("idea_figures") is filled in on the page, else the page would double in size.
Every race has a status for the filter: "game" = chosen for the game; with a design by Den's best rating "fav", "proto"
(not rated or to be reworked), "reserve" or "out"; "missing" = no design yet.
A design for a proposal is saved like the others (ai_<race>_<class>_m_reference.jpg, with errors _design.jpg).
Uploads (copy page only): Den uploads finished images at the step of their prompt. The file is an asset of the page, the
row {key: "<entry id>/<step index>", code, title, design, asset, name, w, h, note, status, at} is in its database, collection
"images". Status "new" = to be imported; after the import set "taken", or "redo" with a short German "answer". The page
must declare the capabilities assets, db (images: admin) and downloads.
Delivered images are kept unprocessed in assets/inbox/<package>/ with a list bilder.json. The page finds them by key and
size ("inbox" in the catalog) and shows which uploads are in the repository ("done" once "imported" is set there).
Sound: tools/sound_library.json has the places with music prompts and the effects. Den's choices and the profiles of his pieces
are rows of the collection "sounds" (admin); read them before changing the library. Audio files never go into the page's storage.
Characters: a tile opens the delivered sheets and prompts of that figure with a male / female switch.
When all four male sheets are present, human classes without a custom female entry get one automatically.
The Pages job rebuilds the public catalog from the repository. Only the installed Claude artifact uses its
own uploads and database. Keep the v1 data format compatible with installed copies (see AGENTS.md).
"""
import base64
import gzip
import json
import os
import re
import shutil
import sys
import zipfile
from datetime import datetime, timezone

import prompt_format as fmt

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
    de = {e["id"]: e.get("de", e.get("en", "")) for f in sorted(os.listdir(os.path.join(ROOT, "data/i18n")), key=lambda f: f in ("content.json", "ui.json")) if f.endswith(".json") for e in load("data/i18n/" + f) if "id" in e}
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

    prompts = {c["class"]: c["prompt"] for c in lib["characters"] if "prompt" in c}
    skills = load("tools/skill_anims.json")
    lib["basic_attacks"] = fmt.BASIC_ATTACKS
    lib["skills"] = {"date": skills["date"], "types": [{"id": k, "name": n, **fmt.SKILL_MOVES[k]} for k, n in skills["types"].items()], "anims": skills["anims"],
                     "suggested": skills["suggested"], "coded": skills["coded"], "names": skills["monster_names"], "covers": {k: p.get("covers", []) for k, p in prompts.items()}}
    ideas = load("tools/monster_ideas.json")
    lib["monster_features"] = ideas["features"]
    lib["monsters"] = expand_monsters(lib["monsters"]["list"], de, skills, ideas["kinds"])
    expand_figures(lib)
    lib["traits"] = load("tools/prompt_traits.json")["groups"]
    for c in lib["characters"]:
        built = all(l in layers for l in c.get("check", {}).get("layers", []))
        if c.get("race") and not has_sources(c):
            built = False  # already in the game with stand-in frames, but a sheet is still missing
        c["state"] = "built" if built else ("received" if has_sources(c) else ("design" if c.get("race") and ("design_image" in c or exists(c["sources"][0])) else "open"))
        c["have"] = sum(exists(p) for p in c.get("sources", []))  # delivered sheets, for the overview
    with_art = {}
    for it in items:
        t = it.get("weapon_type") or it.get("item_type")
        art = it.get("art", {})
        if (art.get("icon") or art.get("sprite")) and not art.get("standin"):
            with_art[t] = with_art.get(t, 0) + 1
    used = weapon_pictures()
    for e in lib["items"]:
        e["used_by"] = used.get(e["code"], [])
        e["steps"] = [{"title": "Sheet", "text": fmt.item(e.pop("prompt"), e["refs"]), "attach": e.pop("attach"), "refs": e.pop("refs")}]
        built = has_sources(e) and all(with_art.get(t, 0) > 0 for t in e["types"])  # a second sheet of a kind starts open
        e["state"] = "built" if built else ("received" if has_sources(e) else "open")
    lib["design"]["text"] = fmt.class_ideas(lib["design"].pop("prompt"))
    lib["layout_items"] = expand_layout(lib.get("layout", {}), de)
    add_codes(lib)
    lib["inbox"] = inbox()
    lib["sounds"] = sounds()
    lib["idea_figures"] = [c for c in lib["characters"] if c.get("race") == IDEA["id"]]
    lib["characters"] = [c for c in lib["characters"] if c.get("race") != IDEA["id"]]
    add_idea_fixes(lib, prompts)
    tree = {c["id"]: [p for p in c.get("parents", [])] for c in classes}
    base = {c["id"] for c in classes if c.get("tier", "base") == "base"} | {c["id"] for c in planned_classes}

    def groups(cid):
        """Groups of the overview: the base class at the end of the first line; a class with two parents stands in both."""
        def root(x):
            return x if not tree.get(x) else root(tree[x][0])
        roots = [root(p) for p in tree.get(cid) or [cid]]
        return list(dict.fromkeys(r if r in base else "craft" for r in roots))

    def step(cid):
        return 1 + max(map(step, tree[cid])) if tree.get(cid) else 0

    return {
        "lib": lib,
        "class_groups": [{"id": c["id"], "name": de.get("classes." + c["id"], c.get("name", c["id"]))} for c in classes + planned_classes if c["id"] in base] + [{"id": "craft", "name": "Handwerk"}],
        "cats": [{"id": c["id"], "parent": c.get("parent", ""), "name": de.get("item_categories." + c["id"], c["id"])} for c in cats] + planned_cats,
        "classes": [{"id": c["id"], "branch": c.get("branch", c["id"]), "name": de.get("classes." + c["id"], c["id"]), "groups": groups(c["id"]), "step": step(c["id"])} for c in classes]
                   + [{"id": c["id"], "branch": c.get("branch", c["id"]), "name": c["name"] + " (geplant)", "groups": [c["id"]], "step": 0} for c in planned_classes],
    }


FIGURE_SHEETS = ("reference", "walk", "combat_front", "combat_back")
SHEET_TITLES = ("Laufen", "Kampf von vorn", "Kampf von hinten")
SHEET_NAMES = ("Lauf-Sheet", "Kampf-Sheet von vorn", "Kampf-Sheet von hinten")
RACE_SOURCE = "assets/sprites/custom/source/ai_%s_%s_%s.jpg"  # race, class entry id, sheet
ARON = {"name": "Arons Referenz", "en": "Aron, the warrior (style and size only)", "file": "assets/sprites/custom/source/ai_warrior_aron_bare_reference.jpg"}


def expand_figures(lib: dict) -> None:
    """Writes the steps of all figures: the human ones, then every race with every class. Leaves id and name of
    the races for the page. A delivered design (its reference image is in the repository) is attached automatically."""
    races = lib.pop("races", {})
    men = {c["id"]: c for c in lib["characters"] if c["gender"] == "m"}
    women = {c["class"] for c in lib["characters"] if c["gender"] == "f"}
    for c in lib["characters"]:
        if c["gender"] == "m":
            c["steps"] = male_steps(c, c["prompt"], None, {}, c["sources"])
        else:
            man = men[c["id"][:-1] + "m"]
            c["steps"] = female_steps(c, man, man["prompt"], None, c.pop("female"), "")
    for man in men.values():
        if man["class"] not in women and len(man["sources"]) == len(FIGURE_SHEETS) and all(map(exists, man["sources"])):
            lib["characters"].append(female_figure(man, None, man["prompt"]))
    names = {i: c["prompt"].get("class_name", c["name"]) for i, c in men.items()}
    for race in races.get("list", []) + [IDEA]:
        for man in men.values():
            c = race_figure(race, man, names)
            lib["characters"].append(c)
            if race.get("stage") != "design":
                lib["characters"].append(female_figure(c, race, man["prompt"]))
    for c in lib["characters"]:
        c.pop("prompt", None)
        c.pop("redraw", None)
    lib["races"] = [{"id": "", "name": "Mensch", "status": "game", "pics": [], "about": "Das vertraute Volk der Stadt. Die Klasse allein bestimmt Aussehen und Kleidung."}] + [race_entry(r, names) for r in races.get("list", [])] + idea_entries(men, names)


# Stands for every proposed race; the page fills in the braces (figureOf in prompt_tool_template.html).
IDEA = {"id": "idea", "code": "{code}", "name": "{race}", "stage": "design", "design": "{design}", "body": {"heads": "{heads}", "height": "{height}", "sheet": ""}}


# best rating of a race -> its group on the page
GROUPS = [("fav", ("top", "good")), ("proto", ("", "rework")), ("reserve", ("reserve",)), ("out", ("out",))]


def race_status(race_id: str, names: dict, first: str, chosen: bool = False) -> dict:
    """Delivered designs of a race with Den's rating (tools/design_ratings.json), the one of the start class first,
    and its status for the filter (see the top of this file)."""
    ratings = load("tools/design_ratings.json")
    pics = []
    for entry in sorted(names, key=lambda e: e != first):
        path = next((p for p in (RACE_SOURCE % (race_id, entry, sheet) for sheet in ("reference", "design")) if exists(p)), "")
        if path:
            pics.append({"file": path, "class": entry[:-2], "name": names[entry], **ratings.get(race_id + "_" + entry, {})})
    built = any(l["id"].startswith("ai_" + race_id + "_") for l in load_all("sprite_layers"))
    rated = {p.get("rating", "") for p in pics}
    return {"status": "game" if built or chosen else next((g for g, r in GROUPS if rated & set(r)), "missing"), "pics": pics}


def race_entry(race: dict, names: dict) -> dict:
    return {"id": race["id"], "name": race["name"], "about": race["about"],
            **race_status(race["id"], names, race.get("reference", ""), race.get("chosen", False)), **({"status": "own"} if race["id"] == "custom" else {})}


def idea_entries(men: dict, names: dict) -> list:
    ideas = load("tools/race_ideas.json")
    starts = {c["class"]: names[i] for i, c in men.items()}
    out = []
    for i in ideas["list"]:
        out.append({"id": i["id"], "name": i["name"], "about": i["about"], "info": i["info"], "kind": i["kind"], "start": i["start"], **race_status(i["id"], names, i["start"] + "_m"),
                    "fill": {"code": i["code"], "race": i["name"], "info": i["info"], "design": i["design"], "start": starts[i["start"]], **ideas["bodies"][i["body"]]}})
    return out


def add_idea_fixes(lib: dict, prompts: dict) -> None:
    """Step .1C of a proposed race whose first design is nearly right ("fix" in tools/race_ideas.json),
    or one step per entry of "variants" (.1C, .1D, ...) to try different sizes and details."""
    ideas = {i["id"]: i for i in load("tools/race_ideas.json")["list"] if "fix" in i}
    for r in [r for r in lib["races"] if r["id"] in ideas]:
        fix = ideas[r["id"]]["fix"]
        figure = next(c for c in lib["idea_figures"] if c["class"] == fix["class"])
        image = next(p["file"] for p in r["pics"] if p["class"] == fix["class"])
        third = None
        for other in fix.get("also", []):
            o = next(x for x in lib["races"] if x["id"] == other["race"])
            third = {"name": o["name"] + " (zweiter Entwurf)", "image": o["pics"][0]["file"], "text": other["text"]}
        steps = []
        for n, variant in enumerate(fix.get("variants", [fix])):
            step = correction_step(prompts[fix["class"]], ideas[r["id"]], variant["list"], image, variant["keep"], third)
            step["title"] = variant.get("name", step["title"])
            step["place"] += n / 100
            step["code"] = figure["code"] + ".1" + chr(ord("C") + n)
            step.pop("number")
            steps.append(step)
        r["fix"] = {"class": fix["class"], "steps": steps}


def exists(path: str) -> bool:
    return bool(path) and os.path.exists(os.path.join(ROOT, path))


def with_file(ref: dict, path: str) -> dict:
    return {**ref, "file": path} if exists(path) else ref


def male_steps(c: dict, cls: dict, race: dict | None, delivered: dict, sources: list, second: tuple = ()) -> list:
    """Reference, walk, combat from the front and from behind, and the alternative design (.1B) as last entry, so
    that the indexes in "from" stay valid; "place" shows it right after step 1. "second" = (kind, image) of step 1."""
    if "redraw" in c:
        refs = [dict(r) for r in c["redraw"]["refs"]]
        steps = [{"title": "Referenz ohne Waffe", "attach": refs[0]["name"], "text": fmt.redraw(cls), "refs": refs, "traits": "design"}]
    else:
        refs = [dict(ARON)] + ([second[1]] if second else [])
        steps = [{"title": "Referenz", "attach": "Arons Referenz", "text": fmt.design(cls, race, second[0] if second else ""), "refs": refs, "traits": "design"}]
    if (race or {}).get("stage") != "design":
        details = delivered.get("frames", "")
        reference = with_file({"name": "Referenz aus Schritt 1", "en": "the character reference", "from": c["id"] + "/0"}, sources[0])
        walk = with_file({"name": "Lauf-Sheet aus Schritt 2", "en": "the walk sheet (its back rows show the correct back view)", "from": c["id"] + "/1"}, sources[1])
        for title, text, more in zip(SHEET_TITLES, fmt.SHEET_TEXTS, ([], [], [walk])):
            steps.append({"title": title, "attach": "Referenz + Lauf-Sheet (das Kampf-Sheet von vorn NICHT anhängen)" if more else "Referenz aus Schritt 1",
                          "text": text(cls, race, details), "refs": [dict(reference)] + more, "traits": "keep"})
    if "redraw" not in c:
        earlier = {"name": "bisheriger Entwurf", "en": "my earlier design (make the new one different)", "from": c["id"] + "/0", "optional": True}
        steps.append({"title": "Anderes Design", "number": "1B", "place": 0.5, "wish": True, "attach": "Arons Referenz + dein bisheriger Entwurf", "traits": "design",
                      "text": fmt.alternative(cls, race), "refs": [dict(ARON), with_file(earlier, c.get("design_image", "") or (sources[0] if race else ""))],
                      "after": "Eigenständig, also am besten in einem neuen Chat." + (" Gefällt dir das Ergebnis, nimm es ab Schritt 2 als Referenz aus Schritt 1." if len(steps) > 1 else "")})
    if (race or {}).get("stage") != "design":
        steps.append({"title": "Skills", "number": "5", "skills": True, "attach": "Referenz + Lauf-Sheet", "traits": "keep", "text": fmt.skill_sheet(cls, race, details), "refs": [dict(reference), dict(walk)]})
    return steps


def race_figure(race: dict, man: dict, names: dict) -> dict:
    c = {"id": race["id"] + "_" + man["id"], "race": race["id"], "class": man["class"], "gender": "m", "code": race["code"] + "-" + man["code"], "name": race["name"] + ", " + names[man["id"]]}
    c["check"] = {"layers": ["ai_" + c["id"]]}
    c["sources"] = [RACE_SOURCE % (race["id"], man["id"], s) for s in FIGURE_SHEETS]
    delivered = race.get("designs", {}).get(man["id"], {})
    design_image = c["sources"][0].replace("_reference.jpg", "_design.jpg")
    first = race.get("reference", man["id"])
    if race.get("stage") == "design":
        c["note"] = "Rasse als Idee gemerkt. Wählst du sie später aus, kommen Laufen, Kampf und die weibliche Figur dazu."
        if race is IDEA:
            c["note"] = "{info}. Für den ersten Entwurf passt die Klasse {start} gut. Gefällt dir das Bild, schick es mir, dann kommen Laufen, Kampf und die weibliche Figur dazu."
    elif delivered.get("fix") and not exists(c["sources"][0]):
        c["note"] = "Dein Entwurf liegt vor, hat aber Fehler. Mach mit dem Schritt „Korrektur“ weiter und nimm das Ergebnis als Referenz." if not delivered.get("rework") else "Mach mit dem Schritt „Überarbeitung“ weiter, dein Entwurf hängt dort schon an."
    elif all(exists(p) for p in c["sources"]):
        c["note"] = "Alle vier Bilder liegen vor. Weiter geht es mit der weiblichen Figur."
    elif exists(c["sources"][1]):
        missing = [str(n) for n, p in enumerate(c["sources"], 1) if not exists(p)]
        c["note"] = "Die fertigen Bilder hängen schon an. Es fehlt noch: Schritt " + ", ".join(missing) + "."
    elif exists(c["sources"][0]):
        c["note"] = "Dein Entwurf liegt vor und hängt schon an. Weiter geht es mit Schritt 2."
    else:
        c["note"] = "Noch nicht im Spiel. Beginne mit Schritt 1, die weibliche Figur folgt danach."
        if first != man["id"] and not exists(RACE_SOURCE % (race["id"], first, "reference")):
            c["note"] += " Am besten zeichnest du zuerst die Klasse " + names[first] + ", dann dient sie hier als Vorbild für die Rasse."
    if delivered.get("note"):
        c["note"] += " " + delivered["note"]
    if exists(design_image):
        c["design_image"] = design_image
    second = ()
    if first != man["id"]:
        ref = {"name": race["name"] + " als Vorbild", "en": "another person of the same people (race features only)", "optional": True}
        second = ("people", with_file(ref, RACE_SOURCE % (race["id"], first, "reference")))
    else:
        path = next((p for p in [man.get("figure_ref", "")] + man["sources"][:1] if exists(p)), "")
        if path != ARON["file"]:
            second = ("human", with_file({"name": "Mensch dieser Klasse", "en": "the human version of this class (outfit only)", "optional": True}, path))
    c["steps"] = male_steps(c, man["prompt"], race, delivered, c["sources"], second)
    c["frames"] = delivered.get("frames", "")
    if delivered.get("fix") and exists(design_image) and not exists(c["sources"][0]):
        for ref in [r for s in c["steps"] if not s.get("wish") for r in s["refs"] if r.get("from") == c["id"] + "/0" and "file" not in r]:
            ref["name"] = "überarbeiteter Entwurf (Schritt Überarbeitung)" if delivered.get("rework") else "korrigierter Entwurf (Schritt Korrektur)"
        c["steps"].append(correction_step(man["prompt"], race, delivered["fix"], design_image, delivered.get("rework", ""), next(iter(delivered.get("also", [])), None)))
    return c


def correction_step(cls: dict, race: dict, fixes: list, image: str, keep: str, third: dict | None) -> dict:
    """Repairs a delivered design instead of designing it again; with "keep" everything except that is designed anew.
    "third" = a second design to merge (name, image, text: which parts are taken over). Shown after step 1."""
    step = {
        "title": "Überarbeitung" if keep else "Korrektur", "number": "1C", "place": 0.3, "attach": "Dein Entwurf + Arons Referenz",
        "text": fmt.correction(cls, race, fixes, keep, re.sub(r"^The THIRD attached image shows", "it shows", third["text"]) if third else ""),
        "refs": [{"name": "Dein Entwurf", "en": "the design to correct", "file": image}, dict(ARON)],
        "after": "Nimm das Ergebnis ab Schritt 2 als Referenz aus Schritt 1 und schick es mir, dann hängt es hier von allein an.",
    }
    if third:
        step["refs"].append({"name": third["name"], "en": "the second design to merge", "file": third["image"]})
    if keep:
        step["traits"] = "design"
    return step


def female_figure(male: dict, race: dict | None, cls: dict) -> dict:
    f = {k: male[k] for k in ("race", "branch", "class") if k in male}
    f.update({"gender": "f", "id": male["id"][:-1] + "f", "code": male["code"][:-1] + "W", "name": male["name"] + " (weiblich)"})
    f["check"] = {"layers": ["ai_" + f["id"]]}
    f["sources"] = [f"assets/sprites/custom/source/ai_{f['id']}_{sheet}.jpg" for sheet in FIGURE_SHEETS]
    f["note"] = "Zeichnet die fertigen männlichen Bilder Pose für Pose nach. Schritt 1 braucht nur den männlichen Entwurf, die Schritte 2 bis 4 das jeweilige männliche Sheet."
    f["steps"] = female_steps(f, male, cls, race, (race or {}).get("female", fmt.FEMALE_LOOK), male.get("frames", ""))
    return f


def female_steps(f: dict, male: dict, cls: dict, race: dict | None, look: str, details: str) -> list:
    """The female figure copies the finished male sheets pose by pose, so that she shares his grip points."""
    def male_ref(step, name, en):
        return with_file({"name": name, "en": en, "from": male["id"] + "/" + str(step)}, male["sources"][step])

    own = with_file({"name": "weibliche Referenz aus Schritt 1", "en": "the female reference (her look)", "from": f["id"] + "/0"}, "" if "_pair_" in f["sources"][0] else f["sources"][0])
    corrected = any(s.get("number") == "1C" for s in male["steps"])
    steps = [{"title": "Referenz", "attach": "Männlicher Entwurf", "text": fmt.female_design(cls, race, look, details), "traits": "design",
              "refs": [male_ref(0, "Männlicher Entwurf (" + male["code"] + (".1C)" if corrected else ".1)"), "the male character")]}]
    for i, (title, name) in enumerate(zip(SHEET_TITLES, SHEET_NAMES), 1):
        steps.append({"title": title, "attach": "Männliches Sheet + weibliche Referenz", "text": fmt.female_sheet(cls, race, look, details), "traits": "keep",
                      "refs": [male_ref(i, "Männliches " + name + " (" + male["code"] + "." + str(i + 1) + ")", "the male sheet (exact pose template)"), dict(own)]})
    n, theirs = next((n, s) for n, s in enumerate(male["steps"]) if s.get("skills"))
    steps.append({"title": "Skills", "skills": True, "attach": "Männliches Skill-Sheet + weibliche Referenz", "text": fmt.female_sheet(cls, race, look, details), "traits": "keep",
                  "refs": [{"name": "Männliches Skill-Sheet (" + male["code"] + "." + theirs["number"] + ")", "en": "the male sheet (exact pose template)", "from": male["id"] + "/" + str(n)}, dict(own)]})
    return steps


def expand_monsters(kinds: list, de: dict, skills: dict, ideas: dict) -> list:
    """Kinds with their monsters. Every monster has its own three forms, so nothing is shared but the design sheets of
    the kind ("sheet", design_tab). "alt" of a reference step = prompt for another design in place of that picture. "game" = finished sheet of a monster in the game: it is attached wherever "base" says
    so, until Den draws the monster anew ("new" steps). "blank" = pattern for monsters that Den adds on the page."""
    in_game = {g["id"] for g in load_all("monsters") if "boss" not in g}  # zone bosses have their own entry
    return [zone_boss(m, skills) if m.get("zone_boss") else monster_kind(m, in_game, de, skills, ideas[m["id"]]) for m in kinds]


SHEETS = "assets/sprites/monsters/source/ai_%s.jpg"


def design_tab(m: dict, code: str, example: dict) -> dict:
    """Tab "Designs" of a kind or zone boss: the first sheet with four ideas, "more" = pattern for every further sheet
    (upload keys <id>_designs/1, /2 ...), "single" = pattern that draws design {n} of a sheet as the reference picture."""
    sheet = {"name": "Bogen 1 (" + code + ")", "en": "a design sheet of this monster", "from": m["id"] + "_designs/0"}
    return {"id": m["id"] + "_designs", "code": code, "name": "Designs", "steps": [
                {"title": "Bogen 1: 4 Designs", "text": fmt.monster_designs(m), "traits": "wish",
                 "refs": [example] + ([{k: v for k, v in m["twin"].items() if k != "text"}] if "twin" in m else [])}],
            "more": {"title": "Weitere 4 Designs", "text": fmt.monster_designs(m, True), "refs": [example, sheet], "traits": "wish"},
            "single": {"title": "Referenz", "text": fmt.monster_reference(m, "{n}"), "refs": [sheet], "traits": "wish"}}


def stars(m: dict, one: dict, skills: dict) -> list:
    """The up to three animation types a monster needs most: [type, "own" (one of its skills) or "fits" (its nature)]."""
    covered = one.get("covers", m.get("covers", ["strike"]))
    own = sorted(skills["anims"].get(one["id"], []), key=lambda t: t in skills["coded"])
    out = [[t, "own"] for t in own if t not in covered]
    out += [[t, "fits"] for t in one.get("fits", m["fits"]) if t not in covered and t not in own]
    return out[:3]


def zone_boss(m: dict, skills: dict) -> dict:
    base, code = m["id"] + "_base", m["code"]
    own = {"name": "Referenz (" + code + ".1)", "en": "the boss", "from": base + "/0"}
    like = {"name": "Stil-Vorlage aus dem Spiel", "en": "a finished monster (style only)", "file": SHEETS % m["like"]}
    return {"id": m["id"], "name": m["name"], "zone_boss": True, "sheet": design_tab(m, code + "-D", like), "monsters": [{"id": m["id"], "name": m["name"], "covers": m.get("covers", ["strike"]), "stars": stars(m, m, skills), "forms": [
        {"id": base, "form": "base", "code": code, "name": "Zonenboss", "steps": [
            {"title": "Referenz", "text": fmt.monster_boss(m), "refs": [like], "traits": "wish", "alt": {"text": fmt.monster_alternative(m), "refs": [own]}},
            {"title": "Grundbewegungen", "text": fmt.monster_sheet(m), "refs": [own]},
            {"title": "Skills", "skills": True, "text": fmt.monster_skills(m), "refs": [own]}]}]}]}


def open_kind(m: dict, ideas: dict) -> dict:
    """The kind without a fixed body: for further design sheets and the monsters made from them. {attack} is filled in on
    the page from the type of the basic attack."""
    return {**m, "look": ideas["family"] or m["look"], "size": m["size"] if m.get("open") and "size" in m else "between half as tall and as tall as a human figure, as fits its body", "walk": "a walk cycle that fits its body (it runs, crawls, hops, rolls or floats)", "attack": "{attack}",
            "down": "goes down in the way that fits its body",
            "boss": "a clearly bigger build with the same body plan, scars and trophies of old fights, and its most striking feature enlarged"}


def monster_kind(m: dict, in_game: set, de: dict, skills: dict, ideas: dict) -> dict:
    game = [x["id"] for x in m["monsters"] if x["id"] in in_game]
    m = {**m, "in_game": bool(game)}
    if m.get("open"):  # four different bodies from the first sheet on: every monster has its own type of attack ("basic")
        m = open_kind(m, ideas)
    example = {"name": "Stil-Vorlage aus dem Spiel", "en": "a finished monster (style only)", "file": SHEETS % (game or ["slime"])[0]}
    free = open_kind(m, ideas)
    out = {"id": m["id"], "name": m["name"], "sheet": design_tab(m, m["code"], example), "monsters": [],
           "ideas": ideas["ideas"], "free_sheets": ideas.get("free_sheets", 0), "nouns": ideas["nouns"]}
    other = design_tab(free, m["code"], example)
    out["sheet"]["more"], out["sheet"]["single_more"] = other["more"], other["single"]
    for n, one in enumerate(m["monsters"], 1):
        name = one.get("name") or skills["monster_names"].get(one["id"]) or de["monsters." + one["id"]]
        own = {**m, "attack": fmt.BASIC_ATTACKS[one["basic"]]} if "basic" in one else m
        one = {"covers": [one["basic"]], **one} if "basic" in one else one
        out["monsters"].append(monster(own, one, name, m["code"] + str(n), one["id"] in in_game, example, skills))
    # {name} and the 0 in id and code are filled in on the page
    out["blank"] = monster(free, {"id": m["id"] + "_own0"}, "{name}", m["code"] + "0", False, example, skills)
    return out


def monster(m: dict, one: dict, name: str, code: str, finished: bool, example: dict, skills: dict) -> dict:
    base = one["id"] + "_base"
    reference = {"name": "Referenz (" + code + ".1)", "en": "the monster", "from": base + "/0", "base": True}
    sheets = [{"name": "Grund-Sheet (" + code + ".2)", "en": "the sheet of the basic form", "from": base + "/1", "base": True},
              {"name": "Skill-Sheet (" + code + ".3)", "en": "the skill sheet of the basic form", "from": base + "/2"}]
    if finished:
        look = {"text": fmt.monster_refresh(m, m["vary"][one["design"] - 1] if "design" in one else ""), "refs": [{"name": name + " (im Spiel)", "en": "the monster as it is now", "file": SHEETS % one["id"]}]}
    elif "design" in one:
        look = {"text": fmt.monster_reference(m, one["design"]), "refs": [{"name": "Bogen 1 (" + m["code"] + ")", "en": "the four designs", "from": m["id"] + "_designs/0"}]}
    else:
        look = {"text": fmt.monster_single(m), "refs": [example]}
    forms = [{"id": base, "form": "base", "code": code, "name": "Normal", "steps": [
        {"title": "Referenz", **look, "traits": "wish", "new": True, "alt": {"text": fmt.monster_alternative(m), "refs": [reference]}},
        {"title": "Grundbewegungen", "text": fmt.monster_sheet(m), "refs": [{k: v for k, v in reference.items() if k != "base"}], "new": True},
        {"title": "Skills", "skills": True, "text": fmt.monster_skills(m), "refs": [reference]}]}]
    for form, title, letter in (("rare", "Selten", "S"), ("boss", "Sub-Boss", "B")):
        own = {"name": title + " (" + code + "-" + letter + ".1)", "en": "the " + form + " form", "from": one["id"] + "_" + form + "/0"}
        forms.append({"id": one["id"] + "_" + form, "form": form, "code": code + "-" + letter, "name": title, "steps": [
            {"title": "Referenz", "text": fmt.monster_form(m, form), "refs": [reference], "traits": "wish", "alt": {"text": fmt.monster_form_alternative(m, form), "refs": [reference, own]}},
            {"title": "Grundbewegungen", "text": fmt.monster_redraw(m, form), "refs": [sheets[0], own]},
            {"title": "Skills", "skills": True, "text": fmt.monster_redraw(m, form), "refs": [sheets[1], own]}]})
    return {"id": one["id"], "name": name, "covers": one.get("covers", m.get("covers", ["strike"])), "stars": stars(m, one, skills), "forms": forms,
            **({"game": SHEETS % one["id"]} if finished else {})}


def monster_forms(lib: dict) -> list:
    return [f for k in lib["monsters"] for f in ([k["sheet"]] if "sheet" in k else []) + [f for x in k["monsters"] + ([k["blank"]] if "blank" in k else []) for f in x["forms"]]]


def weapon_pictures() -> dict:
    """{sheet code: ["1 Altes Schwert", "3 Stahlschwert (gold)" ...]} from tools/weapon_pictures.json."""
    with open(os.path.join(ROOT, "tools/weapon_pictures.json"), encoding="utf-8") as f:
        data = json.load(f)
    out, seen = {}, set()
    for w in data["items"]:
        code, cell = w["pic"].split(".")
        text = cell + " " + w["name"] + (" (" + w["tint"] + ")" if "tint" in w else "")
        if (code, text) not in seen:
            seen.add((code, text))
            out.setdefault(code, []).append((int(cell), text))
    return {code: [t for _, t in sorted(rows)] for code, rows in out.items()}


def add_codes(lib: dict) -> None:
    """Short ids to talk about prompts: entry "code" (layout: area code + "-" + entry code), each step
    "<code>.<n>" counted from 1. Single objects of a sheet are "<code>.<n>" read row by row (layout)."""
    seen = set()
    entries = lib["characters"] + lib["items"] + lib["layout_items"] + monster_forms(lib) + [lib["design"]]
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
            if area_id not in e.get("only", [area_id]) or e["id"] not in area.get("entries", [e["id"]]):
                continue
            name = area.get("name") or de.get("areas." + area_id, area_id)
            files = e.get("check", {}).get("files", {}).get(area_id, [])
            sources = e.get("sources", {}).get(area_id, [])
            all_exist = lambda paths: bool(paths) and all(exists(f) for f in paths)
            state = "built" if all_exist(files) else ("received" if all_exist(sources) else "open")
            first = area.get("entries", [e["id"]])[0] == e["id"]
            image = "like" if "like" in e else "area" if area["ref"] else "style" if first else "ground"
            like = next((o for o in layout["entries"] if o["id"] == e.get("like", "ground_blocks")), {})
            made = {"from": area_id + "_" + like.get("id", ""), "file": (like.get("sources", {}).get(area_id) or [""])[0]}
            ref = {"area": {"name": "Tile-Sheet " + name, "en": "the tile sheet of this area (style, palette and scale reference)", "file": area["ref"]},
                   "style": {"name": "Stil-Vorlage aus dem Spiel", "en": "a tile sheet of another area (shape and scale only)", "file": area.get("style")},
                   "ground": {"name": "Bodenblöcke (" + area["code"] + "-BB)", "en": "the ground blocks of this area", "from": made["from"] + "/0"},
                   "like": {"name": "%s (%s-%s)" % (like.get("title"), area["code"], like.get("code")), "en": "a finished sheet of this area", "from": made["from"] + "/0"}}[image]
            if image in ("ground", "like"):
                ref = with_file(ref, made["file"])
            text = "" if e["kind"] == "allies" else fmt.map_sheet({**e["prompt"], "items": area.get("items", {}).get(e["id"], e["prompt"]["items"])}, image, "guide" in e)
            refs = [ref] + ([{"name": "Größenvorlage mit Figur", "en": "size guide with a character", "file": e["guide"]}] if "guide" in e else [])
            if e["kind"] == "people":
                refs = [{"name": "Personen bisher", "en": "the people as they look so far", "file": e["guide"]}]
                text = fmt.people_sheet(e["prompt"])
            if e["kind"] == "allies":  # the reference of the family, for the references and things an enemy of the game
                if "like" not in e:
                    refs = [{"name": "Stil-Vorlage aus dem Spiel", "en": "a finished monster (style only)", "file": area["style"]}]
                text = fmt.ally_sheet(e["prompt"])
            for key, value in area.items():
                if not isinstance(value, str) or key in ("code", "name", "plan", "ref", "style"):
                    continue
                text = text.replace("{" + key + "}", value)
            out.append({"id": area_id + "_" + e["id"], "code": area.get("code", area_id) + "-" + e.get("code", e["id"]), "kind": e["kind"], "area": area_id, "area_name": name, "area_plan": area.get("plan", ""),
                        "title": e["title"], "state": state, "sources": sources,
                        "steps": [{"title": "Sheet", "attach": " + ".join(r["name"] for r in refs), "text": text,
                                   "refs": refs}]})
    return out


def share_lines(config: dict) -> dict:
    """Prompt texts as numbers of their lines, every line once in "lines": gzip alone does not find repetitions that
    lie far apart. The page puts a text together when it is needed."""
    lines, numbers = [], {}

    def pack(x):
        if isinstance(x, list):
            return [pack(v) for v in x]
        if not isinstance(x, dict):
            return x
        out = {k: pack(v) for k, v in x.items()}
        if isinstance(x.get("text"), str) and "refs" in x:
            for line in x["text"].split("\n"):
                if line not in numbers:
                    numbers[line] = len(lines)
                    lines.append(line)
            out["text"] = " ".join(str(numbers[line]) for line in x["text"].split("\n"))
        return out

    return {**pack(config), "lines": lines}


def write_page(out: str, packed: str | None, published: str | None = None) -> None:
    page = open(os.path.join(ROOT, "tools", "prompt_tool_template.html"), encoding="utf-8").read()
    page = page.replace("/*CONFIG*/null", json.dumps(packed)).replace("/*PUBLISHED*/null", json.dumps(published))
    open(out, "w", encoding="utf-8").write(page)
    print("wrote", out, "(%d KB)" % (len(page) // 1024))


def copy_refs(config: dict, folder: str) -> dict:
    """Copies prompt inputs and delivered character sheets. Returns {repository path: file name}."""
    os.makedirs(folder, exist_ok=True)
    lib = config["lib"]
    entries = lib["characters"] + lib["idea_figures"] + lib["items"] + lib.get("layout_items", []) + monster_forms(lib)
    # A finished sheet belongs on the figure card even when no later prompt needs it as input.
    refs = {p: os.path.basename(p) for c in lib["characters"] if c["have"] for p in c["sources"] if exists(p)}
    for step in [s for e in entries for s in e.get("steps", [])] + [s for r in lib["races"] if "fix" in r for s in r["fix"]["steps"]] + [lib["design"]]:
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
    for path in [p["file"] for r in lib["races"] for p in r["pics"]] + [x["game"] for m in lib["monsters"] for x in m["monsters"] if "game" in x]:
        refs[path] = os.path.basename(path)
    if len(set(refs.values())) != len(refs):
        sys.exit("two reference images share a file name")
    for path, name in refs.items():
        shutil.copy(os.path.join(ROOT, path), os.path.join(folder, name))
    print("copied", len(refs), "reference images to", folder)
    return refs


def write_copy_page(out: str, config: dict, pages: bool = False) -> None:
    config["refs"] = copy_refs(config, os.path.join(out, "refs"))
    # The texts repeat for every race and class. Ship the same compressed catalog on the page and in the feed.
    data = json.dumps(share_lines(config), ensure_ascii=False).encode()
    packed = base64.b64encode(gzip.compress(data, 9, mtime=0)).decode()
    published = datetime.now(timezone.utc).isoformat(timespec="seconds") if pages else None
    write_page(os.path.join(out, "index.html"), packed, published)
    if pages:
        shutil.copytree(os.path.join(ROOT, "assets/sounds"), os.path.join(out, "sounds"), ignore=shutil.ignore_patterns("*.import"), dirs_exist_ok=True)
        with open(os.path.join(out, "catalog-v1.json"), "w", encoding="utf-8") as f:
            json.dump({"published": published, "data": packed}, f)
        # Only the page and its referenced images belong in the installable/offline copy.
        with zipfile.ZipFile(os.path.join(out, "bild-prompts.zip"), "w", zipfile.ZIP_DEFLATED) as package:
            package.write(os.path.join(out, "index.html"), "index.html")
            for name in sorted(config["refs"].values()):
                package.write(os.path.join(out, "refs", name), "refs/" + name)


def write_site(web: str, config: dict) -> None:
    api = os.path.join(web, "api")
    config["refs"] = copy_refs(config, os.path.join(api, "_data", "refs"))
    os.makedirs(os.path.join(web, "prompts"), exist_ok=True)
    shutil.copy(os.path.join(ROOT, "web", "api", "prompt-tool.mjs"), api)
    with open(os.path.join(api, "_data", "config.json"), "w", encoding="utf-8") as f:
        json.dump(config, f, ensure_ascii=False)
    write_page(os.path.join(web, "prompts", "index.html"), None)


def sounds() -> dict:
    """Tab "Klang": places with their music and prompts, effects with their files (assets/sounds, tools/sounds.py)."""
    data = load("tools/sound_library.json")
    music = {place: p["file"] for p in data["pieces"] for place in p["places"]}
    return {"places": [{**p, "file": music.get(p["id"], "")} for p in data["places"]],
            "effects": [{**{k: e[k] for k in ("id", "code", "group", "name", "when")}, "search": e.get("search", ""), "files": ["%s_%d.ogg" % (e["id"], n) for n in range(1, len(e["from"]) + 1)],
                         "authors": sorted({data["packs"][f.split("/")[0]]["author"] for f in e["from"]})} for e in data["effects"]]}


def inbox() -> dict:
    """Images waiting in assets/inbox: "<key>|<size>" -> path in the repository and whether the game uses it already."""
    out = {}
    base = os.path.join(ROOT, "assets/inbox")
    for pack in sorted(os.listdir(base)) if os.path.isdir(base) else []:
        listed = os.path.join(base, pack, "bilder.json")
        if os.path.isfile(listed):
            with open(listed, encoding="utf-8") as f:
                for e in json.load(f):
                    out[f"{e['key']}|{e['size']}"] = {"path": e.get("moved") or f"assets/inbox/{pack}/{e['file']}", "done": bool(e.get("imported"))}
    return out


def main() -> None:
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "--site":
        write_site(args[1], build_config())
    elif len(args) == 2 and args[0] == "--pages":
        write_copy_page(args[1], build_config(), pages=True)
    elif len(args) == 1 and not args[0].startswith("-"):
        write_copy_page(args[0], build_config())
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()

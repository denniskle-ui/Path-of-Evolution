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
"planned" lists classes and item types that have prompts but are not in data/ yet, so they can be picked.
"races": every race gets the figure prompts of all classes, built here from the human ones plus the race
texts (expand_races). Every step 1 that designs a new figure also gets a stand-alone prompt for an
alternative design (add_alternatives, code "<code>.1B"); {wish} in it is filled in on the page.
The page also has a set of properties to click and a free text (tools/prompt_traits.json); they are written
into all steps of the figure where "{traits}" stands (add_trait_slots).
Proposals for races (tools/race_ideas.json) are not multiplied with the classes here: one figure per class
with {design}, {heads} ... ("idea_figures") is filled in on the page, else the page would double in size.
Every race has a status for the filter: "game" = built in, "draft" = at least one design is there, "open", "new".
A design for a proposal is saved like the others (ai_<race>_<class>_m_reference.jpg, with errors _design.jpg).
Characters: overview of all classes of one race or all races of one class, each tile shows how many sheets
are there; a tile opens the prompts of that figure with a male / female switch.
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

    strengthen_back_view(lib["characters"] + lib.get("races", {}).get("templates", []))
    expand_races(lib)
    for c in lib["characters"]:
        for s in c.get("steps", [])[:1]:
            if DESIGN in s["text"]:
                s["text"] = s["text"].replace("Show him twice side by side", SAME_PERSON + "Show him twice side by side")
    add_alternatives(lib)
    add_trait_slots(lib)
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
    for e in lib["items"]:
        built = all(with_art.get(t, 0) > 0 for t in e["types"])
        e["state"] = "built" if built else ("received" if has_sources(e) else "open")
    lib["layout_items"] = expand_layout(lib.get("layout", {}), de)
    add_codes(lib)
    lib["idea_figures"] = [c for c in lib["characters"] if c.get("race") == IDEA["id"]]
    lib["characters"] = [c for c in lib["characters"] if c.get("race") != IDEA["id"]]
    add_idea_fixes(lib)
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
HUMAN_NOTE = "If a second image is attached, it shows the human version of this class"
SHEETS = ("reference", "walk", "combat_front", "combat_back")
SAME_BODY = [", pixel size, head-to-body proportions and body height,", ", same height as the attached character."]  # step 1


def insert_before(text: str, anchor: str, extra: str) -> str:
    if text.count(anchor) != 1:
        sys.exit("prompt text needs exactly one '" + anchor + "': " + text[:120])
    return text.replace(anchor, extra + anchor)


RACE_NOTE = "If a second image is attached, it shows another person of the same people"
SAME_PERSON = ("BOTH VIEWS SHOW THE SAME PERSON IN THE SAME POSE: hair, head and clothes have the same shapes and colors from the front and from behind, both arms have the same pose. "
               "Everything worn on one side of the body (bag, pouch, strap, knot, shoulder plate, blossom) stays on that side: if it is on the LEFT side of the image in the front view, it is on the RIGHT side of the image in the back view.\n")
BACK_START = " and the attached FRONT combat sheet as motion template, create the same COMBAT animation sheet seen from BEHIND: "
BACK_VIEW = ("EVERY FRAME IS A TRUE BACK VIEW (as important as the sides rule): redraw the whole body from behind in every pose. We see the back of the head, his back, the back of the clothes and the heels, "
             "exactly the parts visible in cell 1 and in the back-view rows of the walk sheet. NEVER visible: face, eyes, mouth, chest, buttons or the front of an apron, coat or belt.\n"
             "Bag, pouch and strap stay exactly where they are in cell 1, on the same side of the image in EVERY frame.\n"
             "This also counts for flinching, staggering, kneeling and lying: when he lies down, we see his back and the back of his head.\n")
BACK_CHECK = "Before you finish, compare every cell with cell 1 of its row: same back, same clothes seen from behind. Redraw every cell that shows the front of the body.\n"
RACE_SOURCE = "assets/sprites/custom/source/ai_%s_%s_%s.jpg"  # race, class entry id, sheet


def strengthen_back_view(entries: list) -> None:
    """Combat from behind: image models trace an attached front sheet and only hide the face (happened twice
    with the Puschel). So the walk sheet, whose back rows show the right look, replaces it, and the text
    alone describes the movements."""
    for c in entries:
        for s in c.get("steps", []):
            if BACK_START not in s["text"]:
                continue
            s["text"] = s["text"].replace(BACK_START, " and the attached WALK sheet (its two lower rows show him correctly from behind, use ONLY these rows as template for the body), create the COMBAT animation sheet seen from BEHIND: ")
            s["text"] = insert_before(s["text"], "SIDES IN THIS VIEW", BACK_VIEW)
            s["text"] = insert_before(s["text"], "Same size in every cell", BACK_CHECK)
            s["refs"] = [s["refs"][0], {"name": "Lauf-Sheet aus Schritt 2", "en": "the walk sheet (its back rows show the correct back view)", "from": c["id"] + "/1"}]
            s["attach"] = "Referenz + Lauf-Sheet (das Kampf-Sheet von vorn NICHT anhängen)"


def expand_races(lib: dict) -> None:
    """Adds the figures of every race and class to lib["characters"]; leaves id and name of the races for the page.
    A delivered design (its reference image is in the repository) is attached automatically."""
    races = lib.pop("races", {})
    humans = {c["id"]: c for c in lib["characters"]}
    templates = races.get("templates", [])
    known = {t["id"] for t in templates}
    templates = templates + [c for c in lib["characters"] if c["id"] not in known and c.get("steps") and DESIGN in c["steps"][0]["text"]]
    names = {t["id"]: t["name"] for t in templates}
    for race in races.get("list", []) + [IDEA]:
        for t in templates:
            c = race_figure(race, t, humans[t["id"]], names.get(race.get("reference"), ""))
            lib["characters"].append(c)
            figures = [c]
            if race.get("stage") != "design":
                figures.append(female_figure(c, race.get("female", FEMALE_LOOK), race.get("female_frames", [])))
                lib["characters"].append(figures[1])
            if race.get("back_item"):  # the class prompts forbid everything on the back, meant for weapons
                for s in [s for f in figures for s in f["steps"]]:
                    s["text"] = s["text"].replace("nothing in the hands or on the back", "nothing in the hands").replace("Nothing on his back.", "Nothing on his back except " + race["back_item"] + ".")
    lib["races"] = [{"id": "", "name": "Mensch", "status": "game", "pics": [], "about": "Das vertraute Volk der Stadt. Die Klasse allein bestimmt Aussehen und Kleidung."}] + [race_entry(r, names) for r in races.get("list", [])] + idea_entries(templates, names)


# Stands for every proposed race; the page fills in the braces (figureOf in prompt_tool_template.html).
IDEA = {"id": "idea", "code": "{code}", "name": "{race}", "stage": "design", "design": "RACE: {design}", "body": {"heads": "{heads}", "height": "{height}"}}


# The first designs traced the attached human (his body, skin and armor) and only added a hat or a beard.
IDEA_FIRST = ("MOST IMPORTANT: this is a fantasy PEOPLE, not a human with an accessory. Do NOT trace, recolor or reuse the attached human: his body outline, leg shape, face, skin color and armor must not appear again. "
              "He only shows pixel size, outline, shading and the two viewing directions. First build the body of the race from the text below, then dress it.\n")


def race_status(race_id: str, names: dict, first: str, none: str) -> dict:
    """Delivered designs of a race with Den's rating (tools/design_ratings.json), the one of the start class first,
    and its status for the filter: "game" = a figure is built in, "draft" = designs only, else the given one."""
    ratings = load("tools/design_ratings.json")
    pics = []
    for entry in sorted(names, key=lambda e: e != first):
        path = next((p for p in (RACE_SOURCE % (race_id, entry, sheet) for sheet in ("reference", "design")) if exists(p)), "")
        if path:
            pics.append({"file": path, "class": entry[:-2], "name": names[entry], **ratings.get(race_id + "_" + entry, {})})
    built = any(l["id"].startswith("ai_" + race_id + "_") for l in load_all("sprite_layers"))
    return {"status": "game" if built else "draft" if pics else none, "pics": pics}


def race_entry(race: dict, names: dict) -> dict:
    return {"id": race["id"], "name": race["name"], "about": race["about"],
            **race_status(race["id"], names, race.get("reference", ""), "own" if race["id"] == "custom" else "open")}


def idea_entries(templates: list, names: dict) -> list:
    ideas = load("tools/race_ideas.json")
    starts = {t["class"]: t["name"] for t in templates}
    out = []
    for i in ideas["list"]:
        out.append({"id": i["id"], "name": i["name"], "about": i["about"], "info": i["info"], "kind": i["kind"], "start": i["start"], **race_status(i["id"], names, i["start"] + "_m", i["status"]),
                    "fill": {"code": i["code"], "race": i["name"], "info": i["info"], "design": i["design"] + " " + ideas["rules"], "start": starts[i["start"]], **ideas["bodies"][i["body"]]}})
    return out


def add_idea_fixes(lib: dict) -> None:
    """Step .1C of a proposed race whose first design is nearly right ("fix" in tools/race_ideas.json),
    or one step per entry of "variants" (.1C, .1D, ...) to try different sizes and details."""
    fixes = {i["id"]: i["fix"] for i in load("tools/race_ideas.json")["list"] if "fix" in i}
    for r in [r for r in lib["races"] if r["id"] in fixes]:
        fix = fixes[r["id"]]
        figure = next(c for c in lib["idea_figures"] if c["class"] == fix["class"])
        image = next(p["file"] for p in r["pics"] if p["class"] == fix["class"])
        steps = []
        for n, variant in enumerate(fix.get("variants", [fix])):
            step = correction_step(figure, variant["list"], image, variant["keep"])
            step["title"] = variant.get("name", step["title"])
            step["place"] += n / 100
            step["number"] = "1" + chr(ord("C") + n)
            steps.append(step)
        for other in fix.get("also", []):
            o = next(x for x in lib["races"] if x["id"] == other["race"])
            borrow_from(steps[0], o["name"] + " (zweiter Entwurf)", o["pics"][0]["file"], other["text"])
        for step in steps:
            slot_traits(step, "design")
            step["code"] = figure["code"] + "." + step.pop("number")
        r["fix"] = {"class": fix["class"], "steps": steps}


def borrow_from(step: dict, name: str, image: str, text: str) -> None:
    """Attaches a second design as third image; the text says which parts of it are taken over."""
    step["refs"].append({"name": name, "en": "the second design to merge", "file": image})
    step["text"] = insert_before(step["text"], SAME_PERSON, text + "\n")


def exists(path: str) -> bool:
    return bool(path) and os.path.exists(os.path.join(ROOT, path))


def race_figure(race: dict, template: dict, human: dict, start_name: str) -> dict:
    c = copy.deepcopy(template)
    c["id"] = race["id"] + "_" + template["id"]
    c["race"] = race["id"]
    c["code"] = race["code"] + "-" + template["code"]
    c["name"] = race["name"] + ", " + template["name"]
    c["check"] = {"layers": ["ai_" + c["id"]]}
    c["sources"] = [RACE_SOURCE % (race["id"], template["id"], s) for s in SHEETS]
    delivered = race.get("designs", {}).get(template["id"], {})
    own_body = race is IDEA or race.get("own_body")
    if own_body:
        c["steps"][0]["text"] = IDEA_FIRST + c["steps"][0]["text"]
    if race is IDEA:
        for s in c["steps"]:  # shells, wings and backpacks belong to some races
            s["text"] = s["text"].replace("nothing in the hands or on the back", "nothing in the hands, no weapon on the back").replace("Nothing on his back.", "Nothing on his back except what belongs to his race.")
    design_image = c["sources"][0].replace("_reference.jpg", "_design.jpg")
    if race.get("stage") == "design":
        c["steps"] = c["steps"][:1]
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
        first = race.get("reference", template["id"])
        if first != template["id"] and not exists(RACE_SOURCE % (race["id"], first, "reference")):
            c["note"] += " Am besten zeichnest du zuerst die Klasse " + start_name + ", dann dient sie hier als Vorbild für die Rasse."
    if delivered.get("note"):
        c["note"] += " " + delivered["note"]
    if exists(design_image):
        c["design_image"] = design_image
    race_image = RACE_SOURCE % (race["id"], race.get("reference", "-"), "reference")
    for i, s in enumerate(c["steps"]):
        for ref in s["refs"]:
            if "from" in ref:
                ref["from"] = race["id"] + "_" + ref["from"]
                ref.pop("file", None)
                source = c["sources"][int(ref["from"].split("/")[1])]
                if exists(source):
                    ref["file"] = source
        if i == 0:
            if race.get("reference", template["id"]) != template["id"]:
                extra = RACE_NOTE + ": copy its race features, body shape, size and proportions exactly, but NOT its face, clothes, bag or accessories.\n"
                s["refs"].append({"name": race["name"] + " als Vorbild", "en": "another person of the same people (race features only)", "optional": True})
                if exists(race_image):
                    s["refs"][-1]["file"] = race_image
            else:
                extra = HUMAN_NOTE + ": take over its outfit and outfit colors, but give this character a different face.\n"
                path = next((p for p in reference_files(human) if exists(p)), "")
                if own_body:
                    extra = HUMAN_NOTE + ": it only shows the job and the main colors, do NOT copy its body, face or the cut of its clothes.\n"
                if path != s["refs"][0]["file"]:
                    s["refs"].append({"name": "Mensch dieser Klasse", "en": "the human version of this class (outfit only)", "optional": True})
                    if path:
                        s["refs"][-1]["file"] = path
            if len(s["refs"]) > 1:
                s["text"] = s["text"].replace(ONE_IMAGE, FIRST_IMAGE)
            s["text"] = s["text"].replace(DESIGN_END, DESIGN_END + race["design"] + "\n" + extra + "{traits}").replace(DESIGN + "a young ", DESIGN + "an adult ")
        else:
            design = c["frames"] = delivered.get("frames", "")
            s["text"] = insert_before(s["text"], STYLE_START, race["frames"] + "\n" + (design + "\n" if design else ""))
        if "body" in race:
            s["text"] = other_body(s["text"], race["body"], i == 0)
    if delivered.get("fix") and exists(design_image) and not exists(c["sources"][0]):
        for ref in [r for s in c["steps"] for r in s["refs"] if r.get("from") == c["id"] + "/0" and "file" not in r]:
            ref["name"] = "überarbeiteter Entwurf (Schritt Überarbeitung)" if delivered.get("rework") else "korrigierter Entwurf (Schritt Korrektur)"
        c["steps"].append(correction_step(c, delivered["fix"], design_image, delivered.get("rework", "")))
        for other in delivered.get("also", []):
            borrow_from(c["steps"][-1], other["name"], other["image"], other["text"])
    return c


def correction_step(c: dict, fixes: list, image: str, keep: str) -> dict:
    """Repairs a delivered design instead of designing it again; with "keep" everything except that is designed anew. Shown after step 1 like the alternative design."""
    first = c["steps"][0]
    style = first["text"][first["text"].index(", classic 16-bit pixel art") + 2:]
    hand = next(l for l in first["text"].split("\n") if l.startswith(("His ", "Both ")) and (" hand is " in l or "hands are" in l))
    return {
        "title": "Überarbeitung" if keep else "Korrektur", "number": "1C", "place": 0.3, "attach": "Dein Entwurf + Arons Referenz",
        "text": ("Redraw the character from the FIRST attached image as a clearly NEW design. KEEP exactly: " + keep + ". REDESIGN boldly everything in this list, the old look of these parts must be gone:\n" if keep else
            "Redraw the character from the FIRST attached image as a CORRECTED version of the same design. Keep face, expression, clothes, colors, pixel style, both views and the plain background exactly, change ONLY the points in this list:\n")
            + "\n".join(str(n) + ") " + f for n, f in enumerate(fixes, 1)) + "\n"
            + "The SECOND attached image is only there to compare the body height and the pixel size, copy nothing else from it.\n"
            + SAME_PERSON + hand + "\n"
            + "Show him twice side by side: facing down-right and facing up-right (seen from behind).\n" + style[0].upper() + style[1:],
        "refs": [{"name": "Dein Entwurf", "en": "the design to correct", "file": image}, dict(first["refs"][0])],
        "after": "Nimm das Ergebnis ab Schritt 2 als Referenz aus Schritt 1 und schick es mir, dann hängt es hier von allein an.",
    }


FEMALE_LOOK = "with her own friendly, confident face, slightly softer features and a slightly longer hairstyle that stays BEHIND the shoulders"


def female_figure(male: dict, look: str, changes: list) -> dict:
    """The female figure of a race copies the finished male sheets pose by pose, so that she shares his grip points.
    "changes" replaces race features that differ between men and women, as [male, female] texts."""
    f = {k: male[k] for k in ("race", "class")}
    f.update({"gender": "f", "id": male["id"][:-1] + "f", "code": male["code"][:-1] + "W", "name": male["name"] + " (weiblich)"})
    f["check"] = {"layers": ["ai_" + f["id"]]}
    f["sources"] = [s.replace("ai_" + male["id"], "ai_" + f["id"]) for s in male["sources"]]
    f["note"] = "Zeichnet die fertigen männlichen Bilder Pose für Pose nach. Schritt 1 braucht nur den männlichen Entwurf, die Schritte 2 bis 4 das jeweilige männliche Sheet."
    rules = male["steps"][1]["text"]
    hand = "The hands are EXACTLY as in the male image, the same fists with the same small gap. NO weapon, nothing in the hands or on the back."
    style = rules[rules.index(next(l for l in rules.split("\n") if "classic 16-bit pixel art" in l)):]
    style = re.sub(r"NO [^.]*nothing in the hands[^.]*\. ", "", style)
    race_line = next(l for l in rules.split("\n") if l.startswith("He is ")).replace("He is", "She is", 1)
    for his, hers in changes:
        if his not in race_line:
            sys.exit("female_frames: text not found: " + his)
        race_line = race_line.replace(his, hers)
    race_line = race_line.replace("as in the reference", "as in the attached images")

    def to_her(text):
        for he, she in (("he", "she"), ("He", "She"), ("his", "her"), ("His", "Her"), ("him", "her")):
            text = re.sub(r"\b%s\b" % he, she, text)
        return text

    race_line = to_her(race_line)
    extra = [to_her(male["frames"])] if male.get("frames") else []
    same = "Her race features, body size and proportions, outfit design and colors are the same as his. "

    def male_ref(step, name, en):
        ref = {"name": name, "en": en, "from": male["id"] + "/" + str(step)}
        if exists(male["sources"][step]):
            ref["file"] = male["sources"][step]
        return ref

    own = {"name": "weibliche Referenz aus Schritt 1", "en": "the female reference (her look)", "from": f["id"] + "/0"}
    if exists(f["sources"][0]):
        own["file"] = f["sources"][0]
    f["steps"] = [{
        "title": "1. Referenz", "attach": "Männlicher Entwurf",
        "text": "Using the attached male character as exact reference for size, proportions, pose, race, outfit design, colors and pixel style, draw his FEMALE counterpart: an adult woman of the same people and the same class, " + look + ".\n"
            + same + "EXACTLY the same pose and foot position. " + hand + " Hands, sleeves and hair never overlap.\n"
            + "Show her twice side by side: facing down-right and facing up-right (seen from behind), like the attached image.\n"
            + "\n".join([race_line] + extra) + "\n" + style,
        "refs": [male_ref(0, "Männlicher Entwurf (" + male["code"] + (".1C)" if male["steps"][-1].get("number") == "1C" else ".1)"), "the male character")]}]
    for i, (title, name) in enumerate([("2. Laufen", "Lauf-Sheet"), ("3. Kampf von vorn", "Kampf-Sheet von vorn"), ("4. Kampf von hinten", "Kampf-Sheet von hinten")], 1):
        f["steps"].append({
            "title": title, "attach": "Männliches Sheet + weibliche Referenz",
            "text": "Using the FIRST attached image (male sheet) as an exact POSE TEMPLATE and the SECOND attached image (female reference) for her look, redraw the WHOLE sheet with the female character: same grid, same number of rows and cells, and in every cell EXACTLY the same pose, arm and hand position, foot position and size as the male in that cell. Only face, hair and body shape change.\n"
                + hand + " Hair never covers the hands or arms.\n" + "\n".join([race_line] + extra) + "\n" + style,
            "refs": [male_ref(i, "Männliches " + name + " (" + male["code"] + "." + str(i + 1) + ")", "the male sheet (exact pose template)"), own]})
    return f


def other_body(text: str, body: dict, design: bool) -> str:
    """Small or tall races: replaces the size and proportions of the human figures."""
    changes = [(HEADS, body["heads"] if design else body.get("sheet", body["heads"]))]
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
        rules = "\n".join(l for l in rules.split("\n") if not l.startswith((HUMAN_NOTE, RACE_NOTE)))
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
            "refs": [first["refs"][0], {**({"file": c["design_image"]} if "design_image" in c else {"file": c["sources"][0]} if c.get("race") and exists(c["sources"][0]) else {}), "name": "bisheriger Entwurf", "en": "my earlier design (make the new one different)", "from": c["id"] + "/0", "optional": True}],
            "after": "Eigenständig, also am besten in einem neuen Chat." + (" Gefällt dir das Ergebnis, nimm es ab Schritt 2 als Referenz aus Schritt 1." if len(steps) > 1 else ""),
        })


def add_trait_slots(lib: dict) -> None:
    """"{traits}" in every figure prompt = place for the properties picked on the page (tools/prompt_traits.json).
    "traits" of the step: "design" = the figure is being designed, "keep" = a sheet that must keep them."""
    for c in lib["characters"]:
        for i, s in enumerate(c.get("steps", [])):
            if s["title"] == "Korrektur":
                continue  # repairs a delivered design, changes nothing else
            slot_traits(s, "design" if i == 0 or s.get("wish") or s.get("number") == "1C" else "keep")


def slot_traits(s: dict, kind: str) -> None:
    s["traits"] = kind
    if "{traits}" in s["text"]:
        return
    style = re.search(r"^.*classic 16-bit pixel art", s["text"], re.M | re.I)
    at = style.start() if style else len(s["text"])
    s["text"] = s["text"][:at] + ("" if at == 0 or s["text"][at - 1] == "\n" else "\n") + "{traits}" + s["text"][at:]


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
            all_exist = lambda paths: bool(paths) and all(exists(f) for f in paths)
            state = "built" if all_exist(files) else ("received" if all_exist(sources) else "open")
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
    entries = lib["characters"] + lib["idea_figures"] + lib["items"] + lib.get("layout_items", [])
    refs = {}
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
    for path in [p["file"] for r in lib["races"] for p in r["pics"]]:
        refs[path] = os.path.basename(path)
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

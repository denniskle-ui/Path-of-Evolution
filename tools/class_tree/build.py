#!/usr/bin/env python3
"""Class tree editor: page + starting data from data/.

  python3 tools/class_tree/build.py <out dir> [--figures-only]

Writes index.html + figures.png + monsters.webp (publish all three) and seed/<collection>.json.
Use --figures-only to update the page and its sprites from game data without generating a seed.
The seed is only for an EMPTY database of the page. Den edits the live data there,
so never write the seed over it; read the live data with db_list instead.
"""
import json
import shutil
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "data"
HERE = Path(__file__).resolve().parent
SPRITES = ROOT / "assets/sprites/custom"
MONSTERS = ROOT / "assets/sprites/monsters"
CELL = (40, 56)

FIGURES = {
    "warrior": "ai_warrior_aron_bare", "mage": "ai_mage_edrin_bare", "archer": "ai_archer_fenn_bare",
}
# class -> skills (basic skill and fusions are read from data/)
SKILLS = {
    "warrior": ["slash", "double_strike", "whirl", "charge"],
    "mage": ["fireball", "ice_shard", "gust"],
    "archer": ["power_shot", "precision", "arrow_volley", "poison_arrow", "double_shot"],
    "healer": ["heal", "blessing", "holy_light"],
    "spearman": ["spear_thrust", "pierce", "sky_lance"],
    "brawler": ["combo", "spin_kick", "inner_calm"],
    "thief": ["steal", "ambush", "poison_blade"],
    "herbalist": ["healing_draught", "acid_vial", "poison_cloud"],
    "fencer": ["precise_stab", "lunge", "riposte"],
    "shieldbearer": ["taunt", "shield_bash", "cover"],
    "axeman": ["heavy_chop", "armor_split", "rage"],
    "trapper": ["spike_trap", "snare_trap", "poison_trap"],
}
# animation type per skill (list: ANIMS in index.html); the sprite prompts follow only these
ANIMS = {
    "strike": "basic_strike basic_punch basic_bash basic_chop slash double_strike combo steal poison_blade shield_bash "
              "heavy_chop armor_split fire_slash double_smash venom_bite blood_drain",
    "thrust": "basic_thrust basic_stab basic_fence spear_thrust pierce precise_stab",
    "shoot": "basic_shot basic_toss basic_sling power_shot arrow_volley poison_arrow double_shot fire_shot magic_shot "
             "acid_vial poison_cloud sticky_goo acid_spit water_burst arrow_rain",
    "cast": "basic_spark basic_glimmer fireball ice_shard gust heal blessing holy_light magic_missiles life_drain "
            "healing_draught spike_trap snare_trap poison_trap flame_burst",
    "leap": "charge sky_lance ambush lunge pounce dive",
    "spin": "whirl spin_kick spore_cloud ground_slam",
    "guard": "inner_calm riposte taunt cover rage",
}
ANIM_OF = {sid: a for a, ids in ANIMS.items() for sid in ids.split()}
FAMILIES = [
    ("fam_slime", "Schleime", "Slimes", ["slime", "slime_teal", "slime_blue"]),
    ("fam_wolf", "Wölfe", "Wolves", ["wolf"]),
    ("fam_goblin", "Goblins", "Goblins", ["goblin", "goblin_archer", "goblin_brute", "goblin_shaman"]),
    ("fam_spider", "Spinnen", "Spiders", ["spider"]),
    ("fam_mushroom", "Pilzlinge", "Shroomlings", ["mushroom"]),
    ("fam_crow", "Krähen", "Crows", ["crow"]),
    ("fam_bat", "Fledermäuse", "Bats", ["bat"]),
]
PLANNED = [
    ("naturalist", "Naturmagier", "Naturalist", ["vine_staff"], "Wurzeln und Heilung über Zeit"),
    ("spirit_seer", "Geisterseher", "Spirit Seer", ["lantern"], "Kurzlebige Geister, Weg zum Nekromanten"),
    ("rune_scribe", "Runenschreiber", "Rune Scribe", ["stylus"], "Runen auf Feldern"),
    ("tracker", "Fährtenleser", "Tracker", ["blowpipe"], "Spuren, markiert Schwachstellen. Vorgänger des Tierbändigers"),
]
IDEAS = [
    ("fire_mage", "Feuermagier", "Fire Mage", "Aussehen gewählt: rothaariger Kampfmagier"),
    ("water_mage", "Wassermagier", "Water Mage", "Aussehen gewählt: Mystiker in türkiser Robe"),
    ("necromancer", "Nekromant", "Necromancer", "Aussehen gewählt: dunkler Magier mit Kapuze"),
    ("blood_mage", "Blutmagier", "Blood Mage", "Magierähnlich, bekommt Lebensentzug"),
    ("crossbowman", "Armbrustschütze", "Crossbowman", "Langsam, Bolzen durchschlagen eine Linie"),
    ("knife_thrower", "Messerwerfer", "Knife Thrower", "Kurze Reichweite, viele schnelle Treffer"),
    ("hexer", "Hexer", "Hexer", "Flüche, schwächt Gegner"),
    ("warder", "Bannwirker", "Warder", "Schilde auf Verbündete, blockt Zauber"),
    ("illusionist", "Illusionist", "Illusionist", "Trugbilder ziehen Angriffe auf sich"),
    ("astrologer", "Sterndeuter", "Astrologer", "Verkürzt Abklingzeiten des Teams, verlängert die der Gegner"),
    ("bard", "Barde", "Bard", "Stärkt das Team in der Nähe"),
    ("shaman", "Schamane", "Shaman", "Totems wirken auf eine Fläche"),
    ("smith_apprentice", "Schmiedelehrling", "Smith Apprentice", "Hammer, Vorklasse des Schmieds, sicherere Aufwertungen"),
]


def load(path):
    return json.loads((DATA / path).read_text(encoding="utf-8"))


def klass(order, name, en, tier, status, **kw):
    doc = {"name": name, "en": en, "tier": tier, "status": status, "color": "#7a8a88", "weapons": [], "offhand": [],
           "parents": [], "reqSkills": [], "reqMode": "all", "reqText": "", "note": "", "order": order}
    return {**doc, **kw}


def skill(order, name, en, kind, classes, **kw):
    doc = {"name": name, "en": en, "kind": kind, "classes": classes, "weapons": [], "offhand": [], "element": "",
           "inputs": [], "desc": "", "status": "idea", "order": order}
    return {**doc, **kw}


def elements():
    colors = {"fire": "#d9482b", "wind": "#58b58a", "earth": "#a07a3c", "water": "#2f7fd0", "light": "#e0b52e", "dark": "#6b4a9a"}
    rules = load("balance.json")["elements"]
    out = {}
    for eid, name in rules["names"].items():
        if eid not in ("physical", "neutral"):
            out[eid] = {"name": name, "en": eid.capitalize(), "color": colors[eid], "vs": rules["matrix"].get(eid, {}), "mix": [],
                        "note": "", "status": "game", "order": len(out)}
    # Den's list (2026-12-26); each of the eight is strong against two and weak to two
    strong = {"fire": ["ice", "nature"], "water": ["fire", "crystal"], "earth": ["water", "lightning"], "wind": ["earth", "fire"],
              "lightning": ["water", "ice"], "ice": ["wind", "nature"], "nature": ["earth", "crystal"], "crystal": ["lightning", "wind"]}
    for eid, name, en, color, mix, note in [
        ("lightning", "Blitz", "Lightning", "#f0c419", [], ""),
        ("ice", "Eis", "Ice", "#8fd0e6", ["water", "wind"], ""),
        ("nature", "Natur", "Nature", "#3f8a2e", [], "Zum Beispiel auch Gift"),
        ("crystal", "Kristall", "Crystal", "#d77fc4", [], ""),
        ("arcane", "Arkan", "Arcane", "#4b55c8", [], "Neutral gegen alles, nur gegen sich selbst stark"),
    ]:
        out[eid] = {"name": name, "en": en, "color": color, "vs": {}, "mix": mix, "note": note, "status": "planned"}
    out["arcane"]["vs"] = {"arcane": 1.25}
    for eid, targets in strong.items():
        for t in targets:
            out[eid]["vs"] = {**out[eid]["vs"], t: 1.25}
            out[t]["vs"] = {**out[t]["vs"], eid: 0.75}
    order = ["fire", "water", "earth", "wind", "lightning", "ice", "nature", "crystal", "light", "dark", "arcane"]
    for eid, e in out.items():
        e["order"] = order.index(eid)
    return out


def monsters(texts):
    data = {m["id"]: m for m in load("monsters/stage1.json")}
    skills = {s["id"]: s for s in load("skills/monsters.json")}
    out, out_skills = {}, {}

    def element(e):
        return "" if e in ("neutral", "physical", None) else e

    def monster(mid, name, en, **kw):
        out[mid] = {"name": name, "en": en, "rank": "normal", "family": "", "look": "", "element": "", "design": "", "dropBonus": "",
                    "dropPool": "", "note": "", "color": "#7a8a88", "status": "game", "order": len(out), **kw}

    def mskill(sid, t, kind, owner, elem, anim):
        out_skills[sid] = {"name": t["de"], "en": t["en"], "kind": kind, "owners": [owner], "element": element(elem), "desc": "",
                           "anim": anim, "status": "game", "order": len(out_skills)}

    for fid, name, en, members in FAMILIES:
        monster(fid, name, en, rank="family")
        for mid in members:
            m, t = data.pop(mid), texts["monsters." + mid]
            monster(mid, t["de"], t["en"], family=fid, element=element(m["element"]), color=m["color"])
            far = m["attack"]["range"][1] > 1
            anim = "cast" if mid == "goblin_shaman" else "shoot" if far else "strike"
            mskill("basic_" + mid, texts[f"monsters.{mid}.attack"], "basic", mid, m["attack"]["element"], anim)
            for s in m["skills"]:
                sid = s if isinstance(s, str) else s["skill"]
                mskill(sid, texts["skills." + sid], "active", mid, skills[sid]["element"], ANIM_OF[sid])
    assert not data, f"monsters without a family: {list(data)}"
    return out, out_skills


def seed():
    texts = {e["id"]: e for e in load("i18n/content.json")}
    planned = json.loads((ROOT / "tools/prompt_library.json").read_text(encoding="utf-8"))["planned"]
    weapons = {}
    for c in load("item_categories/stage1.json"):
        if c.get("parent") in ("weapon", "offhand"):
            weapons[c["id"]] = {"name": texts["item_categories." + c["id"]]["de"], "slot": c["parent"], "order": len(weapons)}
    for t in planned["types"]:
        weapons.setdefault(t["id"], {"name": t["name"], "slot": t["parent"], "order": len(weapons)})

    classes, skills = {}, {}
    data_skills = {s["id"]: s for f in sorted((DATA / "skills").glob("*.json")) if f.stem != "monsters"
                   for s in json.loads(f.read_text(encoding="utf-8"))}

    def game_skill(sid, owners, **kw):
        s, t = data_skills[sid], texts["skills." + sid]
        element = s.get("element", "")
        skills[sid] = skill(len(skills), t["de"], t["en"], s["kind"], owners, status="game",
                            weapons=s.get("requires_weapon", []), offhand=s.get("requires_offhand", []),
                            element="" if element in ("neutral", "physical") else element,
                            desc=texts.get("skills." + sid + ".desc", {}).get("de", ""), **kw)

    for c in load("classes/stage1_base.json") + load("classes/stage1_base2.json"):
        t = texts["classes." + c["id"]]
        classes[c["id"]] = klass(len(classes), t["de"], t["en"], "base", "game", color=c["color"],
                                 weapons=c["weapon_types"], offhand=c["offhand_types"])
        game_skill(c["basic_skill"], [c["id"]])
        for sid in SKILLS[c["id"]]:
            game_skill(sid, [c["id"]])
    for f in load("fusions/stage1.json"):
        if f["result"] not in skills:
            game_skill(f["result"], [f["class"]], inputs=f["inputs"])
    for cid, name, en, wp, note in PLANNED:
        if cid not in classes:
            classes[cid] = klass(len(classes), name, en, "open", "planned", weapons=wp, note=note)
    for cid, name, en, note in IDEAS:
        classes[cid] = klass(len(classes), name, en, "open", "idea", note=note)
    classes["beast_tamer"] = klass(len(classes), "Tierbändiger", "Beast Tamer", "spec", "idea",
                                   parents=[{"id": "tracker", "level": 0, "count": 0}])
    # Den's own example (2026-12-26)
    skills["magic_missiles"] = skill(len(skills), "Magische Geschosse", "Magic Missiles", "active", ["mage"])
    skills["magic_shot"] = skill(len(skills), "Magischer Schuss", "Magic Shot", "active", ["mage", "archer"],
                                 inputs=["magic_missiles", "power_shot"], weapons=["bow"])
    skills["life_drain"] = skill(len(skills), "Lebensentzug", "Life Drain", "active", ["blood_mage"])
    classes["arcane_archer"] = klass(len(classes), "Arkaner Bogenschütze", "Arcane Archer", "spec", "idea", color="#4f7fc0",
                                     weapons=["bow"], offhand=["quiver"], reqSkills=["magic_shot"],
                                     parents=[{"id": "mage", "level": 0, "count": 0}, {"id": "archer", "level": 0, "count": 0}])

    for sid, s in skills.items():
        s["anim"] = ANIM_OF.get(sid, "none" if s["kind"] == "passive" else "")
        assert s["anim"], f"{sid} has no animation type"
    beasts, beast_skills = monsters(texts)
    # Den (2026-12-26): poison belongs to nature
    for s in [skills[i] for i in ("poison_arrow", "poison_blade", "poison_cloud", "poison_trap")] + [beast_skills["venom_bite"]]:
        s["element"] = "nature"
    known = set(skills)
    for s in skills.values():
        assert set(s["classes"]) <= set(classes) and set(s["inputs"]) <= known and set(s["weapons"] + s["offhand"]) <= set(weapons)
    missing = {k for k in data_skills if k not in skills}
    assert not missing, f"skills without a class in SKILLS: {missing}"
    return {"classes": classes, "skills": skills, "weapons": weapons, "monsters": beasts, "mskills": beast_skills, "elements": elements()}


def figures(out, class_ids=None):
    names = []
    cells = []
    layers = {c["id"]: c["figure"] for f in sorted((DATA / "classes").glob("*.json"))
              for c in load(f) if "figure" in c}
    if class_ids is None:
        monsters = [m["id"] for f in sorted((DATA / "monsters").glob("*.json")) for m in load(f)]
        class_ids = [*layers, *monsters]
    for cid in class_ids:
        layer = FIGURES.get(cid, layers.get(cid, "standin_" + cid))
        sheet = SPRITES / f"{layer}_battle.png"
        if not sheet.exists():
            sheet = MONSTERS / f"ai_{cid}.png"
        if not sheet.exists():
            continue
        cell = Image.open(sheet).convert("RGBA").crop((0, 0, 96, 64))
        box = cell.getbbox()
        if box[2] - box[0] > CELL[0]:
            wide = cell.crop(box)
            wide.thumbnail(CELL, Image.NEAREST)
            fit = Image.new("RGBA", CELL)
            fit.paste(wide, ((CELL[0] - wide.width) // 2, CELL[1] - wide.height))
            cells.append(fit)
            names.append(cid)
            continue
        x = (box[0] + box[2]) // 2 - CELL[0] // 2
        cells.append(cell.crop((x, box[3] - CELL[1], x + CELL[0], box[3])))
        names.append(cid)
    strip = Image.new("RGBA", (CELL[0] * len(cells), CELL[1]))
    for i, c in enumerate(cells):
        strip.paste(c, (i * CELL[0], 0))
    strip.save(out / "figures.png")
    return names


def monster_pictures(out):
    """monsters.webp: front view of every monster, from the game sheets and the delivered references.
    Returns id -> [place, 2 in the game / 1 reference and basic movements delivered / 0 reference only]."""
    size, cols, cells, place = 80, 10, [], {}

    def add(mid, im, state):
        im = im.crop(im.getchannel("A").point(lambda v: 255 if v > 128 else 0).getbbox())
        f = min((size - 4) / im.width, (size - 4) / im.height)
        im = im.resize((max(1, round(im.width * f)), max(1, round(im.height * f))), Image.NEAREST if f > 1 else Image.LANCZOS)
        place[mid] = [len(cells), state]
        cells.append(im)

    for f in sorted((DATA / "monsters").glob("*.json")):
        if f.stem != "bosses":
            for m in load(f):
                s = m["sprite"]
                add(m["id"], Image.open(ROOT / s["file"].removeprefix("res://")).convert("RGBA").crop((0, 0, *s["cell"])), 2)
    for lst in sorted((ROOT / "assets/inbox").glob("MO-*/bilder.json")):
        files = {e["key"]: ROOT / e["moved"] if e.get("moved") else lst.parent / e["file"] for e in json.loads(lst.read_text(encoding="utf-8"))}
        for key, path in files.items():
            mid = key.removesuffix("_base/0")
            if mid == key or mid in place:
                continue
            im = Image.open(path).convert("RGB")
            im = im.crop((0, 0, im.width // 2, im.height)).resize((im.width // 8, im.height // 4), Image.BOX)
            key_out = [0 if min(r, b) - g > 70 and abs(r - b) < 90 and min(r, b) > 110 else 255 for r, g, b in zip(*[iter(im.tobytes())] * 3)]
            alpha = Image.new("L", im.size)
            alpha.putdata(key_out)
            im.putalpha(alpha)
            add(mid, im, int(mid + "_base/1" in files))
    sheet = Image.new("RGBA", (cols * size, -(-len(cells) // cols) * size))
    for i, im in enumerate(cells):
        sheet.paste(im, (i % cols * size + (size - im.width) // 2, (i // cols + 1) * size - 2 - im.height))
    sheet.save(out / "monsters.webp", quality=85)
    return place


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    if "--figures-only" in sys.argv[2:]:
        data = {}
        names = figures(out)
    else:
        (out / "seed").mkdir(exist_ok=True)
        data = seed()
        names = figures(out, [*data["classes"], *data["monsters"]])
    html = (HERE / "index.html").read_text(encoding="utf-8")
    (out / "index.html").write_text(html.replace("/*FIGURES*/[]", json.dumps(names))
                                   .replace("/*MONSTERS*/{}", json.dumps(monster_pictures(out))), encoding="utf-8")
    for name, docs in data.items():
        (out / "seed" / f"{name}.json").write_text(json.dumps(docs, ensure_ascii=False, indent=1), encoding="utf-8")
    print({k: len(v) for k, v in data.items()}, "figures:", len(names))


if __name__ == "__main__":
    main()

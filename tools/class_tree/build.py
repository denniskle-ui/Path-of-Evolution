#!/usr/bin/env python3
"""Class tree editor: page + starting data from data/.

  python3 tools/class_tree/build.py <out dir>

Writes index.html + figures.png (publish both) and seed/<collection>.json.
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
CELL = (40, 56)

FIGURES = {
    "warrior": "ai_warrior_aron_bare", "mage": "ai_mage_edrin_bare", "archer": "ai_archer_fenn_bare",
    "spirit_seer": "ai_lanternling_spirit_seer_m",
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

    known = set(skills)
    for s in skills.values():
        assert set(s["classes"]) <= set(classes) and set(s["inputs"]) <= known and set(s["weapons"] + s["offhand"]) <= set(weapons)
    missing = {k for k in data_skills if k not in skills}
    assert not missing, f"skills without a class in SKILLS: {missing}"
    return {"classes": classes, "skills": skills, "weapons": weapons}


def figures(out, class_ids):
    names = []
    cells = []
    for cid in class_ids:
        sheet = SPRITES / f"{FIGURES.get(cid, 'standin_' + cid)}_battle.png"
        if not sheet.exists():
            continue
        cell = Image.open(sheet).convert("RGBA").crop((0, 0, 96, 64))
        box = cell.getbbox()
        x = (box[0] + box[2]) // 2 - CELL[0] // 2
        cells.append(cell.crop((x, box[3] - CELL[1], x + CELL[0], box[3])))
        names.append(cid)
    strip = Image.new("RGBA", (CELL[0] * len(cells), CELL[1]))
    for i, c in enumerate(cells):
        strip.paste(c, (i * CELL[0], 0))
    strip.save(out / "figures.png")
    return names


def main():
    out = Path(sys.argv[1])
    (out / "seed").mkdir(parents=True, exist_ok=True)
    data = seed()
    names = figures(out, data["classes"])
    html = (HERE / "index.html").read_text(encoding="utf-8")
    (out / "index.html").write_text(html.replace("/*FIGURES*/[]", json.dumps(names)), encoding="utf-8")
    for name, docs in data.items():
        (out / "seed" / f"{name}.json").write_text(json.dumps(docs, ensure_ascii=False, indent=1), encoding="utf-8")
    print({k: len(v) for k, v in data.items()}, "figures:", len(names))


if __name__ == "__main__":
    main()

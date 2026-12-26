#!/usr/bin/env python3
"""Which animation types each class and monster needs, from the live data of the class tree editor.

  python3 tools/class_tree/anims.py <dir>

<dir> holds one export per collection: classes.json, skills.json, monsters.json, mskills.json and, if present,
sync.json. Each is either {id: document} or lines of {"id", "data"} as db_list gives them.
Prints JSON: "anims" (write it as document sync/last with "at" once the prompts are adjusted),
"new" = types missing since the last sync, "open" = skills without a type. Same rules as figureSkills() in index.html.
"""
import json
import sys
from pathlib import Path

ORDER = ["strike", "thrust", "shoot", "cast", "leap", "spin", "guard"]


def read(folder, name):
    path = Path(folder) / f"{name}.json"
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8")
    try:
        data = json.loads(text)
        if "data" not in data or "id" not in data:
            return data
    except json.JSONDecodeError:
        pass
    rows = [json.loads(line) for line in text.splitlines() if line.startswith("{")]
    return {r["id"]: r["data"] for r in rows if "id" in r and "data" in r}


def ancestors(cid, classes, skills, seen=None):
    seen = set() if seen is None else seen
    c = classes[cid]
    if c["tier"] != "spec":
        return seen
    before = [p["id"] for p in c["parents"]]
    for sid in c["reqSkills"]:
        s = skills.get(sid)
        if s:
            before += [o for i in s["inputs"] if i in skills for o in skills[i]["classes"]] if s["inputs"] else s["classes"]
    for b in before:
        if b != cid and b in classes and b not in seen:
            seen.add(b)
            ancestors(b, classes, skills, seen)
    return seen


def usable(s, c):
    return all(not s[k] or set(s[k]) & set(c[k]) for k in ("weapons", "offhand"))


def main():
    classes, skills, monsters, mskills, sync = (read(sys.argv[1], n) for n in ("classes", "skills", "monsters", "mskills", "sync"))
    need = {}
    for cid, c in classes.items():
        owners = {cid} | ancestors(cid, classes, skills)
        need[cid] = [s for s in skills.values() if usable(s, c)
                     and (cid in s["classes"] or s["kind"] != "basic" and owners & set(s["classes"]))]
    for mid, m in monsters.items():
        if m["rank"] != "family":
            need[mid] = [s for s in mskills.values() if {mid, m["family"]} & set(s["owners"])]
    # a family (one general design prompt) needs what any of its forms needs
    for fid, f in monsters.items():
        if f["rank"] == "family":
            members = {fid} | {i for i, m in monsters.items() if m["family"] == fid}
            need[fid] = [s for s in mskills.values() if members & set(s["owners"])]
    moving = {i: [s for s in v if s["kind"] != "passive"] for i, v in need.items()}
    anims = {i: [a for a in ORDER if any(s.get("anim") == a for s in v)] for i, v in moving.items()}
    old = sync.get("last", {}).get("anims", {})
    print(json.dumps({
        "anims": anims,
        "new": {i: d for i, v in anims.items() if (d := [a for a in v if a not in old.get(i, [])])},
        "open": sorted({s["name"] for v in moving.values() for s in v if not s.get("anim")}),
    }, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()

class_name ClassRules
extends RefCounted
## Follow-up classes (data/classes "tier": "spec"): "parents" = the classes they grow out of,
## "requires": { "classes": { id: level }, "skills": [ids learned or fused once],
## "quest": a finished side quest (data/quests),
## "any": one of the class levels is enough,
## "deed": { "id", "count" } (counted per character, see BattleLog.deeds) }.


## The quests of the running game (set by GameState).
static var quests: QuestLog


## The class itself and everything it grows out of: it may use their skills and fusions.
static func lineage(class_id: String) -> Array:
	var out := [class_id]
	for p in DB.get_entry("classes", class_id).get("parents", []):
		out.append_array(lineage(p))
	return out


## Classes that grow directly out of this one.
static func followers(class_id: String) -> Array:
	return DB.get_all("classes").filter(func(k): return k.get("parents", []).has(class_id)).map(func(k): return k.id)


## What a class asks for: [{ "text", "ok" }], empty for base classes.
static func requirements(c: CharacterData, class_id: String) -> Array:
	var r: Dictionary = DB.get_entry("classes", class_id).get("requires", {})
	var out := []
	for id in r.get("classes", {}):
		var need := int(r.classes[id])
		out.append({"ok": c.class_level(id) >= need, "text": Loc.t("ui.class.level_any" if r.get("any", false) else "ui.class.level", {"class": Loc.name_of("classes", id), "need": need, "have": c.class_level(id)})})
	for id in r.get("skills", []):
		var fusion: bool = DB.get_entry("skills", id).get("skill_tier", "base") != "base"
		out.append({"ok": c.knew(id), "text": Loc.t("ui.class.fusion" if fusion else "ui.class.skill", {"skill": Loc.name_of("skills", id)})})
	if r.has("quest"):
		out.append({"ok": quests != null and quests.is_done(r.quest), "text": Loc.t("ui.class.quest", {"name": Loc.name_of("quests", r.quest)})})
	if r.has("deed"):
		out.append({"ok": int(c.deeds.get(r.deed.id, 0)) >= int(r.deed.count), "text": deed_text(c, r.deed.id, int(r.deed.count))})
	return out


static func is_unlocked(c: CharacterData, class_id: String) -> bool:
	var all := requirements(c, class_id)
	var levels: Dictionary = DB.get_entry("classes", class_id).get("requires", {}).get("classes", {})
	if not DB.get_entry("classes", class_id).get("requires", {}).get("any", false):
		return all.all(func(q): return q.ok)
	return all.slice(0, levels.size()).any(func(q): return q.ok) and all.slice(levels.size()).all(func(q): return q.ok)


static func unlocked(c: CharacterData) -> Array:
	return DB.get_all("classes").filter(func(k): return is_unlocked(c, k.id)).map(func(k): return k.id)


static func deed_text(c: CharacterData, deed: String, need: int) -> String:
	return Loc.t("deed." + deed, {"have": mini(need, int(c.deeds.get(deed, 0))), "need": need})

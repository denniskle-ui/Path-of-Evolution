class_name Archive
extends RefCounted
## What the group knows about classes and skills. Only the next step ever shows: what grows directly out
## of something the group plays or knows, first as a hint in general words, then with the exact
## conditions. Everything beyond is a SHADOW: the views only say that something more is possible.
## Rules only, no state:
## everything follows from what the characters have learned, so nothing extra is saved.

enum { SHADOW, HINT, EXACT, KNOWN }

const UNNAMED := "???"


## Name of a class; it has none until somebody can play it.
static func title(roster: Array, id: String) -> String:
	return Loc.name_of("classes", id) if class_stage(roster, id) == KNOWN else UNNAMED


## Which step a class belongs to: 1 = grows out of nothing, 2 = out of those, and so on.
static func step(id: String) -> int:
	var parents: Array = DB.get_entry("classes", id).get("parents", [])
	return 1 if parents.is_empty() else 1 + int(parents.map(step).max())


## KNOWN = somebody can play it. EXACT = somebody has met a first condition, or its quest is under way.
## HINT = somebody plays a class it grows out of (`library` = the library's top floor knows the exact
## conditions of these right away). SHADOW = further away.
static func class_stage(roster: Array, id: String, library := false) -> int:
	var k := DB.get_entry("classes", id)
	if roster.any(func(c): return ClassRules.is_unlocked(c, id)):
		return KNOWN
	var parents: Array = k.get("parents", [])
	if parents.is_empty():
		var quest: String = k.get("requires", {}).get("quest", "")
		return EXACT if ClassRules.quests != null and quest != "" and ClassRules.quests.status(quest) == "active" else HINT
	var played := roster.filter(func(c): return parents.any(func(p): return c.class_xp.get(p, 0) > 0 or c.active_class_id == p))
	# The highest class it grows out of has to be played, or it is more than one step away.
	if not parents.any(func(p): return step(p) == step(id) - 1 and played.any(func(c): return c.class_xp.get(p, 0) > 0 or c.active_class_id == p)):
		return SHADOW
	if played.any(func(c): return ClassRules.requirements(c, id).any(func(q): return q.ok)):
		return EXACT
	return SHADOW if played.is_empty() else EXACT if library else HINT


## The hint of a class: what it grows out of (only classes known by name) and what kind of thing it asks for.
static func class_hint(roster: Array, id: String) -> String:
	var k := DB.get_entry("classes", id)
	var names: Array = k.get("parents", []).map(func(p): return title(roster, p))
	var asks := []
	var r: Dictionary = k.get("requires", {})
	for s in r.get("skills", []):
		var skill := DB.get_entry("skills", s)
		var weapons: Array = skill.get("requires_weapon", [])
		if skill.get("skill_tier", "base") != "base":
			asks.append(Loc.t("archive.ask.fusion"))
		elif weapons.is_empty():
			asks.append(Loc.t("archive.ask.skill"))
		else:
			asks.append(Loc.t("archive.ask.skill_with", {"weapon": Loc.name_of("weapon_types", weapons[0])}))
	if r.has("deed"):
		asks.append(Loc.t("archive.ask.deed"))
	if r.has("quest"):
		asks.append(Loc.t("archive.ask.quest"))
	var out := [] if names.is_empty() else [Loc.t("archive.grows", {"list": ", ".join(names)})]
	if not asks.is_empty():
		out.append(Loc.t("archive.asks", {"list": ", ".join(asks)}))
	return " ".join(out)


## {base class: every class that grows out of it, itself first, in order of generation}.
static func family(base: String) -> Array:
	var out := [base]
	var i := 0
	while i < out.size():
		for f in ClassRules.followers(out[i]):
			if not out.has(f):
				out.append(f)
		i += 1
	return out


## Base and crafting classes: where the families start.
static func roots() -> Array:
	return DB.get_all("classes").filter(func(k): return k.get("parents", []).is_empty()).map(func(k): return k.id)


## {skill id: {"stage", "items": [ids that teach it], "recipe": {} or the fusion to show}} of all skills
## somebody can learn. KNOWN = learned once. EXACT = in progress, an item that teaches it is owned
## (`owned` = item ids), or both parts of the fusion are known. HINT = a class that uses it is open, for
## fusions: one part is known.
static func skills(roster: Array, owned: Array) -> Dictionary:
	var out := {}
	var open := {}
	for c in roster:
		for id in ClassRules.unlocked(c):
			for l in ClassRules.lineage(id):
				open[l] = true
	var known := {}
	var begun := {}
	for c in roster:
		for id in c.skills:
			if c.knew(id):
				known[id] = true
			elif int(c.skills[id].get("progress", 0)) > 0:
				begun[id] = true
	var teachers := {}
	for item in DB.get_all("items"):
		if not item.get("sample", false):
			for s in item.get("teaches", []):
				teachers.get_or_add(s, []).append(item.id)
	var recipes := {}
	for r in DB.get_all("fusions"):
		var best: Dictionary = recipes.get(r.result, {})
		if best.is_empty() or _worth(r, known, open) > _worth(best, known, open):
			recipes[r.result] = r
	for s in DB.get_all("skills"):
		if not ["active", "passive"].has(s.get("kind", "")):
			continue
		var bound := LearningSystem.bound_to(s)
		var for_us := bound.is_empty() or bound.any(func(id): return open.has(id))
		var recipe: Dictionary = recipes.get(s.id, {})
		var items: Array = teachers.get(s.id, [])
		var stage := SHADOW
		if known.has(s.id):
			stage = KNOWN
		elif begun.has(s.id) or items.any(func(i): return owned.has(i)):
			stage = EXACT
		elif not recipe.is_empty():
			var parts: int = recipe.inputs.filter(func(i): return known.has(i)).size()
			if open.has(recipe["class"]) and parts > 0:
				stage = EXACT if parts == recipe.inputs.size() else HINT
		elif for_us:
			stage = HINT
		out[s.id] = {"stage": stage, "items": items, "recipe": recipe}
	return out


## Of several fusions with the same result the one closest to the group counts.
static func _worth(r: Dictionary, known: Dictionary, open: Dictionary) -> int:
	return r.inputs.filter(func(i): return known.has(i)).size() * 2 + int(open.has(r["class"]))


## How somebody gets a skill, in general words (HINT) or exactly.
static func skill_source(id: String, info: Dictionary, roster: Array) -> String:
	var s := DB.get_entry("skills", id)
	var exact: bool = info.stage >= EXACT
	if not info.recipe.is_empty():
		var parts: Array = info.recipe.inputs.map(func(i): return Loc.name_of("skills", i) if exact or roster.any(func(c): return c.knew(i)) else "???")
		return Loc.t("archive.fusion", {"a": parts[0], "b": parts[1], "class": title(roster, info.recipe["class"])})
	var learn: Dictionary = s.get("learn", {})
	if learn.get("type", "") == "deed":
		return Loc.t("deed." + learn.deed, {"have": 0, "need": int(learn.count)}).replace(" (0/%d)" % int(learn.count), " (%d×)" % int(learn.count)) if exact else Loc.t("archive.by_deed")
	if exact and not info.items.is_empty():
		return Loc.t("archive.taught_by", {"list": ", ".join(info.items.map(func(i): return Loc.name_of("items", i)))})
	var weapons: Array = s.get("requires_weapon", [])
	if weapons.is_empty():
		return Loc.t("archive.by_item")
	return Loc.t("archive.by_weapon", {"list": ", ".join(weapons.map(func(w): return Loc.name_of("weapon_types", w)))})

class_name LearningSystem
extends RefCounted
## Learning & fusion module: which skills a character may use, learning via item use,
## skill XP/levels and fusions. Rules only, operates on CharacterData.
##
## Rules (Stage 1):
## - An equipped weapon or off-hand item (quiver) grants its `teaches` skills temporarily (usable before learned).
## - Each battle use of a granted, unlearned skill adds learning progress; at the skill's
##   learn count it is learned permanently. Passives with learn type "crit" count critical
##   hits with the given weapon type instead.
## - Learned skills gain XP per use; level from XP, cost per level depends on skill tier.
## - Fusion (active class must match the recipe): both inputs are consumed (unlearned, XP kept),
##   the result gets fusion_xp_inherit x both input XP. Relearning restores the old level.


static func skill_data(skill_id: String) -> Dictionary:
	return DB.get_entry("skills", skill_id)


static func skill_level(c: CharacterData, skill_id: String) -> int:
	var tier: String = skill_data(skill_id).get("skill_tier", "base")
	return StatCalculator.skill_level_info(int(c.skill_state(skill_id).xp), tier).level


## Bare hands count as a fist weapon for classes with "unarmed": true (brawler).
static func weapon_type(c: CharacterData) -> String:
	if c.weapon_id == "" and DB.get_entry("classes", c.active_class_id).get("unarmed", false):
		return "fist"
	return DB.get_entry("items", c.weapon_id).get("weapon_type", "")


static func granted_skill_ids(c: CharacterData) -> Array:
	var out := []
	for i in arms(c):
		var s := c.set_at(i)
		out += DB.get_entry("items", s.get("weapon", "")).get("teaches", []) + DB.get_entry("items", s.get("offhand", "")).get("teaches", [])
	return out


## Numbers of the equipment sets whose weapons count in battle: the worn one, for classes with
## "swaps_sets" (weapon master) also the others that hold a weapon he may use.
static func arms(c: CharacterData) -> Array:
	var cls := DB.get_entry("classes", c.active_class_id)
	var out := [c.set_index]
	if cls.get("swaps_sets", false):
		for i in c.other_sets:
			if cls.get("weapon_types", []).has(DB.get_entry("items", c.other_sets[i].get("weapon", "")).get("weapon_type", "")):
				out.append(i)
	return out


## The set a skill can be used with, -1 if none.
static func arm_for(c: CharacterData, s: Dictionary) -> int:
	var off: Array = s.get("requires_offhand", [])
	var req: Array = s.get("requires_weapon", [])
	for i in arms(c):
		var worn := c.set_at(i)
		var type: String = weapon_type(c) if i == c.set_index else DB.get_entry("items", worn.weapon).get("weapon_type", "")
		if (req.is_empty() or req.has(type)) and (off.is_empty() or off.has(DB.get_entry("items", worn.get("offhand", "")).get("item_type", ""))):
			return i
	return -1


## Puts active skills granted by the equipment into free slots of the active class, so they are
## used (and learned) right away. With all slots taken it replaces the last one whose skill is not
## known yet (a mere suggestion of the class), never a working one; "slot_rule" of the skill sets the rule.
static func fill_free_slots(c: CharacterData) -> void:
	var slots := c.active_slots()
	var limit := int(DB.get_entry("classes", c.active_class_id).get("active_slots", 5))
	for skill_id in granted_skill_ids(c):
		if skill_data(skill_id).get("kind", "") != "active" or not can_use(c, skill_id):
			continue
		if slots.any(func(s): return s.get("skill", "") == skill_id):
			continue
		var slot := {"skill": skill_id, "condition": "always", "value": 0, "target": "nearest"}
		slot.merge(skill_data(skill_id).get("slot_rule", {}), true)
		var free := slots.find_custom(func(s): return s.get("skill", "") == "")
		if free >= 0:
			slots[free] = slot
		elif slots.size() < limit:
			slots.append(slot)
		else:
			for i in range(slots.size() - 1, -1, -1):
				if not c.is_learned(slots[i].skill) and not granted_skill_ids(c).has(slots[i].skill):
					slots[i] = slot
					break


## True if the skill may be used right now (learned or granted by the weapon,
## class binding matches, weapon requirement met).
static func can_use(c: CharacterData, skill_id: String) -> bool:
	var s := skill_data(skill_id)
	if s.is_empty():
		return false
	if not (c.is_learned(skill_id) or granted_skill_ids(c).has(skill_id)):
		return false
	if not fits_class(s, c.active_class_id):
		return false
	return arm_for(c, s) >= 0


## Class skills ("class_bound") belong to the class and all that grow out of it.
static func fits_class(s: Dictionary, class_id: String) -> bool:
	var bound := bound_to(s)
	return bound.is_empty() or ClassRules.lineage(class_id).any(func(id): return bound.has(id))


## "class_bound" names one class or several.
static func bound_to(s: Dictionary) -> Array:
	var bound: Variant = s.get("class_bound", [])
	return bound if bound is Array else [bound]


static func usable_skills(c: CharacterData, kind: String) -> Array:
	var result := []
	for s in DB.get_all("skills"):
		if s.get("kind", "") == kind and can_use(c, s.id):
			result.append(s.id)
	return result


## Passives that are equipped and usable; drops ones that became unusable.
static func active_passives(c: CharacterData) -> Array:
	var limit := int(DB.get_entry("classes", c.active_class_id).get("passive_slots", 5))
	var result := []
	for p in c.passives:
		if can_use(c, p) and result.size() < limit:
			result.append(p)
	return result


## Applies one battle's usage counters. efficiency < 1 for offline hunts (later).
## usage = { "uses": { skill_id: n }, "crits": { weapon_type: n } }
## Returns UI messages as Loc.msg dictionaries (translated when shown).
static func apply_usage(c: CharacterData, usage: Dictionary, efficiency: float = 1.0) -> Array:
	var messages := []
	var xp_per_use := float(DB.bal("learning/xp_per_use", 1))
	var uses: Dictionary = usage.get("uses", {})
	for skill_id in uses:
		messages.append_array(_progress(c, skill_id, int(uses[skill_id]), xp_per_use, efficiency))
	var deeds: Dictionary = usage.get("deeds", {})
	for deed in deeds:
		var count := maxi(1, roundi(int(deeds[deed]) * efficiency))
		c.deeds[deed] = int(c.deeds.get(deed, 0)) + count
		for s in DB.get_all("skills"):
			if s.get("learn", {}).get("deed", "") == deed and fits_class(s, c.active_class_id) and (not c.is_learned(s.id) or c.passives.has(s.id)):
				messages.append_array(_progress(c, s.id, count, xp_per_use, efficiency))
	var crits: Dictionary = usage.get("crits", {})
	for wt in crits:
		for s in DB.get_all("skills"):
			var learn: Dictionary = s.get("learn", {})
			if learn.get("type", "") != "crit" or learn.get("weapon_type", "") != wt:
				continue
			# Learning needs the granting weapon; XP needs the passive equipped.
			if c.is_learned(s.id) and not c.passives.has(s.id):
				continue
			if not can_use(c, s.id):
				continue
			messages.append_array(_progress(c, s.id, int(crits[wt]), xp_per_use, efficiency))
	return messages


static func _progress(c: CharacterData, skill_id: String, count: int, xp_per_use: float, efficiency: float) -> Array:
	var messages := []
	var s := skill_data(skill_id)
	if s.is_empty() or count <= 0:
		return messages
	var state := c.skill_state(skill_id)
	if state.learned:
		var before := skill_level(c, skill_id)
		var gained: float = count * xp_per_use * efficiency + float(state.get("rest", 0.0))
		state.xp += int(gained)
		state["rest"] = gained - int(gained)  # parts of a point wait for the next battle
		var after := skill_level(c, skill_id)
		if after > before:
			messages.append(Loc.msg("msg.skill_level_up", {"name": c.display_name, "skill": Loc.name_of("skills", skill_id), "level": after}))
	elif granted_skill_ids(c).has(skill_id) or s.get("learn", {}).get("type", "") == "deed":
		var needed := uses_needed(s)
		state.progress = mini(needed, int(state.progress) + maxi(1, roundi(count * efficiency)))
		if state.progress >= needed:
			state.learned = true
			state["once"] = true
			state.progress = 0
			if s.get("kind", "") == "passive" and not c.passives.has(skill_id):
				c.passives.append(skill_id)
			var lvl := skill_level(c, skill_id)
			var suffix := Loc.t("msg.learned_remembers", {"level": lvl}) if lvl > 1 else ""
			messages.append(Loc.msg("msg.learned", {"name": c.display_name, "skill": Loc.name_of("skills", skill_id), "suffix": suffix}))
	return messages


## Learning progress 0..count for an unlearned skill.
static func learn_progress(c: CharacterData, skill_id: String) -> Vector2i:
	return Vector2i(int(c.skill_state(skill_id).progress), uses_needed(skill_data(skill_id)))


## Uses until a skill is learned for good; deeds and critical hits are rare enough as they are.
static func uses_needed(s: Dictionary) -> int:
	var learn: Dictionary = s.get("learn", {})
	var factor := 1.0 if ["deed", "crit"].has(learn.get("type", "")) else float(DB.bal("learning/uses_factor", 1))
	return roundi(int(learn.get("count", 10)) * factor)


## Recipes the character can fuse right now (active class matches, both inputs learned).
## Both directions are stored as separate recipes; one entry per result is returned.
static func available_fusions(c: CharacterData) -> Array:
	var result := []
	var seen := {}
	for r in DB.get_all("fusions"):
		if not ClassRules.lineage(c.active_class_id).has(r.get("class", "")) or seen.has(r.result):
			continue
		var ok := true
		for input_id in r.inputs:
			ok = ok and c.is_learned(input_id)
		if ok:
			result.append(r)
			seen[r.result] = true
	return result


static func fuse(c: CharacterData, recipe_id: String) -> String:
	var r: Dictionary = DB.get_entry("fusions", recipe_id)
	if r.is_empty() or not available_fusions(c).any(func(x): return x.result == r.result):
		return ""
	var ratio := float(DB.bal("learning/fusion_xp_inherit", 0.5))
	var gained := 0
	for input_id in r.inputs:
		var st := c.skill_state(input_id)
		gained += roundi(int(st.xp) * ratio)
		st.learned = false
		st["once"] = true
		st.progress = 0
		c.passives.erase(input_id)
	var result_state := c.skill_state(r.result)
	result_state.learned = true
	result_state["once"] = true
	result_state.xp = int(result_state.xp) + gained
	return Loc.t("msg.fused", {"a": Loc.name_of("skills", r.inputs[0]), "b": Loc.name_of("skills", r.inputs[1]),
		"result": Loc.name_of("skills", r.result), "level": skill_level(c, r.result)})


## Discovery hints (i18n keys): recipes where the character knows (or once knew) at least one input.
static func fusion_hints(c: CharacterData) -> Array:
	var result := []
	for r in DB.get_all("fusions"):
		var known := false
		for input_id in r.inputs:
			known = known or c.is_learned(input_id) or int(c.skill_state(input_id).xp) > 0
		var hint: String = r.get("hint", "")
		if known and hint != "" and not result.has(hint) and not c.is_learned(r.result):
			result.append(hint)
	return result

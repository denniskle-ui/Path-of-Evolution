class_name CombatantFactory
extends RefCounted
## Turns characters and monsters into plain combat units (Dictionaries) for the simulator.
## Characters and monsters end up in the same format.

## Skill id of every basic skill in combat units and logs: gains no XP, shows no skill name.
const BASIC_ID := "attack"


static func _attack_from(data: Dictionary, attack_name: String) -> Dictionary:
	var a: Dictionary = data
	if a.is_empty():
		a = DB.bal("combat/unarmed_attack", {})
		attack_name = Loc.t("attack.unarmed")
	var r: Array = a.get("range", [1, 1])
	return {
		"id": BASIC_ID, "name": attack_name, "kind": "active",
		"damage_type": a.get("damage_type", "physical"), "element": a.get("element", "physical"),
		"scaling": {"stat": a.get("stat", "str"), "base": float(a.get("power", 1.0)), "per_level": 0.0},
		"range": [int(r[0]), int(r[1])], "area": "single", "cooldown": 0,
		"anim": a.get("anim", ""), "projectile": a.get("projectile", ""), "impact": a.get("impact", ""),
	}


## The active class's basic skill: weak, no cooldown, outside the 5 slots (class "basic_skill").
## Items modify it: weapon attack.power multiplies the skill %, attack.range replaces the range,
## an elemental weapon or quiver ("arrow_element", bows) changes the element.
## Without a weapon it is the punch from balance combat/unarmed_attack, except for classes with
## "unarmed": true (brawler), who keep their own basic skill.
static func basic_skill_for(c: CharacterData) -> Dictionary:
	var skill_id: String = DB.get_entry("classes", c.active_class_id).get("basic_skill", "")
	var item: Dictionary = DB.get_entry("items", c.weapon_id)
	var attack: Dictionary = item.get("attack", {})
	var unarmed_ok: bool = c.weapon_id == "" and DB.get_entry("classes", c.active_class_id).get("unarmed", false)
	if skill_id == "" or (attack.is_empty() and not unarmed_ok):
		return _attack_from(attack, Loc.name_of("items", c.weapon_id))
	var s := _named_skill(skill_id)
	s["id"] = BASIC_ID
	s["scaling"] = s.scaling.duplicate()
	s.scaling["base"] = float(s.scaling.base) * float(attack.get("power", 1.0))
	s["range"] = attack.get("range", s.range)
	if attack.get("element", "physical") != "physical":
		s["element"] = attack.element
	var arrow: String = DB.get_entry("items", c.offhand_id).get("arrow_element", "")
	if arrow != "" and item.get("weapon_type", "") == "bow":
		s["element"] = arrow
	return s


static func from_character(c: CharacterData) -> Dictionary:
	var cls: Dictionary = DB.get_entry("classes", c.active_class_id)
	var item: Dictionary = DB.get_entry("items", c.weapon_id)
	var armor: Dictionary = DB.get_entry("items", c.armor_id)
	var offhand: Dictionary = DB.get_entry("items", c.offhand_id)
	var head: Dictionary = DB.get_entry("items", c.head_id)
	var bonus: Dictionary = item.get("stat_bonus", {}).duplicate()
	var extras := [armor, offhand, head]
	for item_id in c.gear.values():
		extras.append(DB.get_entry("items", item_id))
	for extra in extras:
		var extra_bonus: Dictionary = extra.get("stat_bonus", {})
		for stat in extra_bonus:
			bonus[stat] = float(bonus.get(stat, 0)) + float(extra_bonus[stat])
	var stats := StatCalculator.compute_stats(c.level(), c.affinity, cls.get("stat_scaling", {}), c.class_level(), bonus)
	stats["move"] = stats.move + int(cls.get("move", 0))
	var crit_bonus := float(item.get("crit_chance", 0.0))
	var passives := {}  # other passive effects: name -> value (see CombatSimulator)
	for p in LearningSystem.active_passives(c):
		var eff: Dictionary = LearningSystem.skill_data(p).get("effect", {})
		for key in eff:
			if key != "crit_chance":
				passives[key] = StatCalculator.skill_multiplier(eff[key], LearningSystem.skill_level(c, p) if c.is_learned(p) else 1)
		if eff.has("crit_chance"):
			var lvl := LearningSystem.skill_level(c, p) if c.is_learned(p) else 1
			crit_bonus += StatCalculator.skill_multiplier(eff.crit_chance, lvl)
	for id in ClassRules.lineage(c.active_class_id):
		if DB.get_entry("classes", id).get("trait", "") == "bare_hands" and item.get("weapon_type", "fist") == "fist":
			passives["strikes"] = 0.03 * c.class_level(id)
	var rules: Array = cls.get("rules", []).duplicate(true)
	var mods: Array = cls.get("mods", []).duplicate(true)
	for p in LearningSystem.active_passives(c):
		var own := LearningSystem.skill_data(p)
		var grown := CombatSimulator._grown(LearningSystem.skill_level(c, p) if c.is_learned(p) else 1)
		for r in own.get("rules", []):
			rules.append(r.duplicate(true).merged({"lvl": grown}))
		for m in own.get("mods", []):
			mods.append(m.merged({"add": float(m.add) * grown}, true))
	var slots := []
	var limit := int(cls.get("active_slots", 5))
	for slot in c.active_slots():
		if slots.size() >= limit:
			break
		var skill_id: String = slot.get("skill", "")
		if skill_id == "" or not LearningSystem.can_use(c, skill_id):
			continue
		var held := LearningSystem.arm_for(c, LearningSystem.skill_data(skill_id))
		if held != c.set_index:
			item = DB.get_entry("items", c.set_at(held).get("weapon", ""))
		slots.append({
			"arm": held if not LearningSystem.skill_data(skill_id).get("requires_weapon", []).is_empty() else -1,
			"skill": _with_weapon_reach(_named_skill(skill_id), item),
			"level": LearningSystem.skill_level(c, skill_id) if c.is_learned(skill_id) else 1,
			"condition": slot.get("condition", "always"),
			"value": float(slot.get("value", 0)),
			"target": slot.get("target", "nearest"),
		})
		item = DB.get_entry("items", c.weapon_id)
	var basic_slot := c.basic_slot()
	return {
		"arms": _arms(c), "arm": c.set_index,
		"name": c.display_name, "char_id": c.id, "label": c.display_name.substr(0, 1),
		"sprite": Appearance.layers_for(c), "msprite": _with_gear(Appearance.battle_sheet(c), item, armor, offhand, head),
		"color": cls.get("color", "#4a7bd0"), "element": "neutral",
		"stats": stats, "hp": stats.hp, "max_hp": stats.hp,
		"weapon_type": item.get("weapon_type", ""), "crit_bonus": crit_bonus, "trait": cls.get("trait", ""), "passives": passives,
		"shield": offhand.get("item_type", "") == "shield", "block": float(offhand.get("block", 0.0)),
		"basic": basic_skill_for(c), "slots": slots, "rules": rules, "mods": mods, "slow_hands": cls.get("slow_hands", 0.0), "follow": cls.get("follow", false),
		"basic_rule": {"condition": basic_slot.get("condition", "always"), "value": float(basic_slot.get("value", 0)),
			"target": basic_slot.get("target", "nearest")},
	}


## What changes when a weapon master takes the weapon of another set: set number -> values; {} with one weapon.
static func _arms(c: CharacterData) -> Dictionary:
	var out := {}
	var sets := LearningSystem.arms(c)
	if sets.size() < 2:
		return out
	for i in sets:
		var worn := CharacterData.new()
		worn.active_class_id = c.active_class_id
		worn.wear(c.set_at(i))
		var item: Dictionary = DB.get_entry("items", worn.weapon_id)
		var off: Dictionary = DB.get_entry("items", worn.offhand_id)
		out[i] = {"weapon_type": item.get("weapon_type", ""), "basic": basic_skill_for(worn), "shield": off.get("item_type", "") == "shield",
			"block": float(off.get("block", 0.0)), "art": {"weapon": item.get("art", {}), "offhand": off.get("art", {})}}
	return out


## AI monster sheets ("sprite") are the default; when off, monsters use their optional
## "classic_sprite" / "classic_layers" (OpenGameArt / LPC) or plain coloured squares.
static var use_ai_monsters := true


static func from_monster(monster_id: String, level: int, off: Array = []) -> Dictionary:
	var m: Dictionary = DB.get_entry("monsters", monster_id)
	var layers: Array = m.get("layers", []) if use_ai_monsters else m.get("classic_layers", [])
	var msprite: Dictionary = m.get("sprite", {}) if use_ai_monsters else m.get("classic_sprite", {})
	var stats := StatCalculator.compute_stats(level, {}, m.get("stat_scaling", {}), 1, {}, float(m.get("hp_multiplier", 1.0)))
	var monster_name := Loc.name_of("monsters", monster_id)
	var slots := []
	# "skills": skill ids, or { "skill", "condition", "value", "target" } like a character's slot.
	for entry in m.get("skills", []):
		var rule: Dictionary = entry if entry is Dictionary else {"skill": entry}
		if off.has(rule.skill):
			continue
		slots.append({"skill": _named_skill(rule.skill), "level": 1, "condition": rule.get("condition", "always"),
			"value": float(rule.get("value", 0)), "target": rule.get("target", "nearest")})
	var out := {
		"name": Loc.t("unit.monster", {"name": monster_name, "level": level}), "monster_id": monster_id, "level": level,
		"label": monster_name.substr(0, 1), "color": m.get("color", "#c04040"),
		"sprite": Appearance.sort_layers(layers), "msprite": msprite,
		"element": m.get("element", "neutral"), "stats": stats, "hp": stats.hp, "max_hp": stats.hp,
		"weapon_type": "", "crit_bonus": 0.0,
		"basic": _attack_from(m.get("attack", {}), Loc.t("monsters.%s.attack" % monster_id)), "slots": slots,
		"flying": bool(m.get("flying", false)),
	}
	for key in ["boss", "rules", "mods"]:
		if m.has(key):
			out[key] = m[key].duplicate(true)
	# "passives": { name: { "rules", "mods" } }, always active unless the area switches one off.
	for id in m.get("passives", {}):
		if not off.has(id):
			for key in m.passives[id]:
				out[key] = out.get(key, []) + m.passives[id][key].duplicate(true)
	if m.has("move"):
		out.stats["move"] = int(m.move)
	return out


## "reach" skills (spears) go as far as the weapon: a pike with range 3 thrusts 3 tiles.
static func _with_weapon_reach(skill: Dictionary, item: Dictionary) -> Dictionary:
	if skill.get("reach", false):
		skill["range"] = [skill.range[0], maxi(int(skill.range[1]), int(item.get("attack", {}).get("range", [1, 1])[1]))]
	return skill


## Skill data plus its display name in the current language (the combat log shows it).
static func _named_skill(skill_id: String) -> Dictionary:
	var s := LearningSystem.skill_data(skill_id).duplicate()
	s["name"] = Loc.name_of("skills", skill_id)
	return s


## A battle sheet drawn without weapon ("grips" per frame) carries the equipped item's art along,
## so the view can draw that weapon in the hand. A sheet with "color_groups" carries the armour's
## art.recolor along, so the view can tint those colours (see SpriteRecolor). Off-hand items (offgrips)
## and hats / helmets ("headgrips", the head anchor) work like the weapon.
static func _with_gear(sheet: Dictionary, item: Dictionary, armor: Dictionary, offhand: Dictionary = {}, head: Dictionary = {}) -> Dictionary:
	var out := sheet
	if sheet.has("grips") and item.has("art"):
		out = out.duplicate()
		out["weapon"] = item.art
	if sheet.has("offgrips") and offhand.has("art"):
		out = out.duplicate()
		out["offhand"] = offhand.art
	# Hats stay equippable, but are only drawn while balance view/show_headgear is on
	# (off since 2026-12-22: hair and head shapes make them hard to place).
	if sheet.has("headgrips") and head.has("art") and DB.bal("view/show_headgear", false):
		out = out.duplicate()
		out["head"] = head.art
	var recolor: Dictionary = armor.get("art", {}).get("recolor", {})
	# Stand-in figures bring their own "recolor", which marks the class, and keep it.
	if sheet.has("color_groups") and not sheet.has("recolor") and not recolor.is_empty():
		out = out.duplicate()
		out["recolor"] = recolor
	return out

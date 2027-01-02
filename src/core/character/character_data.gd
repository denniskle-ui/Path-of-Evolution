class_name CharacterData
extends Resource
## Character module: one playable character. Holds state only; rules live in
## StatCalculator / LearningSystem. Saved as plain JSON via to_dict()/from_dict().

const DEFAULT_RACE := "human"

var id: String = ""
var display_name: String = ""
## data/races id; decides the figure (Appearance.alt_sprite).
var race_id: String = DEFAULT_RACE
## Look: body type ("male"/"female") and hair sprite layer ids. Outfit comes from the class, weapon from the item.
var body: String = "male"
var hair: Array = []
## Total character XP; level is derived (StatCalculator.character_level_info).
var xp: int = 0
var active_class_id: String = ""
## class_id -> total class XP.
var class_xp: Dictionary = {}
## Character affinity per stat, e.g. { "str": 0.82, "int": 1.10 }.
var affinity: Dictionary = {}
## skill_id -> { "learned": bool, "progress": int, "xp": int }
## progress = uses toward learning, xp = total skill XP (kept when a skill is fused away,
## so a relearned skill "remembers" its level).
var skills: Dictionary = {}
## What the character has done in battle (BattleLog.deeds): deed id -> count. Opens classes and teaches passives.
var deeds: Dictionary = {}
var weapon_id: String = ""
## Body armour (item id, "" = none). Its art.recolor tints the AI battle sheet (data/sprite_layers color_groups).
var armor_id: String = ""
## Off-hand item (shield, tome, quiver; "" = none). Two-handed weapons leave no hand free (item_categories "hands").
var offhand_id: String = ""
## Hat or helmet (head anchor on AI sheets).
var head_id: String = ""
## Further gear, not drawn on the figure: slot -> item id ("" or missing = none). Slots and the item
## types they take: GameState.SLOT_KEYS (hands, feet, ear1, ear2, neck, belt).
var gear: Dictionary = {}


## The fields above are the worn equipment set; the others rest here: number of the set -> loadout().
var other_sets: Dictionary = {}
## Number of the worn set, from 0.
var set_index: int = 0


## Every worn item id (empty slots left out).
func gear_ids() -> Array:
	return ids_of(loadout())


static func ids_of(set_of_gear: Dictionary) -> Array:
	var ids := ["weapon", "armor", "offhand", "head"].map(func(k): return set_of_gear.get(k, ""))
	ids.append_array(set_of_gear.get("gear", {}).values())
	return ids.filter(func(i): return String(i) != "")


## The worn set as plain data.
func loadout() -> Dictionary:
	return {"weapon": weapon_id, "armor": armor_id, "offhand": offhand_id, "head": head_id, "gear": gear.duplicate()}


func wear(set_of_gear: Dictionary) -> void:
	weapon_id = set_of_gear.get("weapon", "")
	armor_id = set_of_gear.get("armor", "")
	offhand_id = set_of_gear.get("offhand", "")
	head_id = set_of_gear.get("head", "")
	gear = set_of_gear.get("gear", {}).duplicate()


func set_at(index: int) -> Dictionary:
	return loadout() if index == set_index else other_sets.get(index, {})


func use_set(index: int) -> void:
	if index == set_index:
		return
	other_sets[set_index] = loadout()
	wear(other_sets.get(index, {}))
	other_sets.erase(index)
	set_index = index


## Copies of an item this character needs: one copy may be part of several sets.
func copies(item_id: String) -> int:
	var n := gear_ids().count(item_id)
	for s in other_sets.values():
		n = maxi(n, ids_of(s).count(item_id))
	return n


## Takes an item out of every set.
func give_up(item_id: String) -> void:
	for i in [set_index] + other_sets.keys():
		var s: Dictionary = set_at(i).duplicate(true)
		for key in ["weapon", "armor", "offhand", "head"]:
			if s.get(key, "") == item_id:
				s[key] = ""
		for key in s.get("gear", {}).keys():
			if s.gear[key] == item_id:
				s.gear.erase(key)
		if i == set_index:
			wear(s)
		else:
			other_sets[i] = s


## One copy has been worked on: its new id takes the place of the old one in every set.
func swap(item_id: String, new_id: String) -> void:
	for i in [set_index] + other_sets.keys():
		var s: Dictionary = set_at(i).duplicate(true)
		var spots: Array = ["weapon", "armor", "offhand", "head"].filter(func(k): return s.get(k, "") == item_id)
		if not spots.is_empty():
			s[spots[0]] = new_id
		else:
			var worn: Variant = s.get("gear", {}).find_key(item_id)
			if worn != null:
				s.gear[worn] = new_id
		if i == set_index:
			wear(s)
		else:
			other_sets[i] = s


## All that is decided at home (class, equipment, skills): what a team takes along on a hunt.
func plan() -> Dictionary:
	return {"class": active_class_id, "set": set_index, "worn": loadout(), "others": other_sets.duplicate(true), "slots": slots_by_class.duplicate(true),
		"basic": basic_slots.duplicate(true), "passives": passives.duplicate()}


## A plan from a save: keys come back as texts.
static func read_plan(d: Dictionary) -> Dictionary:
	var p := d.duplicate(true)
	p.set = int(p.set)
	p.others = {}
	for i in d.others:
		p.others[int(i)] = d.others[i].duplicate(true)
	return p


func follow_plan(p: Dictionary) -> void:
	active_class_id = p["class"]
	set_index = p["set"]
	other_sets = p.others.duplicate(true)
	wear(p.worn)
	slots_by_class = p.slots.duplicate(true)
	basic_slots = p.basic.duplicate(true)
	passives = p.passives.duplicate()
## Active slots per class (templates): class_id -> Array of
## { "skill": id, "condition": id, "value": number, "target": id }
var slots_by_class: Dictionary = {}
## Rule for the class's basic skill (the grey extra slot): class_id -> { "condition", "value", "target" }.
var basic_slots: Dictionary = {}
## Equipped passive skill ids.
var passives: Array = []
## Fusions chosen while the team was away (recipe ids); done as soon as it is home.
var planned_fusions: Array = []
var personality_trait_id: String = ""
## Up to 3 inherent effect ids (unlocked via inheritance, mutation, rare events). Later stage.
var inherent_ids: Array = []


func level() -> int:
	return StatCalculator.character_level_info(xp).level


func class_level(class_id: String = "") -> int:
	if class_id == "":
		class_id = active_class_id
	return StatCalculator.class_level_info(int(class_xp.get(class_id, 0))).level


func skill_state(skill_id: String) -> Dictionary:
	if not skills.has(skill_id):
		skills[skill_id] = {"learned": false, "progress": 0, "xp": 0}
	return skills[skill_id]


func is_learned(skill_id: String) -> bool:
	return skills.has(skill_id) and bool(skills[skill_id].get("learned", false))


## Learned at some time, even if a fusion has used it up since.
func knew(skill_id: String) -> bool:
	var s: Dictionary = skills.get(skill_id, {})
	return bool(s.get("learned", false)) or bool(s.get("once", false)) or int(s.get("xp", 0)) > 0


func active_slots() -> Array:
	if not slots_by_class.has(active_class_id):
		var defaults: Array = DB.get_entry("classes", active_class_id).get("default_slots", [])
		slots_by_class[active_class_id] = defaults.duplicate(true)
	return slots_by_class[active_class_id]


func basic_slot() -> Dictionary:
	return basic_slots.get(active_class_id, {"condition": "always", "value": 0, "target": "nearest"})


func to_dict() -> Dictionary:
	return {
		"id": id, "name": display_name, "race": race_id, "body": body, "hair": hair, "xp": xp, "class": active_class_id, "class_xp": class_xp,
		"affinity": affinity, "skills": skills, "deeds": deeds, "weapon": weapon_id, "armor": armor_id, "offhand": offhand_id, "head": head_id, "gear": gear, "set": set_index, "sets": other_sets, "fusions": planned_fusions, "slots_by_class": slots_by_class, "basic_slots": basic_slots,
		"passives": passives, "trait": personality_trait_id, "inherent": inherent_ids,
	}


static func from_dict(d: Dictionary) -> CharacterData:
	var c := CharacterData.new()
	c.id = d.get("id", "")
	var template := DB.get_entry("characters", c.id)
	# Characters from data/characters take name and look from there, so renames reach old saves.
	c.display_name = template.get("name", d.get("name", c.id))
	c.race_id = template.get("race", d.get("race", DEFAULT_RACE))
	c.body = template.get("body", d.get("body", "male"))
	c.hair = template.get("hair", d.get("hair", [])).duplicate()
	c.xp = int(d.get("xp", 0))
	c.active_class_id = d.get("class", "")
	c.affinity = d.get("affinity", {}).duplicate()
	c.weapon_id = d.get("weapon", "")
	# Saves from before body armour existed: start with the armour from data/characters.
	c.armor_id = d.get("armor", template.get("armor", ""))
	c.offhand_id = d.get("offhand", template.get("offhand", ""))
	c.head_id = d.get("head", template.get("head", ""))
	c.gear = d.get("gear", template.get("gear", {})).duplicate()
	c.set_index = int(d.get("set", 0))
	for i in d.get("sets", {}):
		c.other_sets[int(i)] = d.sets[i].duplicate(true)
	c.planned_fusions = d.get("fusions", []).duplicate()
	c.slots_by_class = d.get("slots_by_class", {}).duplicate(true)
	c.basic_slots = d.get("basic_slots", {}).duplicate(true)
	c.passives = d.get("passives", []).duplicate()
	c.personality_trait_id = d.get("trait", "")
	c.inherent_ids = d.get("inherent", []).duplicate()
	for class_id in d.get("class_xp", {}):
		c.class_xp[class_id] = int(d.class_xp[class_id])
	for skill_id in d.get("skills", {}):
		var s: Dictionary = d.skills[skill_id]
		c.skills[skill_id] = {"learned": bool(s.get("learned", false)), "progress": int(s.get("progress", 0)), "xp": int(s.get("xp", 0))}
		if s.get("once", false):
			c.skills[skill_id]["once"] = true
	for deed in d.get("deeds", {}):
		c.deeds[deed] = int(d.deeds[deed])
	return c

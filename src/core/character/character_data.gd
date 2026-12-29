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


## Every equipped item id (empty slots left out).
func gear_ids() -> Array:
	var ids := [weapon_id, armor_id, offhand_id, head_id]
	ids.append_array(gear.values())
	return ids.filter(func(i): return String(i) != "")
## Active slots per class (templates): class_id -> Array of
## { "skill": id, "condition": id, "value": number, "target": id }
var slots_by_class: Dictionary = {}
## Rule for the class's basic skill (the grey extra slot): class_id -> { "condition", "value", "target" }.
var basic_slots: Dictionary = {}
## Equipped passive skill ids.
var passives: Array = []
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
		"affinity": affinity, "skills": skills, "deeds": deeds, "weapon": weapon_id, "armor": armor_id, "offhand": offhand_id, "head": head_id, "gear": gear, "slots_by_class": slots_by_class, "basic_slots": basic_slots,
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

class_name RaceRules
## What a race allows (data/races). All fields are optional, a race without them follows its class:
## "offhand_types" replaces the class's off-hand types, "two_handed": false forbids two-handed weapons
## and classes that have nothing else. Item types can be reserved for races (item_categories "races").

const DEFAULT_RACE := "human"


static func race(c: CharacterData) -> Dictionary:
	return DB.get_entry("races", c.race_id)


static func offhand_types(c: CharacterData) -> Array:
	return race(c).get("offhand_types", DB.get_entry("classes", c.active_class_id).get("offhand_types", []))


static func can_use_item(c: CharacterData, item_id: String) -> bool:
	var races: Array = InventoryModel.category_value(item_id, "races", [])
	if not races.is_empty() and not races.has(c.race_id):
		return false
	return race(c).get("two_handed", true) or int(InventoryModel.category_value(item_id, "hands", 1)) < 2


## A class is closed if all its weapons need two hands or if it can't work without an off-hand item
## (class "auto_offhand", e.g. shield bearer) that the race can't hold.
static func can_take_class(c: CharacterData, class_id: String) -> bool:
	var r := race(c)
	var cls := DB.get_entry("classes", class_id)
	if not r.get("two_handed", true) and not cls.get("weapon_types", []).any(
			func(t): return int(DB.get_entry("item_categories", t).get("hands", 1)) < 2):
		return false
	if cls.get("auto_offhand", false) and r.has("offhand_types"):
		return cls.get("offhand_types", []).any(func(t): return r.offhand_types.has(t))
	return true

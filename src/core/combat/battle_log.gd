class_name BattleLog
extends RefCounted
## Output of the combat simulation. The presentation layer only replays this log,
## meta systems only read its summary (winner, usage, defeated). Keeps simulation and display separate.

var seed_value: int = 0
var events: Array[Dictionary] = []
var winner: String = "" # "a", "b" or "draw"
## char_id -> { "uses": { skill_id: n }, "crits": { weapon_type: n }, "deeds": { deed_id: n } }  (input for LearningSystem)
var usage: Dictionary = {}
## Defeated monsters: [{ monster_id, level }]  (input for XP and loot)
var defeated: Array = []
## Monsters robbed by a "steal" skill: [{ monster_id, level }]  (one item each from their loot table)
var stolen: Array = []


func add(turn: int, type: String, data: Dictionary = {}) -> void:
	var event := {"turn": turn, "type": type}
	event.merge(data)
	events.append(event)


func _usage_for(char_id: String) -> Dictionary:
	if not usage.has(char_id):
		usage[char_id] = {"uses": {}, "crits": {}, "deeds": {}}
	return usage[char_id]


func count_use(char_id: String, skill_id: String) -> void:
	var u := _usage_for(char_id)
	u.uses[skill_id] = int(u.uses.get(skill_id, 0)) + 1


func count_crit(char_id: String, weapon_type: String) -> void:
	var u := _usage_for(char_id)
	u.crits[weapon_type] = int(u.crits.get(weapon_type, 0)) + 1


## Deeds open classes (data/classes "requires") and teach passives ("learn": { "type": "deed" }).
func count_deed(char_id: String, deed: String) -> void:
	var u := _usage_for(char_id)
	u.deeds[deed] = int(u.deeds.get(deed, 0)) + 1


func to_dict() -> Dictionary:
	return {"seed": seed_value, "winner": winner, "events": events, "usage": usage, "defeated": defeated, "stolen": stolen}

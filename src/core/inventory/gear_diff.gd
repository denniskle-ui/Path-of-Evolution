class_name GearDiff
extends RefCounted
## What changes for a character with another item or another class. Pure calculation on copies.

const SHOWN := ["hp", "str", "int", "dex", "vit", "agi", "def", "res", "crit"]


static func values(c: CharacterData) -> Dictionary:
	var u := CombatantFactory.from_character(c)
	var out := {"crit": roundi(100.0 * StatCalculator.crit_chance(u.stats.dex, u.crit_bonus))}
	for s in SHOWN:
		if s != "crit":
			out[s] = roundi(u.stats[s])
	return out


## {"stats": [[key, before, after] of what changes], "learns": skills the new gear teaches and nobody
## needs to learn again, "stops": skills in slots that rest afterwards, "wakes": resting ones that work
## again, "worth": one number to sort by}.
static func between(now: CharacterData, then: CharacterData) -> Dictionary:
	var a := values(now)
	var b := values(then)
	var out := {"stats": [], "learns": [], "stops": [], "wakes": [], "worth": 0.0}
	var scaling: Dictionary = DB.get_entry("classes", then.active_class_id).get("stat_scaling", {})
	for s in SHOWN:
		if a[s] != b[s]:
			out.stats.append([s, a[s], b[s]])
			out.worth += (b[s] - a[s]) * float(scaling.get(s, 0.2 if s == "hp" else 0.5))
	var had := LearningSystem.granted_skill_ids(now)
	for s in LearningSystem.granted_skill_ids(then):
		if not had.has(s) and not then.is_learned(s) and not out.learns.has(s) and LearningSystem.fits_class(LearningSystem.skill_data(s), then.active_class_id):
			out.learns.append(s)
	for slot in now.active_slots():
		var id: String = slot.get("skill", "")
		if id != "":
			var before := LearningSystem.can_use(now, id)
			var after := LearningSystem.can_use(then, id)
			if before != after:
				out["stops" if before else "wakes"].append(id)
	out.worth += _strength(then) - _strength(now) + 4.0 * (out.learns.size() + out.wakes.size() - out.stops.size())
	return out


## Damage of the plain attack: weapons differ in it even with the same bonuses.
static func _strength(c: CharacterData) -> float:
	var basic := CombatantFactory.basic_skill_for(c)
	return StatCalculator.raw_damage(basic.scaling, 1, CombatantFactory.from_character(c).stats)

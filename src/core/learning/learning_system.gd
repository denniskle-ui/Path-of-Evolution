class_name LearningSystem
extends RefCounted
## Learning & fusion module: skill XP from item use, learning thresholds,
## skill levels and fusions. Rules only, operates on CharacterData.
## Stage 1 placeholder: interfaces only, logic follows once the rules are final.


## Called per combat use of a skill granted by an equipped item.
static func add_skill_use(_character: CharacterData, _skill_id: String, _efficiency: float = 1.0) -> void:
	pass # TODO: XP gain, learning threshold, level-ups. Offline uses lower efficiency.


## Returns the fusion recipe id for two skills and a class, or "" if none exists.
static func find_fusion(skill_a: String, skill_b: String, class_id: String) -> String:
	for recipe in DataRegistry.get_all("fusions"):
		var inputs: Array = recipe.get("inputs", [])
		if inputs.has(skill_a) and inputs.has(skill_b) and recipe.get("class_bound", "") == class_id:
			return recipe.id
	return ""

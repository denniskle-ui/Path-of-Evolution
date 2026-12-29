class_name StatCalculator
extends RefCounted
## Stat module: pure functions, no state. Everything that turns base values,
## affinity, class scaling and skill levels into final numbers lives here,
## so balancing has exactly one place to look. All constants come from data/balance.json.

const STATS: PackedStringArray = ["str", "int", "dex", "vit", "agi"]


static func cfg(path: String, default: Variant) -> Variant:
	return DB.bal(path, default)


## Base value of every stat at a character level (same gain for all stats).
static func base_stat(level: int) -> float:
	return float(cfg("character/base_stat_start", 10)) + float(cfg("character/base_stat_per_level", 2)) * (level - 1)


## Class level bonus on the class scaling: diminishing returns, no cap.
static func class_level_bonus(class_level: int) -> float:
	return float(cfg("class_level/bonus_factor", 0.05)) * log(float(maxi(class_level, 1)))


## Final stat = base(level) x affinity x class scaling x (1 + class level bonus) + flat bonus (equipment).
static func final_stat(base_value: float, affinity: float, class_scaling: float, class_bonus: float = 0.0, flat: float = 0.0) -> float:
	return base_value * affinity * class_scaling * (1.0 + class_bonus) + flat


## All stats plus derived values (hp, def, res, move).
static func compute_stats(level: int, affinity: Dictionary, scaling: Dictionary, class_level: int, flat_bonus: Dictionary, hp_multiplier: float = 1.0) -> Dictionary:
	var result := {}
	var base := base_stat(level)
	var bonus := class_level_bonus(class_level)
	for s in STATS:
		result[s] = final_stat(base, float(affinity.get(s, 1.0)), float(scaling.get(s, 1.0)), bonus, float(flat_bonus.get(s, 0.0)))
	result["hp"] = maxi(1, roundi((float(cfg("derived/hp_base", 20)) + result.vit * float(cfg("derived/hp_per_vit", 3))) * hp_multiplier))
	result["def"] = result.vit * float(cfg("derived/def_per_vit", 0.5))
	result["res"] = result.int * float(cfg("derived/res_per_int", 0.5))
	result["move"] = int(cfg("derived/move", 3))
	return result


## Skill multiplier, e.g. Hieb L1 = 110 %, L2 = 115 %.
static func skill_multiplier(scaling: Dictionary, skill_level: int) -> float:
	var base: float = scaling.get("base", 1.0)
	var per_level: float = scaling.get("per_level", 0.0)
	return base + per_level * maxi(skill_level - 1, 0)


## Raw damage before defense, element and crit.
static func raw_damage(scaling: Dictionary, skill_level: int, stats: Dictionary) -> float:
	var main: float = stats.get(scaling.get("stat", "str"), 0.0)
	var value := skill_multiplier(scaling, skill_level) * main
	if scaling.has("secondary_stat"):
		value += float(scaling.get("secondary_ratio", 0.0)) * float(stats.get(scaling.secondary_stat, 0.0))
	return value


static func defense_factor(defense: float) -> float:
	var k := float(cfg("combat/defense_constant", 100))
	return k / (k + maxf(defense, 0.0))


static func element_multiplier(attack_element: String, defend_element: String) -> float:
	var matrix: Dictionary = cfg("elements/matrix", {})
	return float(matrix.get(attack_element, {}).get(defend_element, 1.0))


## An attack element the defender is weak to ("weakest" skills); light if there is none.
static func weak_to(defend_element: String) -> String:
	var matrix: Dictionary = cfg("elements/matrix", {})
	for element: String in matrix:
		if float(matrix[element].get(defend_element, 1.0)) > 1.0:
			return element
	return "light"


## height_diff = attacker level - defender level (high ground helps, low ground hurts).
static func hit_chance(attacker_dex: float, defender_agi: float, height_diff: int = 0) -> float:
	var chance := float(cfg("combat/hit_base", 0.9)) + (attacker_dex - defender_agi) * float(cfg("combat/hit_per_point", 0.01))
	chance += height_diff * float(cfg("combat/hit_per_level", 0.05))
	return clampf(chance, float(cfg("combat/hit_min", 0.5)), float(cfg("combat/hit_max", 0.99)))


static func crit_chance(attacker_dex: float, bonus: float) -> float:
	return clampf(float(cfg("combat/crit_base", 0.05)) + attacker_dex * float(cfg("combat/crit_per_dex", 0.002)) + bonus, 0.0, 1.0)


## XP curve shared by character, class and skill levels:
## level 1 -> 2 needs `first`, every further level x `growth`.
static func xp_needed(level: int, first: float, growth: float) -> int:
	return maxi(1, roundi(first * pow(growth, level - 1)))


## Returns { level, into, needed } for a total XP amount.
static func level_info(total_xp: int, first: float, growth: float) -> Dictionary:
	var level := 1
	var rest := total_xp
	var need := xp_needed(level, first, growth)
	while rest >= need:
		rest -= need
		level += 1
		need = xp_needed(level, first, growth)
	return {"level": level, "into": rest, "needed": need}


static func character_level_info(xp: int) -> Dictionary:
	return level_info(xp, float(cfg("character/xp_first_level", 30)), float(cfg("character/xp_growth", 1.35)))


static func class_level_info(xp: int) -> Dictionary:
	return level_info(xp, float(cfg("class_level/xp_first_level", 20)), float(cfg("class_level/xp_growth", 1.3)))


static func skill_level_info(xp: int, skill_tier: String) -> Dictionary:
	var firsts: Dictionary = cfg("learning/skill_xp_first_level", {})
	return level_info(xp, float(firsts.get(skill_tier, 6)), float(cfg("learning/skill_xp_growth", 1.3)))

class_name StatCalculator
extends RefCounted
## Stat module: pure functions, no state. Everything that turns base values,
## affinity, class scaling and skill levels into final numbers lives here,
## so balancing has exactly one place to look.

const STATS: PackedStringArray = ["str", "int", "dex", "vit"]


## Placeholder: final stat = base * affinity * class scaling.
static func final_stat(base_value: float, affinity: float, class_scaling: float) -> float:
	return base_value * affinity * class_scaling


## Placeholder: skill multiplier, e.g. Hieb L1 = 110 %, L2 = 115 %.
static func skill_multiplier(scaling: Dictionary, skill_level: int) -> float:
	var base: float = scaling.get("base", 1.0)
	var per_level: float = scaling.get("per_level", 0.0)
	return base + per_level * maxi(skill_level - 1, 0)

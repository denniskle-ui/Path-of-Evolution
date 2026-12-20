class_name BattleRules
extends RefCounted
## Conditions and target patterns for the 5 active slots (Gambit-like).
## Each slot: { skill, condition, value, target }. Order of slots = priority.

const CONDITIONS: Array[Dictionary] = [
	{"id": "always", "label": "Immer", "has_value": false, "default": 0},
	{"id": "self_hp_below", "label": "Eigene LP < %", "has_value": true, "default": 50},
	{"id": "self_hp_above", "label": "Eigene LP > %", "has_value": true, "default": 90},
	{"id": "target_hp_below", "label": "Ziel-LP < %", "has_value": true, "default": 50},
	{"id": "target_hp_above", "label": "Ziel-LP > %", "has_value": true, "default": 50},
	{"id": "enemies_in_area", "label": "Gegner im Bereich ≥", "has_value": true, "default": 2},
]

const TARGETS: Array[Dictionary] = [
	{"id": "nearest", "label": "Nächster"},
	{"id": "lowest_hp", "label": "Wenigste LP"},
	{"id": "highest_hp", "label": "Meiste LP"},
	{"id": "most_in_area", "label": "Meiste im Bereich"},
]


static func condition_def(id: String) -> Dictionary:
	for c in CONDITIONS:
		if c.id == id:
			return c
	return CONDITIONS[0]


## Conditions that only look at the acting unit.
static func self_condition_ok(condition: String, value: float, unit: Dictionary) -> bool:
	var pct: float = 100.0 * unit.hp / unit.max_hp
	match condition:
		"self_hp_below":
			return pct < value
		"self_hp_above":
			return pct > value
	return true


## Conditions that look at a candidate target (and the area it would hit).
static func target_condition_ok(condition: String, value: float, target: Dictionary, hits_in_area: int) -> bool:
	var pct: float = 100.0 * target.hp / target.max_hp
	match condition:
		"target_hp_below":
			return pct < value
		"target_hp_above":
			return pct > value
		"enemies_in_area":
			return hits_in_area >= int(value)
	return true


## Tiles hit when aiming at `center`.
static func area_tiles(area: String, center: Vector2i) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = [center]
	match area:
		"square_3x3":
			tiles.clear()
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					tiles.append(center + Vector2i(dx, dy))
		"plus":
			tiles.append_array([center + Vector2i.LEFT, center + Vector2i.RIGHT, center + Vector2i.UP, center + Vector2i.DOWN])
	return tiles


static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

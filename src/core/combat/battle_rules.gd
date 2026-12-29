class_name BattleRules
extends RefCounted
## Conditions and target patterns for the 5 active slots (Gambit-like).
## Each slot: { skill, condition, value, target }. Order of slots = priority.
## Labels: data/i18n keys "cond.<id>" and "target.<id>".

const CONDITIONS: Array[Dictionary] = [
	{"id": "always", "has_value": false, "default": 0},
	{"id": "self_hp_below", "has_value": true, "default": 50},
	{"id": "self_hp_above", "has_value": true, "default": 90},
	{"id": "target_hp_below", "has_value": true, "default": 50},
	{"id": "target_hp_above", "has_value": true, "default": 50},
	{"id": "enemies_in_area", "has_value": true, "default": 2},
]

const TARGETS: Array[Dictionary] = [
	{"id": "nearest"},
	{"id": "lowest_hp"},
	{"id": "highest_hp"},
	{"id": "most_in_area"},
	{"id": "farthest"},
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


## Conditions that look at a candidate target (and the area it would hit). For support skills the
## targets are allies, so "target_hp_below" means a wounded ally.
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
		"diamond_2", "diamond_3":
			var r := 2 if area == "diamond_2" else 3
			tiles.clear()
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if absi(dx) + absi(dy) <= r:
						tiles.append(center + Vector2i(dx, dy))
		"plus":
			tiles.append_array([center + Vector2i.LEFT, center + Vector2i.RIGHT, center + Vector2i.UP, center + Vector2i.DOWN])
	return tiles


## Three tiles side by side: the target and the tiles left and right of it, seen from the user.
static func sweep_tiles(from: Vector2i, target: Vector2i) -> Array[Vector2i]:
	var d := target - from
	var side := Vector2i.DOWN if absi(d.x) >= absi(d.y) else Vector2i.RIGHT
	return [target, target + side, target - side]


## Straight line of `length` tiles from the user through `target` (spear thrusts). Only the target's
## tile while the two are not in one row or column.
static func line_tiles(from: Vector2i, target: Vector2i, length: int) -> Array[Vector2i]:
	var d := target - from
	if d == Vector2i.ZERO or (d.x != 0 and d.y != 0):
		return [target]
	var tiles: Array[Vector2i] = []
	for i in range(1, maxi(length, distance(from, target)) + 1):
		tiles.append(from + d.sign() * i)
	return tiles


static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

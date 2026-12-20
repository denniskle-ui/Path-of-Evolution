class_name DB
extends RefCounted
## Static access to the game data for core scripts.
## Core code uses DB instead of the DataRegistry autoload name, so it also compiles
## in headless tests (`godot -s`), where autoload names are not known at compile time.

static var registry: Node = null


static func _reg() -> Node:
	if registry == null:
		registry = load("res://src/core/data/data_registry.gd").new()
		registry.reload()
	return registry


static func get_entry(category: String, id: String) -> Dictionary:
	return _reg().get_entry(category, id)


static func has_entry(category: String, id: String) -> bool:
	return _reg().has_entry(category, id)


static func get_all(category: String) -> Array:
	return _reg().get_all(category)


## Value from data/balance.json by path, e.g. DB.bal("combat/crit_base", 0.05).
static func bal(path: String, default: Variant = null) -> Variant:
	return _reg().bal(path, default)

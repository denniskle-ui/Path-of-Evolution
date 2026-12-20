extends SceneTree
## Headless checks, run in CI:
##   godot --headless --path . -s res://tests/run_tests.gd
## Exits with code 1 if anything fails.

var _failures: PackedStringArray = []


func _initialize() -> void:
	# Autoloads are not ready yet in _initialize; run on the first frame.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var registry: Node = root.get_node("DataRegistry")
	_check(registry.errors.is_empty(), "data loads without errors: %s" % ", ".join(registry.errors))
	for category in registry.CATEGORIES:
		_check(registry.count(category) > 0, "category '%s' has entries" % category)
	_check_references(registry)
	_check_combat()
	_check_stats()

	if _failures.is_empty():
		print("All checks passed.")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _check_references(registry: Node) -> void:
	for recipe in registry.get_all("fusions"):
		for input_id in recipe.get("inputs", []):
			_check(registry.has_entry("skills", input_id), "fusion '%s': unknown input skill '%s'" % [recipe.id, input_id])
		var class_id: String = recipe.get("class_bound", "")
		_check(class_id == "" or registry.has_entry("classes", class_id), "fusion '%s': unknown class '%s'" % [recipe.id, class_id])
	for item in registry.get_all("items"):
		for skill_id in item.get("teaches", []):
			_check(registry.has_entry("skills", skill_id), "item '%s': unknown skill '%s'" % [item.id, skill_id])


func _check_combat() -> void:
	var sim := CombatSimulator.new()
	var a := sim.simulate([], [], 42).to_dict()
	var b := sim.simulate([], [], 42).to_dict()
	_check(a == b, "combat simulation is deterministic for the same seed")
	_check(not a.events.is_empty(), "combat simulation produces a log")


func _check_stats() -> void:
	var mult := StatCalculator.skill_multiplier({"base": 1.10, "per_level": 0.05}, 2)
	_check(is_equal_approx(mult, 1.15), "skill level 2 multiplier is 115%%, got %s" % mult)

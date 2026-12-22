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
	_check_i18n(registry)
	_check_combat()
	_check_stats()
	_check_learning()
	_check_game_state()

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
		_check(registry.has_entry("skills", recipe.get("result", "")), "fusion '%s': unknown result skill" % recipe.id)
		_check(registry.has_entry("classes", recipe.get("class", "")), "fusion '%s': unknown class" % recipe.id)
	for item in registry.get_all("items"):
		for skill_id in item.get("teaches", []):
			_check(registry.has_entry("skills", skill_id), "item '%s': unknown skill '%s'" % [item.id, skill_id])
	for item in registry.get_all("items"):
		_check(InventoryModel.path_of(item.id).size() == 3, "item '%s': type must sit under group > subgroup > type in data/item_categories" % item.id)
	for cat in registry.get_all("item_categories"):
		var parent := String(cat.get("parent", ""))
		_check(parent == "" or registry.has_entry("item_categories", parent), "item category '%s': unknown parent" % cat.id)
	for m in registry.get_all("monsters"):
		for drop in m.get("loot", []):
			_check(registry.has_entry("items", drop.get("item", "")), "monster '%s': unknown loot item" % m.id)
	for area in registry.get_all("areas"):
		for e in area.get("encounters", []):
			for monster_id in e.get("monsters", []):
				_check(registry.has_entry("monsters", monster_id), "area '%s': unknown monster '%s'" % [area.id, monster_id])
	for cls in registry.get_all("classes"):
		for slot in cls.get("default_slots", []):
			_check(registry.has_entry("skills", slot.get("skill", "")), "class '%s': unknown default slot skill" % cls.id)
	for d in registry.get_all("characters"):
		_check(registry.has_entry("classes", d.get("class", "")), "character '%s': unknown class" % d.id)
		_check(registry.has_entry("items", d.get("weapon", "")), "character '%s': unknown weapon" % d.id)
		_check(int(registry.bal("new_game/inventory", {}).get(d.get("weapon", ""), 0)) > 0, "character '%s': start weapon missing in new_game/inventory" % d.id)


## Every text key exists in English and German, and every named data entry has a name.
func _check_i18n(registry: Node) -> void:
	var keys := {}
	for entry in registry.get_all("i18n"):
		keys[entry.id] = true
		for lang in Loc.LANGUAGES:
			_check(String(entry.get(lang.code, "")) != "", "i18n '%s': missing %s text" % [entry.id, lang.code])
	for category in ["classes", "skills", "items", "monsters", "areas", "traits", "inherent", "item_categories", "formations"]:
		for entry in registry.get_all(category):
			_check(keys.has("%s.%s" % [category, entry.id]), "i18n: no name for %s '%s'" % [category, entry.id])
			_check(not entry.has("name"), "%s '%s': names belong in data/i18n, not in the data file" % [category, entry.id])
	for m in registry.get_all("monsters"):
		_check(keys.has("monsters.%s.attack" % m.id), "i18n: no attack name for monster '%s'" % m.id)
	for r in registry.get_all("fusions"):
		_check(r.get("hint", "") == "" or keys.has(r.hint), "fusion '%s': unknown hint key" % r.id)
	for cd in BattleRules.CONDITIONS:
		_check(keys.has("cond." + cd.id), "i18n: no label for condition '%s'" % cd.id)
	for t in BattleRules.TARGETS:
		_check(keys.has("target." + t.id), "i18n: no label for target '%s'" % t.id)
	for s in StatCalculator.STATS:
		_check(keys.has("stat." + s), "i18n: no label for stat '%s'" % s)
	# Keys used in code: every Loc.t("...") / Loc.msg("...") literal must exist.
	for path in _gd_files("res://src"):
		var text := FileAccess.get_file_as_string(path)
		var rx := RegEx.create_from_string("Loc\\.(?:t|msg)\\(\"([a-z0-9_.]+)\"\\s*[,)]")
		for m in rx.search_all(text):
			_check(keys.has(m.get_string(1)), "%s: unknown text key '%s'" % [path, m.get_string(1)])
	Loc.set_language("de")
	_check(Loc.name_of("classes", "warrior") == "Krieger", "German class name")
	_check(Loc.t("msg.level_up", {"name": "Aron", "level": 3}) == "Aron erreicht Stufe 3", "placeholders are filled")
	Loc.set_language("en")
	_check(Loc.name_of("classes", "warrior") == "Warrior", "English class name")


func _gd_files(dir: String) -> Array:
	var result := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			result.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		result.append_array(_gd_files(dir.path_join(d)))
	return result


func _make_char(class_id: String, weapon: String) -> CharacterData:
	var c := CharacterData.new()
	c.id = "test_" + class_id
	c.display_name = "Test"
	c.active_class_id = class_id
	c.weapon_id = weapon
	return c


func _check_combat() -> void:
	var team_a := [CombatantFactory.from_character(_make_char("warrior", "old_sword")),
		CombatantFactory.from_character(_make_char("mage", "burnt_wand")),
		CombatantFactory.from_character(_make_char("archer", "normal_bow"))]
	var team_b := [CombatantFactory.from_monster("slime", 1), CombatantFactory.from_monster("wolf", 1),
		CombatantFactory.from_monster("goblin_archer", 1)]
	var sim := CombatSimulator.new()
	var a := sim.simulate(team_a, team_b, 42).to_dict()
	var b := CombatSimulator.new().simulate(team_a, team_b, 42).to_dict()
	_check(str(a) == str(b), "combat simulation is deterministic for the same seed")
	_check(a.winner in ["a", "b", "draw"], "combat has a result")
	_check(a.events.any(func(e): return e.type == "damage"), "combat deals damage")
	_check(not a.usage.is_empty(), "combat records skill usage")
	var wins := 0
	for i in 20:
		if CombatSimulator.new().simulate(team_a, team_b, 1000 + i).winner == "a":
			wins += 1
	print("Level-1 team vs 3 level-1 monsters: %d/20 wins" % wins)
	_check(wins >= 10, "fresh team wins most starter fights (%d/20)" % wins)
	_check_flying()
	_check_battle_map()
	_check_formations()
	CombatantFactory.use_ai_monsters = false
	_check(CombatantFactory.from_monster("slime", 1).msprite.get("sheet", "") == "slime", "classic monster look when AI monsters are off")
	CombatantFactory.use_ai_monsters = true
	_check(CombatantFactory.from_monster("slime", 1).msprite.get("sheet", "") == "ai_slime", "AI monster look by default")


## Monsters with "flying" pass over other units when moving; walkers are blocked.
func _check_flying() -> void:
	for flying in [false, true]:
		var sim := CombatSimulator.new()
		sim._log = BattleLog.new()
		sim._w = 8
		sim._h = 1
		sim._map = BattleMap.new()
		for x in 8:
			sim._map.cells[Vector2i(x, 0)] = true
		var mover := {"uid": 0, "pos": Vector2i(0, 0), "alive": true, "stats": {"move": 3}, "flying": flying}
		var blocker := {"uid": 1, "pos": Vector2i(1, 0), "alive": true}
		sim._units = [mover, blocker]
		sim._move_into_range(mover, Vector2i(6, 0), 1, 1)
		var want := Vector2i(3, 0) if flying else Vector2i(0, 0)
		_check(mover.pos == want, "flying=%s: unit moves to %s (got %s)" % [flying, want, mover.pos])


## Rolled battle maps: same seed = same map, a free path from start to start, free start zones,
## no sealed pockets, and no unit ever walks onto an obstacle.
func _check_battle_map() -> void:
	var a := BattleMap.for_area("green_forest", 7)
	_check(str(a.to_dict()) == str(BattleMap.for_area("green_forest", 7).to_dict()), "battle map is deterministic per seed")
	var ok := true
	var count := 0
	var hills := 0
	var raised := 0
	var layouts := {}
	var pads_ok := true
	var narrow := false
	for s in 40:
		var m := BattleMap.for_area("green_forest", 500 + s)
		count += m.obstacles.size()
		ok = ok and m.path.has(m.start_left[0]) and m.path.has(m.start_right[0])
		ok = ok and not m.inside(m.path[0] + Vector2i(-1, 0)) and not m.inside(m.path[-1] + Vector2i(1, 0))
		ok = ok and m.obstacles.size() >= 1 and m.start_left.size() >= 6 and m.start_right.size() >= 6
		for i in range(1, m.path.size()):
			ok = ok and BattleRules.distance(m.path[i - 1], m.path[i]) == 1
		for cell in m.obstacles:
			ok = ok and not m.path.has(cell) and not m.start_zone(cell)
		ok = ok and m._free_tiles_connected()
		for i in range(1, m.path.size()):
			ok = ok and absi(m.level(m.path[i]) - m.level(m.path[i - 1])) <= 1
		raised += 1 if (m.start_left + m.start_right).all(func(c): return m.level(c) == 0) else 0
		hills += 1 if m.heights.keys().any(func(c): return m.inside(c) and m.level(c) > 0) else 0
		layouts[m.layout] = true
		# Deployment pads: full 6x6 rectangles, flat, free, far enough apart.
		for pad in [m.pad_left, m.pad_right]:
			pads_ok = pads_ok and pad.size == Vector2i(6, 6)
			for y in range(pad.position.y, pad.end.y):
				for x in range(pad.position.x, pad.end.x):
					var c := Vector2i(x, y)
					pads_ok = pads_ok and m.inside(c) and m.level(c) == 0 and not m.obstacles.has(c) and m.start_zone(c)
		pads_ok = pads_ok and m.pad_right.position.x - m.pad_left.end.x >= 8
		pads_ok = pads_ok and m.deploy_cell("a", 0, 0) == Vector2i(5, m.pad_left.position.y) and m.deploy_cell("b", 0, 5) == Vector2i(m.pad_right.position.x, m.pad_right.end.y - 1)
		if m.layout == "narrows":
			var cols := {}
			for c in m.cells:
				cols[c.x] = int(cols.get(c.x, 0)) + 1
			narrow = narrow or cols.values().min() <= 5
	_check(pads_ok, "forest maps: 6x6 deployment pads on both sides, flat, without obstacles, 8+ columns apart")
	_check(narrow, "narrows layout has a pass of 5 rows or fewer")
	_check(ok, "forest maps: connected path edge to edge (max 1 level per step), free start zones, no sealed pockets by height rules (avg %.1f obstacles)" % (count / 40.0))
	_check(hills >= 15 and raised == 40, "forest maps have hills (%d/40) and flat start zones" % hills)
	_check(layouts.size() >= 3, "several forest layouts appear (%s)" % ", ".join(layouts.keys()))
	var team_a := [CombatantFactory.from_character(_make_char("warrior", "old_sword")),
		CombatantFactory.from_character(_make_char("archer", "normal_bow"))]
	var team_b := [CombatantFactory.from_monster("spider", 1), CombatantFactory.from_monster("crow", 1)]
	var clean := true
	for s in 10:
		var log := CombatSimulator.new().simulate(team_a, team_b, 900 + s, "green_forest").to_dict()
		var obstacles: Dictionary = log.events[0].map.obstacles
		for e in log.events:
			if e.type == "move" and obstacles.has(e.to):
				clean = false
	_check(clean, "no unit ends a move on an obstacle")


## Formations: units start on their slots on the pad, mirrored for the right team; bonus
## effects reach only the player team.
func _check_formations() -> void:
	var m := BattleMap.for_area("green_forest", 77)
	var d := Formation.cells(m, "a", "diamond", 3)
	var c := m.deploy_cell("a", 0, 2)
	_check(d == [c, c + Vector2i(-1, -1), c + Vector2i(-1, 1)], "diamond: front, then left and right one row back (%s)" % [d])
	var s4: Dictionary = DB.get_entry("formations", "diamond").slots[3]
	_check(int(s4.rank) == 2 and int(s4.file) == 0, "diamond: 4th place two rows behind the front")
	_check(Formation.cells(m, "a", "diamond", 5).size() == 4, "diamond holds 4 units")
	_check(Formation.cells(m, "a", "diamond", 4)[3] == c + Vector2i(-2, 0), "diamond: 4th unit two rows behind the front")
	_check(Formation.cells(m, "a", "triangle", 5) == d, "triangle: 3 places, front then left and right behind")
	var b := Formation.cells(m, "b", "column", 3)
	var cb := m.deploy_cell("b", 0, 2)
	_check(b == [cb, cb + Vector2i(1, 0), cb + Vector2i(2, 0)], "column on the right side runs away from the enemy (%s)" % [b])
	var line := Formation.cells(m, "b", "line_across", 3)
	_check(line[1] == cb + Vector2i(0, 1), "right team's left is +y (mirrored)")
	var team_a := [CombatantFactory.from_character(_make_char("warrior", "old_sword")),
		CombatantFactory.from_character(_make_char("archer", "normal_bow"))]
	var team_b := [CombatantFactory.from_monster("spider", 1), CombatantFactory.from_monster("crow", 1)]
	var log := CombatSimulator.new().simulate(team_a, team_b, 4242, "green_forest", "column", "line_across").to_dict()
	var start: Dictionary = log.events[0]
	var a_pos: Array = start.units.filter(func(u): return u.team == "a").map(func(u): return u.pos)
	var bm := BattleMap.for_area("green_forest", 4242)
	_check(a_pos == Formation.cells(bm, "a", "column", 2), "battle starts with the team in its formation")
	var u := {"stats": {"def": 10, "hp": 50}, "hp": 50, "max_hp": 50}
	Formation.apply(u, [{"stat": "def", "pct": 20}, {"stat": "hp", "add": 5}, {"kind": "later"}])
	_check(u.stats.def == 12 and u.max_hp == 55 and u.formation_effects.size() == 1, "formation bonus effects apply to stats (%s)" % [u])


func _check_stats() -> void:
	var mult := StatCalculator.skill_multiplier({"base": 1.10, "per_level": 0.05}, 2)
	_check(is_equal_approx(mult, 1.15), "skill level 2 multiplier is 115%%, got %s" % mult)
	var info := StatCalculator.level_info(15, 10, 1.5)
	_check(info.level == 2 and info.into == 5 and info.needed == 15, "xp curve: %s" % info)
	_check(is_equal_approx(StatCalculator.element_multiplier("fire", "wind"), 1.25), "fire beats wind")
	_check(is_equal_approx(StatCalculator.element_multiplier("fire", "water"), 0.75), "water resists fire")


func _check_learning() -> void:
	var c := _make_char("mage", "burnt_wand")
	_check(LearningSystem.can_use(c, "fireball"), "wand grants Feuerball before it is learned")
	_check(not c.is_learned("fireball"), "Feuerball not learned yet")
	LearningSystem.apply_usage(c, {"uses": {"fireball": 10}})
	_check(c.is_learned("fireball"), "Feuerball learned after 10 uses")
	LearningSystem.apply_usage(c, {"uses": {"fireball": 20}})
	var fb_level := LearningSystem.skill_level(c, "fireball")
	_check(fb_level > 1, "Feuerball levels up with use")
	# Warrior: learn Hieb, then fuse.
	c.active_class_id = "warrior"
	c.weapon_id = "old_sword"
	_check(LearningSystem.can_use(c, "fireball"), "learned Feuerball is universal")
	_check(LearningSystem.available_fusions(c).is_empty(), "no fusion without Hieb")
	LearningSystem.apply_usage(c, {"uses": {"slash": 10}})
	LearningSystem.apply_usage(c, {"uses": {"slash": 10}})
	var fusions := LearningSystem.available_fusions(c)
	_check(fusions.size() == 1 and fusions[0].result == "fire_slash", "Hieb + Feuerball fusion available for Krieger")
	var xp_sum := int(c.skill_state("slash").xp) + int(c.skill_state("fireball").xp)
	LearningSystem.fuse(c, fusions[0].id)
	_check(c.is_learned("fire_slash"), "Feuerhieb learned by fusion")
	_check(not c.is_learned("slash") and not c.is_learned("fireball"), "fusion consumes both base skills")
	_check(int(c.skill_state("fire_slash").xp) == roundi(int(c.skill_state("slash").xp) * 0.5) + roundi(int(c.skill_state("fireball").xp) * 0.5), "fusion inherits 50%% XP of both (sum %d)" % xp_sum)
	_check(LearningSystem.can_use(c, "fire_slash"), "Krieger can use Feuerhieb")
	c.active_class_id = "archer"
	c.weapon_id = "normal_bow"
	_check(not LearningSystem.can_use(c, "fire_slash"), "Feuerhieb is bound to Krieger")
	# Relearn remembers level.
	c.active_class_id = "mage"
	c.weapon_id = "burnt_wand"
	LearningSystem.apply_usage(c, {"uses": {"fireball": 10}})
	_check(c.is_learned("fireball") and LearningSystem.skill_level(c, "fireball") == fb_level, "relearned Feuerball remembers its level")
	# Passive via crits.
	var a := _make_char("archer", "crooked_bow")
	LearningSystem.apply_usage(a, {"crits": {"bow": 8}})
	_check(a.is_learned("precision") and a.passives.has("precision"), "Präzision learned via 8 bow crits and auto-equipped")


func _check_inventory(gs: Node) -> void:
	var slots: Array = InventoryModel.build_slots(gs.inventory, gs.equipped_map())
	_check(slots.size() == 3, "start inventory fills 3 slots")
	_check(slots.all(func(s): return s.equipped_by != ""), "start weapons are marked as equipped")
	_check(InventoryModel.filter_slots(slots, "bow").size() == 1, "type filter finds the bow")
	_check(InventoryModel.filter_slots(slots, "items").is_empty(), "group filter Items is empty at start")
	_check(gs.add_item("sample_potion", 150) == 150, "potions are added")
	_check(InventoryModel.slots_for("sample_potion", 150) == 2, "150 potions stack into 2 slots")
	_check(gs.add_item("sample_iron_sword", 2) == 2, "swords are added")
	slots = InventoryModel.build_slots(gs.inventory, gs.equipped_map())
	_check(slots.size() == 7, "3 weapons + 2 potion stacks + 2 swords = 7 slots (got %d)" % slots.size())
	var order := slots.map(func(sl): return InventoryModel.type_of(sl.item))
	_check(order == ["one_hand_sword", "one_hand_sword", "one_hand_sword", "rod", "bow", "potion", "potion"], "grid is sorted by category: %s" % [order])
	_check(InventoryModel.filter_slots(slots, "consumable").size() == 2, "subgroup filter")
	_check(InventoryModel.count_by_category(slots).get("equipment", 0) == 5, "category counts")
	var free: int = InventoryModel.capacity() - InventoryModel.slots_used(gs.inventory)
	_check(gs.add_item("sample_ring", free + 5) == free, "inventory stops at its slot capacity")
	_check(gs.add_item("sample_potion", 1) == 1, "a stack with room still takes one more")
	gs.remove_sample_items()
	_check(gs.inventory.size() == 3, "test items are removed again")
	_check(gs.add_sample_items() > 0, "test items can be added")


func _check_game_state() -> void:
	var gs: Node = root.get_node("GameState")
	gs.new_game(7)
	_check_inventory(gs)
	gs.new_game(7)
	gs.set_language("de")
	_check(String(JSON.parse_string(FileAccess.get_file_as_string(gs.SAVE_PATH)).get("language", "")) == "de", "language is stored in the save")
	gs.set_language("en")
	_check(gs.roster.size() == 3, "new game has 3 characters")
	var r: Dictionary = gs.run_battle()
	_check(r.log.winner != "", "a hunt produces a result")
	_check(not r.messages.is_empty(), "a hunt produces messages")
	for m in r.messages:
		_check(Loc.format_msg(m) != m.key, "message '%s' is translated" % m.key)
	var mira = gs.roster[1]
	gs.switch_class(mira, "warrior")
	_check(mira.weapon_id == "", "mage wand is unequipped when switching to Krieger (sword in use)")
	gs.switch_class(mira, "mage")
	gs.equip(mira, "burnt_wand")
	_check(mira.weapon_id == "burnt_wand", "wand can be re-equipped")
	gs.new_game(7)

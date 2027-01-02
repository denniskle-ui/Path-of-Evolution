extends SceneTree
## Lets a player without any skill play for a while and prints how fast everything goes:
##   HOME=/tmp/measure godot --headless --path . -s res://tools/measure_progress.gd -- <fights> <seed>
## Use a HOME of its own, otherwise the script writes over your saved game.
## The player hunts in the hardest area for the team's level, steps back after a defeat, wears what it finds,
## and buys a weapon with a new skill as soon as the old one has nothing left to teach.

var gs: Node


func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var fights := int(args[0]) if args.size() > 0 else 200
	gs = root.get_node("GameState")
	gs.new_game(int(args[1]) if args.size() > 1 else 1)
	gs.houses["shop"] = 1
	var areas: Array = gs.DataRegistry.get_all("areas") if "DataRegistry" in gs else root.get_node("DataRegistry").get_all("areas")
	areas.sort_custom(func(a, b): return a.level_range[0] < b.level_range[0])
	var gear_start := _gear()
	var bought := 0
	var back := 0
	var fought := 0
	var killed := 0
	var lost := {}
	var held := {}
	var level_at := {}
	var class_at := {}
	var skill_at := []
	var next_report := 25
	print("fights monsters level class-level learned(from equipment) skill-level gear gold area")
	while fought < fights:
		for t in gs.teams:
			t.erase("recovery")
		var level: int = gs.members().map(func(c): return c.level()).min()
		var fit := areas.filter(func(a): return int(a.level_range[0]) <= level)
		var area: Dictionary = fit[maxi(0, fit.size() - 1 - back)]
		gs.area_id = area.id
		gs.start_expedition()
		var trip: Dictionary = gs.trips[area.id]
		var n := 0
		while not trip.exp.over and n < 30 and fought < fights:
			var before: int = gs.known_monsters.values().reduce(func(a, b): return a + b, 0)
			gs.next_stretch(area.id)
			n += 1
			fought += 1
			killed += gs.known_monsters.values().reduce(func(a, b): return a + b, 0) - before
			var m: Array = gs.members()
			for c in m:
				if not level_at.has(c.level()):
					level_at[c.level()] = killed
				if not class_at.has(c.class_level()):
					class_at[c.class_level()] = killed
			var learned: int = _learned(m)
			while skill_at.size() < learned:
				skill_at.append(killed)
			if fought >= next_report:
				next_report *= 2
				var top: int = m.map(func(c): return c.skills.keys().map(func(s): return LearningSystem.skill_level(c, s)).max()).max()
				print("%d %d %s %s %d %d %d %d %s" % [fought, killed, m.map(func(c): return c.level()), m.map(func(c): return c.class_level()), learned, top, _gear() - gear_start - bought, gs.gold, area.id])
		held[area.id] = held.get(area.id, 0) + n
		if trip.exp.over:
			lost[area.id] = lost.get(area.id, 0) + 1
			back = mini(back + 1, 2)
		else:
			back = maxi(back - 1, 0)
		gs.come_home(area.id)
		for c in gs.members():
			bought += _outfit(c)
	print("level reached after monsters: ", level_at)
	print("class level reached after monsters: ", class_at)
	print("skills from equipment learned after monsters: ", skill_at)
	print("fights per area: ", held, " defeats: ", lost)
	quit()


func _learned(team: Array) -> int:
	return team.reduce(func(sum, c): return sum + c.skills.keys().filter(func(s): return c.is_learned(s) and LearningSystem.skill_data(s).get("learn", {}).get("type", "") == "use").size(), 0)


func _gear() -> int:
	return gs.inventory.keys().filter(ItemForge.is_equipment).reduce(func(sum, id): return sum + int(gs.inventory[id]), 0)


func _worth(id: String) -> float:
	return DB.get_entry("items", id).get("stat_bonus", {}).values().reduce(func(a, b): return a + b, 0.0)


## Returns how many pieces were bought.
func _outfit(c: CharacterData) -> int:
	for slot in ["armor", "offhand", "head", "hands", "feet"]:
		for id in gs.equippable_items(c, slot):
			if gs.free_count(id) > 0 and _worth(id) > _worth(gs.worn_in(c, slot)):
				gs.equip(c, id, slot)
	var fresh := func(id): return DB.get_entry("items", id).get("teaches", []).any(func(s): return not c.is_learned(s) and LearningSystem.fits_class(LearningSystem.skill_data(s), c.active_class_id))
	if fresh.call(c.weapon_id):
		return 0
	var types: Array = DB.get_entry("classes", c.active_class_id).weapon_types
	for id in gs.inventory.keys():
		if gs.free_count(id) > 0 and types.has(DB.get_entry("items", id).get("weapon_type", "")) and fresh.call(id):
			gs.equip(c, id, "weapon")
			return 0
	for id in ShopModel.stock(1):
		if types.has(DB.get_entry("items", id).get("weapon_type", "")) and fresh.call(id) and gs.buy_item(id):
			gs.equip(c, id, "weapon")
			return 1
	return 0

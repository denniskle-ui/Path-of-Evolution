extends SceneTree
## Headless checks, run in CI:
##   godot --headless --path . -s res://tests/run_tests.gd
## Exits with code 1 if anything fails.

## Stages of a market place (TownMarket.LAST, which cannot be named before the autoloads are there).
const MARKET_LAST := 3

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
	_check_expedition()
	_check_bosses()
	_check_hunt_warnings()
	_check_archive()
	_check_comparison()
	_check_trips()
	_check_secrets()
	_check_signs()
	_check_town(registry)
	_check_town_pictures()
	_check_monster_sheets(registry)
	_check_sounds(registry)
	_check_interiors(registry)
	_check_shared_houses()
	_check_houses(root.get_node("GameState"))
	_check_shop(root.get_node("GameState"))
	_check_quests(root.get_node("GameState"))
	_check_crafts(root.get_node("GameState"))
	_check_loot()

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
	for item in registry.get_all("items"):
		var art: Dictionary = item.get("art", {})
		for key in ["sprite", "icon"]:
			if art.has(key):
				_check(ResourceLoader.exists(art[key]), "item '%s': art %s missing: %s" % [item.id, key, art[key]])
		if art.has("drawn"):
			_check(ResourceLoader.exists(art.drawn.sprite), "item '%s': drawn bow image missing" % item.id)
	for m in registry.get_all("monsters"):
		for drop in m.get("loot", []):
			_check(registry.has_entry("items", drop.get("item", "")), "monster '%s': unknown loot item" % m.id)
	for area in registry.get_all("areas"):
		for m in area.get("explore", {}).get("monsters", []):
			_check(registry.has_entry("monsters", m[0]), "area '%s': unknown monster '%s'" % [area.id, m[0]])
		for e in area.get("encounters", []):
			for monster_id in e.get("monsters", []):
				_check(registry.has_entry("monsters", monster_id), "area '%s': unknown monster '%s'" % [area.id, monster_id])
	for cls in registry.get_all("classes"):
		for slot in cls.get("default_slots", []):
			_check(registry.has_entry("skills", slot.get("skill", "")), "class '%s': unknown default slot skill" % cls.id)
		var basic: Dictionary = registry.get_entry("skills", cls.get("basic_skill", ""))
		_check(basic.get("kind", "") == "basic" and int(basic.get("cooldown", 0)) == 0, "class '%s': needs a basic skill without cooldown" % cls.id)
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
	for category in ["classes", "skills", "items", "monsters", "areas", "traits", "inherent", "item_categories", "formations", "races"]:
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


## Rooms behind the doors: a picture and a depth picture per stage, guests reach both doors.
func _check_interiors(registry: Node) -> void:
	for house in registry.get_all("interiors"):
		var houses: Array = registry.get_entry("town", "home").buildings.map(func(b): return b.id)
		_check(house.id in houses, "interior '%s': no such building" % house.id)
		_check(Loc.t("keeper." + house.keeper) != "keeper." + house.keeper, "interior '%s': the keeper has no name" % house.id)
		for i in 2:
			_check(Loc.t("keeper.%s.%d" % [house.keeper, i]) != "keeper.%s.%d" % [house.keeper, i], "interior '%s': the keeper has nothing to say" % house.id)
		for file in ["%s.png", "%s_portrait.png"]:
			_check(ResourceLoader.exists("res://assets/town/keepers/" + file % house.keeper), "interior '%s': no picture of the keeper" % house.id)
		for a in house.actions:
			_check(load("res://src/presentation/town/talk_window.gd").ICONS.has(a) and Loc.t("ui.talk." + a) != "ui.talk." + a, "interior '%s': unknown action '%s'" % [house.id, a])
		for o in house.get("options", []):
			_check(Loc.t("dish." + o.id) != "dish." + o.id, "interior '%s': no name for '%s'" % [house.id, o.id])
			_check(int(o.stage) <= house.costs.size(), "interior '%s': unknown stage of '%s'" % [house.id, o.id])
		if house.get("outside", false):
			_check(registry.get_entry("town", "home").market.keepers.has(house.id), "interior '%s': no place at the market" % house.id)
			continue
		if registry.get_all("houses").any(func(h): return h.areas.has(house.id)):
			continue
		for i in house.stages.size():
			var name := "interior '%s', stage %d" % [house.id, i]
			var s: Dictionary = house.stages[i]
			for file in ["%s_%d", "%s_%d_depth"]:
				_check(ResourceLoader.exists("res://assets/town/interior/%s.png" % (file % [house.id, i])), name + ": no picture")
			for v in s.views:
				_check(s.views.size() == 1 or Loc.t("room." + v) != "room." + v, name + ": no name for room '%s'" % v)
			_check(s.keeper.is_empty() == (i == 0), name + ": a keeper from stage 1 on")
			var walk := TownWalk.new(s)
			for d in s.doors:
				_check(walk.nearest(Vector2(d[0], d[1])).distance_to(Vector2(d[0], d[1])) < 1.5, name + ": door is blocked")
			# Guests get from the door to every room.
			for v in s.views:
				var p := (Vector2(s.views[v][0], s.views[v][1]) + Vector2(0, 28) - Vector2(s.origin[0], s.origin[1])) / Vector2(16, 8)
				var at := Vector2(p.x + p.y, p.y - p.x) / 2.0
				_check(walk.nearest(at).distance_to(at) < 3.0, name + ": nobody can walk in room '%s'" % v)
				_check(not walk.path(Vector2(s.doors[0][0], s.doors[0][1]), at).is_empty(), name + ": no way to room '%s'" % v)


## Houses that several places share: every mix of stages is one house in which everybody gets everywhere.
func _check_shared_houses() -> void:
	for house in DB.get_all("houses"):
		_check(Loc.t("house." + house.id) != "house." + house.id, "house '%s' has no name" % house.id)
		var view: Control = load("res://src/presentation/town/house_view.gd").new()
		for id in house.names:
			_check(DB.has_entry("interiors", id) and house.areas[id].size() == DB.get_entry("interiors", id).costs.size() + 1, "house '%s': stages of '%s'" % [house.id, id])
			for i in range(1 if house.areas[id][0] == null else 0, house.areas[id].size()):
				for l in house.areas[id][i].layers:
					for file in [l.file, l.file + "_depth"]:
						_check(ResourceLoader.exists("res://assets/town/houses/%s.png" % file), "house '%s': no picture '%s'" % [house.id, file])
		for mix in [[1, 1, 1], [2, 2, 2], [3, 3, 3], [1, 3, 2], [3, 1, 1], [1, 1, 3]]:
			view.house = house
			view.stages.clear()
			for i in house.names.size():
				view.stages[house.names[i]] = mix[i]
			var walk := TownWalk.new({"grid": view.ways(), "cell": house.cell, "origin": [0, 0]})
			var name := "house '%s' %s" % [house.id, mix]
			for id in house.names:
				var s: Dictionary = view.part(id)
				_check(s.spots.size() >= int(s.guests) or s.guests == 0, name + ": a place for every guest in '%s'" % id)
				_check(int(s.seated) <= s.seats.size(), name + ": more seated guests than seats in '%s'" % id)
				for p in s.staff:
					_check(ResourceLoader.exists("res://assets/town/keepers/%s.png" % p.person) if p.has("person") else DB.has_entry("sprite_layers", p.sheet), name + ": unknown staff in '%s'" % id)
				for p in s.spots:
					var at := Vector2(p[0], p[1])
					_check(walk.nearest(at).distance_to(at) < 0.9, name + ": blocked place %s in '%s'" % [at, id])
					_check(not walk.path(Vector2(house.door[0], house.door[1]), at).is_empty(), name + ": no way from the door to %s in '%s'" % [at, id])
			_check(view.part("healer").beds.size() == 3 * mix[house.names.find("healer")] if house.areas.has("healer") else true, name + ": three beds per stage")
		for guest in view.SEATED:
			_check(ResourceLoader.exists("res://assets/town/guests/%s.png" % guest), "no picture of the guest '%s'" % guest)
		view.stages.clear()
		view.free()


## Houses are extended with gold and material, dishes strengthen the team for a hunt; both are saved.
func _check_houses(gs: Node) -> void:
	for house in DB.get_all("interiors"):
		_check(house.costs.size() == (house.stages.size() - 1 if house.has("stages") else MARKET_LAST), "interior '%s': a price for every stage" % house.id)
		for i in house.costs.size():
			_check(Loc.t("house.%s.%d" % [house.id, i + 1]) != "house.%s.%d" % [house.id, i + 1], "interior '%s': no text for stage %d" % [house.id, i + 1])
			_check((house.costs[i] == null) == (i < maxi(int(house.start_stage), 1 if gs.house_quest(house.id) != "" else 0)), "interior '%s': price of stage %d" % [house.id, i + 1])
			for id in (house.costs[i].items if house.costs[i] != null else {}):
				_check(DB.has_entry("items", id), "interior '%s': unknown material '%s'" % [house.id, id])
	var dropped := {}
	for m in DB.get_all("monsters"):
		for l in m.get("loot", []):
			dropped[l.item] = true
	for item in DB.get_all("items"):
		_check(not item.get("found_only", false) or dropped.has(item.id), "nobody drops '%s'" % item.id)
	gs.new_game(3)
	_check(gs.house_stage("healer") == 1 and gs.house_stage("smithy") == 0, "the houses at the start")
	gs.gold = 100000
	_check(not gs.extend_house("healer"), "no material, no extension")
	for id in gs.house_cost("healer").items:
		gs.inventory[id] = int(gs.house_cost("healer").items[id])
	gs.send_home()
	var before: int = gs.recovery_left()
	_check(gs.extend_house("healer") and gs.house_stage("healer") == 2 and not gs.inventory.has("slime_gel"), "extending takes the material")
	gs.send_home()
	_check(gs.recovery_left() < before, "a better house of healing is faster")
	gs.recovery = {}
	_check(not gs.cook("feast") and not gs.cook("mushroom_stew"), "no feast yet, no stew without mushrooms")
	gs.inventory["forest_mushroom"] = 3
	var plain: int = gs._team_units()[0].max_hp
	_check(gs.cook("mushroom_stew") and gs.meal.left == 1, "the cook makes a stew")
	gs.houses["healer"] = 3
	gs.save_game()
	gs.houses = {}
	gs.meal = {}
	gs.load_game()
	_check(gs.house_stage("healer") == 3 and gs.meal.get("id", "") == "mushroom_stew", "houses and dish are saved")
	gs.start_expedition()
	_check(gs._team_units()[0].max_hp > plain and gs.meal.is_empty(), "the stew gives more HP for one hunt")
	gs.start_expedition()
	_check(gs._team_units()[0].max_hp == plain, "afterwards it is gone")
	gs.new_game(7)


func _check_quests(gs: Node) -> void:
	for q in DB.get_all("quests"):
		for key in ["quests.%s", "quests.%s.desc", "quests.%s.thanks"]:
			_check(Loc.t(key % q.id) != key % q.id, "quest '%s': no text %s" % [q.id, key])
		_check(DB.has_entry("interiors", q.giver) and DB.has_entry("classes", q["class"]) and DB.has_entry("items", q.reward), "quest '%s': unknown giver, class or reward" % q.id)
		_check(DB.get_entry("classes", q["class"]).weapon_types.has(DB.get_entry("items", q.reward).weapon_type), "quest '%s': the class can use its reward" % q.id)
		_check(DB.get_entry("classes", q["class"]).requires.quest == q.id, "quest '%s' opens its class" % q.id)
		for f in q.get("finds", []):
			_check(DB.has_entry("areas", f.area) and Loc.name_of("quest_finds", f.id) != f.id, "quest '%s': find '%s'" % [q.id, f.id])
	gs.new_game(5)
	var log: QuestLog = gs.quests
	var aron: CharacterData = gs.roster[0]
	_check(gs.quests_at() == ["cook"] and gs.has_quest_mark("tavern"), "the game starts with the quest of the cook")
	gs.take_quest("cook")
	_check(not gs.has_quest_mark("tavern") and not gs.finish_quest("cook") and not ClassRules.is_unlocked(aron, "cook"), "nothing handed in, nothing opened")
	gs.inventory["forest_mushroom"] = 6
	gs.inventory["wolf_meat"] = 3
	_check(gs.has_quest_mark("tavern") and gs.finish_quest("cook"), "with mushrooms and meat the cook is content")
	_check(gs.inventory["forest_mushroom"] == 1 and gs.inventory.has("wooden_ladle") and ClassRules.is_unlocked(aron, "cook"), "the class cook is open, the ladle in the inventory")
	_check(gs.quests_at("guild") == ["smith"] and gs.quests_at("healer").is_empty(), "next quests follow, later ones stay hidden")
	gs.take_quest("smith")
	var rng := RandomNumberGenerator.new()
	_check(log.search("green_forest", rng, false, true).is_empty() and log.search("collapsed_shaft", rng, false, true).size() == 1, "the anvil lies in the shaft only")
	_check(gs.finish_quest("smith") and gs.house_stage("smithy") == 1, "the smithy opens")
	for id in ["leatherworker"]:
		gs.take_quest(id)
		log.finish(id)
	gs.take_quest("monster_breeder")
	gs.set_out()
	log.search("green_forest", rng, true, true)
	_check(not log.is_ready("monster_breeder", gs.free_count) and log.lose_escorts().size() == 1, "a beaten team loses the pup")
	log.search("green_forest", rng, true, true)
	gs.come_home()
	_check(log.is_ready("monster_breeder", gs.free_count), "safe in town the pup counts")
	gs.save_game()
	log.restore({})
	gs.load_game()
	_check(log.is_done("cook") and log.is_ready("monster_breeder", gs.free_count), "quests are saved")
	gs.new_game(7)


## Quality and gems of equipment, supplies of the houses, monster book.
func _check_crafts(gs: Node) -> void:
	for item in DB.get_all("items"):
		if ItemForge.is_equipment(item.id):
			var houses := DB.get_all("interiors").filter(func(h): return ItemForge.fits(h.id, item.id))
			_check(houses.size() == 1, "item '%s': exactly one craft improves it" % item.id)
			for q in 3:
				var a := ItemForge.make_id({"base": item.id, "quality": q, "extra": 0, "gems": []})
				var b := ItemForge.with(a, {"quality": q + 1})
				_check(ShopModel.price(b) >= ShopModel.price(a) and InventoryModel.path_of(b) == InventoryModel.path_of(item.id), "item '%s': better with quality %d" % [item.id, q + 1])
	for h in DB.get_all("interiors"):
		for list in [h.get("forge", {}).get("items", []), h.get("options", []).map(func(o): return o["items"])]:
			for need in list:
				for id in need:
					_check(DB.has_entry("items", id), "interior '%s': unknown material '%s'" % [h.id, id])
		for o in h.get("options", []):
			for r in o.get("rules", []):
				for act in r["do"]:
					_check(act["do"] != "summon" or DB.has_entry("minions", act.get("minion", "")), "interior '%s': unknown companion in '%s'" % [h.id, o.id])
	for item in DB.get_all("items"):
		for icon in [item.get("art", {}).get("icon", "")] + item.get("art", {}).get("icons", []):
			_check(icon == "" or ResourceLoader.exists(icon), "item '%s': missing picture %s" % [item.id, icon])
	_check(DB.get_entry("items", "iron_plate+3").art.icon != DB.get_entry("items", "iron_plate").art.icon and DB.get_entry("items", "iron_plate").art.icon == DB.get_entry("items", "iron_plate").art.icons[0], "armor looks different with every quality")
	var full := "old_sword+3x1:ruby,amber"
	_check(ItemForge.make_id(ItemForge.parse(full)) == full and ItemForge.places(full) == 3, "an improved item keeps what was done to it")
	_check(int(DB.get_entry("items", full).stat_bonus.str) == 2 + 3 + 5 and DB.has_entry("items", full) and not DB.has_entry("items", "no_sword+1"), "quality and gems add to the values")
	gs.new_game(9)
	gs.gold = 100000
	for id in ["scrap_iron", "bat_wing", "slime_gel"]:
		gs.inventory[id] = 200
	var aron: CharacterData = gs.roster.filter(func(c): return c.weapon_id == "old_sword")[0]
	_check(gs.upgrade_item("smithy", "old_sword", aron.id, 0.0) == "", "a closed smithy improves nothing")
	gs.houses["smithy"] = 1
	var before: int = gs.gold
	var str_before: int = CombatantFactory.from_character(aron).stats.str
	_check(gs.upgrade_item("smithy", "old_sword", aron.id, 0.999) == "fail" and aron.weapon_id == "old_sword" and gs.gold < before, "a failed try costs gold, the item stays")
	var chance: float = gs.upgrade_chance("smithy", "old_sword")
	_check(gs.upgrade_item("smithy", "old_sword", aron.id, 0.0) == "old_sword+1" and aron.weapon_id == "old_sword+1", "the worn sword is refined in place")
	_check(gs.upgrade_chance("smithy", "old_sword") < chance, "luck starts again after a success")
	_check(not gs.inventory.has("old_sword") and gs.inventory["old_sword+1"] == 1 and CombatantFactory.from_character(aron).stats.str > str_before, "it is the same copy and stronger")
	_check(gs.upgrade_item("smithy", "old_sword+1", aron.id, 0.0) == "" and gs.upgrade_item("tannery", "old_sword+1", aron.id, 0.0) == "", "stage and craft are the limit")
	_check(Loc.name_of("items", "old_sword+1") != Loc.name_of("items", "old_sword"), "the name tells the quality")
	gs.inventory["ruby"] = 1
	_check(gs.set_gem("old_sword+1", aron.id, "ruby") == "", "without the gem cutter no gems")
	gs.houses["workshop"] = 2
	gs.quests.finish("gem_cutter")
	_check(gs.set_gem("old_sword+1", aron.id, "ruby") == "old_sword+1:ruby" and gs.free_count("ruby") == 0, "the ruby is set")
	_check(gs.drill_item("old_sword+1:ruby", aron.id) == "old_sword+1x1:ruby" and gs.drill_item("old_sword+1x1:ruby", aron.id) == "", "stage 2 drills one place")
	gs.save_game()
	gs.load_game()
	aron = gs.character(aron.id)
	_check(aron.weapon_id == "old_sword+1x1:ruby" and gs.inventory.has(aron.weapon_id), "improved items are saved")
	_check(gs.take_gem(aron.weapon_id, aron.id, 0) == "old_sword+1x1" and gs.free_count("ruby") == 1, "the gem comes out unharmed")
	gs.inventory["spider_silk"] = 9
	_check(gs.prepare("workshop", "small_device") and gs.supplies.workshop.left == 1, "the workshop builds a device")
	gs.start_expedition()
	var units: Array = gs._team_units()
	_check(units[0].rules.any(func(r): return r["do"][0].get("minion", "") == "device") and not units[1].rules.any(func(r): return r["do"][0].get("minion", "") == "device"), "one device per team")
	_check(not gs.supplies.has("workshop"), "it lasts for one hunt")
	gs.houses["stable"] = 3
	gs.inventory["wolf_meat"] = 20
	for o in ["pup", "beast", "young_dragon"]:
		gs.supplies = {}
		_check(gs.prepare("stable", o), "the stable lends '%s'" % o)
		var lent: Array = gs._use_supplies()
		var sim := CombatSimulator.new()
		sim.simulate(gs._team_units(lent), [CombatantFactory.from_monster("goblin", 3), CombatantFactory.from_monster("goblin", 3)], 5, "green_forest", "triangle", "")
		_check(sim._units.any(func(u): return u.get("minion", false) and u.get("kind", "") == o), "'%s' fights along" % o)
	gs.known_monsters = {}
	gs.area_id = "green_forest"
	gs.come_home()
	gs.run_battle()
	_check(not gs.known_monsters.is_empty(), "beaten monsters are noted")
	gs.new_game(7)


## Equipment is rare however long a monster's list is; the other things roll on their own.
func _check_loot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for id in ["goblin_brute", "boar"]:
		var m: Dictionary = DB.get_entry("monsters", id)
		var gear := 0
		var herbs := 0
		for i in 4000:
			for item in Loot.roll(m, rng):
				if ItemForge.is_equipment(item):
					gear += 1
				elif item == "wild_herb" or item == "scrap_iron":
					herbs += 1
		_check(gear > 120 and gear < 240, "%s: about 4.5 %% leave equipment (got %d of 4000)" % [id, gear])
		_check(herbs > 400, "%s: materials fall as often as before (got %d)" % [id, herbs])
	var boss: Dictionary = DB.get_entry("monsters", "goblin_king")
	_check(Loot.gear_chance(boss) > 0.3, "bosses carry equipment far more often")
	var stolen := range(1000).map(func(_i): return Loot.steal(DB.get_entry("monsters", "goblin"), rng))
	_check(not stolen.has("") and stolen.filter(ItemForge.is_equipment).size() < 100, "a theft yields something, seldom equipment")


func _check_shop(gs: Node) -> void:
	_check(ShopModel.price("steel_sword") > ShopModel.price("old_sword"), "better swords cost more")
	_check(ShopModel.sell_price("steel_sword") < ShopModel.price("steel_sword"), "selling brings less than buying costs")
	_check(ShopModel.stock(0).is_empty() and ShopModel.stock(1).size() < ShopModel.stock(3).size(), "the shop offers more when it grows")
	for c in DB.get_all("classes").filter(func(k): return k.get("parents", []).is_empty()):
		_check(ShopModel.stock(1).any(func(id): return c.weapon_types.has(DB.get_entry("items", id).get("weapon_type", ""))), "the first shop sells a weapon for '%s'" % c.id)
	_check(ShopModel._first_weapons().all(func(id): return ShopModel.price(id) >= 100 and ShopModel.price(id) <= 200), "weapons for beginners cost 100 to 200 gold")
	_check(ShopModel.price("iron_cap") < ShopModel.price("crooked_bow") and ShopModel.price("green_robe") < ShopModel.price("old_sword"), "other equipment is a little cheaper")
	var listed := 0
	for g in ShopModel.groups(ShopModel.stock(3)):
		listed += g.items.size()
	_check(listed == ShopModel.stock(3).size(), "every item of the shop is in a group")
	var before: int = gs.gold
	gs.gold = ShopModel.price("steel_sword")
	var had: int = gs.free_count("steel_sword")
	_check(gs.buy_item("steel_sword") and gs.gold == 0 and gs.free_count("steel_sword") == had + 1, "buying takes the gold and brings the item")
	_check(not gs.buy_item("steel_sword"), "no gold, no item")
	_check(gs.sell_item("steel_sword") and gs.gold == ShopModel.sell_price("steel_sword") and gs.free_count("steel_sword") == had, "selling brings gold")
	gs.gold = 77
	gs.save_game()
	gs.gold = 0
	gs.load_game()
	_check(gs.gold == 77, "gold survives save and load")
	gs.gold = before


## Places, pieces and effects of data/sounds belong together and their files are there; music without an entry
## would be public without having been released.
func _check_sounds(registry: Node) -> void:
	var sounds: Array = registry.get_all("sounds")
	for s in sounds:
		match s.kind:
			"place":
				for key in ["piece", "like", "ambience"]:
					_check(s[key] == "" or registry.has_entry("sounds", s[key]), "sound of %s: unknown %s" % [s.id, key])
			"effect":
				for f in s.files:
					_check(ResourceLoader.exists("res://assets/sounds/" + f), "missing sound " + f)
			"piece":
				_check(ResourceLoader.exists("res://assets/music/" + s.file), "missing music " + s.file)
	for a in registry.get_all("areas"):
		_check(registry.has_entry("sounds", a.id), "area without an entry for its music: " + a.id)
	var listed := sounds.filter(func(s): return s.kind == "piece").map(func(s): return s.file)
	for f in (DirAccess.get_files_at("res://assets/music") if DirAccess.dir_exists_absolute("res://assets/music") else []):
		_check(f.ends_with(".import") or listed.has(f), "music that is not released: " + f)
	for s in registry.get_all("skills"):
		for id in load("res://src/presentation/sound/sound.gd").of_action(s.get("anim", ""), s.get("element", "")):
			_check(id == "" or registry.has_entry("sounds", id), "skill %s: unknown sound %s" % [s.id, id])


## Monster sheets hold every row their data names, drawn skill moves from the front and from behind.
func _check_monster_sheets(registry: Node) -> void:
	for m in registry.get_all("monsters"):
		var sprite: Dictionary = m.get("sprite", {})
		if not sprite.has("rows"):
			continue
		_check(sprite.rows.size() == sprite.frames.size() and sprite.rows.all(func(row): return sprite.frames.has(row)), "monster '%s': rows and frames differ" % m.id)
		if sprite.has("file"):
			var size := (load(sprite.file) as Texture2D).get_size()
			_check(size.y >= sprite.rows.size() * sprite.cell[1] and size.x >= sprite.frames.values().max() * sprite.cell[0], "monster '%s': sheet too small" % m.id)
		for s in m.get("skills", []):
			var skill: String = s if s is String else s.skill
			_check(sprite.frames.has(skill + "_front") == sprite.frames.has(skill + "_back"), "monster '%s': '%s' is drawn from one side only" % [m.id, skill])


## A second, lossy compression pass bleeds the festival colours into the paving.
func _check_town_pictures() -> void:
	var files := ["town_day", "town_evening"]
	for i in range(1, MARKET_LAST + 1):
		files += ["market/day_%d" % i, "market/evening_%d" % i]
	for file in files:
		var path := "res://assets/town/%s.webp" % file
		var source := Image.new()
		var texture := load(path) as Texture2D
		if not texture or source.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
			_check(false, "town: cannot load '%s' or its original" % path)
			continue
		_check(texture.get_image().get_data() == source.get_data(), "town: import '%s' losslessly" % path)


## Every place of the town has a name, a known tab and a door somebody can walk to.
func _check_town(registry: Node) -> void:
	for town in registry.get_all("town"):
		var walk := TownWalk.new(town)
		for b in town.buildings:
			_check(Loc.t("town." + b.id) != "town." + b.id, "town: no name for '%s'" % b.id)
			_check(b.get("opens", "") in ["", "team", "inventory", "hole"], "town '%s': unknown tab" % b.id)
			var d := Vector2(b.door[0], b.door[1])
			_check(walk.nearest(d).distance_to(d) < 2.0, "town '%s': nobody can reach the door" % b.id)
		var a := walk.nearest(Vector2(town.buildings[0].door[0], town.buildings[0].door[1]))
		for b in town.buildings:
			_check(not walk.path(a, Vector2(b.door[0], b.door[1])).is_empty(), "town: no way from the first building to '%s'" % b.id)
		var ends: Array = town.way_home.map(func(id): return town.buildings.filter(func(b): return b.id == id))
		_check(ends.all(func(e): return e.size() == 1), "town: unknown place on the way home")
		for id in town.walkers:
			_check(registry.get_entry("sprite_layers", id).has("battle_sheet"), "town: unknown figure '%s'" % id)
		for id in town.animals:
			_check(registry.has_entry("monsters", id), "town: unknown animal '%s'" % id)
		for part in town.outside:
			_check(DB.has_entry("interiors", part.id), "town: unknown house outside '%s'" % part.id)
			for kind in ["day.webp", "evening.webp", "depth.png"]:
				var file := "res://assets/town/outside/%s_%s" % [part.id, kind]
				_check(ResourceLoader.exists(file) and (load(file) as Texture2D).get_size() == Vector2(part.size[0] * (4 - part.first), part.size[1]), "town: picture of the house outside, " + file)
		for id in town.market.keepers:
			_check(DB.get_entry("interiors", id).get("outside", false) and town.market.keepers[id].size() == MARKET_LAST, "town: market place '%s'" % id)
		for i in range(1, MARKET_LAST + 1):
			for file in ["day_%d.webp", "evening_%d.webp", "depth_%d.png"]:
				_check(ResourceLoader.exists("res://assets/town/market/" + file % i), "town: no picture of the market, " + file % i)
		for v in town.vendors:
			_check(registry.get_entry("sprite_layers", v.sheet).has("battle_sheet"), "town: unknown seller '%s'" % v.sheet)
			_check(walk.nearest(Vector2(v.at[0], v.at[1])).distance_to(Vector2(v.at[0], v.at[1])) < 2.0, "town: seller '%s' stands far from every way" % v.sheet)
		var meadow := TownWalk.new(town.paddock)
		for r in town.paddock.rooms:
			var middle := Vector2(r[0] + r[1], r[2] + r[3]) / 2.0
			_check(meadow.nearest(middle).distance_to(middle) < 0.4, "paddock: nobody fits into the shed")
			_check(not meadow.path(meadow.random_point(), middle).is_empty(), "paddock: no way into the shed")
		for g in town.paddock.gates:
			_check(meadow.nearest(Vector2(g[0], g[1])).distance_to(Vector2(g[0], g[1])) < 0.6, "paddock: a gate is blocked")
		_check(int(town.flames.campfire) < town.flames.kinds.size(), "town: unknown kind of campfire")
		for f in town.flames.at:
			_check(int(f[0]) < town.flames.kinds.size(), "town: unknown kind of flame")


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
	_check_timeline()
	_check_turn_bar()
	_check_basic_skill()
	_check_monster_skills()
	_check_class_skills()
	_check_all_classes_fight()
	_check_new_classes()
	_check_follow_up_classes(root.get_node("GameState"))
	_check_flying()
	_check_battle_map()
	_check_formations()
	CombatantFactory.use_ai_monsters = false
	_check(CombatantFactory.from_monster("slime", 1).msprite.get("sheet", "") == "slime", "classic monster look when AI monsters are off")
	CombatantFactory.use_ai_monsters = true
	_check(CombatantFactory.from_monster("slime", 1).msprite.get("sheet", "") == "ai_slime", "AI monster look by default")


## The basic skill fills the turns in which no slot is ready, obeys its own condition, earns no
## XP and is changed by the weapon; its rule survives save and load.
func _check_basic_skill() -> void:
	var c := _make_char("warrior", "old_sword")
	var unit := CombatantFactory.from_character(c)
	_check(unit.basic.name == "Strike" and unit.basic.element == "neutral" and is_equal_approx(unit.basic.scaling.base, 0.7), "warrior's basic skill is a neutral 70 % strike")
	var foe := CombatantFactory.from_monster("slime", 1)
	foe.max_hp = 9999
	foe.hp = 9999
	var used := func(u: Dictionary) -> Array:
		return CombatSimulator.new().simulate([u], [foe], 7).events.filter(func(e): return e.type == "action" and e.uid == 0).map(func(e): return e.skill)
	var order: Array = used.call(unit)
	_check(order.slice(0, 5) == ["slash", "attack", "attack", "attack", "slash"], "strike fills Slash's 2 cooldown beats (got %s)" % [order])
	c.basic_slots["warrior"] = {"condition": "target_hp_below", "value": 0, "target": "nearest"}
	var strict := CharacterData.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	_check(strict.basic_slot().condition == "target_hp_below", "basic skill rule survives save and load")
	var log_skills: Array = used.call(CombatantFactory.from_character(strict))
	_check(log_skills.has("slash") and not log_skills.has("attack"), "basic skill is not used while its condition fails")
	_check(not LearningSystem.usable_skills(c, "active").has("basic_strike"), "basic skills can't be put into the 5 slots")
	c.weapon_id = "crystal_sword"
	var crystal: Dictionary = CombatantFactory.from_character(c).basic
	_check(crystal.element == "water" and crystal.scaling.base > 0.7, "weapons change element and strength of the basic skill")
	c.weapon_id = ""
	_check(CombatantFactory.from_character(c).basic.name == Loc.t("attack.unarmed"), "no weapon: punch instead of the basic skill")


## Every monster has one own skill with a cooldown, and the special skill fields do their work.
func _check_monster_skills() -> void:
	for m in DB.get_all("monsters"):
		var unit := CombatantFactory.from_monster(m.id, 1)
		_check(unit.slots.size() == (3 if m.has("boss") else 1), "monster '%s' has one own skill, a boss three" % m.id)
		for slot in unit.slots:
			var s: Dictionary = slot.skill
			_check(s.has("scaling") and int(s.get("cooldown", 0)) > 0, "monster '%s': skill needs scaling and a cooldown" % m.id)
			for key in ["projectile", "impact"]:
				_check(s.get(key, "") == "" or not DB.get_entry("effects", s[key]).is_empty(), "skill '%s': unknown %s" % [s.id, key])
			if s.has("status"):
				_check(Loc.name_of("status", s.status.id) != "status." + s.status.id, "status '%s' has a name" % s.status.id)
	var hero := CombatantFactory.from_character(_make_char("warrior", "old_sword"))
	hero.hp = 9999
	hero.max_hp = 9999
	var fight := func(monster_id: String, hp: int) -> Array:
		var mon := CombatantFactory.from_monster(monster_id, 1)
		mon.max_hp = 9999
		mon.hp = hp
		return CombatSimulator.new().simulate([hero], [mon], 11).events
	# An archer keeps his distance, so the wolf has to leap.
	var archer := CombatantFactory.from_character(_make_char("archer", "normal_bow"))
	archer.hp = 9999
	archer.max_hp = 9999
	var leaps := []
	for i in 5:
		var events: Array = CombatSimulator.new().simulate([archer], [CombatantFactory.from_monster("wolf", 1)], 20 + i).events
		var target_pos: Vector2i = events[0].units[0].pos
		for e in events:
			if e.type == "move" and e.uid == 0:
				target_pos = e.to
			elif e.type == "leap":
				leaps.append(BattleRules.distance(e.to, target_pos) == 1 and e.from != e.to)
	_check(not leaps.is_empty() and leaps.all(func(ok): return ok), "wolf leaps next to its target (%s)" % [leaps])
	var bat: Array = fight.call("bat", 5000)
	_check(bat.any(func(e): return e.type == "heal" and e.uid == 1), "bat heals itself by draining")
	_check(not fight.call("bat", 9999).slice(0, 12).any(func(e): return e.type == "action" and e.skill == "blood_drain"), "bat drains only when hurt")
	var goblin: Array = fight.call("goblin", 9999).filter(func(e): return e.type == "action" and e.skill == "double_smash")
	_check(goblin.size() >= 2 and not goblin[0].repeat and goblin[1].repeat and goblin[0].turn == goblin[1].turn, "goblin strikes twice in one action")
	var spider: Array = fight.call("spider", 9999)
	var first := spider.find_custom(func(e): return e.type == "status")
	var last := spider.find_custom(func(e): return e.type == "status_end")
	var ticks := spider.slice(first, last).filter(func(e): return e.type == "damage" and e.get("status", "") == "poison")
	_check(first > 0 and ticks.size() == 3, "poison ticks on 3 beats (got %d)" % ticks.size())
	# Passives are always on; an area can switch skills and passives off and set its own levels per monster.
	_check(fight.call("gill_mushroom", 9999).any(func(e): return e.type == "status" and e.uid == 0 and e.status == "poison"), "touching a gill mushroom poisons")
	_check(CombatantFactory.from_monster("boar", 1).get("mods", []).size() == 1, "the boar's run-up")
	var tame := CombatantFactory.from_monster("boar", 1, ["run_up", "boar_rush"])
	_check(tame.slots.is_empty() and not tame.has("mods"), "a boar without its skills")
	var rng := RandomNumberGenerator.new()
	var wood := {"level_range": [1, 3], "explore": {"group_size": [[4, 1]], "monsters": [["boar", 1, {"levels": [7, 8], "off": ["boar_rush"]}]]}}
	_check(Expedition.roll_group(wood, rng).all(func(u): return u.level in [7, 8] and u.slots.is_empty()), "own levels and skills in an area")
	# Mountains, coast and ember caves: every new monster uses its skill, the sailor gets up once, his hook pulls.
	var coast := func(id: String, hp: int) -> Array:
		var mon := CombatantFactory.from_monster(id, 6)
		mon.hp = hp
		mon.max_hp = 9999
		var foe := CombatantFactory.from_monster("goblin_archer", 6)
		foe.hp = 9999
		foe.max_hp = 9999
		return CombatSimulator.new().simulate([foe], [mon], 11).events
	for id in ["storm_ram", "stone_basilisk", "field_hippogriff", "cliff_harpy", "drowned", "gull", "rock_crab", "sand_crab", "angler_sahuagin", "ember_lizard", "fire_newt", "cave_newt", "tower_chimera", "puffer_sahuagin"]:
		var skill: String = CombatantFactory.from_monster(id, 6).slots[0].skill.id
		_check(coast.call(id, 9999).any(func(e): return e.type == "action" and e.get("skill", "") == skill), "%s uses %s" % [id, skill])
	_check(coast.call("drowned", 60).filter(func(e): return e.type == "rise").size() == 1, "a drowned sailor gets up again once")
	_check(coast.call("drowned", 9999).any(func(e): return e.type == "push" and e.uid == 0), "the boarding hook pulls")
	# Statuses change stats only while active and never below 0; the same one does not stack.
	var sim := CombatSimulator.new()
	sim._log = BattleLog.new()
	var u := {"uid": 0, "alive": true, "stats": {"move": 3, "def": 10, "str": 10}, "statuses": {}}
	var slow := {"scaling": {"stat": "str"}, "status": {"id": "slow", "rounds": 2, "stat": "move", "add": -2}}
	var caster := {"uid": 1, "stats": u.stats, "statuses": {}}
	sim._add_status(caster, slow, u)
	sim._add_status(caster, slow, u)
	_check(int(sim._stats(u).move) == 1, "slow takes 2 tiles, once")
	sim._units = [u]
	sim._time = 199.0
	sim._expire_statuses()
	_check(int(sim._stats(u).move) == 1, "slow still holds just before 2 beats are over")
	sim._time = 200.0
	sim._expire_statuses()
	_check(int(sim._stats(u).move) == 3 and u.statuses.is_empty(), "slow ends after 2 beats")


## Timeline: heavier skills mean a longer wait, faster units act more often (at most twice as often),
## cooldowns last the same time for everyone, master skills wind up and can be interrupted.
func _check_timeline() -> void:
	for s in DB.get_all("skills"):
		_check(not s.has("weight") or DB.bal("combat/timeline/weights/" + s.weight) != null, "skill '%s': unknown weight" % s.id)
	var fighter := func(agi: float, skill_changes: Dictionary = {}) -> Dictionary:
		var u := CombatantFactory.from_character(_make_char("warrior", "old_sword"))
		u.stats = u.stats.duplicate()
		u.stats.agi = agi
		u.stats.def = 1000000.0  # nobody falls
		u.hp = 9999
		u.max_hp = 9999
		u.slots = u.slots.duplicate(true)
		if skill_changes.is_empty():
			u.slots = []
		else:
			u.slots[0].skill.merge(skill_changes, true)
		return u
	var turns_of := func(events: Array, uid: int) -> Array:
		return events.filter(func(e): return e.type == "turn" and e.uid == uid)
	var ev: Array = CombatSimulator.new().simulate([fighter.call(100.0)], [fighter.call(1.0)], 3).events
	var ratio: float = float(turns_of.call(ev, 0).size()) / turns_of.call(ev, 1).size()
	_check(ratio > 1.9 and ratio < 2.1, "the fastest unit acts twice as often as the slowest (got %.2f)" % ratio)
	_check(ev.filter(func(e): return e.type == "beat").size() == 40, "one beat per 100 units of time")
	for e in ev:
		if e.type == "turn":
			_check(e.timeline[0].get("uid", -1) == e.uid, "the acting unit leads the timeline")
			_check(e.timeline.any(func(x): return x.has("beat")), "the timeline shows a beat")
			break
	var counts := {}
	for w in ["light", "medium", "heavy"]:
		ev = CombatSimulator.new().simulate([fighter.call(10.0, {"weight": w, "cooldown": 0})], [fighter.call(10.0)], 3).events
		counts[w] = turns_of.call(ev, 0).size()
	_check(counts.light > counts.medium and counts.medium > counts.heavy, "heavy skills mean fewer turns (got %s)" % [counts])
	# Cooldown 4: a fast unit does not get the skill back earlier than a slow one.
	for agi in [100.0, 1.0]:
		ev = CombatSimulator.new().simulate([fighter.call(agi, {"cooldown": 4})], [fighter.call(10.0)], 3).events
		var beats: Array = ev.filter(func(e): return e.type == "action" and e.uid == 0 and e.skill == "slash").map(func(e): return e.turn)
		_check(beats.size() > 2 and range(1, beats.size()).all(func(i): return beats[i] - beats[i - 1] >= 4), "cooldown counts in beats at agi %d (got %s)" % [agi, beats])
	# Wind-up: announced first, lands later; a hit above 20 % of max HP breaks it.
	var master := {"weight": "master", "cooldown": 4}
	ev = CombatSimulator.new().simulate([fighter.call(10.0, master)], [fighter.call(10.0)], 3).events
	var kinds: Array = ev.filter(func(e): return e.get("uid", -1) == 0 and (e.type == "windup" or (e.type == "action" and e.skill == "slash"))).map(func(e): return e.type)
	_check(kinds.size() >= 4 and kinds.slice(0, 4) == ["windup", "action", "windup", "action"], "master skills wind up before they land")
	_check(not ev.any(func(e): return e.type == "interrupt"), "small hits do not interrupt")
	var fragile: Dictionary = fighter.call(10.0, master)
	fragile.max_hp = 4
	fragile.hp = 4
	ev = CombatSimulator.new().simulate([fragile], [fighter.call(100.0)], 3).events
	_check(ev.any(func(e): return e.type == "interrupt" and e.uid == 0), "a hard hit interrupts the wind-up")


## The bar follows the last published schedule, including ties and effect ticks between turns.
func _check_turn_bar() -> void:
	var view: Control = load("res://src/presentation/battle/battle_view.gd").new()
	var bar: Control = load("res://src/presentation/battle/turn_bar.gd").new()
	bar.view = view
	for uid in 3:
		view.units[uid] = {"alive": true, "casting": ""}
	var advance := func(event: Dictionary):
		bar.on_event(event)
		view.apply_event(event)
	advance.call({"type": "turn", "turn": 1, "uid": 0, "timeline": [
		{"uid": 0, "at": 50.0}, {"uid": 1, "at": 50.0}, {"beat": 2, "at": 100.0}, {"uid": 2, "at": 125.0}]})
	_check(bar._pending().size() == 3 and bar._progress(view.timeline[1]) == 1.0, "tied unit is ready and the actor isn't queued")
	_check(bar.detail(1).contains("100%") and bar.detail(2).contains("40%"), "first wait starts at combat time zero")
	bar.on_event({"type": "move", "uid": 0})
	_check(bar.detail(0).contains(Loc.t("ui.order.moving")), "movement identifies the approaching unit")
	bar.on_event({"type": "wait", "uid": 0})
	_check(bar.detail(0).contains(Loc.t("ui.order.waiting")), "waiting replaces the movement caption")
	bar.on_event({"type": "action", "uid": 2, "skill_name": "Counter"})
	_check(bar.detail(2).contains("Counter") and bar._pending().back().uid == 2, "a counter doesn't consume a scheduled turn")
	view.units[0].casting = "Meteor"
	advance.call({"type": "beat", "turn": 2, "timeline": [
		{"uid": 2, "at": 125.0}, {"uid": 0, "at": 150.0, "casting": "Meteor"}, {"beat": 3, "at": 200.0}]})
	_check(bar._actor == -1 and bar._pending()[0].uid == 2, "an effect tick doesn't start the next unit early")
	_check(bar.detail(0).contains("50%") and bar._casting(view.timeline[1]), "cast readiness starts from the caster's last turn")
	view.units[2].alive = false
	_check(bar._pending().front().uid == 0 and bar.detail(2).is_empty(), "a defeated unit drops out immediately")
	bar.on_event({"type": "interrupt", "uid": 0})
	_check(bar._pending().size() == 1 and bar.detail(0).is_empty(), "an interrupted cast loses its old scheduled slot")
	bar.on_event({"type": "battle_end"})
	_check(bar._beat == 0 and bar._since.is_empty(), "the next fight starts without stale timing")
	bar.free()
	view.free()


## Every base skill can be learned from some item, by a class that may use it, and really fires.
func _check_class_skills() -> void:
	for s in DB.get_all("skills"):
		if s.get("kind", "") != "active" or s.get("skill_tier", "") != "base":
			continue
		var teachers: Array = DB.get_all("items").filter(func(i): return i.get("teaches", []).has(s.id))
		_check(not teachers.is_empty(), "skill '%s' is taught by an item" % s.id)
		for key in ["projectile", "impact"]:
			_check(s.get(key, "") == "" or not DB.get_entry("effects", s[key]).is_empty(), "skill '%s': unknown %s" % [s.id, key])
		for item in teachers:
			var bow: bool = item.get("item_type", "") == "quiver"
			var weapon: String = "normal_bow" if bow else item.id
			var weapon_type: String = DB.get_entry("items", weapon).get("weapon_type", "")
			if weapon_type == "":
				# taught by a shield
				var bearers: Array = DB.get_all("classes").filter(func(k): return k.get("offhand_types", []).has(item.item_type) and LearningSystem.fits_class(s, k.id))
				var need: Array = s.get("requires_weapon", [])
				weapon_type = (need[0] if not need.is_empty() else bearers[0].weapon_types[0]) if not bearers.is_empty() else ""
				weapon = _weapon_of(weapon_type)
			var fits: Array = DB.get_all("classes").filter(func(k): return k.weapon_types.has(weapon_type) and LearningSystem.fits_class(s, k.id))
			_check(not fits.is_empty(), "'%s' teaches '%s' to someone" % [item.id, s.id])
			if fits.is_empty():
				continue
			if s.has("needs") or s.get("others", false) or s.get("spread", false) or s.get("area", "") == "shadows":
				continue  # needs company or preparation, see _check_follow_up_classes
			var class_id: String = fits[0].id
			var c := _make_char(class_id, weapon)
			c.offhand_id = item.id if item.has("item_type") else (_offhand_of(s.requires_offhand[0]) if s.has("requires_offhand") else "")
			c.slots_by_class[class_id] = [{"skill": s.id, "condition": "always", "value": 0, "target": "nearest"}]
			var foe := CombatantFactory.from_monster("slime_blue" if s.id == "elemental_ward" else "goblin", 1)
			foe.max_hp = 9999
			foe.hp = 9999
			var log := CombatSimulator.new().simulate([CombatantFactory.from_character(c)], [foe], 5)
			_check(int(log.usage.get(c.id, {"uses": {}}).uses.get(s.id, 0)) > 0, "'%s' with %s is used in battle" % [s.id, item.id])


static func _weapon_of(type: String) -> String:
	for i in DB.get_all("items"):
		if i.get("weapon_type", "") == type and not i.get("sample", false):
			return i.id
	return ""


static func _offhand_of(type: String) -> String:
	for i in DB.get_all("items"):
		if i.get("item_type", "") == type and not i.get("sample", false):
			return i.id
	return ""


## Every class fights with its suggested skills, and every active skill (fusions too) goes off
## for someone who may use it. Prepared for picky ones: a helper, an ally, a weak and ill enemy.
func _check_all_classes_fight() -> void:
	var used := {}
	for cls in DB.get_all("classes"):
		var mine: Array = DB.get_all("skills").filter(func(s): return s.get("kind", "") == "active" and LearningSystem.bound_to(s).has(cls.id))
		var sets: Array = [cls.get("default_slots", []).map(func(x): return x.skill)]
		for s in mine:
			sets.append([s.id])
		for list in sets:
			if list.is_empty():
				continue
			var first: Dictionary = LearningSystem.skill_data(list[0])
			var need: Array = first.get("requires_weapon", [])
			var kinds: Array = cls.weapon_types.filter(func(w): return need.is_empty() or need.has(w))
			if kinds.is_empty():
				_check(false, "'%s' of '%s' fits none of its weapons" % [first.id, cls.id])
				continue
			var c := _make_char(cls.id, _weapon_of(kinds[0]))
			c.xp = 4000
			var off: Array = first.get("requires_offhand", [])
			var hold: Array = cls.get("offhand_types", []).filter(func(o): return off.is_empty() or off.has(o))
			_check(off.is_empty() or not hold.is_empty(), "'%s' of '%s' fits none of its off-hands" % [first.id, cls.id])
			c.offhand_id = _offhand_of(hold[0]) if not hold.is_empty() else ""
			for id in list:
				c.skill_state(id).learned = true
			c.slots_by_class[cls.id] = list.map(func(id): return {"skill": id, "condition": "always", "value": 0, "target": "nearest"})
			var foes: Array = []
			for m in ["goblin", "wolf", "bat"]:
				var foe := CombatantFactory.from_monster(m, 5)
				foe.max_hp = 9000
				foe.hp = 3000
				foes.append(foe)
			var sim := CombatSimulator.new()
			var log := sim.simulate([CombatantFactory.from_character(c), CombatantFactory.from_character(_make_char("healer", "old_staff"))], foes, 5)
			for id in log.usage.get(c.id, {"uses": {}}).uses:
				used[id] = true
			for id in list:
				if not used.has(id) and list.size() == 1 and not LearningSystem.skill_data(id).has("needs") and not LearningSystem.skill_data(id).has("others") and not LearningSystem.skill_data(id).has("delay"):
					_check(false, "'%s' of '%s' never goes off" % [id, cls.id])


## Follow-up classes: conditions, one skill book per family, traits and the new skill effects.
func _check_follow_up_classes(gs: Node) -> void:
	for cls in DB.get_all("classes"):
		for p in cls.get("parents", []):
			_check(DB.has_entry("classes", p) and int(cls.requires.classes.get(p, 0)) > 0, "class '%s': parent '%s' with a level" % [cls.id, p])
		for s in cls.get("requires", {}).get("skills", []):
			_check(DB.has_entry("skills", s), "class '%s': unknown required skill '%s'" % [cls.id, s])
		if cls.has("trait"):
			_check(Loc.desc_of("class_traits", cls.trait) != "", "class '%s': trait without text" % cls.id)
		if cls.get("requires", {}).has("deed"):
			_check(Loc.t("deed." + cls.requires.deed.id) != "deed." + cls.requires.deed.id, "class '%s': deed without text" % cls.id)
	gs.new_game(7)
	var c: CharacterData = gs.roster[0]
	gs.switch_class(c, "greatswordsman")
	_check(c.active_class_id == "warrior", "a locked class cannot be chosen")
	c.class_xp["warrior"] = 130
	_check(c.class_level("warrior") == 5, "130 class XP are level 5")
	LearningSystem.apply_usage(c, {"uses": {"slash": LearningSystem.uses_needed(LearningSystem.skill_data("slash"))}, "deeds": {"one_hit": 9}})
	_check(not ClassRules.is_unlocked(c, "greatswordsman"), "one deed is still missing")
	LearningSystem.apply_usage(c, {"deeds": {"one_hit": 1}})
	c.skill_state("slash").learned = false
	_check(ClassRules.is_unlocked(c, "greatswordsman"), "level, skill (used up since) and deed open the class")
	var saved := CharacterData.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	_check(ClassRules.is_unlocked(saved, "greatswordsman"), "deeds are saved")
	gs.add_item("claymore", 1, false)
	gs.switch_class(c, "greatswordsman")
	_check(c.active_class_id == "greatswordsman" and c.weapon_id == "claymore" and LearningSystem.can_use(c, "great_swing"), "the new class takes the claymore")
	var plain := _make_char("warrior", "claymore")
	_check(not LearningSystem.can_use(plain, "great_swing"), "a warrior does not learn the great swing")
	var knight := _make_char("knight", "old_sword")
	for s in ["slash", "fireball"]:
		knight.skill_state(s).learned = true
	_check(LearningSystem.available_fusions(knight).any(func(r): return r.result == "fire_slash"), "a knight knows the warrior's fusions")
	LearningSystem.apply_usage(knight, {"deeds": {"ally_hit_beside": 15}})
	_check(knight.is_learned("role_model") and knight.passives.has("role_model"), "a passive learned by deeds")
	gs.new_game(7)

	var foe := func(hp: int, id := "goblin") -> Dictionary:
		var m := CombatantFactory.from_monster(id, 1)
		m.hp = hp
		m.max_hp = hp
		return m
	var use := func(class_id: String, weapon: String, skills: Array, foes: Array, level := 1) -> Array:
		var who := _make_char(class_id, weapon)
		who.xp = 0 if level == 1 else 4000
		var slots := []
		for s in skills:
			who.skill_state(s).learned = true
			slots.append({"skill": s, "condition": "always", "value": 0, "target": "nearest"})
		who.slots_by_class[class_id] = slots
		var u := CombatantFactory.from_character(who)
		u.max_hp = 5000
		u.hp = 5000
		return [CombatSimulator.new().simulate([u], foes, 5), who.id]
	var deeds := func(r: Array) -> Dictionary: return r[0].usage.get(r[1], {"deeds": {}}).deeds
	var has := func(r: Array, status: String) -> bool: return r[0].events.any(func(e): return e.type == "status" and e.status == status)
	var r: Array = use.call("mage", "burnt_wand", ["fireball", "water_orb", "lightning_bolt"], [foe.call(5000)])
	_check(int(deeds.call(r).get("three_elements", 0)) == 1 and has.call(r, "wet"), "three elements on one enemy count once per fight")
	r = use.call("warrior", "old_sword", ["slash"], [foe.call(1)])
	_check(int(deeds.call(r).get("one_hit", 0)) == 1 and int(deeds.call(r).get("clean_win", 0)) == 1, "defeated with one hit, nobody fell")
	r = use.call("greatswordsman", "claymore", ["shield_breaker"], [foe.call(800), foe.call(800), foe.call(800)])
	_check(int(deeds.call(r).get("strike_two", 0)) > 0, "the wide blade hits a second enemy")
	r = use.call("arcane_archer", "rune_bow", ["arcane_volley"], [foe.call(900), foe.call(900), foe.call(900)])
	var volley: Array = r[0].events.filter(func(e): return e.type == "action" and e.skill == "arcane_volley")
	_check(volley.any(func(e): return e.repeat) and volley.all(func(e): return e.tiles.size() == 1), "the volley picks several targets")
	r = use.call("arcane_archer", "rune_bow", ["banishing_arrow"], [foe.call(900)])
	_check(has.call(r, "banished"), "the banishing arrow silences")
	r = use.call("blood_mage", "blood_staff", ["blood_lance"], [foe.call(5000)])
	_check(r[0].events.any(func(e): return e.type == "damage" and e.uid == 0 and e.amount == 300) and r[0].events.any(func(e): return e.type == "damage" and e.uid == 0 and e.amount == 500),
		"the blood lance costs HP, and more on cooldown")
	r = use.call("spellblade", "rune_rapier", ["fireball", "elemental_blade"], [foe.call(5000)])
	_check(r[0].events.any(func(e): return e.type == "action" and e.skill == "elemental_blade" and e.element == "fire"), "the blade takes on the fire of the last spell")
	r = use.call("elementalist", "prism_staff", ["water_orb", "elemental_ray"], [foe.call(5000)])
	_check(r[0].events.any(func(e): return e.type == "action" and e.skill == "elemental_ray" and e.element == "water"), "the ray repeats the last element")
	# second group
	r = use.call("duelist", "bramble_rapier", ["mercy_thrust", "wound_of_honor"], [foe.call(5000)])
	_check(has.call(r, "opening") and has.call(r, "bleeding"), "thrusts open gaps and bleed")
	_check(r[0].events.any(func(e): return e.type == "damage" and e.get("status", "") == "bleeding"), "bleeding costs HP")
	r = use.call("duelist", "duelist_rapier", ["challenge"], [foe.call(5000), foe.call(5000)])
	_check(has.call(r, "taunted") and has.call(r, "dueling"), "a duel binds both")
	r = use.call("dragoon", "winged_spear", ["sky_dive"], [foe.call(5000)])
	_check(has.call(r, "airborne") and int(deeds.call(r).get("landing", 0)) > 0, "the dragoon stays in the air after a jump")
	r = use.call("dragoon", "long_pike", ["spear_whirl"], [foe.call(5000), foe.call(5000)])
	_check(r[0].events.any(func(e): return e.type == "push"), "the whirl pushes back")
	r = use.call("monk", "prayer_wraps", ["prayer_blow"], [foe.call(5000)])
	_check(r[0].events.any(func(e): return e.type == "heal" and e.uid == 0), "hits heal the monk")
	r = use.call("poisoner", "mercury_flask", ["contagion", "poison_brew", "blood_poison", "numbing_poison"], [foe.call(5000), foe.call(5000), foe.call(5000)])
	_check(["brew", "blood_poison", "numbed"].all(func(p): return has.call(r, p)), "three poisons")
	_check(r[0].events.any(func(e): return e.type == "damage" and e.get("status", "") == "blood_poison"), "blood poison bites with every attack")
	_check(r[0].events.any(func(e): return e.type == "action" and e.skill == "contagion"), "poisons spread")
	r = use.call("shadow_runner", "shadow_dagger", ["shadow_step", "night_stab", "shadow_net"], [foe.call(5000), foe.call(5000)])
	_check(int(deeds.call(r).get("hit_in_shadow", 0)) > 0 and has.call(r, "snared"), "stabs and nets use shadows")
	_check(r[0].events.any(func(e): return e.type == "shadow_end"), "shadows fade")
	var guard := _make_char("guardian", "guardian_mace")
	guard.offhand_id = "crest_shield"
	guard.slots_by_class["guardian"] = [{"skill": "intercept", "condition": "always", "value": 0, "target": "lowest_hp"}, {"skill": "honor_guard", "condition": "always", "value": 0, "target": "lowest_hp"}, {"skill": "payback", "condition": "always", "value": 0, "target": "nearest"}]
	for s in ["intercept", "honor_guard", "payback"]:
		guard.skill_state(s).learned = true
	var pair := [CombatantFactory.from_character(guard), CombatantFactory.from_character(_make_char("mage", "burnt_wand"))]
	for u in pair:
		u.max_hp = 3000
		u.hp = 2500
	var watched := CombatSimulator.new().simulate(pair, [foe.call(3000), foe.call(3000), foe.call(3000)], 5)
	for s in ["intercepted", "honor_guard"]:
		_check(watched.events.any(func(e): return e.type == "status" and e.uid == 1 and e.status == s), "the guardian gives '%s'" % s)
	_check(watched.events.any(func(e): return e.type == "action" and e.skill == "payback"), "the guardian strikes back")
	var healer := _make_char("monk", "crane_wraps")
	healer.skill_state("pressure_point").learned = true
	healer.slots_by_class["monk"] = [{"skill": "pressure_point", "condition": "always", "value": 0, "target": "lowest_hp"}]
	pair = [CombatantFactory.from_character(_make_char("warrior", "old_sword")), CombatantFactory.from_character(healer)]
	for u in pair:
		u.max_hp = 3000
		u.hp = 3000
	var poisoned := CombatSimulator.new().simulate(pair, [foe.call(3000, "spider"), foe.call(3000, "spider")], 5)
	_check(poisoned.events.any(func(e): return e.type == "action" and e.skill == "pressure_point"), "the pressure point frees an ally")
	var calm := _make_char("monk", "prayer_wraps")
	calm.skill_state("equanimity").learned = true
	calm.passives = ["equanimity"]
	_check(CombatantFactory.from_character(calm).passives.get("calm", 0.0) > 0.0, "passives reach the unit")
	# blocking
	var wall := _make_char("shieldbearer", "old_mace")
	wall.offhand_id = "tower_shield"
	for p in ["block", "firm_stance", "shield_spikes"]:
		wall.skill_state(p).learned = true
		wall.passives.append(p)
	var blocker := CombatantFactory.from_character(wall)
	_check(is_equal_approx(blocker.block, 0.15) and blocker.passives.has("block"), "shield and passive give a block chance")
	blocker.hp = 9000
	blocker.max_hp = 9000
	var bout := CombatSimulator.new().simulate([blocker], [foe.call(5000)], 3)
	var blocks: Array = bout.events.filter(func(e): return e.type == "block")
	_check(not blocks.is_empty() and int(bout.usage.values()[0].deeds.block) == blocks.size(), "blocks happen and count as deeds")
	var judge := CombatSimulator.new()
	judge._log = BattleLog.new()
	var bearer: Dictionary = blocker.duplicate(true)
	bearer.merge({"uid": 0, "team": "a", "alive": true, "pos": Vector2i(2, 2), "statuses": {"shields_up": {"shield_up": true}}}, true)
	var mate := {"uid": 1, "team": "a", "alive": true, "pos": Vector2i(1, 2), "statuses": {}, "hp": 50, "max_hp": 50}
	var sniper := {"uid": 2, "team": "b", "alive": true, "pos": Vector2i(6, 2), "statuses": {}, "hp": 50, "max_hp": 50}
	judge._units = [bearer, mate, sniper]
	_check(judge._block(sniper, {"anim": "shoot"}, mate, 100) == 40, "a raised shield stops the shot at the ally behind")
	_check(judge._block(sniper, {"anim": "shoot", "unblockable": true}, mate, 100) == 100, "some skills cannot be blocked")
	bearer.statuses = {"guard_broken": {"no_block": true}}
	_check(range(50).all(func(_i): return judge._block(sniper, {}, bearer, 100) == 100), "a broken guard cannot block")
	bearer.statuses = {}
	_check(range(50).any(func(_i): return judge._block(sniper, {}, mate, 100) == 40), "shield wall blocks for the ally beside")
	# traits of the base classes
	for cls in DB.get_all("classes"):
		_check(cls.get("trait", "") != "", "class '%s' has a trait" % cls.id)
	r = use.call("spearman", "old_spear", ["spear_thrust"], [foe.call(5000)])
	_check(r[0].events.any(func(e): return e.type == "action" and e.uid == 0 and e.skill == "counter"), "the spearman stabs who steps up")
	r = use.call("herbalist", "acid_bottle", ["acid_vial"], [foe.call(5000)])
	_check(r[0].events.any(func(e): return e.type == "action" and e.skill == "acid_vial" and e.tiles.size() == 5), "three herbs widen the area")
	var crit_shots: Array = use.call("archer", "normal_bow", ["power_shot"], [foe.call(5000)])
	_check(not crit_shots[0].events.filter(func(e): return e.type == "damage" and e.uid == 1).is_empty(), "the archer shoots with a steady hand")
	var fists := _make_char("brawler", "")
	fists.class_xp["brawler"] = 130
	_check(is_equal_approx(CombatantFactory.from_character(fists).passives.strikes, 0.15), "bare hands grow with the class level")
	var medic := _make_char("healer", "old_staff")
	medic.xp = 4000
	medic.skill_state("heal").learned = true
	medic.slots_by_class["healer"] = [{"skill": "heal", "condition": "always", "value": 0, "target": "lowest_hp"}]
	pair = [CombatantFactory.from_character(medic), CombatantFactory.from_character(_make_char("warrior", "old_sword"))]
	pair[1].stats.def = 500
	pair[1].hp = pair[1].max_hp - 1
	_check(CombatSimulator.new().simulate(pair, [foe.call(3000)], 5).events.any(func(e): return e.type == "status" and e.status == "shielded"), "too much healing becomes a shield")
	_check(BattleRules.sweep_tiles(Vector2i(2, 2), Vector2i(3, 2)) == [Vector2i(3, 2), Vector2i(3, 3), Vector2i(3, 1)], "three tiles side by side")


## Second wave of base classes: spear reach, healing, stealing, riposte, fists without a weapon.
func _check_new_classes() -> void:
	for cls in DB.get_all("classes"):
		var weapons: Array = DB.get_all("items").filter(func(i): return cls.weapon_types.has(i.get("weapon_type", "")) and not i.get("sample", false))
		_check(not weapons.is_empty(), "class '%s' has a weapon" % cls.id)
		for item in weapons if cls.has("figure") else []:
			var wearer := _make_char(cls.id, item.id)
			wearer.offhand_id = "buckler" if cls.get("auto_offhand", false) else ""
			LearningSystem.fill_free_slots(wearer)
			var unit := CombatantFactory.from_character(wearer)
			_check(unit.slots.size() > 0 or item.weapon_type == "one_hand_sword" or not item.get("teaches", []).any(func(t): return LearningSystem.fits_class(LearningSystem.skill_data(t), cls.id) and not LearningSystem.skill_data(t).has("requires_offhand")), "class '%s' can use a start skill with %s" % [cls.id, item.id])
		if cls.has("figure"):
			_check_figure(cls.figure)
		var human_figure := "ai_%s_m" % cls.id
		if DB.has_entry("sprite_layers", human_figure):
			_check(Appearance.alt_sprite(_make_char(cls.id, "")) == human_figure, "%s uses its human figure" % cls.id)
			var sheet := Appearance.resolved_sheet(human_figure)
			for row in sheet.get("rows", []):
				_check(sheet.get("grips", {}).has(row), "%s has weapon grips for %s" % [human_figure, row])
				if not cls.get("offhand_types", []).is_empty():
					_check(sheet.get("offgrips", {}).has(row), "%s has off-hand grips for %s" % [human_figure, row])
	var dummy := func() -> Dictionary:
		var m := CombatantFactory.from_monster("goblin", 1)
		m.max_hp = 9999
		m.hp = 9999
		return m
	# Spears hit from 2 tiles away, the pike from 3, in every spear skill.
	for w in [["old_spear", 2], ["long_pike", 3]]:
		var unit := CombatantFactory.from_character(_make_char("spearman", w[0]))
		_check(int(unit.basic.range[1]) == w[1] and int(unit.slots[0].skill.range[1]) == w[1], "%s reaches %d tiles" % w)
		var target: Dictionary = dummy.call()
		target.stats.move = 0
		var log := CombatSimulator.new().simulate([unit], [target], 3)
		var pos := {}
		for u in log.events[0].units:
			pos[u.uid] = u.pos
		var first := -1
		for e in log.events:
			if e.type == "move":
				pos[e.uid] = e.to
			elif e.type == "action" and e.uid == 0 and first < 0:
				first = BattleRules.distance(pos[0], e.target)
		_check(first == w[1], "%s: first strike from %d tiles (got %d)" % [w[0], w[1], first])
	_check(BattleRules.line_tiles(Vector2i(2, 2), Vector2i(3, 2), 3) == [Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2)], "line runs through the target")
	var sim := CombatSimulator.new()
	sim._map = BattleMap.new()
	var pierce := {"area": "line", "reach": true, "range": [1, 2]}
	_check(sim._in_range(Vector2i(0, 0), Vector2i(2, 0), pierce) and not sim._in_range(Vector2i(0, 0), Vector2i(1, 1), pierce), "Pierce needs a straight line")
	# Healing: only wounded allies, never above the maximum, never enemies.
	var hurt := CombatantFactory.from_character(_make_char("warrior", "old_sword"))
	hurt.max_hp = 500
	hurt.hp = 100
	var healer := CombatantFactory.from_character(_make_char("healer", "old_staff"))
	var ev := CombatSimulator.new().simulate([hurt, healer], [dummy.call()], 5).events
	var heals: Array = ev.filter(func(e): return e.type == "heal")
	_check(not heals.is_empty() and heals.all(func(e): return e.uid < 2 and e.hp <= 500), "healer heals allies")
	hurt.hp = 500
	ev = CombatSimulator.new().simulate([hurt, healer], [dummy.call()], 5).events
	var first_act: Dictionary = ev.filter(func(e): return e.type == "action" and e.uid == 1)[0]
	_check(first_act.skill != "heal", "no heal while nobody is wounded")
	# Stealing: once per monster, whatever the number of hits.
	var log2 := CombatSimulator.new().simulate([CombatantFactory.from_character(_make_char("thief", "rusty_dagger"))], [dummy.call()], 8)
	_check(log2.stolen.size() == 1 and log2.stolen[0].monster_id == "goblin", "a monster can be robbed only once (got %d)" % log2.stolen.size())
	var gs: Node = root.get_node("GameState")
	var rng := RandomNumberGenerator.new()
	_check(DB.has_entry("items", Loot.steal(DB.get_entry("monsters", "goblin"), rng)), "a theft yields an item from the loot table")
	# Riposte strikes back at melee attackers, and one counter never triggers another.
	var fencer := _make_char("fencer", "duelist_rapier")
	fencer.slots_by_class["fencer"] = [{"skill": "riposte", "condition": "always", "value": 0, "target": "nearest"}]
	var duelist := CombatantFactory.from_character(fencer)
	duelist.hp = 9999
	duelist.max_hp = 9999
	ev = CombatSimulator.new().simulate([duelist], [dummy.call()], 6).events
	var counters: Array = ev.filter(func(e): return e.type == "action" and e.skill == "counter")
	_check(not counters.is_empty() and counters.all(func(e): return e.uid == 0), "riposte strikes back")
	# Taunt: the enemy goes for the shield bearer, not for a nearer or weaker target.
	var tank_char := _make_char("shieldbearer", "old_mace")
	_check(CombatantFactory.from_character(tank_char).slots.is_empty(), "taunt needs a shield")
	tank_char.offhand_id = "buckler"
	var tank := CombatantFactory.from_character(tank_char)
	_check(tank.slots.size() == 1, "taunt works with a shield")
	sim = CombatSimulator.new()
	sim._log = BattleLog.new()
	var unit_at := func(src: Dictionary, uid: int, team: String, pos: Vector2i) -> Dictionary:
		var x: Dictionary = src.duplicate(true)
		x.merge({"uid": uid, "team": team, "pos": pos, "alive": true, "cooldowns": {}, "statuses": {}}, true)
		return x
	sim._map = BattleMap.new()
	for x in 9:
		for y in 3:
			sim._map.cells[Vector2i(x, y)] = true
	sim._map.width = 9
	sim._map.height = 3
	sim._w = 9
	sim._h = 3
	var t0: Dictionary = unit_at.call(tank, 0, "a", Vector2i(0, 0))
	var t1: Dictionary = unit_at.call(CombatantFactory.from_character(_make_char("mage", "burnt_wand")), 1, "a", Vector2i(1, 0))
	var foe: Dictionary = unit_at.call(dummy.call(), 2, "b", Vector2i(2, 0))
	sim._units = [t0, t1, foe]
	_check(sim._valid_targets(foe, sim._basic_slot(foe), false).size() == 2, "without taunt every enemy is a target")
	sim._add_status(t0, DB.get_entry("skills", "taunt"), foe)
	_check(sim._valid_targets(foe, sim._basic_slot(foe), false).map(func(e): return e.uid) == [0], "a taunted enemy only targets the shield bearer")
	t0.alive = false
	_check(sim._valid_targets(foe, sim._basic_slot(foe), false).map(func(e): return e.uid) == [1], "a fallen taunter no longer binds")
	t0.alive = true
	# Cover: 40 % of a neighbour's damage goes to the shield bearer, nothing while he is away.
	sim._add_status(t0, DB.get_entry("skills", "cover"), t1)
	var hp_before: int = t0.hp
	_check(sim._cover(t1, 10) == 6 and t0.hp == hp_before - 4, "cover takes 4 of 10 damage")
	t0.pos = Vector2i(5, 2)
	_check(sim._cover(t1, 10) == 10, "no cover from afar")
	# Traps: laid on the enemy's way, stop walkers, spare allies and flyers.
	var trapper: Dictionary = unit_at.call(CombatantFactory.from_character(_make_char("trapper", "old_sling")), 0, "a", Vector2i(0, 1))
	foe.pos = Vector2i(5, 1)
	sim._units = [trapper, foe]
	sim._traps = {}
	var trap_slot: Dictionary = trapper.slots[0]
	_check(sim._valid_targets(trapper, trap_slot, true).size() == 1, "a trap can be laid")
	sim._execute(trapper, trap_slot.skill, 1, foe)
	_check(sim._traps.keys() == [Vector2i(3, 1)], "trap lies 3 tiles away on the enemy's way (%s)" % [sim._traps.keys()])
	foe.flying = true
	_check(not sim._trap_hits(foe, Vector2i(3, 1)) and not sim._trap_hits(trapper, Vector2i(3, 1)), "flyers and allies are safe")
	foe.flying = false
	hp_before = foe.hp
	sim._move_into_range(foe, Vector2i(0, 1), 1, 1)
	_check(foe.pos == Vector2i(3, 1) and foe.hp < hp_before and sim._traps.is_empty(), "the walk ends in the trap (%s)" % foe.pos)
	# Brawlers fight with bare hands: own basic skill, learned fist skills stay usable.
	var fists := _make_char("brawler", "")
	fists.skill_state("combo").learned = true
	var bare := CombatantFactory.from_character(fists)
	_check(bare.basic.scaling.base > 0.6 and bare.slots.size() == 1, "brawler needs no weapon")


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
	var water_ok := true
	var water_cells := 0
	var spans := 0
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
		for c in m.water:
			water_ok = water_ok and not m.path.has(c) and not m.start_zone(c) and not m.obstacles.has(c)
			water_cells += 1
		for c in m.bridges:
			water_ok = water_ok and m.path.has(c) and not m.water.has(c)
		for c in m.obstacles:
			var o: Array = m.obstacles[c]
			if o.size() > 2:
				water_ok = water_ok and m.obstacles.has(o[2]) and m.obstacles[o[2]][2] == c
				spans += 1
		if m.layout == "narrows":
			var cols := {}
			for c in m.cells:
				cols[c.x] = int(cols.get(c.x, 0)) + 1
			narrow = narrow or cols.values().min() <= 5
	_check(pads_ok, "forest maps: 6x6 deployment pads on both sides, flat, without obstacles, 8+ columns apart")
	_check(narrow, "narrows layout has a pass of 5 rows or fewer")
	_check(water_ok and water_cells > 0 and spans > 0, "water never on path, pads or obstacles; bridges only on the path; two-cell obstacles linked (%d water cells, %d two-cell pieces)" % [water_cells, spans])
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
	var uses := LearningSystem.uses_needed(LearningSystem.skill_data("fireball"))
	LearningSystem.apply_usage(c, {"uses": {"fireball": uses - 1}})
	_check(not c.is_learned("fireball"), "Feuerball not learned yet")
	c.skill_state("fireball").progress = 0
	LearningSystem.apply_usage(c, {"uses": {"fireball": uses}})
	_check(c.is_learned("fireball"), "Feuerball learned after %d uses" % uses)
	LearningSystem.apply_usage(c, {"uses": {"fireball": uses * 2}})
	var fb_level := LearningSystem.skill_level(c, "fireball")
	_check(fb_level > 1, "Feuerball levels up with use")
	# Warrior: learn Hieb, then fuse.
	c.active_class_id = "warrior"
	c.weapon_id = "old_sword"
	_check(LearningSystem.can_use(c, "fireball"), "learned Feuerball is universal")
	_check(LearningSystem.available_fusions(c).is_empty(), "no fusion without Hieb")
	LearningSystem.apply_usage(c, {"uses": {"slash": uses}})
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
	LearningSystem.apply_usage(c, {"uses": {"fireball": uses}})
	_check(c.is_learned("fireball") and LearningSystem.skill_level(c, "fireball") == fb_level, "relearned Feuerball remembers its level")
	# Passive via crits.
	var a := _make_char("archer", "crooked_bow")
	LearningSystem.apply_usage(a, {"crits": {"bow": 8}})
	_check(a.is_learned("precision") and a.passives.has("precision"), "Präzision learned via 8 bow crits and auto-equipped")


func _check_inventory(gs: Node) -> void:
	var slots: Array = InventoryModel.build_slots(gs.inventory, gs.equipped_map())
	_check(slots.size() == 28, "start inventory fills 28 slots (12 weapons, 6 armours, 2 shields, 2 quivers, 3 hats, gloves, boots, ring)")
	_check(slots.filter(func(s): return s.equipped_by != "").size() == 7, "start weapons, the 2 start armours, Aron's buckler and Fenn's quiver are marked as equipped")
	_check(InventoryModel.filter_slots(slots, "bow").size() == 1, "type filter finds the bow")
	_check(InventoryModel.filter_slots(slots, "items").is_empty(), "group filter Items is empty at start")
	_check(gs.add_item("sample_potion", 150) == 150, "potions are added")
	_check(InventoryModel.slots_for("sample_potion", 150) == 2, "150 potions stack into 2 slots")
	_check(gs.add_item("sample_iron_sword", 2) == 2, "swords are added")
	slots = InventoryModel.build_slots(gs.inventory, gs.equipped_map())
	_check(slots.size() == 32, "28 start items + 2 potion stacks + 2 swords = 32 slots (got %d)" % slots.size())
	var order := slots.map(func(sl): return InventoryModel.type_of(sl.item))
	_check(order == ["one_hand_sword", "one_hand_sword", "one_hand_sword", "axe", "spear", "dagger", "staff", "rod", "bow", "rapier", "fist", "flask", "mace", "sling", "shield", "shield", "quiver", "quiver", "helmet", "hat", "hat", "heavy_armor", "heavy_armor", "light_armor", "robe", "robe", "robe", "leather_gloves", "boots", "ring", "potion", "potion"], "grid is sorted by category: %s" % [order])
	_check(InventoryModel.filter_slots(slots, "consumable").size() == 2, "subgroup filter")
	_check(InventoryModel.count_by_category(slots).get("equipment", 0) == 30, "category counts")
	var free: int = InventoryModel.capacity() - InventoryModel.slots_used(gs.inventory)
	_check(gs.add_item("sample_ring", free + 5) == free, "inventory stops at its slot capacity")
	_check(gs.add_item("sample_potion", 1) == 1, "a stack with room still takes one more")
	gs.remove_sample_items()
	_check(gs.inventory.size() == 28, "test items are removed again")
	_check_armor(gs)
	_check(gs.add_sample_items() > 0, "test items can be added")


func _check_teams(gs: Node) -> void:
	gs.new_game(7)
	var aron: CharacterData = gs.roster[0]
	var edrin: CharacterData = gs.roster[1]
	_check(gs.members().size() == 3 and gs.team_slots() == 3, "the first team holds the three starters")
	gs.add_team()
	_check(gs.add_to_team(1, aron) and gs.team_of(aron) == 1 and gs.members(0).size() == 2, "a character belongs to one team only")
	gs.remove_from_team(1, aron)
	_check(gs.team_of(aron) == -1, "minus takes a character out of the team")
	gs.set_team_formation(1, gs.teams[0].formation)
	gs.set_team_name(0, "  Night   watch of the north ")
	_check(gs.team_name(0) == "Night watch of" and gs.team_name(1) == Loc.t("ui.team.team", {"n": 2}), "a team can have its own name, cut to its length")
	gs.set_team_name(0, " ")
	_check(gs.team_name(0) == Loc.t("ui.team.team", {"n": 1}), "without a name it is called by its number")
	gs.remove_team(1)
	_check(gs.teams.size() == 1 and gs.add_to_team(0, aron), "a team can be given up")
	# Sets
	_check(gs.set_count() == 1, "one equipment set at the start")
	gs.use_set(aron, 1)
	_check(aron.set_index == 0, "the second set is locked at first")
	var crafts: Array = root.get_node("DataRegistry").get_all("classes").filter(func(k): return k.get("craft", false)).map(func(k): return k.id)
	for id in crafts.slice(0, 2):
		edrin.class_xp[id] = 100000
	_check(gs.set_count() == 3, "two crafting classes open sets two and three for everybody")
	var sword: String = aron.weapon_id
	gs.use_set(aron, 1)
	_check(aron.weapon_id == "" and gs.equipped_count(sword) == 1, "set two starts empty, the sword stays in set one")
	gs.equip(aron, sword)
	_check(gs.equipped_count(sword) == 1 and aron.weapon_id == sword, "one copy serves in two sets of the same character")
	gs.equip(aron, "wood_axe")
	var marks: Dictionary = gs.equipped_map()
	_check(marks["wood_axe"][0].active and not marks[sword][0].active and marks[sword][0].sets == [1], "worn and resting equipment are told apart")
	_check(CharacterData.from_dict(JSON.parse_string(JSON.stringify(aron.to_dict()))).set_at(0).weapon == sword, "sets survive the save")
	# Choice of a slot
	var rows: Array = gs.slot_choices(aron, "weapon")
	_check(rows.any(func(r): return r.item == sword) and not rows.any(func(r): return r.item == edrin.weapon_id), "a slot offers only what fits the class")
	gs.switch_class(edrin, "warrior")
	gs.take(edrin, sword, "weapon", aron.id)
	_check(edrin.weapon_id == sword and aron.set_at(0).weapon == "", "an item worn by someone else can be taken over")
	# On the way
	gs.new_game(7)
	aron = gs.roster[0]
	sword = aron.weapon_id
	gs.set_out()
	gs.equip(aron, "wood_axe")
	gs.set_slot(aron, 0, {"skill": "", "condition": "always", "value": 0, "target": "nearest"})
	_check(gs.has_open_changes(aron) and aron.weapon_id == "wood_axe", "changes can be made on the way")
	var unit: Dictionary = gs._team_units()[0]
	_check(unit.weapon_type == "one_hand_sword" and aron.weapon_id == "wood_axe", "the team still fights as it set out")
	gs.run_battle()
	_check(aron.xp > 0 and aron.weapon_id == "wood_axe", "experience counts at once, the plan stays")
	gs.come_home()
	_check(not gs.is_away() and gs._team_units()[0].weapon_type == "axe", "back in town the changes count")
	# Weapon master
	gs.new_game(7)
	aron = gs.roster[0]
	aron.active_class_id = "weapon_master"
	aron.set_index = 0
	aron.weapon_id = "wood_axe"
	aron.offhand_id = ""
	aron.other_sets = {1: {"weapon": "old_sword", "armor": "", "offhand": "", "head": "", "gear": {}}}
	aron.skill_state("slash").learned = true
	_check(LearningSystem.can_use(aron, "slash"), "the weapon master uses the weapons of all his sets")
	aron.slots_by_class["weapon_master"] = [{"skill": "slash", "condition": "always", "value": 0, "target": "nearest"}]
	var fight := CombatSimulator.new().simulate([CombatantFactory.from_character(aron)], [CombatantFactory.from_monster("goblin_brute", 9)], 3, "green_forest")
	_check(fight.events.any(func(e): return e.type == "arm"), "he changes the weapon in battle")
	aron.active_class_id = "warrior"
	_check(not LearningSystem.can_use(aron, "slash"), "other classes use only the worn set")


## Builds every page of the team view for classes with different off-hand places.
func _check_team_view(gs: Node) -> void:
	gs.new_game(7)
	gs.add_team()
	var view: Control = load("res://src/presentation/team/team_view.gd").new()
	root.add_child(view)
	var tiles: GDScript = load("res://src/presentation/team/equipment_grid.gd")
	for shape in [Vector2(540, 1100), Vector2(480, 250)]:
		view.size = shape
		for id in ["warrior", "archer", "mage", "weapon_master"]:
			gs.roster[0].active_class_id = id
			for sub in ["gear", "skills", "values"]:
				view._sub = sub
				view._rebuild()
			for slot in tiles.slots():
				if tiles.tile(gs.roster[0], slot).state == "":
					view._pick_item(slot)
			view._pick_class()
		view._page = "teams"
		view._rebuild()
		view._pick_member(1)
		_check(view.find_children("*", "Button", true, false).size() > 8, "the team view shows its buttons")
		view._page = "chars"
	view._team_filter = -1
	view._class_filter = "archer"
	_check(view.listed().size() > 0 and view.listed().all(func(c): return c.active_class_id == "archer"), "the character list filters by class")
	view._class_filter = ""
	view._sort = "level"
	gs.roster[1].xp = 1000000
	_check(view.listed().size() == gs.roster.size() and view.listed()[0] == gs.roster[1], "the character list sorts by level")
	view.free()
	var bag: Control = load("res://src/presentation/ui/inventory_panel.gd").new()
	root.add_child(bag)
	bag.size = Vector2(540, 1100)
	bag._filter = ["equipment", "weapon", ""]
	bag._rebuild()
	_check(not bag._shown.is_empty() and bag._shown.all(func(s): return InventoryModel.path_of(s.item).has("weapon")), "the inventory page filters by group")
	for i in bag._shown.size():
		bag._show_details(i)
	bag.free()
	var fenn: CharacterData = gs.roster[2]
	_check(tiles.tile(fenn, "weapon").item == fenn.weapon_id and tiles.tile(fenn, "offhand").item == "leather_quiver", "bow in one hand, quiver in the second")
	gs.new_game(7)
	_check(tiles.tile(gs.roster[0], "offhand").item == "buckler", "the shield is in the second hand")
	gs.roster[0].weapon_id = "claymore"
	_check(tiles.tile(gs.roster[0], "offhand").state == "both", "a two-handed sword takes both hands")


func _check_game_state() -> void:
	_check_teams(root.get_node("GameState"))
	_check_team_view(root.get_node("GameState"))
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
	_check(mira.weapon_id == "wood_axe", "switching to Krieger swaps the wand for a free weapon the class can use (sword in use)")
	gs.switch_class(mira, "mage")
	gs.equip(mira, "burnt_wand")
	_check(mira.weapon_id == "burnt_wand", "wand can be re-equipped")
	# Skills taught by new equipment go into free slots; own slots are never replaced.
	gs.add_item("ice_wand", 1, false)
	var before: Array = mira.active_slots().duplicate(true)
	gs.equip(mira, "ice_wand")
	_check(mira.active_slots().slice(0, before.size()) == before and mira.active_slots()[-1].skill == "ice_shard", "Ice Shard goes into a free slot")
	gs.equip(mira, "burnt_wand")
	gs.equip(mira, "ice_wand")
	_check(mira.active_slots().size() == before.size() + 1, "a skill is slotted only once")
	var archer = gs.roster[2]
	gs.switch_class(archer, "shieldbearer")
	_check(archer.offhand_id != "" and LearningSystem.can_use(archer, "taunt"), "switching to shield bearer takes a free shield")
	gs.switch_class(archer, "archer")
	gs.equip(archer, "normal_bow")
	gs.equip(archer, "leather_quiver", "offhand")
	gs.add_item("poison_quiver", 1, false)
	gs.equip(archer, "poison_quiver", "offhand")
	_check(LearningSystem.can_use(archer, "poison_arrow") and archer.active_slots().any(func(s): return s.skill == "poison_arrow"), "poison quiver teaches Poison Arrow")
	for i in 3:
		gs.set_slot(archer, i, {"skill": "power_shot", "condition": "always", "value": 0, "target": "nearest"})
	gs.set_slot(archer, 4, {"skill": "power_shot", "condition": "always", "value": 0, "target": "nearest"})
	gs.add_item("longbow", 1, false)
	gs.equip(archer, "longbow")
	_check(archer.active_slots().size() == 5 and not archer.active_slots().any(func(s): return s.skill == "arrow_volley"), "full slots stay as they are")
	gs.new_game(7)
	_check_races(gs)
	gs.new_game(7)


## Endless exploration: maps joined without a gap, everyone walks cell by cell on free ground, fights
## start where the team stands, and the view ends up with the same picture as the core.
func _check_expedition() -> void:
	var gs: Node = root.get_node("GameState")
	var explore: Dictionary = DB.get_entry("areas", "green_forest").explore
	var chance: float = explore.chest_chance
	_check(is_equal_approx(chance, 0.005), "a chest in 1 of 200 encounters")
	var area := DB.get_entry("areas", "green_forest")
	var boss: Dictionary = area.boss
	area.erase("boss")  # the long walk is about the trail, see _check_bosses
	explore.secret_chance = 0.0
	explore.chest_chance = 0.15  # so that this short walk meets some
	gs.new_game(11)
	var again := Expedition.new("green_forest", 5, "triangle")
	var twin := Expedition.new("green_forest", 5, "triangle")
	var units: Array = gs._team_units()
	_check(str(again.start(units.duplicate(true))) == str(twin.start(units.duplicate(true)))
		and str(again.next(units, 3).events) == str(twin.next(units, 3).events), "an expedition is deterministic per seed")

	var view: Control = load("res://src/presentation/battle/explore_view.gd").new()  # needs the autoloads, so not by class name
	view.area_id = "green_forest"
	view.skip_fx = true
	var events: Array = gs.start_expedition()
	var trip: Expedition = gs.expedition
	view.setup(events[0])
	var pins := {}
	for segment in view.segments:
		pins.merge(segment.groups)
	_check(pins.size() == trip._encounters.filter(func(e): return e.has("units")).size(), "one trail marker per group, regardless of formation size")
	for e in trip._encounters:
		if e.has("units"):
			_check(pins.get(e.units[0].uid) == trip.trail.path_at(e.at), "a waiting group marks its encounter on the path")
	var steps_ok := true
	var starts_ok := true
	var sizes := {}
	var chests := 0
	var most_maps := 0
	for i in 40:
		events = gs.next_stretch()
		for e in events:
			match e.type:
				"march":
					for m in e.moves.values():
						steps_ok = steps_ok and BattleRules.distance(m[0], m[1]) == 1 and (view._cells.has(m[1]) and not view._obstacles.has(m[1]) and not view._water.has(m[1])) \
							and absi(view._level(m[0]) - view._level(m[1])) <= 2
				"fight_start":
					var cells := {}
					for u in e.units:
						cells[u.pos] = true
						starts_ok = starts_ok and view.units[u.uid].pos == u.pos and view.units[u.uid].team == u.team
					starts_ok = starts_ok and cells.size() == e.units.size()
					sizes[e.units.size() - 3] = true
				"chest":
					chests += 1
					starts_ok = starts_ok and view.chests.has(e.pos)
			view.apply_event(e)
			most_maps = maxi(most_maps, view.segments.size())
		if trip.over:
			break
	_check(not trip.over and trip.fights_won + chests == 40, "the start team walks through 40 encounters (%d won, %d chests)" % [trip.fights_won, chests])
	_check(steps_ok, "the team walks step by step over free ground")
	_check(starts_ok, "fights start where everyone stands, one unit per cell; chests are opened where they are")
	_check(sizes.size() == 4 and sizes.keys().min() == 2 and sizes.keys().max() == 5, "groups of 2 to 5 monsters (%s)" % [sizes.keys()])
	_check(trip.map_number >= 10 and most_maps == 3 and trip.trail.segments.size() == 3, "at most three maps at a time (now on map %d)" % trip.map_number)
	_check(view.segments[1].n == trip.map_number and view.map_number == trip.map_number, "previous, current and coming map")
	var same: bool = view._cells.size() == trip.trail.world.cells.size() and view._heights == trip.trail.world.heights
	_check(same, "view and core hold the same world")
	var path := trip.trail
	for i in range(path.path_start() + 1, path.path_end() + 1):
		_check(BattleRules.distance(path.path_at(i - 1), path.path_at(i)) == 1 and absi(path.world.level(path.path_at(i)) - path.world.level(path.path_at(i - 1))) <= 1, "the path has no gap at %d" % i)
	view.free()
	_check_explore_areas()
	# Damage stays, comes back slowly on the way and never by a jump.
	trip._encounters = [{"at": trip._progress(trip._leader()) + 20, "chest": Vector2i.ZERO}]
	for uid in trip._team:
		trip._health[uid] = 0.5
	var beats: int = trip.next(gs._team_units(), 1).events.filter(func(e): return e.type == "regen").size()
	_check(beats >= 5 and is_equal_approx(trip._health[trip._team[0]], 0.5 + beats * float(DB.bal("exploration/regen", 0))), "slow recovery on the way (%d beats)" % beats)
	trip._health[trip._team[0]] = 0.01
	var hurt := trip._hp(trip._team[0])
	_check(hurt >= 1 and hurt < 5, "damage carries over")
	# A beaten team goes home and has to recover; that is saved.
	_check(not gs.is_recovering(), "nobody is ill at the start")
	gs.send_home()
	var wait: int = int(DB.bal("exploration/way_home", 0)) + int(DB.bal("exploration/healing", 0))
	_check(gs.recovery_left() == wait and gs.way_home_done() < 0.1, "a beaten team needs %d seconds" % wait)
	gs.recovery = {}
	gs.load_game()
	_check(gs.is_recovering(), "the recovery is saved")
	gs.recovery.well -= wait
	_check(not gs.is_recovering(), "afterwards the team can set out again")
	explore.chest_chance = chance
	explore.secret_chance = 0.005
	area["boss"] = boss
	gs.new_game(7)


## Every area to explore: the pictures its maps ask for exist, and its maps join without a gap.
func _check_explore_areas() -> void:
	for area in DB.registry.get_all("areas"):
		if not area.has("explore"):
			continue
		var t: Dictionary = area.terrain
		var ground := {}
		var things := {}
		for sheet in ["tiles", "cliffs"]:
			ground.merge(t.get(sheet, {}).get("items", {}))
		for sheet in ["deco", "deco_big"]:
			things.merge(t.get(sheet, {}).get("items", {}))
		_check(things.has(t.get("chest", "chest")), "area '%s': no picture of a chest" % area.id)
		for key in ["trees", "low"]:
			for n in t.surroundings[key]:
				_check(things.has(n[0]), "area '%s': no picture '%s'" % [area.id, n[0]])
		for f in t.surroundings.get("front", []):
			for n in f[1]:
				_check(ground.has(n[0]), "area '%s': no tile '%s'" % [area.id, n[0]])
		for i in 4:
			var trail := Trail.new(area.id, 40 + i)
			for n in 3:
				trail.grow()
			var w := trail.world
			var missing := {}
			for c in w.cells:
				if not ground.has(w.ground.get(c, "")) and not w.stairs.has(c):
					missing[w.ground.get(c, "")] = true
				if w.obstacles.has(c) and w.obstacles[c][0] != "" and not things.has(w.obstacles[c][0]):
					missing[w.obstacles[c][0]] = true
			_check(missing.is_empty(), "area '%s': no pictures for %s" % [area.id, missing.keys()])
			for k in range(1, trail.path_end() + 1):
				_check(w.can_step(trail.path_at(k - 1), trail.path_at(k)), "area '%s': the path has a gap at %d" % [area.id, k])
	# The way turns, maps never lie on top of each other, and dead ends can be walked to.
	var long_way := Trail.new("green_forest", 903)
	var turns := 0
	var branches := 0
	var joined := true
	for n in 16:
		var before := long_way.world.cells.size()
		var map := long_way.grow()
		joined = joined and long_way.world.cells.size() == before + map.cells.size()
		turns += 1 if long_way._heading.y != 0 else 0
		if not map.branch.is_empty():
			branches += 1
			joined = joined and long_way.path_index(map.branch.end) < 0 \
				and not long_way.route(long_way.path_at(map.branch.at), func(c): return c == map.branch.end).is_empty()
		if long_way.segments.size() > 3:
			long_way.shrink()
	_check(joined and long_way._index_of.size() == long_way._path.size(), "maps join without overlapping, branches are open")
	_check(turns >= 2 and branches >= 2, "the way turns (%d) and has dead ends (%d)" % [turns, branches])
	_check_chest_aside()
	_check_battle_controls()


## A chest at the end of a branch: somebody fetches it, then the team walks on.
func _check_chest_aside() -> void:
	var area := DB.get_entry("areas", "green_forest")
	var chance: float = area.explore.chest_chance
	area.explore.chest_chance = 1.0
	var found := false
	for s in 30:
		var trip := Expedition.new("green_forest", s, "triangle")
		trip.start([_member("warrior", "old_sword"), _member("mage", "ash_tome")])
		var aside := trip._encounters.filter(func(e): return e.has("aside"))
		if aside.is_empty():
			continue
		found = true
		while trip._encounters[0] != aside[0]:
			trip.next([_member("warrior", "old_sword"), _member("mage", "ash_tome")], 1)
		var events: Array = trip.next([_member("warrior", "old_sword"), _member("mage", "ash_tome")], 1).events
		_check(events[-1].type == "chest" and trip._pos[events[-1].uid] == aside[0].chest, "the chest in the dead end is fetched")
		events = trip.next([_member("warrior", "old_sword"), _member("mage", "ash_tome")], 1).events
		_check(events[-1].type == "chest", "and the team finds back to the way")
		break
	_check(found, "a chest stands at the end of a dead end")
	area.explore.chest_chance = chance


## The controls of a fight: speed, the pages behind the seal, leaving.
func _check_battle_controls() -> void:
	var screen: CanvasLayer = load("res://src/presentation/battle/explore_screen.gd").new()
	root.add_child(screen)
	_check(screen._bar.items[-1] == "more" and screen._more_items().map(func(r): return r[0]) == ["log", "leave", "home"], "rare functions wait behind the seal")
	screen._use("speed")
	_check(screen.view.time_scale == 2.0, "the strip changes the speed")
	screen.toast("loot")
	screen._use("loot")
	_check(screen._loot.is_inside_tree() and screen._loot.get_parsed_text().contains("loot"), "the loot of the trip can be read again")
	screen._use("log")
	_check(screen.log_label.is_inside_tree() and screen._loot.get_parent() == null, "one page at a time")
	screen._close_sheet()
	_check(screen.log_label.get_parent() == null, "the log outlives its page")
	screen.free()


func _member(class_id: String, weapon: String) -> Dictionary:
	return CombatantFactory.from_character(_make_char(class_id, weapon))


## A race sets the figure (its own per class, else its general one) and is saved; it has no rules yet.
func _check_races(gs: Node) -> void:
	_check(gs.roster[0].race_id == "human", "characters are human by default")
	var c := _make_char("warrior", "old_sword")
	var defaults := {"fluffling": "ai_fluffling_herbalist_m", "lanternling": "ai_lanternling_spirit_seer_m"}
	for race in defaults:
		c.race_id = race
		for cls in ["warrior", "mage", "archer"]:
			c.active_class_id = cls
			var figure := "ai_%s_%s_m" % [race, cls]
			_check(Appearance.alt_sprite(c) == figure, "%s has its own %s figure" % [race, cls])
			_check_figure(figure)
		c.active_class_id = "brawler"
		_check(Appearance.alt_sprite(c) == defaults[race], "%s keeps its race's figure in other classes" % race)
		_check(CharacterData.from_dict(c.to_dict()).race_id == race, "the race is saved")


func _check_figure(figure: String) -> void:
	var sheet := Appearance.resolved_sheet(figure)
	_check(ResourceLoader.exists(DB.get_entry("sprite_layers", figure).get("file", "")), "%s has a portrait" % figure)
	_check(ResourceLoader.exists(sheet.get("file", "")) and sheet.get("rows", []).size() == 12, "%s has a battle sheet" % figure)
	for slot in ["grips", "offgrips"]:
		for row in sheet.get(slot, {}):
			_check(sheet[slot][row].size() == int(sheet.frames[row]), "%s: one %s entry per frame in %s" % [figure, slot, row])


## Body armour: class armor_types, equip slot, stat bonus, armour colour on the AI sheet.
func _check_armor(gs: Node) -> void:
	var fenn: CharacterData = gs.roster[2]
	_check(fenn.offhand_id == "leather_quiver", "Fenn starts with a leather quiver")
	gs.equip(fenn, "fire_quiver", "offhand")
	_check(fenn.offhand_id == "fire_quiver", "a bow user can wear a quiver with the two-handed bow")
	var fenn_unit := CombatantFactory.from_character(fenn)
	_check(fenn_unit.basic.element == "fire", "fire arrows change the bow's basic shot to fire")
	_check(fenn_unit.msprite.has("offhand") and fenn_unit.msprite.has("weapon"), "Fenn's sheet carries bow and quiver")
	gs.equip(fenn, "leather_quiver", "offhand")
	var helm_wearer: CharacterData = gs.roster[0]
	_check(not gs.equippable_items(helm_wearer, "head").has("wizard_hat"), "a warrior cannot wear a wizard hat")
	gs.equip(helm_wearer, "iron_cap", "head")
	_check(helm_wearer.head_id == "iron_cap", "a warrior wears a helmet")
	_check(not CombatantFactory.from_character(helm_wearer).msprite.has("head"), "hats are not drawn while view/show_headgear is off")
	gs.equip(helm_wearer, "", "head")
	_check(gs.equippable_items(helm_wearer, "hands").has("leather_gloves"), "a warrior can wear leather gloves")
	gs.equip(helm_wearer, "leather_gloves", "hands")
	gs.equip(helm_wearer, "iron_ring", "ear1")
	_check(helm_wearer.gear.get("hands", "") == "leather_gloves" and helm_wearer.gear.get("ear1", "") == "", "gloves go on the hands, a ring is no earring")
	_check(gs.equippable_items(gs.roster[1], "feet").has("leather_boots") and not gs.equippable_items(gs.roster[1], "hands").has("leather_gloves"), "mages wear boots but no leather gloves")
	var dex_before: float = CombatantFactory.from_character(helm_wearer).stats.dex
	gs.equip(helm_wearer, "", "hands")
	_check(CombatantFactory.from_character(helm_wearer).stats.dex < dex_before, "glove stats count in combat")
	_check(CharacterData.from_dict(helm_wearer.to_dict()).gear == helm_wearer.gear, "gear slots survive save and load")
	_check(CombatantFactory.from_character(fenn).basic.element == "neutral", "plain quivers keep neutral arrows")
	var aron: CharacterData = gs.roster.filter(func(c): return c.id == "aron")[0]
	_check(aron.armor_id == "iron_plate", "Aron starts in his iron plate")
	_check(gs.equippable_items(aron, "armor").has("crimson_plate") and not gs.equippable_items(aron, "armor").has("red_robe"), "warrior may wear plate, not robes")
	var before: float = CombatantFactory.from_character(aron).stats.vit
	gs.equip(aron, "crimson_plate", "armor")
	var u := CombatantFactory.from_character(aron)
	_check(aron.armor_id == "crimson_plate" and u.stats.vit > before, "equipping armour adds its stat bonus")
	_check(u.msprite.has("recolor") and u.msprite.has("weapon"), "AI sheet carries the armour colours and the weapon")
	gs.equip(aron, "iron_plate", "armor")
	_check(aron.offhand_id == "buckler" and CombatantFactory.from_character(aron).msprite.has("offhand"), "Aron starts with a buckler in the left hand")
	_check(not gs.equippable_items(gs.roster.filter(func(c): return c.id == "lysa")[0], "offhand").has("heater_shield"), "archer cannot take a shield")
	gs.add_item("sample_claymore", 1, false)
	gs.equip(aron, "sample_claymore")
	_check(aron.weapon_id == "sample_claymore" and aron.offhand_id == "", "a two-handed sword takes the shield hand")
	_check(not gs.equippable_items(aron, "offhand").has("buckler"), "no shield with a two-handed sword")
	gs.equip(aron, "old_sword")
	gs.equip(aron, "buckler", "offhand")
	gs.remove_sample_items()
	_check(not CombatantFactory.from_character(aron).msprite.has("recolor"), "iron plate keeps the drawn colours")
	var groups := {"armor": {"hue": [0.5, 0.9], "sat": [0, 0.4], "val": [0.3, 1]}}
	var gold := {"armor": {"hue": 0.12, "sat_add": 0.45}}
	var steel := Color("#939fab")
	var skin := Color("#d2cbc0")
	var tinted := SpriteRecolor.map_color(steel, groups, gold)
	_check(absf(tinted.h - 0.12) < 0.01 and tinted.s > 0.5 and absf(tinted.v - steel.v) < 0.01, "grey steel turns gold, brightness kept")
	_check(SpriteRecolor.map_color(skin, groups, gold) == skin, "colours outside the group stay")
	for item in DB.get_all("items"):
		var rc: Dictionary = item.get("art", {}).get("recolor", {})
		if not rc.is_empty():
			_check(rc.keys().all(func(k): return k == "armor"), "%s recolours known groups only" % item.id)


## Bosses: announced ground with cover, wind-up broken by summed damage, control only delays,
## boss group on its map, one-time reward.
func _check_bosses() -> void:
	var sim := CombatSimulator.new()
	sim._log = BattleLog.new()
	sim._map = BattleMap.new()
	sim._map.width = 9
	sim._map.height = 9
	for x in 9:
		for y in 9:
			sim._map.cells[Vector2i(x, y)] = true
	sim._map.obstacles = {Vector2i(2, 4): "tree"}
	var unit := func(uid: int, team: String, pos: Vector2i) -> Dictionary:
		return {"uid": uid, "team": team, "alive": true, "pos": pos, "hp": 100, "max_hp": 100, "next_at": 100.0,
			"stats": {"move": 3, "agi": 10, "def": 0, "res": 0, "jump": 1}, "statuses": {}, "slots": [], "cooldowns": {}}
	var boss: Dictionary = unit.call(0, "b", Vector2i(4, 4))
	boss["boss"] = {"break": 0.2}
	var hero: Dictionary = unit.call(1, "a", Vector2i(4, 5))
	sim._units = [boss, hero]
	var wrath := DB.get_entry("skills", "forest_wrath").duplicate()
	wrath["name"] = "Wrath"
	var ground := sim._tiles(boss, wrath, boss.pos)
	_check(ground.has(hero.pos) and not ground.has(Vector2i(3, 4)) and not ground.has(Vector2i(1, 5)), "the wrath spares only the ground beside trees")
	boss["casting"] = {"slot": {"skill": wrath, "level": 1}, "at": 150.0, "taken": 0, "tiles": ground}
	sim._take_cover(hero)
	_check(not ground.has(hero.pos) and BattleRules.distance(Vector2i(4, 5), hero.pos) <= 3, "who has not walked takes cover")
	var before: Vector2i = hero.pos
	hero["walked"] = 1
	hero.pos = Vector2i(4, 5)
	sim._take_cover(hero)
	_check(hero.pos == Vector2i(4, 5) and before != hero.pos, "who has walked stays")
	sim._add_status(hero, {"status": {"id": "stunned", "rounds": 2, "stun": true}}, boss)
	_check(boss.statuses.is_empty() and boss.next_at == 125.0 and boss.casting.at == 175.0, "a stun only delays a boss")
	sim._lose_hp(boss, 12, {})
	_check(boss.has("casting"), "one hit does not break the wind-up")
	sim._lose_hp(boss, 12, {})
	_check(not boss.has("casting"), "hits together break the wind-up")
	for area in DB.get_all("areas"):
		if not area.has("boss"):
			continue
		var b: Dictionary = area.boss
		var mon := DB.get_entry("monsters", b.monster)
		_check(mon.has("boss") and mon.skills.any(func(s): return DB.get_entry("skills", s.skill).get("weight", "") == "master"), "boss of '%s' has a big skill" % area.id)
		for id in b.first["items"]:
			_check(not DB.get_entry("items", id).is_empty(), "boss reward '%s' exists" % id)
		var trip := Expedition.new(area.id, 3, "triangle")
		var met := {}
		for i in int(b.map) + 1:
			var map := trip._roll_map()
			met[map.n] = map.units.filter(func(u): return u.boss).size()
		_check(met.keys().all(func(n): return met[n] == (1 if n == int(b.map) else 0)), "boss of '%s' only on its map (%s)" % [area.id, met])
	var state: Node = load("res://src/meta/game_state.gd").new()
	state.new_game(4)
	state.area_id = "green_forest"
	var won := BattleLog.new()
	won.winner = "a"
	won.defeated = [{"monster_id": "tree_spirit", "level": 3}]
	var gold: int = state.gold
	var first := [state._boss_reward(won).size(), state.gold - gold]
	state._note_monsters(won)
	_check(first[0] > 1 and first[1] == int(DB.get_entry("areas", "green_forest").boss.first.gold) and state._boss_reward(won).is_empty(), "boss reward only once (%s)" % [first])
	state.free()


## Replay a fixed attack alongside a delayed party skill on the same tile.
func _check_hunt_warnings() -> void:
	var view: Control = load("res://src/presentation/battle/explore_view.gd").new()
	var here := Vector2i(3, 4)
	var cover := Vector2i(3, 5)
	var field = view._warning_field
	var east := here + Vector2i.RIGHT
	var corner := east + Vector2i.DOWN
	var area := [here, east, cover]
	_check(field.corners(here, area, {})[2] == field.Patch.INNER, "the warning curves around a safe diagonal")
	area.append(corner)
	_check(field.corners(here, area, {})[2] == field.Patch.FILL, "adjacent danger tiles share one uninterrupted surface")
	_check(field.corners(here, area, {east: 1, cover: 1})[2] == field.Patch.OUTER, "a cliff breaks the warning surface")
	var start := {"maps": [], "units": [
		{"uid": 1, "team": "a", "pos": here, "name": "Hero", "label": "H", "color": "#fff", "hp": 10, "max_hp": 10},
		{"uid": 8, "team": "b", "pos": Vector2i(4, 4), "name": "Boss", "label": "B", "color": "#fff", "hp": 30, "max_hp": 30}]}
	view.setup(start)
	var windup := {"type": "windup", "uid": 8, "skill_name": "Wrath"}
	var warning := {"type": "zone", "uid": 8, "kind": "warning", "tiles": [here]}
	var end := {"type": "zone_end", "uid": 8, "kind": "warning", "tiles": [here]}
	view.apply_event({"type": "turn", "uid": 8, "timeline": [{"uid": 8, "at": 100.0}]})
	view.apply_event(windup)
	view.apply_event(warning)
	view.apply_event({"type": "zone", "kind": "warning", "tiles": [here, cover]})
	view.apply_event({"type": "turn", "uid": 1, "timeline": [{"uid": 1, "at": 150.0}, {"uid": 8, "at": 200.0}]})
	_check(view._exposed() == 1 and is_equal_approx(view.cast.progress, 0.5), "the warning follows the combat timeline")
	view.apply_event({"type": "move", "uid": 1, "from": here, "to": cover})
	_check(view._exposed() == 1, "the hero has not left the threatened tile yet")
	view._clock += view.MOVE_TIME
	_check(view._exposed() == 0, "a friendly delayed attack does not mark the hero in cover")
	view.apply_event(end)
	_check(view.units[8].casting == "" and view.cast.result == Loc.t("battle.evaded"), "the cast ends even without a hit")
	_check(view._zones.has(here), "the delayed attack survives the boss warning")
	view.apply_event({"type": "zone_end", "kind": "warning", "tiles": [here, cover]})
	_check(view._zones.is_empty(), "expired fields leave no stale tiles")
	view.apply_event(windup)
	view.apply_event(warning)
	view.apply_event(end)
	view.apply_event({"type": "interrupt", "uid": 8, "skill_name": "Wrath"})
	_check(view.cast.tiles.is_empty() and view.cast.result == Loc.t("battle.interrupted"), "interrupt takes priority over evasion")
	view.time_scale = 4.0
	view._process(0.5)
	_check(view.cast.visible(), "the interruption stays legible at 4x")
	view._process(0.6)
	_check(not view.cast.visible(), "the result clears after one real second")
	view.apply_event({"type": "windup", "uid": 8, "skill_name": "Feast"})
	_check(view.cast.tiles.is_empty() and view.cast.result == "", "a boss healing itself has no danger area")
	view.apply_event(windup)
	view.apply_event(warning)
	view.apply_event({"type": "defeat", "uid": 8})
	_check(view.cast.tiles.is_empty() and not view.cast.visible(), "a defeated caster leaves no warning")
	view.apply_event({"type": "battle_end"})
	_check(view.cast.uid == -1 and view.units[8].casting == "", "no cast between encounters")
	view.free()


## The archive reveals in steps: shadow, hint, exact conditions, known.
func _check_archive() -> void:
	var c := _make_char("warrior", "old_sword")
	var roster := [c]
	_check(Archive.class_stage(roster, "warrior") == Archive.KNOWN and Archive.class_stage(roster, ClassRules.followers("greatswordsman")[0]) == Archive.SHADOW, "open classes are known, far ones only shadows")
	_check(Archive.class_stage(roster, "greatswordsman") == Archive.HINT and Archive.class_hint(roster, "greatswordsman").contains(Loc.name_of("classes", "warrior")), "a played class hints at what follows")
	_check(Archive.class_stage(roster, "greatswordsman", true) == Archive.EXACT and Archive.class_stage(roster, ClassRules.followers("greatswordsman")[0], true) == Archive.SHADOW, "the library's top floor tells more about the next step only")
	var skills := Archive.skills(roster, [])
	_check(skills.slash.stage == Archive.HINT and skills.fire_slash.stage == Archive.SHADOW, "a skill starts as a hint, its fusion in the dark")
	_check(not Archive.skill_source("slash", skills.slash, roster).contains(Loc.name_of("items", "old_sword")), "a hint names no item")
	_check(Archive.skills(roster, ["old_sword"]).slash.stage == Archive.EXACT, "owning the teacher shows the exact way")
	c.skill_state("slash").learned = true
	skills = Archive.skills(roster, [])
	_check(Archive.class_stage(roster, "greatswordsman") == Archive.EXACT, "a first condition met shows all of them")
	_check(skills.slash.stage == Archive.KNOWN and skills.fire_slash.stage == Archive.HINT and Archive.skill_source("fire_slash", skills.fire_slash, roster).contains("???"), "one part known: the fusion shows half")
	c.skill_state("fireball").learned = true
	_check(Archive.skills(roster, []).fire_slash.stage == Archive.EXACT, "both parts known: the whole recipe")
	for k in DB.get_all("classes"):
		if not k.get("requires", {}).is_empty():
			_check(Archive.class_hint(roster, k.id).length() > 10, "class '%s' has a hint" % k.id)


## Comparing items and classes works on copies and tells what is gained and lost.
func _check_comparison() -> void:
	var state: Node = load("res://src/meta/game_state.gd").new()
	state.new_game(4)
	var c: CharacterData = state.roster[0]
	c.skill_state("slash").learned = true
	c.slots_by_class["warrior"] = [{"skill": "slash", "condition": "always", "value": 0, "target": "nearest"}, {"skill": "heavy_chop", "condition": "always", "value": 0, "target": "nearest"}]
	var before := str(c.to_dict())
	var axe := GearDiff.between(c, state.with_item(c, "wood_axe", "weapon"))
	_check(axe.stops == ["slash"] and axe.wakes == ["heavy_chop"], "an axe rests the sword skill and wakes the chop (%s)" % [axe])
	_check(axe.stats.any(func(s): return s[0] == "str" and s[2] > s[1]) and axe.learns == ["heavy_chop"], "values and new skills show")
	_check(GearDiff.between(c, c).stats.is_empty(), "the same gear changes nothing")
	var thief: CharacterData = state.with_class(c, "thief")
	_check(thief.active_class_id == "thief" and str(c.to_dict()) == before, "looking at a class changes nothing")
	state.set_slots(c, [c.active_slots()[1], c.active_slots()[0]])
	_check(c.active_slots()[0].skill == "heavy_chop" and c.active_slots().size() == 2, "slots change places")
	var said: String = load("res://src/presentation/team/team_skills.gd").sentence({"condition": "self_hp_below", "value": 50, "target": "lowest_hp"})
	_check(said.contains("50") and not said.contains("say."), "a rule reads as a sentence (%s)" % said)
	for d in BattleRules.CONDITIONS:
		_check(Loc.t("say." + d.id) != "say." + d.id, "condition '%s' has a sentence" % d.id)
	for d in BattleRules.TARGETS:
		_check(Loc.t("say.to." + d.id) != "say.to." + d.id, "target '%s' has a sentence" % d.id)
	# Skills from the supply: the next free place, then one that only holds a suggestion, with a fitting rule.
	var skills_page: GDScript = load("res://src/presentation/team/team_skills.gd")
	var limit := int(DB.get_entry("classes", "warrior").active_slots)
	c.slots_by_class["warrior"] = [{"skill": "slash"}, {"skill": "fire_slash"}]
	_check(skills_page.next_place(c) == 2, "a skill goes to the next free place")
	while c.active_slots().size() < limit:
		c.active_slots().append({"skill": "slash"})
	_check(skills_page.next_place(c) == 1, "a full bar gives up a skill nobody knows yet")
	c.active_slots()[1] = {"skill": "slash"}
	_check(skills_page.next_place(c) == -1, "known skills stay")
	_check(skills_page.rule_for(c, "slash").has_all(["skill", "condition", "value", "target"]), "every skill comes with a rule")
	# Places in the formation: kept per team, swapped, and the same row in another formation.
	state.set_team_formation(0, "triangle")
	_check(state.places_of(0) == [0, 1, 2], "without a choice the order of the team counts")
	var who: Array = state.members(0)
	state.set_place(0, who[2], 0)
	_check(state.places_of(0) == [2, 1, 0], "two members change places (%s)" % [state.places_of(0)])
	state.set_team_formation(0, "diamond")
	_check(state.places_of(0)[2] == 0 and not state.places_of(0).has(3), "a new formation keeps the rows (%s)" % [state.places_of(0)])
	state.set_place(0, who[0], 3)
	state.remove_from_team(0, who[1])
	_check(state.places_of(0) == [3, 0], "the others stay where they are")
	state.add_to_team(0, who[1])
	_check(state.places_of(0) == [3, 0, 1], "who joins takes the first free place")
	state.set_team_formation(0, "line_across")
	var taken: Array = state.places_of(0)
	taken.sort()
	_check(taken == [0, 1, 2], "everybody has a place of the new formation")
	state.set_team_formation(0, "triangle")
	state.set_place(0, who[2], 0)
	var units: Array = state._team_units([])
	var placed := CombatSimulator.new().simulate(units, [CombatantFactory.from_monster("slime", 1)], 5, "green_forest", "triangle", "triangle")
	var start: Dictionary = placed.events[0]
	var at: int = state.teams[0].members.find(who[2].id)
	_check(range(3).all(func(i): return start.units[at].pos.x >= start.units[i].pos.x), "the one on the front place starts in front")
	# The class wheel: every class grows in the tree of a base class, step by step.
	var ring: Control = load("res://src/presentation/team/class_ring.gd").new()
	ring.c = c
	for k in DB.get_all("classes"):
		ring._stages[k.id] = Archive.KNOWN
	ring._ids = Archive.roots()
	for k in DB.get_all("classes"):
		var way: Array = ring._way_to(k.id)
		var steps := range(1, way.size()).all(func(i): return ring.followers(way[i - 1]).has(way[i]))
		_check(way.back() == k.id and ring._ids.has(way[0]) and steps, "class '%s' has a place in the tree (%s)" % [k.id, way])
	ring._stages["knight"] = Archive.SHADOW
	ring._stages["weapon_master"] = Archive.HINT
	_check(not ring.followers("warrior").has("knight") and ring.followers("weapon_master").is_empty(), "the tree shows the next step only")
	ring.free()
	state.free()


## Two teams hunt in two areas at the same time; nobody has to watch.
func _check_trips() -> void:
	var gs: Node = root.get_node("GameState")
	gs.new_game(21)
	for i in 3:
		var c: CharacterData = CharacterData.from_dict(gs.roster[i].to_dict())
		c.id = "second_%d" % i
		gs.roster.append(c)
	gs.add_team()
	for i in 3:
		gs.add_to_team(1, gs.roster[-1 - i])
	gs.area_id = "green_forest"
	gs.start_expedition()
	gs.choose_team(1)
	gs.area_id = "collapsed_shaft"
	gs.start_expedition()
	_check(gs.trips.size() == 2 and gs.team_in("green_forest") == 0 and gs.team_in("collapsed_shaft") == 1, "one team per area")
	_check(not gs.add_to_team(1, gs.roster[0]) and gs.members(0).size() == 3, "who is out stays together")
	gs.watch("green_forest", false)
	gs.watch("collapsed_shaft", true)
	var news := {"n": 0}
	var hear := func(area: String, _lines: Array): news.n += 1 if area == "green_forest" else 100
	gs.trip_news.connect(hear)
	var xp: int = gs.roster[0].xp
	var other: int = gs.roster[-1].xp
	for i in 4:
		gs._process(1000.0)
	gs.trip_news.disconnect(hear)
	var trip: Dictionary = gs.trips.green_forest
	_check(news.n == 4 and trip.won + int(trip.exp.over) >= 3 and gs.roster[0].xp > xp and gs.roster[-1].xp == other, "the team alone goes on, the watched one waits (%d)" % news.n)
	_check(trip.wait > 2.0, "the next fight takes its time (%.1f s)" % trip.wait)
	# Visiting it again shows where everybody is by now.
	var view: Control = load("res://src/presentation/battle/explore_view.gd").new()
	view.area_id = "green_forest"
	view.skip_fx = true
	view.setup(trip.exp.snapshot()[0])
	var groups := {}
	for segment in view.segments:
		groups.merge(segment.groups)
	var waiting: Array = trip.exp._encounters.filter(func(e): return e.has("units"))
	_check(groups.keys() == waiting.map(func(e): return e.units[0].uid), "returning to a hunt shows only the remaining groups")
	_check(view.map_number == trip.exp.map_number and trip.exp._team.all(func(u): return view.units[u].pos == trip.exp._pos[u]), "the picture starts where the team is")
	_check(view._cells.size() == trip.exp.trail.world.cells.size(), "with the whole world around it")
	gs.watch("green_forest", true)
	gs.area_id = "green_forest"
	for i in 6:
		for e in gs.next_stretch():
			view.apply_event(e)
		if trip.exp.over:
			break
	_check(trip.exp._team.all(func(u): return view.units[u].pos == trip.exp._pos[u]), "and goes on from there")
	view.free()
	# A beaten team comes home by itself, the other one stays out.
	gs.watch("green_forest", false)
	trip.exp.over = true
	gs.send_home(0)
	gs._process(1000.0)
	_check(not gs.trips.has("green_forest") and gs.is_recovering(0) and not gs.is_recovering(1) and gs.ill_team() == 0 and gs.trips.size() == 1, "every team has its own way home")
	gs.save_game()
	gs.load_game()
	_check(gs.trips.size() == 1 and gs.team_in("collapsed_shaft") == 1 and gs.is_recovering(0), "after loading the ill are still ill, the other team waits in its area")
	gs._process(0.1)
	_check(gs.trips.collapsed_shaft.exp != null and gs._team_units().size() == 3, "and explores again")
	_check_travel(gs)
	var page: GDScript = load("res://src/presentation/battle/hunt_panel.gd")
	var hunt: Control = page.new()
	root.add_child(hunt)
	hunt.size = Vector2(540, 1000)
	for only in [false, true]:
		hunt.open(only)
		hunt._rebuild()
		_check(page.areas_of(hunt.place).any(func(a): return a.id == gs.area_id), "an area of the place is chosen")
		for a in page.areas_of(hunt.place):
			hunt._choose(a.id)
			hunt._rebuild()
			_check(hunt._window == a.id and hunt._window_list.get_child_count() >= 6, "the window of '%s' shows team, monsters and finds" % a.id)
	_check(page.areas_of("hole").map(func(a): return a.id) == ["collapsed_shaft", "waterfall_grotto", "volcano"] and page.areas_of("land").size() == 3, "the hole leads only to what lies in it")
	hunt.free()
	gs.new_game(7)


## The way into an area and back takes its time, also while the game is closed.
func _check_travel(gs: Node) -> void:
	gs.new_game(7)
	gs.area_id = "beach"
	gs.depart()
	var trip: Dictionary = gs.trips.beach
	gs._process(0.1)
	_check(gs.travel_time() == 10.0 and trip.exp == null and gs.way_done(trip) < 0.2 and gs.way_left(trip) >= 9, "the team walks to the beach")
	trip.from -= 4.0
	trip.until -= 4.0
	gs.call_home("beach")
	_check(not gs.trips.has("beach") and trip.home and gs.way_left(trip) <= 5 and is_equal_approx(snappedf(gs.way_done(trip), 0.1), 0.4) and gs.is_away(), "called back halfway it returns from there")
	trip.until -= 20.0
	gs._process(0.1)
	_check(gs.trips.is_empty(), "and is home at last")
	gs.depart()
	gs.trips.beach.from -= 20.0
	gs.trips.beach.until -= 20.0
	gs.save_game()
	gs.load_game()
	_check(gs.trips.has("beach") and gs.trips.beach.exp == null and gs.way_done(gs.trips.beach) == 1.0, "with the game closed it arrives and waits")
	gs._process(0.1)
	_check(gs.trips.beach.exp != null, "then it starts to explore")
	for area in DB.get_all("areas"):
		_check(area.has("map_at") and area.has("way") and gs.travel_time(area.id) > 0.0 and ResourceLoader.exists("res://assets/ui/style/area_%s.png" % area.id), "area '%s' lies on a map" % area.id)
	gs.call_home("beach")
	var at_home: Dictionary = gs.trips.values()[0]
	at_home.until = 1.0
	gs.save_game()
	gs.load_game()
	gs._process(0.1)
	_check(gs.trips.is_empty(), "the way home goes on with the game closed")
	_check(gs.finds.is_empty(), "nothing found yet")
	gs._now = {"area": "beach", "items": {}}
	gs._note("wild_herb")
	gs._now = {}
	_check(gs.finds.beach.has("wild_herb"), "finds are noted for their area")


## Hidden places: found on the way, reachable, and the wall is gone afterwards.
func _check_secrets() -> void:
	_check(Expedition.finds_secrets(["trapper"]) and Expedition.finds_secrets(["tracker"]) and not Expedition.finds_secrets(["warrior"]), "trappers and what grows out of them have an eye for switches")
	var gs: Node = root.get_node("GameState")
	for area_id in ["green_forest", "collapsed_shaft", "waterfall_grotto", "stone_hills", "beach", "volcano"]:
		var area := DB.get_entry("areas", area_id)
		var chance: float = area.explore.secret_chance
		_check(is_equal_approx(chance, 0.005) and is_equal_approx(area.explore.secret_chance_keen, 0.00667), "1 of 200, with the right class 1 of 150")
		var known: Dictionary = area.terrain.deco.items.merged(area.terrain.get("deco_big", {}).get("items", {}))
		_check(area.explore.secret_doors.all(func(d): return known.has(d[0])), "pictures of the hidden walls")
		var boss: Dictionary = area.get("boss", {})
		area.erase("boss")
		area.explore.secret_chance = 1.0
		gs.new_game(5)
		for c in gs.roster:
			c.xp = 60000  # strong enough to get around
		gs.area_id = area_id
		var found := 0
		var view: Control = load("res://src/presentation/battle/explore_view.gd").new()
		view.area_id = area_id
		view.setup(gs.start_expedition()[0])
		for i in 14:
			var events: Array = gs.next_stretch()
			var seen := {}
			for e in events:
				if e.type == "secret_seen":
					_check(view.switches.has(e.pos), "the switch lies there")
				if e.type == "secret_open":
					_check(view._obstacles.has(e.pos) and view._obstacles.has(e.chest) and BattleRules.distance(e.pos, e.chest) == 1, "the wall hides the chest")
					_check(not view.chests.has(e.chest), "no treasure marker before the passage opens")
					seen = e
				if e.type == "chest" and not seen.is_empty():
					found += 1
					_check(e.pos == seen.chest and gs.expedition._pos[e.uid] == seen.pos and not view._obstacles.has(e.pos), "somebody stands where the wall was")
				var revision: int = view.revision
				view.apply_event(e)
				if e.type == "secret_open":
					_check(view.revision > revision and view.chests.has(e.chest), "the opened passage refreshes the map and reveals the chest")
			if gs.expedition.over:
				break
		_check(found >= 2 * mini(gs.expedition.map_number, 4), "hidden places in %s (%d on %d maps)" % [area_id, found, gs.expedition.map_number])
		view.free()
		area.explore.secret_chance = chance
		if not boss.is_empty():
			area["boss"] = boss
	gs.new_game(7)


## Every sign of the texts is in our fonts: the web has no others.
func _check_signs() -> void:
	var font := PaperBox.font()
	var missing := {}
	var look := func(text: String) -> void:
		for ch in text:
			if ch.unicode_at(0) > 126 and not font.has_char(ch.unicode_at(0)) and not font.fallbacks[0].has_char(ch.unicode_at(0)):
				missing[ch] = true
	for file in DirAccess.get_files_at("res://data/i18n"):
		look.call(FileAccess.get_file_as_string("res://data/i18n/" + file))
	look.call("▲▼✓×·‹›–×")
	_check(missing.is_empty(), "signs without a picture: %s" % [missing.keys()])

extends Node
## Meta module root: roster, inventory, hunts, save/load. Autoloaded as GameState.
## All rule decisions are delegated to core (StatCalculator, LearningSystem, CombatSimulator).

signal changed
signal language_changed
## Something happened that has a sound (effect of data/sounds).
signal heard(effect: String)
signal volumes_changed
## A team out hunting has moved on by itself; `lines` = what happened (Loc.msg dictionaries). Its own signal,
## so open pages are not rebuilt all the time.
signal trip_news(area: String, lines: Array)
## A team nobody watched was beaten or could not go on and is home again; `text` tells it.
signal trip_ended(area: String, text: String)

const SAVE_VERSION := 2
const SAVE_PATH := "user://save.json"

var roster: Array[CharacterData] = []
## item_id -> count owned
var inventory: Dictionary = {}
var gold := 0
## Built stage per house (data/interiors), see house_stage().
var houses: Dictionary = {}
## "music" and "effects", 0 to 1; missing = as Sound starts.
var volumes: Dictionary = {}
## What the team takes along: house -> { "id" (its "options"), "left" (hunts it still lasts) }.
var supplies: Dictionary = {}
## Dish the team has eaten, {} = none.
var meal: Dictionary:
	get:
		return supplies.get("tavern", {})
	set(m):
		supplies["tavern"] = m
## Failed tries since the last success: house -> count.
var forge_fails: Dictionary = {}
## Monster book: monster id -> how often it was beaten.
var known_monsters: Dictionary = {}
## What has been found in an area so far: area id -> { item id: true }.
var finds: Dictionary = {}
var area_id: String = ""
var battle_counter: int = 0
var base_seed: int = 0
const TEAM_NAME_MAX := 14
## Teams: [{ "members": [character ids], "formation": id, "name": own name if it has one,
## "places": {character id: place in the formation}, see places_of }]. A character belongs to one team at most.
var teams: Array = []
## The team that sets out.
var team_index := 0
## Formation of that team (data/formations).
var formation_id: String:
	get:
		return teams[team_index].formation if not teams.is_empty() else "triangle"
	set(id):
		if not teams.is_empty():
			teams[team_index]["formation"] = id
## Teams out hunting, one per area: area id -> { "area", "out" (character id -> plan() it set out with, changes
## made meanwhile wait until it is home), "formation", "places", "supplies" (options that count on this hunt), "exp"
## (Expedition of an area with "explore", else null), "watched" (its screen is open and asks for the next
## piece itself), "wait" (seconds until the next one otherwise), "won", "gold", "items" }. Not saved.
var trips := {}
## The trip whose fight is being worked out; {} = the team at home.
var _now := {}
var _last_encounter_formation := ""
## Way home and stay in the house of healing of the chosen team after a lost fight: { "from", "home", "well" }
## in Unix seconds, {} = fit. Every team has its own (teams[i].recovery).
var recovery: Dictionary:
	get:
		return teams[team_index].get("recovery", {}) if not teams.is_empty() else {}
	set(v):
		teams[team_index]["recovery"] = v
## Side quests, see data/quests.
var quests := QuestLog.new()
## Running exploration of the chosen area; null = nobody is there.
var expedition: Expedition:
	get:
		return trips.get(area_id, {}).get("exp")


func _ready() -> void:
	ClassRules.quests = quests
	if not load_game():
		new_game()


func new_game(seed_value: int = -1) -> void:
	roster.clear()
	for d in DataRegistry.get_all("characters"):
		var c := CharacterData.new()
		c.id = d.id
		c.display_name = d.get("name", d.id)
		c.race_id = d.get("race", CharacterData.DEFAULT_RACE)
		c.body = d.get("body", "male")
		c.hair = d.get("hair", []).duplicate()
		c.active_class_id = d.get("class", "")
		c.affinity = d.get("affinity", {}).duplicate()
		c.weapon_id = d.get("weapon", "")
		c.armor_id = d.get("armor", "")
		c.offhand_id = d.get("offhand", "")
		c.head_id = d.get("head", "")
		c.gear = d.get("gear", {}).duplicate()
		c.personality_trait_id = d.get("trait", "")
		roster.append(c)
	inventory = {}
	var start_inv: Dictionary = DataRegistry.bal("new_game/inventory", {})
	for item_id in start_inv:
		inventory[item_id] = int(start_inv[item_id])
	gold = int(DataRegistry.bal("economy/start_gold", 0))
	area_id = DataRegistry.bal("new_game/start_area", "")
	houses = {}
	quests.restore({})
	supplies = {}
	forge_fails = {}
	known_monsters = {}
	finds = {}
	battle_counter = 0
	base_seed = seed_value if seed_value >= 0 else randi()
	teams = [{"members": roster.slice(0, team_slots()).map(func(c): return c.id), "formation": "triangle"}]
	team_index = 0
	trips = {}
	_now = {}
	save_game()
	changed.emit()


# --- Equipment & classes -------------------------------------------------------

func equipped_count(item_id: String, except: CharacterData = null) -> int:
	var n := 0
	for c in roster:
		if c != except:
			n += c.copies(item_id)
	return n


## item_id -> who has a copy: [{ "name", "active" (worn right now), "sets" (their numbers from 1) }].
func equipped_map() -> Dictionary:
	var result := {}
	for c in roster:
		var seen := {}
		for item_id in c.gear_ids() + c.other_sets.values().map(func(s): return CharacterData.ids_of(s)).reduce(func(a, b): return a + b, []):
			if seen.has(item_id):
				continue
			seen[item_id] = true
			var worn: int = c.gear_ids().count(item_id)
			var sets := range(MAX_SETS).filter(func(i): return CharacterData.ids_of(c.set_at(i)).has(item_id)).map(func(i): return i + 1)
			for k in c.copies(item_id):
				result.get_or_add(item_id, []).append({"name": c.display_name, "id": c.id, "active": k < worn, "sets": sets})
	return result


# --- Teams -------------------------------------------------------------------------

const MAX_SETS := 3


func character(id: String) -> CharacterData:
	for c in roster:
		if c.id == id:
			return c
	return null


func members(index: int = -1) -> Array:
	return teams[team_index if index < 0 else index].members.map(character).filter(func(c): return c != null)


## Places in a team; more come later (balance team/slots_max is the end).
func team_slots() -> int:
	return int(DataRegistry.bal("team/slots", 3))


func team_of(c: CharacterData) -> int:
	return teams.find_custom(func(t): return t.members.has(c.id))


func add_to_team(index: int, c: CharacterData) -> bool:
	if is_away(c) or not team_trip(index).is_empty():
		return false  # who is out hunting stays together
	if teams[index].members.has(c.id) or teams[index].members.size() >= team_slots():
		return false
	for t in teams.size():
		if t == index or teams[t].members.has(c.id):
			_keep_places(t)
		teams[t].members.erase(c.id)
		teams[t].get("places", {}).erase(c.id)
	teams[index].members.append(c.id)
	_after_change()
	return true


func remove_from_team(index: int, c: CharacterData) -> void:
	if is_away(c):
		return
	_keep_places(index)
	teams[index].places.erase(c.id)
	teams[index].members.erase(c.id)
	_after_change()


func add_team() -> void:
	if teams.size() < int(DataRegistry.bal("team/teams_max", 5)):
		teams.append({"members": [], "formation": "triangle"})
		_after_change()


func remove_team(index: int) -> void:
	if teams.size() > 1 and team_trip(index).is_empty():
		teams.remove_at(index)
		team_index = clampi(team_index - (1 if index < team_index else 0), 0, teams.size() - 1)
		_after_change()


func choose_team(index: int) -> void:
	team_index = index
	_after_change()


## The name the player gave the team, else "Team 1".
func team_name(index: int) -> String:
	var own := String(teams[index].get("name", ""))
	return own if own != "" else Loc.t("ui.team.team", {"n": index + 1})


## An empty name gives the team its number back.
func set_team_name(index: int, text: String) -> void:
	teams[index]["name"] = " ".join(text.split(" ", false)).left(TEAM_NAME_MAX).strip_edges()
	_after_change()


func set_team_formation(index: int, id: String) -> void:
	var now := Formation.moved(teams[index].formation, id, places_of(index))
	teams[index].formation = id
	_keep_places(index, now)
	_after_change()


## Place in the formation of every member, in the order of the members. Who has none yet, or one this
## formation does not have, takes the first free one.
func places_of(index: int) -> Array:
	var team: Dictionary = teams[index]
	var count := maxi(DataRegistry.get_entry("formations", team.formation).get("slots", []).size(), team.members.size())
	var out := []
	for id in team.members:
		var p := int(team.get("places", {}).get(id, -1))
		out.append(p if p >= 0 and p < count and not out.has(p) else -1)
	for i in out.size():
		if out[i] < 0:
			out[i] = range(count).filter(func(p): return not out.has(p))[0]
	return out


## Puts a member on a place; whoever stands there changes over to the old one. A team that is out
## stands like that from the next time on.
func set_place(index: int, c: CharacterData, place: int) -> void:
	var now := places_of(index)
	var i: int = teams[index].members.find(c.id)
	if i < 0 or now[i] == place:
		return
	var other := now.find(place)
	if other >= 0:
		now[other] = now[i]
	now[i] = place
	_keep_places(index, now)
	_after_change()


func _keep_places(index: int, places := places_of(index)) -> void:
	var kept := {}
	for i in places.size():
		kept[teams[index].members[i]] = places[i]
	teams[index]["places"] = kept


# --- Away and back -----------------------------------------------------------------

func is_away(c: CharacterData = null) -> bool:
	return not trips.is_empty() if c == null else not trip_of(c).is_empty()


## The hunt a character is on, {} = at home.
func trip_of(c: CharacterData) -> Dictionary:
	for t in trips.values():
		if t.out.has(c.id):
			return t
	return {}


func team_trip(index: int) -> Dictionary:
	for c in members(index):
		if is_away(c):
			return trip_of(c)
	return {}


## Number of the team that is in an area, -1 = nobody.
func team_in(area: String) -> int:
	return range(teams.size()).filter(func(i): return trips.has(area) and is_same(team_trip(i), trips[area])).reduce(func(_a, i): return i, -1)


## True if something about this character waits for the way home.
func has_open_changes(c: CharacterData) -> bool:
	return is_away(c) and (not c.planned_fusions.is_empty() or JSON.stringify(trip_of(c).out[c.id]) != JSON.stringify(c.plan()))


## Runs `what` with the character as it set out, afterwards the new plans hold again.
func _as_out(c: CharacterData, what: Callable) -> Variant:
	var trip := trip_of(c)
	if trip.is_empty():
		return what.call()
	var planned := c.plan()
	c.follow_plan(trip.out[c.id])
	var had: Array = c.passives.duplicate()
	var result: Variant = what.call()
	trip.out[c.id] = c.plan()
	var learned: Array = c.passives.filter(func(p): return not had.has(p))
	c.follow_plan(planned)
	c.passives.append_array(learned.filter(func(p): return not c.passives.has(p)))
	return result


## From now on the chosen team is in the chosen area and fights as it is; changes wait for come_home().
func set_out() -> void:
	var trip := {"area": area_id, "out": {}, "formation": formation_id, "places": {}, "supplies": [], "exp": null, "watched": true, "wait": 0.0, "won": 0, "gold": 0, "items": {}, "from": 0.0, "until": 0.0, "home": false, "start": 0.0}
	trips.erase(area_id)
	_keep_places(team_index)
	trip.places = teams[team_index].places.duplicate()
	for c in members():
		c.active_slots()
		trip.out[c.id] = c.plan()
	trips[area_id] = trip


## Seconds on the way from the town into an area.
func travel_time(area := area_id) -> float:
	return float(DataRegistry.bal("travel/" + area, 0))


## The chosen team sets out for the chosen area and explores it by itself as soon as it is there. The way
## takes its time also while the game is closed.
func depart() -> void:
	var used := _use_supplies()
	set_out()
	var trip: Dictionary = trips[area_id]
	trip.supplies = used
	trip.watched = false
	trip.from = Time.get_unix_time_from_system()
	trip.until = trip.from + travel_time()
	heard.emit("team_off")
	_after_change()


## Calls a team home; it walks back from where it is. Returns news if it is home at once.
func call_home(area := area_id) -> Array:
	var trip: Dictionary = trips.get(area, {})
	if trip.is_empty() or trip.home:
		return []
	var there := way_done(trip)
	var time := travel_time(area) * there
	if time <= 0.0:
		return come_home(area)
	trips.erase(area)  # another team may go there now
	trips["home:" + String(trip.out.keys()[0])] = trip
	trip.merge({"home": true, "watched": false, "exp": null, "start": there, "from": Time.get_unix_time_from_system()}, true)
	trip.until = trip.from + time
	_after_change()
	return []


## Where a team is between the town (0) and its area (1).
func way_done(trip: Dictionary) -> float:
	if not trip.home and (trip.exp != null or trip.until <= 0.0):
		return 1.0
	var now := Time.get_unix_time_from_system()
	if now < trip.from:  # the device clock was set back: start this way over
		trip.until += now - trip.from
		trip.from = now
	var share := clampf((now - trip.from) / maxf(0.001, trip.until - trip.from), 0.0, 1.0)
	return trip.start * (1.0 - share) if trip.home else share


## Seconds until a team is where it walks to.
func way_left(trip: Dictionary) -> int:
	return 0 if trip.exp != null else ceili(maxf(0.0, trip.until - Time.get_unix_time_from_system()))


## The team of an area is back in town: from now on all its changes count.
func come_home(area := area_id) -> Array:
	var who: Array = trips[area].out.keys().map(character) if trips.has(area) else roster
	var at: String = trips[area].area if trips.has(area) else area
	trips.erase(area)
	if trips.is_empty():
		quests.arrive()
	else:
		quests.arrive(at)
	var messages := []
	for c in who:
		for id in c.planned_fusions:
			var msg := LearningSystem.fuse(c, id)
			if msg != "":
				messages.append(msg)
		c.planned_fusions = []
	_after_change()
	return messages


# --- Equipment sets ----------------------------------------------------------------

## Sets every character may have: one, and one more for each crafting class somebody has brought to
## the level in balance team/set_craft_level.
func set_count() -> int:
	var need := int(DataRegistry.bal("team/set_craft_level", 5))
	var n := 1
	for cls in DataRegistry.get_all("classes"):
		if cls.get("craft", false) and roster.any(func(c): return c.class_xp.has(cls.id) and c.class_level(cls.id) >= need):
			n += 1
	return mini(n, MAX_SETS)


func use_set(c: CharacterData, index: int) -> void:
	if index < 0 or index >= set_count():
		return
	c.use_set(index)
	_drop_unfit(c)
	LearningSystem.fill_free_slots(c)
	_after_change()


## What the class cannot wear goes back into the inventory.
func _drop_unfit(c: CharacterData) -> void:
	for slot in SLOT_KEYS:
		var item := worn_in(c, slot)
		if item != "" and (not fits_slot(c, item, slot) or (slot == "offhand" and not _offhand_fits(c.weapon_id, item))):
			_put(c, slot, "")


func worn_in(c: CharacterData, slot: String, of_set := -1) -> String:
	var s := c.set_at(c.set_index if of_set < 0 else of_set)
	return s.get("gear", {}).get(slot, "") if slot in GEAR_SLOTS else s.get(slot, "")


func fits_slot(c: CharacterData, item_id: String, slot: String) -> bool:
	var keys: Array = SLOT_KEYS[slot]
	return slot_types(c, slot).has(DataRegistry.get_entry("items", item_id).get(keys[1], ""))


## Item types that go into a slot for the character's class.
func slot_types(c: CharacterData, slot: String) -> Array:
	var keys: Array = SLOT_KEYS[slot]
	return keys[2] if keys[0] == "" else DataRegistry.get_entry("classes", c.active_class_id).get(keys[0], [])


func _put(c: CharacterData, slot: String, item_id: String) -> void:
	if slot in GEAR_SLOTS:
		c.gear[slot] = item_id
	else:
		c.set({"weapon": "weapon_id", "armor": "armor_id", "offhand": "offhand_id", "head": "head_id"}[slot], item_id)


## For the choice in a slot: [{ "item", "free" (copies nobody has), "wearers" (as in equipped_map) }],
## the ones worn by others included. "blocked": the weapon needs both hands.
func slot_choices(c: CharacterData, slot: String) -> Array:
	var worn := equipped_map()
	var out := []
	for item_id in inventory:
		if not fits_slot(c, item_id, slot):
			continue
		out.append({"item": item_id, "free": int(inventory[item_id]) - equipped_count(item_id), "wearers": worn.get(item_id, []),
			"blocked": slot == "offhand" and not _offhand_fits(c.weapon_id, item_id)})
	return out


## Puts an item on; without a free copy the wearer named in `from` hands his over.
func take(c: CharacterData, item_id: String, slot: String, from: String = "") -> void:
	var owner := character(from) if from != "" else null
	if owner != null and owner != c:
		owner.give_up(item_id)
	equip(c, item_id, slot)


## Puts count copies of an item into the inventory as far as the grid has room.
## Returns how many fit.
func add_item(item_id: String, count: int = 1, notify: bool = true) -> int:
	var have := int(inventory.get(item_id, 0))
	var free := InventoryModel.capacity() - InventoryModel.slots_used(inventory)
	var added := 0
	while added < count:
		var extra := InventoryModel.slots_for(item_id, have + added + 1) - InventoryModel.slots_for(item_id, have + added)
		if extra > free:
			break
		free -= extra
		added += 1
	if added > 0:
		inventory[item_id] = have + added
		if notify:
			_after_change()
	return added


# --- Side quests ---------------------------------------------------------------------

## Quests somebody in this house has to offer or waits for, "" = all houses.
func quests_at(house: String = "") -> Array:
	return DataRegistry.get_all("quests").filter(func(q): return (house == "" or q.giver == house) and house_stage(q.giver) > 0 and quests.status(q.id) in ["open", "active"]).map(func(q): return q.id)


## True if a talk in this house leads on: a new quest, or one that can be handed in.
func has_quest_mark(house: String) -> bool:
	return quests_at(house).any(func(id): return quests.status(id) == "open" or quests.is_ready(id, free_count))


func take_quest(id: String) -> void:
	quests.take(id)
	_after_change()


## Hands everything over: the class is open to all, the house begins its work, a first tool comes along.
func finish_quest(id: String) -> bool:
	if not quests.is_ready(id, free_count):
		return false
	var q := DataRegistry.get_entry("quests", id)
	_pay({"items": q.get("items", {})})
	quests.finish(id)
	if q.has("opens"):
		houses[q.opens] = maxi(1, house_stage(q.opens))
	add_item(q.reward, 1, false)
	heard.emit("quest")
	_after_change()
	return true


## The quest that opens a closed house, "" = none.
func house_quest(house: String) -> String:
	for q in DataRegistry.get_all("quests"):
		if q.get("opens", "") == house:
			return q.id
	return ""


## Saves from before there were quests: what has been opened or learned another way counts as done.
func _quests_of_old_save() -> void:
	for q in DataRegistry.get_all("quests"):
		if roster.any(func(c): return c.class_xp.has(q["class"]) or c.active_class_id == q["class"]) or (q.has("opens") and house_stage(q.opens) > 0) \
				or (q.get("action", "") == "cook" and (not meal.is_empty() or house_stage("tavern") > 1)):
			quests.finish(q.id)


# --- Houses and kitchen --------------------------------------------------------------

func house_stage(id: String) -> int:
	return int(houses.get(id, DataRegistry.get_entry("interiors", id).get("start_stage", 0)))


## What the next stage costs: { "gold", "items": { id: count } }, {} = fully extended.
func house_cost(id: String) -> Dictionary:
	var costs: Array = DataRegistry.get_entry("interiors", id).get("costs", [])
	var s := house_stage(id)
	return costs[s] if s < costs.size() and costs[s] != null else {}


func can_pay(cost: Dictionary) -> bool:
	return gold >= int(cost.get("gold", 0)) and cost.items.keys().all(func(i): return free_count(i) >= int(cost.items[i]))


func _pay(cost: Dictionary) -> void:
	gold -= int(cost.get("gold", 0))
	for i in cost.items:
		inventory[i] = int(inventory[i]) - int(cost.items[i])
		if inventory[i] <= 0:
			inventory.erase(i)


func extend_house(id: String) -> bool:
	var cost := house_cost(id)
	if cost.is_empty() or not can_pay(cost):
		return false
	_pay(cost)
	houses[id] = house_stage(id) + 1
	heard.emit("build")
	_after_change()
	return true


## An entry of a house's "options" (dish, potion, device, companion).
func option(house: String, id: String) -> Dictionary:
	for d in DataRegistry.get_entry("interiors", house).get("options", []):
		if d.id == id:
			return d
	return {}


## Hunts an option lasts: one more if the class of the house is in the team.
func option_hunts(house: String, d: Dictionary) -> int:
	return int(d.get("hunts", 1)) + (1 if in_team(DataRegistry.get_entry("interiors", house).get("class", "")) else 0)


## Who is meant right now: the team of the hunt being worked out, else the chosen one.
func _crew() -> Array:
	return members() if _now.is_empty() else _now.out.keys().map(character)


func in_team(class_id: String) -> bool:
	return _crew().any(func(c): return c.active_class_id == class_id)


## Buys an option for the next hunts; it replaces the one from the same house.
func prepare(house: String, id: String) -> bool:
	var d := option(house, id)
	if d.is_empty() or house_stage(house) < int(d.stage) or not can_pay(d):
		return false
	_pay(d)
	supplies[house] = {"id": id, "left": option_hunts(house, d)}
	_after_change()
	return true


func cook(id: String) -> bool:
	return prepare("tavern", id)


## A hunt begins: what has been prepared counts for it. Returns the options.
func _use_supplies() -> Array:
	var used := []
	for house in supplies.keys():
		if supplies[house].is_empty():
			continue
		used.append(option(house, supplies[house].id))
		supplies[house].left = int(supplies[house].left) - 1
		if supplies[house].left <= 0:
			supplies.erase(house)
	return used


# --- Forge ---------------------------------------------------------------------------

## Highest level anybody has in the class of the house.
func craft_level(house: String) -> int:
	var cls: String = DataRegistry.get_entry("interiors", house).get("class", "")
	return roster.map(func(c): return c.class_level(cls) if c.class_xp.has(cls) else 1).max()


## Every copy of the equipment that passes `wanted` (item id -> bool): [{ "item", "who" (character id, "" = nobody wears it), "n" }].
func copies_of(wanted: Callable) -> Array:
	var out := []
	for c in roster:
		var seen := {}
		for id in c.gear_ids() + c.other_sets.values().map(CharacterData.ids_of).reduce(func(a, b): return a + b, []):
			if not seen.has(id) and wanted.call(id):
				seen[id] = true
				out.append({"item": id, "who": c.id, "n": c.copies(id)})
	for id in inventory:
		if free_count(id) > 0 and ItemForge.is_equipment(id) and wanted.call(id):
			out.append({"item": id, "who": "", "n": free_count(id)})
	return out


func upgrade_chance(house: String, item_id: String) -> float:
	return ItemForge.chance(item_id, craft_level(house), int(forge_fails.get(house, 0)))


## Tries to lift one copy to the next quality. "" = not possible, "fail" (the item stays as it is,
## gold and material are gone, the next try is easier), else the new item id.
func upgrade_item(house: String, item_id: String, who: String = "", roll: float = randf()) -> String:
	var price := ItemForge.cost(house, item_id)
	if not _has_copy(item_id, who) or not ItemForge.fits(house, item_id) or price.is_empty() \
			or ItemForge.quality(item_id) >= house_stage(house) or not can_pay(price):
		return ""
	var works := roll < upgrade_chance(house, item_id)
	_pay(price)
	var result := "fail"
	if works:
		forge_fails.erase(house)
		result = _change_copy(item_id, who, {"quality": ItemForge.quality(item_id) + 1})
	else:
		forge_fails[house] = int(forge_fails.get(house, 0)) + 1
	heard.emit("forge" if works else "forge_fail")
	_after_change()
	return result


## Extra places the workshop can drill into one item.
func drill_limit() -> int:
	return clampi(house_stage("workshop") - 1, 0, 2)


func drill_item(item_id: String, who: String = "") -> String:
	var price := ItemForge.drill_cost(item_id)
	if not _has_copy(item_id, who) or not ItemForge.is_equipment(item_id) or ItemForge.parse(item_id).extra >= drill_limit() or not can_pay(price):
		return ""
	_pay(price)
	var result := _change_copy(item_id, who, {"extra": int(ItemForge.parse(item_id).extra) + 1})
	_after_change()
	return result


## The gem cutter works in the workshop as soon as his quest is done.
func can_set_gems() -> bool:
	return house_stage("workshop") > 0 and quests.is_done("gem_cutter")


func set_gem(item_id: String, who: String, gem: String) -> String:
	var gems: Array = ItemForge.parse(item_id).gems
	if not can_set_gems() or not _has_copy(item_id, who) or gems.size() >= ItemForge.places(item_id) or free_count(gem) <= 0 or not DataRegistry.get_entry("items", gem).has("gem"):
		return ""
	_pay({"items": {gem: 1}})
	var result := _change_copy(item_id, who, {"gems": gems + [gem]})
	_after_change()
	return result


## The gem goes back into the inventory.
func take_gem(item_id: String, who: String, index: int) -> String:
	var gems: Array = ItemForge.parse(item_id).gems
	if not can_set_gems() or not _has_copy(item_id, who) or index >= gems.size() or add_item(gems[index], 1, false) == 0:
		return ""
	gems.remove_at(index)
	var result := _change_copy(item_id, who, {"gems": gems})
	_after_change()
	return result


func _has_copy(item_id: String, who: String) -> bool:
	return free_count(item_id) > 0 if who == "" else character(who) != null and character(who).copies(item_id) > 0


func _change_copy(item_id: String, who: String, change: Dictionary) -> String:
	var new_id := ItemForge.with(item_id, change)
	inventory[item_id] = int(inventory[item_id]) - 1
	if inventory[item_id] <= 0:
		inventory.erase(item_id)
	inventory[new_id] = int(inventory.get(new_id, 0)) + 1
	if who != "":
		character(who).swap(item_id, new_id)
	return new_id


# --- Monster book --------------------------------------------------------------------

## Every beaten monster is noted, with a scholar in the team it counts twice.
## The first victory over a boss brings the area's one-time reward (data/areas "boss").
func _boss_reward(battle_log: BattleLog) -> Array:
	var boss: Dictionary = DataRegistry.get_entry("areas", _area()).get("boss", {})
	if boss.is_empty() or known_monsters.has(boss.monster) or not battle_log.defeated.any(func(d): return d.monster_id == boss.monster):
		return []
	var out := [Loc.msg("msg.boss_first", {"boss": Loc.name_of("monsters", boss.monster)})]
	gold += int(boss.first.gold)
	out.append(Loc.msg("msg.gold", {"gold": int(boss.first.gold)}))
	for id in boss.first.get("items", {}):
		var n := int(boss.first["items"][id])
		add_item(id, n, false)
		_note(id)
		out.append(Loc.msg("msg.loot", {"item": Loc.name_of("items", id) + (" x%d" % n if n > 1 else "")}))
	return out


func _note_monsters(battle_log: BattleLog) -> void:
	var n := 2 if in_team("scholar") else 1
	for d in battle_log.defeated:
		known_monsters[d.monster_id] = int(known_monsters.get(d.monster_id, 0)) + n


## Copies nobody wears, the ones that can be sold.
func free_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0)) - equipped_count(item_id)


## Buys one copy; false if the gold or the room in the inventory is missing.
func buy_item(item_id: String) -> bool:
	var price := ShopModel.price(item_id)
	if gold < price or add_item(item_id, 1, false) == 0:
		return false
	gold -= price
	heard.emit("coins")
	_after_change()
	return true


func sell_item(item_id: String) -> bool:
	if free_count(item_id) <= 0:
		return false
	gold += ShopModel.sell_price(item_id)
	heard.emit("coins")
	inventory[item_id] = int(inventory[item_id]) - 1
	if inventory[item_id] <= 0:
		inventory.erase(item_id)
	_after_change()
	return true


## Settings tab: fills the inventory with random test items (data/items/samples.json).
func add_sample_items() -> int:
	var samples := DataRegistry.get_all("items").filter(func(i): return i.get("sample", false))
	if samples.is_empty():
		return 0
	var rng := RandomNumberGenerator.new()
	var added := 0
	for k in int(DataRegistry.bal("inventory/sample_fill", 300)):
		var item: Dictionary = samples[rng.randi_range(0, samples.size() - 1)]
		var n := rng.randi_range(1, 12) if InventoryModel.stackable(item.id) else 1
		added += add_item(item.id, n, false)
	_after_change()
	return added


func remove_sample_items() -> void:
	for item_id in inventory.keys():
		if DataRegistry.get_entry("items", item_id).get("sample", false):
			inventory.erase(item_id)
	_after_change()


## Equipment slots: "head" (class head_types: helmet / hat), gear slots below, and "weapon" (class weapon_types, item weapon_type) and "armor" (class armor_types,
## item item_type, e.g. heavy_armor / robe).
## "offhand" (class offhand_types, item item_type, e.g. shield); a two-handed weapon (item_categories
## "hands": 2) leaves only off-hand items worn elsewhere ("anchor": "back", e.g. a quiver).
const SLOT_KEYS := {"weapon": ["weapon_types", "weapon_type"], "armor": ["armor_types", "item_type"], "offhand": ["offhand_types", "item_type"], "head": ["head_types", "item_type"],
	"hands": ["hands_types", "item_type"], "feet": ["feet_types", "item_type"],
	"ear1": ["", "item_type", ["earring"]], "ear2": ["", "item_type", ["earring"]],
	"neck": ["", "item_type", ["amulet"]], "belt": ["", "item_type", ["belt"]]}
## Slots in CharacterData.gear (not drawn on the figure). Jewellery fits every class (fixed types,
## third entry above), gloves and shoes depend on the class like armour.
const GEAR_SLOTS := ["hands", "feet", "ear1", "ear2", "neck", "belt"]


func _offhand_fits(weapon_id: String, offhand_id: String) -> bool:
	if offhand_id == "":
		return true
	var hands := int(InventoryModel.category_value(weapon_id, "hands", 1)) if weapon_id != "" else 1
	return hands < 2 or String(InventoryModel.category_value(offhand_id, "anchor", "hand")) == "back"


## Items this character could equip now in that slot (fits class, a free copy exists).
func equippable_items(c: CharacterData, slot: String = "weapon") -> Array:
	var keys: Array = SLOT_KEYS[slot]
	var types := slot_types(c, slot)
	var result := []
	for item_id in inventory:
		var item := DataRegistry.get_entry("items", item_id)
		var other: bool = c.gear.get("ear2" if slot == "ear1" else "ear1", "") == item_id if slot in ["ear1", "ear2"] else false
		if types.has(item.get(keys[1], "")) and int(inventory[item_id]) - equipped_count(item_id, c) > (1 if other else 0):
			if slot != "offhand" or _offhand_fits(c.weapon_id, item_id):
				result.append(item_id)
	return result


func equip(c: CharacterData, item_id: String, slot: String = "weapon") -> void:
	if item_id == "" or equippable_items(c, slot).has(item_id):
		_put(c, slot, item_id)
		if slot == "weapon" and not _offhand_fits(item_id, c.offhand_id):
			c.offhand_id = ""  # a two-handed weapon takes the shield hand
		if slot in ["weapon", "offhand"]:
			LearningSystem.fill_free_slots(c)
		heard.emit("equip")
		_after_change()


## A copy of the character with an item put on, to compare. Nothing is changed or saved.
func with_item(c: CharacterData, item_id: String, slot: String) -> CharacterData:
	var copy := CharacterData.from_dict(c.to_dict().duplicate(true))
	_put(copy, slot, item_id)
	if slot == "weapon" and not _offhand_fits(item_id, copy.offhand_id):
		copy.offhand_id = ""
	return copy


## A copy of the character in another class, dressed the way switch_class would do it.
func with_class(c: CharacterData, class_id: String) -> CharacterData:
	var copy := CharacterData.from_dict(c.to_dict().duplicate(true))
	_change_class(copy, class_id)
	return copy


func switch_class(c: CharacterData, class_id: String) -> void:
	if not DataRegistry.has_entry("classes", class_id) or not ClassRules.is_unlocked(c, class_id):
		return
	_change_class(c, class_id)
	_after_change()


func _change_class(c: CharacterData, class_id: String) -> void:
	c.active_class_id = class_id
	var cls := DataRegistry.get_entry("classes", class_id)
	if not cls.get("weapon_types", []).has(DataRegistry.get_entry("items", c.weapon_id).get("weapon_type", "")):
		c.weapon_id = ""
		var options := equippable_items(c)
		# rather a weapon that teaches this class something
		var teaching := options.filter(func(id): return DataRegistry.get_entry("items", id).get("teaches", []).any(
				func(t): return LearningSystem.fits_class(LearningSystem.skill_data(t), class_id)))
		if not options.is_empty():
			c.weapon_id = teaching[0] if not teaching.is_empty() else options[0]
	if not cls.get("armor_types", []).has(DataRegistry.get_entry("items", c.armor_id).get("item_type", "")):
		c.armor_id = ""
		var options := equippable_items(c, "armor")
		if not options.is_empty():
			c.armor_id = options[0]
	if not cls.get("offhand_types", []).has(DataRegistry.get_entry("items", c.offhand_id).get("item_type", "")) \
			or not _offhand_fits(c.weapon_id, c.offhand_id):
		c.offhand_id = ""
		if cls.get("auto_offhand", false):  # the class needs its off-hand item (shield bearer)
			var options := equippable_items(c, "offhand")
			if not options.is_empty():
				c.offhand_id = options[0]
	if not cls.get("head_types", []).has(DataRegistry.get_entry("items", c.head_id).get("item_type", "")):
		c.head_id = ""
	for slot in ["hands", "feet"]:
		if not cls.get(SLOT_KEYS[slot][0], []).has(DataRegistry.get_entry("items", c.gear.get(slot, "")).get("item_type", "")):
			c.gear.erase(slot)
	LearningSystem.fill_free_slots(c)


func fuse(c: CharacterData, recipe_id: String) -> String:
	if is_away(c):  # out there the team still needs both skills
		if c.planned_fusions.has(recipe_id):
			c.planned_fusions.erase(recipe_id)
		else:
			c.planned_fusions.append(recipe_id)
		_after_change()
		return ""
	var before := ClassRules.unlocked(c)
	var msg := LearningSystem.fuse(c, recipe_id)
	for m in _unlock_messages(c, before):
		msg += "\n" + Loc.format_msg(m)
	_after_change()
	return msg


## One message for every class that has opened since `before` (ClassRules.unlocked).
func _unlock_messages(c: CharacterData, before: Array) -> Array:
	return ClassRules.unlocked(c).filter(func(id): return not before.has(id)).map(func(id):
		return Loc.msg("msg.class_unlocked", {"name": c.display_name, "class": Loc.name_of("classes", id)}))


func set_slot(c: CharacterData, index: int, slot: Dictionary) -> void:
	var slots := c.active_slots()
	while slots.size() <= index:
		slots.append({"skill": "", "condition": "always", "value": 0, "target": "nearest"})
	slots[index] = slot
	_after_change()


## Condition and target of the active class's basic skill: { "condition", "value", "target" }.
## All places at once, in a new order.
func set_slots(c: CharacterData, slots: Array) -> void:
	c.slots_by_class[c.active_class_id] = slots.duplicate(true)
	_after_change()


func set_basic_slot(c: CharacterData, slot: Dictionary) -> void:
	c.basic_slots[c.active_class_id] = slot
	_after_change()


func toggle_passive(c: CharacterData, skill_id: String, on: bool) -> void:
	if on and not c.passives.has(skill_id):
		c.passives.append(skill_id)
	elif not on:
		c.passives.erase(skill_id)
	_after_change()


## Switches the UI language (see Loc / data/i18n) and stores it in the save.
func set_language(code: String) -> void:
	Loc.set_language(code)
	save_game()
	language_changed.emit()


## Volume of music and effects, 0 to 1.
func set_volume(kind: String, value: float) -> void:
	volumes[kind] = value
	save_game()
	volumes_changed.emit()


## Settings tab: AI sprites are the default; off shows the classic figures (for comparison).
func set_ai_sprites(characters: bool, monsters: bool) -> void:
	Appearance.use_ai_sprites = characters
	CombatantFactory.use_ai_monsters = monsters
	_after_change()


func set_formation(id: String) -> void:
	set_team_formation(team_index, id)


func _after_change() -> void:
	save_game()
	changed.emit()


# --- Recovery --------------------------------------------------------------------

## The beaten team sets out for the house of healing. Called when the fight is worked out and again
## when it has been shown, so closing the game in between does not help.
func send_home(team := team_index) -> void:
	var now := Time.get_unix_time_from_system()
	var home := now + float(DataRegistry.bal("exploration/way_home", 25))
	teams[team]["recovery"] = {"area": team_trip(team).get("area", teams[team].get("recovery", {}).get("area", "")), "from": now, "home": home, "well": home + float(DataRegistry.bal("exploration/healing", 45)) * _healing_share()}
	save_game()


func _healing_share() -> float:
	var shares: Array = DataRegistry.bal("exploration/healing_stage", [1])
	return float(shares[mini(house_stage("healer"), shares.size() - 1)])


func is_recovering(team := team_index) -> bool:
	return recovery_left(team) > 0


## The team that was beaten last and is not well yet, -1 = nobody.
func ill_team() -> int:
	var best := -1
	for i in teams.size():
		if is_recovering(i) and (best < 0 or teams[i].recovery.from > teams[best].recovery.from):
			best = i
	return best


## Seconds until the team can set out again.
func recovery_left(team := team_index) -> int:
	var r: Dictionary = teams[team].get("recovery", {}) if team >= 0 else {}
	if r.is_empty():
		return 0
	var now := Time.get_unix_time_from_system()
	if now < r.from:
		send_home(team)  # the device clock was set back: start over instead of waiting for the old time
		r = teams[team].recovery
	return ceili(maxf(0.0, r.well - now))


## Share of the way to the house of healing already walked, 0..1.
func way_home_done(team := team_index) -> float:
	var r: Dictionary = teams[team].get("recovery", {}) if team >= 0 else {}
	if r.is_empty():
		return 1.0
	return clampf(inverse_lerp(r.from, r.home, Time.get_unix_time_from_system()), 0.0, 1.0)


## "Team 1 is on its way ..." / "Team 1 recovers ..." with the time left.
func recovery_text(team := team_index) -> String:
	var left := recovery_left(team)
	return Loc.t("ui.recovery.way" if way_home_done(team) < 1.0 else "ui.recovery.healing", {"team": team_name(team), "time": "%d:%02d" % [left / 60, left % 60]})


# --- Hunts -----------------------------------------------------------------------

## Runs one battle in the current area and applies all results.
## Returns { "log": BattleLog, "messages": Array of Loc.msg dictionaries }.
## `trip` = the team that is there; {} = the chosen team, straight from home.
func run_battle(trip: Dictionary = trips.get(area_id, {})) -> Dictionary:
	_now = trip
	battle_counter += 1
	var seed_value := hash([base_seed, battle_counter])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var area := DataRegistry.get_entry("areas", area_id)
	var encounter := _pick_encounter(area, rng)
	var encounter_formation := _last_encounter_formation
	var lr: Array = area.get("level_range", [1, 1])
	var team_b := []
	for monster_id in encounter:
		team_b.append(CombatantFactory.from_monster(monster_id, rng.randi_range(int(lr[0]), int(lr[1]))))
	if area.has("explore"):
		team_b = Expedition.roll_group(area, rng)
	var supplies_used := _use_supplies()
	if not trip.is_empty():
		trip.supplies = supplies_used
	var team_a := _team_units(supplies_used)
	# Monsters stand in a formation too (no bonuses): the encounter's own or a random one.
	var monster_formations := Formation.ids_for("monsters")
	var formation_b: String = encounter_formation if encounter_formation != "" else (monster_formations[rng.randi() % monster_formations.size()] if not monster_formations.is_empty() else "")
	var battle_log := CombatSimulator.new().simulate(team_a, team_b, seed_value, area_id, trip.get("formation", formation_id), formation_b)
	var messages := _apply_results(battle_log, rng)
	_now = {}
	save_game()
	changed.emit()
	return {"log": battle_log, "messages": messages}


## Area of the hunt being worked out.
func _area() -> String:
	return _now.get("area", area_id)


func _team_units(options: Array = _hunt().get("supplies", [])) -> Array:
	var who: Array = members() if _hunt().is_empty() else _hunt().out.keys().map(character)
	var units := who.map(func(c): return _as_out(c, func(): return CombatantFactory.from_character(c)))
	var places := places_of(team_index)
	for i in units.size():
		units[i]["slot"] = places[i] if _hunt().is_empty() else int(_hunt().places.get(who[i].id, i))
	for d in options:
		for i in units.size():
			var u: Dictionary = units[i]
			for stat in d.get("bonus", {}):
				u.stats[stat] = roundi(float(u.stats[stat]) * (1.0 + float(d.bonus[stat])))
			u.hp = u.stats.hp
			u.max_hp = u.stats.hp
			u["immune"] = u.get("immune", []) + d.get("immune", [])
			if i == 0 or not d.get("one", false):  # devices and companions come once per team
				u.rules.append_array(d.get("rules", []).duplicate(true))
				u.mods.append_array(d.get("mods", []).duplicate(true))
	return units


## The hunt being worked out, or the one in the chosen area.
func _hunt() -> Dictionary:
	return _now if not _now.is_empty() else trips.get(area_id, {})


## The chosen team sets out into the chosen area (needs "explore" in data/areas). Returns the first events.
func start_expedition() -> Array:
	var used := _use_supplies()
	set_out()
	trips[area_id].supplies = used
	return _begin(area_id)


## The team of an area has arrived and starts to explore.
func _begin(area: String) -> Array:
	var trip: Dictionary = trips[area]
	trip.exp = Expedition.new(area, hash([base_seed, battle_counter]), trip.formation)
	trip.exp.keen = Expedition.finds_secrets(trip.out.values().map(func(p): return p["class"]))
	_now = trip
	var events: Array = trip.exp.start(_team_units())
	_now = {}
	return events


## The next piece of the way with one encounter; its rewards are applied at once and announced in a
## "messages" event (Loc.msg dictionaries). `expedition.over` tells whether the team has to go home.
func next_stretch(area := area_id) -> Array:
	var trip: Dictionary = trips[area]
	_now = trip
	battle_counter += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([base_seed, battle_counter])
	var stretch: Dictionary = trip.exp.next(_team_units(), rng.seed)
	var messages := _apply_results(stretch.log, rng) if stretch.log != null else _open_chest(rng, stretch.get("secret", false))
	stretch.events.append({"turn": 0, "type": "messages", "list": messages})
	if stretch.log != null and stretch.log.winner == "b":
		send_home(maxi(0, team_in(area)))
	_now = {}
	save_game()
	if trip.watched:
		changed.emit()
	return stretch.events


## Teams nobody watches go on by themselves, as long as the game is open.
func _process(delta: float) -> void:
	for area in trips.keys():
		var trip: Dictionary = trips[area]
		if trip.home:
			if way_left(trip) == 0:
				var text := Loc.t("ui.trip.ended", {"team": team_name(_team_of_trip(trip)), "area": Loc.name_of("areas", trip.area)})
				trip_ended.emit(trip.area, "\n".join([text] + come_home(area)))
				return
			continue
		if trip.watched:
			continue
		if trip.exp == null:
			if way_left(trip) == 0:
				battle_counter += 1
				trip.wait = Expedition.seconds(_begin(area))
				trip_news.emit(area, [Loc.msg("msg.arrived", {"team": team_name(team_in(area))})])
				return
			continue
		trip.wait -= delta
		if trip.wait > 0.0:
			continue
		if trip.exp.over:
			_end_trip(area)
			return
		var events := next_stretch(area)
		trip.wait = Expedition.seconds(events)
		trip_news.emit(area, events[-1].list)
		return  # one fight per frame is enough work


func _end_trip(area: String) -> void:
	var team := team_in(area)
	var beaten := team >= 0 and is_recovering(team)
	var place := Loc.name_of("areas", area)
	come_home(area)
	trip_ended.emit(area, Loc.t("ui.trip.beaten" if beaten else "ui.trip.ended", {"team": team_name(team), "area": place}))


func _team_of_trip(trip: Dictionary) -> int:
	return range(teams.size()).filter(func(i): return is_same(team_trip(i), trip)).reduce(func(_a, i): return i, 0)


## The screen of a hunt opens or closes; closing leaves `rest` = the events not shown yet to the clock.
func watch(area: String, on: bool, rest: Array = []) -> void:
	if trips.has(area):
		trips[area].watched = on
		trips[area].wait = Expedition.seconds(rest)


## A chest holds several things the area's monsters carry.
func _open_chest(rng: RandomNumberGenerator, secret := false) -> Array:
	var messages := [Loc.msg("msg.secret" if secret else "msg.chest")]
	var explore: Dictionary = DataRegistry.get_entry("areas", _area()).explore
	var loot := []
	for m in explore.monsters:
		loot.append_array(DataRegistry.get_entry("monsters", m[0]).get("loot", []))
	var amount: Array = explore.get("secret_items", [4, 6]) if secret else explore.chest_items
	for i in rng.randi_range(int(amount[0]), int(amount[1])):
		var item_id := Loot.pick(loot, rng)
		if item_id != "":
			var fits := add_item(item_id, 1, false) > 0
			_note(item_id if fits else "")
			messages.append(Loc.msg("msg.loot" if fits else "msg.inventory_full", {"item": Loc.name_of("items", item_id)}))
	messages.append_array(quests.search(_area(), rng, not _now.is_empty(), true))
	return messages


func _pick_encounter(area: Dictionary, rng: RandomNumberGenerator) -> Array:
	var encounters: Array = area.get("encounters", [])
	var total := 0.0
	for e in encounters:
		total += float(e.get("weight", 1))
	var roll := rng.randf() * total
	_last_encounter_formation = ""
	for e in encounters:
		roll -= float(e.get("weight", 1))
		if roll <= 0.0:
			_last_encounter_formation = e.get("formation", "")
			return e.monsters
	return encounters[0].monsters if not encounters.is_empty() else []


func _apply_results(battle_log: BattleLog, rng: RandomNumberGenerator) -> Array:
	var messages := []
	match battle_log.winner:
		"a": messages.append(Loc.msg("msg.victory"))
		"b": messages.append(Loc.msg("msg.defeat"))
		_: messages.append(Loc.msg("msg.draw"))
	messages.append_array(quests.search(_area(), rng, not _now.is_empty()) if battle_log.winner == "a" else quests.lose_escorts(_area()) if battle_log.winner == "b" else [])
	if battle_log.winner == "a":
		messages.append_array(_boss_reward(battle_log))
	_note_monsters(battle_log)
	var xp := 0
	var class_xp := 0
	var earned := 0
	for d in battle_log.defeated:
		var m := DataRegistry.get_entry("monsters", d.monster_id)
		xp += int(m.get("xp", 0)) * int(d.level)
		class_xp += int(m.get("class_xp", 0)) * int(d.level)
		earned += int(DataRegistry.bal("economy/gold_per_level", 0)) * int(d.level)
		for id in Loot.roll(m, rng):
			if add_item(id, 1, false) > 0:
				_note(id)
				messages.append(Loc.msg("msg.loot", {"item": Loc.name_of("items", id)}))
			else:
				messages.append(Loc.msg("msg.inventory_full", {"item": Loc.name_of("items", id)}))
	for s in battle_log.stolen:
		var item_id := Loot.steal(DataRegistry.get_entry("monsters", s.monster_id), rng)
		if item_id != "" and add_item(item_id, 1, false) > 0:
			_note(item_id)
			messages.append(Loc.msg("msg.stolen", {"item": Loc.name_of("items", item_id)}))
	xp = ceili(xp * float(DataRegistry.bal("progress/character", 1)))
	class_xp = ceili(class_xp * float(DataRegistry.bal("progress/class", 1)))
	if xp > 0:
		messages.append(Loc.msg("msg.xp", {"xp": xp, "class_xp": class_xp}))
	if earned > 0:
		gold += earned
		if not _now.is_empty():
			_now.gold += earned
		messages.append(Loc.msg("msg.gold", {"gold": earned}))
	if battle_log.winner == "a" and not _now.is_empty():
		_now.won += 1
	for c in _crew():
		messages.append_array(_as_out(c, _reward.bind(c, xp, class_xp, battle_log)))
	return messages


## Remembers what this hunt has brought in.
func _note(item_id: String) -> void:
	if item_id != "":
		finds.get_or_add(_area(), {})[item_id] = true
	if item_id != "" and not _now.is_empty():
		_now["items"][item_id] = int(_now["items"].get(item_id, 0)) + 1


func _reward(c: CharacterData, xp: int, class_xp: int, battle_log: BattleLog) -> Array:
	var messages := []
	var lvl_before := c.level()
	var cl_before := c.class_level()
	var classes_before := ClassRules.unlocked(c)
	c.xp += xp
	c.class_xp[c.active_class_id] = int(c.class_xp.get(c.active_class_id, 0)) + class_xp
	if c.level() > lvl_before:
		messages.append(Loc.msg("msg.level_up", {"name": c.display_name, "level": c.level()}))
	if c.class_level() > cl_before:
		messages.append(Loc.msg("msg.class_level_up", {"name": c.display_name, "class": Loc.name_of("classes", c.active_class_id), "level": c.class_level()}))
	messages.append_array(LearningSystem.apply_usage(c, battle_log.usage.get(c.id, {})))
	messages.append_array(_unlock_messages(c, classes_before))
	return messages


# --- Save / load -----------------------------------------------------------------

func save_game() -> void:
	var chars := []
	for c in roster:
		chars.append(c.to_dict())
	var data := {"version": SAVE_VERSION, "roster": chars, "inventory": inventory, "gold": gold, "houses": houses, "supplies": supplies, "forge_fails": forge_fails, "monster_book": known_monsters, "finds": finds, "trips": _trips_to_save(), "quests": quests.state, "granted": DataRegistry.bal("new_game/inventory", {}).keys(), "area": area_id,
		"battle_counter": battle_counter, "seed": base_seed, "teams": teams, "team": team_index, "language": Loc.language(),
		"settings": {"ai_characters": Appearance.use_ai_sprites, "ai_monsters": CombatantFactory.use_ai_monsters, "volumes": volumes}}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


## Teams on their way or in an area; beaten ones are home after loading.
func _trips_to_save() -> Dictionary:
	var out := {}
	for key in trips:
		var t: Dictionary = trips[key]
		if (t.exp == null and t.until <= 0.0) or (t.exp != null and t.exp.over):
			continue
		out[key] = t.duplicate()
		out[key].exp = null
		out[key].watched = false
	return out


## A team that was exploring waits in its area and starts there anew.
func _read_trips(data: Dictionary) -> void:
	for key in data:
		var t: Dictionary = data[key]
		if not DataRegistry.has_entry("areas", t.get("area", "")) or t.out.keys().any(func(id): return not roster.any(func(c): return c.id == id)):
			continue
		for id in t.out:
			t.out[id] = CharacterData.read_plan(t.out[id])
		for name in ["won", "gold"]:
			t[name] = int(t[name])
		t.until = maxf(1.0, t.until)
		trips[key] = t


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return false
	# The language survives even an outdated save.
	Loc.set_language(String(data.get("language", Loc.DEFAULT_LANGUAGE)))
	if int(data.get("version", 0)) != SAVE_VERSION:
		return false
	roster.clear()
	for d in data.get("roster", []):
		roster.append(CharacterData.from_dict(d))
	inventory = {}
	for item_id in data.get("inventory", {}):
		if DataRegistry.has_entry("items", item_id):
			inventory[item_id] = int(data.inventory[item_id])
	# Start items added after a save was made (armour, shields, quivers ...) are handed out once.
	# "granted" lists the start items a save already got; older saves without it get every start item
	# they hold nowhere (neither in the inventory nor equipped).
	var start_inv: Dictionary = DataRegistry.bal("new_game/inventory", {})
	var held := {}
	for c in data.get("roster", []):
		for key in ["weapon", "armor", "offhand", "head"]:
			held[String(c.get(key, ""))] = true
		for item_id in c.get("gear", {}).values():
			held[String(item_id)] = true
	for item_id in start_inv:
		if not DataRegistry.has_entry("items", item_id):
			continue
		var got: bool = item_id in data.granted if data.has("granted") else (inventory.has(item_id) or held.has(item_id))
		if not got:
			inventory[item_id] = int(inventory.get(item_id, 0)) + int(start_inv[item_id])
	gold = int(data.get("gold", DataRegistry.bal("economy/start_gold", 0)))  # saves from before the shop
	houses = data.get("houses", {})
	supplies = data.get("supplies", {"tavern": data.meal} if not data.get("meal", {}).is_empty() else {})
	for house in supplies.keys():
		if supplies[house].is_empty() or option(house, supplies[house].id).is_empty():
			supplies.erase(house)
	forge_fails = data.get("forge_fails", {})
	known_monsters = data.get("monster_book", {})
	finds = data.get("finds", {})
	quests.restore(data.get("quests", {}))
	if not data.has("quests"):
		_quests_of_old_save()
	area_id = data.get("area", "")
	if not DataRegistry.has_entry("areas", area_id):
		area_id = DataRegistry.bal("new_game/start_area", "")
	battle_counter = int(data.get("battle_counter", 0))
	base_seed = int(data.get("seed", 0))
	# Saves from before there were teams: everybody goes together.
	teams = data.get("teams", [{"members": roster.slice(0, team_slots()).map(func(c): return c.id), "formation": data.get("formation", "triangle")}])
	for t in teams:
		if not DataRegistry.has_entry("formations", t.formation):
			t.formation = "triangle"
	team_index = clampi(int(data.get("team", 0)), 0, teams.size() - 1)
	trips = {}
	_now = {}
	_read_trips(data.get("trips", {}))
	for c in roster.filter(func(x): return not is_away(x)):
		for id in c.planned_fusions:
			LearningSystem.fuse(c, id)
		c.planned_fusions = []
	if data.has("recovery"):  # from before every team had its own
		recovery = data.recovery
	var settings: Dictionary = data.get("settings", {})
	Appearance.use_ai_sprites = bool(settings.get("ai_characters", true))
	CombatantFactory.use_ai_monsters = bool(settings.get("ai_monsters", true))
	volumes = settings.get("volumes", {})
	volumes_changed.emit()
	return not roster.is_empty()

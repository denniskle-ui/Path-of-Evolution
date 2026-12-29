class_name QuestLog
extends RefCounted
## State of the side quests (data/quests). A quest wants "items" from the inventory and / or "finds",
## things that turn up after won fights and in chests of an "area" while the quest is under way.
## "escort": the find gets lost if the team is beaten before it is home.

## Every fight without the find makes it likelier.
const LUCK := 0.08

## quest id -> { "done": bool, "found": [count per entry of "finds"], "tries": [..], "carried": [indexes] }
var state: Dictionary = {}


## "hidden" (an earlier quest is missing), "open", "active" or "done".
func status(id: String) -> String:
	if state.has(id):
		return "done" if state[id].done else "active"
	return "open" if DB.get_entry("quests", id).get("after", []).all(is_done) else "hidden"


func is_done(id: String) -> bool:
	return state.has(id) and state[id].done


func take(id: String) -> void:
	if status(id) == "open":
		var zeros: Array = DB.get_entry("quests", id).get("finds", []).map(func(_f): return 0)
		state[id] = {"done": false, "found": zeros, "tries": zeros.duplicate(), "carried": []}


## What a quest wants: [{ "what", "area", "have", "need", "carried" }]; `free` tells how many of an item are at hand.
func needs(id: String, free: Callable) -> Array:
	var q := DB.get_entry("quests", id)
	var out := []
	for item in q.get("items", {}):
		out.append({"what": Loc.name_of("items", item), "area": "", "have": mini(free.call(item), int(q["items"][item])), "need": int(q["items"][item]), "carried": false})
	var finds: Array = q.get("finds", [])
	for i in finds.size():
		out.append({"what": Loc.name_of("quest_finds", finds[i].id), "area": finds[i].area, "have": int(state[id].found[i]) if state.has(id) else 0,
			"need": int(finds[i].count), "carried": state.has(id) and state[id].carried.has(i)})
	return out


func is_ready(id: String, free: Callable) -> bool:
	return status(id) == "active" and needs(id, free).all(func(n): return n.have >= n.need and not n.carried)


## Looks for finds after a won fight or in a chest (`sure`). Returns messages.
func search(area: String, rng: RandomNumberGenerator, away: bool, sure := false) -> Array:
	var messages := []
	for id in state:
		var finds: Array = DB.get_entry("quests", id).get("finds", [])
		for i in finds.size():
			var s: Dictionary = state[id]
			if s.done or finds[i].area != area or int(s.found[i]) >= int(finds[i].count):
				continue
			if not sure and rng.randf() >= float(finds[i].chance) + LUCK * int(s.tries[i]):
				s.tries[i] = int(s.tries[i]) + 1
				continue
			s.tries[i] = 0
			s.found[i] = int(s.found[i]) + 1
			if away and finds[i].get("escort", false):
				s.carried.append(i)
			messages.append(Loc.msg("msg.quest_found", {"what": Loc.name_of("quest_finds", finds[i].id), "have": s.found[i], "need": int(finds[i].count)}))
	return messages


## The team in `area` was beaten ("" = everywhere): who had to be escorted is gone.
func lose_escorts(area := "") -> Array:
	var messages := []
	for id in state:
		for i in _carried(id, area):
			state[id].found[int(i)] = 0
			messages.append(Loc.msg("msg.quest_lost", {"what": Loc.name_of("quest_finds", DB.get_entry("quests", id).finds[int(i)].id)}))
			state[id].carried.erase(i)
	return messages


func _carried(id: String, area: String) -> Array:
	return state[id].carried.filter(func(i): return area == "" or DB.get_entry("quests", id).finds[int(i)].area == area)


func arrive(area := "") -> void:
	for id in state:
		for i in _carried(id, area):
			state[id].carried.erase(i)


func finish(id: String) -> void:
	state[id] = {"done": true, "found": [], "tries": [], "carried": []}


## From a save: numbers come back as floats.
func restore(data: Dictionary) -> void:
	state = {}
	for id in data:
		if DB.has_entry("quests", id):
			state[id] = {"done": bool(data[id].done)}
			for key in ["found", "tries", "carried"]:
				state[id][key] = data[id].get(key, []).map(func(n): return int(n))

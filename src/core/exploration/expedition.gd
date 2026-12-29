class_name Expedition
extends RefCounted
## A team walking an endless Trail. Headless like the simulator: every call of next() works out one
## stretch (walk to the next encounter, then the fight or the treasure chest) and returns it as
## events in the format of BattleLog, plus:
## - "trail_start": { "units", "maps" }, first event of start()
## - "map_enter": { "n", "map" (the newly rolled coming map, see _roll_map), "drop_x" }: the team
##   steps onto map n; everything left of column drop_x no longer exists
## - "march": { "moves": { uid: [from, to] } }, all of them at the same time
## - "fight_start" / "battle_end": units taking part (from the simulator)
## - "recover": { "hp": { uid: [hp, max] } }: after a won fight; fallen members get up again
## - "regen": { "hp" } as above: the slow recovery on the way, once per beat (see _rest)
## Damage stays from fight to fight. Outside of fights everyone regains a little per beat
## (balance.json "exploration").
## - "chest": { "uid", "pos" }
## On map `boss.map` (data/areas "boss") the last group is the boss of the area.
## Numbers: data/areas "explore".

var trail: Trail
var fights_won := 0
var map_number := 1
var over := false
var _area: Dictionary = {}
var _cfg: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _next_uid := 0
var _formation := ""
## Waiting on the trail, in order: { "at" (path number), "units" } or { "at", "chest": cell }.
var _encounters: Array = []
var _team: Array = []  # uids in team order
var _pos := {}  # uid -> Vector2i
var _health := {}  # uid -> share of the maximum HP, 0..1
var _max_hp := {}  # uid -> maximum HP
var _steps := 0  # walked since the last beat


func _init(area_id: String, seed_value: int, formation_id: String) -> void:
	_area = DB.get_entry("areas", area_id)
	_cfg = _area.explore
	_formation = formation_id
	_rng.seed = hash([seed_value, "expedition"])
	trail = Trail.new(area_id, seed_value)


## Rolls a monster group of an area with "explore": units from CombatantFactory.
static func roll_group(area: Dictionary, rng: RandomNumberGenerator) -> Array:
	var sizes: Array = area.explore.group_size
	var levels: Array = area.level_range
	var out := []
	for i in int(BattleMap.pick(rng, sizes.map(func(s): return [str(int(s[0])), s[1]]))):
		out.append(CombatantFactory.from_monster(BattleMap.pick(rng, area.explore.monsters), rng.randi_range(int(levels[0]), int(levels[1]))))
	return out


## Puts the team (units from CombatantFactory) at the beginning of the first map.
func start(team: Array) -> Array:
	var maps := [_roll_map(), _roll_map()]
	var cells := _stand(5, team.size(), "a", _formation)
	var units := []
	for i in team.size():
		var u := _placed(team[i], "a", cells[i])
		_team.append(u.uid)
		_health[u.uid] = 1.0
		units.append(CombatSimulator.describe(u))
	return [{"turn": 0, "type": "trail_start", "units": units, "maps": maps}]


## The next stretch: { "events", "log" (BattleLog, null for a chest) }. Afterwards `over` is true if
## the team lost or could not win in time.
func next(team: Array, fight_seed: int) -> Dictionary:
	var events := []
	for i in _team.size():
		_max_hp[_team[i]] = int(team[i].max_hp)  # may have grown with a new level
	var e: Dictionary = _encounters.pop_front()
	if e.has("chest"):
		_march(e.at - 1, events)
		events.append({"turn": 0, "type": "chest", "uid": _leader(), "pos": e.chest})
		return {"events": events, "log": null}
	var front: int = maxi(e.at - int(_cfg.engage), mini(_progress(_leader()), e.at - 3))
	_march(front, events)
	_take_places(_stand(front, _team.size(), "a", _formation), events)
	var closed := {}
	for other in _encounters:
		for u in other.get("units", []):
			closed[u.pos] = true
		if other.has("chest"):
			closed[other.chest] = true
	var arena := trail.arena(front - 4, e.at + 5, 6, closed)
	for i in _team.size():
		team[i].hp = _hp(_team[i])
	var log := CombatSimulator.new().simulate_at(arena, team, _team.map(func(uid): return _pos[uid]),
		e.units, e.units.map(func(u): return u.pos), fight_seed, _formation)
	_use_own_uids(log.events, _team + e.units.map(func(u): return u.uid))
	events.append_array(log.events)
	if log.winner == "a":
		fights_won += 1
		_keep_health(log.events)
		events.append({"turn": 0, "type": "recover", "hp": _hp_list()})
	else:
		over = true
	return {"events": events, "log": log}


# --- Health ---------------------------------------------------------------------------

func _hp(uid: int) -> int:
	return clampi(roundi(_health[uid] * _max_hp[uid]), 1, _max_hp[uid])


func _hp_list() -> Dictionary:
	var out := {}
	for uid in _team:
		out[uid] = [_hp(uid), _max_hp[uid]]
	return out


## Takes over everyone's HP from the end of a fight.
func _keep_health(events: Array) -> void:
	var hp := {}
	for e in events:
		if e.type == "fight_start":
			for u in e.units:
				hp[u.uid] = [u.hp, u.max_hp]
		elif e.type in ["damage", "heal", "rise"] and hp.has(e.uid):
			hp[e.uid][0] = e.hp
	for uid in _team:
		var share: float = float(hp[uid][0]) / hp[uid][1]
		_health[uid] = share if share > 0.0 else float(DB.bal("exploration/get_up", 0.1))


## One step outside of a fight has passed.
func _rest(events: Array) -> void:
	_steps += 1
	if _steps < int(DB.bal("exploration/steps_per_beat", 3)):
		return
	_steps = 0
	if _team.all(func(uid): return _health[uid] >= 1.0):
		return
	for uid in _team:
		_health[uid] = minf(1.0, _health[uid] + float(DB.bal("exploration/regen", 0.015)))
	events.append({"turn": 0, "type": "regen", "hp": _hp_list()})


# --- Maps and encounters --------------------------------------------------------------

## Adds a map with its encounters. For the view: Trail.grow() plus "units" and "chests" on it.
func _roll_map() -> Dictionary:
	var map := trail.grow()
	map["units"] = []
	map["chests"] = []
	var length: int = map.last - map.first + 1
	var count := _rng.randi_range(int(_cfg.groups[0]), int(_cfg.groups[1]))
	var boss: bool = _area.has("boss") and map.n == int(_area.boss.map)
	map["boss"] = _area.boss.monster if boss else ""
	for i in count:
		var at: int = map.first + int((i + 0.5) * length / count) + _rng.randi_range(-1, 1)
		if map.n == 1:
			at = maxi(at, map.first + 11 + 10 * i)  # room to set out
			if at > map.last - 2:
				break
		if _rng.randf() < float(_cfg.chest_chance) and not (boss and i == count - 1):
			map.chests.append(trail.path_at(at))
			_encounters.append({"at": at, "chest": trail.path_at(at)})
			continue
		var group := roll_group(_area, _rng)
		if boss and i == count - 1:
			group = [CombatantFactory.from_monster(_area.boss.monster, int(_area.boss.level))]
		var formations := Formation.ids_for("monsters")
		var formation: String = formations[_rng.randi() % formations.size()] if not formations.is_empty() else ""
		var cells := _stand(at, group.size(), "b", formation)
		var units := []
		for k in group.size():
			units.append(_placed(group[k], "b", cells[k]))
		_encounters.append({"at": at, "units": units})
		map.units.append_array(units.map(CombatSimulator.describe))
	return map


func _placed(unit: Dictionary, side: String, cell: Vector2i) -> Dictionary:
	unit["uid"] = _next_uid
	unit["team"] = side
	unit["pos"] = cell
	_pos[_next_uid] = cell
	_next_uid += 1
	return unit


## Cells for a formation whose front row is at path number `at`: the wanted places, or the nearest
## free ones where trees, water or steep ground are in the way. Units beyond the formation's
## slots fill rows behind it.
func _stand(at: int, count: int, side: String, formation_id: String) -> Array:
	var anchor := trail.path_at(at)
	var dir := 1 if side == "a" else -1
	var near := trail.arena(at, at, 7, {})
	var free := near.cells.keys().filter(func(c): return not near.blocked(c))
	free.sort()
	var slots: Array = DB.get_entry("formations", formation_id).get("slots", [])
	var last_rank := 0
	for s in slots:
		last_rank = maxi(last_rank, int(s.rank))
	var out := []
	for i in count:
		var rank := last_rank + 1 + (i - slots.size()) / 3
		var file: int = [0, -1, 1][absi(i - slots.size()) % 3]
		if i < slots.size():
			rank = int(slots[i].rank)
			file = int(slots[i].file)
		var wish := anchor + Vector2i(-rank, file) * dir
		var best := anchor
		var best_d := INF
		for c in free:
			var d: float = absi(c.x - wish.x) + absi(c.y - wish.y) + 0.5 * absi(near.level(c) - near.level(anchor))
			if d < best_d and not out.has(c):
				best = c
				best_d = d
		out.append(best)
	return out


# --- Walking --------------------------------------------------------------------------

## How far along the path a unit is: the number of its nearest path cell.
func _progress(uid: int) -> int:
	var cell: Vector2i = _pos[uid]
	if trail.path_index(cell) >= 0:
		return trail.path_index(cell)
	var way := trail.route(cell, func(c): return trail.path_index(c) >= 0)
	return trail.path_index(way[-1]) if not way.is_empty() else trail.path_start()


func _leader() -> int:
	var best: int = _team[0]
	for uid in _team:
		if _progress(uid) > _progress(best):
			best = uid
	return best


## The team walks along the path in single file, whoever is furthest ahead first, until the leader
## stands on path number `to`. New maps open up on the way.
func _march(to: int, events: Array) -> void:
	var order := _team.duplicate()
	var progress := {}
	for uid in order:
		progress[uid] = _progress(uid)
	order.sort_custom(func(a, b): return progress[a] > progress[b] if progress[a] != progress[b] else a < b)
	var gap := 2 if order.size() <= 4 else 1
	var routes := {}  # uid -> cells left until it is on the path
	for uid in order:
		routes[uid] = trail.route(_pos[uid], func(c): return trail.path_index(c) >= 0)
	var lead: int = order[0]
	var waited := {}
	for tick in 400:
		if progress[lead] >= to and routes[lead].is_empty():
			return
		var moves := {}
		var late := false
		for i in range(1, order.size()):
			var behind: int = progress[lead] - i * gap - progress[order[i]] + routes[order[i]].size()
			late = late or behind > 3
		for i in order.size():
			var uid: int = order[i]
			var cell: Vector2i = _pos[uid]
			if not routes[uid].is_empty():
				cell = routes[uid][0]
			elif progress[uid] < (to if i == 0 else progress[lead] - i * gap) and not (i == 0 and late):
				cell = trail.path_at(progress[uid] + 1)
			_step(uid, cell, moves, waited)
			if _pos[uid] == cell and moves.has(uid):
				if not routes[uid].is_empty():
					routes[uid].pop_front()
				else:
					progress[uid] += 1
		events.append({"turn": 0, "type": "march", "moves": moves})
		_rest(events)
		_open_maps(progress[lead], events)


## Everyone walks to its place at the same time.
func _take_places(cells: Array, events: Array) -> void:
	var routes := {}
	for i in _team.size():
		var goal: Vector2i = cells[i]
		routes[_team[i]] = trail.route(_pos[_team[i]], func(c): return c == goal)
	var waited := {}
	while routes.values().any(func(r): return not r.is_empty()):
		var moves := {}
		for uid in _team:
			if not routes[uid].is_empty():
				_step(uid, routes[uid][0], moves, waited)
				if moves.has(uid):
					routes[uid].pop_front()
		events.append({"turn": 0, "type": "march", "moves": moves})
		_rest(events)


## One step onto a neighbouring cell. If a companion stands there the unit waits one beat, then
## squeezes past.
func _step(uid: int, to: Vector2i, moves: Dictionary, waited: Dictionary) -> void:
	if to == _pos[uid]:
		return
	if not waited.has(uid) and _team.any(func(o): return o != uid and _pos[o] == to):
		waited[uid] = true
		return
	waited.erase(uid)
	moves[uid] = [_pos[uid], to]
	_pos[uid] = to


## Entering a map: the one before the previous disappears, the next one is rolled.
func _open_maps(at: int, events: Array) -> void:
	var here := trail.segments.filter(func(s): return at >= s.first and at <= s.last)
	if here.is_empty() or here[0].n <= map_number:
		return
	map_number = here[0].n
	var map := _roll_map()
	var drop_x: int = trail.segments[0].x0
	if trail.segments.size() > 3:
		drop_x = trail.shrink()
	events.append({"turn": 0, "type": "map_enter", "n": map_number, "map": map, "drop_x": drop_x})


## The simulator numbers its units 0, 1, ...; on the trail everyone keeps their own number.
func _use_own_uids(events: Array, uids: Array) -> void:
	for e in events:
		if e.type == "spawn":
			uids.append(_next_uid)
			e.unit.uid = _next_uid
			_next_uid += 1
		if e.has("uid"):
			e.uid = uids[e.uid]
		if e.type == "steal":
			e.from = uids[e.from]
		if e.type == "block":
			e["for"] = uids[e["for"]]
		for t in e.get("timeline", []):
			if t.has("uid"):
				t.uid = uids[t.uid]
		for u in e.get("units", []):
			u.uid = uids[u.uid]
		if e.type in ["move", "leap", "push", "rise"] and _pos.has(e.uid):
			_pos[e.uid] = e.pos if e.type == "rise" else e.to

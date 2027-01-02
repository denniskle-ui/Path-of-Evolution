class_name Formation
extends RefCounted
## Formations (data/formations): where a team stands on its deployment pad at battle start,
## plus a bonus system. Slots are {rank, file}: rank 0 = front row (towards the enemy), file =
## sideways, negative = left in the team's facing direction. A unit with "slot" takes that slot, unit i
## otherwise slot i.
## Bonus effects: bonus.all (every member) and bonus.slots[i] (the member on slot i), each a
## list like {"stat": "def", "pct": 10}. Only the player team gets bonuses; monsters may stand
## in formations without them.


## Pad cells for `count` units of `side` ("a" = left team, "b" = right team), in slot order.
## Returns [] if the map has no pads or the formation is unknown (caller falls back).
static func cells(map: BattleMap, side: String, formation_id: String, count: int) -> Array:
	var f := DB.get_entry("formations", formation_id)
	if f.is_empty() or map.deploy == Vector2i.ZERO:
		return []
	var slots: Array = f.get("slots", [])
	var centre := (map.deploy.y - 1) / 2
	var out := []
	for i in mini(count, mini(slots.size(), int(f.get("max_units", slots.size())))):
		var s: Dictionary = slots[i]
		# Facing +x (left team), "left" is -y; the right team faces -x, so its left is +y.
		var file := int(s.get("file", 0)) * (1 if side == "a" else -1)
		var rank := clampi(int(s.get("rank", 0)), 0, map.deploy.x - 1)
		out.append(map.deploy_cell(side, rank, clampi(centre + file, 0, map.deploy.y - 1)))
	return out


## {"rank", "file"} of a place: the slots, and behind them three to a row whoever finds none.
static func spot(formation_id: String, place: int) -> Dictionary:
	var slots: Array = DB.get_entry("formations", formation_id).get("slots", [])
	if place < slots.size():
		return {"rank": int(slots[place].rank), "file": int(slots[place].file)}
	var last: int = slots.reduce(func(m, s): return maxi(m, int(s.rank)), 0)
	var beyond := place - slots.size()
	return {"rank": last + 1 + beyond / 3, "file": [0, -1, 1][beyond % 3]}


## Places in the new formation for a team that stands on `places` in the old one: everybody stays as
## close as possible to the own row, then to the own side.
static func moved(from: String, to: String, places: Array) -> Array:
	var ways := []
	var count := maxi(DB.get_entry("formations", to).get("slots", []).size(), places.size())
	for i in places.size():
		var old: Dictionary = spot(from, places[i])
		for p in count:
			var new: Dictionary = spot(to, p)
			ways.append([absi(old.rank - new.rank) * 10 + absi(old.file - new.file), i, p])
	ways.sort()
	var out := places.map(func(_p): return -1)
	for w in ways:
		if out[w[1]] < 0 and not out.has(w[2]):
			out[w[1]] = w[2]
	return out


## Effects for the member on slot `slot` (formation-wide ones first).
static func effects(formation_id: String, slot: int) -> Array:
	var bonus: Dictionary = DB.get_entry("formations", formation_id).get("bonus", {})
	var out: Array = bonus.get("all", []).duplicate()
	var per_slot: Array = bonus.get("slots", [])
	if slot < per_slot.size():
		out.append_array(per_slot[slot])
	return out


## Applies stat effects to a unit from CombatantFactory ({"stat": name, "pct": +x %} or
## {"stat": name, "add": n}). Unknown effect kinds are kept on the unit for later systems.
static func apply(unit: Dictionary, list: Array) -> void:
	for e in list:
		if e.has("stat") and unit.stats.has(e.stat):
			var v: float = float(unit.stats[e.stat]) * (1.0 + float(e.get("pct", 0)) / 100.0) + float(e.get("add", 0))
			unit.stats[e.stat] = int(round(v)) if unit.stats[e.stat] is int else v
			if e.stat == "hp":
				var share: float = float(unit.hp) / unit.max_hp  # may start wounded
				unit.max_hp = unit.stats.hp
				unit.hp = maxi(1, roundi(share * unit.max_hp))
		else:
			if not unit.has("formation_effects"):
				unit.formation_effects = []
			unit.formation_effects.append(e)


## Formations a user kind ("team" or "monsters") may use.
static func ids_for(user: String) -> Array:
	var out := []
	for f in DB.get_all("formations"):
		if f.get("users", ["team", "monsters"]).has(user):
			out.append(f.id)
	return out

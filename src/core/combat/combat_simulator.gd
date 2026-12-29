class_name CombatSimulator
extends RefCounted
## Combat module: headless autobattler on a tile grid. No nodes, no rendering,
## deterministic for a given seed, so it runs in tests, in offline extrapolation
## and in the visible battle scene alike.
##
## Timeline instead of rounds: after its turn a unit waits by the weight of the skill it used
## (data/skills "weight": light, medium, heavy, master; default medium, basic skills light), shortened by
## its tempo (own AGI / average AGI of all living units, clamped). The unit whose waiting time ends
## first acts next, ties go to the higher AGI. A fixed beat every `beat` units of time
## (balance combat/timeline) triggers damage over time. Cooldowns and status durations count in beats
## of elapsed time, the same for fast and slow units.
## A turn:
## 1. pick a plan: first slot (priority order) that is off cooldown, whose conditions hold
##    for some enemy; otherwise the basic skill (no cooldown, own condition and target).
##    If that has no valid target either, walk towards the nearest enemy.
## 2. move up to `move` tiles until the plan's target is within the skill range
##    (melee walks in, ranged keeps its minimum distance).
## 3. act: first slot that is ready and has a valid target in range, else the basic skill, else wait.
## "master" skills wind up first (see _start_windup): they land later and a hard hit interrupts them.
## Optional skill fields (data/skills): "leap" (jump next to the target first), "hits" (n strikes),
## "drain" (heals the user by that share of the damage), "center": "self" (area around the user),
## "status" (see _add_status), "reach" (spears: melee over several tiles), "area": "line" (needs a
## target in a straight line), "crit_bonus" (added crit chance), "steal" (chance to rob a monster once).
## "hit_bonus" (added hit chance), "trap" (lays a trap on the enemy's way, see _set_trap).
## A "taunted" unit may only target the taunter; "cover" sends part of the damage to the protector.
## Support skills have "targets": "allies" or "self"; "heal": true restores HP instead of damage.
## No friendly fire. Units are Dictionaries from CombatantFactory.

var _rng := RandomNumberGenerator.new()
var _units: Array = []
var _log: BattleLog
var _w := 10
var _h := 7
## Current beat, counted from 1 (the "turn" of all log events).
var _round := 0
var _time := 0.0
var _next_beat := 0.0
var _map := BattleMap.new()
## Vector2i -> { "owner": unit, "skill", "level" }
var _traps: Dictionary = {}


## team_a = player units, team_b = enemies. Returns the full log incl. usage counters.
## area_id picks the battle map (size, obstacles, look; see BattleMap); "" = plain default grid.
## formation_a / formation_b: data/formations ids (start positions on the map's deployment
## pads); only team a gets formation bonuses.
func simulate(team_a: Array, team_b: Array, seed_value: int, area_id: String = "", formation_a: String = "", formation_b: String = "") -> BattleLog:
	_log = BattleLog.new()
	_log.seed_value = seed_value
	_rng.seed = seed_value
	_map = BattleMap.for_area(area_id, seed_value)
	_w = _map.width
	_h = _map.height
	_units = []
	_traps = {}
	_place(team_a, "a", formation_a)
	_place(team_b, "b", formation_b)
	_log.add(0, "battle_start", {"units": _units.map(describe), "width": _w, "height": _h, "map": _map.to_dict()})
	return _run()


## Fight on a given piece of ground with everyone where they already stand (Expedition):
## `cells_a` / `cells_b` = one cell per unit. The log starts with "fight_start" (units
## only) instead of "battle_start"; uids are 0.. in the order team a, team b.
func simulate_at(map: BattleMap, team_a: Array, cells_a: Array, team_b: Array, cells_b: Array, seed_value: int, formation_a: String = "") -> BattleLog:
	_log = BattleLog.new()
	_log.seed_value = seed_value
	_rng.seed = seed_value
	_map = map
	_w = _map.width
	_h = _map.height
	_units = []
	_traps = {}
	for i in team_a.size():
		_add_unit(team_a[i], "a", cells_a[i], formation_a, i)
	for i in team_b.size():
		_add_unit(team_b[i], "b", cells_b[i])
	_log.add(0, "fight_start", {"units": _units.map(describe)})
	return _run()


## What the view needs to know about a unit.
static func describe(u: Dictionary) -> Dictionary:
	return {"uid": u.uid, "name": u.name, "label": u.label, "color": u.color, "team": u.team,
		"pos": u.pos, "hp": u.hp, "max_hp": u.max_hp, "sprite": u.get("sprite", []),
		"element": u.get("element", "neutral"), "attack_anim": u.basic.get("anim", ""), "msprite": u.get("msprite", {})}


func _run() -> BattleLog:
	var beat := _beat()
	var max_beats := int(DB.bal("combat/max_beats", 40))
	_round = 1
	_time = 0.0
	_next_beat = beat
	for u in _units:
		u.next_at = _wait_after(u, "light")  # fast units open the fight
	while _round <= max_beats and _winner() == "":
		var u := _next_unit()
		if _next_beat <= u.next_at + EPS:
			_time = _next_beat
			_next_beat += beat
			_round += 1
			_on_beat()
			continue
		_time = u.next_at
		_expire_statuses()
		_log.add(_round, "turn", {"uid": u.uid, "timeline": _timeline()})
		var weight := _take_turn(u)
		if u.has("casting") and u.casting.at > _time:
			u.next_at = u.casting.at
		else:
			u.next_at = _time + _wait_after(u, weight)
	_log.winner = _winner()
	if _log.winner == "":
		_log.winner = "draw"
	_log.add(_round, "battle_end", {"winner": _log.winner})
	return _log


## Units start on their side's deployment pad in their formation (Formation.cells). Without
## a formation or pads: in the start zone, spread over the rows (every other row, then gaps).
func _place(team: Array, side: String, formation_id: String = "") -> void:
	var zone: Array = _map.start_left if side == "a" else _map.start_right
	var chosen: Array = Formation.cells(_map, side, formation_id, team.size())
	for gap in [2, 1, 0]:
		for c in zone:
			if chosen.size() < team.size() and not chosen.has(c) and chosen.all(func(o): return absi(o.y - c.y) >= gap and o != c):
				chosen.append(c)
	for i in team.size():
		_add_unit(team[i], side, chosen[i] if i < chosen.size() else Vector2i(0 if side == "a" else _w - 1, i), formation_id if side == "a" else "", i)


func _add_unit(data: Dictionary, side: String, cell: Vector2i, formation_id := "", slot := 0) -> void:
	var u: Dictionary = data.duplicate(true)
	u.uid = _units.size()
	u.team = side
	u.alive = true
	u.cooldowns = {}  # skill id -> time at which it is ready again
	u.statuses = {}
	u.pos = cell
	if formation_id != "":
		Formation.apply(u, Formation.effects(formation_id, slot))
	_units.append(u)


func _alive(team: String = "") -> Array:
	return _units.filter(func(u): return u.alive and (team == "" or u.team == team))


func _winner() -> String:
	var a := _alive("a").size()
	var b := _alive("b").size()
	if a == 0 and b == 0:
		return "draw"
	if b == 0:
		return "a"
	if a == 0:
		return "b"
	return ""


func _enemies_of(u: Dictionary) -> Array:
	return _alive("b" if u.team == "a" else "a")


const EPS := 0.001


static func _beat() -> float:
	return float(DB.bal("combat/timeline/beat", 100))


## Below 1 = slow, above 1 = fast, relative to everyone still fighting.
func _tempo(u: Dictionary) -> float:
	var alive := _alive()
	var sum := 0.0
	for o in alive:
		sum += float(_stats(o).agi)
	if sum <= 0.0:
		return 1.0
	return clampf(float(_stats(u).agi) * alive.size() / sum,
		float(DB.bal("combat/timeline/tempo_min", 0.75)), float(DB.bal("combat/timeline/tempo_max", 1.5)))


## Waiting time after a skill of this weight.
func _wait_after(u: Dictionary, weight: String) -> float:
	return _beat() * float(DB.bal("combat/timeline/weights/" + weight, 1.0)) / _tempo(u)


static func skill_weight(skill: Dictionary) -> String:
	return skill.get("weight", "light" if skill.get("id", "") == CombatantFactory.BASIC_ID else "medium")


func _next_unit() -> Dictionary:
	return _turn_order()[0]


## Living units, next one first.
func _turn_order() -> Array:
	var order := _alive()
	var agi := {}
	for u in order:
		agi[u.uid] = float(_stats(u).agi)
	order.sort_custom(func(x, y):
		if absf(x.next_at - y.next_at) > EPS:
			return x.next_at < y.next_at
		return agi[x.uid] > agi[y.uid] if agi[x.uid] != agi[y.uid] else x.uid < y.uid)
	return order


## What the order bar shows: [{ "uid", "at", "casting" (skill name, only while winding up) }] and
## beats as { "beat": number, "at" }, in order of time.
func _timeline() -> Array:
	var out := []
	var beat_at := _next_beat
	var n := _round + 1
	for u in _turn_order():
		while beat_at <= u.next_at + EPS:
			out.append({"beat": n, "at": beat_at})
			beat_at += _beat()
			n += 1
		var entry := {"uid": u.uid, "at": u.next_at}
		if u.has("casting"):
			entry["casting"] = u.casting.slot.skill.name
		out.append(entry)
	if out.is_empty() or not out.any(func(e): return e.has("beat")):
		out.append({"beat": n, "at": beat_at})
	return out


func _on_beat() -> void:
	_log.add(_round, "beat", {"timeline": _timeline()})
	for u in _units:
		if u.alive and _winner() == "":
			_tick_damage(u)
	_expire_statuses()


## Returns the weight of what the unit did (walking or waiting counts as light).
func _take_turn(u: Dictionary) -> String:
	if u.has("casting"):
		return _finish_windup(u)
	return _act(u)


## Master skills are announced and land after the wind-up, sooner for fast units.
func _start_windup(u: Dictionary, slot: Dictionary) -> void:
	u["casting"] = {"slot": slot, "at": _time + _beat() * float(DB.bal("combat/timeline/windup", 0.5)) / _tempo(u)}
	_log.add(_round, "windup", {"uid": u.uid, "skill_name": slot.skill.name})


## The target is picked when the skill lands; without one in range it fizzles.
func _finish_windup(u: Dictionary) -> String:
	var slot: Dictionary = u.casting.slot
	var cands := _allowed(u, _pool(u, slot.skill)).filter(func(e): return _can_hit(u, slot.skill, e))
	if cands.is_empty():
		_break_windup(u)
		return "light"
	u.erase("casting")
	_execute(u, slot.skill, int(slot.level), _pick(u, cands, slot.target, slot.skill))
	return skill_weight(slot.skill)


## An interrupted skill is ready again after half its cooldown; the unit loses the turn.
func _break_windup(u: Dictionary) -> void:
	var skill: Dictionary = u.casting.slot.skill
	u.erase("casting")
	u.cooldowns[skill.id] = _time + _beat() * float(skill.get("cooldown", 0)) / 2.0
	u.next_at = _time + _wait_after(u, "light")
	_log.add(_round, "interrupt", {"uid": u.uid, "skill_name": skill.name})


## Unit stats including active statuses (never below 0).
func _stats(u: Dictionary) -> Dictionary:
	var statuses: Dictionary = u.get("statuses", {})
	if statuses.is_empty():
		return u.stats
	var out: Dictionary = u.stats.duplicate()
	for s in statuses.values():
		if s.has("stat"):
			out[s.stat] = maxf(0.0, float(out[s.stat]) * (1.0 + float(s.get("pct", 0)) / 100.0) + float(s.get("add", 0)))
	return out


## Skill "status": { "id", "rounds" (duration in beats), and either "stat" + "pct" / "add"
## (changes that stat), "damage" (share of the skill's scaling stat lost per beat) or "counter"
## (strikes back at that % of the basic skill's stat when attacked physically within its range) }.
## "per_level" is added to "counter" or "pct" for every skill level above 1.
## The same status does not stack: a new one replaces the old one.
func _add_status(u: Dictionary, skill: Dictionary, target: Dictionary, level: int = 1) -> void:
	if target.get("immune", []).has(skill.status.id):
		return
	var s: Dictionary = skill.status.duplicate()
	s["source"] = u.uid
	s["until"] = _time + int(s.rounds) * _beat()
	if s.has("per_level"):
		var key := "counter" if s.has("counter") else ("cover" if s.has("cover") else "pct")
		s[key] = float(s[key]) + float(s.per_level) * (level - 1)
	if s.has("damage"):
		s["per_turn"] = maxi(1, roundi(float(s.damage) * float(_stats(u)[skill.scaling.stat])))
	target.statuses[s.id] = s
	_log.add(_round, "status", {"uid": target.uid, "status": s.id})


func _tick_damage(u: Dictionary) -> void:
	for s in u.statuses.values():
		if s.has("per_turn") and u.alive:
			_lose_hp(u, s.per_turn, {"crit": false, "element_mult": 1.0, "status": s.id})


func _expire_statuses() -> void:
	for u in _units:
		for id in u.statuses.keys():
			if u.statuses[id].until <= _time + EPS:
				u.statuses.erase(id)
				if u.alive:
					_log.add(_round, "status_end", {"uid": u.uid, "status": id})


func _lose_hp(t: Dictionary, amount: int, info: Dictionary) -> void:
	t.hp = maxi(0, t.hp - amount)
	var event := {"uid": t.uid, "amount": amount, "hp": t.hp}
	event.merge(info)
	_log.add(_round, "damage", event)
	if t.hp == 0:
		t.alive = false
		_log.add(_round, "defeat", {"uid": t.uid})
		if t.has("monster_id"):
			_log.defeated.append({"monster_id": t.monster_id, "level": t.level})
	elif t.has("casting") and amount >= t.max_hp * float(DB.bal("combat/timeline/interrupt_hp", 0.2)):
		_break_windup(t)


func _act(u: Dictionary) -> String:
	var enemies := _allowed(u, _enemies_of(u))
	if enemies.is_empty():
		return "light"
	# 1. plan (ignoring range)
	var plan_skill: Dictionary = u.basic
	var plan_target: Dictionary = _pick(u, enemies, "nearest", u.basic)
	var options: Array = u.slots + [_basic_slot(u)]  # basic skill last: only when no slot fits
	for slot in options:
		var cands := _valid_targets(u, slot, false)
		if not cands.is_empty():
			plan_skill = slot.skill
			plan_target = _pick(u, cands, slot.target, slot.skill)
			break
	# 2. move
	var lo := int(plan_skill.range[0])
	if plan_skill.get("leap", false) and not _in_range(u.pos, plan_target.pos, plan_skill):
		lo = int(plan_skill.range[1])  # stop at jumping distance instead of walking up to the target
	if plan_target.uid != u.uid:
		_move_into_range(u, plan_target.pos, lo, int(plan_skill.range[1]), plan_skill)
	if not u.alive:
		return "light"  # walked into a trap
	# 3. act
	for slot in options:
		var cands := _valid_targets(u, slot, true)
		if not cands.is_empty():
			var weight := skill_weight(slot.skill)
			if weight == "master":
				_start_windup(u, slot)
				return weight
			_execute(u, slot.skill, int(slot.level), _pick(u, cands, slot.target, slot.skill))
			return weight
	_log.add(_round, "wait", {"uid": u.uid})
	return "light"


## The basic skill as a slot; "basic_rule" (condition, value, target) is optional on units.
func _basic_slot(u: Dictionary) -> Dictionary:
	var slot := {"skill": u.basic, "level": 1, "condition": "always", "value": 0.0, "target": "nearest"}
	slot.merge(u.get("basic_rule", {}), true)
	return slot


## Units a skill is meant for: enemies, or for support skills ("targets") allies incl. the user / only the user.
func _pool(u: Dictionary, skill: Dictionary) -> Array:
	match skill.get("targets", "enemies"):
		"allies":
			return _alive(u.team)
		"self":
			return [u]
	return _enemies_of(u)


## A living taunter is the only enemy a taunted unit may pick (areas still hit everyone in them).
func _allowed(u: Dictionary, pool: Array) -> Array:
	for s in u.get("statuses", {}).values():
		if s.get("taunt", false):
			var only := pool.filter(func(e): return e.uid == s.source)
			if not only.is_empty():
				return only
	return pool


## Support skills are not wasted: heals need a wounded target, buffs one without that buff.
static func _has_use(skill: Dictionary, target: Dictionary) -> bool:
	if skill.get("targets", "enemies") == "enemies":
		return true
	if skill.get("heal", false) and target.hp < target.max_hp:
		return true
	return skill.has("status") and not target.statuses.has(skill.status.id)


func _valid_targets(u: Dictionary, slot: Dictionary, need_range: bool) -> Array:
	var skill: Dictionary = slot.skill
	if float(u.cooldowns.get(skill.id, 0.0)) > _time + EPS:
		return []
	if not BattleRules.self_condition_ok(slot.condition, slot.value, u):
		return []
	return _allowed(u, _pool(u, skill)).filter(func(e):
		if not _can_hit(u, skill, e, need_range):
			return false
		return BattleRules.target_condition_ok(slot.condition, slot.value, e, _hits(u, skill, e.pos).size()))


## Useful, reachable and (optionally) in range right now, slot conditions aside.
func _can_hit(u: Dictionary, skill: Dictionary, e: Dictionary, need_range := true) -> bool:
	if not _has_use(skill, e):
		return false
	if need_range and not _in_range(u.pos, e.pos, skill):
		return false
	if skill.get("leap", false) and _landing(u, e.pos) == NO_CELL:
		return false
	return not (need_range and skill.get("trap", false) and _trap_spot(u, e, skill) == NO_CELL)


func _in_range(from: Vector2i, to: Vector2i, skill: Dictionary) -> bool:
	return _range_error(from, to, int(skill.range[0]), int(skill.range[1]), skill) == 0


## How far `from` is from being able to hit `to` with a range band [lo, hi]; 0 = can hit.
## Heights: melee (hi 1) only reaches one level up or down, "reach" weapons (spears) as many levels
## as tiles; ranged attacks gain +1 maximum range per `range_per_levels` levels of high ground
## (balance combat). Lines also need the target in the same row or column.
func _range_error(from: Vector2i, to: Vector2i, lo: int, hi: int, skill: Dictionary = {}) -> int:
	var dh := _map.level(from) - _map.level(to)
	var err := 0
	if skill.get("area", "") == "line":
		err = mini(absi(from.x - to.x), absi(from.y - to.y))
	if hi <= 1 or skill.get("reach", false):
		err += maxi(0, absi(dh) - maxi(1, hi))
	else:
		hi += maxi(0, dh) / int(DB.bal("combat/range_per_levels", 2))
	return _band_error(BattleRules.distance(from, to), lo, hi) + err


## Where a "leap" skill lands: the free tile next to the target (melee height rule) closest to
## the user, its own tile if already adjacent; NO_CELL if there is none.
const NO_CELL := Vector2i(-999, -999)


func _landing(u: Dictionary, target: Vector2i) -> Vector2i:
	var best := NO_CELL
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = target + dir
		if c != u.pos and (not _map.inside(c) or _map.blocked(c) or _occupied(c)):
			continue
		if absi(_map.level(c) - _map.level(target)) > 1:
			continue
		if best == NO_CELL or BattleRules.distance(u.pos, c) < BattleRules.distance(u.pos, best):
			best = c
	return best


## Tiles a skill hits when used on a target at `at`.
func _tiles(u: Dictionary, skill: Dictionary, at: Vector2i) -> Array[Vector2i]:
	if skill.get("area", "") == "line":
		return BattleRules.line_tiles(u.pos, at, int(skill.range[1]))
	return BattleRules.area_tiles(skill.get("area", "single"), u.pos if skill.get("center", "") == "self" else at)


func _hits(u: Dictionary, skill: Dictionary, center: Vector2i) -> Array:
	var tiles := _tiles(u, skill, center)
	return _pool(u, skill).filter(func(e): return tiles.has(e.pos))


func _pick(u: Dictionary, cands: Array, pattern: String, skill: Dictionary) -> Dictionary:
	var best: Dictionary = cands[0]
	var best_score := -INF
	for e in cands:
		var score := 0.0
		match pattern:
			"lowest_hp":
				# Allies by share of HP (a scratched mage is less urgent than a half-dead warrior).
				score = -float(e.hp) if e.team != u.team else -float(e.hp) / e.max_hp
			"highest_hp":
				score = float(e.hp)
			"most_in_area":
				score = _hits(u, skill, e.pos).size() * 100.0 - BattleRules.distance(u.pos, e.pos)
			_:
				score = -float(BattleRules.distance(u.pos, e.pos))
		if score > best_score:
			best_score = score
			best = e
	return best


func _occupied(pos: Vector2i) -> bool:
	return _units.any(func(o): return o.alive and o.pos == pos)


## How far `d` is from the wanted band [lo, hi]; 0 = in range.
static func _band_error(d: int, lo: int, hi: int) -> int:
	if d < lo:
		return lo - d
	if d > hi:
		return d - hi
	return 0


## Walking distance from every free tile to `target`, around obstacles and by the height
## rules (units ignored).
func _goal_distances(target: Vector2i) -> Dictionary:
	var dist := {target: 0}
	var queue: Array[Vector2i] = [target]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var n: Vector2i = p + dir
			if not dist.has(n) and _map.can_step(n, p):
				dist[n] = int(dist[p]) + 1
				queue.append(n)
	return dist


## Breadth-first search over tiles reachable within `move` steps (units and obstacles block;
## units with "flying" in data/monsters pass over both but must end on a free tile),
## then picks the tile closest to the wanted range band, in range the first one reached; ties: shorter walk to the target
## around obstacles, shorter path, same row as the target (looks tidier), search order.
func _move_into_range(u: Dictionary, target: Vector2i, lo: int, hi: int, skill: Dictionary = {}) -> void:
	var start: Vector2i = u.pos
	if _range_error(start, target, lo, hi, skill) == 0:
		return
	var steps := int(_stats(u).move)
	var dist := {start: 0}
	var prev := {}
	var queue: Array[Vector2i] = [start]
	var best := start
	var goal := _goal_distances(target)
	var far := _w * _h
	var best_key := Vector4i(_range_error(start, target, lo, hi, skill), int(goal.get(start, far)), 0, absi(start.y - target.y))
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		if int(dist[p]) >= steps:
			continue
		for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var n: Vector2i = p + dir
			if dist.has(n) or not _map.inside(n):
				continue
			var flying: bool = u.get("flying", false)
			if not flying and not _map.can_step(p, n):
				continue
			var blocked := _occupied(n) or _map.blocked(n)
			if blocked and not flying:
				continue
			dist[n] = int(dist[p]) + 1
			prev[n] = p
			queue.append(n)
			if blocked:
				continue  # flying units pass over units and obstacles but can't stop there
			var key := Vector4i(_range_error(n, target, lo, hi, skill), int(goal.get(n, far)), dist[n], absi(n.y - target.y))
			if key.x == 0:
				key.y = 0  # in range: stop here, don't walk up to the target (ranged units keep their distance)
			if key < best_key:
				best_key = key
				best = n
	if best != start:
		# The first enemy trap on the way ends the walk. Flying units pass over traps.
		var step := best
		while not _traps.is_empty() and step != start:
			if _trap_hits(u, step):
				best = step
			step = prev[step]
		u.pos = best
		_log.add(_round, "move", {"uid": u.uid, "from": start, "to": best})
		_trigger_trap(u)


func _trap_hits(u: Dictionary, cell: Vector2i) -> bool:
	return _traps.has(cell) and _traps[cell].owner.team != u.team and not u.get("flying", false)


func _trigger_trap(u: Dictionary) -> void:
	if not _trap_hits(u, u.pos):
		return
	var trap: Dictionary = _traps[u.pos]
	_traps.erase(u.pos)
	_log.add(_round, "trap", {"uid": u.uid, "pos": u.pos, "skill_name": trap.skill.name, "impact": trap.skill.get("impact", "")})
	_strike(trap.owner, trap.skill, int(trap.level), u.pos)


## Traps go on the enemy's walking route towards the trapper: the free tile nearest to the enemy
## that is in range. NO_CELL if there is none (enemy already adjacent, no route).
func _trap_spot(u: Dictionary, enemy: Dictionary, skill: Dictionary) -> Vector2i:
	var goal := _goal_distances(u.pos)
	var at: Vector2i = enemy.pos
	while int(goal.get(at, 0)) > 1:
		for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			if int(goal.get(at + dir, -1)) == int(goal[at]) - 1:
				at += dir
				break
		if BattleRules.distance(u.pos, at) <= int(skill.trap_range) and not _traps.has(at) and not _occupied(at) and not _map.blocked(at):
			return at
	return NO_CELL


## Lays the trap; it stays until an enemy walks into it, then acts like a normal strike
## with magic-style certainty (damage_type of the skill decides), stats taken at that moment.
func _set_trap(u: Dictionary, skill: Dictionary, level: int, enemy: Dictionary) -> void:
	var spot := _trap_spot(u, enemy, skill)
	_log_action(u, skill, spot, spot, false)
	_traps[spot] = {"owner": u, "skill": skill, "level": level}
	_log.add(_round, "trap_set", {"uid": u.uid, "pos": spot})


func _execute(u: Dictionary, skill: Dictionary, level: int, target: Dictionary) -> void:
	if skill.get("leap", false):
		var land := _landing(u, target.pos)
		if land != u.pos:
			_log.add(_round, "leap", {"uid": u.uid, "from": u.pos, "to": land})
			u.pos = land
			_trigger_trap(u)
			if not u.alive:
				return
	if int(skill.get("cooldown", 0)) > 0:
		u.cooldowns[skill.id] = _time + int(skill.cooldown) * _beat()
	if u.has("char_id") and skill.id != CombatantFactory.BASIC_ID:
		_log.count_use(u.char_id, skill.id)
	if skill.get("trap", false):
		_set_trap(u, skill, level, target)
		return
	var center: Vector2i = u.pos if skill.get("center", "") == "self" else target.pos
	for i in int(skill.get("hits", 1)):
		if not u.alive or _hits(u, skill, target.pos).is_empty():
			return  # everyone fell to an earlier strike, or the user to a counter
		_log_action(u, skill, target.pos, center, i > 0)
		if skill.get("targets", "enemies") == "enemies":
			_strike(u, skill, level, target.pos)
		else:
			_support(u, skill, level, target.pos)


func _log_action(u: Dictionary, skill: Dictionary, target: Vector2i, center: Vector2i, repeat: bool) -> void:
	_log.add(_round, "action", {"uid": u.uid, "skill": skill.get("id", ""), "skill_name": skill.get("name", ""),
		"target": target, "center": center, "tiles": _tiles(u, skill, target), "element": skill.get("element", "physical"), "repeat": repeat,
		"anim": skill.get("anim", ""), "sheet_anim": skill.get("sheet_anim", ""), "projectile": skill.get("projectile", ""), "impact": skill.get("impact", "")})


## Heals and / or buffs the allies in the skill's area. Never misses, no crits.
func _support(u: Dictionary, skill: Dictionary, level: int, at: Vector2i) -> void:
	for t in _hits(u, skill, at):
		if skill.get("heal", false) and t.hp < t.max_hp:
			var v := float(DB.bal("combat/damage_variance", 0.1))
			_heal(t, roundi(StatCalculator.raw_damage(skill.scaling, level, _stats(u)) * _rng.randf_range(1.0 - v, 1.0 + v)))
		if skill.has("status"):
			_add_status(u, skill, t, level)


func _heal(t: Dictionary, amount: int) -> void:
	var healed := mini(t.max_hp - t.hp, maxi(1, amount))
	t.hp += healed
	_log.add(_round, "heal", {"uid": t.uid, "amount": healed, "hp": t.hp})


## "cover" status: its caster takes that share of the damage while next to the protected unit
## (diagonals count). Returns what is left for the unit itself.
func _cover(t: Dictionary, amount: int) -> int:
	for s in t.statuses.values():
		if s.has("cover") and s.source != t.uid:
			var guard: Dictionary = _units[s.source]
			var d: Vector2i = (guard.pos - t.pos).abs()
			var part := floori(amount * float(s.cover))
			if guard.alive and maxi(d.x, d.y) <= 1 and part > 0 and amount > part:
				_lose_hp(guard, part, {"crit": false, "element_mult": 1.0})
				return amount - part
	return amount


## Riposte: a unit with a "counter" status strikes back once at whoever attacked it physically
## from within its basic skill's range. Counters are never countered.
func _counter(t: Dictionary, attacker: Dictionary) -> void:
	for s in t.statuses.values():
		if s.has("counter") and t.alive and attacker.alive and _in_range(t.pos, attacker.pos, t.basic):
			var skill: Dictionary = t.basic.duplicate(true)
			skill.id = "counter"
			skill.name = Loc.name_of("status", s.id)
			skill.scaling.base = float(s.counter)
			_log_action(t, skill, attacker.pos, attacker.pos, false)
			_strike(t, skill, 1, attacker.pos)
			return


## One strike against everyone in the skill's area.
func _strike(u: Dictionary, skill: Dictionary, level: int, at: Vector2i) -> void:
	var magic: bool = skill.get("damage_type", "physical") == "magic"
	var stats := _stats(u)
	var targets := _hits(u, skill, at)
	for t in targets:
		if not skill.has("scaling"):  # pure effects (taunt) always work
			_add_status(u, skill, t, level)
			continue
		if not t.alive:
			continue  # fell while covering a neighbour hit by the same strike
		var t_stats := _stats(t)
		if not magic and _rng.randf() > StatCalculator.hit_chance(stats.dex, t_stats.agi, _map.level(u.pos) - _map.level(t.pos)) + float(skill.get("hit_bonus", 0.0)):
			_log.add(_round, "miss", {"uid": t.uid})
			continue
		var dmg := StatCalculator.raw_damage(skill.scaling, level, stats)
		var elem := StatCalculator.element_multiplier(skill.get("element", "physical"), t.element)
		dmg *= elem
		var crit := _rng.randf() < StatCalculator.crit_chance(stats.dex, u.crit_bonus + float(skill.get("crit_bonus", 0.0)))
		if crit:
			dmg *= float(DB.bal("combat/crit_multiplier", 1.5))
			if u.has("char_id") and u.weapon_type != "":
				_log.count_crit(u.char_id, u.weapon_type)
		dmg *= StatCalculator.defense_factor(t_stats.res if magic else t_stats.def)
		var v := float(DB.bal("combat/damage_variance", 0.1))
		dmg *= _rng.randf_range(1.0 - v, 1.0 + v)
		var amount := maxi(1, roundi(dmg))
		amount = _cover(t, amount)
		var dealt := mini(amount, t.hp)
		_lose_hp(t, amount, {"crit": crit, "element_mult": elem})
		if skill.has("drain") and u.hp < u.max_hp:
			_heal(u, roundi(dealt * float(skill.drain)))
		if skill.has("steal") and t.has("monster_id") and not t.get("robbed", false) and _rng.randf() < float(skill.steal):
			t["robbed"] = true  # once per monster
			_log.stolen.append({"monster_id": t.monster_id, "level": t.level})
			_log.add(_round, "steal", {"uid": u.uid, "from": t.uid})
		if skill.has("status") and t.alive:
			_add_status(u, skill, t, level)
	if not magic and skill.id != "counter":
		for t in targets:
			_counter(t, u)

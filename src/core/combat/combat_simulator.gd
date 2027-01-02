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
## "pierce" (ignores defence), "strip" (removes protection), "avenge" (stronger against who just attacked
## an ally), "chain" (jumps on at that share), "targets_max" (one shot each at several targets),
## "cost_hp" (share of the own HP), "element": "last" (element of the last spell), area "sweep".
## Bosses ("boss" of a unit, see data/README.md): their big skill has its own "windup" and only breaks off
## after "break" of their HP in damage; being stunned, held or silenced costs them a little time instead.
## Area "wilds" = everything around the user except beside trees, rocks and walls; enemies take cover there.
## Class traits (data/classes "trait") and passive effects ("passives" of a unit) are looked up by name.
## Second group: "opens" / "spends" (gaps in the guard, see _openings), "lone", "vs_flying", "in_shadow" (more
## damage in that case), "payback" (damage taken for others comes back), "knockback", "heal_weakest" / "drain_missing",
## "cleanse", "spread" (poisons jump over), "duel" (both only attack each other), "shade" (casts a shadow),
## "unblockable", status "no_block" / "shield_up" (see _block), "others" (allies without the user), areas "behind", "diamond_2" and "shadows".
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
## Vector2i -> { "team", "until" }: shadows left by shadow runners ("shadow_trail").
var _shadows: Dictionary = {}
## State of BattleEffects: zones on tiles, what happens on a later beat [[beat, Callable]], who gets up again.
var zones: Array = []
var later: Array = []
var risers: Array = []
var fx_depth := 0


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
	_shadows = {}
	zones = []
	later = []
	risers = []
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
	_shadows = {}
	zones = []
	later = []
	risers = []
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
		"element": u.get("element", "neutral"), "attack_anim": u.basic.get("anim", ""), "msprite": u.get("msprite", {}),
		"minion": u.get("minion", false), "tint": u.get("tint", ""), "boss": u.has("boss")}


func _run() -> BattleLog:
	var beat := _beat()
	var max_beats := int(DB.bal("combat/max_beats", 40))
	_round = 1
	_time = 0.0
	_next_beat = beat
	for u in _units:
		u.next_at = _wait_after(u, "light")  # fast units open the fight
	for u in _units.duplicate():
		BattleEffects.fire(self, u, "start")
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
			u.next_at = _time + _wait_after(u, weight) * (1.0 + float(u.get("slow_hands", 0.0)))
		if u.get("again", false):
			u.erase("again")
			u.next_at = _time + 1.0
	_log.winner = _winner()
	if _log.winner == "":
		_log.winner = "draw"
	_count_ending()
	_log.add(_round, "battle_end", {"winner": _log.winner})
	return _log


## Units start on their side's deployment pad in their formation (Formation.cells). Without
## a formation or pads: in the start zone, spread over the rows (every other row, then gaps).
func _place(team: Array, side: String, formation_id: String = "") -> void:
	var zone: Array = _map.start_left if side == "a" else _map.start_right
	var slots: Array = Formation.cells(_map, side, formation_id, 99)
	var place := {}  # number in the team -> cell
	for i in team.size():
		if int(team[i].get("slot", i)) < slots.size():
			place[i] = slots[int(team[i].get("slot", i))]
	var chosen: Array = place.values()
	var settled := chosen.size()
	for gap in [2, 1, 0]:
		for c in zone:
			if chosen.size() < team.size() and not chosen.has(c) and chosen.all(func(o): return absi(o.y - c.y) >= gap and o != c):
				chosen.append(c)
	for i in team.size():
		if not place.has(i):
			place[i] = chosen[settled] if settled < chosen.size() else Vector2i(0 if side == "a" else _w - 1, i)
			settled += 1
		_add_unit(team[i], side, place[i], formation_id if side == "a" else "", i)


func _add_unit(data: Dictionary, side: String, cell: Vector2i, formation_id := "", slot := 0) -> void:
	var u: Dictionary = data.duplicate(true)
	u.uid = _units.size()
	u.team = side
	u.alive = true
	u.cooldowns = {}  # skill id -> time at which it is ready again
	u.statuses = {}
	u.pos = cell
	if formation_id != "":
		Formation.apply(u, Formation.effects(formation_id, int(data.get("slot", slot))))
	_units.append(u)
	u["struck_at"] = -INF  # when and whom (uid) it last attacked
	u["struck_uid"] = -1


func _alive(team: String = "") -> Array:
	return _units.filter(func(u): return u.alive and (team == "" or u.team == team))


## Minions do not count, whoever is about to get up again does.
func _standing(team: String) -> int:
	return _alive(team).filter(func(u): return not u.get("minion", false)).size() + risers.filter(func(r): return r.team == team).size()


func _winner() -> String:
	var a := _standing("a")
	var b := _standing("b")
	if a == 0 and b == 0:
		return "draw"
	if b == 0:
		return "a"
	if a == 0:
		return "b"
	return ""


func _enemies_of(u: Dictionary) -> Array:
	return _alive("b" if u.team == "a" else "a").filter(func(e): return not _has_status(e, "untargetable"))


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
	var order := _alive().filter(func(u): return not u.get("idle", false))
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
		match u.get("trait", ""):
			"herb_pouch":
				u["herbs"] = mini(3, int(u.get("herbs", 0)) + 1)
			"steady_hand":
				_steady(u, mini(3, int(u.get("steady", 0)) + 1))
	BattleEffects.on_beat(self)
	_expire_statuses()
	var gone := _shadows.keys().filter(func(c): return _shadows[c].until <= _time + EPS)
	if not gone.is_empty():
		for c in gone:
			_shadows.erase(c)
		_log.add(_round, "shadow_end", {"tiles": gone})


## Returns the weight of what the unit did (walking or waiting counts as light).
func _take_turn(u: Dictionary) -> String:
	u["acted"] = _round
	u["walked"] = 0
	if _has_status(u, "stun"):
		if u.has("casting"):
			_break_windup(u)
		return "light"
	if u.has("casting"):
		return _finish_windup(u)
	var weight := _act(u)
	_take_cover(u)
	return weight


## Master skills are announced and land after the wind-up, sooner for fast units.
func _start_windup(u: Dictionary, slot: Dictionary) -> void:
	u["casting"] = {"slot": slot, "at": _time + _beat() * float(slot.skill.get("windup", DB.bal("combat/timeline/windup", 0.5))) / _tempo(u), "taken": 0}
	_log.add(_round, "windup", {"uid": u.uid, "skill_name": slot.skill.name})
	if slot.skill.get("area", "") == "wilds":
		u.casting["tiles"] = _tiles(u, slot.skill, u.pos)
		_log.add(_round, "zone", {"uid": u.uid, "tiles": u.casting.tiles.duplicate(), "kind": "warning"})


## The marked ground of an announced skill is free again.
func _end_warning(u: Dictionary) -> void:
	if u.get("casting", {}).has("tiles"):
		_log.add(_round, "zone_end", {"uid": u.uid, "tiles": u.casting.tiles, "kind": "warning"})


## Whoever has not walked yet leaves the ground an enemy is about to strike, if cover is near.
func _take_cover(u: Dictionary) -> void:
	if not u.alive or int(u.get("walked", 0)) > 0:
		return
	var danger := {}
	for e in _enemies_of(u):
		for c in e.get("casting", {}).get("tiles", []):
			danger[c] = true
	if not danger.has(u.pos):
		return
	var steps := int(_stats(u).move)
	var dist := {u.pos: 0}
	var queue: Array[Vector2i] = [u.pos]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		if not danger.has(p):
			var from: Vector2i = u.pos
			u.pos = p
			u["walked"] = int(dist[p])
			_log.add(_round, "move", {"uid": u.uid, "from": from, "to": p})
			_steady(u, 0)
			_trigger_trap(u)
			return
		for dir in BattleEffects.DIRS:
			var n: Vector2i = p + dir
			if int(dist[p]) < steps and not dist.has(n) and _map.inside(n) and _map.can_step(p, n) and not _occupied(n):
				dist[n] = int(dist[p]) + 1
				queue.append(n)


## The target is picked when the skill lands; without one in range it fizzles.
func _finish_windup(u: Dictionary) -> String:
	var slot: Dictionary = u.casting.slot
	var cands := _allowed(u, _pool(u, slot.skill)).filter(func(e): return _can_hit(u, slot.skill, e))
	if cands.is_empty():
		_break_windup(u)
		return "light"
	var chosen := _pick(u, cands, slot.target, slot.skill)
	_end_warning(u)
	u.erase("casting")
	_execute(u, slot.skill, int(slot.level), chosen)
	return skill_weight(slot.skill)


## An interrupted skill is ready again after half its cooldown; the unit loses the turn.
func _break_windup(u: Dictionary) -> void:
	var skill: Dictionary = u.casting.slot.skill
	_end_warning(u)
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
		for m in s.get("mods", []):
			out[m.stat] = maxf(0.0, float(out[m.stat]) * (1.0 + float(m.pct) / 100.0))
	return out


## Skill "status": { "id", "rounds" (duration in beats), and either "stat" + "pct" / "add"
## (changes that stat), "damage" (share of the skill's scaling stat lost per beat) or "counter"
## (strikes back at that % of the basic skill's stat when attacked physically within its range) }.
## Further keys: "mods" ([{ stat, pct }]), "taken" / "dealt" (share more or less damage), "ward" (less from the
## element that hit last), "mark" (attackers heal by that share), "silence" (basic skill only),
## "parry_spell" (weakens the next spell), "untargetable", "bite" (share of the stat lost with every own attack),
## "grow" (added to "pct" every beat), "jealous" (doubled while the bearer attacks someone else), "once" (cover for one hit).
## "per_level" is added to the first of LEVELLED the status has for every skill level above 1.
## The same status does not stack: a new one replaces the old one.
const LEVELLED := ["counter", "cover", "taken", "dealt", "ward", "mark", "parry_spell"]


func _add_status(u: Dictionary, skill: Dictionary, target: Dictionary, level: int = 1) -> void:
	if target.get("immune", []).has(skill.status.id):
		return
	if target.has("boss") and target.get("team", "") != u.get("team", "") and _holds_back(skill.status):
		var lost := _beat() * float(DB.bal("combat/boss/held", 0.25))
		target.next_at += lost
		if target.has("casting"):
			target.casting.at += lost
		return
	var s: Dictionary = skill.status.duplicate(true)
	var scale_stat: String = skill.get("scaling", {}).get("stat", skill.get("scaling_stat", u.get("basic", {}).get("scaling", {}).get("stat", "str")))
	if u.get("team", "") == target.get("team", "") and _has_status(target, "sealed"):
		return
	if _passive(target, "calm") > 0.0 and (s.has("taunt") or s.has("silence")):
		return
	s["source"] = u.uid
	s["hostile"] = u.get("team", "") != target.get("team", "")
	var poison := POISONS.has(s.id)
	s["until"] = _time + (int(s.rounds) + (int(_passive(u, "long_poison")) if poison else 0)) * _beat()
	if poison and s.hostile and not target.statuses.has(s.id):
		_deed(u, "poison")
	if s.has("bite"):
		s["per_attack"] = maxi(1, roundi(float(s.bite) * float(_stats(u)[scale_stat])))
	if s.has("per_level"):
		var keys := LEVELLED.filter(func(k): return s.has(k))
		var key: String = keys[0] if not keys.is_empty() else "pct"
		s[key] = float(s[key]) + float(s.per_level) * (level - 1)
	if s.has("damage"):
		s["per_turn"] = maxi(1, roundi(float(s.damage) * float(_stats(u)[scale_stat])))
	if s.has("ward"):
		s["element"] = target.get("hit_element", "")
	if s.has("max"):  # stacks: every new layer makes it stronger
		var before: Dictionary = target.statuses.get(s.id, {})
		s["n"] = mini(int(s.max), int(before.get("n", 0)) + 1)
		for key in ["pct", "add", "taken", "dealt", "acc", "per_turn"]:
			if s.has(key):
				s[key] = s[key] * int(s.n)
		if int(s.n) >= int(s.max) and s.has("full"):
			target.statuses.erase(s.id)
			BattleEffects.act_all(self, u, s.full, {"t": target})
			return
	target.statuses[s.id] = s
	_log.add(_round, "status", {"uid": target.uid, "status": s.id})


## Does this status keep someone from acting or walking?
static func _holds_back(s: Dictionary) -> bool:
	return s.has("stun") or s.has("silence") or (s.get("stat", "") == "move" and float(s.get("add", 0)) <= -5.0)


func _tick_damage(u: Dictionary) -> void:
	var poisons: int = u.statuses.keys().filter(func(id): return POISONS.has(id)).size()
	for s in u.statuses.values():
		if s.has("per_turn") and u.alive:
			var amount := float(s.per_turn)
			if POISONS.has(s.id) and _units[s.source].get("trait", "") == "poison_mix":
				amount *= 1.0 + 0.25 * (poisons - 1)
			if s.get("jealous", false) and u.struck_at > _time - _beat() and u.struck_uid != s.source:
				amount *= 2.0
			_lose_hp(u, roundi(amount), {"crit": false, "element_mult": 1.0, "status": s.id})
		if s.has("grow"):
			s.pct = float(s.pct) + float(s.grow)
		if s.has("regen") and u.alive and u.hp < u.max_hp:
			_heal(u, roundi(u.max_hp * float(s.regen)))


func _expire_statuses() -> void:
	for u in _units:
		for id in u.statuses.keys():
			if u.statuses[id].until <= _time + EPS:
				u.statuses.erase(id)
				if u.alive:
					_log.add(_round, "status_end", {"uid": u.uid, "status": id})


func _lose_hp(t: Dictionary, amount: int, info: Dictionary) -> void:
	if t.statuses.has("shielded") and not info.has("paid"):
		var s: Dictionary = t.statuses.shielded
		var kept := mini(amount, int(s.shield))
		s.shield = int(s.shield) - kept
		amount -= kept
		if int(s.shield) <= 0:
			t.statuses.erase("shielded")
			_log.add(_round, "status_end", {"uid": t.uid, "status": "shielded"})
	t.hp = maxi(0, t.hp - amount)
	var event := {"uid": t.uid, "amount": amount, "hp": t.hp}
	event.merge(info)
	_log.add(_round, "damage", event)
	for id in t.statuses.keys():
		if t.statuses[id].get("wakes", false) and amount > 0:
			BattleEffects._drop(self, t, id)
	if t.hp == 0 and BattleEffects.saved(self, t):
		return
	if t.hp == 0:
		t.alive = false
		_log.add(_round, "defeat", {"uid": t.uid})
		if t.has("monster_id"):
			_log.defeated.append({"monster_id": t.monster_id, "level": t.level})
		BattleEffects.fell(self, t)
		return
	if t.hp < t.max_hp * 0.3 and _passive(t, "second_wind") > 0.0 and not t.get("winded", false):
		t["winded"] = true
		_own_status(t, "second_wind", _time + 3.0 * _beat(), {"regen": _passive(t, "second_wind")})
	if t.has("casting"):
		t.casting["taken"] = int(t.casting.get("taken", 0)) + amount
		if t.casting.taken >= t.max_hp * float(t.boss.get("break", 0.15)) if t.has("boss") else amount >= t.max_hp * float(DB.bal("combat/timeline/interrupt_hp", 0.2)):
			_break_windup(t)


func _act(u: Dictionary) -> String:
	var enemies := _allowed(u, _enemies_of(u))
	if enemies.is_empty():
		return "light"
	# 1. plan (ignoring range)
	var plan_skill: Dictionary = u.basic
	var plan_target: Dictionary = _pick(u, enemies, "nearest", u.basic)
	var options: Array = []
	if not _has_status(u, "silence"):
		options = u.slots.duplicate()
		if u.get("trait", "") == "blood_price":  # skills on cooldown for some of the own HP
			options.append_array(u.slots.map(func(s): return s.merged({"paid": true})))
	options.append(_basic_slot(u))  # basic skill last: only when no slot fits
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
				_take_arm(u, int(slot.get("arm", -1)))
				_start_windup(u, slot)
				return weight
			var chosen := _pick(u, cands, slot.target, slot.skill)
			if slot.get("paid", false):
				_pay_hp(u, PAID_SHARE)
			_take_arm(u, int(slot.get("arm", -1)))
			_execute(u, slot.skill, int(slot.level), chosen)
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
			return _alive(u.team).filter(func(o): return o.uid != u.uid or not skill.get("others", false))
		"self":
			return [u]
	return _enemies_of(u)


## A living taunter is the only enemy a taunted unit may pick (areas still hit everyone in them).
func _allowed(u: Dictionary, pool: Array) -> Array:
	if not pool.is_empty() and pool[0].team != u.team:
		var lures := pool.filter(func(e): return _has_status(e, "taunts") and BattleRules.distance(e.pos, u.pos) <= 5)
		if not lures.is_empty():
			return lures
	for s in u.get("statuses", {}).values():
		if s.get("taunt", false) or s.has("only"):
			var only := pool.filter(func(e): return e.uid == s.get("only", s.source))
			if not only.is_empty():
				return only
	return pool


## Support skills are not wasted: heals need a wounded target, buffs one without that buff.
static func _has_use(skill: Dictionary, target: Dictionary) -> bool:
	if skill.get("targets", "enemies") == "enemies":
		return true
	if skill.get("heal", false) and target.hp < target.max_hp:
		return true
	if skill.get("cleanse", false):
		return target.statuses.values().any(func(s): return s.get("hostile", false))
	if skill.has("status") and skill.status.has("ward") and target.get("hit_element", "") == "":
		return false
	return skill.has("status") and not target.statuses.has(skill.status.id)


func _valid_targets(u: Dictionary, slot: Dictionary, need_range: bool) -> Array:
	var skill: Dictionary = slot.skill
	var waiting := float(u.cooldowns.get(skill.id, 0.0)) > _time + EPS
	if waiting != slot.get("paid", false) or (waiting and u.hp <= u.max_hp * PAID_ABOVE):
		return []
	if skill.has("cost_hp") and u.hp <= ceili(u.max_hp * float(skill.cost_hp)):
		return []
	if not BattleRules.self_condition_ok(slot.condition, slot.value, u):
		return []
	return _allowed(u, _pool(u, skill)).filter(func(e):
		if not _can_hit(u, skill, e, need_range):
			return false
		return BattleRules.target_condition_ok(slot.condition, slot.value, e, _hits(u, skill, e.pos).size()))


## Useful, reachable and (optionally) in range right now, slot conditions aside.
func _can_hit(u: Dictionary, skill: Dictionary, e: Dictionary, need_range := true) -> bool:
	if skill.has("summon"):
		if BattleEffects.minions(self, u, skill.summon.minion).size() >= int(skill.summon.get("max", skill.summon.get("n", 1))):
			return false
	elif skill.has("needs"):
		if not BattleEffects.ready(self, u, skill, e):
			return false
	elif not (skill.has("also") or skill.has("zone")) and not _has_use(skill, e):
		return false
	if need_range and not _in_range(u.pos, e.pos, skill):
		return false
	if skill.get("area", "") == "shadows" and not _in_shadow(e.pos, u.team):
		return false
	if skill.get("spread", false) and _spread_to(e).is_empty():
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
	if skill.get("area", "") == "wilds":
		if u.get("casting", {}).has("tiles"):
			return u.casting.tiles
		return _wilds(u.pos, int(skill.range[1]))
	if skill.get("area", "") == "shadows":
		var cells: Array[Vector2i] = []
		cells.assign(_shadows.keys().filter(func(c): return _shadows[c].team == u.team))
		return cells
	if skill.get("area", "") == "behind":
		return [at, at + (Vector2i(signi(at.x - u.pos.x), 0) if absi(at.x - u.pos.x) >= absi(at.y - u.pos.y) else Vector2i(0, signi(at.y - u.pos.y)))]
	if skill.get("area", "") == "sweep":
		return BattleRules.sweep_tiles(u.pos, at)
	if skill.get("area", "") == "line":
		return BattleRules.line_tiles(u.pos, at, int(skill.range[1]))
	return BattleRules.area_tiles(skill.get("area", "single"), u.pos if skill.get("center", "") == "self" else at)


func _wilds(from: Vector2i, reach: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-reach, reach + 1):
		for dx in range(-reach + absi(dy), reach - absi(dy) + 1):
			var c := from + Vector2i(dx, dy)
			if not _map.inside(c) or _map.blocked(c):
				continue
			if not BattleRules.area_tiles("square_3x3", c).any(func(n): return _map.obstacles.has(n)):
				out.append(c)
	return out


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
			"farthest":
				score = float(BattleRules.distance(u.pos, e.pos))
			"most_in_area":
				score = _hits(u, skill, e.pos).size() * 100.0 - BattleRules.distance(u.pos, e.pos)
			_:
				score = -float(BattleRules.distance(u.pos, e.pos))
				if e.team != u.team and _passive(e, "silent") > 0.0 and _in_shadow(e.pos, e.team):
					score -= _passive(e, "silent")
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
		u["walked"] = int(dist[best])
		_log.add(_round, "move", {"uid": u.uid, "from": start, "to": best})
		if u.get("trait", "") == "shadow_trail":
			var left := []
			step = best
			while step != start:
				step = prev[step]
				left.append(step)
			_cast_shadow(u, left)
		_steady(u, 0)
		_trigger_trap(u)
		_approach(u)


func _trap_hits(u: Dictionary, cell: Vector2i) -> bool:
	return _traps.has(cell) and _traps[cell].owner.team != u.team and not u.get("flying", false)


func _trigger_trap(u: Dictionary) -> void:
	BattleEffects.step_on(self, u)
	if not _trap_hits(u, u.pos):
		return
	var trap: Dictionary = _traps[u.pos]
	_traps.erase(u.pos)
	_log.add(_round, "trap", {"uid": u.uid, "pos": u.pos, "skill_name": trap.skill.name, "impact": trap.skill.get("impact", "")})
	var strength := 1.0
	if trap.owner.get("trait", "") == "patience":
		strength += 0.2 * mini(3, floori((_time - float(trap.laid)) / _beat()))
	_strike(trap.owner, _stronger(trap.skill, strength), int(trap.level), u.pos)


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
	_traps[spot] = {"owner": u, "skill": skill, "level": level, "laid": _time}
	_log.add(_round, "trap_set", {"uid": u.uid, "pos": spot})


## A weapon master takes the weapon of another equipment set into his hands.
func _take_arm(u: Dictionary, index: int) -> void:
	if not u.get("arms", {}).has(index) or u.arm == index:
		return
	var arm: Dictionary = u.arms[index]
	u.arm = index
	for key in ["weapon_type", "basic", "shield", "block"]:
		u[key] = arm[key]
	_log.add(_round, "arm", {"uid": u.uid, "art": arm.art})


func _execute(u: Dictionary, skill: Dictionary, level: int, target: Dictionary) -> void:
	var at: Vector2i = target.pos
	if skill.has("delay"):
		u.cooldowns[skill.id] = _time + int(skill.cooldown) * _beat()
		if u.has("char_id"):
			_log.count_use(u.char_id, skill.id)
		_log_action(u, skill.merged({"impact": ""}, true), at, at, false)
		BattleEffects.zone(self, u, {"kind": "warning", "rounds": int(skill.delay)}, _tiles(u, skill, at))
		later.append([_round + int(skill.delay), func():
			var spot: Vector2i = target.pos if (skill.get("follow", false) or u.get("follow", false)) and target.alive and BattleRules.distance(target.pos, at) <= int(skill.get("follow_most", 99)) else at
			BattleEffects._show(self, u, "", spot, skill.get("impact", ""))
			_strike(u, _with_trait(u, skill), level, spot)
			_after_use(u, skill, level, target, spot)])
		return
	_perform(u, skill, level, target)
	_after_use(u, skill, level, target, at)


## Side effects of a skill grow by 5 % per level above 1.
static func _grown(level: int) -> float:
	return 1.0 + 0.05 * (level - 1)


## What a skill does besides striking, and what traits make of it.
func _after_use(u: Dictionary, skill: Dictionary, level: int, target: Dictionary, at: Vector2i) -> void:
	if not u.alive:
		return
	var ctx := {"t": target, "skill": skill, "level": level, "lvl": _grown(level), "at": at}
	if skill.has("zone"):
		BattleEffects.zone(self, u, skill.zone, BattleRules.area_tiles(skill.zone.get("area", skill.get("area", "single")), u.pos if skill.get("center", "") == "self" else at))
	if skill.has("summon"):
		BattleEffects.summon(self, u, skill.summon, ctx)
	BattleEffects.act_all(self, u, skill.get("also", []), ctx)
	_deed(u, "skill")
	if skill.get("targets", "") == "allies" and _alive(u.team).size() > 1:
		_deed(u, "heal_ally")
	BattleEffects.fire(self, u, "skill", ctx)
	u["prev_skill"] = skill.id
	if skill.id != "counter":
		u["last_skill"] = skill


func _perform(u: Dictionary, skill: Dictionary, level: int, target: Dictionary) -> void:
	if skill.has("pre"):
		BattleEffects.act_all(self, u, skill.pre, {"t": target, "skill": skill, "level": level, "at": target.pos})
	if skill.get("element", "") == "weakest":
		skill = skill.merged({"element": StatCalculator.weak_to(target.get("element", "neutral"))}, true)
	if skill.get("targets", "enemies") == "enemies":
		for s in u.statuses.values():
			if s.has("per_attack") and u.alive:
				_lose_hp(u, s.per_attack, {"crit": false, "element_mult": 1.0, "status": s.id})
		if not u.alive:
			return
	var jumped := false
	if skill.get("leap", false):
		var land := _landing(u, target.pos)
		if land != u.pos:
			_log.add(_round, "leap", {"uid": u.uid, "from": u.pos, "to": land, "skill": skill.id})
			if u.get("trait", "") == "shadow_trail":
				_cast_shadow(u, [u.pos])
			u.pos = land
			jumped = true
			_steady(u, 0)
			_trigger_trap(u)
			_approach(u)
			if not u.alive:
				return
	if skill.get("shade", false):
		_cast_shadow(u, [u.pos, target.pos])
	if int(skill.get("cooldown", 0)) > 0:
		u.cooldowns[skill.id] = _time + int(skill.cooldown) * _beat()
	if u.has("char_id") and skill.id != CombatantFactory.BASIC_ID:
		_log.count_use(u.char_id, skill.id)
	if skill.get("trap", false):
		_set_trap(u, skill, level, target)
		return
	if skill.has("cost_hp"):
		_pay_hp(u, float(skill.cost_hp))
	if u.get("trait", "") == "herb_pouch" and skill.id != CombatantFactory.BASIC_ID:
		skill = _with_herbs(u, skill)
	skill = _with_trait(u, skill)
	if skill.has("targets_max"):
		var others := _enemies_of(u).filter(func(e): return e.uid != target.uid and _in_range(u.pos, e.pos, skill))
		others.sort_custom(func(a, b): return BattleRules.distance(u.pos, a.pos) < BattleRules.distance(u.pos, b.pos))
		var spots: Array = ([target] + others.slice(0, int(skill.targets_max) - 1)).map(func(e): return e.pos)
		for i in spots.size():
			if u.alive and not _hits(u, skill, spots[i]).is_empty():
				_log_action(u, skill, spots[i], spots[i], i > 0)
				_strike(u, skill, level, spots[i])
		return
	var center: Vector2i = u.pos if skill.get("center", "") == "self" else target.pos
	if jumped:
		_after_leap(u)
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
			var amount := roundi(StatCalculator.raw_damage(skill.scaling, level, _stats(u)) * _rng.randf_range(1.0 - v, 1.0 + v))
			var over: int = amount - (t.max_hp - t.hp)
			_heal(t, amount)
			if over > 0 and u.get("trait", "") == "overflow":
				_own_status(t, "shielded", _time + 4.0 * _beat(), {"shield": mini(over, ceili(t.max_hp * SHIELD_MAX))})
		if skill.has("status"):
			_add_status(u, skill, t, level)
		if skill.get("cleanse", false):
			for id in t.statuses.keys():
				if t.statuses[id].get("hostile", false):
					t.statuses.erase(id)
					_log.add(_round, "status_end", {"uid": t.uid, "status": id})
					break


func _heal(t: Dictionary, amount: int) -> void:
	for s in t.statuses.values():
		amount = roundi(amount * (1.0 + float(s.get("healing", 0.0))))
	var healed := mini(t.max_hp - t.hp, maxi(1, amount))
	t.hp += healed
	_log.add(_round, "heal", {"uid": t.uid, "amount": healed, "hp": t.hp})


## "cover" status: its caster takes that share of the damage while next to the protected unit
## (diagonals count). Returns what is left for the unit itself.
func _cover(t: Dictionary, amount: int) -> int:
	for o in _alive(t.team):
		if o.get("trait", "") == "bodyguard" and _beside(o, t):
			var share := floori(amount * BODYGUARD)
			if share > 0:
				o["absorbed"] = int(o.get("absorbed", 0)) + share
				_lose_hp(o, maxi(1, share / 2), {"crit": false, "element_mult": 1.0})
				amount -= share
			break
	for s in t.statuses.values():
		if s.has("cover") and s.source != t.uid:
			var guard: Dictionary = _units[s.source]
			var d: Vector2i = (guard.pos - t.pos).abs()
			var part := floori(amount * float(s.cover))
			if guard.alive and maxi(d.x, d.y) <= 1 and part > 0 and (amount > part or float(s.cover) >= 1.0):
				guard["absorbed"] = int(guard.get("absorbed", 0)) + part
				_lose_hp(guard, part, {"crit": false, "element_mult": 1.0})
				if s.get("once", false):
					t.statuses.erase(s.id)
					_log.add(_round, "status_end", {"uid": t.uid, "status": s.id})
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


## "blood_price": a skill on cooldown costs this share of the HP and is only used above PAID_ABOVE.
const PAID_SHARE := 0.1
const PAID_ABOVE := 0.6
const NO_ELEMENT := ["physical", "neutral", "last", ""]


func _pay_hp(u: Dictionary, share: float) -> void:
	_lose_hp(u, clampi(roundi(u.max_hp * share), 0, u.hp - 1), {"crit": false, "element_mult": 1.0, "paid": true})


## The skill as this unit uses it right now: element of the last spell, class traits.
func _with_trait(u: Dictionary, skill: Dictionary) -> Dictionary:
	if skill.get("targets", "enemies") != "enemies" or not skill.has("scaling"):
		return skill
	var out := skill.duplicate()
	out["scaling"] = skill.scaling.duplicate()
	if skill.get("element", "") == "last":
		out["element"] = u.get("last_element", "arcane")
	var magic: bool = skill.get("damage_type", "physical") == "magic"
	var strength := 1.0
	match u.get("trait", ""):
		"changing_arrow":
			if skill.get("anim", "") == "shoot":
				u["shots"] = int(u.get("shots", 0)) + 1
				if u.shots % 2 == 0:
					out["damage_type"] = "magic"
					out["projectile"] = "magic_arrow"
		"charged_blade":
			if not magic and u.get("blade", "") != "":
				out["element"] = u.blade
				strength = 1.25
				u.blade = ""
			elif magic and not NO_ELEMENT.has(out.element):
				u["blade"] = out.element
		"oath":
			if not magic and u.get("oath", false):
				strength = 1.2
				u.oath = false
	out.scaling["base"] = float(out.scaling.base) * strength
	out.scaling["per_level"] = float(out.scaling.get("per_level", 0.0)) * strength
	out.scaling["secondary_ratio"] = float(out.scaling.get("secondary_ratio", 0.0)) * strength
	if magic and not NO_ELEMENT.has(out.element):
		u["last_element"] = out.element
	if magic and _passive(u, "flow") > 0.0:
		for slot in u.slots:
			if slot.skill.get("damage_type", "") == "physical" and u.cooldowns.has(slot.skill.id):
				u.cooldowns[slot.skill.id] -= _passive(u, "flow") * _beat()
	if not magic and u.get("cast_before", false):
		_deed(u, "spell_then_strike")
	u["cast_before"] = magic
	return out


static func _passive(u: Dictionary, effect: String) -> float:
	return float(u.get("passives", {}).get(effect, 0.0))


static func _has_status(u: Dictionary, key: String) -> bool:
	return u.statuses.values().any(func(s): return s.has(key))


static func _is_weakened(u: Dictionary) -> bool:
	return u.statuses.values().any(func(s): return s.get("mods", []).any(func(m): return float(m.pct) < 0.0) or (s.get("stat", "") in ["def", "res"] and float(s.get("pct", 0)) < 0))


static func _beside(a: Dictionary, b: Dictionary) -> bool:
	var d: Vector2i = (a.pos - b.pos).abs()
	return a.uid != b.uid and maxi(d.x, d.y) == 1


func _deed(u: Dictionary, deed: String) -> void:
	if u.has("char_id"):
		_log.count_deed(u.char_id, deed)


func _count_ending() -> void:
	if _log.winner != "a":
		return
	var team := _units.filter(func(u): return u.team == "a" and not u.get("minion", false))
	for u in team:
		if team.all(func(o): return o.alive):
			_deed(u, "clean_win")
		_deed(u, "win")
		if team.size() > 1 and u.alive and team.all(func(o): return o.uid == u.uid or not o.alive):
			_deed(u, "last_standing")
		if u.alive and u.hp < u.max_hp * 0.1:
			_deed(u, "brink_win")
		if not u.has("was_hit"):
			_deed(u, "untouched_win")
		if not u.alive:
			_deed(u, "fallen_win")
		if _round >= 12:
			_deed(u, "long_win")
		if u.alive and u.hp < u.max_hp * 0.3:
			_deed(u, "close_win")


## Everything besides stats, element and crit that changes the damage of a strike.
func _damage_factor(u: Dictionary, skill: Dictionary, t: Dictionary, elem: float) -> float:
	var f := 1.0
	var element: String = skill.get("element", "physical")
	var used := []
	for s in u.statuses.values():
		f *= 1.0 + float(s.get("dealt", 0.0))
		if s.get("boost", false) and not skill.get("fx", false):
			u["spends_boost"] = true
	for s in t.statuses.values():
		if not s.has("vs") or s.vs.has(element):
			f *= 1.0 + float(s.get("taken", 0.0))
			if s.get("spent", false) and not skill.get("fx", false):
				used.append(s.id)
		if s.has("ward") and s.element == element:
			f *= 1.0 - float(s.ward)
	for id in used:
		BattleEffects._drop(self, t, id)
	f *= maxf(0.1, 1.0 + BattleEffects.mod(self, u, "dmg", {"t": t, "skill": skill, "elem": elem}, skill.get("mods", [])))
	f *= maxf(0.1, 1.0 - BattleEffects.mod(self, t, "def", {"t": u, "skill": skill}))
	if skill.has("avenge") and t.struck_uid != u.uid and t.struck_at >= _time - 2.0 * _beat():
		f *= 1.0 + float(skill.avenge)
	if skill.has("spends"):
		f *= 1.0 + float(skill.spends) * _openings(t)
	if skill.has("lone") and not _alive(t.team).any(func(o): return _beside(o, t)):
		f *= 1.0 + float(skill.lone)
	if skill.has("vs_flying") and t.get("flying", false):
		f *= 1.0 + float(skill.vs_flying)
	if skill.has("in_shadow") and (_in_shadow(u.pos, u.team) or _in_shadow(t.pos, u.team)):
		f *= 1.0 + float(skill.in_shadow)
	if u.get("trait", "") == "duel" and _enemies_of(u).filter(func(e): return _beside(e, u)).size() == 1:
		f *= 1.2
	var magic: bool = skill.get("damage_type", "physical") == "magic"
	if magic and u.get("trait", "") == "focus" and not _alive(t.team).any(func(e): return _beside(e, u)):
		f *= 1.1
	if not magic:
		f *= 1.0 + _passive(u, "strikes")
	if _is_weakened(t):
		f *= 1.0 + _passive(u, "vs_weakened")
	if elem > 1.0:
		f *= 1.0 + _passive(u, "vs_weakness")
	if u.get("trait", "") == "echo" and not NO_ELEMENT.has(element):
		if t.get("echo", element) != element:
			f *= 1.2
		t["echo"] = element
	return f


## Bookkeeping after a strike has landed: deeds, vows, marks, pushes.
func _after_hit(u: Dictionary, skill: Dictionary, t: Dictionary, dealt: int, hp_before: int, elem: float, weakened: bool) -> void:
	var element: String = skill.get("element", "physical")
	u.struck_at = _time
	u.struck_uid = t.uid
	t.get_or_add("attackers", {})[u.uid] = true
	if t.alive and ((u.get("trait", "") in ["openings", "duel"] and skill.get("anim", "") == "thrust") or skill.has("opens") or skill.has("spends")):
		if skill.has("spends"):
			_set_openings(u, t, 1 if u.get("trait", "") == "duel" else 0)
		else:
			_set_openings(u, t, mini(3, _openings(t) + int(skill.get("opens", 1))))
	if not skill.get("fx", false):
		_deed(u, "hit")
		_deed(t, "was_hit")
		if t.get("flying", false):
			_deed(u, "hit_flying")
		if not BattleEffects.hostile(t).is_empty():
			_deed(u, "hit_afflicted")
	if not t.alive:
		_deed(u, "kill")
		if not BattleEffects.hostile(t).is_empty():
			_deed(u, "kill_afflicted")
	if not t.alive and t.attackers.size() == 1:
		_deed(u, "solo_kill")
	if not t.alive and u.alive and u.hp < u.max_hp and _passive(u, "kill_heal") > 0.0:
		_heal(u, roundi(u.max_hp * _passive(u, "kill_heal")))
	if _in_shadow(u.pos, u.team) or _in_shadow(t.pos, u.team):
		_deed(u, "hit_in_shadow")
	if u.alive:
		if skill.has("drain_missing") and u.hp < u.max_hp:
			_heal(u, ceili(dealt * float(skill.drain_missing) * (1.0 - float(u.hp) / u.max_hp)))
			_deed(u, "self_heal")
		var wounded := _alive(u.team).filter(func(o): return o.hp < o.max_hp)
		if skill.has("heal_weakest") and not wounded.is_empty():
			wounded.sort_custom(func(a, b): return float(a.hp) / a.max_hp < float(b.hp) / b.max_hp)
			_heal(wounded[0], ceili(dealt * float(skill.heal_weakest)))
			_deed(u, "heal_by_hit")
		if u.get("trait", "") == "giving_hands":
			for o in wounded:
				if (o.uid == u.uid or _beside(o, u)) and o.hp < o.max_hp:
					_heal(o, ceili(dealt * GIVING))
					if o.uid != u.uid:
						_deed(u, "heal_by_hit")
	if skill.get("knockback", false) and t.alive:
		_push(u, t)
	t["was_hit"] = true
	if not t.alive and hp_before == t.max_hp:
		_deed(u, "one_hit")
	if weakened:
		_deed(u, "hit_weakened")
	if elem > 1.0:
		_deed(u, "hit_weakness")
	if not NO_ELEMENT.has(element):
		t["hit_element"] = element
		if element in ["fire", "water", "lightning"]:
			var seen: Dictionary = t.get_or_add("elements", {}).get_or_add(u.uid, {})
			seen[element] = true
			if seen.size() == 3 and not seen.has("counted"):
				seen["counted"] = true
				_deed(u, "three_elements")
	for o in _alive(t.team):
		if _beside(o, t):
			_deed(o, "ally_hit_beside")
		if o.get("trait", "") == "oath" and o.uid != t.uid and _ward_of(o) == t.uid:
			o["oath"] = true
	for s in t.statuses.values():
		if s.has("mark") and u.alive and u.hp < u.max_hp:
			_heal(u, ceili(dealt * float(s.mark) * (1.0 + (_passive(u, "self_heal") if s.source == u.uid else 0.0))))
			if s.source == u.uid:
				_deed(u, "self_heal")
	if t.alive and skill.get("damage_type", "physical") == "physical" and _passive(u, "push") > 0.0 and _rng.randf() < _passive(u, "push"):
		_push(u, t)


## The ally a knight has sworn to protect: the one with the fewest HP at full health.
func _ward_of(knight: Dictionary) -> int:
	var best := -1
	var hp := INF
	for o in _units:
		if o.team == knight.team and o.uid != knight.uid and o.max_hp < hp:
			hp = o.max_hp
			best = o.uid
	return best


func _push(u: Dictionary, t: Dictionary) -> void:
	var d: Vector2i = t.pos - u.pos
	var to: Vector2i = t.pos + (Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y)))
	if t.get("trait", "") == "steadfast" and t.get("shield", false):
		return
	if _occupied(to) or not _map.inside(to) or _map.blocked(to) or not _map.can_step(t.pos, to):
		return
	_log.add(_round, "push", {"uid": t.uid, "from": t.pos, "to": to})
	t.pos = to
	_steady(t, 0)
	_trigger_trap(t)
	BattleEffects.fire(self, u, "push", {"t": t})


## Tiles a wide blade passes: next to the user as well as to the target.
static func _arc(from: Vector2i, at: Vector2i) -> Array:
	var out := []
	for x in range(-1, 2):
		for y in range(-1, 2):
			var p := from + Vector2i(x, y)
			if p != from and p != at and maxi(absi(p.x - at.x), absi(p.y - at.y)) == 1:
				out.append(p)
	return out


## The strike carries on to other enemies at a share of its strength (wide blade, lightning).
func _follow_up(u: Dictionary, skill: Dictionary, level: int, share: float, spots: Array, most: int) -> int:
	var next := skill.duplicate()
	for key in ["status", "knockback", "chain", "drain", "steal", "pierce", "strip", "avenge"]:
		next.erase(key)
	next["area"] = "single"
	next["follow_up"] = true
	next["scaling"] = skill.scaling.duplicate()
	for key in ["base", "per_level", "secondary_ratio"]:
		next.scaling[key] = float(next.scaling.get(key, 0.0)) * share
	var hit := 0
	for e in _enemies_of(u):
		if hit < most and spots.has(e.pos):
			_strike(u, next, level, e.pos)
			hit += 1
	return hit


## One strike against everyone in the skill's area.
func _strike(u: Dictionary, skill: Dictionary, level: int, at: Vector2i) -> void:
	var magic: bool = skill.get("damage_type", "physical") == "magic"
	var stats := _stats(u)
	var targets := _hits(u, skill, at)
	var steady := 0.05 * int(u.get("steady", 0))
	var landed := 0
	for t in targets:
		if not skill.has("scaling"):  # pure effects (taunt) always work
			if skill.has("status"):
				_add_status(u, skill, t, level)
			if skill.get("duel", false):
				_own_status(u, "dueling", _time + int(skill.status.rounds) * _beat(), {"only": t.uid})
			if skill.get("spread", false):
				_spread(t)
			continue
		if not t.alive:
			continue  # fell while covering a neighbour hit by the same strike
		var t_stats := _stats(t)
		if not magic and _rng.randf() > StatCalculator.hit_chance(stats.dex, t_stats.agi, _map.level(u.pos) - _map.level(t.pos)) + float(skill.get("hit_bonus", 0.0)) + _hit_aura(u) + (0.15 if _opportunity(u, t) else 0.0) + _aim(u, t, skill) - (SHADOW_MISS if _in_shadow(u.pos, t.team) else 0.0):
			_log.add(_round, "miss", {"uid": t.uid})
			if not skill.get("fx", false):
				_deed(t, "dodge")
				BattleEffects.fire(self, t, "dodge", {"t": u, "skill": skill})
				BattleEffects.fire(self, u, "miss", {"t": t, "skill": skill})
			continue
		var dmg := StatCalculator.raw_damage(skill.scaling, level, stats)
		var elem := StatCalculator.element_multiplier(skill.get("element", "physical"), t.element)
		dmg *= elem
		var crit := _rng.randf() < StatCalculator.crit_chance(stats.dex, u.crit_bonus + steady + float(skill.get("crit_bonus", 0.0)) + _sum(u, "crit") + _sum(t, "easy") + BattleEffects.mod(self, u, "crit", {"t": t, "skill": skill}, skill.get("mods", [])))
		if crit:
			dmg *= float(DB.bal("combat/crit_multiplier", 1.5))
			if u.has("char_id") and u.weapon_type != "":
				_log.count_crit(u.char_id, u.weapon_type)
		if not skill.get("pierce", false):
			dmg *= StatCalculator.defense_factor(t_stats.res if magic else t_stats.def * (0.7 if u.get("trait", "") == "axe_lore" else 1.0))
		if skill.has("payback"):
			dmg += int(u.get("absorbed", 0)) * float(skill.payback)
			u["absorbed"] = 0
		var weakened := _is_weakened(t)
		dmg *= _damage_factor(u, skill, t, elem)
		if magic:
			dmg *= _parry_spell(t, skill)
		var v := float(DB.bal("combat/damage_variance", 0.1))
		dmg *= _rng.randf_range(1.0 - v, 1.0 + v)
		var amount := maxi(1, roundi(dmg))
		if not magic:
			amount = _block(u, skill, t, amount)
		amount = _cover(t, amount)
		var hp_before: int = t.hp
		var dealt := mini(amount, t.hp)
		var wet: bool = t.statuses.has("wet")
		landed += 1
		var shell: float = float(t.statuses.get("shielded", {}).get("breaks", 0.0))
		_lose_hp(t, amount, {"crit": crit, "element_mult": elem})
		if shell > 0.0 and not t.statuses.has("shielded") and u.alive:
			_lose_hp(u, maxi(1, roundi(amount * shell)), {"crit": false, "element_mult": 1.0})
		if skill.has("drain") and u.hp < u.max_hp:
			_heal(u, roundi(dealt * float(skill.drain) * (1.0 + _passive(u, "self_heal"))))
			_deed(u, "self_heal")
		if skill.has("steal") and t.has("monster_id") and not t.get("robbed", false) and _rng.randf() < float(skill.steal) * (1.5 if _opportunity(u, t) else 1.0):
			t["robbed"] = true  # once per monster
			_log.stolen.append({"monster_id": t.monster_id, "level": t.level})
			_log.add(_round, "steal", {"uid": u.uid, "from": t.uid})
		if skill.get("strip", false):
			for id in t.statuses.keys():
				var s: Dictionary = t.statuses[id]
				if s.has("cover") or float(s.get("taken", 0.0)) < 0.0 or (s.get("stat", "") == "def" and float(s.get("pct", 0)) > 0.0):
					t.statuses.erase(id)
					_log.add(_round, "status_end", {"uid": t.uid, "status": id})
		if skill.has("status") and t.alive:
			_add_status(u, skill, t, level)
		_after_hit(u, skill, t, dealt, hp_before, elem, weakened)
		var ctx := {"t": t, "skill": skill, "amount": dealt, "crit": crit, "level": level, "lvl": _grown(level), "at": at, "elem": elem}
		if u.alive:
			BattleEffects.act_all(self, u, skill.get("on_hit", []), ctx)
		if not skill.get("fx", false):
			BattleEffects.fire(self, u, "hit", ctx)
			if crit:
				BattleEffects.fire(self, u, "crit", ctx)
			if not t.alive:
				BattleEffects.fire(self, u, "kill", ctx)
			u["last_uid"] = t.uid
		if t.alive:
			BattleEffects.fire(self, t, "hurt", ctx.merged({"t": u}, true))
		for o in _alive(t.team):
			if o.uid != t.uid:
				BattleEffects.fire(self, o, "ally_hurt", ctx)
		if skill.has("chain"):
			var near := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN].map(func(d): return t.pos + d)
			_follow_up(u, skill, level, float(skill.chain), near, 2 if wet else 1)
	if u.has("spends_boost"):
		u.erase("spends_boost")
		for id in u.statuses.keys():
			if u.statuses[id].get("boost", false):
				BattleEffects._drop(self, u, id)
	if skill.get("follow_up", false):
		return
	if not magic and landed > 0 and u.get("trait", "") == "wide_blade" and skill.id != "counter" and skill.get("area", "single") == "single" and int(skill.range[1]) <= 1:
		landed += _follow_up(u, skill, level, 0.5, _arc(u.pos, at), 1)
	if not magic and landed >= 2:
		_deed(u, "strike_two")
	if not magic and skill.id != "counter" and not skill.get("uncounter", false):
		for t in targets:
			_counter(t, u)


## Role models make the allies beside them hit better.
func _hit_aura(u: Dictionary) -> float:
	var best := 0.0
	for o in _alive(u.team):
		if _beside(o, u):
			best = maxf(best, _passive(o, "hit_aura"))
	return best


## A parried spell loses strength and charges the blade with its element.
func _parry_spell(t: Dictionary, skill: Dictionary) -> float:
	for id in t.statuses.keys():
		if t.statuses[id].has("parry_spell"):
			var left := 1.0 - minf(0.9, float(t.statuses[id].parry_spell))
			t.statuses.erase(id)
			_log.add(_round, "status_end", {"uid": t.uid, "status": id})
			if not NO_ELEMENT.has(skill.get("element", "")):
				t["blade"] = skill.element
			return left
	return 1.0


# --- Second group of follow-up classes ------------------------------------------------------

const POISONS := ["poison", "blood_poison", "numbed", "brew"]
## "bodyguard": share of the damage to allies beside him that goes to the guardian, who takes half of it.
const BODYGUARD := 0.25
## "giving_hands": share of every hit that heals the monk and the allies beside him.
const GIVING := 0.2
## Who stands in an enemy shadow misses more often.
const SHADOW_MISS := 0.2


## A status a unit gives itself, outside of skills.
func _own_status(u: Dictionary, id: String, until: float, data: Dictionary) -> void:
	u.statuses[id] = {"id": id, "source": u.uid, "until": until}.merged(data)
	_log.add(_round, "status", {"uid": u.uid, "status": id})


## "Openings" (trait of the fencer and the duelist): every thrust opens one in the target's guard, up to three.
## A finishing move ("spends") uses them all up and is stronger for each.
static func _openings(t: Dictionary) -> int:
	return int(t.statuses.get("opening", {}).get("stacks", 0))


func _set_openings(u: Dictionary, t: Dictionary, n: int) -> void:
	if n <= 0:
		if t.statuses.erase("opening"):
			_log.add(_round, "status_end", {"uid": t.uid, "status": "opening"})
		return
	t.statuses["opening"] = {"id": "opening", "source": u.uid, "hostile": true, "until": _time + 4.0 * _beat(), "stacks": n}
	_log.add(_round, "status", {"uid": t.uid, "status": "opening"})


## "high_jump": out of reach until the next beat. Passive "landing": dodges better for a while.
func _after_leap(u: Dictionary) -> void:
	_deed(u, "landing")
	if u.get("trait", "") == "high_jump":
		_own_status(u, "airborne", _next_beat, {"untargetable": true})
	if _passive(u, "landing") > 0.0:
		_own_status(u, "light_feet", _next_beat + _beat(), {"stat": "agi", "pct": _passive(u, "landing") * 100.0})


func _in_shadow(cell: Vector2i, team: String) -> bool:
	return _shadows.has(cell) and _shadows[cell].team == team


func _cast_shadow(u: Dictionary, cells: Array) -> void:
	for c in cells:
		_shadows[c] = {"team": u.team, "until": _time + 2.0 * _beat()}
	_log.add(_round, "shadow", {"tiles": cells})


## Everyone beside a poisoned unit who lacks one of its poisons.
func _spread_to(t: Dictionary) -> Array:
	var poisons: Array = t.statuses.keys().filter(func(id): return POISONS.has(id))
	return _alive(t.team).filter(func(o): return _beside(o, t) and poisons.any(func(id): return not o.statuses.has(id)))


func _spread(t: Dictionary) -> void:
	for o in _spread_to(t):
		for id in t.statuses:
			if POISONS.has(id) and not o.statuses.has(id) and not o.get("immune", []).has(id):
				o.statuses[id] = t.statuses[id].duplicate()
				_log.add(_round, "status", {"uid": o.uid, "status": id})


# --- Traits of the base classes --------------------------------------------------------------

## "overflow": the shield is never bigger than this share of the target's HP.
const SHIELD_MAX := 0.25


static func _stronger(skill: Dictionary, factor: float) -> Dictionary:
	if factor == 1.0 or not skill.has("scaling"):
		return skill
	var out := skill.duplicate()
	out["scaling"] = skill.scaling.duplicate()
	for key in ["base", "per_level", "secondary_ratio"]:
		out.scaling[key] = float(out.scaling.get(key, 0.0)) * factor
	return out


## "steady_hand": n beats without moving; shots reach n tiles further (critical hits: _strike).
func _steady(u: Dictionary, n: int) -> void:
	if n == 0:
		u["moved_at"] = _time
	if u.get("trait", "") != "steady_hand" or n == int(u.get("steady", 0)):
		return
	var more: int = n - int(u.get("steady", 0))
	u["steady"] = n
	for skill in [u.basic] + u.slots.map(func(s): return s.skill):
		if skill.get("anim", "") == "shoot":
			skill["range"] = [skill.range[0], int(skill.range[1]) + more]


## "keep_away": the first enemy of a beat who steps up to a spearman is stabbed at once.
func _approach(u: Dictionary) -> void:
	for o in _units:
		if o.alive and o.get("team", "") != u.get("team", "") and u.alive and o.get("trait", "") == "keep_away" and int(o.get("stabbed", 0)) != _round and BattleRules.distance(o.pos, u.pos) == 1 and _in_range(o.pos, u.pos, o.basic):
			o["stabbed"] = _round
			var skill: Dictionary = o.basic.duplicate()
			skill.id = "counter"
			skill.name = Loc.name_of("class_traits", "keep_away")
			_log_action(o, skill, u.pos, u.pos, false)
			_strike(o, skill, 1, u.pos)


func _opportunity(u: Dictionary, t: Dictionary) -> bool:
	return u.get("trait", "") == "opportunity" and _alive(u.team).any(func(o): return o.uid != u.uid and _beside(o, t))


## "herb_pouch": 1 herb = statuses last longer, 2 = also stronger, 3 = also a wider area.
func _with_herbs(u: Dictionary, skill: Dictionary) -> Dictionary:
	var n := int(u.get("herbs", 0))
	u["herbs"] = 0
	if n == 0:
		return skill
	var out := _stronger(skill, 1.25 if n >= 2 else 1.0).duplicate()
	if out.has("status"):
		out["status"] = out.status.merged({"rounds": int(out.status.rounds) + 1}, true)
	if n >= 3 and out.get("area", "single") == "single":
		out["area"] = "plus"
	return out


# --- Blocking with a shield ------------------------------------------------------------------

## A block takes this share off a physical hit; no unit blocks more often than BLOCK_MOST.
const BLOCKED := 0.6
const BLOCK_MOST := 0.6


## Chance to block: the shield itself ("block" of the item), "block" and, standing still for a beat, "firm_stance".
func _block_chance(t: Dictionary) -> float:
	if not t.get("shield", false) or _has_status(t, "no_block"):
		return 0.0
	var chance := float(t.get("block", 0.0)) + _passive(t, "block")
	if _time - float(t.get("moved_at", -INF)) >= _beat() - EPS:
		chance += _passive(t, "firm_stance")
	return minf(BLOCK_MOST, chance)


## Who blocks for t: t himself or a shield bearer beside him ("shield_wall"). A raised shield
## ("shield_up") stops every shot at its bearer and at the ally right behind him.
func _block(u: Dictionary, skill: Dictionary, t: Dictionary, amount: int) -> int:
	if skill.get("trap", false) or skill.get("unblockable", false):
		return amount
	var by: Dictionary = {}
	var best := 0.0
	var shot: bool = BattleRules.distance(u.pos, t.pos) > 1 and (skill.get("anim", "") == "shoot" or skill.get("projectile", "") != "")
	for o in _alive(t.team):
		var chance := 0.0
		if o.uid == t.uid or (o.get("trait", "") == "shield_wall" and _beside(o, t)):
			chance = _block_chance(o)
		if shot and _has_status(o, "shield_up") and not _has_status(o, "no_block") and (o.uid == t.uid or _is_behind(t.pos, o.pos, u.pos)):
			chance = 1.0
		if chance > best:
			best = chance
			by = o
	if best <= 0.0 or _rng.randf() >= best:
		return amount
	_log.add(_round, "block", {"uid": by.uid, "for": t.uid})
	_deed(by, "block")
	BattleEffects.fire(self, by, "block", {"t": u, "skill": skill, "amount": amount})
	if _passive(by, "spikes") > 0.0 and _beside(u, by) and u.alive:
		_lose_hp(u, maxi(1, roundi(amount * _passive(by, "spikes"))), {"crit": false, "element_mult": 1.0})
	return maxi(1, roundi(amount * (1.0 - BLOCKED)))


## True if "at" is the tile right behind the guard, seen from where the shot comes from.
static func _is_behind(at: Vector2i, guard: Vector2i, from: Vector2i) -> bool:
	var d := guard - from
	var step := Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	return at == guard + step


## Hit chance from traits, passives and statuses ("acc" of the attacker, blinded units miss).
func _aim(u: Dictionary, t: Dictionary, skill: Dictionary) -> float:
	var sum := BattleEffects.mod(self, u, "hit", {"t": t, "skill": skill}, skill.get("mods", [])) - BattleEffects.mod(self, t, "dodge", {"t": u, "skill": skill})
	return sum + _sum(u, "acc") + _sum(t, "easy")


## Sum of a value over all statuses of a unit.
static func _sum(u: Dictionary, key: String) -> float:
	var sum := 0.0
	for s in u.statuses.values():
		sum += float(s.get(key, 0.0))
	return sum

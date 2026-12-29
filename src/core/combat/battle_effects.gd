class_name BattleEffects
extends RefCounted
## Data-driven effects for class traits, passives and skills, used by CombatSimulator (`s`).
## - "rules": [{ "on": event, "if": {conditions}, "do": [actions] }] on classes and passive skills.
##   Events: start, beat, hit, crit, kill, hurt, dodge, miss, block, skill, fall (anyone falls), ally_fall,
##   death (own), push, spawn.
## - "mods": [{ "if", "add", "per", "cap", "as": dmg / def / hit / crit / heal, "aura": beside / team }].
## - Skill fields: "also" (actions after use), "on_hit" (actions per hit), "zone", "summon", "pull", "delay", "mods".
## - Zones lie on tiles ("kind", "x" damage, "heal", "status" for enemies, "buff" for allies, "spread", "once").
## - Minions (data/minions) fight for their summoner; a side without its own people has lost.
## What each condition and action means: data/README.md.

const DIRS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]


static func fire(s: CombatSimulator, u: Dictionary, on: String, ctx: Dictionary = {}) -> void:
	if s.fx_depth >= 3:
		return
	var rules: Array = u.get("rules", [])
	for st in u.statuses.values():
		if st.has("rules"):
			rules = rules + st.rules
	if rules.is_empty():
		return
	s.fx_depth += 1
	for r in rules:
		if r.on == on and (u.alive or on == "death") and _holds(s, u, r.get("if", {}), ctx, r):
			act_all(s, u, r["do"], ctx.merged({"lvl": r.get("lvl", 1.0)}, true))
	s.fx_depth -= 1


static func act_all(s: CombatSimulator, u: Dictionary, actions: Array, ctx: Dictionary) -> void:
	for a in actions:
		if a.has("if") and not _holds(s, u, a["if"], ctx, a):
			continue
		_act(s, u, a, ctx)


## Sum of all modifiers of a kind that apply to u right now.
static func mod(s: CombatSimulator, u: Dictionary, kind: String, ctx: Dictionary, skill_mods: Array = []) -> float:
	var sum := 0.0
	for m in u.get("mods", []) + skill_mods:
		if m.get("as", "dmg") == kind and _holds(s, u, m.get("if", {}), ctx, m):
			sum += _size(s, u, m, ctx)
	for o in s._units:
		if o.alive and o.team == u.team and o.uid != u.uid:
			for m in o.get("mods", []):
				if m.has("aura") and m.get("as", "dmg") == kind and (m.aura == "team" or CombatSimulator._beside(o, u)) and _holds(s, o, m.get("if", {}), ctx, m):
					sum += _size(s, o, m, ctx)
	return sum


static func _size(s: CombatSimulator, u: Dictionary, m: Dictionary, ctx: Dictionary) -> float:
	var n := 1.0
	var t: Dictionary = ctx.get("t", {})
	var per: String = m.get("per", "")
	if per.begins_with("charge:"):
		n = float(u.get("charges", {}).get(per.substr(7), 0))
	elif per.begins_with("stack:"):
		n = float(t.get("stacks", {}).get(per.substr(6), 0))
	else:
		match per:
			"hostile":
				n = hostile(t).size() if not t.is_empty() else 0
			"t_near":
				n = near(s, t, u.team == t.team).size() if not t.is_empty() else 0
			"near":
				n = near(s, u, false).size()
			"minions":
				n = minions(s, u).size()
			"missing":
				n = 1.0 - float(u.hp) / u.max_hp
			"t_missing":
				n = 1.0 - float(t.hp) / t.max_hp if not t.is_empty() else 0.0
			"dist":
				n = BattleRules.distance(u.pos, t.pos) if not t.is_empty() else 0
			"walked":
				n = float(u.get("walked", 0))
	return float(m.add) * (minf(n, float(m.cap)) if m.has("cap") else n)


static func tagged(skill: Dictionary, tag: String) -> bool:
	match tag:
		"basic":
			return skill.get("id", "") == CombatantFactory.BASIC_ID
		"skill":
			return not skill.get("id", "") in [CombatantFactory.BASIC_ID, "counter"]
		"spell":
			return skill.get("damage_type", "physical") == "magic" and tagged(skill, "skill")
		"weapon":
			return skill.get("damage_type", "physical") == "physical"
		"shot":
			return skill.get("anim", "") == "shoot" or skill.get("projectile", "") != ""
		"thrust":
			return skill.get("anim", "") == "thrust"
		"support":
			return skill.get("targets", "enemies") != "enemies"
		"attack":
			return skill.get("targets", "enemies") == "enemies" and skill.has("scaling")
	return skill.get("tags", []).has(tag)


static func hostile(t: Dictionary) -> Array:
	return t.statuses.values().filter(func(x): return x.get("hostile", false))


static func near(s: CombatSimulator, u: Dictionary, allies: bool) -> Array:
	return s._units.filter(func(o): return o.alive and (o.team == u.team) == allies and CombatSimulator._beside(o, u))


static func minions(s: CombatSimulator, u: Dictionary, kind: String = "") -> Array:
	return s._units.filter(func(o): return o.alive and o.get("owner", -1) == u.uid and (kind == "" or o.kind == kind))


static func in_zone(s: CombatSimulator, u: Dictionary, kind: String, team: String) -> bool:
	return s.zones.any(func(z): return z.kind == kind and z.team == team and z.cells.has(u.pos))


static func _within(n: float, span: Array) -> bool:
	return n >= float(span[0]) and n <= float(span[1])


static func _any_status(u: Dictionary, ids: Variant) -> bool:
	return (ids if ids is Array else [ids]).any(func(id): return u.statuses.has(id))


## All conditions must hold. Counting ones ("every", "once", "per_beat", "chance") come last.
static func _holds(s: CombatSimulator, u: Dictionary, c: Dictionary, ctx: Dictionary, r: Dictionary) -> bool:
	if c.is_empty():
		return true
	var t: Dictionary = ctx.get("t", {})
	var skill: Dictionary = ctx.get("skill", {})
	for key in c:
		var v: Variant = c[key]
		var ok := true
		match key:
			"el":
				ok = (v if v is Array else [v]).has(skill.get("element", ""))
			"kind":
				ok = tagged(skill, v)
			"not_kind":
				ok = not tagged(skill, v)
			"id":
				ok = (v if v is Array else [v]).has(skill.get("id", ""))
			"has":
				ok = not t.is_empty() and _any_status(t, v)
			"has_not":
				ok = not t.is_empty() and not _any_status(t, v)
			"self_has":
				ok = _any_status(u, v)
			"self_not":
				ok = not _any_status(u, v)
			"hostile":
				ok = not t.is_empty() and hostile(t).size() >= int(v)
			"hp":
				ok = _within(float(u.hp) / u.max_hp, v)
			"t_hp":
				ok = not t.is_empty() and _within(float(t.hp) / t.max_hp, v)
			"ally_hp":
				ok = s._alive(u.team).any(func(o): return _within(float(o.hp) / o.max_hp, v))
			"near":
				ok = _within(near(s, u, false).size(), v)
			"allies_near":
				ok = _within(near(s, u, true).size(), v)
			"t_near":
				ok = not t.is_empty() and _within(near(s, t, true).size(), v)
			"t_ally":
				ok = not t.is_empty() and near(s, t, false).any(func(o): return o.uid != u.uid)
			"dist":
				ok = not t.is_empty() and _within(BattleRules.distance(u.pos, t.pos), v)
			"still":
				ok = (s._time - float(u.get("moved_at", -INF)) >= CombatSimulator._beat() - CombatSimulator.EPS) == v
			"contact":
				ok = not t.is_empty() and BattleRules.distance(u.pos, t.pos) <= 1 and tagged(skill, "weapon") == v
			"fallen":
				ok = s._units.any(func(o): return not o.alive and not o.get("minion", false)) == v
			"beats":
				ok = _within(s._round, v)
			"odd":
				ok = (s._round % 2 == 1) == v
			"fresh":
				ok = not t.is_empty() and (int(t.get("acted", 0)) != s._round) == v
			"charge":
				ok = float(u.get("charges", {}).get(v[0], 0)) >= float(v[1])
			"charge_below":
				ok = float(u.get("charges", {}).get(v[0], 0)) < float(v[1])
			"minions":
				ok = _within(minions(s, u).size(), v)
			"minion_near":
				ok = minions(s, u, "" if v is bool else v).any(func(o): return CombatSimulator._beside(o, u))
			"minion_near_t":
				ok = not t.is_empty() and minions(s, u, v).any(func(o): return BattleRules.distance(o.pos, t.pos) <= 2)
			"in_zone":
				ok = in_zone(s, u, v, u.team)
			"t_zone":
				ok = not t.is_empty() and in_zone(s, t, v, u.team)
			"crit":
				ok = ctx.get("crit", false) == v
			"weak":
				ok = float(ctx.get("elem", 1.0)) > 1.0
			"foe":
				ok = not t.is_empty() and (t.team != u.team) == v
			"same":
				ok = (int(u.get("last_uid", -1)) == int(t.get("uid", -2))) == v
			"new_skill":
				ok = (u.get("prev_skill", "") != skill.get("id", "")) == v
			"flying":
				ok = t.get("flying", false) == v
			"minion":
				ok = t.get("minion", false) == v
			"own":
				ok = (int(t.get("owner", -1)) == u.uid) == v
			"alone":
				ok = (s._alive(u.team).filter(func(o): return not o.get("minion", false)).size() <= 1) == v
			"wide":
				ok = s._hits(u, skill, ctx.get("at", u.pos)).size() >= int(v)
		if not ok:
			return false
	if c.has("chance") and s._rng.randf() >= float(c.chance):
		return false
	if c.has("once"):
		if r.get("used", false):
			return false
		r["used"] = true
	if c.has("per_beat"):
		if int(r.get("beat", 0)) == s._round:
			return false
		r["beat"] = s._round
	if c.has("every"):
		r["n"] = int(r.get("n", 0)) + 1
		if int(r.n) % int(c.every) != 0:
			return false
	return true


## "needs" of a skill: only worth using while its conditions hold.
static func ready(s: CombatSimulator, u: Dictionary, skill: Dictionary, t: Dictionary) -> bool:
	return _holds(s, u, skill.needs, {"t": t, "skill": skill}, {})


static func _who(s: CombatSimulator, u: Dictionary, to: String, ctx: Dictionary) -> Array:
	var t: Dictionary = ctx.get("t", {})
	var mates: Array = s._alive(u.team)
	var foes: Array = s._enemies_of(u)
	match to:
		"self":
			return [u] if u.alive else []
		"t":
			return [t] if not t.is_empty() and t.alive else []
		"allies":
			return mates
		"others":
			return mates.filter(func(o): return o.uid != u.uid)
		"beside":
			return near(s, u, true)
		"self_beside":
			return near(s, u, true) + [u]
		"weakest":
			return _best(mates, func(o): return -float(o.hp) / o.max_hp)
		"weakest_other":
			return _best(mates.filter(func(o): return o.uid != u.uid), func(o): return -float(o.hp) / o.max_hp)
		"minions":
			return minions(s, u)
		"owner":
			return s._units.filter(func(o): return o.uid == int(u.get("owner", -1)) and o.alive)
		"near":
			return near(s, u, false)
		"near_t":
			return near(s, t, true).filter(func(o): return o.team != u.team) if not t.is_empty() else []
		"one_near_t":
			return near(s, t, true).filter(func(o): return o.team != u.team).slice(0, 1) if not t.is_empty() else []
		"minion_near":
			var mine := minions(s, u)
			return foes.filter(func(o): return mine.any(func(x): return CombatSimulator._beside(o, x)))
		"enemies":
			return foes
		"strongest":
			return _best(foes, func(o): return float(o.hp))
		"nearest":
			return _best(foes, func(o): return -float(BattleRules.distance(u.pos, o.pos)))
		"random_enemy":
			return [foes[s._rng.randi() % foes.size()]] if not foes.is_empty() else []
		"random_ally":
			return [mates[s._rng.randi() % mates.size()]] if not mates.is_empty() else []
		"marked":
			return foes.filter(func(o): return o.statuses.values().any(func(x): return x.get("source", -1) == u.uid and x.get("hunted", false)))
	if to.begins_with("with:"):
		return foes.filter(func(o): return o.statuses.has(to.substr(5)))
	return []


static func _best(list: Array, score: Callable) -> Array:
	var best: Array = []
	for o in list:
		if best.is_empty() or score.call(o) > score.call(best[0]):
			best = [o]
	return best


static func _stat(s: CombatSimulator, u: Dictionary, a: Dictionary) -> float:
	return float(s._stats(u)[a.get("stat", u.basic.scaling.stat)])


static func _act(s: CombatSimulator, u: Dictionary, a: Dictionary, ctx: Dictionary) -> void:
	var t: Dictionary = ctx.get("t", {})
	var goal := _who(s, u, a.get("to", "self" if a["do"] in ["charge", "turn", "summon", "blade"] else "t"), ctx)
	if a.get("pick", "") == "random" and goal.size() > 1:
		goal = [goal[s._rng.randi() % goal.size()]]
	var lvl := float(ctx.get("lvl", 1.0))  # better skills and passives do more
	match a["do"]:
		"status":
			var st: Dictionary = {"scaling": {"stat": a.get("stat", u.basic.scaling.stat)}, "status": a.status}
			for o in goal:
				s._add_status(u, st, o)
		"unstatus":
			for o in goal:
				for id in a.get("ids", [a.get("id", "")]):
					_drop(s, o, id)
		"heal":
			for o in goal:
				var n := 0.0
				if a.has("share"):
					n = float(a.share) * o.max_hp * lvl
				elif a.has("part"):
					n = float(a.part) * float(ctx.get("amount", 0))
				else:
					n = float(a.x) * _stat(s, u, a) * lvl
				if o.hp < o.max_hp and n > 0.0:
					s._heal(o, ceili(n * (1.0 + mod(s, u, "heal", ctx))))
		"shield":
			for o in goal:
				var n: float = lvl * (float(a.share) * o.max_hp if a.has("share") else float(a.x) * _stat(s, u, a))
				var old := int(o.statuses.get("shielded", {}).get("shield", 0))
				s._own_status(o, "shielded", s._time + float(a.get("rounds", 3)) * CombatSimulator._beat(), {"shield": maxi(old, ceili(n)), "breaks": a.get("breaks", 0.0), "maker": u.uid})
		"hit":
			for o in goal:
				strike(s, u, a if lvl == 1.0 else a.merged({"x": float(a.x) * lvl}, true), o.pos)
		"reflect":
			for o in goal:
				if float(ctx.get("amount", 0)) > 0.0:
					s._lose_hp(o, maxi(1, roundi(float(a.part) * lvl * float(ctx.amount))), {"crit": false, "element_mult": 1.0})
		"together":
			for o in minions(s, u):
				if not t.is_empty() and t.alive and t.team != o.team and o.alive and float(o.basic.scaling.base) > 0.0:
					s._log_action(o, o.basic, t.pos, t.pos, false)
					s._strike(o, o.basic, 1, t.pos)
		"betray":
			for o in goal:
				var mate := _best(near(s, o, true), func(x): return -float(x.hp))
				if not mate.is_empty():
					_show(s, u, a.get("name", ""), mate[0].pos, "slash_spark")
					s._lose_hp(mate[0], maxi(1, roundi(_stat(s, o, {}) * float(o.basic.scaling.base))), {"crit": false, "element_mult": 1.0})
		"tame":
			for o in goal:
				if o.has("monster_id") and not o.has("boss") and s._rng.randf() < (1.0 - float(o.hp) / o.max_hp) * 0.6:
					o.alive = false
					s._log.add(s._round, "defeat", {"uid": o.uid})
					s._log.defeated.append({"monster_id": o.monster_id, "level": o.level})
					s._deed(u, "tamed")
					summon(s, u, a.merged({"max": 3}), ctx)
					fell(s, o)
		"charge":
			var ch: Dictionary = u.get_or_add("charges", {})
			ch[a.name] = clampi(int(ch.get(a.name, 0)) + int(a.get("add", 1)), 0, int(a.get("max", 99)))
			if a.has("full") and int(ch[a.name]) >= int(a.max):
				ch[a.name] = 0
				act_all(s, u, a.full, ctx)
		"spend":
			u.get_or_add("charges", {})[a.name] = 0
		"stack":
			for o in goal:
				var st: Dictionary = o.get_or_add("stacks", {})
				st[a.name] = int(st.get(a.name, 0)) + int(a.get("add", 1))
				if a.has("full") and int(st[a.name]) >= int(a.max):
					st[a.name] = 0
					act_all(s, u, a.full, ctx.merged({"t": o}, true))
		"cooldown":
			for o in goal:
				var keys: Array = o.cooldowns.keys().filter(func(k): return float(o.cooldowns[k]) > s._time)
				if a.get("one", false) and not keys.is_empty():
					keys.sort_custom(func(x, y): return o.cooldowns[x] > o.cooldowns[y])
					keys = [keys[0]]
				if a.has("id"):
					keys = [a.id] if o.cooldowns.has(a.id) else []
				if a.get("last", false):
					keys = [ctx.skill.id] if ctx.has("skill") and o.cooldowns.has(ctx.skill.id) else []
				for k in keys:
					o.cooldowns[k] += float(a.beats) * CombatSimulator._beat()
		"push":
			for o in goal:
				for i in int(a.get("n", 1)):
					push(s, u, o, a)
		"pull":
			for o in goal:
				for i in int(a.get("n", 1)):
					_pull(s, o, u.pos if a.get("at", "self") == "self" or t.is_empty() else t.pos)
		"turn":
			for o in goal:
				if o.uid == u.uid:
					u["again"] = true
				else:
					o.next_at = minf(o.next_at, s._time + 1.0)
		"delay_turn":
			for o in goal:
				o.next_at += float(a.beats) * CombatSimulator._beat()
		"echo":
			var skill: Dictionary = ctx.get("skill", {})
			if skill.has("scaling") and not t.is_empty() and tagged(skill, "attack"):
				var again: Dictionary = CombatSimulator._stronger(skill, float(a.x)).duplicate()
				again["fx"] = true
				again["follow_up"] = true
				for key in ["also", "zone", "summon", "leap", "delay", "steal"]:
					again.erase(key)
				var level := int(ctx.get("level", 1))
				s.later.append([s._round + int(a.get("beats", 1)), func():
					if t.alive and u.alive:
						_show(s, u, a.get("name", ""), t.pos, again.get("impact", ""))
						s._strike(u, again, level, t.pos)])
		"zone":
			var spots: Array = [u.pos] if a.get("at", "t") == "self" else goal.map(func(o): return o.pos)
			for p in spots:
				zone(s, u, a.zone, BattleRules.area_tiles(a.get("area", "single"), p))
		"summon":
			summon(s, u, a, ctx)
		"steal_buff", "dispel":
			for o in goal:
				for id in o.statuses.keys():
					var st: Dictionary = o.statuses[id]
					if not st.get("hostile", false) and st.has("id") and not st.get("fixed", false):
						_drop(s, o, id)
						if a["do"] == "steal_buff":
							s._own_status(u, id, s._time + float(a.get("rounds", 3)) * CombatSimulator._beat(), st)
							fire(s, u, "stole", ctx)
						break
		"cleanse":
			for o in goal:
				for st in hostile(o).filter(func(x): return not a.has("ids") or a.ids.has(x.id)).slice(0, int(a.get("n", 1))):
					_drop(s, o, st.id)
		"extend":
			for o in goal:
				for st in hostile(o):
					if not ctx.has("skill") or st.id != ctx.skill.get("status", {}).get("id", ""):
						st.until += float(a.get("beats", 1)) * CombatSimulator._beat()
		"rise":
			s.risers.append({"uid": u.uid, "team": u.team, "at": s._round + int(a.get("beats", 2)), "share": float(a.share), "do": a.get("then", [])})
		"copy":
			var from: Dictionary = t if not t.is_empty() else {}
			var last: Dictionary = from.get("last_skill", {})
			if last.has("scaling") and tagged(last, "attack") and t.team != u.team:
				var mine: Dictionary = CombatSimulator._stronger(last, float(a.x)).duplicate()
				mine.merge({"fx": true, "follow_up": true, "area": "single"}, true)
				_show(s, u, mine.name, t.pos, mine.get("impact", ""))
				s._strike(u, mine, 1, t.pos)
		"swap":
			for o in goal:
				var here: Vector2i = u.pos
				s._log.add(s._round, "push", {"uid": u.uid, "from": here, "to": o.pos})
				s._log.add(s._round, "push", {"uid": o.uid, "from": o.pos, "to": here})
				u.pos = o.pos
				o.pos = here
				break
		"opening":
			for o in goal:
				s._set_openings(u, o, clampi(s._openings(o) + int(a.get("n", 1)), 0, 3))
		"blade":
			u["blade"] = ctx.skill.element if a.get("el", "") == "same" and ctx.has("skill") else a.get("el", "")
		"drain":
			for o in goal:
				s._lose_hp(o, maxi(1, roundi(float(a.share) * o.max_hp)), {"crit": false, "element_mult": 1.0, "status": a.get("status", "")})
		"spread_status":
			var ill: Dictionary = u if a.get("of", "") == "self" else t
			if not ill.is_empty():
				for o in goal:
					for st in ill.statuses.values():
						if st.get("hostile", false) and not o.statuses.has(st.id) and o.uid != ill.uid:
							o.statuses[st.id] = st.duplicate()
							s._log.add(s._round, "status", {"uid": o.uid, "status": st.id})
		"share_damage":
			for o in goal:
				if o.uid != int(t.get("uid", -1)) and float(ctx.get("amount", 0)) > 0.0:
					s._lose_hp(o, maxi(1, roundi(float(a.part) * float(ctx.amount))), {"crit": false, "element_mult": 1.0})
		"pick":
			var list: Array = a["from"]
			act_all(s, u, [list[s._rng.randi() % list.size()]] if not a.get("turns", false) else [list[(s._round - 1) % list.size()]], ctx)
		"grow":
			for o in goal:
				for k in ["str", "int", "dex", "vit"]:
					if o.stats.has(k):
						o.stats[k] = float(o.stats[k]) * (1.0 + float(a.pct) / 100.0)
				if a.get("hp", false):
					o.max_hp = roundi(o.max_hp * (1.0 + float(a.pct) / 100.0))
		"dismiss":
			for o in minions(s, u, a.get("kind", "")).slice(0, 1 if a.get("one", false) else 99):
				vanish(s, o)
		"deed":
			s._deed(u, a.id)


## An extra strike of a rule: no counters, no further "hit" rules.
static func strike(s: CombatSimulator, u: Dictionary, a: Dictionary, at: Vector2i) -> void:
	var stat: String = a.get("stat", u.basic.scaling.stat)
	var skill := {"id": "counter", "fx": true, "follow_up": true, "name": effect_name(u, a.get("name", "")),
		"damage_type": a.get("dt", "magic" if stat == "int" else "physical"), "element": a.get("el", "physical"),
		"scaling": {"stat": stat, "base": float(a.x), "per_level": 0.0}, "range": [0, 99], "area": a.get("area", "single"),
		"impact": a.get("impact", "hit_spark"), "tags": ["effect"]}
	for key in ["status", "pierce", "chain", "hit_bonus", "drain"]:
		if a.has(key):
			skill[key] = a[key]
	if not skill.has("hit_bonus"):
		skill["hit_bonus"] = 1.0
	if skill.element == "own":
		skill.element = u.get("last_element", "arcane")
	_show(s, u, a.get("name", ""), at, skill.impact)
	s._strike(u, skill, 1, at)


static func effect_name(u: Dictionary, id: String) -> String:
	if id != "":
		return Loc.name_of("effects_text", id)
	return Loc.name_of("class_traits", u.get("trait", "")) if u.get("trait", "") != "" else ""


static func _show(s: CombatSimulator, u: Dictionary, id: String, at: Vector2i, impact: String) -> void:
	s._log.add(s._round, "effect", {"uid": u.uid, "pos": at, "skill_name": effect_name(u, id), "impact": impact})


static func _drop(s: CombatSimulator, o: Dictionary, id: String) -> void:
	if o.statuses.has(id):
		o.statuses.erase(id)
		s._log.add(s._round, "status_end", {"uid": o.uid, "status": id})


## Pushes o away from u. "crash": damage if something is in the way.
static func push(s: CombatSimulator, u: Dictionary, o: Dictionary, a: Dictionary = {}) -> void:
	var before: Vector2i = o.pos
	s._push(u, o)
	if o.pos == before and a.has("crash") and o.alive:
		strike(s, u, {"x": a.crash, "impact": "dust_ring"}, o.pos)
		var d: Vector2i = (o.pos - u.pos).sign()
		for other in s._enemies_of(u):
			if other.pos == o.pos + d:
				strike(s, u, {"x": a.crash, "impact": "dust_ring"}, other.pos)


static func _pull(s: CombatSimulator, o: Dictionary, to: Vector2i) -> void:
	var d: Vector2i = to - o.pos
	if absi(d.x) + absi(d.y) <= 1 or not o.alive or int(s._stats(o).get("move", 1)) == 0 and o.get("static", false):
		return
	var steps := [Vector2i(signi(d.x), 0), Vector2i(0, signi(d.y))]
	if absi(d.y) > absi(d.x):
		steps.reverse()
	for step in steps:
		var n: Vector2i = o.pos + step
		if step != Vector2i.ZERO and s._map.inside(n) and not s._map.blocked(n) and not s._occupied(n):
			s._log.add(s._round, "push", {"uid": o.uid, "from": o.pos, "to": n})
			o.pos = n
			s._steady(o, 0)
			s._trigger_trap(o)
			return


# --- Zones ----------------------------------------------------------------------------------

static func zone(s: CombatSimulator, u: Dictionary, z: Dictionary, cells: Array) -> void:
	var free := cells.filter(func(c): return s._map.inside(c) and not s._map.blocked(c))
	if free.is_empty():
		return
	for old in s.zones:
		if old.kind == z.kind and old.owner == u.uid and not z.get("stacks", false):
			free = free.filter(func(c): return not old.cells.has(c) or old.until <= s._round)
			if old.cells.any(func(c): return cells.has(c)):
				old.until = maxi(old.until, s._round + int(z.rounds))
	if free.is_empty():
		return
	var made := z.duplicate(true)
	made.merge({"cells": free, "owner": u.uid, "team": u.team, "until": s._round + int(z.rounds)}, true)
	s.zones.append(made)
	s._log.add(s._round, "zone", {"tiles": free.duplicate(), "kind": z.kind})


static func on_beat(s: CombatSimulator) -> void:
	var due: Array = s.later.filter(func(x): return int(x[0]) <= s._round)
	s.later = s.later.filter(func(x): return int(x[0]) > s._round)
	for x in due:
		if s._winner() == "":
			x[1].call()
	for r in s.risers.duplicate():
		if int(r.at) <= s._round and s._winner() == "":
			s.risers.erase(r)
			_rise(s, s._units[r.uid], r)
	for u in s._units.duplicate():
		if u.alive and u.get("minion", false) and u.has("until") and int(u.until) <= s._round:
			vanish(s, u)
	for z in s.zones.duplicate():
		if s._winner() != "":
			return
		if int(z.until) <= s._round:
			s.zones.erase(z)
			var others: Array = z.cells.filter(func(c): return not s.zones.any(func(o): return o.kind == z.kind and o.cells.has(c)))
			if not others.is_empty():
				s._log.add(s._round, "zone_end", {"tiles": others, "kind": z.kind})
			continue
		if not z.get("once", false):
			for o in s._units.duplicate():
				if o.alive and z.cells.has(o.pos):
					touch(s, z, o)
		if z.get("spread", false) and s._alive().any(func(o): return o.team != z.team and z.cells.has(o.pos)):
			var more := []
			for c in z.cells:
				for d in DIRS:
					if s._map.inside(c + d) and not s._map.blocked(c + d) and not z.cells.has(c + d) and not more.has(c + d):
						more.append(c + d)
			if z.cells.size() < 25 and not more.is_empty():
				z.cells.append_array(more)
				s._log.add(s._round, "zone", {"tiles": more, "kind": z.kind})
	for u in s._units.duplicate():
		if u.alive and s._winner() == "":
			fire(s, u, "beat")


## What a zone does to someone in it: harm to enemies of its maker, help to friends.
static func touch(s: CombatSimulator, z: Dictionary, o: Dictionary) -> void:
	var owner: Dictionary = s._units[z.owner]
	if o.team == z.team:
		if z.has("heal") and o.hp < o.max_hp:
			s._heal(o, ceili(float(z.heal) * o.max_hp))
		if z.has("buff"):
			s._add_status(owner, {"scaling": owner.basic.scaling, "status": z.buff}, o)
		return
	if z.get("ground", false) and o.get("flying", false):
		return
	if z.has("x"):
		var st := float(s._stats(owner)[z.get("stat", owner.basic.scaling.stat)])
		var elem := StatCalculator.element_multiplier(z.get("el", "neutral"), o.element)
		s._lose_hp(o, maxi(1, roundi(st * float(z.x) * elem * StatCalculator.defense_factor(s._stats(o).res))), {"crit": false, "element_mult": elem, "status": z.kind})
	if z.has("status") and o.alive:
		s._add_status(owner, {"scaling": {"stat": z.get("stat", owner.basic.scaling.stat)}, "status": z.status}, o)


## Runes and the like: go off under the first enemy who steps on them.
static func step_on(s: CombatSimulator, u: Dictionary) -> void:
	for z in s.zones.duplicate():
		if z.get("once", false) and z.team != u.get("team", "") and z.cells.has(u.pos) and u.alive:
			var linked: int = s.zones.filter(func(o): return o.get("once", false) and o.owner == z.owner and o != z and o.cells.any(func(c): return BattleRules.distance(c, u.pos) <= 1)).size()
			z.cells.erase(u.pos)
			s._log.add(s._round, "zone_end", {"tiles": [u.pos], "kind": z.kind})
			if z.cells.is_empty():
				s.zones.erase(z)
			var stronger: Dictionary = z.duplicate()
			if z.has("x"):
				stronger["x"] = float(z.x) * (1.0 + 0.2 * linked)
			touch(s, stronger, u)


# --- Minions --------------------------------------------------------------------------------

## a: { "minion": id, "n", "max", "rounds", "power", "hp", "near": "t" }.
static func summon(s: CombatSimulator, u: Dictionary, a: Dictionary, ctx: Dictionary = {}) -> void:
	var id: String = a.minion
	if a.has("any"):
		id = a.any[s._rng.randi() % a.any.size()]
	var def: Dictionary = DB.get_entry("minions", id)
	for i in int(a.get("n", 1)):
		var have := minions(s, u, id)
		if have.size() >= int(a.get("max", a.get("n", 1))):
			if not a.get("renew", false):
				return
			vanish(s, have[0])
		var from: Vector2i = ctx.t.pos if a.get("near", "") == "t" and ctx.has("t") else u.pos
		var cell := free_cell(s, from, u.team)
		if cell == CombatSimulator.NO_CELL:
			return
		s._add_unit(make(s, u, def, a), u.team, cell)
		var m: Dictionary = s._units[-1]
		m.owner = u.uid
		m.next_at = s._time + s._wait_after(m, "light")
		if int(a.get("rounds", def.get("rounds", 0))) > 0:
			m["until"] = s._round + int(a.get("rounds", def.get("rounds", 0)))
		s._log.add(s._round, "spawn", {"unit": CombatSimulator.describe(m)})
		s._deed(u, "summon")
		fire(s, u, "spawn", {"t": m})


static func make(s: CombatSimulator, u: Dictionary, def: Dictionary, a: Dictionary) -> Dictionary:
	var st: Dictionary = s._stats(u)
	var power := float(a.get("power", def.get("power", 0.6)))
	var main := maxf(float(st.str), maxf(float(st.int), float(st.dex)))
	var stats: Dictionary = u.stats.duplicate()
	for k in ["str", "int", "dex"]:
		stats[k] = main * power
	stats["agi"] = float(st.agi) * float(def.get("speed", 1.0))
	stats["def"] = float(st.def) * float(def.get("def", 0.8))
	stats["res"] = float(st.res) * float(def.get("def", 0.8))
	stats["move"] = 0 if def.get("static", false) else int(def.get("move", 4))
	var hp := maxi(1, roundi(u.max_hp * float(a.get("hp", def.get("hp", 0.4)))))
	stats["hp"] = hp
	var minion_name := Loc.name_of("minions", def.id)
	var attack: Dictionary = def.get("attack", {}).duplicate()
	var basic := {"id": CombatantFactory.BASIC_ID, "name": Loc.t("attack.minion"), "kind": "active", "damage_type": attack.get("dt", "physical"),
		"element": attack.get("el", "physical"), "scaling": {"stat": "int" if attack.get("dt", "") == "magic" else "str", "base": float(attack.get("x", 0.0)), "per_level": 0.0},
		"range": attack.get("range", [1, 1]), "area": attack.get("area", "single"), "cooldown": 0, "anim": attack.get("anim", ""),
		"projectile": attack.get("projectile", ""), "impact": attack.get("impact", "hit_spark")}
	for key in ["status", "chain", "drain", "pierce", "knockback"]:
		if attack.has(key):
			basic[key] = attack[key]
	if not attack.has("x"):
		basic["range"] = [0, 0]
	var pic: Dictionary = def.get("sprite", {})
	if def.get("mirror", false):
		pic = u.get("msprite", {})
	if def.has("monster"):
		pic = DB.get_entry("monsters", def.monster).get("sprite", {}).duplicate()
		pic["scale"] = float(pic.get("scale", 0.75)) * float(def.get("size", 1.0))
	return {"name": minion_name, "label": minion_name.substr(0, 1), "color": def.get("color", "#8080c0"), "minion": true, "kind": def.id,
		"owner": u.uid, "sprite": u.get("sprite", []) if def.get("mirror", false) else [], "msprite": pic, "tint": def.get("tint", ""), "element": def.get("element", "neutral"), "stats": stats, "hp": hp, "max_hp": hp,
		"weapon_type": "", "crit_bonus": 0.0, "basic": basic, "slots": [], "flying": def.get("flying", false), "static": def.get("static", false),
		"idle": not attack.has("x"), "rules": def.get("rules", []).duplicate(true), "mods": def.get("mods", []).duplicate(true)}


static func free_cell(s: CombatSimulator, from: Vector2i, team: String) -> Vector2i:
	var ahead := 1 if team == "a" else -1
	for r in range(1, 4):
		var cells := BattleRules.area_tiles("diamond_3", from).filter(func(c): return BattleRules.distance(c, from) == r)
		cells.sort_custom(func(x, y): return x.x * ahead > y.x * ahead)
		for c in cells:
			if s._map.inside(c) and not s._map.blocked(c) and not s._occupied(c):
				return c
	return CombatSimulator.NO_CELL


static func vanish(s: CombatSimulator, m: Dictionary) -> void:
	if m.alive:
		m.alive = false
		s._log.add(s._round, "vanish", {"uid": m.uid})


# --- Falling and rising ---------------------------------------------------------------------

## Someone would fall: "saves" of himself or an ally ("save": { "share", "of": self / ally / team }).
static func saved(s: CombatSimulator, t: Dictionary) -> bool:
	if t.get("minion", false):
		return false
	for o in s._units:
		if o.team != t.team or not (o.alive or o.uid == t.uid):
			continue
		for r in o.get("rules", []):
			if r.on == "save" and not r.get("used", false) and (r.get("of", "self") == "team" or (r.get("of", "self") == "self") == (o.uid == t.uid)):
				r["used"] = true
				t.hp = maxi(1, roundi(t.max_hp * float(r.get("share", 0.0))))
				_show(s, o, r.get("name", ""), t.pos, "light_burst")
				s._log.add(s._round, "heal", {"uid": t.uid, "amount": t.hp, "hp": t.hp})
				return true
	return false


static func fell(s: CombatSimulator, t: Dictionary) -> void:
	fire(s, t, "death", {"t": t})
	for st in t.statuses.values():
		if st.get("cursed", false) and s._units[st.source].alive:
			summon(s, s._units[st.source], {"minion": "risen", "n": 1, "max": 4, "near": "t"}, {"t": t})
	for o in s._units.duplicate():
		if o.alive and o.uid != t.uid:
			fire(s, o, "fall", {"t": t})


static func _rise(s: CombatSimulator, u: Dictionary, r: Dictionary) -> void:
	if u.alive:
		return
	if s._occupied(u.pos):
		var cell := free_cell(s, u.pos, u.team)
		if cell == CombatSimulator.NO_CELL:
			return
		u.pos = cell
	u.alive = true
	u.hp = maxi(1, roundi(u.max_hp * r.share))
	u.statuses = {}
	u.next_at = s._time + s._wait_after(u, "light")
	s._log.add(s._round, "rise", {"uid": u.uid, "pos": u.pos, "hp": u.hp})
	act_all(s, u, r["do"], {"t": u})

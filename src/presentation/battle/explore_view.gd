class_name ExploreView
extends BattleView
## BattleView for an endless trail (Expedition): the maps come and go while the picture keeps running.
## Up to three maps are joined in one world; everything around them is filled with scenery (terrain
## "surroundings"), so the picture always reaches the edges of the screen. Cells are worked out once,
## when they first come into view, and only visible ones are drawn.

## Path cells ahead of the team that stay in the picture while walking.
const LOOK_AHEAD := 5
## Pictures reach this far above / beside their cell (tallest tree on the highest ground).
const REACH := Vector2(48, 140)
## Scenery within this many columns of a map depends on it and is worked out again when it changes.
const REDO := 12
## Seconds a hidden wall takes to disappear in the ground.
const SINK_TIME := 1.2
## How far the ground in front of the maps is worked out row by row (terrain "surroundings/front").
const FRONT_ROWS := 9

## Active maps, oldest first: { "n", "rect", "path", "cells", "layers" }.
var segments: Array = []
var map_number := 1
var chests := {}  # Vector2i -> true
var switches := {}  # Vector2i -> 0 (overgrown), 1 (noticed), 2 (used)
var _sinking := {}  # Vector2i -> [picture, start]: walls and bushes that give way
## Changes when maps come or go or a hidden passage opens.
var revision := 0
var fighting := false
var _ahead := {}  # Vector2i -> see ahead_of
var _cells := {}
var _water := {}
var _bridges := {}
var _pictures := {}  # Vector2i -> pictures of the ground (see _item_picture)
var _objects := {}  # Vector2i -> picture of a tree, rock or bush standing there, [] = nothing
var _pick := RandomNumberGenerator.new()


## Takes the "trail_start" event.
func setup(start_event: Dictionary) -> void:
	segments = []
	chests = {}
	switches = {}
	_sinking = {}
	map_number = int(start_event.get("n", 1))
	fighting = false
	for layer in _layers().values():
		layer.clear()
	_pictures = {}
	_objects = {}
	super.setup(start_event)


## The world has no size of its own: _iso starts counting at cell (0, 0).
func _load_map(start_event: Dictionary) -> void:
	grid_w = 0
	grid_h = 0
	_terrain = DB.get_entry("areas", area_id).get("terrain", {})
	for map in start_event.maps:
		_add_map(map)


func _layers() -> Dictionary:
	return {"cells": _cells, "ground": _ground, "deco": _deco_at, "obstacles": _obstacles, "heights": _heights,
		"walls": _walls, "stairs": _stairs, "water": _water, "bridges": _bridges}


func _add_map(map: Dictionary) -> void:
	segments.append(map)
	_ahead.clear()
	_forget_pictures(func(c): return c.x >= map.rect.position.x - REDO)
	var layers := _layers()
	for layer in layers:
		layers[layer].merge(map.layers[layer])
	for u in map.units:
		units[u.uid] = _new_unit(u)
		units[u.uid]["waiting"] = true  # not fighting yet
	for c in map.chests:
		chests[c] = true
	for c in map.get("switches", []):
		switches[c] = 0
	revision += 1


func _drop_before(oldest: int) -> void:
	for gone in segments.filter(func(s): return s.n < oldest):
		segments.erase(gone)
		for layer in _layers().values() + [chests, switches]:
			Trail.drop_cells(layer, gone.cells)
		for uid in units.keys():
			if units[uid].team == "b" and (gone.cells.has(units[uid].pos) or not units[uid].alive):
				units.erase(uid)
		_forget_pictures(func(c): return c.x < gone.rect.end.x + REDO)
	revision += 1


func _forget_pictures(where: Callable) -> void:
	for c in _pictures.keys():
		if where.call(c):
			_pictures.erase(c)
			_objects.erase(c)
			if not _cells.has(c):
				_heights.erase(c)  # bank behind a map, see _make_cell
				_walls.erase(c)


# --- Events ---------------------------------------------------------------------------

func apply_event(e: Dictionary) -> float:
	match e.type:
		"march":
			fighting = false
			for uid in e.moves:
				_walk(units[uid], e.moves[uid][0], e.moves[uid][1])
			return MOVE_TIME
		"map_enter":
			map_number = e.n
			_drop_before(e.oldest)
			_add_map(e.map)
			return 0.0
		"fight_start":
			fighting = true
			for uid in units.keys():
				if not units[uid].alive:
					units.erase(uid)  # left behind from the last fight
			for d in e.units:
				var u: Dictionary = units[d.uid]
				u.hp = d.hp
				u.max_hp = d.max_hp
				u.erase("waiting")
			return 0.1
		"battle_end":
			timeline = []
			actor_uid = -1
			_clear_fields()
			for uid in units.keys():
				if units[uid].minion:
					units.erase(uid)
			return 0.35
		"recover":
			for uid in e.hp:
				var u: Dictionary = units[uid]
				if not u.alive and not skip_fx:
					_float(u.pos, "+%d" % e.hp[uid][0], Color(0.5, 1, 0.5))
				u.alive = true
				u.anim = ""
				u.anim_hold = false
				u.casting = ""
				u.statuses = []
			_set_hp(e.hp)
			fighting = false
			return 0.15
		"regen":
			_set_hp(e.hp)
			return 0.0
		"secret_seen":
			switches[e.pos] = 1
			_float(units[e.uid].pos, "!", Color("#ffd75e"), 2.0)
			_floaters[-1]["lift"] = 34.0  # above the head, and staying a little
			_floaters[-1].t0 += 0.4
			_face(units[e.uid], e.pos - units[e.uid].pos)
			return 1.2
		"secret_open":
			switches[units[e.uid].pos] = 2
			if not _objects.get(e.pos, []).is_empty():
				_sinking[e.pos] = [_objects[e.pos], _clock]
			for c in [e.pos, e.chest]:
				_obstacles.erase(c)
				_pictures.erase(c)
				_objects.erase(c)
			chests[e.chest] = true
			revision += 1
			_fx.append({"kind": "burst", "def": {"color": "#c9b58a", "color2": "#8a7450", "radius": 20, "particles": 18}, "t0": _clock, "dur": 0.9,
				"pos": _tile_center(e.pos), "radius_mult": 1.0, "seed": e.uid})
			_float(e.pos, Loc.t("ui.explore.secret"), Color("#ffd75e"), 1.15)
			return SINK_TIME
		"chest":
			chests.erase(e.pos)
			_fx.append({"kind": "burst", "def": {"color": "#ffd75e", "color2": "#fff6c8", "radius": 18, "particles": 14}, "t0": _clock, "dur": 0.7,
				"pos": _tile_center(e.pos) + Vector2(0, -8), "radius_mult": 1.0, "seed": e.uid})
			_float(e.pos, Loc.t("msg.chest"), Color("#ffd75e"), 1.15)
			return 0.8
		"messages":
			return 0.0
	return super.apply_event(e)


func _set_hp(list: Dictionary) -> void:
	for uid in list:
		units[uid].hp = list[uid][0]
		units[uid].max_hp = list[uid][1]


## A step of the march. Follows on the last one without a gap, so the walk runs evenly at any
## frame rate.
func _walk(u: Dictionary, from: Vector2i, to: Vector2i) -> void:
	var due: float = u.move_t0 + MOVE_TIME
	u.leap = false
	u.from = Vector2(from)
	u.pos = to
	u.move_t0 = due if absf(_clock - due) < MOVE_TIME * 0.5 else _clock
	_face(u, to - from)


## The right column shows only the monsters of the current fight.
func column_uids(team: String) -> Array:
	return super.column_uids(team).filter(func(uid): return team == "a" or (fighting and not units[uid].has("waiting")))


# --- Camera ---------------------------------------------------------------------------

## In a fight everyone taking part, on the way the team and the path ahead of it.
func _units_box() -> Rect2:
	var box := Rect2()
	var first := true
	for uid in units:
		var u: Dictionary = units[uid]
		if not u.alive or (u.team == "b" and (u.has("waiting") or not fighting)):
			continue
		var p := _unit_tile_pos(u)
		for c in ([p] if fighting else [p, p + ahead_of(u.pos)]):
			var r := Rect2(_iso(c) - Vector2(20, 48 + LEVEL_PX * _level(Vector2i(p.round()))), Vector2(40, 60))
			box = r if first else box.merge(r)
			first = false
	return box


## From a cell to where the way leads from there, LOOK_AHEAD cells on.
func ahead_of(cell: Vector2i) -> Vector2:
	if _ahead.has(cell):
		return _ahead[cell]
	if _ahead.size() > 200:
		_ahead.clear()
	var way: Array = []
	for s in segments:
		way.append_array(s.path)
	if way.size() <= LOOK_AHEAD:
		return Vector2(LOOK_AHEAD, 0)
	var best := 0
	for i in way.size():
		if (way[i] - cell).length_squared() < (way[best] - cell).length_squared():
			best = i
	var on := mini(best + LOOK_AHEAD, way.size() - 1)
	_ahead[cell] = Vector2(way[on] - way[on - LOOK_AHEAD])
	return _ahead[cell]


## There is no map edge to stop at.
func _cam_pos() -> Vector2:
	return _focus - _free_rect().get_center() / _z


# --- Drawing --------------------------------------------------------------------------

## Diagonal by diagonal from back to front (same x + y): ground, then everything standing on it, then
## the units.
func _draw_world(offset: Vector2) -> void:
	var seen := Rect2(-offset, size / _z)
	var zero := _iso(Vector2.ZERO)
	var first := floori((seen.position.y - zero.y - 16) / (TILE_H / 2.0))
	var last := ceili((seen.end.y - zero.y + REACH.y) / (TILE_H / 2.0))
	var left := floori((seen.position.x - zero.x - REACH.x) / (TILE_W / 2.0))
	var right := ceili((seen.end.x - zero.x + REACH.x) / (TILE_W / 2.0))
	var by_row := {}
	for uid in units:
		var p := _unit_tile_pos(units[uid])
		_into(by_row, int(ceil(p.x + p.y - 0.001)), uid)
	var marks := {}
	if _clock < _highlight_until:
		for c in _highlight:
			_into(marks, c.x + c.y, c)
	var traps := {}
	for c in _traps.keys() + _shadows.keys().filter(func(s): return not _traps.has(s)):
		_into(traps, c.x + c.y, c)
	var boxes := _unit_boxes()
	for row in range(first, last + 1):
		var start := left + posmod(left + row, 2)
		var standing: Array = []
		for d in range(start, right + 1, 2):
			var cell := Vector2i((row + d) / 2, (row - d) / 2)
			var pics: Variant = _pictures.get(cell)
			if pics == null:
				pics = _make_cell(cell)
			for p in pics:
				draw_texture_rect_region(p[0], p[1], p[2], p[3])
			_draw_zone(cell)
			var o: Array = _objects[cell]
			if not o.is_empty():
				standing.append(o)
			if switches.has(cell):
				_draw_switch(cell)
			if _sinking.has(cell):
				var gone: float = (_clock - _sinking[cell][1]) / SINK_TIME
				if gone >= 1.0:
					_sinking.erase(cell)
				else:
					standing.append(_sunk(_sinking[cell][0], gone))
			if chests.has(cell):
				standing.append(_item_picture(_terrain.deco, _terrain.get("chest", "chest"), _top(cell) + Vector2(0, 3)))
		for c in traps.get(row, []):
			_draw_trap(c)
		for c in marks.get(row, []):
			if _cells.has(c):
				_draw_highlight(c)
		if _terrain.has("calm"):
			for o in standing:
				_draw_cast_shadow(o, offset)
		for o in standing:
			draw_texture_rect_region(o[0], o[1], o[2], Color(1, 1, 1, 0.5) if _covers_unit(o[1], row, boxes) else o[3])
		for uid in by_row.get(row, []):
			_draw_unit(uid, units[uid], offset)


## The outline of a tree or rock laid on the ground, away from a low light on the left.
func _draw_cast_shadow(o: Array, offset: Vector2) -> void:
	var rect: Rect2 = o[1]
	var foot := Vector2(rect.position.x + absf(rect.size.x) / 2.0, rect.end.y - 5)
	var lay := Transform2D(Vector2(1, 0), Vector2(-0.42, 0.34), Vector2.ZERO)
	draw_set_transform_matrix(Transform2D(0.0, Vector2(_z, _z), 0.0, (offset + foot) * _z) * lay)
	draw_texture_rect_region(o[0], Rect2(rect.position - foot, rect.size), o[2], Color(0, 0.03, 0.08, 0.3))
	_xf(offset)


## A picture that has gone into the ground by a share of its height.
static func _sunk(pic: Array, gone: float) -> Array:
	var to: Rect2 = pic[1]
	var from: Rect2 = pic[2]
	to.position.y += to.size.y * gone
	to.size.y *= 1.0 - gone
	from.size.y *= 1.0 - gone
	return [pic[0], to, from, pic[3]]


## A small stone plate in the ground: hardly to be seen, glowing once somebody has noticed it.
func _draw_switch(cell: Vector2i) -> void:
	var c := _tile_center(cell) + Vector2(0, 1 if switches[cell] == 2 else 0)
	var plate := func(half: float, up: float, color: Color) -> void:
		draw_colored_polygon(PackedVector2Array([c + Vector2(-half, -up), c + Vector2(0, -half / 2.0 - up), c + Vector2(half, -up), c + Vector2(0, half / 2.0 - up)]), color)
	plate.call(7.0, 0.0, Color("#2f2a26", 0.8))
	plate.call(6.0, 1.0 if switches[cell] < 2 else 0.0, Color("#8d8a80"))
	plate.call(3.0, 1.0 if switches[cell] < 2 else 0.0, Color("#6a675f") if switches[cell] == 0 else Color("#ffd75e", 0.7 + 0.3 * sin(_clock * 8.0)))


static func _into(rows: Dictionary, row: int, value: Variant) -> void:
	if not rows.has(row):
		rows[row] = []
	rows[row].append(value)


## [row, screen area] of every living unit, for _covers_unit.
func _unit_boxes() -> Array:
	var out := []
	for u in units.values():
		if u.alive:
			var p := _unit_tile_pos(u)
			var foot := _tile_center(p)
			out.append([p.x + p.y, Rect2(foot - Vector2(9, 40), Vector2(18, 40))])
	return out


## True if a picture standing on `row` hides a unit behind it (it is drawn see-through then).
func _covers_unit(rect: Rect2, row: int, boxes: Array) -> bool:
	var pic := rect.abs() if rect.size.x >= 0 else Rect2(rect.position, Vector2(-rect.size.x, rect.size.y))
	pic = pic.grow_individual(-pic.size.x * 0.15, -4, -pic.size.x * 0.15, -4)
	if pic.size.y <= 0.0:  # nearly gone into the ground
		return false
	for b in boxes:
		if b[0] < row and pic.intersects(b[1]):
			return true
	return false


## Works out the pictures of a cell: part of a map, or scenery around the maps.
func _make_cell(cell: Vector2i) -> Array:
	var tile := ""
	var thing := ""
	var flip := false
	var light := 1.0
	if _cells.has(cell):
		tile = _ground[cell]
	else:
		var s: Dictionary = _terrain.surroundings
		_pick.seed = hash(cell)
		tile = BattleMap.pick(_pick, s.tiles)
		flip = _pick.randf() < 0.5
		var bank_rows := int(s.get("bank_rows", 3))
		var behind := _rows_to_map(cell, 1, bank_rows)
		var before := _rows_to_map(cell, -1, FRONT_ROWS if s.has("front") else int(s.low_rows))
		var low := before > 0
		var bare := false  # open sea or lava: nothing stands there
		if s.has("front") and behind == 0 and _is_front(cell):
			# Other ground towards the viewer, row by row away from the map (beach, sea).
			var row: Array = s.front.filter(func(f): return low and before <= int(f[0])).slice(0, 1) + [s.front[-1]]
			tile = BattleMap.pick(_pick, row[0][1])
			bare = not low or before > int(s.low_rows)
			low = true
		light = float(s.get("light", 1.0))
		if s.has("light_far"):
			# Darker the further away from the maps (caves).
			var away := minf(float(behind) / bank_rows if behind > 0 else 1.0, float(before) / int(s.low_rows) if low else 1.0)
			light = lerpf(light, float(s.light_far), away)
		if behind > 0:
			# A bank behind the map, one level above its edge (or "bank" levels, but never where it
			# would hide another part of the map).
			var top := 0
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				if _cells.has(cell + d):
					top = maxi(top, _level(cell + d))
			_heights[cell] = top + (1 if low else int(s.get("bank", 1)))
			_walls[cell] = [BattleMap.pick(_pick, _terrain.cliffs.walls), BattleMap.pick(_pick, _terrain.cliffs.edges)]
			if s.has("falls") and _heights[cell] >= 3 and (_cells.has(cell + Vector2i(1, 0)) or _cells.has(cell + Vector2i(0, 1))) and _pick.randf() < float(s.falls_chance):
				tile = BattleMap.pick(_pick, s.falls)  # a waterfall over the whole height
				_walls[cell][1] = tile
				bare = true
		if not bare and _pick.randf() < float(s.low_chance if low else s.tree_chance):
			thing = BattleMap.pick(_pick, s.low if low else s.trees)
	var pics := _cell_pictures(cell, tile)
	var object := []
	if thing != "":
		object = _item_picture(_terrain.deco, thing, _top(cell) + Vector2(0, 3), 0, flip)
	elif _obstacles.has(cell) and _obstacles[cell][0] != "":
		var o: Array = _obstacles[cell]
		var at := _top(cell) + Vector2(0, 3)
		if o.size() > 2:
			at = (at + _top(o[2]) + Vector2(0, 3)) / 2.0  # two cells: centred between them
		object = _item_picture(_terrain.deco, o[0], at, 0, o[1])
	if _deco_at.has(cell) and _cells.has(cell):
		# Low decoration sits on the back corner so it does not cover the unit's feet.
		var small := _item_picture(_terrain.deco, _deco_at[cell][0], _top(cell) + Vector2(0, -3), 0, _deco_at[cell][1])
		if not small.is_empty():
			pics.append(small)
	if light != 1.0:
		var dim := Color(light, light, light)
		for p in pics:
			p[3] *= dim
		if not object.is_empty():
			object[3] *= dim
	_pictures[cell] = pics
	_objects[cell] = object
	return pics


## True if the cell lies on the viewer's side of the way (the maps go down in steps along +x and +y).
func _is_front(cell: Vector2i) -> bool:
	var c := Vector2i(clampi(cell.x, segments[0].rect.position.x, segments[-1].rect.end.x - 1), cell.y)  # beyond both ends: like the end itself
	for k in 40:
		if _cells.has(c - Vector2i(0, k)):
			return true
		if _cells.has(c + Vector2i(0, k)):
			return false
	return true


## How many rows in front of (dir 1: towards the viewer) or behind the cell (dir -1) the next map
## cell lies, 0 if there is none within `rows`.
func _rows_to_map(cell: Vector2i, dir: int, rows: int) -> int:
	for k in range(1, rows + 1):
		var c := cell + Vector2i(k, k) * dir
		if _cells.has(c) or _cells.has(c - Vector2i(dir, 0)) or _cells.has(c - Vector2i(0, dir)):
			return k
	return 0

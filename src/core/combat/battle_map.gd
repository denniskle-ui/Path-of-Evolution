class_name BattleMap
extends RefCounted
## The battlefield of one fight: shape, ground tiles, small decoration, obstacles, heights and
## the raised scenery border. Rolled from the area's "terrain" (data/areas) with a seed, so the
## simulator (obstacles and heights block walking) and the view (draws it) see the same map.
##
## terrain "layouts" are themed map types (e.g. clearing, forest trail, hilltop, ruins), picked
## by weight; each may override any of the terrain's default settings below.
## - "size": [[w min, w max], [h min, h max]] of the bounding grid; "shape": rect, ellipse,
##   blob (corners cut), l_shape. Cells outside the shape do not exist (no walking, not drawn).
## - "deploy": [depth, width] = the biggest formation the area allows (e.g. [6, 6]). Each side
##   gets a fixed rectangle of that size at its map end (the deployment pad), laid out before
##   the outline is shaped, so it is never cut. Pads are flat (level 0), never get obstacles or
##   hills, and are at least "deploy_gap" columns apart. Small deco is allowed on them.
##   Without "deploy" (older areas): the first `free_columns` cells of each row from its edge.
## - "shape": also "pass" (wide ends, a narrow pass of a few rows in the middle).
## - "path": a winding route from the left to the right start zone, never blocked, rising at
##   most one level per step. Directional pieces from "pieces" ("UL+LR" etc.: which diamond
##   sides the path touches; UL = -x, UR = -y, LR = +x, LL = +y).
## - "trail": only for maps of an endless trail (Trail): chances that the way "turn"s a corner on a map, that
##   it "wind"s across it, and that a "branch" leaves it: a short dead end with a landmark (and the
##   chest, if the map has one). Maps with a corner have their own outline and size.
## - "heights": hills like FFTA (levels 0..max). Walking: climb at most combat/jump_up, drop at
##   most combat/jump_down per step. Every free tile stays reachable both ways.
## - "obstacles": bulky objects (trees, logs, rocks) that block walking; flying units pass over.
##   Never in start zones, on the path or next to each other. "rim" = share placed at the edge.
## - "ground_deco": small objects without effect; units stand on them. With "edge" they gather within
##   that many cells of the outline and around obstacles, only the share "middle" stays elsewhere and the sides of the path are free.
## - "water": a stream across the map (from top to bottom between the pads) or ponds. Water
##   blocks walking (flyers pass, but can't stop on it). Where the path crosses straight, it
##   gets a bridge; where it turns, the stream leaves a dry ford. Land at level 0 next to water
##   gets a shore piece if "shore" has one for exactly those water sides ("front", "left", "back",
##   "right" = no side, only the water cell beyond that corner). Never on pads; if the
##   water would cut off any free tile, it is dropped again.
## - obstacles listed in "spans" ({name: "x" or "y"}) cover two cells along that grid axis
##   (mirrored: the other axis); the front cell holds the picture, the back cell [""...].
## Every object may be mirrored (flip), which gives a second orientation for free.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const CORNER_NAMES := {Vector2i(1, 1): "front", Vector2i(-1, 1): "left", Vector2i(-1, -1): "back", Vector2i(1, -1): "right"}
const SIDE_NAMES := {Vector2i(-1, 0): "UL", Vector2i(0, -1): "UR", Vector2i(1, 0): "LR", Vector2i(0, 1): "LL"}

var width := 10
var height := 7
var layout := ""
var cells: Dictionary = {}  # Vector2i -> true for every cell of the map's shape
var ground: Dictionary = {}  # Vector2i -> tile name
var deco: Array = []  # [Vector2i, deco name, flip] small, no effect
var obstacles: Dictionary = {}  # Vector2i -> [deco name, flip]
var border: Array = []  # [Vector2i, tile name, deco name or "", flip], back to front
var path: Array = []  # Vector2i cells of the guaranteed path, left to right
var heights: Dictionary = {}  # Vector2i -> level (missing = 0); border cells included
var walls: Dictionary = {}  # Vector2i -> [wall block, top edge block] for raised cells
var stairs: Dictionary = {}  # Vector2i -> [stairs name, flip]
var water: Dictionary = {}  # Vector2i -> true for water cells (not walkable)
var bridges: Dictionary = {}  # Vector2i -> true for bridge cells (walkable, over water)
var start_left: Array = []  # start zone cells, best first
var start_right: Array = []
var deploy := Vector2i.ZERO  # pad size: x = depth (columns), y = width (rows); zero = no pads
var pad_left: Rect2i  # deployment pads (grid rectangles), empty without "deploy"
var pad_right: Rect2i
var _zone: Dictionary = {}  # Vector2i -> true for start zone cells
var climb := 1
var drop := 2
var _margin := 2
## How the way comes in and goes out: +x, or +y on maps with a corner.
var enter := Vector2i(1, 0)
var leave := Vector2i(1, 0)
var side_path: Array = []  # dead end, from the path outwards
var branch_at := -1  # index of the path cell where it leaves
var _winds := false


## `way` (see Trail): { "enter", "leave": directions, "wind", "branch": bool }, empty for a single fight.
static func for_area(area_id: String, seed_value: int, way: Dictionary = {}) -> BattleMap:
	var m := BattleMap.new()
	m.enter = way.get("enter", m.enter)
	m.leave = way.get("leave", m.leave)
	m._winds = way.get("wind", false)
	var corner := m.enter != m.leave
	m.climb = int(DB.bal("combat/jump_up", 1))
	m.drop = int(DB.bal("combat/jump_down", 2))
	var terrain: Dictionary = DB.get_entry("areas", area_id).get("terrain", {}) if area_id != "" else {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "map"])
	var cfg := terrain.duplicate()
	var layouts: Array = terrain.get("layouts", [])
	if not layouts.is_empty():
		var picked: Dictionary = layouts[_pick_index(rng, layouts)]
		cfg.merge(picked, true)
		m.layout = picked.get("id", "")
	var gw := int(DB.bal("combat/grid_width", 10))
	var gh := int(DB.bal("combat/grid_height", 7))
	var size: Array = cfg.get("size", [[gw, gw], [gh, gh]])
	if corner:
		size = [[24, 27], [24, 27]]  # long enough that the map after it opens out of sight
		cfg["shape"] = "bend"
	if cfg.has("grid"):
		size = [[cfg.grid[0], cfg.grid[0]], [cfg.grid[1], cfg.grid[1]]]
	m.width = rng.randi_range(int(size[0][0]), int(size[0][1]))
	m.height = rng.randi_range(int(size[1][0]), int(size[1][1]))
	if cfg.has("deploy"):
		m.deploy = Vector2i(int(cfg.deploy[0]), int(cfg.deploy[1]))
		# The map grows if the pads and the space between them would not fit.
		m.width = maxi(m.width, 2 * m.deploy.x + int(cfg.get("deploy_gap", 6)))
		m.height = maxi(m.height, m.deploy.y + 2)
		var y0 := (m.height - m.deploy.y) / 2
		var y_left := clampi(y0 + rng.randi_range(-1, 1), 0, m.height - m.deploy.y)
		var y_right := clampi(y0 + rng.randi_range(-1, 1), 0, m.height - m.deploy.y)
		m.pad_left = Rect2i(0, y_left, m.deploy.x, m.deploy.y)
		m.pad_right = Rect2i(m.width - m.deploy.x, y_right, m.deploy.x, m.deploy.y)
		if corner:
			# In at the top left, out at the bottom right.
			var a := rng.randi_range(1, 3)
			var b := rng.randi_range(1, 3)
			var turned := Vector2i(m.deploy.y, m.deploy.x)
			if m.enter.x != 0:
				m.pad_left = Rect2i(Vector2i(0, a), m.deploy)
				m.pad_right = Rect2i(Vector2i(m.width, m.height) - turned - Vector2i(b, 0), turned)
			else:
				m.pad_left = Rect2i(Vector2i(a, 0), turned)
				m.pad_right = Rect2i(Vector2i(m.width, m.height) - m.deploy - Vector2i(0, b), m.deploy)
	m._make_shape(cfg.get("shape", "rect"), rng)
	m._margin = int(cfg.get("free_columns", 2))
	if m.deploy != Vector2i.ZERO:
		m._make_pad_zones()
	else:
		m._make_start_zones()
	if not terrain.is_empty():
		m._generate(cfg, rng, way.get("branch", false))
	return m


func inside(cell: Vector2i) -> bool:
	return cells.has(cell)


## True if walking units can't enter the cell (not part of the map, or an obstacle).
func blocked(cell: Vector2i) -> bool:
	return not cells.has(cell) or obstacles.has(cell) or water.has(cell)


func level(cell: Vector2i) -> int:
	return int(heights.get(cell, 0))


## True if a walking unit may step from `a` to the neighbouring cell `b` (height rules).
func can_step(a: Vector2i, b: Vector2i) -> bool:
	if blocked(b):
		return false
	var dh := level(b) - level(a)
	return dh <= climb and -dh <= drop


func start_zone(cell: Vector2i) -> bool:
	return _zone.has(cell)


## Cell of a formation slot on a deployment pad: rank 0 = front row (facing the enemy),
## file = row across the pad (0 .. deploy.y - 1). Returns (-1, -1) without pads.
func deploy_cell(side: String, rank: int, file: int) -> Vector2i:
	if deploy == Vector2i.ZERO:
		return Vector2i(-1, -1)
	if side == "a":
		if enter.y != 0:
			return Vector2i(pad_left.position.x + file, pad_left.end.y - 1 - rank)
		return Vector2i(pad_left.end.x - 1 - rank, pad_left.position.y + file)
	if leave.y != 0:
		return Vector2i(pad_right.position.x + file, pad_right.position.y + rank)
	return Vector2i(pad_right.position.x + rank, pad_right.position.y + file)


func _pad(cell: Vector2i) -> bool:
	return deploy != Vector2i.ZERO and (pad_left.has_point(cell) or pad_right.has_point(cell))


func to_dict() -> Dictionary:
	return {"width": width, "height": height, "layout": layout, "cells": cells, "ground": ground, "deco": deco,
		"obstacles": obstacles, "border": border, "path": path, "heights": heights, "walls": walls, "stairs": stairs, "water": water, "bridges": bridges,
		"pads": [pad_left, pad_right] if deploy != Vector2i.ZERO else []}


## Per-cell layers of the map moved by `offset`, without the scenery border: what an endless trail
## (Trail) joins into one world. "deco" is a dictionary here: Vector2i -> [name, flip].
const LAYERS := ["cells", "ground", "deco", "obstacles", "heights", "walls", "stairs", "water", "bridges"]


func layers_at(offset: Vector2i) -> Dictionary:
	var out := {}
	for layer in LAYERS:
		var from: Variant = get(layer)
		var moved := {}
		if layer == "deco":
			for d in from:
				moved[d[0] + offset] = [d[1], d[2]]
		else:
			for c in from:
				if not cells.has(c):
					continue  # heights of the border
				var value: Variant = from[c]
				if layer == "obstacles" and value.size() > 2:
					value = [value[0], value[1], value[2] + offset]
				moved[c + offset] = value
		out[layer] = moved
	return out


# --- Shape and start zones -------------------------------------------------------------

func _make_shape(shape: String, rng: RandomNumberGenerator) -> void:
	var c := Vector2((width - 1) / 2.0, (height - 1) / 2.0)
	var cut := {}
	match shape:
		"blob":
			# Cut a random rectangle off some corners.
			for corner in [Vector2i(0, 0), Vector2i(width - 1, 0), Vector2i(0, height - 1), Vector2i(width - 1, height - 1)]:
				if rng.randf() < 0.75:
					var cw := rng.randi_range(2, maxi(2, width / 3))
					var ch := rng.randi_range(2, maxi(2, height / 3))
					for dy in ch:
						for dx in cw:
							cut[Vector2i(absi(corner.x - dx), absi(corner.y - dy))] = true
		"bend":
			# The inner corner of the turn is missing, and a bit of the outer one.
			var inner := Vector2i(0, height - 1) if enter.x != 0 else Vector2i(width - 1, 0)
			for part in [[inner, rng.randi_range(10, 13), rng.randi_range(10, 13)], [Vector2i(width - 1, height - 1) - inner, rng.randi_range(4, 7), rng.randi_range(4, 7)]]:
				for dy in part[2]:
					for dx in part[1]:
						if dx * part[2] + dy * part[1] < part[1] * part[2] * 1.3:  # no sharp corner
							cut[Vector2i(absi(part[0].x - dx), absi(part[0].y - dy))] = true
		"pass":
			# Wide ends, a pass of 3-5 rows in the middle third that may drift up or down.
			var mid := (width - 1) / 2.0
			var reach := maxf(width * 0.22, 2.0)
			var half_min := rng.randi_range(1, 2)
			var centre := c.y + rng.randi_range(-height / 6, height / 6)
			for x in width:
				var t := clampf(absf(x - mid) / reach, 0.0, 1.0)
				var half := lerpf(half_min, height, t * t)
				var cy := lerpf(centre, c.y, t)
				for y in height:
					if absf(y - cy) > half + 0.01:
						cut[Vector2i(x, y)] = true
		"l_shape":
			# One big notch in a corner; the middle rows (start zones) stay whole.
			var cw := rng.randi_range(width / 3, width / 2)
			var ch := rng.randi_range(height / 4, height / 3)
			var x0 := 0 if rng.randf() < 0.5 else width - cw
			var y0 := 0 if rng.randf() < 0.5 else height - ch
			for y in range(y0, y0 + ch):
				for x in range(x0, x0 + cw):
					cut[Vector2i(x, y)] = true
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			if _pad(cell):
				cells[cell] = true
				continue
			if cut.has(cell):
				continue
			if shape == "ellipse":
				var d := pow((x - c.x) / (width / 2.0), 2) + pow((y - c.y) / (height / 2.0), 2)
				if d > 1.0 + rng.randf_range(-0.12, 0.12):
					continue
			cells[cell] = true
	# Nibble the outline a little so edges are not ruler-straight.
	if shape != "rect":
		var keys := cells.keys()
		keys.sort()
		for cell in keys:
			var edge := DIRS.any(func(d): return not cells.has(cell + d))
			if edge and not _pad(cell) and rng.randf() < 0.15:
				cells.erase(cell)
	_link_pads()
	_keep_largest_part()


## Both pads must belong to one piece of land: if the shape split them apart (narrow pass,
## nibbled edge), a corridor two rows wide is dug from the right pad towards the left part.
func _link_pads() -> void:
	if deploy == Vector2i.ZERO:
		return
	var left := _part_of(pad_left.position)
	if left.has(pad_right.position):
		return
	var y: int = pad_right.position.y + pad_right.size.y / 2 - 1
	var x: int = pad_right.position.x - 1
	while x >= 0 and not (left.has(Vector2i(x, y)) or left.has(Vector2i(x, y + 1))):
		cells[Vector2i(x, y)] = true
		cells[Vector2i(x, y + 1)] = true
		x -= 1


func _part_of(start: Vector2i) -> Dictionary:
	var part := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		for d in DIRS:
			var n: Vector2i = p + d
			if cells.has(n) and not part.has(n):
				part[n] = true
				queue.append(n)
	return part


func _keep_largest_part() -> void:
	var best: Dictionary = {}
	var seen := {}
	var keys := cells.keys()
	keys.sort()
	for cell in keys:
		if seen.has(cell):
			continue
		var part := {cell: true}
		var queue: Array = [cell]
		while not queue.is_empty():
			var p: Vector2i = queue.pop_back()
			for d in DIRS:
				var n: Vector2i = p + d
				if cells.has(n) and not part.has(n):
					part[n] = true
					queue.append(n)
		seen.merge(part)
		if part.size() > best.size() or (deploy != Vector2i.ZERO and part.has(pad_left.position)):
			best = part
			if deploy != Vector2i.ZERO and part.has(pad_left.position):
				break
	cells = best


## Start zones on the pads, best cells first: front rank, then close to the pad's middle row.
func _make_pad_zones() -> void:
	for side in ["a", "b"]:
		var list: Array = []
		var order := {}
		var mid := (deploy.y - 1) / 2.0
		for rank in deploy.x:
			for file in deploy.y:
				var cell := deploy_cell(side, rank, file)
				list.append(cell)
				order[cell] = rank * 100.0 + absf(file - mid) + file * 0.001
		list.sort_custom(func(p, q): return order[p] < order[q])
		if side == "a":
			start_left = list
		else:
			start_right = list
	for c in start_left + start_right:
		_zone[c] = true


## Start zones: the first `_margin` cells of each row from the left / right end, only in rows
## at least 3 x margin long; best cells (middle rows, one step in from the edge) first.
func _make_start_zones() -> void:
	var rows := {}
	for cell in cells:
		if not rows.has(cell.y):
			rows[cell.y] = []
		rows[cell.y].append(cell.x)
	var mid := 0.0
	var n := 0
	for y in rows:
		rows[y].sort()
		if rows[y].size() >= 3 * _margin:
			mid += y
			n += 1
	mid = mid / maxi(n, 1)
	var ys := rows.keys()
	ys.sort()
	for y in ys:
		var xs: Array = rows[y]
		if xs.size() < 3 * _margin:
			continue
		for i in _margin:
			start_left.append(Vector2i(xs[i], y))
			start_right.append(Vector2i(xs[xs.size() - 1 - i], y))
	var key := func(cell: Vector2i, side: int) -> float:
		var row: Array = rows[cell.y]
		var rank: int = cell.x - row[0] if side < 0 else row[row.size() - 1] - cell.x
		return absf(cell.y - mid) + (0.0 if rank == 1 else 0.6) + cell.y * 0.001
	start_left.sort_custom(func(a, b): return key.call(a, -1) < key.call(b, -1))
	start_right.sort_custom(func(a, b): return key.call(a, 1) < key.call(b, 1))
	for c in start_left + start_right:
		_zone[c] = true


# --- Generation ----------------------------------------------------------------------

func _generate(t: Dictionary, rng: RandomNumberGenerator, branch := false) -> void:
	var all := cells.keys()
	all.sort()
	for cell in all:
		ground[cell] = pick(rng, t.get("ground", [["grass", 1]]))
	for patch in t.get("patches", []):
		for i in rng.randi_range(int(patch.count[0]), int(patch.count[1])):
			var cell: Vector2i = all[rng.randi() % all.size()]
			for j in rng.randi_range(int(patch.size[0]), int(patch.size[1])):
				if cells.has(cell):
					ground[cell] = pick(rng, patch.tiles)
				cell += DIRS[rng.randi() % 4]
	if t.has("path"):
		_make_path(t.path, rng)
	if t.has("water") and rng.randf() < float(t.water.get("chance", 0)):
		_make_water(t.water, rng)
	if t.has("heights"):
		_make_heights(t.heights, rng)
	if branch:
		_make_branch(t, rng)
	var fringe: Variant = t.get("fringe", [])
	for f in (fringe if fringe is Array else [fringe]):
		_make_fringe(f, rng)
	if t.has("obstacles"):
		_place_obstacles(t.obstacles, rng, t.get("spans", {}))
	var gd: Dictionary = t.get("ground_deco", {})
	for cell in all:
		var chance := float(gd.get("chance", 0)) * (float(gd.get("path_factor", 0.3)) if _on_way(cell) else 1.0)
		if not obstacles.has(cell) and not water.has(cell) and not bridges.has(cell) and rng.randf() < chance:
			if gd.has("edge") and (DIRS.any(func(d): return _on_way(cell + d)) or (not _near_edge(cell, int(gd.edge)) and rng.randf() >= float(gd.get("middle", 0.1)))):
				continue
			deco.append([cell, pick(rng, gd.items), rng.randf() < 0.5])
	_make_border(t.get("border", {}), rng)
	var cliffs: Dictionary = t.get("cliffs", {})
	if cliffs.has("walls"):
		var raised := heights.keys()
		raised.sort()
		for cell in raised:
			if level(cell) > 0:
				walls[cell] = [pick(rng, cliffs.walls), pick(rng, cliffs.edges) if cliffs.has("edges") else ""]
	if cliffs.has("stairs"):
		_make_stairs(cliffs.stairs, rng)
	if not water.is_empty():
		_make_shore(t.water.get("shore", {}), rng)


## Cheapest route from the left to the right start zone, each cell costing 1 plus a random
## amount ("wiggle"), so the path winds a little and differs every battle.
func _make_path(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	if start_left.is_empty() or start_right.is_empty():
		return
	var cost := {}
	var all := cells.keys()
	all.sort()
	for cell in all:
		cost[cell] = 1.0 + rng.randf() * float(cfg.get("wiggle", 2.0))
	var from: Vector2i = start_left[0]
	var to: Vector2i = start_right[0]
	if _winds or enter != leave:
		path = _winding_way(from, to, cost, rng)
	if path.is_empty():
		path = _cheapest_way(from, to, cost)
	# Extend to the edge of the map, so the path runs from map edge to map edge.
	while cells.has(path[0] - enter):
		path.push_front(path[0] - enter)
	while cells.has(path[-1] + leave):
		path.append(path[-1] + leave)
	var pieces: Dictionary = cfg.get("pieces", {})
	for i in path.size():
		var sides := []
		for j in [i - 1, i + 1]:
			if j >= 0 and j < path.size():
				sides.append(SIDE_NAMES[path[j] - path[i]])
		_lay_path(path[i], sides, cfg, rng)


func _lay_path(cell: Vector2i, sides: Array, cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var key := _side_key(sides)
	if cfg.get("pieces", {}).has(key):
		ground[cell] = pick(rng, cfg.pieces[key])
	elif cfg.has("tiles"):
		ground[cell] = pick(rng, cfg.tiles)


func _cheapest_way(from: Vector2i, to: Vector2i, cost: Dictionary) -> Array:
	var dist := {from: 0.0}
	var prev := {}
	var open: Array = [from]
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if dist[open[i]] < dist[open[bi]]:
				bi = i
		var p: Vector2i = open[bi]
		open.remove_at(bi)
		if p == to:
			break
		for d in DIRS:
			var n: Vector2i = p + d
			if not cells.has(n):
				continue
			var nd: float = dist[p] + cost[n]
			if nd < float(dist.get(n, INF)):
				dist[n] = nd
				prev[n] = p
				if not open.has(n):
					open.append(n)
	var cell := to
	var out := [to]
	while prev.has(cell):
		cell = prev[cell]
		out.push_front(cell)
	return out


## Around the corner, or in one or two sweeps across the map. Long straight legs: every turn costs extra.
func _winding_way(from: Vector2i, to: Vector2i, cost: Dictionary, rng: RandomNumberGenerator) -> Array:
	var over: Array = []
	if enter.x != leave.x:
		var r := Vector2i(rng.randi_range(0, 4), rng.randi_range(0, 4))
		over.append(Vector2i(to.x - r.x, from.y + r.y) if enter.x != 0 else Vector2i(from.x + r.x, to.y - r.y))
	else:
		var up := rng.randf() < 0.5
		var sweeps := rng.randi_range(1, 2)
		for i in sweeps:
			var x := roundi(lerpf(from.x, to.x, (i + 1.0) / (sweeps + 1.0)))
			over.append(Vector2i(x, rng.randi_range(2, height / 4) if up else rng.randi_range(height - 1 - height / 4, height - 3)))
			up = not up
	var out := [from]
	var ends := (start_left + start_right).filter(func(c): return c != to)
	var longest := 1.7 * (absi(to.x - from.x) + absi(to.y - from.y))
	for goal in over + [to]:
		while not cells.has(goal) and goal.y != from.y:
			goal.y += signi(from.y - goal.y)  # towards the middle, onto the map
		var leg := _straight_legs(out[-1], goal, cost, out + ends)
		if leg.is_empty() or out.size() + leg.size() > longest:
			return []  # no room for it, such as in a narrow pass
		out.append_array(leg)
	return out


## Cheapest way with as few turns as possible, without the cells in `taken` and without `from` itself.
func _straight_legs(from: Vector2i, to: Vector2i, cost: Dictionary, taken: Array) -> Array:
	var first := [from, Vector2i.ZERO]
	var dist := {first: 0.0}
	var prev := {}
	var open: Array = [first]
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if dist[open[i]] < dist[open[bi]]:
				bi = i
		var p: Array = open[bi]
		open.remove_at(bi)
		if p[0] == to:
			var out := []
			while prev.has(p):
				out.push_front(p[0])
				p = prev[p]
			return out
		for d in DIRS:
			var n := [p[0] + d, d]
			if not cells.has(n[0]) or taken.has(n[0]) or d == -p[1]:
				continue
			var nd: float = dist[p] + cost[n[0]] + (4.0 if d != p[1] else 0.0)
			if nd < float(dist.get(n, INF)):
				dist[n] = nd
				prev[n] = p
				if not open.has(n):
					open.append(n)
	return []


func _on_way(cell: Vector2i) -> bool:
	return path.has(cell) or side_path.has(cell)


## A dead end beside the way: a few cells away from it, perhaps with a bend, and something big at its end.
func _make_branch(t: Dictionary, rng: RandomNumberGenerator) -> void:
	for attempt in 40:
		var i := rng.randi_range(path.size() / 4, path.size() * 3 / 4)
		var along: Vector2i = path[i + 1] - path[i]
		if start_zone(path[i]) or bridges.has(path[i]) or path[i] - path[i - 1] != along:
			continue
		var out := Vector2i(along.y, along.x) * (1 if rng.randf() < 0.5 else -1)
		var walk: Array = []
		var at: Vector2i = path[i]
		var straight := rng.randi_range(3, 5)
		for k in straight + rng.randi_range(0, 3):
			var n := at + (out if k < straight else along)
			if blocked(n) or start_zone(n) or bridges.has(n) or absi(level(n) - level(at)) > 1 \
					or (k > 0 and DIRS.any(func(d): return path.has(n + d))):
				break
			walk.append(n)
			at = n
		if walk.size() < 4:
			continue
		side_path = walk
		branch_at = i
		var line: Array = [path[i]] + walk
		_lay_path(path[i], [SIDE_NAMES[along], SIDE_NAMES[-along], SIDE_NAMES[out]], t.path, rng)
		for k in range(1, line.size()):
			var sides := [SIDE_NAMES[line[k - 1] - line[k]]]
			if k + 1 < line.size():
				sides.append(SIDE_NAMES[line[k + 1] - line[k]])
			_lay_path(line[k], sides, t.path, rng)
		var mark: Vector2i = at + at - line[-2]
		if t.has("obstacles") and _obstacle_ok(mark):
			var items: Array = t.obstacles.items.filter(func(o): return not t.get("spans", {}).has(o[0]))
			obstacles[mark] = [pick(rng, items), rng.randf() < 0.5]
			if not _free_tiles_connected():
				obstacles.erase(mark)
		return


static func _side_key(sides: Array) -> String:
	var out := []
	for s in ["UL", "UR", "LR", "LL"]:
		if sides.has(s):
			out.append(s)
	return "+".join(out)


## Hills: a blob of `size` cells at level 1 (grown by random steps), sometimes with smaller
## higher tops. Never in the start zones. If the result breaks the walking rules (a plateau
## nobody can climb), the hill is dropped again.
func _make_heights(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var all := cells.keys()
	all.sort()
	for i in rng.randi_range(int(cfg.hills[0]), int(cfg.hills[1])):
		var before := heights.duplicate()
		var start: Vector2i = all[rng.randi() % all.size()]
		if start_zone(start) or water.has(start) or bridges.has(start):
			continue
		var blob := _blob(start, rng.randi_range(int(cfg.size[0]), int(cfg.size[1])), rng)
		for c in blob:
			heights[c] = maxi(level(c), 1)
		var tops := rng.randi_range(1, maxi(1, int(cfg.get("max", 2)) - 1)) if rng.randf() < float(cfg.get("peak_chance", 0.5)) else 0
		var top := blob
		for k in tops:
			var inner := _blob(top[rng.randi() % top.size()], maxi(2, top.size() * rng.randi_range(35, 60) / 100), rng)
			top = inner.filter(func(c): return top.has(c))
			for c in top:
				heights[c] = mini(level(c) + 1, int(cfg.get("max", 2)))
		_smooth_path()
		if not _free_tiles_connected():
			heights = before


func _blob(start: Vector2i, n: int, rng: RandomNumberGenerator) -> Array:
	var out := [start]
	var tries := 0
	while out.size() < n and tries < n * 20:
		tries += 1
		var c: Vector2i = out[rng.randi() % out.size()] + DIRS[rng.randi() % 4]
		if cells.has(c) and not start_zone(c) and not water.has(c) and not bridges.has(c) and not out.has(c):
			out.append(c)
	return out


## The path rises at most one level per step, so it is always walkable in both directions.
func _smooth_path() -> void:
	var changed := true
	while changed:
		changed = false
		for i in range(1, path.size()):
			var a: Vector2i = path[i - 1]
			var b: Vector2i = path[i]
			if absi(level(a) - level(b)) > 1:
				var hi := a if level(a) > level(b) else b
				var lo := b if hi == a else a
				heights[hi] = level(lo) + 1
				changed = true


## Where the path climbs one level towards the back (-x or -y), the lower cell shows stairs or
## a ramp. Stairs art rises towards -x; mirrored it rises towards -y. (Climbing towards the
## viewer has no stairs art: that side is hidden anyway.)
func _make_stairs(items: Array, rng: RandomNumberGenerator) -> void:
	var steps: Array = range(1, path.size()).map(func(i): return [path[i - 1], path[i]])
	for i in side_path.size():
		steps.append([side_path[i - 1] if i > 0 else path[branch_at], side_path[i]])
	for step in steps:
		for pair in [step, [step[1], step[0]]]:
			var lo: Vector2i = pair[0]
			var hi: Vector2i = pair[1]
			if level(hi) - level(lo) != 1 or bridges.has(lo):
				continue
			if hi - lo == Vector2i(-1, 0):
				stairs[lo] = [pick(rng, items), false]
			elif hi - lo == Vector2i(0, -1):
				stairs[lo] = [pick(rng, items), true]


func _place_obstacles(cfg: Dictionary, rng: RandomNumberGenerator, spans: Dictionary = {}) -> void:
	var wanted := rng.randi_range(int(cfg.count[0]), int(cfg.count[1]))
	var all := cells.keys()
	all.sort()
	var rim := all.filter(func(c): return DIRS.any(func(d): return not cells.has(c + d)))
	var attempts := 0
	while obstacles.size() < wanted and attempts < wanted * 30:
		attempts += 1
		var pool: Array = rim if not rim.is_empty() and rng.randf() < float(cfg.get("rim", 0.0)) else all
		var cell: Vector2i = pool[rng.randi() % pool.size()]
		var name := pick(rng, cfg.items)
		var flip := rng.randf() < 0.5
		var span: String = spans.get(name, "")
		var back := cell
		if span != "":
			# Two cells: the picked one is the front cell, the other lies one step back.
			back = cell - (Vector2i(1, 0) if (span == "x") != flip else Vector2i(0, 1))
		if not _obstacle_ok(cell) or not _obstacle_ok(back):
			continue
		obstacles[cell] = [name, flip] if back == cell else [name, flip, back]
		if back != cell:
			obstacles[back] = ["", flip, cell]
		if not _still_connected_around([cell, back]) and not _free_tiles_connected():
			obstacles.erase(cell)
			obstacles.erase(back)


func _obstacle_ok(cell: Vector2i) -> bool:
	return cells.has(cell) and not obstacles.has(cell) and not _on_way(cell) and not start_zone(cell) \
		and not water.has(cell) and not bridges.has(cell) and not _near_obstacle(cell)


## True within `steps` cells of the map's outline or right next to an obstacle.
func _near_edge(cell: Vector2i, steps: int) -> bool:
	return _near_obstacle(cell) or DIRS.any(func(d): return not cells.has(cell + d * steps))


func _near_obstacle(cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if obstacles.has(cell + Vector2i(dx, dy)):
				return true
	return false


## Every tile that is not an obstacle can be reached from every other, walking by the
## height rules (checked both ways: out from one tile and back to it).
func _free_tiles_connected() -> bool:
	var start := Vector2i(-1, -1)
	var free := 0
	for cell in cells:
		if not blocked(cell):
			free += 1
			if start.x < 0 or cell < start:
				start = cell
	return reachable(start, false).size() == free and reachable(start, true).size() == free


## Quick test after blocking `gone` on a connected map: if their free neighbours still reach each
## other close by, both ways, every route through the blocked cells has a detour, so the whole map
## stays connected. False only means "not sure" (then the full check decides).
func _still_connected_around(gone: Array) -> bool:
	var near := {}
	var rim: Array[Vector2i] = []
	for g in gone:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var c: Vector2i = g + Vector2i(dx, dy)
				if not near.has(c) and not blocked(c):
					near[c] = true
					if gone.any(func(o): return absi(o.x - c.x) + absi(o.y - c.y) == 1):
						rim.append(c)
	if rim.size() < 2:
		return not rim.is_empty()
	for backwards in [false, true]:
		var seen := {rim[0]: true}
		var queue: Array[Vector2i] = [rim[0]]
		while not queue.is_empty():
			var p: Vector2i = queue.pop_back()
			for d in DIRS:
				var n: Vector2i = p + d
				if near.has(n) and not seen.has(n) and (can_step(n, p) if backwards else can_step(p, n)):
					seen[n] = true
					queue.append(n)
		if rim.any(func(c): return not seen.has(c)):
			return false
	return true


## Free cells a walker gets to from `start` (backwards: cells from which it gets to `start`).
func reachable(start: Vector2i, backwards: bool) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		for d in DIRS:
			var n: Vector2i = p + d
			if seen.has(n) or blocked(n):
				continue
			if (can_step(n, p) if backwards else can_step(p, n)):
				seen[n] = true
				queue.append(n)
	return seen


## Stream (top to bottom, between the pads) or ponds; see the header.
func _make_water(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var tiles: Array = cfg.get("tiles", [["water", 1]])
	if rng.randf() < float(cfg.get("stream", 0.5)):
		var ground_before := ground.duplicate()
		for attempt in 4:
			water.clear()
			bridges.clear()
			ground = ground_before.duplicate()
			var lo := pad_left.end.x + 2 if deploy != Vector2i.ZERO else width / 3
			var hi := pad_right.position.x - 3 if deploy != Vector2i.ZERO else width * 2 / 3
			var x := rng.randi_range(lo, maxi(lo, hi))
			var wide := rng.randf() < float(cfg.get("wide", 0.4))
			for y in height:
				var nx := clampi(x + (rng.randi_range(-1, 1) if rng.randf() < 0.45 else 0), lo, maxi(lo, hi))
				for c in [Vector2i(x, y), Vector2i(nx, y), Vector2i(x + 1, y) if wide else Vector2i(x, y)]:
					if cells.has(c) and not start_zone(c):
						water[c] = true
				x = nx
			_cross_path(cfg, rng)
			if _free_tiles_connected():
				break
		if not _free_tiles_connected():
			ground = ground_before
	else:
		var all := cells.keys()
		all.sort()
		for i in rng.randi_range(int(cfg.get("ponds", [1, 1])[0]), int(cfg.get("ponds", [1, 1])[1])):
			var start: Vector2i = all[rng.randi() % all.size()]
			var size: Array = cfg.get("size", [4, 8])
			var before := water.duplicate()
			for c in _blob(start, rng.randi_range(int(size[0]), int(size[1])), rng):
				if not path.has(c) and not start_zone(c):
					water[c] = true
			if not _free_tiles_connected():
				water = before
	if not _free_tiles_connected():
		water.clear()
		bridges.clear()
		return
	var keys := water.keys()
	keys.sort()
	for c in keys:
		ground[c] = pick(rng, tiles)


## Where the path runs through water: straight -> bridge, turning -> dry ford.
func _cross_path(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in path.size():
		var c: Vector2i = path[i]
		if not water.has(c):
			continue
		water.erase(c)
		if i == 0 or i == path.size() - 1:
			continue
		var d: Vector2i = path[i + 1] - path[i - 1]
		if d.y == 0:
			bridges[c] = true
			ground[c] = String(cfg.get("bridge_x", ""))
		elif d.x == 0:
			bridges[c] = true
			ground[c] = String(cfg.get("bridge_y", ""))
		if bridges.has(c) and ground[c] == "":
			bridges.erase(c)


## Shore pieces on land at level 0 next to water, by which diamond sides touch water.
func _make_shore(shore: Dictionary, rng: RandomNumberGenerator) -> void:
	var keys := cells.keys()
	keys.sort()
	for c in keys:
		if water.has(c) or bridges.has(c) or _on_way(c) or level(c) != 0:
			continue
		var sides := []
		for d in DIRS:
			if water.has(c + d):
				sides.append(SIDE_NAMES[d])
		var key := _side_key(sides)
		if sides.is_empty():
			for d in CORNER_NAMES:
				if water.has(c + d):
					key = CORNER_NAMES[d]
		if shore.has(key):
			ground[c] = pick(rng, shore[key])


## Soft edges: a grass cell ("onto") next to soil ("from") at the same level gets a piece
## with soil on those diamond sides. "fringe" may be a list of such rules. Path, water and bridges stay as they are.
func _make_fringe(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var before := ground.duplicate()
	var keys := cells.keys()
	keys.sort()
	for c in keys:
		if _on_way(c) or water.has(c) or bridges.has(c) or not cfg.onto.has(before.get(c, "")):
			continue
		var sides := []
		for d in DIRS:
			if cfg.from.has(before.get(c + d, "")) and level(c + d) == level(c):
				sides.append(SIDE_NAMES[d])
		if sides.is_empty() or rng.randf() >= float(cfg.get("chance", 1.0)):
			continue
		var key := _side_key(sides)
		if not cfg.pieces.has(key):
			key = sides[rng.randi() % sides.size()]
		if cfg.pieces.has(key):
			ground[c] = pick(rng, cfg.pieces[key])


## Scenery ring: every cell outside the map right behind a map cell (towards -x / -y), raised
## `raise` levels above its highest map neighbour, with trees and rocks on top.
func _make_border(b: Dictionary, rng: RandomNumberGenerator) -> void:
	if b.is_empty():
		return
	var ring := {}
	for cell in cells:
		for d in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
			if not cells.has(cell + d):
				ring[cell + d] = true
	var list := ring.keys()
	list.sort_custom(func(a, c): return a.x + a.y < c.x + c.y or (a.x + a.y == c.x + c.y and a.x < c.x))
	for cell in list:
		var tile := pick(rng, b.tiles)
		var allowed: bool = not b.has("deco_tiles") or b.deco_tiles.has(tile)
		var name := pick(rng, b.deco) if allowed and rng.randf() < float(b.get("deco_chance", 0)) else ""
		border.append([cell, tile, name, rng.randf() < 0.5])
		var top := 0
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			if cells.has(cell + d):
				top = maxi(top, level(cell + d))
		if b.has("raise"):
			heights[cell] = top + int(b.raise)


static func _pick_index(rng: RandomNumberGenerator, entries: Array) -> int:
	var total := 0.0
	for e in entries:
		total += float(e.get("weight", 1))
	var r := rng.randf() * total
	for i in entries.size():
		r -= float(entries[i].get("weight", 1))
		if r <= 0.0:
			return i
	return entries.size() - 1


static func pick(rng: RandomNumberGenerator, weighted: Array) -> String:
	var total := 0.0
	for w in weighted:
		total += float(w[1])
	var r := rng.randf() * total
	for w in weighted:
		r -= float(w[1])
		if r <= 0.0:
			return w[0]
	return weighted[-1][0]

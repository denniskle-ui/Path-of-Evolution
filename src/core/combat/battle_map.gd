class_name BattleMap
extends RefCounted
## The battlefield of one fight: grid size, ground tiles, small decoration, obstacles and
## the raised scenery border. Rolled from the area's "terrain" (data/areas) with a seed, so the
## simulator (obstacles block walking) and the view (draws it) always see the same map.
##
## Layout rules (all numbers in data/areas, see "terrain" of green_forest):
## - "grid": [w, h] map size (default balance combat/grid_width/height).
## - "path": a winding strip of path tiles from the left start zone to the right one,
##   never blocked, so there is always a clearly walkable route.
## - "obstacles": a few bulky objects (big trees, logs, rocks) that block walking (flying units
##   pass over). Never in the start zones or on the path, never next to each other, and every
##   free tile stays reachable from every other (no sealed pockets).
## - "ground_deco": small objects without effect (ferns, mushrooms); units stand on them.
## - "heights": hills and plateaus like FFTA (levels 0..max). Units climb at most `climb`
##   levels per step and drop at most `drop` (balance combat/jump_up, jump_down); the path never
##   rises by more than one level per step, and every free tile stays reachable both ways.
## Every object may be mirrored (flip), which gives a second orientation for free.

var width := 10
var height := 7
var ground: Dictionary = {}  # Vector2i -> tile name
var deco: Array = []  # [Vector2i, deco name, flip] small, no effect
var obstacles: Dictionary = {}  # Vector2i -> [deco name, flip]
var border: Array = []  # [Vector2i, tile name, deco name or "", flip], back to front
var path: Array = []  # Vector2i cells of the guaranteed path
var heights: Dictionary = {}  # Vector2i -> level (missing = 0); border cells included
var walls: Dictionary = {}  # Vector2i -> [wall block, top edge block] (cliff sheet) for raised cells
var stairs: Dictionary = {}  # Vector2i -> [stairs name, flip]: path cell one level below its back neighbour
var climb := 1
var drop := 2


static func for_area(area_id: String, seed_value: int) -> BattleMap:
	var m := BattleMap.new()
	var terrain: Dictionary = DB.get_entry("areas", area_id).get("terrain", {}) if area_id != "" else {}
	var grid: Array = terrain.get("grid", [DB.bal("combat/grid_width", 10), DB.bal("combat/grid_height", 7)])
	m.width = int(grid[0])
	m.height = int(grid[1])
	m.climb = int(DB.bal("combat/jump_up", 1))
	m.drop = int(DB.bal("combat/jump_down", 2))
	if not terrain.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_value, "map"])
		m._generate(terrain, rng)
	return m


func inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


## True if walking units can't enter the cell (outside or obstacle).
func blocked(cell: Vector2i) -> bool:
	return not inside(cell) or obstacles.has(cell)


func level(cell: Vector2i) -> int:
	return int(heights.get(cell, 0))


## True if a walking unit may step from `a` to the neighbouring cell `b` (height rules).
func can_step(a: Vector2i, b: Vector2i) -> bool:
	if blocked(b):
		return false
	var dh := level(b) - level(a)
	return dh <= climb and -dh <= drop


## Columns where the teams start; kept free of obstacles.
func start_zone(cell: Vector2i, margin: int) -> bool:
	return cell.x < margin or cell.x >= width - margin


func to_dict() -> Dictionary:
	return {"width": width, "height": height, "ground": ground, "deco": deco, "obstacles": obstacles,
		"border": border, "path": path, "heights": heights, "walls": walls, "stairs": stairs}


# --- Generation ----------------------------------------------------------------------

func _generate(t: Dictionary, rng: RandomNumberGenerator) -> void:
	for y in height:
		for x in width:
			ground[Vector2i(x, y)] = pick(rng, t.get("ground", [["grass", 1]]))
	for patch in t.get("patches", []):
		for i in rng.randi_range(int(patch.count[0]), int(patch.count[1])):
			var cell := Vector2i(rng.randi_range(0, width - 1), rng.randi_range(0, height - 1))
			for j in rng.randi_range(int(patch.size[0]), int(patch.size[1])):
				ground[cell] = pick(rng, patch.tiles)
				var step: Vector2i = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi() % 4]
				cell = (cell + step).clamp(Vector2i.ZERO, Vector2i(width - 1, height - 1))
	if t.has("path"):
		_make_path(t.path, rng)
	if t.has("heights"):
		_make_heights(t.heights, rng)
	if t.has("obstacles"):
		_place_obstacles(t.obstacles, rng)
	var gd: Dictionary = t.get("ground_deco", {})
	for y in height:
		for x in width:
			var cell := Vector2i(x, y)
			var chance := float(gd.get("chance", 0)) * (float(gd.get("path_factor", 0.3)) if path.has(cell) else 1.0)
			if not obstacles.has(cell) and rng.randf() < chance:
				deco.append([cell, pick(rng, gd.items), rng.randf() < 0.5])
	_make_border(t.get("border", {}), rng)
	var cliffs: Dictionary = t.get("cliffs", {})
	if cliffs.has("walls"):
		for cell in heights:
			if level(cell) > 0:
				walls[cell] = [pick(rng, cliffs.walls), pick(rng, cliffs.edges) if cliffs.has("edges") else ""]
	if cliffs.has("stairs"):
		_make_stairs(cliffs.stairs, rng)


## Where the path climbs one level towards the back (-x or -y), the lower cell shows stairs or
## a ramp. Stairs art rises towards -x; mirrored it rises towards -y. (Climbing towards the
## viewer has no stairs art: that side is hidden anyway.)
func _make_stairs(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(1, path.size()):
		for pair in [[path[i - 1], path[i]], [path[i], path[i - 1]]]:
			var lo: Vector2i = pair[0]
			var hi: Vector2i = pair[1]
			if level(hi) - level(lo) != 1:
				continue
			if hi - lo == Vector2i(-1, 0):
				stairs[lo] = [pick(rng, items), false]
			elif hi - lo == Vector2i(0, -1):
				stairs[lo] = [pick(rng, items), true]


## Hills: a blob of `size` cells at level 1 (grown by random steps), sometimes with a smaller
## level-2 top. Never in the start zones. If the result breaks the walking rules (a plateau
## nobody can climb), the hill is lowered or dropped again.
func _make_heights(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var margin := int(cfg.get("free_columns", 2))
	for i in rng.randi_range(int(cfg.hills[0]), int(cfg.hills[1])):
		var before := heights.duplicate()
		var start := Vector2i(rng.randi_range(margin, width - 1 - margin), rng.randi_range(0, height - 1))
		var blob := _blob(start, rng.randi_range(int(cfg.size[0]), int(cfg.size[1])), margin, rng)
		for c in blob:
			heights[c] = maxi(level(c), 1)
		if rng.randf() < float(cfg.get("peak_chance", 0.5)):
			var top := _blob(blob[rng.randi() % blob.size()], rng.randi_range(int(cfg.peak_size[0]), int(cfg.peak_size[1])), margin, rng)
			for c in top:
				if blob.has(c):
					heights[c] = mini(level(c) + 1, int(cfg.get("max", 2)))
		_smooth_path()
		if not _free_tiles_connected():
			heights = before


func _blob(start: Vector2i, n: int, margin: int, rng: RandomNumberGenerator) -> Array:
	var cells := [start]
	var tries := 0
	while cells.size() < n and tries < n * 20:
		tries += 1
		var c: Vector2i = cells[rng.randi() % cells.size()] + [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi() % 4]
		if inside(c) and not start_zone(c, margin) and not cells.has(c):
			cells.append(c)
	return cells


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

## Random walk from the left edge to the right edge, mostly forward, sometimes sideways
## ("wiggle" = chance per step to turn up or down), kept one row away from the map edge.
func _make_path(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var y := rng.randi_range(height / 3, height - 1 - height / 3)
	var x := 0
	var wiggle := float(cfg.get("wiggle", 0.35))
	var last_side := 0
	path.append(Vector2i(x, y))
	while x < width - 1:
		var side := 0
		if rng.randf() < wiggle:
			# Keep turning the same way or start a new turn, never step straight back.
			side = last_side if last_side != 0 else (1 if rng.randf() < 0.5 else -1)
			if y + side < 1 or y + side > height - 2:
				side = -side if last_side == 0 else 0
		if side != 0:
			y += side
		else:
			x += 1
		last_side = side
		path.append(Vector2i(x, y))
	var tiles: Array = cfg.get("tiles", [])
	if not tiles.is_empty():
		for cell in path:
			ground[cell] = pick(rng, tiles)
	if cfg.has("tiles_x"):
		# Directional path pieces: straight along x, straight along y, or a turn.
		for i in path.size():
			var along_x := false
			var along_y := false
			for j in [i - 1, i + 1]:
				if j >= 0 and j < path.size():
					var d: Vector2i = path[j] - path[i]
					along_x = along_x or d.x != 0
					along_y = along_y or d.y != 0
			var key := "tiles_turn" if along_x and along_y else ("tiles_y" if along_y else "tiles_x")
			ground[path[i]] = pick(rng, cfg[key])


func _place_obstacles(cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var margin := int(cfg.get("free_columns", 2))
	var wanted := rng.randi_range(int(cfg.count[0]), int(cfg.count[1]))
	var attempts := 0
	while obstacles.size() < wanted and attempts < wanted * 30:
		attempts += 1
		var cell := Vector2i(rng.randi_range(margin, width - 1 - margin), rng.randi_range(0, height - 1))
		if obstacles.has(cell) or path.has(cell) or _near_obstacle(cell):
			continue
		obstacles[cell] = [pick(rng, cfg.items), rng.randf() < 0.5]
		if not _free_tiles_connected():
			obstacles.erase(cell)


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
	for y in height:
		for x in width:
			if not obstacles.has(Vector2i(x, y)):
				free += 1
				if start.x < 0:
					start = Vector2i(x, y)
	return _reach(start, false) == free and _reach(start, true) == free


func _reach(start: Vector2i, backwards: bool) -> int:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var n: Vector2i = p + dir
			if seen.has(n) or blocked(n):
				continue
			if (can_step(n, p) if backwards else can_step(p, n)):
				seen[n] = true
				queue.append(n)
	return seen.size()


func _make_border(b: Dictionary, rng: RandomNumberGenerator) -> void:
	if b.is_empty():
		return
	var cells: Array = []
	for y in range(-1, height):
		cells.append(Vector2i(-1, y))
	for x in range(0, width):
		cells.append(Vector2i(x, -1))
	cells.sort_custom(func(a, c): return a.x + a.y < c.x + c.y)
	for cell in cells:
		var tile := pick(rng, b.tiles)
		# "deco_tiles" limits scenery to some border tiles (no palm trees standing in the sea).
		var allowed: bool = not b.has("deco_tiles") or b.deco_tiles.has(tile)
		var name := pick(rng, b.deco) if allowed and rng.randf() < float(b.get("deco_chance", 0)) else ""
		border.append([cell, tile, name, rng.randf() < 0.5])
		if b.has("raise"):
			var top := 0
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				top = maxi(top, level(cell + d))
			heights[cell] = top + int(b.raise)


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

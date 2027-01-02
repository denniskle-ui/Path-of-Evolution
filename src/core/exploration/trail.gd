class_name Trail
extends RefCounted
## An endless way through an area: rolled maps (BattleMap) joined end to end into one world. The way
## runs along +x; now and then a map turns it to +y (towards the viewer on the left), and the next one
## turns it back (terrain "trail"). So the maps go down in steps and never meet again.
## At most three maps exist at a time: the previous, the current and the coming one. Both ends of a
## map are deployment pads of the same size, so the joints are flat, open and exactly as wide.
## Path cells are numbered through (`path_at`), also across maps that are already gone.

var area_id := ""
## All cells of the active maps in world coordinates (cells, obstacles, heights, water ...).
var world := BattleMap.new()
## Active maps, oldest first: { "n" (1, 2, ...), "rect", "cells", "first", "last" (path numbers) }.
var segments: Array = []
var _seed := 0
var _path: Array = []
var _base := 0
var _index_of := {}  # Vector2i -> path number
var _heading := Vector2i(1, 0)  # where the way leaves the last map


func _init(area: String, seed_value: int) -> void:
	area_id = area
	_seed = seed_value
	world.climb = int(DB.bal("combat/jump_up", 1))
	world.drop = int(DB.bal("combat/jump_down", 2))


## Rolls the next map and joins it to the end. Returns it with its "layers" (BattleMap.layers_at)
## and its "path" cells; "pads" = the flat areas at its ends; "branch" = { "at", "end" } of a dead end or {}.
func grow() -> Dictionary:
	var n: int = segments[-1].n + 1 if not segments.is_empty() else 1
	var map := BattleMap.for_area(area_id, hash([_seed, "trail", n]), _roll_way(n))
	var offset := Vector2i.ZERO
	if not _path.is_empty():
		offset = _path[-1] + map.enter - map.path[0]
	var layers := map.layers_at(offset)
	var cells := map.path.map(func(c): return c + offset)
	_open_ends(layers.ground, cells, n, map)
	for layer in layers:
		if layer != "deco":
			world.get(layer).merge(layers[layer])
	var first := _base + _path.size()
	for i in cells.size():
		_index_of[cells[i]] = first + i
	_path.append_array(cells)
	var seg := {"n": n, "rect": Rect2i(offset, Vector2i(map.width, map.height)), "cells": layers.cells, "first": first, "last": first + cells.size() - 1}
	segments.append(seg)
	var out := seg.duplicate()
	out["layers"] = layers
	out["path"] = cells
	out["pads"] = [map.pad_left, map.pad_right].map(func(r): return Rect2i(r.position + offset, r.size))
	out["branch"] = {} if map.side_path.is_empty() else {"at": first + map.branch_at, "end": map.side_path[-1] + offset}
	return out


func _roll_way(n: int) -> Dictionary:
	var chance: Dictionary = DB.get_entry("areas", area_id).get("terrain", {}).get("trail", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, "way", n])
	var way := {"enter": _heading}
	if _heading.y != 0:
		_heading = Vector2i(1, 0)
	elif n > 1 and rng.randf() < float(chance.get("turn", 0.0)):
		_heading = Vector2i(0, 1)
	way["leave"] = _heading
	way["wind"] = rng.randf() < float(chance.get("wind", 0.0))
	way["branch"] = rng.randf() < float(chance.get("branch", 0.0))
	return way


## Drops the oldest map.
func shrink() -> void:
	var gone: Dictionary = segments.pop_front()
	for layer in BattleMap.LAYERS:
		if layer != "deco":
			drop_cells(world.get(layer), gone.cells)
	drop_cells(_index_of, gone.cells)
	_path = _path.slice(gone.last + 1 - _base)
	_base = gone.last + 1


static func drop_cells(layer: Dictionary, cells: Dictionary) -> void:
	for c in cells:
		layer.erase(c)


func path_at(i: int) -> Vector2i:
	return _path[clampi(i - _base, 0, _path.size() - 1)]


## Number of a path cell, -1 for all other cells.
func path_index(cell: Vector2i) -> int:
	return int(_index_of.get(cell, -1))


## Where the way leads at a path cell, looking a few cells around: one of BattleMap.DIRS.
func heading_at(i: int) -> Vector2i:
	var d := path_at(i + 3) - path_at(i - 3)
	return Vector2i(0, signi(d.y)) if absi(d.y) > absi(d.x) else Vector2i(1 if d.x >= 0 else -1, 0)


func path_start() -> int:
	return _base


func path_end() -> int:
	return _base + _path.size() - 1


## The path runs on through the joints instead of ending at the edge of its map.
func _open_ends(ground: Dictionary, cells: Array, n: int, map: BattleMap) -> void:
	var cfg: Dictionary = DB.get_entry("areas", area_id).get("terrain", {}).get("path", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, "joint", n])
	for end in [[cells[0], map.enter], [cells[-1], map.leave]]:
		var straight: Array = cfg.get("pieces", {}).get("UL+LR" if end[1].x != 0 else "UR+LL", cfg.get("tiles", []))
		if not straight.is_empty():
			ground[end[0]] = BattleMap.pick(rng, straight)


## Shortest walk from `from` to the nearest cell `accept` says yes to, without `from` itself; [] if
## already there or impossible.
func route(from: Vector2i, accept: Callable) -> Array:
	if accept.call(from):
		return []
	var prev := {from: from}
	var queue: Array[Vector2i] = [from]
	var i := 0
	while i < queue.size():
		var p := queue[i]
		i += 1
		for d in BattleMap.DIRS:
			var n: Vector2i = p + d
			if prev.has(n) or not world.can_step(p, n):
				continue
			prev[n] = p
			if accept.call(n):
				var out := [n]
				while prev[out[0]] != from:
					out.push_front(prev[out[0]])
				return out
			queue.append(n)
	return []


## Piece of the world for one fight: everything within `radius` steps of the path cells `from`..`to`,
## without `closed` cells and without pockets a walker could not leave.
func arena(from: int, to: int, radius: int, closed: Dictionary) -> BattleMap:
	var m := BattleMap.new()
	m.climb = world.climb
	m.drop = world.drop
	for layer in ["obstacles", "heights", "water"]:
		m.set(layer, world.get(layer))
	var box := Rect2i(path_at(from), Vector2i.ONE)
	for i in range(maxi(from, path_start()), mini(to, path_end()) + 1):
		var p := path_at(i)
		box = box.expand(p)
		for dy in range(-radius, radius + 1):
			for dx in range(-radius + absi(dy), radius - absi(dy) + 1):
				var c := p + Vector2i(dx, dy)
				if world.cells.has(c) and not closed.has(c):
					m.cells[c] = true
	m.width = box.size.x + 2 * radius + 1
	m.height = box.size.y + 2 * radius + 1
	var there := m.reachable(path_at(from), false)
	var back := m.reachable(path_at(from), true)
	for c in m.cells.keys():
		if not world.blocked(c) and not (there.has(c) and back.has(c)):
			m.cells.erase(c)
	return m

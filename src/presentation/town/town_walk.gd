class_name TownWalk
extends RefCounted
## Paths through the town: an A* grid of half tiles made from data/town "grid" ("#" = walkable).
## A place of its own like the paddock brings a finer grid that starts elsewhere ("cell", "origin").
## All positions are town tiles (x runs down-right, y down-left, like in battle).

var _cell := 0.5
var _origin := Vector2.ZERO
var _astar := AStarGrid2D.new()
var _cells: Array[Vector2i] = []


func _init(town: Dictionary) -> void:
	var rows: Array = town.grid
	_cell = float(town.get("cell", 0.5))
	if town.has("cell"):
		_origin = Vector2(town.origin[0], town.origin[1])
	_astar.region = Rect2i(0, 0, String(rows[0]).length(), rows.size())
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for y in rows.size():
		for x in String(rows[y]).length():
			var cell := Vector2i(x, y)
			if rows[y][x] == "#":
				_cells.append(cell)
			else:
				_astar.set_point_solid(cell)


func _center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * _cell + _origin


func random_point() -> Vector2:
	return _center(_cells.pick_random())


## The walkable point closest to a tile position.
func nearest(p: Vector2) -> Vector2:
	var here := Vector2i(((p - _origin) / _cell).floor())
	if _astar.is_in_boundsv(here) and not _astar.is_point_solid(here):
		return _center(here)
	var best := _cells[0]
	for c in _cells:
		if _center(c).distance_squared_to(p) < _center(best).distance_squared_to(p):
			best = c
	return _center(best)


## Points to walk along, from the walkable point next to `from` to the one next to `to`.
func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var a := Vector2i(((nearest(from) - _origin) / _cell).floor())
	var b := Vector2i(((nearest(to) - _origin) / _cell).floor())
	for c in _astar.get_id_path(a, b):
		out.append(_center(c))
	return out

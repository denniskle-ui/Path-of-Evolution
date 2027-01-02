class_name HouseGuest
extends TownWalker
## A guest inside a house: likes to stand for a while at a board, counter or table of their own area,
## now and then walks through the house or leaves it.

## Places to stand at, shared by all guests: {"area", "at", "back", "by"} ("by" = who stands there).
var spots: Array[Dictionary] = []
var area := ""
var _spot := {}


func start() -> void:
	_take_spot()
	if _spot.is_empty():
		tile = walk.random_point()
		return
	tile = _spot.at
	_back = _spot.back
	_wait = randf_range(3.0, 12.0)


func _take_spot() -> void:
	var free := spots.filter(func(s): return s.area == area and s.by == null)
	_spot = free.pick_random() if not free.is_empty() else {}
	if not _spot.is_empty():
		_spot.by = self


func _choose_target() -> void:
	if not _spot.is_empty():
		_spot.by = null
		_spot = {}
	var luck := randf()
	_to_door = luck < 0.15
	if _to_door:
		_path = walk.path(tile, Vector2(town.door[0], town.door[1]))
		return
	if luck < 0.75:
		_take_spot()
	_path = walk.path(tile, walk.random_point() if _spot.is_empty() else _spot.at)


func _process(delta: float) -> void:
	var was_walking := not _path.is_empty()
	super._process(delta)
	if was_walking and _path.is_empty() and not _spot.is_empty():
		_back = _spot.back
		_wait = randf_range(6.0, 18.0)

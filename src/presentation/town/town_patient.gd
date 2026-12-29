class_name TownPatient
extends TownWalker
## A member of a beaten team: walks from the edge of the town to the house of healing, stays inside
## until the team is well (GameState.ill_team) and strolls off again. The way follows the clock, so
## it is right even if another tab was open meanwhile.

var _way := PackedVector2Array()
var _length := 0.0
## Tiles behind the one in front.
var lag := 0.0


func set_way(way: PackedVector2Array) -> void:
	_way = way
	for i in range(1, way.size()):
		_length += way[i - 1].distance_to(way[i])
	tile = way[0]


func _process(delta: float) -> void:
	if GameState.ill_team() < 0:
		if _inside > 0.0:
			_inside = 0.0
			_wait = 0.2
		super._process(delta)
		return
	_clock += delta
	var gone := GameState.way_home_done(GameState.ill_team()) * _length - lag
	_inside = 1.0 if gone >= _length - lag else 0.0
	_wait = 0.0
	_path = _way  # shows the walking pictures
	for i in range(1, _way.size()):
		var step := _way[i - 1].distance_to(_way[i])
		if gone <= step or i == _way.size() - 1:
			_face(_way[i] - _way[i - 1])
			tile = _way[i - 1].lerp(_way[i], clampf(gone / maxf(step, 0.001), 0.0, 1.0))
			break
		gone -= step
	_alpha = move_toward(_alpha, 0.0 if _inside > 0.0 else 1.0, delta / FADE_TIME)
	_update()

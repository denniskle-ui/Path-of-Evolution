class_name TownWalker
extends Node2D
## A figure strolling through the town: walks to a random place or door, stands around for a while
## or stays inside the house. Animals keep to the paddock.

const WALK_FRAME := 0.15
const FADE_TIME := 0.35

## "home" entry of data/town and its paths; set before the node enters the tree.
var town: Dictionary
var walk: TownWalk
var sheet: Dictionary
## Tiles per second.
var speed := 1.0
## Set for animals: the area (tiles) they stay in.
var paddock := Rect2()
## Position in tiles.
var tile := Vector2.ZERO
## 0 = day, 1 = evening.
var evening := 0.0

var _sprite := Sprite2D.new()
var _shadow := Sprite2D.new()
var _materials: Array[ShaderMaterial] = []
var _path := PackedVector2Array()
var _to_door := false
var _wait := 0.0
var _inside := 0.0
var _alpha := 1.0
var _clock := randf() * 10.0
var _back := false
var _light := Color.WHITE
var _light_in := 0


func setup(p_town: Dictionary, p_walk: TownWalk, p_sheet: Dictionary, depth_map: Texture2D, shadow: Texture2D) -> void:
	town = p_town
	walk = p_walk
	sheet = p_sheet
	_sprite.texture = load(sheet.get("file", "res://assets/sprites/monsters/%s.png" % sheet.get("sheet", "")))
	if sheet.has("recolor"):
		_sprite.texture = SpriteRecolor.texture(sheet.get("file", ""), _sprite.texture, sheet.get("color_groups", {}), sheet.recolor)
	_sprite.region_enabled = true
	_shadow.texture = shadow
	_shadow.modulate = Color(0, 0, 0, 0.3)
	for s: Sprite2D in [_shadow, _sprite]:
		s.centered = false
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/presentation/town/town_depth.gdshader")
		m.set_shader_parameter("depth_map", depth_map)
		m.set_shader_parameter("map_size", Vector2(town.size[0], town.size[1]))
		s.material = m
		_materials.append(m)
		add_child(s)
	_shadow.offset = -shadow.get_size() / 2.0
	_sprite.offset = Vector2(-float(sheet.cell[0]) / 2.0, 3.0 - float(sheet.get("foot", sheet.cell[1])))
	_wait = randf() * 3.0


func _process(delta: float) -> void:
	_clock += delta
	if _inside > 0.0:
		_inside -= delta
		if _inside <= 0.0:
			_wait = 0.2
	elif _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_choose_target()
	elif _path.is_empty():
		if _to_door:
			_inside = randf_range(4.0, 14.0)
		_wait = randf_range(0.5, 5.0)
	else:
		var step := speed * delta
		var to := _path[0] - tile
		_face(to)
		if to.length() <= step:
			tile = _path[0]
			_path.remove_at(0)
		else:
			tile += to.normalized() * step
	_alpha = move_toward(_alpha, 0.0 if _inside > 0.0 else 1.0, delta / FADE_TIME)
	_update()


func _choose_target() -> void:
	if paddock.has_area():
		_path = PackedVector2Array([paddock.position + Vector2(randf(), randf()) * paddock.size])
		return
	_to_door = randf() < 0.35
	var door: Array = town.doors.pick_random()
	_path = walk.path(tile, Vector2(door[0], door[1]) if _to_door else stroll_target())


## Half of the time a spot on the festival square, so there is always something going on.
func stroll_target() -> Vector2:
	var p := walk.random_point()
	if randf() < 0.5:
		var square: Array = town.square
		for i in 30:
			if p.distance_to(Vector2(square[0], square[1])) <= square[2]:
				break
			p = walk.random_point()
	return p


func _face(d: Vector2) -> void:
	var screen := Vector2(d.x - d.y, d.x + d.y)
	if absf(screen.y) > 0.01:
		_back = screen.y < 0.0
	if absf(screen.x) > 0.01:
		_sprite.flip_h = screen.x < 0.0


func _update() -> void:
	visible = _alpha > 0.0
	if not visible:
		return
	var walking := _inside <= 0.0 and _wait <= 0.0 and not _path.is_empty()
	var row := ("walk" if walking else "idle") + ("_back" if _back else "_front")
	var n := int(sheet.frames.get(row, 1))
	var time := WALK_FRAME if walking else float(sheet.get("idle_time", 0.3))
	var cell := Vector2(float(sheet.cell[0]), float(sheet.cell[1]))
	_sprite.region_rect = Rect2(Vector2(int(_clock / time) % n, maxi(sheet.rows.find(row), 0)) * cell, cell)
	position = TownView.to_map(town, tile).round()
	for m in _materials:
		m.set_shader_parameter("map_pos", position)
		m.set_shader_parameter("depth", tile.x + tile.y)
	_light_in -= 1
	if _light_in <= 0:
		_light_in = 6
		_light = _light_here()
	_sprite.modulate = Color(Color.WHITE.lerp(_light, evening), _alpha)
	_shadow.modulate.a = 0.3 * _alpha


## The same light as in the baked evening picture: blue night plus the warm light of nearby lamps.
func _light_here() -> Color:
	var sum := 0.0
	for l in town.lights:
		var d := (position - Vector2(l[0], l[1])) * Vector2(1, 2)
		sum += pow(maxf(0.0, 1.0 - d.length() / float(l[2])), 1.5) * float(l[3])
	var a: Array = town.evening.ambient
	var w: Array = town.evening.warm
	var s := minf(sum, 1.4) * 1.1
	return Color(a[0] + w[0] * s, a[1] + w[1] * s, a[2] + w[2] * s)

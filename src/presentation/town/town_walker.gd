class_name TownWalker
extends Node2D
## A figure strolling through the town: walks to a random place or door, stands around for a while
## or stays inside the house. Animals keep to the paddock.

const WALK_FRAME := 0.15
const FADE_TIME := 0.35
## Map pixels from the ground to the middle of a bridge.
const BRIDGE_ARCH := 11.0

## "home" entry of data/town and its paths; set before the node enters the tree.
var town: Dictionary
var walk: TownWalk
var sheet: Dictionary
## Tiles per second.
var speed := 1.0
## Set for animals: data/town "paddock"; `walk` is its own grid then. They rest in its "rooms" (sheds
## open to one side) and vanish for a while through its "gates" [in front x, y, inside x, y].
var paddock := {}
## Position in tiles.
var tile := Vector2.ZERO
## 0 = day, 1 = evening.
var evening := 0.0
## Works at one place and never walks.
var stays := false

var _sprite := Sprite2D.new()
var _shadow := Sprite2D.new()
var _materials: Array[ShaderMaterial] = []
var _path := PackedVector2Array()
var _to_door := false
var _gate_front := Vector2.ZERO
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
	if stays:
		_wait = 1.0
	elif _inside > 0.0:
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
	if not paddock.is_empty():
		_choose_in_paddock()
		return
	_to_door = randf() < 0.35
	var door: Array = town.doors.pick_random()
	_path = walk.path(tile, Vector2(door[0], door[1]) if _to_door else stroll_target())


func _choose_in_paddock() -> void:
	var from := tile
	var out := PackedVector2Array()
	if _to_door:  # comes out of the dark first
		from = _gate_front
		out.append(from)
	_to_door = false
	var luck := randf()
	if luck < 0.2:
		var g: Array = paddock.gates.pick_random()
		_gate_front = Vector2(g[0], g[1])
		out.append_array(walk.path(from, _gate_front))
		out.append(_gate_front)
		out.append(Vector2(g[2], g[3]))
		_to_door = true
	elif luck < 0.5:
		var r: Array = paddock.rooms.pick_random()
		out.append_array(walk.path(from, Vector2(lerpf(r[0], r[1], randf()), lerpf(r[2], r[3], randf()))))
	else:
		out.append_array(walk.path(from, walk.random_point()))
	_path = out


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
	position = (TownView.to_map(town, tile) - Vector2(0, _bridge_height() + ground_height(town, tile))).round()
	for m in _materials:
		m.set_shader_parameter("map_pos", position)
		m.set_shader_parameter("depth", tile.x + tile.y)
	_light_in -= 1
	if _light_in <= 0:
		_light_in = 6
		_light = light_at(town, position)
	_sprite.modulate = Color(Color.WHITE.lerp(_light, evening), _alpha)
	_shadow.modulate.a = 0.3 * _alpha


## Upper floors, steps and stairs of a house: "levels" [x0, y0, x1, y1, height at the low end, height at
## the high end, axis along which it changes] (data/houses), in picture pixels.
static func ground_height(place: Dictionary, at: Vector2) -> float:
	for l in place.get("levels", []):
		if at.x >= l[0] and at.x < l[2] and at.y >= l[1] and at.y < l[3]:
			return lerpf(l[4], l[5], inverse_lerp(l[0], l[2], at.x) if l[6] == "x" else inverse_lerp(l[1], l[3], at.y))
	return 0.0


## Arched bridges carry people higher: data/town "bridges" [x, y, half size along x, along y].
func _bridge_height() -> float:
	for b in town.get("bridges", []):
		var d := Vector2((tile.x - b[0]) / b[2], (tile.y - b[1]) / b[3]).abs()
		if d.x < 1.0 and d.y < 1.0:
			var along := d.y if b[3] > b[2] else d.x
			return BRIDGE_ARCH * (1.0 - along * along)
	return 0.0


## The same light as in the baked evening picture: blue night plus the warm light of nearby lamps.
static func light_at(p_town: Dictionary, at: Vector2) -> Color:
	var sum := 0.0
	for l in p_town.lights:
		var d := (at - Vector2(l[0], l[1])) * Vector2(1, 2)
		sum += pow(maxf(0.0, 1.0 - d.length() / float(l[2])), 1.5) * float(l[3])
	var a: Array = p_town.evening.ambient
	var w: Array = p_town.evening.warm
	var s := minf(sum, 1.4) * 1.1
	return Color(a[0] + w[0] * s, a[1] + w[1] * s, a[2] + w[2] * s)

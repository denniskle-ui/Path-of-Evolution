class_name MiniMap
extends Control
## Rough picture of the previous, the current and the coming map of a trail, moving along with the
## team: way, water, trees, waiting groups (red), chests (gold), team (blue). Only reads ExploreView.

const SIZE := Vector2(104, 58)
const CAPTION := 10.0
## Colours of an area without its own (terrain "minimap").
const LAND := Color("#4f7d3f")
const HIGH := Color("#7a9a58")
const WAY := Color("#d9b77a")
const WATER := Color("#4a90c8")
const TREES := Color("#33592f")
const BACK := Color("#14251a")
const GROUP := Color("#ff5a4a")

var view: ExploreView
var _shapes: Array = []  # [map number, texture, top-left in minimap pixels]
var _revision := -1
var _back := BACK


func _ready() -> void:
	size = SIZE
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


## One pixel per column and half a pixel per row, turned like the field.
static func _spot(cell: Vector2) -> Vector2:
	return Vector2(cell.x - cell.y, (cell.x + cell.y) / 2.0)


func _update_shapes() -> void:
	_revision = view.revision
	_shapes = []
	var own: Dictionary = view._terrain.get("minimap", {})
	var land := Color(own.get("land", LAND))
	var high := Color(own.get("high", HIGH))
	var way := Color(own.get("way", WAY))
	var trees := Color(own.get("trees", TREES))
	var water := Color(own.get("water", WATER))
	_back = Color(own.get("back", BACK))
	for s in view.segments:
		var known := {}
		var box := Rect2i(Vector2i(_spot(Vector2(s.path[0])).floor()), Vector2i.ONE)
		for c in s.layers.cells:
			var color := land
			if s.layers.water.has(c):
				color = water
			elif s.layers.obstacles.has(c):
				color = trees
			elif int(s.layers.heights.get(c, 0)) > 0:
				color = high
			var p := Vector2i(_spot(Vector2(c)).floor())
			known[p] = color
			box = box.expand(p)
		for c in s.path:
			known[Vector2i(_spot(Vector2(c)).floor())] = way
		var img := Image.create_empty(box.size.x + 1, box.size.y + 1, false, Image.FORMAT_RGBA8)
		for p in known:
			img.set_pixelv(p - box.position, known[p])
		_shapes.append([s.n, ImageTexture.create_from_image(img), Vector2(box.position)])


func _draw() -> void:
	if view.segments.is_empty():
		return
	if _revision != view.revision:
		_update_shapes()
	draw_rect(Rect2(Vector2.ZERO, size), Color(_back, 0.88))
	var centre := Vector2.ZERO
	var team := view.units.values().filter(func(u): return u.team == "a")
	for u in team:
		centre += _spot(view._unit_tile_pos(u)) / team.size()
	var shift := Vector2(size.x / 2.0, (size.y + CAPTION) / 2.0) - centre
	for s in _shapes:
		draw_texture(s[1], (s[2] + shift).round(), Color(1, 1, 1, 1.0 if s[0] == view.map_number else 0.45))
	for c in view.chests:
		_dot(_spot(Vector2(c)) + shift, 2, Color("#ffd75e"))
	for u in view.units.values():
		if u.team == "b" and u.alive:
			_dot(_spot(Vector2(u.pos)) + shift, 3 if u.boss else 1, GROUP)
	_dot(centre + shift, 3, Color.WHITE)
	_dot(centre + shift, 2, Color("#4a8cff"))
	draw_rect(Rect2(0, 0, size.x, CAPTION), Color("#12182c", 0.9))
	draw_string(get_theme_default_font(), Vector2(0, 8), Loc.t("ui.explore.map", {"n": view.map_number}), HORIZONTAL_ALIGNMENT_CENTER, size.x, 8)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#3a4a7a"), false, 1.0)


func _dot(at: Vector2, radius: int, color: Color) -> void:
	draw_rect(Rect2(at.round() - Vector2(radius, radius) / 2.0, Vector2(radius + 1, radius + 1)), color)

class_name MiniMap
extends Control
## Follow the party, leaving more room ahead. Tap to see the entire loaded trail in place.

const SIZE := Vector2(124, 70)
const INK := Color("#121624")
const GOLD := Color("#ffe4a0")
const BRASS := Color("#c59b5f")
const RED := Color("#ff5852")

var view: ExploreView
var overview := false
var _vignette: Texture2D
var _art := MiniMapArt.new()
var _revision := -1
var _zoom := 0.38
var _shift := Vector2.ZERO
var _ahead := Vector2.ZERO  # where the way leads, on the map; turns smoothly


func _ready() -> void:
	size = SIZE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		overview = not overview
		accept_event()


func _get_tooltip(_at: Vector2) -> String:
	return Loc.t("ui.explore.follow" if overview else "ui.explore.overview")


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if view.segments.is_empty():
		return
	if _revision != view.revision:
		_revision = view.revision
		_art.bake(view)
	if _vignette == null:
		_vignette = _make_vignette()
	var centre := Vector2.ZERO
	var team := view.units.values().filter(func(u): return u.team == "a" and not u.minion)
	if team.is_empty():
		return
	var ahead := Vector2.ZERO
	for u in team:
		centre += _unit_position(u) / team.size()
		ahead += view.ahead_of(u.pos)
	ahead = Vector2((ahead.x - ahead.y) * view.TILE_W, (ahead.x + ahead.y) * view.TILE_H).normalized()
	_ahead = ahead if _ahead == Vector2.ZERO else _ahead.lerp(ahead, 0.06)

	if overview:
		var fit := (size - Vector2(14, 14)) / _art.bounds.size
		_zoom = minf(fit.x, fit.y)
		_shift = size / 2 - _art.bounds.get_center() * _zoom
	else:
		_zoom = 0.38 * size.x / SIZE.x
		_shift = size * (Vector2(0.5, 0.48) - _ahead * Vector2(0.17, 0.22)) - centre * _zoom
	draw_rect(Rect2(Vector2.ZERO, size), _art.back)
	var dest := Rect2(_art.origin * _zoom + _shift, _art.texture.get_size() * _zoom)
	draw_texture_rect(_art.texture, dest, false, Color(1.0, 1.14, 1.19))
	draw_texture_rect(_art.fog, dest, false)
	draw_texture_rect(_vignette, Rect2(Vector2.ZERO, size), false)
	_way()
	_markers()
	_party(centre * _zoom + _shift)
	_frame()


## This fade stays at the edges of the panel while the terrain fog scrolls with the trail.
## Draw both below the route so even a marker on the darkest edge stays legible.
func _make_vignette() -> Texture2D:
	var extent := Vector2i(SIZE / 2)
	var mist := Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	var shade := Color("#0c142a")
	for y in extent.y:
		for x in extent.x:
			var p := ((Vector2(x, y) + Vector2(0.5, 0.5)) / Vector2(extent) * 2 - Vector2.ONE).abs()
			var r := pow(p.x, 3.5) + pow(p.y, 3.5)
			mist.set_pixel(x, y, Color(shade, 0.9 * smoothstep(0.0, 0.96, r)))
	return ImageTexture.create_from_image(mist)


## Interpolate in screen space, so the map also scrolls smoothly up steps.
func _unit_position(u: Dictionary) -> Vector2:
	var t := clampf((view._clock - u.move_t0) / view.MOVE_TIME, 0, 1)
	return view._tile_center(u.from).lerp(view._tile_center(u.pos), t) * MiniMapArt.SCALE


func _point(cell: Vector2i) -> Vector2:
	return view._top(cell) * MiniMapArt.SCALE * _zoom + _shift


func _way() -> void:
	var projection := Transform2D(0, Vector2.ONE * _zoom, 0, _shift)
	for n in _art.paths:
		var path: PackedVector2Array = projection * _art.paths[n]
		draw_polyline(path, Color("#100e21", 0.92), 2.1 if overview else 2.7, true)
		draw_polyline(path, Color("#ffebaf") if n == view.map_number else Color(GOLD, 0.64), 1.0 if overview else 1.35, true)


func _markers() -> void:
	var inside := Rect2(Vector2.ZERO, size).grow(-5 if overview else -7)
	for s in view.segments:
		for uid in s.groups:
			var first: Dictionary = view.units.get(uid, {})
			if not first.has("waiting"):
				continue
			var p := _point(s.groups[uid])
			if inside.has_point(p):
				if overview and not first.boss:
					_dot(p, RED)
				else:
					_enemy(p, first.boss)
	for u in view.units.values():
		if u.team == "b" and u.alive and not u.has("waiting"):
			var p := _unit_position(u) * _zoom + _shift
			if inside.has_point(p):
				if u.boss:
					_enemy(p, true)
				else:
					_dot(p, RED)
	for c in view.chests:
		var p := _point(c)
		if inside.has_point(p):
			if overview:
				_dot(p, GOLD)
			else:
				_chest(p.round())


func _dot(p: Vector2, color: Color) -> void:
	draw_circle(p, 2.35, INK, true, -1, true)
	draw_circle(p, 1.6, color, true, -1, true)


func _party(p: Vector2) -> void:
	var r := 4.5 if overview else 7.0
	if _ahead.length() > 0.3:
		var on := _ahead.normalized()
		var tip := p + on * (r + 5)
		draw_colored_polygon([tip, p + on * (r + 1) + on.orthogonal() * 3, p + on * (r + 1) - on.orthogonal() * 3], Color("#ceffff"))
	draw_circle(p, r, Color("#092646", 0.64), true, -1, true)
	draw_arc(p, r, 0, TAU, 40, Color("#ceffff", 0.88), 0.65, true)
	var up := p - Vector2(0, r * 0.88)
	var right := p + Vector2(r * 0.67, 0)
	var down := p + Vector2(0, r * 0.88)
	var left := p - Vector2(r * 0.67, 0)
	draw_colored_polygon([up, right, down, left], Color("#1482db"))
	draw_colored_polygon([up, right, p, left], Color("#3ceaff"))
	draw_colored_polygon([up, p, left], Color.WHITE)
	draw_colored_polygon([p, down, left], Color("#27bcff"))
	draw_polyline([up, right, down, left, up], INK, 1, true)


func _enemy(p: Vector2, boss: bool) -> void:
	draw_circle(p, 5.3, INK, true, -1, true)
	draw_circle(p, 4.5, Color("#96212e"), true, -1, true)
	draw_arc(p, 4.25, 0, TAU, 32, Color("#ff8071"), 0.8, true)
	var bone := Color("#fff1d9")
	draw_circle(p + Vector2(0, -0.5), 2.85, bone, true, -1, true)
	draw_rect(Rect2(p + Vector2(-1.6, 0.5), Vector2(3.2, 2.4)), bone)
	for side in [-1, 1]:
		draw_circle(p + Vector2(side * 1.25, -0.3), 0.8, INK, true, -1, true)
	if boss:
		var crown := PackedVector2Array([p + Vector2(-5, -8), p + Vector2(-2, -6), p + Vector2(0, -9),
			p + Vector2(2, -6), p + Vector2(5, -8), p + Vector2(4, -4), p + Vector2(-4, -4)])
		draw_colored_polygon(crown, GOLD)
		draw_polyline(crown, INK, 1, true)


func _chest(p: Vector2) -> void:
	draw_rect(Rect2(p - Vector2(6, 5), Vector2(12, 10)), INK)
	draw_rect(Rect2(p - Vector2(5, 4), Vector2(10, 8)), Color("#ffb332"))
	draw_rect(Rect2(p - Vector2(4, 3), Vector2(8, 6)), Color("#9c4c22"))
	draw_rect(Rect2(p - Vector2(5, 1), Vector2(10, 1)), GOLD)
	draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 3)), GOLD)


func _frame() -> void:
	var edge := Rect2(Vector2.ZERO, size)
	draw_rect(edge.grow(-1), INK, false, 2)
	draw_rect(edge.grow(-1.5), BRASS, false, 1)
	var label := Loc.t("ui.explore.map", {"n": view.map_number})
	var width := ceilf(PaperBox.font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x) + 10
	var y := size.y - 14
	draw_colored_polygon([Vector2(1, y), Vector2(width, y), Vector2(width + 6, size.y - 1), Vector2(1, size.y - 1)], INK)
	draw_polyline([Vector2(2, y), Vector2(width, y), Vector2(width + 6, size.y - 1)], BRASS, 0.8, true)
	draw_string(PaperBox.font(), Vector2(6, size.y - 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GOLD)
	for p in [Vector2(2, 2), size - Vector2(2, 2)]:
		var d: Vector2 = (size / 2 - p).sign()
		draw_line(p, p + Vector2(8 * d.x, 0), GOLD, 1.5)
		draw_line(p, p + Vector2(0, 8 * d.y), GOLD, 1.5)
	var lens := Vector2(size.x - 8, 8)
	draw_circle(lens, 5.6, INK, true, -1, true)
	draw_arc(lens, 5.2, 0, TAU, 32, BRASS, 0.7, true)
	draw_line(lens - Vector2(3, 0), lens + Vector2(3, 0), GOLD, 1.2)
	if overview:
		draw_line(lens - Vector2(0, 3), lens + Vector2(0, 3), GOLD, 1.2)

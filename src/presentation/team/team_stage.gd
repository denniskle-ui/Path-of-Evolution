class_name TeamStage
extends Control
## A team in front of the town in the evening: every member on a stone pedestal in the light, with a
## light outline and a name plate. A tap opens the character, the small red minus lets it go, plus
## takes one in. Every team has its own colour and its own part of the town.

signal chosen(c: CharacterData)
signal removed(c: CharacterData)
signal wanted

const HEIGHT := 214.0
const COLORS := ["#b2392f", "#2f6db0", "#3f8a45", "#7d4aa8", "#c07a1f"]
const SCENES := "res://assets/town/team_scenes.png"
const SCENE := Vector2(560, 236)
const FEET := 150.0  # where they stand
const NIGHT := Color("#140f1c")

var _k: Callable
var _color: Color
var _index := 0
var _count := 0
var _open := 0
var _slots := 5
var _width := 0.0
var _left := 0.0
var _scenes: Texture2D = load(SCENES)  # kept, or the drawing loses it


static func color_of(team: int) -> Color:
	return Color(COLORS[team % COLORS.size()])


## A single figure in front of a piece of the town, for the page of a character.
static func niche(figure: Control, team: int, edge: float) -> Control:
	var frame := Control.new()
	frame.custom_minimum_size = figure.custom_minimum_size
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	var scenes: Texture2D = load(SCENES)
	var row := maxi(0, team) % COLORS.size()
	frame.draw.connect(func():
		var inside := Rect2(Vector2.ZERO, frame.size).grow(-edge)
		var wide := SCENE.y * inside.size.x / inside.size.y
		frame.draw_rect(Rect2(Vector2.ZERO, frame.size), color_of(team) if team >= 0 else PaperBox.RIM)
		frame.draw_texture_rect_region(scenes, inside, Rect2((SCENE.x - wide) / 2.0, SCENE.y * row, wide, SCENE.y))
		frame.draw_rect(inside, Color(NIGHT, 0.35)))
	figure.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(figure)
	return frame


## `scaled` turns units of the page into pixels, `fresh` = ids that have just joined.
func setup(team: int, who: Array, fresh: Array, scaled: Callable) -> void:
	_index = team
	_k = scaled
	_color = color_of(team)
	_count = who.size()
	_slots = int(DB.bal("team/slots_max", 5))
	_open = GameState.team_slots()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(_z(440), _z(HEIGHT))
	resized.connect(_place)
	for s in _slots:
		var cell := Button.new()
		cell.flat = true
		cell.focus_mode = Control.FOCUS_NONE
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(cell)
		if s < who.size():
			_member(cell, who[s], fresh.has(who[s].id))
		else:
			cell.disabled = s >= _open or not GameState.team_trip(team).is_empty()
			cell.pressed.connect(func(): wanted.emit())


func _z(v: float) -> int:
	return _k.call(v)


func _member(cell: Button, c: CharacterData, fresh: bool) -> void:
	cell.pressed.connect(func(): chosen.emit(c))
	var figure := FigureSprite.new()
	figure.name = "Figure"
	figure.setup(c)
	figure.feet = 0.0
	figure.zoom = 1.5
	figure.rim = PaperBox.LIGHT
	cell.add_child(figure)
	if fresh:
		figure.position.y = -_z(90)
		create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT).tween_property(figure, "position:y", float(_z(FEET - 98)), 0.55)
		figure.act("attack")
	for line in [["Name", c.display_name, 18, PaperBox.CARD], ["Class", Loc.t("ui.team.class_short", {"class": Loc.name_of("classes", c.active_class_id), "level": c.class_level()}), 14, Color("#f0cf86")]]:
		var l := PaperBox.label(line[1], _z(line[2]), line[3])
		l.name = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		cell.add_child(l)
	if GameState.is_away(c):
		return
	var minus := Button.new()
	minus.name = "Minus"
	minus.flat = true
	minus.focus_mode = Control.FOCUS_NONE
	minus.mouse_filter = Control.MOUSE_FILTER_STOP  # or the tap would open the character as well
	minus.tooltip_text = Loc.t("ui.team.minus")
	minus.pressed.connect(func(): removed.emit(c))
	minus.draw.connect(func():
		var mid := minus.size / 2.0
		var r := float(_z(11.5))
		minus.draw_circle(mid + Vector2(0, _z(1.5)), r + _z(2), Color(0, 0, 0, 0.45))
		minus.draw_circle(mid, r + _z(2), Color("#fff1d8"))
		minus.draw_circle(mid, r, Color("#a82f28") if minus.button_pressed else Color("#d2453a"))
		minus.draw_circle(mid - Vector2(0, r * 0.28), r * 0.62, Color("#e2665a", 0.55))
		minus.draw_rect(Rect2(mid - Vector2(r * 0.52, r * 0.15), Vector2(r * 1.04, r * 0.32)), Color.WHITE))
	cell.add_child(minus)


func _place() -> void:
	_width = minf(size.x / _slots, _z(118))
	_left = (size.x - _width * _slots) / 2.0
	for s in get_child_count():
		var cell: Button = get_child(s)
		cell.position = Vector2(_left + _width * s, 0)
		cell.size = Vector2(_width, size.y)
		if s >= _count:
			continue
		var figure: Control = cell.get_node("Figure")
		figure.size = Vector2(_width, _z(98))
		figure.position = Vector2(0, figure.position.y if figure.position.y < 0 else float(_z(FEET - 98)))
		for line in [["Name", 168, 21], ["Class", 188, 17]]:
			var l: Control = cell.get_node(line[0])
			l.position = Vector2(_z(3), _z(line[1]))
			l.size = Vector2(_width - _z(6), _z(line[2]))
		if cell.has_node("Minus"):
			var minus: Control = cell.get_node("Minus")
			minus.size = Vector2.ONE * _z(40)  # bigger than its picture, for thumbs
			minus.position = Vector2(_width - _z(38), _z(16))
	queue_redraw()


func _draw() -> void:
	var part := Vector2(SCENE.x, SCENE.x * size.y / size.x) if size.x * SCENE.y > size.y * SCENE.x else Vector2(SCENE.y * size.x / size.y, SCENE.y)
	var from := Vector2(0, SCENE.y * (_index % COLORS.size())) + (SCENE - part) / 2.0
	draw_texture_rect_region(_scenes, Rect2(Vector2.ZERO, size), Rect2(from, part))
	# Darker to the top and the bottom, so that figures and names stand out.
	_fade(0, _z(70), Color(NIGHT, 0.55), Color(NIGHT, 0.15))
	_fade(_z(70), _z(FEET - 14), Color(NIGHT, 0.15), Color(NIGHT, 0.6))
	draw_rect(Rect2(0, _z(FEET - 14), size.x, size.y - _z(FEET - 14)), Color("#3a3140"))
	draw_rect(Rect2(0, _z(FEET - 14), size.x, _z(2)), Color("#6d5f72"))
	_fade(_z(FEET - 12), size.y, Color("#3a3140"), Color("#1d1722"))
	for s in _slots:
		_draw_place(s)
	# A border in the colour of the team.
	draw_rect(Rect2(Vector2.ONE * _z(1.5), size - Vector2.ONE * _z(3)), PaperBox.EDGE, false, _z(3))
	draw_rect(Rect2(Vector2.ONE * _z(4), size - Vector2.ONE * _z(8)), Color(_color.lightened(0.15), 0.9), false, maxi(1, _z(1.5)))


func _fade(top: float, bottom: float, a: Color, b: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(size.x, top), Vector2(size.x, bottom), Vector2(0, bottom)]), PackedColorArray([a, a, b, b]))


## Pedestal, light and name plate of one place.
func _draw_place(s: int) -> void:
	var mid := Vector2(_left + _width * (s + 0.5), _z(FEET))
	var half := Vector2(_width * 0.42, _z(13))
	var taken := s < _count
	var open := s < _open
	if taken:
		# Light from above.
		var glow := Color("#ffdf9a", 0.26)
		draw_polygon(PackedVector2Array([Vector2(mid.x - half.x * 0.45, 0), Vector2(mid.x + half.x * 0.45, 0), mid + Vector2(half.x * 0.95, 0), mid - Vector2(half.x * 0.95, 0)]),
			PackedColorArray([Color(glow, 0.03), Color(glow, 0.03), glow, glow]))
	var deep := Vector2(0, _z(9))
	draw_colored_polygon(_round(mid + deep, half), Color("#15101a"))
	draw_rect(Rect2(mid - Vector2(half.x, 0), Vector2(half.x * 2, deep.y)), Color("#15101a"))
	var stone := Color("#a89a94") if taken else Color("#6e6570") if open else Color("#453d49")
	draw_colored_polygon(_round(mid + deep * 0.7, half - Vector2(_z(1.5), _z(1))), stone.darkened(0.42))
	draw_rect(Rect2(mid - Vector2(half.x - _z(1.5), 0), Vector2(half.x * 2 - _z(3), deep.y * 0.7)), stone.darkened(0.42))
	draw_colored_polygon(_round(mid, half), stone.darkened(0.12))
	draw_colored_polygon(_round(mid, half * 0.86), _color.lightened(0.1) if taken else stone.darkened(0.25))
	draw_colored_polygon(_round(mid, half * 0.72), Color("#e9d3a0") if taken else stone)
	if taken:
		draw_colored_polygon(_round(mid, half * 0.5), Color("#241a20", 0.55))  # shadow of the figure
		var plate := Rect2(_left + _width * s + _z(3), _z(167), _width - _z(6), _z(40))
		draw_rect(plate, Color("#140e14", 0.82))
		draw_rect(plate, _color.lightened(0.2), false, maxi(1, _z(1.5)))
	elif open:
		var r := float(_z(17))
		var at := mid - Vector2(0, _z(50))
		draw_circle(at + Vector2(0, _z(2)), r + _z(2), Color(0, 0, 0, 0.45))
		draw_circle(at, r + _z(2), Color("#fff1d8"))
		draw_circle(at, r, Color("#d79a2b"))
		draw_rect(Rect2(at - Vector2(r * 0.55, r * 0.15), Vector2(r * 1.1, r * 0.3)), Color.WHITE)
		draw_rect(Rect2(at - Vector2(r * 0.15, r * 0.55), Vector2(r * 0.3, r * 1.1)), Color.WHITE)
		_caption(s, Loc.t("ui.team.free_place"), Color("#f0cf86"))
	else:
		# A lock: this place comes later.
		var at := mid - Vector2(0, _z(32))
		var w := float(_z(9))
		draw_arc(at - Vector2(0, w * 0.7), w * 0.62, PI, TAU, 12, Color("#8b8090"), _z(3))
		draw_line(at + Vector2(-w * 0.62, -w * 0.7), at + Vector2(-w * 0.62, 0), Color("#8b8090"), _z(3))
		draw_line(at + Vector2(w * 0.62, -w * 0.7), at + Vector2(w * 0.62, 0), Color("#8b8090"), _z(3))
		draw_rect(Rect2(at - Vector2(w, w * 0.3), Vector2(w * 2, w * 1.6)), Color("#8b8090"))
		draw_rect(Rect2(at + Vector2(-w * 0.15, w * 0.1), Vector2(w * 0.3, w * 0.7)), Color("#2a2330"))
		_caption(s, Loc.t("ui.team.later"), Color("#a397a6"))


func _caption(s: int, text: String, color: Color) -> void:
	draw_string(PaperBox.font(), Vector2(_left + _width * s, _z(186)), text, HORIZONTAL_ALIGNMENT_CENTER, _width, _z(16), color)


static func _round(mid: Vector2, half: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 24:
		out.append(mid + Vector2(cos(TAU * i / 24.0) * half.x, sin(TAU * i / 24.0) * half.y))
	return out

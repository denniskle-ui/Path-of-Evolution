class_name FigureSprite
extends Control
## A moving figure for the pages: the character in his class, breathing, with weapon and off-hand item.
## `feet` = where it stands, from the bottom. A `shadow` figure is only black, with a question mark.

const FRAME_TIME := 0.12

var shadow := false
var feet := 0.12
## Part of the sheet's cell that fills the height.
var zoom := 1.0
## The whole figure stays inside the control, whatever its size.
var fit := false
## Colour of a line around the whole figure, weapon included; transparent = none.
var rim := Color.TRANSPARENT:
	set(value):
		rim = value
		if _front == null:
			material = ShaderMaterial.new()
			material.shader = preload("res://src/presentation/sprites/rim.gdshader")
			_front = Control.new()
			_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_front.draw.connect(func():
				_on = _front
				_draw_all()
				_on = self)
			add_child(_front)
			resized.connect(_repaint)
		material.set_shader_parameter("rim", rim)
var _front: Control  # with a rim: the figure itself, this node then only paints the line behind it
var _on: CanvasItem = self  # what the figure is painted on: this node or _front
var _shift := Vector2.ZERO
var _sheet := {}
var _layers: Array = []
var _tex: Texture2D
var _art := {}  # path -> texture of a held item
var _clock := randf() * 2.0
var _act := ""
var _act_at := 0.0
var _frame_key := ""

static var _tops := {}  # sheet file -> first row of the cell that is painted


func setup(c: CharacterData, only_shadow := false) -> void:
	shadow = only_shadow
	_sheet = {} if Appearance.battle_sheet(c).is_empty() else CombatantFactory.from_character(c).msprite
	_layers = Appearance.layers_for(c)
	_tex = null
	if not _sheet.is_empty():
		_tex = load(_sheet.file)
		if _sheet.has("recolor"):
			_tex = SpriteRecolor.texture(_sheet.file, _tex, _sheet.get("color_groups", {}), _sheet.recolor)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_repaint()


## Plays a movement once ("attack", "cast"); sheets without it stay as they are.
func act(anim: String) -> void:
	_act = anim
	_act_at = _clock
	_repaint()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	var now := _now()
	if str(now) != _frame_key:
		_frame_key = str(now)
		_repaint()


## [row, frame] to show.
func _now() -> Array:
	if _sheet.is_empty():
		return ["", 0]
	var frames: Dictionary = _sheet.frames
	if _act != "":
		var row := _act + "_front" if frames.has(_act + "_front") else _act
		var n := int(frames.get(row, 0))
		var f := int((_clock - _act_at) / FRAME_TIME)
		if f < n:
			return [row, f]
		_act = ""
	var idle := "idle_front" if frames.has("idle_front") else "idle"
	return [idle, int(_clock / maxf(0.3, float(_sheet.get("idle_time", 0.3)))) % maxi(1, int(frames.get(idle, 1)))]


func _repaint() -> void:
	queue_redraw()
	if _front != null:
		_front.queue_redraw()


func _draw() -> void:
	if _front == null:
		_draw_all()
		return
	var px := maxf(1.0, size.y * zoom / 74.0)  # about one pixel of the figure
	for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1), Vector2(-0.7, -0.7), Vector2(0.7, -0.7), Vector2(-0.7, 0.7), Vector2(0.7, 0.7)]:
		_shift = d * px
		_draw_figure(Color.WHITE)
	_shift = Vector2.ZERO


func _draw_all() -> void:
	var tint := Color(0.04, 0.03, 0.06) if shadow else Color.WHITE
	_draw_figure(tint)
	if shadow:
		var px := int(size.y * 0.34)
		_on.draw_string(PaperBox.font(), Vector2(0, size.y * (0.76 - feet)), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, px, PaperBox.GOLD)


func _draw_figure(tint: Color) -> void:
	var ground := size.y * (1.0 - feet)
	if _tex == null:
		var side := size.y * 0.95 * zoom
		LayeredSprite.draw_layers(_on, _layers, Rect2(Vector2((size.x - side) / 2.0, ground - side * 0.95) + _shift, Vector2(side, side)), LayeredSprite.DIR_DOWN, 0, Rect2(0, 0, 64, 64), tint)
	else:
		_draw_sheet(ground, tint)


func _draw_sheet(ground: float, tint: Color) -> void:
	var now := _now()
	var cell := Vector2(_sheet.cell[0], _sheet.cell[1])
	var foot := float(_sheet.get("foot", cell.y - 4))
	var s := size.y * (1.0 - feet) / foot * zoom
	if fit:
		s = minf(s, size.y * (0.97 - feet) / maxf(1.0, foot - _top()))
	var rows: Array = _sheet.get("rows", ["idle", "walk", "attack", "death"])
	var dest := Rect2(size.x / 2.0 - cell.x * s / 2.0 + _shift.x, ground - foot * s + _shift.y, cell.x * s, cell.y * s)
	var held := []
	for slot in [["weapon", "grips"], ["offhand", "offgrips"]]:
		var grips: Array = _sheet.get(slot[1], {}).get(now[0], [])
		if _sheet.has(slot[0]) and now[1] < grips.size() and grips[now[1]] != null:
			held.append([_sheet[slot[0]], grips[now[1]]])
	for h in held:
		if String(h[1][3]) == "back":
			_draw_held(h[0], h[1], dest, s, tint)
	_on.draw_texture_rect_region(_tex, dest, Rect2(now[1] * cell.x, maxi(0, rows.find(now[0])) * cell.y, cell.x, cell.y), tint)
	for h in held:
		if String(h[1][3]) != "back":
			_draw_held(h[0], h[1], dest, s, tint)


## Upper edge of the standing figure in its cell.
func _top() -> float:
	if not _tops.has(_sheet.file):
		var img := _tex.get_image()
		var used := Rect2i()
		if img != null:
			if img.is_compressed():
				img.decompress()
			var row := maxi(0, _sheet.get("rows", ["idle"]).find("idle"))
			used = img.get_region(Rect2i(0, row * int(_sheet.cell[1]), int(_sheet.cell[0]), int(_sheet.cell[1]))).get_used_rect()
		_tops[_sheet.file] = float(used.position.y)
	return _tops[_sheet.file]


## Grips as in BattleView: [x, y, angle, layer, face, width %, height %].
func _draw_held(art: Dictionary, grip: Array, dest: Rect2, s: float, tint: Color) -> void:
	var path: String = art.get("sprite", "")
	var at: Array = art.get("grip", [0, 0])
	if grip.size() > 4 and String(grip[4]) == "in":
		path = art.get("back", art.get("drawn", {}).get("sprite", path))
		at = art.get("back_grip", art.get("drawn", {}).get("grip", at))
	if path == "":
		return
	if not _art.has(path):
		_art[path] = load(path) if ResourceLoader.exists(path) else null
	if _art[path] == null:
		return
	var turn := Vector2(BattleView.squash(grip, 5), BattleView.squash(grip, 6))
	_on.draw_set_transform_matrix(Transform2D(deg_to_rad(float(grip[2])), Vector2(s, s), 0.0, dest.position + Vector2(grip[0], grip[1]) * s)
		* Transform2D(0.0, turn, 0.0, Vector2.ZERO) * Transform2D(0.0, -Vector2(float(at[0]) + 0.5, float(at[1]) + 0.5)))
	_on.draw_texture(_art[path], Vector2.ZERO, tint)
	_on.draw_set_transform_matrix(Transform2D.IDENTITY)

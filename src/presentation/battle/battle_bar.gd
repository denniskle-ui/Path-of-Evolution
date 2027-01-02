class_name BattleBar
extends Control
## The controls of a fight on a strip of paper at the bottom, within reach of the thumb. Rare ones wait
## behind the red seal. Lying screens get a short strip without captions beside the order bar.
## Pictures: tools/battle_ui.py.

signal chosen(id: String)

const HEIGHT := 62.0
const SHORT_HEIGHT := 41.0
const SHORT_WIDTH := 50.0  # per button
const ICONS := ["speed", "team", "loot", "auto", "more", "log", "leave", "home"]
const CELL := 40.0
const SHEET: Texture2D = preload("res://assets/ui/battle/icons.png")
const SEAL: Texture2D = preload("res://assets/ui/battle/seal.png")

## Shown from left to right; the last one is the seal.
var items: Array = ["speed", "team", "more"]
var short := false
var _buttons := {}
var _captions := {}
var _lit := {}
var _paper := paper("bar", 26)
var _strip := paper("strip", 16)
var _on := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_on.bg_color = Color("#f6cf62")
	_on.border_color = PaperBox.RIM
	_on.set_border_width_all(2)
	for id in items:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		for state in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.pressed.connect(func(): chosen.emit(id))
		b.button_down.connect(queue_redraw)
		b.button_up.connect(queue_redraw)
		add_child(b)
		_buttons[id] = b
		set_caption(id, Loc.t("ui.battle.bar." + id))
	resized.connect(_place)
	_place()


func set_caption(id: String, text: String) -> void:
	_captions[id] = text
	_buttons[id].tooltip_text = text
	queue_redraw()


## A switch that is on.
func light(id: String, on: bool) -> void:
	_lit[id] = on
	queue_redraw()


func short_width() -> float:
	return SHORT_WIDTH * items.size() + 12


func _place() -> void:
	var w := (size.x - 12) / items.size()
	for i in items.size():
		_buttons[items[i]].position = Vector2(6 + i * w, 0)
		_buttons[items[i]].size = Vector2(w, size.y)
	queue_redraw()


## Style box with one of the papers; `edge` = the part of the picture that is never stretched.
static func paper(file: String, edge: float, margin := 0.0) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = load("res://assets/ui/battle/%s.png" % file)
	box.set_texture_margin_all(edge)
	box.set_content_margin_all(margin)
	return box


static func draw_icon(on: CanvasItem, id: String, centre: Vector2, tint := Color.WHITE) -> void:
	var at := (centre - Vector2(CELL, CELL) / 2).round()
	on.draw_texture_rect_region(SHEET, Rect2(at, Vector2(CELL, CELL)), Rect2(ICONS.find(id) * CELL, 0, CELL, CELL), tint)


func _draw() -> void:
	draw_style_box(_strip if short else _paper, Rect2(Vector2.ZERO, size))
	for id in items:
		var b: Button = _buttons[id]
		var x := b.position.x + b.size.x / 2
		var down := 1.0 if b.button_pressed or b.is_pressed() else 0.0
		var seal: bool = id == items[-1]
		if seal:
			var s := 38.0 if short else 54.0
			draw_texture_rect(SEAL, Rect2((Vector2(x - s / 2, (0.0 if short else -14.0) + down)).round(), Vector2(s, s)), false)
			draw_icon(self, id, Vector2(x, (19.0 if short else 13.0) + down))
		else:
			if _lit.get(id, false):
				draw_style_box(_on, Rect2(b.position + Vector2(6, 4), b.size - Vector2(12, 9)))
			draw_icon(self, id, Vector2(x, (19.0 if short else 24.0) + down))
			if short and id == "speed":
				_text(_captions[id].get_slice(" ", 1), x + 18, 33, 14)
		if not short:
			_text(_captions[id], x, 55, 16, PaperBox.ACCENT if seal else PaperBox.TEXT)


func _text(text: String, x: float, y: float, pixels: int, color := PaperBox.TEXT) -> void:
	var w := PaperBox.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	draw_string(PaperBox.font(), Vector2(roundf(x - w / 2), y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)

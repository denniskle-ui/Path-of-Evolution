class_name TalkWindow
extends Control
## Speech bubble above the person of the house: portrait, name, what they say and what one can do.
## Talking stays in the same window.

signal chosen(action: String)

const ICONS := {"buy": 0, "sell": 1, "talk": 2, "leave": 3, "team": 4, "back": 3, "cook": 5}

## Where the tail points to (in this control), set by the view.
var target := Vector2.ZERO:
	set(v):
		target = v
		_tail_layer.queue_redraw()

var _keeper := ""
var _actions: Array = []
var _line := 0
var _panel := PanelContainer.new()
var _list := VBoxContainer.new()
var _medal := PortraitMedal.new()
var _text: Label
var _tail_layer := Control.new()  # above the window, it opens the window's edge


func setup(keeper: String, actions: Array) -> void:
	_keeper = keeper
	_actions = actions


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := PaperBox.make(8)
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	_list.add_theme_constant_override("separation", 0)
	_panel.add_child(_list)
	_medal.setup(_keeper)
	add_child(_medal)
	_tail_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tail_layer.draw.connect(_draw_tail)
	add_child(_tail_layer)
	var head := MarginContainer.new()
	head.add_theme_constant_override("margin_left", 92)
	head.add_theme_constant_override("margin_top", 4)
	head.add_theme_constant_override("margin_right", 6)
	head.add_theme_constant_override("margin_bottom", 8)
	head.custom_minimum_size.y = 84
	_list.add_child(head)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	head.add_child(texts)
	texts.add_child(PaperBox.label(Loc.t("keeper." + _keeper), 22, PaperBox.ACCENT))
	_text = PaperBox.label("", 19)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(_text)
	for a in _actions + ["leave"]:
		_list.add_child(_row(a))
	_say(0)
	_panel.minimum_size_changed.connect(_layout.call_deferred)
	resized.connect(_layout)
	_layout()
	_layout.call_deferred()


## Next line of the conversation; after the last one it starts again after the greeting.
func next_line() -> void:
	var n := _line + 1
	if Loc.t("keeper.%s.%d" % [_keeper, n]) == "keeper.%s.%d" % [_keeper, n]:
		n = 1
	_say(n)


func _say(n: int) -> void:
	_line = n
	_text.text = Loc.t("keeper.%s.%d" % [_keeper, n])


func _row(action: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size.y = 42
	PaperBox.style_button(b, PaperBox.PAPER, 21, PaperBox.ACCENT if action == "leave" else PaperBox.TEXT)
	b.text = "      " + Loc.t("ui.talk." + action)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func():
		if action == "talk":
			next_line()
		else:
			chosen.emit(action))
	b.draw.connect(func():
		var x := 10.0
		while x < b.size.x - 10:
			b.draw_rect(Rect2(x, 0, 2, 2), Color("#c9a86c"))
			x += 5
		b.draw_texture_rect_region(preload("res://assets/town/dialog_icons.png"), Rect2(10, floorf(b.size.y / 2.0) - 10, 20, 20), Rect2(int(ICONS[action]) * 10, 0, 10, 10))
		if action != "leave":
			for i in 5:
				b.draw_rect(Rect2(b.size.x - 20 + mini(i, 4 - i) * 2, floorf(b.size.y / 2.0) - 5 + i * 2, 2, 2), Color("#a8741a")))
	return b


func _layout() -> void:
	# On a phone lying on its side the window stands beside the person.
	var wide := size.x > size.y * 1.3
	for b in _list.get_children():
		if b is Button:
			b.custom_minimum_size.y = 25 if wide else 42
	_text.add_theme_font_size_override("font_size", 16 if wide else 19)
	_text.get_parent().add_theme_constant_override("separation", -3 if wide else 0)
	var w := minf(size.x - 16, 440) if not wide else minf(size.x * 0.64, 340)
	_panel.custom_minimum_size.x = w
	_panel.reset_size()
	_panel.position = Vector2(size.x - w - 6, 4).round() if wide else Vector2((size.x - w) / 2.0, 10).round()
	_medal.position = _panel.position + Vector2(6, 4)
	_tail_layer.queue_redraw()


## The part of the screen that the window leaves free.
func free_area() -> Rect2:
	if _panel.position.x > 60:
		return Rect2(0, 0, _panel.position.x, size.y)
	var y := _panel.position.y + _panel.size.y
	return Rect2(0, y, size.x, size.y - y)


## The tail of the bubble in steps of two units, from the window's edge towards the person.
func _draw_tail() -> void:
	var side := _panel.position.x > 60
	var edge := _panel.position.x if side else _panel.position.y + _panel.size.y
	var from := _panel.position + Vector2(24, 24)
	var to := _panel.position + _panel.size - Vector2(24, 24)
	var along := clampf(target.y, from.y, to.y) if side else clampf(target.x, from.x, to.x)
	for layer in 2:
		for i in range(-3 * layer, 9 - layer):
			var half := (9 - maxi(i, 0)) * 2.0 - layer * 3.0
			if half > 0.0:
				var r := Rect2(edge - i * 2 - 2, along - half, 2, half * 2) if side else Rect2(along - half, edge + i * 2, half * 2, 2)
				_tail_layer.draw_rect(r, PaperBox.PAPER if layer == 1 else PaperBox.EDGE)

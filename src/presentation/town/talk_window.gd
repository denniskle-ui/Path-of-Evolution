class_name TalkWindow
extends Control
## Speech bubble above the person of the house: portrait, name, what they say and what one can do.
## Talking stays in the same window.

signal chosen(action: String)

const ICONS := {"buy": 0, "sell": 1, "talk": 2, "leave": 3, "team": 4, "back": 3, "cook": 5, "forge": 6, "gems": 7, "book": 8, "potions": 9, "devices": 10, "companions": 11, "extend": 10, "travel": 4}

## Where the tail points to (in this control), set by the view.
var target := Vector2.ZERO:
	set(v):
		target = v
		_tail_layer.queue_redraw()

var _keeper := ""
var _actions: Array = []
var _house := ""
var _rows: Array[Control] = []
var _line := 0
var _panel := PanelContainer.new()
var _list := VBoxContainer.new()
var _medal := PortraitMedal.new()
var _text: Label
var _tail_layer := Control.new()  # above the window, it opens the window's edge


func setup(keeper: String, actions: Array, house := "") -> void:
	_keeper = keeper
	_actions = actions
	_house = house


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
	_start_page()
	_panel.minimum_size_changed.connect(_layout.call_deferred)
	resized.connect(_layout)
	_layout()
	_layout.call_deferred()


## What one can do here, quests first.
func _start_page() -> void:
	var rows := []
	for id in GameState.quests_at(_house) if _house != "" else []:
		rows.append(_row("quest", Loc.t("ui.quest.row", {"name": Loc.name_of("quests", id)}), _show_quest.bind(id)))
	for a in _actions + ["leave"]:
		var at_stall: bool = a == "extend" and DB.get_entry("interiors", _house).get("outside", false)
		rows.append(_row(a, Loc.t("ui.talk.extend_stall") if at_stall else ""))
	_fill(rows)
	_say(0)


func _fill(rows: Array) -> void:
	for b in _rows:
		_list.remove_child(b)
		b.queue_free()
	_rows.assign(rows)
	for b in _rows:
		_list.add_child(b)
	if _panel.is_inside_tree():
		_layout()
		_layout.call_deferred()


func _show_quest(id: String) -> void:
	var active := GameState.quests.status(id) == "active"
	var ready := GameState.quests.is_ready(id, GameState.free_count)
	var text := Loc.desc_of("quests", id)
	if active:
		text += "\n" + "\n".join(QuestView.need_lines(id))
	_text.text = text
	var rows := []
	if ready:
		rows.append(_row("quest", Loc.t("ui.quest.give"), _hand_over.bind(id)))
	elif not active:
		rows.append(_row("quest", Loc.t("ui.quest.take"), func():
			GameState.take_quest(id)
			_start_page()))
	rows.append(_row("back", Loc.t("ui.quest.back"), _start_page))
	_fill(rows)


## What the next stage of the house brings and costs, with a look at it before.
func _show_extend() -> void:
	var cost := GameState.house_cost(_house)
	if cost.is_empty():
		_text.text = Loc.t("ui.house.done")
		_fill([_row("back", Loc.t("ui.quest.back"), _start_page)])
		return
	_text.text = next_stage_text(_house)
	var box := MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		box.add_theme_constant_override("margin_" + side, 10)
	box.add_child(needs(cost))
	var build := _row("extend", Loc.t("ui.house.build"), func():
		if GameState.extend_house(_house):
			chosen.emit("extended"))
	build.disabled = not GameState.can_pay(cost)
	_fill([box, build, _row("book", Loc.t("ui.house.look"), func(): chosen.emit("preview")), _row("back", Loc.t("ui.quest.back"), _start_page)])


static func next_stage_text(house: String) -> String:
	var n := GameState.house_stage(house) + 1
	return Loc.t("ui.house.next", {"n": n, "text": Loc.t("house.%s.%d" % [house, n])}) + ("" if DB.get_entry("interiors", house).get("works", false) else " " + Loc.t("ui.house.later"))


## Pictures with "have/needed", green where there is enough.
static func needs(cost: Dictionary) -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	var parts := [[ShopWindow._coin(), GameState.gold, int(cost.gold), ""]]
	for id in cost.items:
		parts.append([ShopWindow._icon(id), GameState.free_count(id), int(cost.items[id]), Loc.name_of("items", id)])
	for p: Array in parts:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 3)
		if p[3] != "":
			p[0].custom_minimum_size = Vector2(26, 26)
		h.add_child(p[0])
		h.add_child(PaperBox.label(("%d/%d %s" % [mini(p[1], p[2]), p[2], p[3]]).strip_edges(), 18, TeamView.OK if p[1] >= p[2] else PaperPage.BAD))
		flow.add_child(h)
	return flow


func _hand_over(id: String) -> void:
	if not GameState.finish_quest(id):
		return
	_text.text = Loc.t("quests.%s.thanks" % id) + "\n" + QuestView.reward_line(id)
	_actions = _actions + [DB.get_entry("quests", id).action] if DB.get_entry("quests", id).has("action") else _actions
	_fill([_row("back", Loc.t("ui.quest.back"), _start_page)])
	chosen.emit("quest_done")


## Next line of the conversation; after the last one it starts again after the greeting.
func next_line() -> void:
	var n := _line + 1
	if Loc.t("keeper.%s.%d" % [_keeper, n]) == "keeper.%s.%d" % [_keeper, n]:
		n = 1
	_say(n)


func _say(n: int) -> void:
	_line = n
	_text.text = Loc.t("keeper.%s.%d" % [_keeper, n])


func _row(action: String, text := "", tapped := Callable()) -> Button:
	var b := Button.new()
	b.custom_minimum_size.y = 42
	PaperBox.style_button(b, PaperBox.PAPER, 21, PaperBox.ACCENT if action == "leave" else PaperBox.TEXT)
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.get_theme_stylebox(state).content_margin_left = 40  # room for the picture
	b.text = text if text != "" else Loc.t("ui.talk." + action)
	b.clip_text = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func():
		if tapped.is_valid():
			tapped.call()
		elif action == "talk":
			next_line()
		elif action == "extend":
			_show_extend()
		else:
			chosen.emit(action))
	b.draw.connect(func():
		var x := 10.0
		while x < b.size.x - 10:
			b.draw_rect(Rect2(x, 0, 2, 2), Color("#c9a86c"))
			x += 5
		if action == "quest":
			QuestView.draw_mark(b, Vector2(20, floorf(b.size.y / 2.0)), 1.0)
		else:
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

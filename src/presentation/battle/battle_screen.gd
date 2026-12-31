class_name BattleScreen
extends CanvasLayer
## Full-screen battle: the field fills the whole screen (BattleView frames all living units by
## itself), unit icons, controls and the order bar lie on top of it. Replays the event list given
## to play(); a result card closes the fight. Portrait phones also get the last log lines in the
## empty space below the field.

## A battle is wanted right after this one ("Next battle" button or Auto).
signal next_requested
signal closed
## A lost fight has been shown: the team goes home. `now` = the player wants to follow it at once.
signal defeated(now: bool)
## Every replayed event, before it is applied (the hunt tab writes its log from it).
signal event_played(event: Dictionary)

const SPEEDS := [1.0, 2.0, 4.0]
const TOP := 32.0
## Interface pixels the screen should have: across when upright, from top to bottom when lying.
const PORTRAIT_WIDTH := 360.0
const LANDSCAPE_HEIGHT := 250.0
## Share of an upright screen used by the log lines.
const PORTRAIT_LOG := 0.2
const AUTO_PAUSE := 1.6

var view: BattleView
var log_label: RichTextLabel
var _root: Control
var _columns: Array[UnitColumn] = []
var _order_bar: TurnBar
var _auto: CheckButton
var _speed_btn: Button
var _controls: HBoxContainer
var _close_btn: Button
## Text of the button that goes on from the result card.
var next_key := "ui.battle.next"
## The shown fight is lost; the result card then leads to the house of healing.
var lost := false
var _next_btn: Button
var _team: TeamView  # open on top of the fight
var _speed_idx := 0
## Details of the tapped unit.
var _info: Label
var _info_uid := -1
var _result: PanelContainer
var _result_text: RichTextLabel
var _events: Array = []
var _idx := 0
var _pause := 0.0
var _result_lines: Array = []
var _auto_delay := -1.0
var _entered_fullscreen := false


func _init() -> void:
	layer = 10
	hide()


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color("#12182c")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	view = _make_view()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(view)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_label.add_theme_font_size_override("normal_font_size", 7)
	log_label.add_theme_font_size_override("bold_font_size", 7)
	_root.add_child(log_label)
	for team in ["a", "b"]:
		var column := UnitColumn.new()
		column.view = view
		column.team = team
		column.tapped.connect(_show_info)
		_root.add_child(column)
		_columns.append(column)
	_order_bar = TurnBar.new()
	_order_bar.view = view
	_order_bar.tapped.connect(_show_info)
	event_played.connect(_order_bar.on_event)
	_root.add_child(_order_bar)
	_build_controls()
	_build_info()
	_build_result()
	_root.resized.connect(func():
		_layout()
		view.snap_camera())
	# The layer does not inherit the theme of the tabs around it.
	var node := get_parent()
	while node != null and _root.theme == null:
		if node is Control:
			_root.theme = node.theme
		node = node.get_parent()


func _make_view() -> BattleView:
	return BattleView.new()


func _exit_tree() -> void:
	if visible:
		hide()
		_update_scale()


func _build_controls() -> void:
	_close_btn = _button(_root, "×", close)
	_close_btn.add_theme_font_size_override("font_size", 12)
	_close_btn.custom_minimum_size = Vector2(28, 26)
	_close_btn.position = Vector2(3, 2)
	var right := HBoxContainer.new()
	_root.add_child(right)
	_auto = CheckButton.new()
	_auto.text = Loc.t("ui.hunt.auto")
	_auto.tooltip_text = Loc.t("ui.hunt.auto_tooltip")
	right.add_child(_auto)
	_speed_btn = _button(right, Loc.t("ui.hunt.speed", {"n": 1}), _cycle_speed)
	_controls = right
	_button(right, Loc.t("ui.tab.team"), _open_team)
	right.resized.connect(_layout)


## The team can be looked at and changed at any time; the fight waits meanwhile.
func _open_team() -> void:
	_team = TeamView.new()
	_team.overlay = true
	_team.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_team.closed.connect(_close_team)
	_root.add_child(_team)
	view.process_mode = Node.PROCESS_MODE_DISABLED


func _close_team() -> void:
	if _team != null:
		_team.queue_free()
		_team = null
		view.process_mode = Node.PROCESS_MODE_INHERIT


func _panel_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.09, 0.17, 0.9)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(4)
	return box


func _build_info() -> void:
	_info = Label.new()
	_info.add_theme_stylebox_override("normal", _panel_style())
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.hide()
	_root.add_child(_info)


func _build_result() -> void:
	_result = PanelContainer.new()
	_result.add_theme_stylebox_override("panel", _panel_style())
	_result.hide()
	_root.add_child(_result)
	var box := VBoxContainer.new()
	_result.add_child(box)
	_result_text = RichTextLabel.new()
	_result_text.bbcode_enabled = true
	_result_text.custom_minimum_size = Vector2(200, 80)
	box.add_child(_result_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_next_btn = _button(row, "", _go_on)
	_button(row, Loc.t("ui.battle.close"), close)


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _go_on() -> void:
	if lost:
		close()
		defeated.emit(true)
	else:
		next_requested.emit()


## Places the overlays and tells the camera which part of the field stays free.
func _layout() -> void:
	if not visible:
		return
	var s := _root.size
	var portrait := s.y > s.x
	var log_height := s.y * PORTRAIT_LOG if portrait else 0.0
	var bar_top := s.y - TurnBar.HEIGHT
	_controls.position = Vector2(s.x - _controls.size.x - 3, 2)
	view.cast_bounds = Rect2(36, 4, _controls.position.x - 40, EnemyCast.HEIGHT)
	if view.cast_bounds.size.x < EnemyCast.MIN_WIDTH:
		view.cast_bounds = Rect2(36, TOP, s.x - 72, EnemyCast.HEIGHT)
	_order_bar.position = Vector2(0, bar_top)
	_order_bar.size = Vector2(s.x, TurnBar.HEIGHT)
	log_label.visible = portrait
	log_label.position = Vector2(4, bar_top - log_height)
	log_label.size = Vector2(s.x - 8, log_height - 2)
	for i in 2:
		_columns[i].size = Vector2(UnitColumn.WIDTH, bar_top - log_height - TOP - 2)
		_columns[i].position = Vector2(2 if i == 0 else s.x - UnitColumn.WIDTH - 2, TOP)
	_info.position = Vector2(UnitColumn.WIDTH + 6, TOP)
	view.inset_begin = Vector2(UnitColumn.WIDTH + 4, TOP if portrait else 4.0)
	view.inset_end = Vector2(UnitColumn.WIDTH + 4, TurnBar.HEIGHT + log_height + 4)
	_place_result()


func _place_result() -> void:
	_result.reset_size()
	_result.position = ((_root.size - _result.size) / 2.0).round()


## Keep battle icons on whole screen pixels while the viewport fills the window.
## Restore the normal UI scale when returning to the tabs.
func _update_scale() -> void:
	var win := get_tree().root
	if not visible:
		win.content_scale_factor = 1.0
		return
	var s := Vector2(win.size)
	var pixels := maxf(1.0, roundf(s.x / PORTRAIT_WIDTH) if s.y > s.x else floorf(s.y / LANDSCAPE_HEIGHT))
	var base := Vector2(win.content_scale_size)
	win.content_scale_factor = pixels / minf(s.x / base.x, s.y / base.y)


func is_replaying() -> bool:
	return _idx < _events.size()


## Shows a fight from its first event; `result_lines` (BBCode) fill the card at the end.
func play(area_id: String, events: Array, header: String, result_lines: Array) -> void:
	if not visible:
		_open()
	_events = events
	_result_lines = result_lines
	_result.hide()
	_auto_delay = -1.0
	_order_bar.reset()
	_show_info(-1)
	view.area_id = area_id
	_layout()
	view.setup(events[0])
	_idx = 1
	_pause = 0.3
	log_label.clear()
	log_label.append_text(header + "\n")


func _open() -> void:
	show()
	# Mobile browsers: hide the address bar too. The installed app fills the screen anyway.
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		_entered_fullscreen = DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN
		if _entered_fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	get_tree().root.size_changed.connect(_update_scale)
	_update_scale()


## Leaving early is fine: the fight is already decided, the rest only goes to the log.
func close() -> void:
	if lost and is_replaying():
		defeated.emit(false)
	while is_replaying():
		var e: Dictionary = _events[_idx]
		_idx += 1
		event_played.emit(e)
	_auto_delay = -1.0
	_auto.button_pressed = false
	hide()
	get_tree().root.size_changed.disconnect(_update_scale)
	_update_scale()
	if _entered_fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		_entered_fullscreen = false
	closed.emit()


func _cycle_speed() -> void:
	_speed_idx = (_speed_idx + 1) % SPEEDS.size()
	_speed_btn.text = Loc.t("ui.hunt.speed", {"n": int(SPEEDS[_speed_idx])})
	view.time_scale = SPEEDS[_speed_idx]


func _process(delta: float) -> void:
	if not visible or _team != null:
		return
	if is_replaying():
		_pause -= delta * SPEEDS[_speed_idx]
		while _pause <= 0.0 and is_replaying():
			var e: Dictionary = _events[_idx]
			_idx += 1
			event_played.emit(e)
			_pause += view.apply_event(e)
			if e.type == "battle_end":
				_show_info(-1)
		if not is_replaying():
			_finish()
	elif _auto.button_pressed and not lost:
		if _auto_delay < 0.0:
			_auto_delay = AUTO_PAUSE
		_auto_delay -= delta * SPEEDS[_speed_idx]
		if _auto_delay < 0.0:
			next_requested.emit()
	else:
		_auto_delay = -1.0
	if _info.visible:
		_update_info()


func _finish() -> void:
	_result_text.text = "\n".join(_result_lines)
	_next_btn.text = Loc.t("ui.recovery.go" if lost else next_key)
	_result.show()
	if lost:
		defeated.emit(false)
	_place_result()


## Tapping the same unit again (or an empty spot) closes the details.
func _show_info(uid: int) -> void:
	_info_uid = -1 if uid == _info_uid else uid
	_order_bar.selected = _info_uid
	for column in _columns:
		column.selected = _info_uid
	_update_info()


func _update_info() -> void:
	_info.visible = view.units.has(_info_uid)
	if not _info.visible:
		return
	var u: Dictionary = view.units[_info_uid]
	var lines: Array[String] = [u.name, Loc.t("ui.hunt.info_hp", {"hp": u.hp, "max": u.max_hp})]
	var order := _order_bar.detail(_info_uid)
	if order != "":
		lines.append(order)
	if u.element != "neutral":
		lines.append(Loc.t("ui.hunt.info_element", {"element": Loc.t("element." + u.element)}))
	if u.casting != "":
		lines.append(Loc.t("ui.hunt.info_casting", {"skill": u.casting}))
	if u.alive:
		if u.team == "a" and not view.cast.tiles.is_empty():
			lines.append(Loc.t("battle.seeks_cover") if view.in_danger(u) else Loc.t("battle.outside"))
		for s in u.statuses:
			lines.append(Loc.name_of("status", s))
	_info.text = "\n".join(lines)
	_info.reset_size()

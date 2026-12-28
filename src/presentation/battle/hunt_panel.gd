extends VBoxContainer
## "Hunt" tab: choose an area, start a battle, watch the replay, auto-repeat or run 10 fights instantly.

const SPEEDS := [1.0, 2.0, 4.0]

var _area: OptionButton
var _start: Button
var _auto: CheckButton
var _speed_btn: Button
var _instant: Button
var _view: BattleView
var _log: RichTextLabel
var _speed_idx := 0
var _events: Array = []
var _idx := 0
var _pause := 0.0
var _messages: Array = []
var _auto_delay := -1.0
var _row: BoxContainer
var _stage: HBoxContainer
var _columns: Array[UnitColumn] = []
## Details of the tapped unit, laid over the battlefield.
var _info: Label
var _info_uid := -1


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	var bar := HBoxContainer.new()
	add_child(bar)
	_area = OptionButton.new()
	for a in DataRegistry.get_all("areas"):
		_area.add_item(Loc.t("ui.hunt.area", {"name": Loc.name_of("areas", a.id), "min": int(a.level_range[0]), "max": int(a.level_range[1])}))
		_area.set_item_metadata(_area.item_count - 1, a.id)
		if a.id == GameState.area_id:
			_area.select(_area.item_count - 1)
	_area.item_selected.connect(_on_area_selected)
	bar.add_child(_area)
	_start = _button(bar, Loc.t("ui.hunt.start"), _start_battle)
	_auto = CheckButton.new()
	_auto.text = Loc.t("ui.hunt.auto")
	_auto.tooltip_text = Loc.t("ui.hunt.auto_tooltip")
	bar.add_child(_auto)
	_speed_btn = _button(bar, Loc.t("ui.hunt.speed", {"n": 1}), _cycle_speed)
	_instant = _button(bar, Loc.t("ui.hunt.instant"), _run_instant)

	# Side by side in landscape, log below the map in portrait (phones).
	var row := BoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(row)
	_row = row
	# The battlefield between the team's icons (left) and the monsters' (right).
	var stage := HBoxContainer.new()
	stage.add_theme_constant_override("separation", 2)
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 2.4
	row.add_child(stage)
	_stage = stage
	_view = BattleView.new()
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_add_column("a")
	stage.add_child(_view)
	_add_column("b")
	_info = Label.new()
	_info.position = Vector2(3, 3)
	_info.add_theme_font_size_override("font_size", 8)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.09, 0.17, 0.85)
	box.set_content_margin_all(3)
	_info.add_theme_stylebox_override("normal", box)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.hide()
	_view.add_child(_info)
	_view.map_changed.connect(_update_orientation)
	_log = RichTextLabel.new()
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.bbcode_enabled = true
	_log.add_theme_font_size_override("normal_font_size", 7)
	_log.add_theme_font_size_override("bold_font_size", 7)
	row.add_child(_log)
	_log.append_text(Loc.t("ui.hunt.intro") + "\n")
	var order_bar := TurnBar.new()
	order_bar.view = _view
	add_child(order_bar)
	resized.connect(_update_orientation)
	_update_orientation()


func _add_column(team: String) -> void:
	var column := UnitColumn.new()
	column.view = _view
	column.team = team
	column.tapped.connect(_show_info)
	_stage.add_child(column)
	_columns.append(column)


## Tapping the same unit again (or an empty spot) closes the details.
func _show_info(uid: int) -> void:
	_info_uid = -1 if uid == _info_uid else uid
	for column in _columns:
		column.selected = _info_uid
	_update_info()


func _update_info() -> void:
	_info.visible = _view.units.has(_info_uid)
	if not _info.visible:
		return
	var u: Dictionary = _view.units[_info_uid]
	var lines: Array[String] = [u.name, Loc.t("ui.hunt.info_hp", {"hp": u.hp, "max": u.max_hp})]
	if u.element != "neutral":
		lines.append(Loc.t("ui.hunt.info_element", {"element": Loc.t("element." + u.element)}))
	if u.casting != "":
		lines.append(Loc.t("ui.hunt.info_casting", {"skill": u.casting}))
	for s in u.statuses:
		lines.append(Loc.name_of("status", s))
	_info.text = "\n".join(lines)
	_info.reset_size()


func _update_orientation() -> void:
	var portrait := size.y > size.x
	_row.vertical = portrait
	_view.base_zoom = 2.0 if portrait and size.x >= 300.0 else 1.0
	# Portrait: the map gets the height it needs (at most 75 %), the log the rest.
	_stage.size_flags_vertical = Control.SIZE_FILL if portrait else Control.SIZE_EXPAND_FILL
	_view.custom_minimum_size = Vector2(160, minf(_view.preferred_height(), size.y * 0.75) if portrait else 120.0)
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _on_area_selected(index: int) -> void:
	GameState.area_id = _area.get_item_metadata(index)
	GameState.save_game()


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _cycle_speed() -> void:
	_speed_idx = (_speed_idx + 1) % SPEEDS.size()
	_speed_btn.text = Loc.t("ui.hunt.speed", {"n": int(SPEEDS[_speed_idx])})
	_view.time_scale = SPEEDS[_speed_idx]


func _replaying() -> bool:
	return _idx < _events.size()


func _start_battle() -> void:
	if _replaying():
		return
	var result := GameState.run_battle()
	var battle_log: BattleLog = result.log
	_events = battle_log.events
	_messages = result.messages
	_view.area_id = GameState.area_id
	_show_info(-1)
	_view.setup(_events[0])
	_idx = 1
	_pause = 0.3
	_log.clear()
	_log.append_text(Loc.t("log.battle_header", {"n": GameState.battle_counter, "area": Loc.name_of("areas", GameState.area_id)}) + "\n")


func _process(delta: float) -> void:
	if _info.visible:
		_update_info()
	if _replaying():
		_pause -= delta * SPEEDS[_speed_idx]
		while _pause <= 0.0 and _replaying():
			var e: Dictionary = _events[_idx]
			_idx += 1
			_log_event(e)
			_pause += _view.apply_event(e)
		if not _replaying():
			_finish()
	elif _auto_delay >= 0.0:
		_auto_delay -= delta * SPEEDS[_speed_idx]
		if _auto_delay < 0.0:
			if _auto.button_pressed:
				_start_battle()


func _finish() -> void:
	for m in _messages:
		_log.append_text(_format_message(m) + "\n")
	_auto_delay = 1.2 if _auto.button_pressed else -1.0


## Messages are Loc.msg dictionaries; the key decides the colour.
func _format_message(m: Dictionary) -> String:
	var text := Loc.format_msg(m)
	match m.get("key", ""):
		"msg.learned", "msg.fused":
			return "[color=#ffd75e]%s[/color]" % text
		"msg.loot", "msg.stolen":
			return "[color=#9fe07f]%s[/color]" % text
	return text


func _name(uid: int) -> String:
	return _view.units[uid].name if _view.units.has(uid) else "?"


func _log_event(e: Dictionary) -> void:
	match e.type:
		"action":
			if e.get("repeat", false):
				return
			_log.append_text(Loc.t("log.action", {"unit": _name(e.uid), "skill": e.skill_name}) + "\n")
		"status":
			_log.append_text(Loc.t("log.status", {"unit": _name(e.uid), "status": Loc.name_of("status", e.status)}) + "\n")
		"heal":
			_log.append_text(Loc.t("log.heal", {"unit": _name(e.uid), "amount": e.amount}) + "\n")
		"damage":
			if e.get("status", "") == "poison":
				_log.append_text(Loc.t("log.poison", {"unit": _name(e.uid), "amount": e.amount}) + "\n")
				return
			var extra := ""
			if e.crit:
				extra += Loc.t("log.crit")
			if e.element_mult > 1.0:
				extra += Loc.t("log.effective")
			elif e.element_mult < 1.0:
				extra += Loc.t("log.resisted")
			_log.append_text(Loc.t("log.damage", {"unit": _name(e.uid), "amount": e.amount, "extra": extra}) + "\n")
		"miss":
			_log.append_text(Loc.t("log.miss", {"unit": _name(e.uid)}) + "\n")
		"windup":
			_log.append_text(Loc.t("log.windup", {"unit": _name(e.uid), "skill": e.skill_name}) + "\n")
		"interrupt":
			_log.append_text(Loc.t("log.interrupt", {"unit": _name(e.uid), "skill": e.skill_name}) + "\n")
		"trap":
			_log.append_text(Loc.t("log.trap", {"unit": _name(e.uid), "skill": e.skill_name}) + "\n")
		"steal":
			_log.append_text(Loc.t("log.steal", {"unit": _name(e.uid), "target": _name(e.from)}) + "\n")
		"defeat":
			_log.append_text("   [color=#aaaaaa]%s[/color]\n" % Loc.t("log.defeat", {"unit": _name(e.uid)}))


func _run_instant() -> void:
	if _replaying():
		return
	var wins := 0
	var notable := []
	var last: BattleLog
	for i in 10:
		var r := GameState.run_battle()
		last = r.log
		if last.winner == "a":
			wins += 1
		for m in r.messages:
			if not (m.key in ["msg.victory", "msg.defeat", "msg.draw", "msg.xp"]):
				notable.append(m)
	_show_info(-1)
	_view.area_id = GameState.area_id
	_view.setup(last.events[0])
	_view.skip_fx = true
	for e in last.events:
		_view.apply_event(e)
	_view.skip_fx = false
	_view.clear_fx()
	_log.clear()
	_log.append_text(Loc.t("log.instant_summary", {"wins": wins, "losses": 10 - wins}) + "\n")
	for m in notable:
		_log.append_text(_format_message(m) + "\n")

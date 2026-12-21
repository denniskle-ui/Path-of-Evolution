extends VBoxContainer
## "Jagd" tab: choose an area, start a battle, watch the replay, auto-repeat or run 10 fights instantly.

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


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	var bar := HBoxContainer.new()
	add_child(bar)
	_area = OptionButton.new()
	for a in DataRegistry.get_all("areas"):
		_area.add_item("%s (Lv %d-%d)" % [a.name, int(a.level_range[0]), int(a.level_range[1])])
		_area.set_item_metadata(_area.item_count - 1, a.id)
		if a.id == GameState.area_id:
			_area.select(_area.item_count - 1)
	_area.item_selected.connect(_on_area_selected)
	bar.add_child(_area)
	_start = _button(bar, "Kampf starten", _start_battle)
	_auto = CheckButton.new()
	_auto.text = "Auto"
	_auto.tooltip_text = "Startet nach jedem Kampf automatisch den nächsten."
	bar.add_child(_auto)
	_speed_btn = _button(bar, "Tempo 1x", _cycle_speed)
	_instant = _button(bar, "10 Kämpfe sofort", _run_instant)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(row)
	_view = BattleView.new()
	_view.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_view)
	_log = RichTextLabel.new()
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.bbcode_enabled = true
	_log.add_theme_font_size_override("normal_font_size", 7)
	_log.add_theme_font_size_override("bold_font_size", 7)
	row.add_child(_log)
	_log.append_text("Wähle ein Gebiet und starte einen Kampf.\nIm Tab [b]Team[/b] stellst du Klassen, Waffen und Slots ein.\n")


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
	_speed_btn.text = "Tempo %dx" % int(SPEEDS[_speed_idx])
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
	_view.setup(_events[0])
	_idx = 1
	_pause = 0.3
	_log.clear()
	_log.append_text("[b]Kampf %d[/b] in %s\n" % [GameState.battle_counter, DataRegistry.get_entry("areas", GameState.area_id).name])


func _process(delta: float) -> void:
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


func _format_message(m: String) -> String:
	if m.contains("gelernt") or m.contains("→"):
		return "[color=#ffd75e]%s[/color]" % m
	if m.begins_with("Beute"):
		return "[color=#9fe07f]%s[/color]" % m
	return m


func _name(uid: int) -> String:
	return _view.units[uid].name if _view.units.has(uid) else "?"


func _log_event(e: Dictionary) -> void:
	match e.type:
		"action":
			_log.append_text("%s: %s\n" % [_name(e.uid), e.skill_name])
		"damage":
			var extra := ""
			if e.crit:
				extra += " Kritisch!"
			if e.element_mult > 1.0:
				extra += " Effektiv!"
			elif e.element_mult < 1.0:
				extra += " Resistent."
			_log.append_text("   → %s −%d LP%s\n" % [_name(e.uid), e.amount, extra])
		"miss":
			_log.append_text("   → %s weicht aus\n" % _name(e.uid))
		"defeat":
			_log.append_text("   [color=#aaaaaa]%s besiegt[/color]\n" % _name(e.uid))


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
			if not (m.begins_with("Sieg") or m.begins_with("+") or m.begins_with("Niederlage") or m.begins_with("Unentschieden")):
				notable.append(m)
	_view.area_id = GameState.area_id
	_view.setup(last.events[0])
	_view.skip_fx = true
	for e in last.events:
		_view.apply_event(e)
	_view.skip_fx = false
	_view.clear_fx()
	_log.clear()
	_log.append_text("[b]10 Kämpfe sofort:[/b] %d Siege, %d Niederlagen/Unentschieden\n" % [wins, 10 - wins])
	for m in notable:
		_log.append_text(_format_message(m) + "\n")

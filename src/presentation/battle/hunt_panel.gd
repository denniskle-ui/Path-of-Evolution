class_name HuntPanel
extends PaperPage
## "Hunt" page: choose an area, start a battle (shown full-screen by BattleScreen) or run 10 fights
## instantly. Areas with "explore" (data/areas) are walked without a break instead (ExploreScreen).
## Keeps the log of the last fight or map.

## Show the beaten team in the town.
signal home_requested

var _log: RichTextLabel
var _battle: BattleScreen
var _explore: ExploreScreen
var _screen: BattleScreen  # the one in use
var _start_btn: Button
var _instant_btn: Button
var _recovery: Label


func _ready() -> void:
	_log = RichTextLabel.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.bbcode_enabled = true
	_log.append_text(Loc.t("ui.hunt.intro") + "\n")
	super()
	_battle = BattleScreen.new()
	_battle.next_requested.connect(_start_battle)
	_explore = ExploreScreen.new()
	_explore.next_requested.connect(_start_exploring)
	_explore.stretch_requested.connect(_next_stretch)
	for screen in [_battle, _explore]:
		screen.event_played.connect(_log_event)
		screen.defeated.connect(_on_defeated)
		screen.closed.connect(_on_home)
		add_child(screen)
	_screen = _battle


## The log outlives the page around it.
func _rebuild() -> void:
	if _log.get_parent() != null:
		_log.get_parent().remove_child(_log)
	super()


func _exit_tree() -> void:
	if _log.get_parent() == null:
		_log.queue_free()


func _build() -> void:
	label(_box, Loc.t("ui.hunt.choose"), 26, PaperBox.ACCENT)
	var parts: BoxContainer = HBoxContainer.new() if wide() else VBoxContainer.new()
	parts.add_theme_constant_override("separation", z(8))
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.add_child(parts)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.7
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parts.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", z(7))
	scroll.add_child(list)
	var areas: Array = DataRegistry.get_all("areas").duplicate()
	areas.sort_custom(func(a, b): return a.level_range[0] < b.level_range[0])
	for a in areas:
		_area_card(list, a)
	var lower := VBoxContainer.new()
	lower.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lower.add_theme_constant_override("separation", z(7))
	parts.add_child(lower)
	_recovery = label(lower, "", 19, PaperBox.ACCENT)
	var row := row_in(lower, 8)
	_start_btn = button(row, Loc.t("ui.explore.start") if _explores() else Loc.t("ui.hunt.start"), _start, 25, true)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.size_flags_stretch_ratio = 1.6
	_start_btn.custom_minimum_size.y = z(60)
	_instant_btn = button(row, Loc.t("ui.hunt.instant"), _run_instant, 19)
	_instant_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var field := PanelContainer.new()
	field.add_theme_stylebox_override("panel", _flat(Color("#2b2118"), 8))
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lower.add_child(field)
	for key in ["normal_font", "bold_font"]:
		_log.add_theme_font_override(key, PaperBox.font())
		_log.add_theme_font_size_override(key + "_size", z(17))
	field.add_child(_log)


## An area with its levels, its element and its boss; a tap chooses it.
func _area_card(list: Control, a: Dictionary) -> void:
	var chosen: bool = a.id == GameState.area_id
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _flat(Color("#f3d77f") if chosen else PaperBox.CARD, 8))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(card)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(texts)
	var head := row_in(texts, 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label(head, Loc.name_of("areas", a.id), 22).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(PaperBox.label(Loc.t("ui.hunt.levels", {"min": int(a.level_range[0]), "max": int(a.level_range[1])}), z(18), PaperBox.SOFT))
	if a.has("boss"):
		var won := GameState.known_monsters.has(a.boss.monster)
		label(texts, Loc.t("ui.hunt.boss_beaten" if won else "ui.hunt.boss", {"boss": Loc.name_of("monsters", a.boss.monster), "map": int(a.boss.map), "level": int(a.boss.level)}), 17, PaperBox.SOFT if won else PaperBox.ACCENT)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(func():
		GameState.area_id = a.id
		GameState.save_game()
		_queue())
	card.add_child(b)


## A beaten team cannot set out until it is well again.
func _process(_delta: float) -> void:
	if not is_instance_valid(_start_btn) or not is_visible_in_tree():
		return
	var ill := GameState.is_recovering()
	_start_btn.disabled = ill or GameState.members().is_empty()
	_instant_btn.disabled = _start_btn.disabled
	_recovery.visible = ill
	if ill:
		_recovery.text = GameState.recovery_text()


## The screen has been left: the team is back and what was changed on the way counts.
func _on_home() -> void:
	for message in GameState.come_home():
		_log.append_text("[color=#ffd75e]%s[/color]\n" % message)


func _on_defeated(now: bool) -> void:
	if now:
		home_requested.emit()
	else:
		GameState.send_home()


func _explores() -> bool:
	return DataRegistry.get_entry("areas", GameState.area_id).has("explore")


func _start() -> void:
	if GameState.is_recovering():
		return
	if _explores():
		_start_exploring()
	else:
		_start_battle()


func _start_battle() -> void:
	if _screen.is_replaying():
		return
	_screen = _battle
	if not GameState.is_away():
		GameState.set_out()
	var result := GameState.run_battle()
	var battle_log: BattleLog = result.log
	var header := Loc.t("log.battle_header", {"n": GameState.battle_counter, "area": Loc.name_of("areas", GameState.area_id)})
	var lines: Array = result.messages.map(_format_message)
	_log.clear()
	_log.append_text(header + "\n")
	_battle.lost = battle_log.winner == "b"
	if _battle.lost:
		GameState.send_home()
		lines.append(Loc.t("ui.recovery.home"))
	_battle.play(GameState.area_id, battle_log.events, header, lines)


func _start_exploring() -> void:
	if _screen.is_replaying():
		return
	_screen = _explore
	_explore.lost = false
	var events := GameState.start_expedition()
	_log.clear()
	_explore.play(GameState.area_id, events, _map_title(1), [])


## The way ahead is worked out piece by piece, always one encounter in advance.
func _next_stretch() -> void:
	var events := GameState.next_stretch()
	var trip := GameState.expedition
	_explore.lost = GameState.is_recovering()
	_explore.append(events, trip.over, [Loc.t("ui.recovery.home" if _explore.lost else "msg.draw"), Loc.t("ui.explore.summary", {"n": trip.map_number, "wins": trip.fights_won})])


func _map_title(n: int) -> String:
	return "[b]%s: %s[/b]" % [Loc.name_of("areas", GameState.area_id), Loc.t("ui.explore.map", {"n": n})]


## One line for the log of this tab and the one on the battle screen.
func _write(line: String) -> void:
	_log.append_text(line + "\n")
	_screen.log_label.append_text(line + "\n")


## Messages are Loc.msg dictionaries; the key decides the colour.
func _format_message(m: Dictionary) -> String:
	var text := Loc.format_msg(m)
	match m.get("key", ""):
		"msg.learned", "msg.fused", "msg.chest", "msg.quest_found", "msg.boss_first":
			return "[color=#ffd75e]%s[/color]" % text
		"msg.loot", "msg.stolen":
			return "[color=#9fe07f]%s[/color]" % text
	return text


func _name(uid: int) -> String:
	return _screen.view.units[uid].name if _screen.view.units.has(uid) else "?"


func _log_event(e: Dictionary) -> void:
	match e.type:
		"map_enter":
			# Old lines go, or an endless walk would fill the memory.
			_log.clear()
			_screen.log_label.clear()
			_write(_map_title(e.n))
			var boss: String = DataRegistry.get_entry("areas", GameState.area_id).get("boss", {}).get("monster", "")
			if boss != "" and int(DataRegistry.get_entry("areas", GameState.area_id).boss.map) == int(e.n):
				var line := "[color=#ff8a60]%s[/color]" % Loc.t("ui.explore.boss_near", {"boss": Loc.name_of("monsters", boss)})
				_write(line)
				_explore.toast(line)
		"messages":
			for m in e.list:
				var line := _format_message(m)
				_write(line)
				if not (m.key in ["msg.victory", "msg.defeat", "msg.draw", "msg.xp", "msg.chest"]):
					_explore.toast(line)
		"action":
			if e.get("repeat", false):
				return
			_write(Loc.t("log.action", {"unit": _name(e.uid), "skill": e.skill_name}))
		"status":
			_write(Loc.t("log.status", {"unit": _name(e.uid), "status": Loc.name_of("status", e.status)}))
		"heal":
			_write(Loc.t("log.heal", {"unit": _name(e.uid), "amount": e.amount}))
		"damage":
			if e.get("status", "") in ["poison", "burning", "blood_poison", "numbed", "brew", "bleeding"]:
				_write(Loc.t("log.poison", {"unit": _name(e.uid), "amount": e.amount}))
				return
			var extra := ""
			if e.crit:
				extra += Loc.t("log.crit")
			if e.element_mult > 1.0:
				extra += Loc.t("log.effective")
			elif e.element_mult < 1.0:
				extra += Loc.t("log.resisted")
			_write(Loc.t("log.damage", {"unit": _name(e.uid), "amount": e.amount, "extra": extra}))
		"miss":
			_write(Loc.t("log.miss", {"unit": _name(e.uid)}))
		"block":
			_write(Loc.t("log.block" if e.uid == e["for"] else "log.block_for", {"unit": _name(e.uid), "ally": _name(e["for"])}))
		"windup":
			_write(Loc.t("log.windup", {"unit": _name(e.uid), "skill": e.skill_name}))
		"interrupt":
			_write(Loc.t("log.interrupt", {"unit": _name(e.uid), "skill": e.skill_name}))
		"trap":
			_write(Loc.t("log.trap", {"unit": _name(e.uid), "skill": e.skill_name}))
		"steal":
			_write(Loc.t("log.steal", {"unit": _name(e.uid), "target": _name(e.from)}))
		"defeat":
			_write("   [color=#aaaaaa]%s[/color]" % Loc.t("log.defeat", {"unit": _name(e.uid)}))


func _run_instant() -> void:
	var wins := 0
	var notable := []
	for i in 10:
		var r := GameState.run_battle()
		if r.log.winner == "a":
			wins += 1
		for m in r.messages:
			if not (m.key in ["msg.victory", "msg.defeat", "msg.draw", "msg.xp"]):
				notable.append(m)
	_log.clear()
	_log.append_text(Loc.t("log.instant_summary", {"wins": wins, "losses": 10 - wins}) + "\n")
	for m in notable:
		_log.append_text(_format_message(m) + "\n")

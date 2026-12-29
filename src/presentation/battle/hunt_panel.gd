extends VBoxContainer
## "Hunt" tab: choose an area, start a battle (shown full-screen by BattleScreen) or run 10 fights
## instantly. Areas with "explore" (data/areas) are walked without a break instead (ExploreScreen).
## Keeps the log of the last fight or map.

## Show the beaten team in the town.
signal home_requested

var _area: OptionButton
var _log: RichTextLabel
var _battle: BattleScreen
var _explore: ExploreScreen
var _screen: BattleScreen  # the one in use
var _start_btn: Button
var _instant_btn: Button
var _recovery: Label
var _boss: Label


func _ready() -> void:
	add_theme_constant_override("separation", 3)
	var bar := HBoxContainer.new()
	add_child(bar)
	_area = OptionButton.new()
	var areas: Array = DataRegistry.get_all("areas")
	areas.sort_custom(func(a, b): return a.level_range[0] < b.level_range[0])
	for a in areas:
		_area.add_item(Loc.t("ui.hunt.area", {"name": Loc.name_of("areas", a.id), "min": int(a.level_range[0]), "max": int(a.level_range[1])}))
		_area.set_item_metadata(_area.item_count - 1, a.id)
	_select_area()
	visibility_changed.connect(_select_area)  # the town may have chosen another one
	_area.item_selected.connect(_on_area_selected)
	bar.add_child(_area)
	_start_btn = _button(bar, "", _start)
	_instant_btn = _button(bar, Loc.t("ui.hunt.instant"), _run_instant)
	_boss = Label.new()
	_boss.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_boss)
	_recovery = Label.new()
	add_child(_recovery)
	_log = RichTextLabel.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.bbcode_enabled = true
	_log.add_theme_font_size_override("normal_font_size", 7)
	_log.add_theme_font_size_override("bold_font_size", 7)
	add_child(_log)
	_log.append_text(Loc.t("ui.hunt.intro") + "\n")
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
	_name_start_button()


## A beaten team cannot set out until it is well again.
func _process(_delta: float) -> void:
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


func _select_area() -> void:
	for i in _area.item_count:
		if _area.get_item_metadata(i) == GameState.area_id:
			_area.select(i)
	if _start_btn:
		_name_start_button()


func _on_area_selected(index: int) -> void:
	GameState.area_id = _area.get_item_metadata(index)
	GameState.save_game()
	_name_start_button()


func _explores() -> bool:
	return DataRegistry.get_entry("areas", GameState.area_id).has("explore")


func _name_start_button() -> void:
	_start_btn.text = Loc.t("ui.explore.start") if _explores() else Loc.t("ui.hunt.start")
	var boss: Dictionary = DataRegistry.get_entry("areas", GameState.area_id).get("boss", {})
	_boss.visible = not boss.is_empty()
	if _boss.visible:
		var won := int(GameState.known_monsters.get(boss.monster, 0)) > 0
		_boss.text = Loc.t("ui.hunt.boss_beaten" if won else "ui.hunt.boss", {"boss": Loc.name_of("monsters", boss.monster), "map": int(boss.map), "level": int(boss.level)})


func _start() -> void:
	if GameState.is_recovering():
		return
	if _explores():
		_start_exploring()
	else:
		_start_battle()


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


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

class_name HuntPanel
extends PaperPage
## "Hunt" page: choose an area and a team, start a battle (shown full-screen by BattleScreen) or run 10
## fights instantly. Areas with "explore" (data/areas) are walked without a break instead (ExploreScreen);
## there the team goes on by itself when the screen is closed, and the card of the area tells how it is
## doing. Opened from the hole in the town only the places inside it show. Keeps the log of the last fight.

## Show the beaten team in the town.
signal home_requested
## Back to the town, from the page of the hole.
signal town_requested

const PLACES := ["land", "hole"]

var place := "land"
var from_hole := false
var _area := ""  # on the screen
var _scroll: ScrollContainer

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
	_explore.team_left.connect(func(rest): GameState.watch(_area, false, rest))
	GameState.trip_news.connect(_on_news)
	GameState.trip_ended.connect(func(_a, text): _on_ended(text))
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
	var at := _scroll.scroll_vertical if is_instance_valid(_scroll) else 0
	var areas := areas_of(place)
	if not areas.any(func(a): return a.id == GameState.area_id):
		GameState.area_id = areas[0].id
	var head := row_in(_box, 6)
	if from_hole:
		title(head, Loc.t("ui.hunt.seals"), 27).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button(head, Loc.t("ui.nav.town"), func(): town_requested.emit(), 20).custom_minimum_size = Vector2(z(110), z(42))
	else:
		for p in PLACES:
			var tab := button(head, Loc.t("ui.hunt.place_" + p), func():
				place = p
				_queue(), 23, p == place)
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tab.custom_minimum_size.y = z(44)
	var parts: BoxContainer = HBoxContainer.new() if wide() else VBoxContainer.new()
	parts.add_theme_constant_override("separation", z(8))
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.add_child(parts)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_stretch_ratio = 1.9 if place == "hole" else 1.0 if wide() else 4.4
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parts.add_child(_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", z(7))
	_scroll.add_child(list)
	if place == "land":
		var map := WorldMap.make(areas, k)
		map.fit(Vector2(size.x * (0.5 if wide() else 1.0) - z(44), size.y - z(190 if wide() else 440)))
		map.chosen.connect(_choose)
		map.town_chosen.connect(func(): town_requested.emit())
		list.add_child(map)
		areas = areas.filter(func(a): return a.id == GameState.area_id)
	if not (wide() and place == "land"):
		for a in areas:
			_area_card(list, a)
	if place == "hole":
		var row := row_in(list, 10)
		row.add_child(UnknownTile.make(z(48)))
		label(row, Loc.t("ui.hunt.sealed"), 18, PaperBox.SOFT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lower := VBoxContainer.new()
	lower.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lower.add_theme_constant_override("separation", z(7))
	parts.add_child(lower)
	if wide() and place == "land":
		_area_card(lower, areas[0])
	_team_row(lower)
	_recovery = label(lower, "", 19, PaperBox.ACCENT)
	var row := row_in(lower, 8)
	_start_btn = button(row, Loc.t("ui.explore.start") if _explores() else Loc.t("ui.hunt.start"), _start, 25, true)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.size_flags_stretch_ratio = 1.6
	_start_btn.custom_minimum_size.y = z(60)
	_instant_btn = button(row, Loc.t("ui.hunt.instant"), _run_instant, 19)
	_instant_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var field := PanelContainer.new()
	field.add_theme_stylebox_override("panel", StyleArt.make("leather", z(14), Color("#3a2a1e")))
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lower.add_child(field)
	for key in ["normal_font", "bold_font"]:
		_log.add_theme_font_override(key, PaperBox.font())
		_log.add_theme_font_size_override(key + "_size", z(17))
	field.add_child(_log)
	_update_buttons()
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = at


## Areas of a place, easiest first ("place" in data/areas, without one it lies around the town).
static func areas_of(where: String) -> Array:
	var out: Array = DataRegistry.get_all("areas").filter(func(a): return a.get("place", "land") == where)
	out.sort_custom(func(a, b): return a.level_range[0] < b.level_range[0])
	return out


## Shows the places down in the hole only, or the page with everything.
func open(only_hole: bool) -> void:
	from_hole = only_hole
	if only_hole:
		place = "hole"
	if not GameState.team_trip(GameState.team_index).is_empty():  # rather one that can set out
		for i in GameState.teams.size():
			if GameState.team_trip(i).is_empty() and not GameState.is_recovering(i) and not GameState.members(i).is_empty():
				GameState.choose_team(i)
				break
	_queue()


## The teams to choose from, each with what it is doing.
func _team_row(parent: Control) -> void:
	if GameState.teams.size() < 2:
		return
	var row := row_in(parent, 5)
	for i in GameState.teams.size():
		var trip := GameState.team_trip(i)
		var state := Loc.t("ui.trip.ill") if GameState.is_recovering(i) else Loc.name_of("areas", trip.area) if not trip.is_empty() else Loc.t("ui.trip.ready") if not GameState.members(i).is_empty() else Loc.t("ui.trip.empty")
		var b := button(row, "%s\n%s" % [GameState.team_name(i), state], func(): GameState.choose_team(i), 17, i == GameState.team_index)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true


## An area with its levels and its boss; a tap chooses it. If a team is there, how it is doing.
func _area_card(list: Control, a: Dictionary) -> void:
	var chosen: bool = a.id == GameState.area_id
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", card_box(Color("#f3d77f") if chosen and place != "land" else PaperBox.CARD, 8))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(card)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(_choose.bind(a.id))
	card.add_child(b)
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
	if GameState.trips.has(a.id) and GameState.trips[a.id].exp != null:
		_trip_part(texts, a.id)


func _choose(id: String) -> void:
	GameState.area_id = id
	GameState.save_game()
	_queue()


func _trip_part(parent: Control, area: String) -> void:
	var trip: Dictionary = GameState.trips[area]
	var found := 0
	for id in trip["items"]:
		found += int(trip["items"][id])
	label(parent, Loc.t("ui.trip.state", {"team": GameState.team_name(GameState.team_in(area)), "map": trip.exp.map_number, "won": trip.won, "gold": trip.gold, "found": found}), 18, TeamView.OK)
	var row := row_in(parent, 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bars := Control.new()
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars.draw.connect(func():
		var shares: Array = trip.exp.health()
		for i in shares.size():
			var r := Rect2(0, z(4) + i * z(11), bars.size.x - z(6), z(8))
			bars.draw_rect(r, PaperBox.EDGE)
			bars.draw_rect(r.grow(-z(1)), Color("#d8c08e"))
			bars.draw_rect(Rect2(r.position + Vector2.ONE * z(1), Vector2((r.size.x - z(2)) * shares[i], r.size.y - z(2))), Color("#5a9a3a") if shares[i] > 0.35 else BAD))
	row.add_child(bars)
	button(row, Loc.t("ui.trip.watch"), watch.bind(area), 19, true).custom_minimum_size = Vector2(z(120), z(42))
	button(row, Loc.t("ui.trip.call"), func(): _tell_home(GameState.come_home(area)), 18).custom_minimum_size = Vector2(z(110), z(42))


func _process(_delta: float) -> void:
	if is_instance_valid(_start_btn) and is_visible_in_tree():
		_update_buttons()


## A beaten team cannot set out until it is well again, and every area has room for one team.
func _update_buttons() -> void:
	var ill := GameState.is_recovering()
	var out := not GameState.team_trip(GameState.team_index).is_empty()
	var taken := GameState.trips.has(GameState.area_id)
	_start_btn.disabled = ill or out or taken or GameState.members().is_empty()
	_instant_btn.disabled = ill or out or GameState.members().is_empty()
	_recovery.visible = ill or out or taken
	_recovery.text = GameState.recovery_text() if ill else Loc.t("ui.trip.out", {"team": GameState.team_name(GameState.team_index)}) if out else Loc.t("ui.trip.taken")


## The screen has been left. A team that explores stays, everybody else is back.
func _on_home() -> void:
	if _screen == _explore and not _explore.going_home and not _explore.lost and GameState.trips.has(_area) and not GameState.trips[_area].exp.over:
		_queue()
		return
	_tell_home(GameState.come_home(_area))


func _tell_home(messages: Array) -> void:
	for message in messages:
		_log.append_text("[color=#ffd75e]%s[/color]\n" % message)


## News from a team nobody watches.
func _on_news(area: String, lines: Array) -> void:
	for m in lines:
		if not (m.key in ["msg.victory", "msg.xp", "msg.gold"]):
			_log.append_text("[b]%s:[/b] %s\n" % [Loc.name_of("areas", area), _format_message(m)])
	if _log.get_paragraph_count() > 200:
		_log.clear()
	_queue()


func _on_defeated(now: bool) -> void:
	if now:
		home_requested.emit()
	elif GameState.team_in(_area) >= 0:
		GameState.send_home(GameState.team_in(_area))


func _on_ended(text: String) -> void:
	_log.append_text("[color=#ff8a60]%s[/color]\n" % text)
	_queue()


func _explores() -> bool:
	return DataRegistry.get_entry("areas", GameState.area_id).has("explore")


func _start() -> void:
	if GameState.is_recovering() or GameState.trips.has(GameState.area_id):
		return
	if _explores():
		_start_exploring()
	else:
		_start_battle()


func _start_battle() -> void:
	if _screen.is_replaying():
		return
	_screen = _battle
	_area = GameState.area_id
	if not GameState.trips.has(_area):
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
	_area = GameState.area_id
	_explore.lost = false
	var events := GameState.start_expedition()
	_log.clear()
	_explore.play(GameState.area_id, events, _map_title(1), [])


## Opens the screen for a team that is already there.
func watch(area: String) -> void:
	if _screen.is_replaying() or not GameState.trips.has(area):
		return
	GameState.area_id = area
	GameState.watch(area, true)
	var trip: Expedition = GameState.trips[area].exp
	_screen = _explore
	_area = area
	_explore.lost = false
	_log.clear()
	_explore.play(area, trip.snapshot(), _map_title(trip.map_number), [])


## The way ahead is worked out piece by piece, always one encounter in advance.
func _next_stretch() -> void:
	var events := GameState.next_stretch(_area)
	var trip: Expedition = GameState.trips[_area].exp
	_explore.lost = trip.over and GameState.is_recovering(maxi(0, GameState.team_in(_area)))
	_explore.append(events, trip.over, [Loc.t("ui.recovery.home" if _explore.lost else "msg.draw"), Loc.t("ui.explore.summary", {"n": trip.map_number, "wins": trip.fights_won})])


func _map_title(n: int) -> String:
	return "[b]%s: %s[/b]" % [Loc.name_of("areas", _area), Loc.t("ui.explore.map", {"n": n})]


## One line for the log of this tab and the one on the battle screen.
func _write(line: String) -> void:
	_log.append_text(line + "\n")
	_screen.log_label.append_text(line + "\n")


## Messages are Loc.msg dictionaries; the key decides the colour.
func _format_message(m: Dictionary) -> String:
	var text := Loc.format_msg(m)
	match m.get("key", ""):
		"msg.learned", "msg.fused", "msg.chest", "msg.secret", "msg.quest_found", "msg.boss_first":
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
			var boss: String = DataRegistry.get_entry("areas", _area).get("boss", {}).get("monster", "")
			if boss != "" and int(DataRegistry.get_entry("areas", _area).boss.map) == int(e.n):
				var line := "[color=#ff8a60]%s[/color]" % Loc.t("ui.explore.boss_near", {"boss": Loc.name_of("monsters", boss)})
				_write(line)
				_explore.toast(line)
		"messages":
			for m in e.list:
				var line := _format_message(m)
				_write(line)
				if not (m.key in ["msg.victory", "msg.defeat", "msg.draw", "msg.xp", "msg.chest", "msg.secret"]):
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
		var r := GameState.run_battle({})
		if r.log.winner == "a":
			wins += 1
		for m in r.messages:
			if not (m.key in ["msg.victory", "msg.defeat", "msg.draw", "msg.xp"]):
				notable.append(m)
	_log.clear()
	_log.append_text(Loc.t("log.instant_summary", {"wins": wins, "losses": 10 - wins}) + "\n")
	for m in notable:
		_log.append_text(_format_message(m) + "\n")

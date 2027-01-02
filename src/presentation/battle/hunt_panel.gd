class_name HuntPanel
extends PaperPage
## "Hunt" page: the painted map of the land or the hole (WorldMap). A tap on an area opens its window with
## what has been discovered there; from it a team is sent (GameState.depart). It walks there and explores
## by itself, can be watched (ExploreScreen) and called home. Areas without "explore" are fought battle by
## battle (BattleScreen). Opened from the hole in the town only the places inside it show. News and the
## log of the last fight stand in a window of their own.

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
var _way: Label  # how long the team of the open area still walks
var _news: Button
var _last_news := ""
var _window := ""  # area whose window is open
var _window_list: VBoxContainer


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


func _exit_tree() -> void:
	if _log.get_parent() == null:
		_log.queue_free()


func _build() -> void:
	var at := _scroll.scroll_vertical if is_instance_valid(_scroll) else -1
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
				_scroll = null
				_queue(), 23, p == place)
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tab.custom_minimum_size.y = z(44)
	var parts := row_in(_box, 10)
	parts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	parts.add_child(_scroll)
	var map := WorldMap.make(place, areas, k)
	map.fit((size.x - z(40)) * (0.48 if wide() else 1.0))
	map.chosen.connect(_choose)
	map.town_chosen.connect(func(): town_requested.emit())
	_scroll.add_child(map)
	if wide():
		var side := ScrollContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		parts.add_child(side)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", z(6))
		side.add_child(list)
		title(list, Loc.name_of("areas", GameState.area_id), 27)
		_area_page(list, DB.get_entry("areas", GameState.area_id))
	_news = button(_box, "", _show_news, 17)
	_news.clip_text = true
	_news.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_news.custom_minimum_size.y = z(40)
	_tell("")
	_refresh_window()
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = at if at >= 0 else 0


## The last thing that happened stands below the map; a tap shows everything.
func _tell(text: String) -> void:
	if text != "":
		_last_news = text
		_log.append_text(text + "\n")
	if is_instance_valid(_news):
		var plain := RegEx.create_from_string("\\[/?[a-z]+[^\\]]*\\]").sub(_last_news, "", true).strip_edges()
		_news.text = plain if plain != "" else Loc.t("ui.hunt.choose")


func _show_news() -> void:
	_window = ""
	var list := open_sheet(Loc.t("ui.hunt.news"))
	if _log.get_parent() != null:
		_log.get_parent().remove_child(_log)
	var field := PanelContainer.new()
	field.add_theme_stylebox_override("panel", StyleArt.make("leather", z(14), Color("#3a2a1e")))
	field.custom_minimum_size.y = size.y * (0.7 if wide() else 0.6)
	list.add_child(field)
	for key in ["normal_font", "bold_font"]:
		_log.add_theme_font_override(key, PaperBox.font())
		_log.add_theme_font_size_override(key + "_size", z(18))
	field.add_child(_log)


## The log outlives the window it is shown in.
func close_sheet() -> void:
	if _log.get_parent() != null:
		_log.get_parent().remove_child(_log)
	_window = ""
	super()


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
		b.custom_minimum_size.y = z(62)


func _choose(id: String) -> void:
	GameState.area_id = id
	GameState.save_game()
	if not wide():
		close_sheet()
		_window = id
	_queue()


## Fills the open window of an area anew and keeps the place in it.
func _refresh_window() -> void:
	if _window == "" or wide():
		return
	var id := _window
	var at := 0
	if _window_list != null and is_instance_valid(_window_list):
		at = (_window_list.get_parent() as ScrollContainer).scroll_vertical
	_window_list = open_sheet(Loc.name_of("areas", id))
	_window = id
	_area_page(_window_list, DB.get_entry("areas", id))
	var scroll: ScrollContainer = _window_list.get_parent()
	await get_tree().process_frame
	if is_instance_valid(scroll):
		scroll.scroll_vertical = at


## Everything about an area: who is there or can be sent, and what has been discovered so far.
func _area_page(list: VBoxContainer, a: Dictionary) -> void:
	var head := row_in(list, 12)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(z(76), z(76))
	pic.draw.connect(func(): StyleArt.stamp(pic, "area_" + a.id, Rect2(Vector2.ZERO, pic.size)))
	head.add_child(pic)
	var texts := VBoxContainer.new()
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(texts)
	label(texts, Loc.t("ui.hunt.levels", {"min": int(a.level_range[0]), "max": int(a.level_range[1])}), 21)
	label(texts, Loc.t("ui.hunt.info_element", {"element": Loc.name_of("elements", a.get("element", "neutral"))}), 18, PaperBox.SOFT)
	var trip: Dictionary = GameState.trips.get(a.id, {})
	if trip.is_empty():
		_send_part(list, a)
	else:
		_start_btn = null
		_trip_part(sheet_in(list), a.id)
	var monsters: Array = a.explore.monsters.map(func(m): return m[0]) if a.has("explore") else []
	var known := monsters.filter(func(id): return GameState.known_monsters.has(id))
	_found_row(list, "ui.hunt.monsters", known.map(func(id): return monster_picture(id)), monsters.size())
	if a.has("boss"):
		var won := GameState.known_monsters.has(a.boss.monster)
		_heading(list, "ui.hunt.boss_title", "")
		var row := row_in(list, 10)
		row.add_child(monster_picture(a.boss.monster) if won else UnknownTile.make(z(58)))
		var about := label(row, Loc.t("ui.hunt.boss_known" if won else "ui.hunt.boss_unknown", {"boss": Loc.name_of("monsters", a.boss.monster), "map": int(a.boss.map), "level": int(a.boss.level)}), 18)
		about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var all := loot_of(a)
	var so_far: Dictionary = GameState.finds.get(a.id, {})
	var found := all.filter(func(id): return so_far.has(id))
	_found_row(list, "ui.hunt.loot", found.map(_item_picture), all.size())


## Every item that can be found in an area.
static func loot_of(a: Dictionary) -> Array:
	var ids := {}
	var who: Array = a.get("explore", {}).get("monsters", []).map(func(m): return m[0])
	for id in who + ([a.boss.monster] if a.has("boss") else []):
		for l in DB.get_entry("monsters", id).get("loot", []):
			ids[l.item] = true
	for id in a.get("boss", {}).get("first", {}).get("items", {}):
		ids[id] = true
	return ids.keys()


func _heading(parent: Control, key: String, right: String) -> void:
	var row := row_in(parent, 8)
	title(row, Loc.t(key), 22).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(PaperBox.label(right, z(17), PaperBox.SOFT))


## What has been discovered, and a black tile if there is more.
func _found_row(parent: Control, key: String, pictures: Array, all: int) -> void:
	_heading(parent, key, Loc.t("ui.hunt.seen", {"n": pictures.size(), "all": all}))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", z(6))
	flow.add_theme_constant_override("v_separation", z(6))
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(flow)
	for p in pictures:
		flow.add_child(p)
	if pictures.size() < all:
		flow.add_child(UnknownTile.make(z(58)))


func _item_picture(id: String) -> Control:
	var pic := Control.new()
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.draw.connect(func(): InventoryGrid.draw_item(pic, id, Rect2(Vector2.ZERO, pic.size).grow(-z(4))))
	return framed(pic, 58, "field_jewel" if not ItemForge.is_equipment(id) else "field_weapon" if DB.get_entry("items", id).has("weapon_type") else "field_armor")


## Nobody is there: choose a team and send it.
func _send_part(list: Control, a: Dictionary) -> void:
	_team_row(list)
	_recovery = label(list, "", 19, PaperBox.ACCENT)
	var row := row_in(list, 8)
	var time := int(GameState.travel_time(a.id))
	_start_btn = button(row, Loc.t("ui.hunt.send", {"time": "%d:%02d" % [time / 60, time % 60]}) if a.has("explore") else Loc.t("ui.hunt.start"), _start, 24, true)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.size_flags_stretch_ratio = 1.6
	_start_btn.custom_minimum_size.y = z(58)
	_instant_btn = button(row, Loc.t("ui.hunt.instant"), _run_instant, 18)
	_instant_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_buttons()


## The team of an area: on its way, or how its exploration goes.
func _trip_part(parent: Control, area: String) -> void:
	var trip: Dictionary = GameState.trips[area]
	var team := GameState.team_in(area)
	var found := 0
	for id in trip["items"]:
		found += int(trip["items"][id])
	_way = label(parent, "", 19, TeamView.OK)
	_way.set_meta("area", area)
	if trip.exp != null:
		_way.text = Loc.t("ui.trip.state", {"team": GameState.team_name(team), "map": trip.exp.map_number, "won": trip.won, "gold": trip.gold, "found": found})
	var row := row_in(parent, 6)
	if trip.exp != null:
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
		button(row, Loc.t("ui.trip.watch"), watch.bind(area), 19, true).custom_minimum_size = Vector2(z(130), z(46))
	button(row, Loc.t("ui.trip.call"), func(): _tell_home(GameState.call_home(area)), 18).custom_minimum_size = Vector2(z(120), z(46))


## Where we are for the music (data/sounds): on the map, in an area, or in front of its boss.
func sound_place() -> String:
	if not _screen.visible:
		return "hole" if place == "hole" else "map"
	if _screen.view.units.values().any(func(u): return u.boss and u.alive):
		return "boss"
	return _area


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if is_instance_valid(_start_btn):
		_update_buttons()
	if is_instance_valid(_way):
		var trip: Dictionary = GameState.trips.get(_way.get_meta("area"), {})
		if not trip.is_empty() and trip.exp == null:
			var left := GameState.way_left(trip)
			_way.text = Loc.t("ui.trip.going", {"team": GameState.team_name(GameState.team_in(trip.area)), "time": "%d:%02d" % [left / 60, left % 60]})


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
	if _explore.going_home and _screen == _explore:
		_tell_home(GameState.call_home(_area))
	else:
		_tell_home(GameState.come_home(_area))


func _tell_home(messages: Array) -> void:
	for message in messages:
		_tell("[color=#ffd75e]%s[/color]" % message)


## News from a team nobody watches.
func _on_news(area: String, lines: Array) -> void:
	for m in lines:
		if not (m.key in ["msg.victory", "msg.xp", "msg.gold"]):
			_tell("[b]%s:[/b] %s" % [Loc.name_of("areas", area), _format_message(m)])
	if _log.get_paragraph_count() > 200:
		_log.clear()
	_queue()


func _on_defeated(now: bool) -> void:
	if now:
		home_requested.emit()
	elif GameState.team_in(_area) >= 0:
		GameState.send_home(GameState.team_in(_area))


func _on_ended(text: String) -> void:
	_tell("[color=#ff8a60]%s[/color]" % text)
	_queue()


func _explores() -> bool:
	return DataRegistry.get_entry("areas", GameState.area_id).has("explore")


func _start() -> void:
	if GameState.is_recovering() or GameState.trips.has(GameState.area_id):
		return
	if _explores():
		GameState.depart()
		close_sheet()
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
	close_sheet()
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
	_last_news = Loc.t("log.instant_summary", {"wins": wins, "losses": 10 - wins})
	_show_news()

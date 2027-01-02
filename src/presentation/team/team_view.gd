class_name TeamView
extends PaperPage
## The team: characters (a list, each with equipment, skills and values) and teams (who sets out with whom).
## Used as a tab and, with `overlay`, on top of a running battle; what is changed there counts once the
## team is back in town (GameState.come_home). Reads GameState and only calls GameState to change it.

signal closed

const OK := Color("#3a681a")

var overlay := false
var _page := "chars"
var _sub := "gear"
var _char_id := ""
## A character is open; otherwise the list of all of them shows.
var _open := false
## Choice of the list: team number, -1 = all, -2 = without a team; class id, "" = all; order.
var _team_filter := -1
var _class_filter := ""
var _sort := "team"
var _scroll: ScrollContainer
var _body: VBoxContainer
var _message := ""
var _ring: ClassRing
var _seen_in_team := {}  # team number -> ids shown last, newcomers jump in


func character() -> CharacterData:
	var c := GameState.character(_char_id)
	return c if c != null else GameState.roster[0]


func show_character(id: String) -> void:
	_char_id = id
	_page = "chars"
	_open = true
	_scroll_to_top()


func _scroll_to_top() -> void:
	if _scroll != null:
		_scroll.scroll_vertical = 0
	_queue()


func _build() -> void:
	var at := _scroll.scroll_vertical if _scroll != null else 0
	if _page != "chars" or not _open or overlay:
		_build_top()
	if GameState.is_away(character() if _page == "chars" and _open else null):
		label(_box, Loc.t("ui.team.away"), 18, PaperBox.ACCENT)
	if _message != "":
		label(_box, _message, 18, OK)
	if _page == "chars" and _open:
		_build_way_back()
	elif _page == "chars":
		_build_filters()
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", z(8))
	_scroll.add_child(_body)
	if _page == "teams":
		_build_teams()
	elif _open:
		_build_character(character())
	else:
		_build_list()
	await get_tree().process_frame
	if _scroll != null:
		_scroll.scroll_vertical = at


# --- Frame -----------------------------------------------------------------------

func _build_top() -> void:
	var row := row_in(_box, 6)
	for page in ["chars", "teams"]:
		var b := button(row, Loc.t("ui.team.page_" + page), func():
			_page = page
			_open = false
			_message = ""
			_scroll_to_top(), 24, _page == page)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = z(44)
	if overlay:
		var x := button(row, Loc.t("ui.battle.close"), func(): closed.emit(), 22)
		x.custom_minimum_size = Vector2(z(110), z(44))


# --- All characters --------------------------------------------------------------

## The characters that pass the filters, in the chosen order.
func listed() -> Array:
	var out := GameState.roster.filter(func(c):
		var t := GameState.team_of(c)
		return (_team_filter == -1 or t == (_team_filter if _team_filter >= 0 else -1)) and _class_filter in ["", c.active_class_id])
	var key := func(c: CharacterData) -> Array:
		match _sort:
			"level": return [-c.level(), _team_order(c)]
			"name": return [c.display_name, _team_order(c)]
			"class": return [Loc.name_of("classes", c.active_class_id), -c.level()]
		return [_team_order(c), 0]
	out.sort_custom(func(a, b): return key.call(a) < key.call(b))
	return out


func _build_filters() -> void:
	if _team_filter >= GameState.teams.size():
		_team_filter = -1
	var classes := []
	for c in GameState.roster:
		if not classes.has(c.active_class_id):
			classes.append(c.active_class_id)
	if not classes.has(_class_filter):
		_class_filter = ""
	classes.sort_custom(func(a, b): return Loc.name_of("classes", a) < Loc.name_of("classes", b))
	var row := row_in(_box, 6)
	var set_to := func(field: String, value: Variant) -> void:
		set(field, value)
		_scroll_to_top()
	option(row, [[-1, Loc.t("ui.team.all_teams")]] + range(GameState.teams.size()).map(func(i): return [i, GameState.team_name(i)]) + [[-2, Loc.t("ui.team.without")]],
			_team_filter, func(v): set_to.call("_team_filter", v))
	option(row, [["", Loc.t("ui.team.all_classes")]] + classes.map(func(id): return [id, Loc.name_of("classes", id)]), _class_filter, func(v): set_to.call("_class_filter", v))
	option(row, ["team", "level", "name", "class"].map(func(id): return [id, Loc.t("ui.team.sort_" + id)]), _sort, func(v): set_to.call("_sort", v))


func _build_list() -> void:
	var who := listed()
	label(_body, Loc.t("ui.team.count", {"n": who.size(), "all": GameState.roster.size()}), 17, PaperBox.SOFT)
	var grid := GridContainer.new()
	grid.columns = 2 if wide() else 1
	grid.add_theme_constant_override("h_separation", z(6))
	grid.add_theme_constant_override("v_separation", z(5))
	_body.add_child(grid)
	for c: CharacterData in who:
		_char_row(grid, c, func(): show_character(c.id))


## One compact line: head, name with level, class, weapon, team.
func _char_row(parent: Control, c: CharacterData, tapped: Callable) -> Button:
	var b := Button.new()
	PaperBox.style_button(b, PaperBox.CARD, z(18))
	b.custom_minimum_size.y = z(56)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(tapped)
	parent.add_child(b)
	var row := row_in(b, 8)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = z(6)
	row.offset_right = -z(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := CharacterPortrait.new()
	pic.setup(c)
	pic.rim = PaperBox.LIGHT
	row.add_child(framed(pic, 50))
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_theme_constant_override("separation", -z(3))
	row.add_child(texts)
	for line: Array in [[c.display_name, 22, PaperBox.TEXT], [Loc.t("ui.team.class_row", {"class": Loc.name_of("classes", c.active_class_id), "level": c.class_level()}), 17, PaperBox.SOFT]]:
		var l := PaperBox.label(line[0], z(line[1]), line[2])
		l.clip_text = true
		texts.add_child(l)
	var level := PaperBox.label(Loc.t("ui.team.level", {"n": c.level()}), z(20), PaperBox.ACCENT)
	row.add_child(level)
	if c.weapon_id != "":
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(z(40), z(40))
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.draw.connect(func():
			InventoryGrid.draw_field(icon, Rect2(Vector2.ZERO, icon.size))
			InventoryGrid.draw_item(icon, c.weapon_id, Rect2(Vector2.ZERO, icon.size).grow(-z(3))))
		row.add_child(icon)
	var team := GameState.team_of(c)
	var badge := PaperBox.label(GameState.team_name(team) if team >= 0 else "–", z(16), PaperBox.PAPER)
	badge.custom_minimum_size.x = clampf(PaperBox.font().get_string_size(badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1, z(16)).x + z(10), z(62), z(100))
	badge.clip_text = true
	badge.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("normal", _flat(TeamStage.color_of(team).darkened(0.15) if team >= 0 else PaperBox.SOFT, 3))
	row.add_child(badge)
	return b


## Above an open character: back to the list and to the neighbours in it.
func _build_way_back() -> void:
	var row := row_in(_box, 6)
	var back := button(row, "‹ " + Loc.t("ui.team.back_to_list"), func():
		_open = false
		_scroll_to_top(), 21)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.custom_minimum_size.y = z(44)
	var who := listed()
	if not who.has(character()):
		who = GameState.roster
	for step in [-1, 1]:
		var next: CharacterData = who[posmod(who.find(character()) + step, who.size())]
		var b := button(row, "‹" if step < 0 else "›", func(): show_character(next.id), 26)
		b.custom_minimum_size = Vector2(z(70), z(44))
		b.disabled = who.size() < 2


func _team_order(c: CharacterData) -> int:
	var t := GameState.team_of(c)
	return (t if t >= 0 else 99) * 1000 + GameState.roster.find(c)


# --- One character ---------------------------------------------------------------

func _build_character(c: CharacterData) -> void:
	var cls := DB.get_entry("classes", c.active_class_id)
	var lvl := StatCalculator.character_level_info(c.xp)
	var cl := StatCalculator.class_level_info(int(c.class_xp.get(c.active_class_id, 0)))
	var into: Control = _body
	if wide() and _sub == "gear":  # lying screens: the equipment on the left, everything else beside it
		var halves := row_in(_body, 12)
		var tiles := _tiles(c)
		var width := minf(_scroll_height() * EquipmentGrid.DESIGN.x / EquipmentGrid.DESIGN.y, size.x * 0.42)
		tiles.custom_minimum_size = Vector2(width, width * EquipmentGrid.DESIGN.y / EquipmentGrid.DESIGN.x)
		tiles.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		halves.add_child(tiles)
		into = VBoxContainer.new()
		into.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		into.add_theme_constant_override("separation", z(8))
		halves.add_child(into)
	var head := row_in(into, 10)
	var pic := FigureSprite.new()
	pic.setup(c)
	pic.zoom = 1.35
	pic.feet = 0.04
	pic.fit = true
	pic.custom_minimum_size = Vector2(z(150), z(150))
	pic.mouse_filter = Control.MOUSE_FILTER_PASS
	pic.gui_input.connect(func(e): if e is InputEventMouseButton and not e.pressed: pic.act("attack"))
	pic.rim = PaperBox.LIGHT
	head.add_child(pic)
	var texts := sheet_in(head, 3, [0.5])
	title(texts, c.display_name, 32)
	var team := GameState.team_of(c)
	label(texts, Loc.t("ui.team.level_team" if team >= 0 else "ui.team.level_alone", {"n": lvl.level, "team": GameState.team_name(team) if team >= 0 else ""}), 21)
	_bar(texts, float(lvl.into) / maxf(1.0, lvl.needed), Loc.t("ui.team.xp", {"into": lvl.into, "needed": lvl.needed}))
	_class_field(into, c, cl.level)
	var tabs := row_in(into, 6)
	for sub in ["gear", "skills", "values"]:
		var t := button(tabs, Loc.t("ui.team.sub_" + sub), func():
			_sub = sub
			_queue(), 21)
		if _sub == sub:
			PaperBox.style_button(t, PaperBox.LEATHER, z(21))
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.custom_minimum_size.y = z(50)
	match _sub:
		"gear": _build_gear(into, c)
		"skills": TeamSkills.new(self, c).build(into)
		"values": _build_values(into, c)
	# Texts of different length stand below, so the page looks the same for everybody.
	if cls.has("trait"):
		label(sheet_in(into), Loc.t("ui.class.trait", {"name": Loc.name_of("class_traits", cls.trait), "desc": Loc.desc_of("class_traits", cls.trait)}), 17, PaperBox.SOFT)
	if GameState.has_open_changes(c):
		label(into, Loc.t("ui.team.waiting"), 17, PaperBox.ACCENT)


## The class has a field of its own in red leather; it opens the wheel of the classes.
func _class_field(parent: Control, c: CharacterData, level: int) -> void:
	var b := button(parent, "", _pick_class, 20, true)
	b.name = "ClassField"
	b.custom_minimum_size.y = z(92)
	b.tooltip_text = Loc.t("ui.team.class_change")
	var row := row_in(b, 14)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = z(18)
	row.offset_right = -z(18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var medal := Control.new()
	medal.custom_minimum_size = Vector2(z(68), z(68))
	medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal.draw.connect(func():
		var all := Rect2(Vector2.ZERO, medal.size)
		StyleArt.stamp(medal, "medal", all)
		if c.weapon_id != "":
			InventoryGrid.draw_item(medal, c.weapon_id, all.grow(-z(12))))
	row.add_child(medal)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_theme_constant_override("separation", -z(4))
	row.add_child(texts)
	for l: Label in [title(texts, Loc.name_of("classes", c.active_class_id), 30, PaperBox.LIGHT), label(texts, Loc.t("ui.team.class_step", {"n": level}), 20, Color("#f0c9a0"))]:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
	var change := title(row, Loc.t("ui.team.class_change") + " ›", 23)
	change.autowrap_mode = TextServer.AUTOWRAP_OFF
	change.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	change.add_theme_stylebox_override("normal", card_box(PaperBox.PAPER, 9))


## Room left for the page, from the parts above it.
func _scroll_height() -> float:
	var used := 24.0
	for child in _box.get_children():
		if child != _scroll:
			used += maxf(z(24), child.get_combined_minimum_size().y) + z(8)
	return maxf(z(300), size.y - used)


func _tiles(c: CharacterData) -> EquipmentGrid:
	var tiles := EquipmentGrid.new()
	tiles.c = c
	tiles.custom_minimum_size = Vector2(z(EquipmentGrid.DESIGN.x), z(EquipmentGrid.DESIGN.y))
	tiles.slot_tapped.connect(_pick_item)
	return tiles


func _build_gear(into: Control, c: CharacterData) -> void:
	if not wide():
		var tiles := _tiles(c)
		tiles.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		sheet_in(into, 0, [0.0, 1.0]).add_child(tiles)
	into = sheet_in(into, 8)
	var sets := row_in(into, 4)
	var have := GameState.set_count()
	for i in GameState.MAX_SETS:
		var open := i < have
		var b := button(sets, Loc.t("ui.team.set" if open else "ui.team.set_locked", {"n": i + 1}), (func(): GameState.use_set(c, i)) if open else _explain_sets, 19, i == c.set_index)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = z(36)
		if not open:
			b.modulate.a = 0.6
	var second := EquipmentGrid.tile(c, "offhand")
	if second.state != "":
		label(into, Loc.t("ui.team.both_hands" if second.state == "both" else "ui.team.no_offhand"), 17, PaperBox.SOFT)
	if DB.get_entry("classes", c.active_class_id).get("swaps_sets", false):
		label(into, Loc.t("ui.team.swaps_sets"), 17, OK)
	var taught := LearningSystem.granted_skill_ids(c)
	if not taught.is_empty():
		label(into, Loc.t("ui.team.gear_teaches", {"skills": ", ".join(taught.map(func(id): return Loc.name_of("skills", id)))}), 18)
	_stats(into, c)


func _stats(parent: Control, c: CharacterData) -> void:
	var u := CombatantFactory.from_character(c)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", z(18))
	grid.add_theme_constant_override("v_separation", z(5))
	parent.add_child(grid)
	var rows := [[Loc.t("ui.team.hp"), "%d" % u.stats.hp], [Loc.t("ui.team.def"), "%.1f" % u.stats.def], [Loc.t("ui.team.res"), "%.1f" % u.stats.res]]
	for s in StatCalculator.STATS:
		rows.append([Loc.t("stat." + s), "%d" % roundi(u.stats[s])])
	rows.append([Loc.t("ui.team.crit"), "%.0f %%" % (100.0 * StatCalculator.crit_chance(u.stats.dex, u.crit_bonus))])
	for r: Array in rows:
		var line := row_in(grid, 4)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.draw.connect(func():
			for x in range(0, int(line.size.x), z(5)):
				line.draw_rect(Rect2(x, line.size.y, z(2), maxi(1, z(1.5))), PaperBox.RIM))
		var name := PaperBox.label(r[0], z(17), PaperBox.SOFT)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name)
		line.add_child(PaperBox.label(r[1], z(20)))


func _build_values(parent: Control, c: CharacterData) -> void:
	parent = sheet_in(parent)
	_stats(parent, c)
	heading(parent, Loc.t("ui.team.gifts"))
	label(parent, "   ".join(Array(StatCalculator.STATS).map(func(s): return "%s %d %%" % [Loc.t("stat." + s), roundi(100.0 * float(c.affinity.get(s, 1.0)))])), 18)
	var cl := StatCalculator.class_level_info(int(c.class_xp.get(c.active_class_id, 0)))
	heading(parent, Loc.name_of("classes", c.active_class_id))
	label(parent, Loc.t("ui.team.class_level", {"level": cl.level, "into": cl.into, "needed": cl.needed, "bonus": "%.1f" % (100.0 * StatCalculator.class_level_bonus(cl.level))}), 18)
	var ids := ClassRules.followers(c.active_class_id)
	if not ids.is_empty():
		heading(parent, Loc.t("ui.class.follow"))
		for id in ids:
			if Archive.class_stage(GameState.roster, id, GameState.house_stage("library") >= 3) >= Archive.EXACT:
				_class_needs(parent, c, id)
			else:
				label(parent, Archive.UNNAMED, 19)
				label(parent, "   " + Archive.class_hint(GameState.roster, id), 16, PaperBox.SOFT)


func _class_needs(parent: Control, c: CharacterData, id: String) -> void:
	if ClassRules.is_unlocked(c, id):
		label(parent, Loc.t("ui.class.open", {"class": Loc.name_of("classes", id)}), 19, OK)
		return
	label(parent, Archive.title(GameState.roster, id), 19)
	for q in ClassRules.requirements(c, id):
		label(parent, "   " + q.text, 16, OK if q.ok else PaperBox.SOFT)


# --- Choices ---------------------------------------------------------------------

func _explain_sets() -> void:
	var list := open_sheet(Loc.t("ui.team.sets_title"))
	label(list, Loc.t("ui.team.sets_how", {"level": int(DB.bal("team/set_craft_level", 5)), "n": GameState.set_count(), "max": GameState.MAX_SETS}), 20)


## Everything that fits the slot and the class, also what others wear.
func _pick_item(slot: String) -> void:
	var c := character()
	var what := EquipmentGrid.tile(c, slot)
	var list := open_sheet("%s: %s" % [EquipmentGrid.caption(slot), c.display_name])
	if what.state == "none":
		label(list, Loc.t("ui.team.slot_none", {"class": Loc.name_of("classes", c.active_class_id)}), 20)
		return
	if what.state == "both":
		label(list, Loc.t("ui.team.both_hands"), 20)
		return
	label(list, ", ".join(what.types.map(func(t): return Loc.name_of("item_categories", t))), 17, PaperBox.SOFT)
	var worn := GameState.worn_in(c, slot)
	if worn != "" and what.item == worn:
		var off := button(list, Loc.t("ui.team.take_off", {"item": Loc.name_of("items", worn)}), func():
			close_sheet()
			GameState.equip(c, "", slot), 20)
		off.custom_minimum_size.y = z(42)
	var rows := GameState.slot_choices(c, slot).filter(func(r): return what.types.is_empty() or what.types.has(InventoryModel.type_of(r.item)))
	var rank := func(r: Dictionary) -> int: return 0 if r.item == worn else 1 if r.free > 0 else 2
	for r in rows:
		r["diff"] = GearDiff.between(c, GameState.with_item(c, r.item, slot))
	rows.sort_custom(func(a, b): return rank.call(a) < rank.call(b) if rank.call(a) != rank.call(b) else a.diff.worth > b.diff.worth)
	if rows.is_empty():
		label(list, Loc.t("ui.team.slot_empty"), 20)
	for r in rows:
		_item_row(list, c, slot, r)


func _item_row(list: Control, c: CharacterData, slot: String, r: Dictionary) -> void:
	var card := PanelContainer.new()
	var on: bool = GameState.worn_in(c, slot) == r.item
	card.add_theme_stylebox_override("panel", card_box(Color("#f3d98a") if on else PaperBox.CARD, 6))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(card)
	var line := row_in(card, 8)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(z(56), z(56))
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.draw.connect(func():
		InventoryGrid.draw_field(icon, Rect2(Vector2.ZERO, icon.size))
		InventoryGrid.draw_item(icon, r.item, Rect2(Vector2.ZERO, icon.size).grow(-z(4))))
	line.add_child(icon)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_child(texts)
	label(texts, Loc.name_of("items", r.item), 20)
	if on:
		label(texts, about_item(r.item), 16, PaperBox.SOFT)
	else:
		show_diff(texts, r.diff)
	var others := []
	for w in r.wearers:
		var own: bool = w.id == c.id
		if own and w.active:
			label(texts, Loc.t("ui.team.worn_here"), 16, OK)
		elif own:
			label(texts, Loc.t("ui.team.own_set", {"sets": ", ".join(w.sets.map(str))}), 16, OK)
		else:
			others.append(w)
			label(texts, Loc.t("ui.inv.equipped_by" if w.active else "ui.inv.resting", {"name": w.name, "sets": ", ".join(w.sets.map(str))}), 16, PaperBox.ACCENT)
	if r.free > 0:
		label(texts, Loc.t("ui.team.free", {"n": r.free}), 16, OK)
	if r.blocked or on:
		return
	var actions := VBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(actions)
	if GameState.equippable_items(c, slot).has(r.item):
		_action(actions, Loc.t("ui.team.put_on"), func():
			close_sheet()
			GameState.equip(c, r.item, slot))
	else:
		for w in others:
			_action(actions, Loc.t("ui.team.take_from", {"name": w.name}), func():
				close_sheet()
				GameState.take(c, r.item, slot, w.id))


func _action(parent: Control, text: String, cb: Callable) -> void:
	var b := button(parent, text, cb, 19, true)
	b.custom_minimum_size = Vector2(z(110), z(44))


## Bonuses, strength and skills of an item in one line.
static func about_item(id: String) -> String:
	var item := DB.get_entry("items", id)
	var parts: PackedStringArray = []
	for s in item.get("stat_bonus", {}):
		parts.append("%+d %s" % [int(item.stat_bonus[s]), Loc.t("stat." + s)])
	if item.has("attack"):
		var reach: Array = item.attack.get("range", [1, 1])
		parts.append(Loc.t("ui.inv.attack", {"power": roundi(float(item.attack.get("power", 1.0)) * 100), "min": int(reach[0]), "max": int(reach[1])}))
	if item.has("weapon_type") and int(InventoryModel.category_value(id, "hands", 1)) >= 2:
		parts.append(Loc.t("ui.team.two_handed"))
	if item.has("crit_chance"):
		parts.append(Loc.t("ui.inv.crit", {"crit": roundi(float(item.crit_chance) * 100)}))
	if item.has("block"):
		parts.append(Loc.t("ui.inv.block", {"block": roundi(float(item.block) * 100)}))
	for s in item.get("teaches", []):
		parts.append(Loc.t("ui.shop.teaches", {"skill": Loc.name_of("skills", s)}))
	if ItemForge.places(id) > 0:
		parts.append(GemWindow.places_text(id))
	if item.has("gem"):
		parts.append(Loc.t("ui.gem.about", {"bonus": GemWindow.gem_text(id, 0)}))
	return ", ".join(parts)


func _pick_class() -> void:
	close_ring()
	_ring = ClassRing.new()
	_ring.setup(self, character())
	_ring.closed.connect(close_ring)
	add_child(_ring)


func close_ring() -> void:
	if _ring != null:
		_ring.queue_free()
		_ring = null


# --- Teams -----------------------------------------------------------------------

func _build_teams() -> void:
	label(_body, Loc.t("ui.team.teams_note"), 17, PaperBox.SOFT)
	for i in GameState.teams.size():
		_team_card(i)
	var free := GameState.roster.filter(func(c): return GameState.team_of(c) < 0)
	if not free.is_empty():
		heading(_body, Loc.t("ui.team.without"))
		for c: CharacterData in free:
			_char_row(_body, c, func(): show_character(c.id))
	if GameState.teams.size() < int(DB.bal("team/teams_max", 5)):
		button(_body, Loc.t("ui.team.new_team"), GameState.add_team, 21).custom_minimum_size.y = z(44)


func _team_card(i: int) -> void:
	var active := i == GameState.team_index
	var card := PanelContainer.new()
	var sb := _flat(PaperBox.CARD, 0)
	sb.border_color = PaperBox.GOLD if active else PaperBox.EDGE
	sb.set_border_width_all(z(4))
	sb.set_corner_radius_all(z(5))
	sb.set_content_margin_all(z(4))
	sb.shadow_color = Color(0.2, 0.1, 0.03, 0.35)
	sb.shadow_size = z(4)
	sb.shadow_offset = Vector2(0, z(3))
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	_body.add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(list)
	# Head: a band of dark wood with the pennant of the team.
	var head := _band(list, Color("#4a2d1c"))
	var pennant := Control.new()
	pennant.custom_minimum_size = Vector2(z(142), z(42))
	pennant.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pennant.mouse_filter = Control.MOUSE_FILTER_PASS
	pennant.tooltip_text = Loc.t("ui.team.rename")
	pennant.gui_input.connect(func(e): if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and Rect2(Vector2.ZERO, pennant.size).has_point(e.position): _rename(i))
	pennant.draw.connect(func(): _draw_pennant(pennant, i))
	head.add_child(pennant)
	var trip := GameState.team_trip(i)
	if trip.is_empty():
		var go := button(head, Loc.t("ui.team.goes" if active else "ui.team.let_go"), func(): GameState.choose_team(i), 19, active)
		go.custom_minimum_size = Vector2(z(130), z(38))
	else:
		var out := PaperBox.label(Loc.name_of("areas", trip.area), z(19), PaperBox.GOLD)
		out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(out)
	if GameState.teams.size() > 1 and trip.is_empty():
		button(head, Loc.t("ui.team.give_up"), func(): GameState.remove_team(i), 17).custom_minimum_size.y = z(38)
	var who := GameState.members(i)
	var ids := who.map(func(c): return c.id)
	var stage := TeamStage.new()
	stage.setup(i, who, ids.filter(func(id): return _seen_in_team.has(i) and not _seen_in_team[i].has(id)), z)
	stage.chosen.connect(func(c): show_character(c.id))
	stage.removed.connect(func(c): GameState.remove_from_team(i, c))
	stage.wanted.connect(_pick_member.bind(i))
	list.add_child(stage)
	_seen_in_team[i] = ids
	var form := _band(list, Color("#e8cf9a"))
	var places := Control.new()
	places.custom_minimum_size = Vector2(z(54), z(40))
	places.mouse_filter = Control.MOUSE_FILTER_IGNORE
	places.draw.connect(func(): _draw_formation(places, i, who.size()))
	form.add_child(places)
	var word := PaperBox.label(Loc.t("ui.team.formation"), z(19))
	word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	form.add_child(word)
	option(form, Formation.ids_for("team").map(func(id): return [id, Loc.name_of("formations", id)]), GameState.teams[i].formation, func(id): GameState.set_team_formation(i, id))


## A coloured strip across the card with things side by side.
func _band(list: Control, color: Color) -> HBoxContainer:
	var band := PanelContainer.new()
	var sb := _flat(color, 6)
	band.add_theme_stylebox_override("panel", sb)
	band.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(band)
	return row_in(band, 8)


func _draw_pennant(at: Control, team: int) -> void:
	var color := TeamStage.color_of(team)
	var text := GameState.team_name(team)
	var font := PaperBox.font()
	var px := z(24)
	while px > z(15) and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > at.size.x - z(90):
		px -= 1
	var wide_text := minf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, at.size.x - z(90))
	var w := minf(at.size.x, wide_text + z(90))
	var h := at.size.y
	var shape := PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w - z(14), h / 2.0), Vector2(w, h), Vector2(0, h)])
	at.draw_colored_polygon(shape, color)
	at.draw_rect(Rect2(0, 0, w - z(4), z(3)), color.lightened(0.28))
	at.draw_rect(Rect2(0, h - z(4), w - z(4), z(4)), color.darkened(0.3))
	shape.append(Vector2.ZERO)
	at.draw_polyline(shape, Color("#1f120b"), maxf(1.0, z(2)))
	var mid := Vector2(z(22), h / 2.0)
	at.draw_circle(mid, z(14), Color("#1f120b"))
	at.draw_circle(mid, z(12.5), PaperBox.GOLD)
	at.draw_string(PaperBox.font(), mid + Vector2(-z(14), z(8)), str(team + 1), HORIZONTAL_ALIGNMENT_CENTER, z(28), z(22), Color("#3a2012"))
	at.draw_string(PaperBox.font(), Vector2(z(42), h / 2.0 + px / 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, w - z(86), px, Color("#fff3d6"))
	# A small pencil: the name can be changed.
	var tip := Vector2(z(50) + wide_text, h / 2.0 + z(7))
	var along := Vector2(1, -1).normalized()
	at.draw_line(tip + along * z(5), tip + along * z(18), Color("#fff3d6"), z(5))
	at.draw_colored_polygon(PackedVector2Array([tip, tip + along * z(5) + along.orthogonal() * z(2.5), tip + along * z(5) - along.orthogonal() * z(2.5)]), PaperBox.GOLD)


## Small picture of the formation seen from above, front to the right.
func _draw_formation(at: Control, team: int, count: int) -> void:
	at.draw_rect(Rect2(Vector2.ZERO, at.size), Color("#4a2d1c"))
	var slots: Array = DB.get_entry("formations", GameState.teams[team].formation).get("slots", [])
	if slots.is_empty():
		return
	var ranks: Array = slots.map(func(s): return float(s.rank))
	var files: Array = slots.map(func(s): return float(s.file))
	var centre := Vector2((ranks.max() + ranks.min()) / 2.0, (files.max() + files.min()) / 2.0)
	var step := minf(z(13), minf((at.size.x - z(12)) / maxf(1.0, ranks.max() - ranks.min() + 0.4), (at.size.y - z(12)) / maxf(1.0, files.max() - files.min() + 0.4)))
	for i in slots.size():
		var p := at.size / 2.0 + Vector2(centre.x - ranks[i], files[i] - centre.y) * step
		at.draw_circle(p, step * 0.42, Color("#1f120b"))
		at.draw_circle(p, step * 0.32, TeamStage.color_of(team).lightened(0.25) if i < count else Color("#8d7460"))


func _rename(team: int) -> void:
	var list := open_sheet(Loc.t("ui.team.rename"))
	var field := LineEdit.new()
	field.name = "Field"
	field.text = String(GameState.teams[team].get("name", ""))
	field.placeholder_text = Loc.t("ui.team.team", {"n": team + 1})
	field.max_length = GameState.TEAM_NAME_MAX
	field.custom_minimum_size.y = z(52)
	field.add_theme_font_override("font", PaperBox.font())
	field.add_theme_font_size_override("font_size", z(26))
	for c in ["font_color", "caret_color"]:
		field.add_theme_color_override(c, PaperBox.TEXT)
	field.add_theme_color_override("font_placeholder_color", Color(PaperBox.SOFT, 0.6))
	for s in ["normal", "focus"]:
		field.add_theme_stylebox_override(s, card_box(PaperBox.CARD, 8))
	list.add_child(field)
	label(list, Loc.t("ui.team.rename_note", {"n": GameState.TEAM_NAME_MAX}), 17, PaperBox.SOFT)
	var save := func(_text := ""):
		var text := field.text
		close_sheet()
		GameState.set_team_name(team, text)
	field.text_submitted.connect(save)
	button(list, Loc.t("ui.team.save_name"), save, 22, true).custom_minimum_size.y = z(46)
	if not DisplayServer.is_touchscreen_available():
		field.grab_focus()  # on a phone the tap into the field brings the keyboard


func _pick_member(team: int) -> void:
	var list := open_sheet(Loc.t("ui.team.add_title", {"team": GameState.team_name(team)}))
	var others := GameState.roster.filter(func(c): return GameState.team_of(c) != team and not GameState.is_away(c))
	if others.is_empty():
		label(list, Loc.t("ui.team.nobody"), 20)
	# Those without a team first, a tap takes them in.
	others.sort_custom(func(a, b): return [GameState.team_of(a), -a.level()] < [GameState.team_of(b), -b.level()])
	for c: CharacterData in others:
		_char_row(list, c, func():
			close_sheet()
			GameState.add_to_team(team, c))


# --- Pieces ----------------------------------------------------------------------

## A line of text above everything, until the page changes.
func tell(text: String) -> void:
	_message = text
	_queue()


func _bar(parent: Control, share: float, text: String) -> void:
	var bar := Control.new()
	bar.custom_minimum_size.y = z(27)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(func():
		var edge := maxf(1.0, StyleArt.unit * 0.7)
		var room := Rect2(Vector2.ZERO, bar.size).grow(-edge)
		for r: Array in [[Rect2(edge, 0, bar.size.x - 2.0 * edge, bar.size.y), Color("#1c110a")], [Rect2(0, edge, bar.size.x, bar.size.y - 2.0 * edge), Color("#1c110a")], [room, Color("#4a3424")]]:
			bar.draw_rect(r[0], r[1])
		var full := Vector2(room.size.x * clampf(share, 0.0, 1.0), room.size.y)
		bar.draw_rect(Rect2(room.position, full), Color("#b87a22"))
		bar.draw_rect(Rect2(room.position, full * Vector2(1, 0.4)), Color("#dca540")))
	var l := PaperBox.label(text, z(19), Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color("#1c110a"))
	l.add_theme_constant_override("outline_size", z(5))
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(l)
	parent.add_child(bar)

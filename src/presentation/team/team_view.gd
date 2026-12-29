class_name TeamView
extends Control
## The team: characters (equipment on a figure, skills, values) and teams (who sets out with whom).
## Used as a tab and, with `overlay`, on top of a running battle; what is changed there counts once the
## team is back in town (GameState.come_home). Reads GameState and only calls GameState to change it.
## All sizes are written for a phone screen 540 wide and go through z().

signal closed

const OK := Color("#4f7a2a")

var overlay := false
## Scale of all sizes.
var k := 1.0
var _page := "chars"
var _sub := "gear"
var _char_id := ""
var _box: VBoxContainer
var _scroll: ScrollContainer
var _body: VBoxContainer
var _sheet: Control
var _queued := false
var _message := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PaperBox.make(12))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	_box = VBoxContainer.new()
	panel.add_child(_box)
	GameState.changed.connect(_queue)
	visibility_changed.connect(_queue)
	resized.connect(_queue)
	_queue()


func wide() -> bool:
	return size.x > size.y


func z(n: float) -> int:
	return maxi(1, roundi(n * k))


func character() -> CharacterData:
	var c := GameState.character(_char_id)
	return c if c != null else GameState.roster[0]


func show_character(id: String) -> void:
	_char_id = id
	_page = "chars"
	_scroll_to_top()


func _scroll_to_top() -> void:
	if _scroll != null:
		_scroll.scroll_vertical = 0
	_queue()


func _queue() -> void:
	if not _queued and is_visible_in_tree():
		_queued = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_queued = false
	if size.x < 10.0:
		return
	k = size.y / 560.0 if wide() else size.x / 540.0
	var at := _scroll.scroll_vertical if _scroll != null else 0
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_box.add_theme_constant_override("separation", z(8))
	_build_top()
	if GameState.is_away():
		label(_box, Loc.t("ui.team.away"), 18, PaperBox.ACCENT)
	if _message != "":
		label(_box, _message, 18, OK)
	if _page == "chars":
		_build_strip()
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
	else:
		_build_character(character())
	await get_tree().process_frame
	if _scroll != null:
		_scroll.scroll_vertical = at


# --- Frame -----------------------------------------------------------------------

func _build_top() -> void:
	var row := row_in(_box, 6)
	for page in ["chars", "teams"]:
		var b := button(row, Loc.t("ui.team.page_" + page), func():
			_page = page
			_message = ""
			_scroll_to_top(), 24, _page == page)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = z(44)
	if overlay:
		var x := button(row, Loc.t("ui.battle.close"), func(): closed.emit(), 22)
		x.custom_minimum_size = Vector2(z(110), z(44))


## All characters side by side; the badge names the team.
func _build_strip() -> void:
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_box.add_child(scroll)
	var row := row_in(scroll, 6)
	var order := GameState.roster.duplicate()
	order.sort_custom(func(a, b): return _team_order(a) < _team_order(b))
	for c: CharacterData in order:
		var b := _portrait_button(c, 78, func(): show_character(c.id), c == character())
		var team := GameState.team_of(c)
		var badge := PaperBox.label(Loc.t("ui.team.badge", {"n": team + 1}) if team >= 0 else "–", z(15), PaperBox.PAPER)
		var sb := StyleBoxFlat.new()
		sb.bg_color = PaperBox.ACCENT if team == GameState.team_index else PaperBox.SOFT
		sb.content_margin_left = z(4)
		sb.content_margin_right = z(4)
		badge.add_theme_stylebox_override("normal", sb)
		b.add_child(badge)
		row.add_child(b)


func _team_order(c: CharacterData) -> int:
	var t := GameState.team_of(c)
	return (t if t >= 0 else 99) * 1000 + GameState.roster.find(c)


func _portrait_button(c: CharacterData, side: float, tapped: Callable, chosen := false) -> Button:
	var b := Button.new()
	PaperBox.style_button(b, PaperBox.GOLD if chosen else PaperBox.CARD, z(18))
	b.custom_minimum_size = Vector2(z(side), z(side + 20))
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(tapped)
	var pic := CharacterPortrait.new()
	pic.setup(c)
	pic.position = Vector2(z(6), z(4))
	pic.size = Vector2(z(side - 12), z(side - 8))
	b.add_child(pic)
	var name := PaperBox.label(c.display_name, z(17))
	name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	name.offset_top = -z(22)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(name)
	return b


# --- One character ---------------------------------------------------------------

func _build_character(c: CharacterData) -> void:
	var cls := DB.get_entry("classes", c.active_class_id)
	var lvl := StatCalculator.character_level_info(c.xp)
	var cl := StatCalculator.class_level_info(int(c.class_xp.get(c.active_class_id, 0)))
	var into: Control = _body
	if wide() and _sub == "gear":  # lying screens: the figure on the left, everything else beside it
		var halves := row_in(_body, 12)
		var figure := _figure(c)
		var height := _scroll_height()
		figure.custom_minimum_size = Vector2(height * EquipmentFigure.DESIGN.x / EquipmentFigure.DESIGN.y, height)
		figure.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		halves.add_child(figure)
		into = VBoxContainer.new()
		into.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		into.add_theme_constant_override("separation", z(8))
		halves.add_child(into)
	var head := row_in(into, 10)
	var pic := CharacterPortrait.new()
	pic.setup(c, true)
	pic.custom_minimum_size = Vector2(z(84), z(104))
	head.add_child(pic)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", z(2))
	head.add_child(texts)
	label(texts, Loc.t("ui.team.name", {"name": c.display_name, "level": lvl.level}), 26, PaperBox.ACCENT)
	_bar(texts, float(lvl.into) / maxf(1.0, lvl.needed), Loc.t("ui.team.xp", {"into": lvl.into, "needed": lvl.needed}))
	var b := button(texts, Loc.t("ui.team.class_button", {"class": Loc.name_of("classes", c.active_class_id), "level": cl.level}), _pick_class, 21)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = z(38)
	if cls.has("trait"):
		label(into, Loc.t("ui.class.trait", {"name": Loc.name_of("class_traits", cls.trait), "desc": Loc.desc_of("class_traits", cls.trait)}), 17, PaperBox.SOFT)
	if GameState.has_open_changes(c):
		label(into, Loc.t("ui.team.waiting"), 17, PaperBox.ACCENT)
	var tabs := row_in(into, 4)
	for sub in ["gear", "skills", "values"]:
		var t := button(tabs, Loc.t("ui.team.sub_" + sub), func():
			_sub = sub
			_queue(), 21, _sub == sub)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.custom_minimum_size.y = z(40)
	match _sub:
		"gear": _build_gear(into, c)
		"skills": TeamSkills.new(self, c).build(into)
		"values": _build_values(into, c)


## Room left for the page, from the parts above it.
func _scroll_height() -> float:
	var used := 24.0
	for child in _box.get_children():
		if child != _scroll:
			used += maxf(z(24), child.get_combined_minimum_size().y) + z(8)
	return maxf(z(300), size.y - used)


func _figure(c: CharacterData) -> EquipmentFigure:
	var figure := EquipmentFigure.new()
	figure.c = c
	figure.custom_minimum_size = Vector2(z(470), z(526))
	figure.slot_tapped.connect(_pick_item)
	return figure


func _build_gear(into: Control, c: CharacterData) -> void:
	var sets := row_in(into, 4)
	var have := GameState.set_count()
	for i in GameState.MAX_SETS:
		var open := i < have
		var b := button(sets, Loc.t("ui.team.set" if open else "ui.team.set_locked", {"n": i + 1}), (func(): GameState.use_set(c, i)) if open else _explain_sets, 19, i == c.set_index)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = z(36)
		if not open:
			b.modulate.a = 0.6
	if not wide():
		var figure := _figure(c)
		figure.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		into.add_child(figure)
	var hands := ""
	if EquipmentFigure.two_handed(c):
		hands = "ui.team.both_hands"
	elif EquipmentFigure.offhand_types(c, "hand").is_empty():
		hands = "ui.team.no_offhand"
	if hands != "":
		label(into, Loc.t(hands), 17, PaperBox.SOFT)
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
	grid.add_theme_constant_override("h_separation", z(6))
	grid.add_theme_constant_override("v_separation", z(4))
	parent.add_child(grid)
	var rows := [[Loc.t("ui.team.hp"), "%d" % u.stats.hp], [Loc.t("ui.team.def"), "%.1f" % u.stats.def], [Loc.t("ui.team.res"), "%.1f" % u.stats.res]]
	for s in StatCalculator.STATS:
		rows.append([Loc.t("stat." + s), "%d" % roundi(u.stats[s])])
	rows.append([Loc.t("ui.team.crit"), "%.0f %%" % (100.0 * StatCalculator.crit_chance(u.stats.dex, u.crit_bonus))])
	for r: Array in rows:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _flat(PaperBox.CARD, 4))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(card)
		var line := row_in(card, 4)
		var name := PaperBox.label(r[0], z(17), PaperBox.SOFT)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name)
		line.add_child(PaperBox.label(r[1], z(20)))


func _build_values(parent: Control, c: CharacterData) -> void:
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
			_class_needs(parent, c, id)


func _class_needs(parent: Control, c: CharacterData, id: String) -> void:
	if ClassRules.is_unlocked(c, id):
		label(parent, Loc.t("ui.class.open", {"class": Loc.name_of("classes", id)}), 19, OK)
		return
	label(parent, Loc.name_of("classes", id), 19)
	for q in ClassRules.requirements(c, id):
		label(parent, "   " + q.text, 16, OK if q.ok else PaperBox.SOFT)


# --- Choices ---------------------------------------------------------------------

func _explain_sets() -> void:
	var list := open_sheet(Loc.t("ui.team.sets_title"))
	label(list, Loc.t("ui.team.sets_how", {"level": int(DB.bal("team/set_craft_level", 5)), "n": GameState.set_count(), "max": GameState.MAX_SETS}), 20)


## Everything that fits the slot and the class, also what others wear.
func _pick_item(slot: String, anchor: String) -> void:
	var c := character()
	var what := EquipmentFigure.place(c, slot, anchor)
	var title: String = Loc.t("ui.slotname." + (slot if anchor == "" else anchor))
	var list := open_sheet("%s: %s" % [title, c.display_name])
	if what.state == "none":
		label(list, Loc.t("ui.team.slot_none", {"class": Loc.name_of("classes", c.active_class_id)}), 20)
		return
	label(list, ", ".join(what.types.map(func(t): return Loc.name_of("item_categories", t))), 17, PaperBox.SOFT)
	if what.state == "both":
		label(list, Loc.t("ui.team.both_hands"), 18, PaperBox.ACCENT)
	var worn := GameState.worn_in(c, slot)
	if worn != "" and what.item == worn:
		var off := button(list, Loc.t("ui.team.take_off", {"item": Loc.name_of("items", worn)}), func():
			close_sheet()
			GameState.equip(c, "", slot), 20)
		off.custom_minimum_size.y = z(42)
	var rows := GameState.slot_choices(c, slot).filter(func(r): return what.types.is_empty() or what.types.has(InventoryModel.type_of(r.item)))
	var rank := func(r: Dictionary) -> int: return 0 if r.item == worn else 1 if r.free > 0 else 2
	rows.sort_custom(func(a, b): return rank.call(a) < rank.call(b) if rank.call(a) != rank.call(b) else Loc.name_of("items", a.item) < Loc.name_of("items", b.item))
	if rows.is_empty():
		label(list, Loc.t("ui.team.slot_empty"), 20)
	for r in rows:
		_item_row(list, c, slot, r)


func _item_row(list: Control, c: CharacterData, slot: String, r: Dictionary) -> void:
	var card := PanelContainer.new()
	var on: bool = GameState.worn_in(c, slot) == r.item
	card.add_theme_stylebox_override("panel", _flat(Color("#f3d98a") if on else PaperBox.CARD, 6))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_child(card)
	var line := row_in(card, 8)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(z(56), z(56))
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.draw.connect(func():
		icon.draw_rect(Rect2(Vector2.ZERO, icon.size), InventoryGrid.FIELD)
		InventoryGrid.draw_item(icon, r.item, Rect2(Vector2.ZERO, icon.size).grow(-z(4))))
	line.add_child(icon)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_child(texts)
	label(texts, Loc.name_of("items", r.item), 20)
	var about := about_item(r.item)
	if about != "":
		label(texts, about, 16, PaperBox.SOFT)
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
	return ", ".join(parts)


func _pick_class() -> void:
	var c := character()
	var list := open_sheet(Loc.t("ui.team.class_title", {"name": c.display_name}))
	var open := ClassRules.unlocked(c)
	for id in open:
		var b := button(list, Loc.t("ui.team.class_row", {"class": Loc.name_of("classes", id), "level": c.class_level(id)}), func():
			close_sheet()
			GameState.switch_class(c, id), 21, id == c.active_class_id)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = z(42)
	# What can come next: grown out of classes already played, and the crafts.
	var next := []
	for id in open:
		if c.class_xp.has(id) or id == c.active_class_id:
			next.append_array(ClassRules.followers(id).filter(func(f): return not open.has(f) and not next.has(f)))
	for group in [["ui.class.follow", next], ["ui.team.crafts", DB.get_all("classes").filter(func(x): return x.get("craft", false) and x.get("parents", []).is_empty() and not open.has(x.id)).map(func(x): return x.id)]]:
		if group[1].is_empty():
			continue
		heading(list, Loc.t(group[0]))
		for id in group[1]:
			_class_needs(list, c, id)


# --- Teams -----------------------------------------------------------------------

func _build_teams() -> void:
	label(_body, Loc.t("ui.team.teams_note"), 17, PaperBox.SOFT)
	for i in GameState.teams.size():
		_team_card(i)
	var free := GameState.roster.filter(func(c): return GameState.team_of(c) < 0)
	if not free.is_empty():
		heading(_body, Loc.t("ui.team.without"))
		var row := HFlowContainer.new()
		_body.add_child(row)
		for c: CharacterData in free:
			row.add_child(_portrait_button(c, 78, func(): show_character(c.id)))
	if GameState.teams.size() < int(DB.bal("team/teams_max", 5)):
		button(_body, Loc.t("ui.team.new_team"), GameState.add_team, 21).custom_minimum_size.y = z(44)


func _team_card(i: int) -> void:
	var active := i == GameState.team_index
	var card := PanelContainer.new()
	var sb := _flat(PaperBox.CARD, 8)
	sb.border_color = PaperBox.ACCENT if active else Color("#d9bd88")
	sb.set_border_width_all(z(3))
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	_body.add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", z(8))
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(list)
	var head := row_in(list, 8)
	var title := PaperBox.label(Loc.t("ui.team.team", {"n": i + 1}), z(24), PaperBox.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var go := button(head, Loc.t("ui.team.goes" if active else "ui.team.let_go"), func(): GameState.choose_team(i), 19, active)
	go.custom_minimum_size = Vector2(z(150), z(38))
	if GameState.teams.size() > 1:
		button(head, Loc.t("ui.team.give_up"), func(): GameState.remove_team(i), 17).custom_minimum_size.y = z(38)
	var row := row_in(list, 6)
	var side := 88.0
	var who := GameState.members(i)
	for n in int(DB.bal("team/slots_max", 5)):
		if n < who.size():
			var c: CharacterData = who[n]
			var cell := VBoxContainer.new()
			cell.add_theme_constant_override("separation", z(3))
			row.add_child(cell)
			cell.add_child(_portrait_button(c, side, func(): show_character(c.id)))
			var info := PaperBox.label(Loc.name_of("classes", c.active_class_id), z(14), PaperBox.SOFT)
			info.custom_minimum_size.x = z(side)
			info.clip_text = true
			info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(info)
			var minus := button(cell, "–", func(): GameState.remove_from_team(i, c), 24)
			PaperBox.style_button(minus, PaperBox.PAPER, z(24), PaperBox.ACCENT)
			minus.custom_minimum_size = Vector2(z(side), z(32))
			minus.tooltip_text = Loc.t("ui.team.minus")
		else:
			var open := n < GameState.team_slots()
			var b := Button.new()
			PaperBox.style_button(b, PaperBox.PAPER if open else Color("#e3d2ab"), z(40 if open else 14), PaperBox.ACCENT if open else PaperBox.SOFT)
			b.text = "+" if open else Loc.t("ui.team.later")
			b.disabled = not open
			b.custom_minimum_size = Vector2(z(side), z(side + 20))
			b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			b.mouse_filter = Control.MOUSE_FILTER_PASS
			b.pressed.connect(_pick_member.bind(i))
			row.add_child(b)
	var form := row_in(list, 8)
	form.add_child(PaperBox.label(Loc.t("ui.team.formation"), z(19)))
	option(form, Formation.ids_for("team").map(func(id): return [id, Loc.name_of("formations", id)]), GameState.teams[i].formation, func(id): GameState.set_team_formation(i, id))


func _pick_member(team: int) -> void:
	var list := open_sheet(Loc.t("ui.team.add_title", {"n": team + 1}))
	var others := GameState.roster.filter(func(c): return GameState.team_of(c) != team)
	if others.is_empty():
		label(list, Loc.t("ui.team.nobody"), 20)
	for c: CharacterData in others:
		var t := GameState.team_of(c)
		var line := row_in(list, 8)
		line.add_child(_portrait_button(c, 70, func(): pass))
		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(texts)
		label(texts, Loc.t("ui.team.name", {"name": c.display_name, "level": c.level()}), 21)
		label(texts, Loc.name_of("classes", c.active_class_id), 17, PaperBox.SOFT)
		label(texts, Loc.t("ui.team.now_in", {"n": t + 1}) if t >= 0 else Loc.t("ui.team.no_team"), 16, PaperBox.ACCENT if t >= 0 else OK)
		_action(line, "+", func():
			close_sheet()
			GameState.add_to_team(team, c))


# --- Pieces ----------------------------------------------------------------------

## A window from below with a list; returns the list.
func open_sheet(title: String) -> VBoxContainer:
	close_sheet()
	_sheet = Control.new()
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_sheet)
	var shade := ColorRect.new()
	shade.color = Color("#14131c", 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e): if e is InputEventMouseButton and not e.pressed: close_sheet())
	_sheet.add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PaperBox.make(12))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_top = 6 if wide() else size.y * 0.22
	if wide():
		panel.offset_left = size.x * 0.2
		panel.offset_right = -size.x * 0.2
	_sheet.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", z(8))
	panel.add_child(box)
	var head := row_in(box, 8)
	label(head, title, 25, PaperBox.ACCENT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button(head, Loc.t("ui.battle.close"), close_sheet, 20).custom_minimum_size = Vector2(z(110), z(40))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", z(6))
	scroll.add_child(list)
	return list


func close_sheet() -> void:
	if _sheet != null:
		_sheet.queue_free()
		_sheet = null


## A line of text above everything, until the page changes.
func tell(text: String) -> void:
	_message = text
	_queue()


func row_in(parent: Control, gap: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", z(gap))
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(row)
	return row


func label(parent: Control, text: String, font_size: float, color := PaperBox.TEXT) -> Label:
	var l := PaperBox.label(text, z(font_size), color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func heading(parent: Control, text: String) -> void:
	label(parent, text, 22, PaperBox.ACCENT)


func button(parent: Control, text: String, cb: Callable, font_size: float, strong := false) -> Button:
	var b := Button.new()
	b.text = text
	PaperBox.style_button(b, PaperBox.GOLD if strong else PaperBox.CARD, z(font_size))
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## A choice out of [[id, text]]; `picked` gets the id.
func option(parent: Control, entries: Array, current: Variant, picked: Callable) -> OptionButton:
	var o := OptionButton.new()
	PaperBox.style_button(o, PaperBox.PAPER, z(18))
	o.fit_to_longest_item = false
	o.clip_text = true
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.custom_minimum_size.y = z(34)
	o.mouse_filter = Control.MOUSE_FILTER_PASS
	for e: Array in entries:
		o.add_item(e[1])
		o.set_item_metadata(o.item_count - 1, e[0])
		if e[0] == current:
			o.select(o.item_count - 1)
	var popup := o.get_popup()
	popup.add_theme_font_override("font", PaperBox.font())
	popup.add_theme_font_size_override("font_size", z(21))
	popup.add_theme_constant_override("v_separation", z(8))
	popup.add_theme_stylebox_override("panel", PaperBox.make(8))
	popup.add_theme_stylebox_override("hover", _flat(PaperBox.GOLD, 2))
	for c in ["font_color", "font_hover_color"]:
		popup.add_theme_color_override(c, PaperBox.TEXT)
	o.item_selected.connect(func(i): picked.call(o.get_item_metadata(i)))
	parent.add_child(o)
	return o


func _flat(color: Color, margin: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_content_margin_all(z(margin))
	return sb


func _bar(parent: Control, share: float, text: String) -> void:
	var bar := Control.new()
	bar.custom_minimum_size.y = z(18)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(func():
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), PaperBox.CARD)
		bar.draw_rect(Rect2(0, 0, bar.size.x * clampf(share, 0.0, 1.0), bar.size.y), PaperBox.GOLD))
	var l := PaperBox.label(text, z(15))
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(l)
	parent.add_child(bar)

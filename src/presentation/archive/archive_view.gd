class_name ArchiveView
extends PaperPage
## "Archive" tab: classes by family, skills with filters, monsters. How much shows of each follows
## Archive (shadow, hint, exact conditions, known). Read only; a tap opens the details.

const OK := Color("#4f7a2a")
const DARK := Color(0, 0, 0, 0.42)
const PAGE := 30  # skills built at a time

var _page := "classes"
var _family := ""
var _who := ""  # character whose progress shows
var _kind := ""
var _weapon := ""
var _element := ""
var _shown := PAGE
var _scroll: ScrollContainer
var _strip: ScrollContainer
var _list: VBoxContainer
var _skills := {}


func _ready() -> void:
	super()
	GameState.changed.connect(func(): _skills = {})


func _build() -> void:
	var at := _scroll.scroll_vertical if _scroll != null else 0
	var strip_at := _strip.scroll_horizontal if _strip != null else 0
	_strip = null
	if _skills.is_empty():
		_skills = Archive.skills(GameState.roster, _owned())
	var tabs := row_in(_box, 6)
	for page in ["classes", "skills", "monsters"]:
		var b := button(tabs, Loc.t("archive.tab." + page), func():
			_page = page
			_top(), 22, page == _page)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = z(46)
	if _page == "classes":
		_build_families()
	elif _page == "skills":
		_build_filters()
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", z(7))
	_scroll.add_child(_list)
	match _page:
		"classes": _build_classes()
		"skills": _build_skills()
		"monsters": _build_monsters()
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = at
	if is_instance_valid(_strip):
		_strip.scroll_horizontal = strip_at


func _top() -> void:
	if _scroll != null:
		_scroll.scroll_vertical = 0
	_shown = PAGE
	_queue()


func _owned() -> Array:
	var out: Array = GameState.inventory.keys()
	for c in GameState.roster:
		out.append_array([c.weapon_id, c.offhand_id])
	return out.map(func(i): return String(i).get_slice("+", 0))


func _stage(id: String) -> int:
	return Archive.class_stage(GameState.roster, id, GameState.house_stage("library") >= 3)


# --- Classes ---------------------------------------------------------------------

func _person() -> CharacterData:
	var c := GameState.character(_who)
	return c if c != null else GameState.roster[0]


func _build_families() -> void:
	if _family == "":
		_family = ClassRules.lineage(_person().active_class_id)[-1]
	_strip = ScrollContainer.new()
	_strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_strip.custom_minimum_size.y = z(66)
	_box.add_child(_strip)
	var row := row_in(_strip, 6)
	for id in Archive.roots():
		var b := button(row, "", func():
			_family = id
			_top(), 18, id == _family)
		b.custom_minimum_size = Vector2(z(62), z(62))
		b.tooltip_text = Loc.name_of("classes", id)
		var pic := _class_picture(id, 54, _stage(id) < Archive.KNOWN)
		pic.position = Vector2(z(4), z(4))
		b.add_child(pic)


## Head of a class on a dark field; a class nobody can play yet is only a shadow.
func _class_picture(id: String, side: float, shadow: bool) -> Control:
	var c := CharacterData.new()
	# The three classes of the start show the well-known figures.
	var starter := DB.get_all("characters").filter(func(x): return x.get("active_class", x.get("class", "")) == id)
	c.id = "archive_" + id if starter.is_empty() else starter[0].id
	c.body = "male"
	c.hair = GameState.roster[0].hair
	c.active_class_id = id
	var pic := CharacterPortrait.new()
	pic.setup(c)
	pic.modulate = DARK if shadow else Color.WHITE
	return _framed(pic, side, "#d9c69c" if shadow else "#4a3322")


func _framed(pic: Control, side: float, field: String, edge := "#b98d4a") -> Control:
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(z(side), z(side))
	frame.size = frame.custom_minimum_size
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func():
		frame.draw_rect(Rect2(Vector2.ZERO, frame.size), Color(edge))
		frame.draw_rect(Rect2(Vector2.ZERO, frame.size).grow(-z(3)), Color(field)))
	pic.position = Vector2(z(4), z(4))
	pic.size = frame.size - Vector2(z(8), z(8))
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	return frame


## A card to tap: picture on the left, lines [text, size, colour] beside it. Returns the text column.
func _card(pic: Control, lines: Array, tapped: Callable, strong := false) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _flat(Color("#f3d77f") if strong else PaperBox.CARD, 7))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	_list.add_child(card)
	return _fill_card(card, pic, lines, tapped)


func _fill_card(card: Control, pic: Control, lines: Array, tapped: Callable) -> VBoxContainer:
	var row := row_in(card, 10)
	row.add_child(pic)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	for l: Array in lines:
		label(texts, l[0], l[1], l[2])
	if tapped.is_valid():
		var b := Button.new()
		b.flat = true
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(tapped)
		card.add_child(b)
	return texts


func _build_classes() -> void:
	var all := Archive.family(_family)
	var stages := {}
	for id in all:
		stages[id] = _stage(id)
	var head := row_in(_list, 8)
	label(head, Loc.t("archive.family", {"class": Loc.name_of("classes", _family)}), 26, PaperBox.ACCENT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(PaperBox.label(Loc.t("archive.count", {"n": all.filter(func(id): return stages[id] == Archive.KNOWN).size(), "all": all.size()}), z(18), PaperBox.SOFT))
	var who := row_in(_list, 8)
	who.add_child(PaperBox.label(Loc.t("archive.progress_of"), z(18), PaperBox.SOFT))
	option(who, GameState.roster.map(func(c): return [c.id, c.display_name]), _person().id, func(id):
		_who = id
		_queue())
	for stage in [Archive.KNOWN, Archive.EXACT, Archive.HINT]:
		var ids := all.filter(func(id): return stages[id] == stage)
		if ids.is_empty():
			continue
		if stage != Archive.KNOWN:
			heading(_list, Loc.t("archive.stage.exact" if stage == Archive.EXACT else "archive.stage.hint"))
		for id in ids:
			_class_card(id, stage)
	var dark := all.filter(func(id): return stages[id] == Archive.SHADOW)
	if dark.is_empty():
		return
	heading(_list, Loc.t("archive.stage.shadow"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", z(6))
	flow.add_theme_constant_override("v_separation", z(6))
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	_list.add_child(flow)
	for id in dark:
		flow.add_child(_class_picture(id, 52, true))
	label(_list, Loc.t("archive.dark_classes", {"n": dark.size()}), 17, PaperBox.SOFT)


func _class_card(id: String, stage: int) -> void:
	var c := _person()
	var lines := [[Loc.name_of("classes", id), 22, PaperBox.TEXT]]
	if stage == Archive.KNOWN:
		var players := GameState.roster.filter(func(x): return x.class_xp.has(id) or x.active_class_id == id)
		players.sort_custom(func(a, b): return a.class_level(id) > b.class_level(id))
		var names := players.slice(0, 3).map(func(x): return Loc.t("ui.team.class_row", {"class": x.display_name, "level": x.class_level(id)}))
		lines.append([" · ".join(names) if not names.is_empty() else Loc.t("archive.unplayed"), 17, PaperBox.SOFT])
		if not ClassRules.is_unlocked(c, id):
			lines.append([Loc.t("archive.not_for", {"name": c.display_name}), 17, PaperBox.ACCENT])
	elif stage == Archive.EXACT:
		for q in ClassRules.requirements(c, id):
			lines.append([("✓ " if q.ok else "") + q.text, 17, OK if q.ok else PaperBox.SOFT])
	else:
		lines.append([Archive.class_hint(GameState.roster, id), 17, PaperBox.SOFT])
	_card(_class_picture(id, 58, stage < Archive.KNOWN), lines, _show_class.bind(id), id == c.active_class_id)


func _show_class(id: String) -> void:
	var stage := _stage(id)
	var k := DB.get_entry("classes", id)
	var list := open_sheet(Loc.name_of("classes", id))
	var top := row_in(list, 10)
	top.add_child(_class_picture(id, 84, stage < Archive.KNOWN))
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(texts)
	if stage < Archive.EXACT:
		label(texts, Archive.class_hint(GameState.roster, id), 19)
		label(list, Loc.t("archive.more_later"), 17, PaperBox.SOFT)
		return
	label(texts, Loc.t("archive.weapons", {"list": ", ".join(k.get("weapon_types", []).map(func(w): return Loc.name_of("weapon_types", w)))}), 18)
	if k.has("trait"):
		label(texts, Loc.t("ui.class.trait", {"name": Loc.name_of("class_traits", k.trait), "desc": Loc.desc_of("class_traits", k.trait)}), 17, PaperBox.SOFT)
	var needs := ClassRules.requirements(_person(), id)
	if not needs.is_empty():
		heading(list, Loc.t("archive.needs", {"name": _person().display_name}))
		for q in needs:
			label(list, ("✓ " if q.ok else "· ") + q.text, 18, OK if q.ok else PaperBox.TEXT)
	var own := DB.get_all("skills").filter(func(s): return _skills.has(s.id) and LearningSystem.bound_to(s).has(id))
	if not own.is_empty():
		heading(list, Loc.t("archive.own_skills"))
		var known := own.filter(func(s): return _skills[s.id].stage >= Archive.HINT)
		for s in known:
			button(list, Loc.name_of("skills", s.id) + ("  ✓" if _skills[s.id].stage == Archive.KNOWN else ""), _show_skill.bind(s.id), 20).alignment = HORIZONTAL_ALIGNMENT_LEFT
		if known.size() < own.size():
			label(list, Loc.t("archive.dark_skills", {"n": own.size() - known.size()}), 17, PaperBox.SOFT)
	_leads_to(list, ClassRules.followers(id))


func _leads_to(list: Control, ids: Array) -> void:
	if ids.is_empty():
		return
	heading(list, Loc.t("archive.leads_to"))
	var dark := 0
	for f in ids:
		if _stage(f) == Archive.SHADOW:
			dark += 1
			continue
		button(list, Loc.name_of("classes", f), _show_class.bind(f), 20).alignment = HORIZONTAL_ALIGNMENT_LEFT
	if dark > 0:
		label(list, Loc.t("archive.dark_classes", {"n": dark}), 17, PaperBox.SOFT)


# --- Skills ----------------------------------------------------------------------

func _build_filters() -> void:
	var row := row_in(_box, 5)
	for kind in ["", "active", "passive", "fusion"]:
		var b := button(row, Loc.t("archive.kind." + (kind if kind != "" else "all")), func():
			_kind = kind
			_top(), 19, kind == _kind)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = z(38)
	var second := row_in(_box, 6)
	var weapons := {}
	var elements := {}
	for id in _skills:
		var s := DB.get_entry("skills", id)
		for w in s.get("requires_weapon", []):
			weapons[w] = Loc.name_of("weapon_types", w)
		if s.has("element"):
			elements[s.element] = Loc.name_of("elements", s.element)
	option(second, [["", Loc.t("archive.all_weapons")]] + _by_name(weapons), _weapon, func(id):
		_weapon = id
		_top())
	option(second, [["", Loc.t("archive.all_elements")]] + _by_name(elements), _element, func(id):
		_element = id
		_top())


func _by_name(names: Dictionary) -> Array:
	var out := names.keys().map(func(id): return [id, names[id]])
	out.sort_custom(func(a, b): return a[1] < b[1])
	return out


## Skills under the chosen filters, the best known first.
func matching() -> Array:
	var out := _skills.keys().filter(func(id):
		var s := DB.get_entry("skills", id)
		var fusion: bool = s.get("skill_tier", "base") != "base"
		return (_kind == "" or (fusion if _kind == "fusion" else s.kind == _kind and not fusion)) \
			and (_weapon == "" or s.get("requires_weapon", []).has(_weapon)) and (_element == "" or s.get("element", "") == _element))
	var order := {}
	for i in out.size():
		order[out[i]] = i - int(_skills[out[i]].stage) * 10000
	out.sort_custom(func(a, b): return order[a] < order[b])
	return out


func _build_skills() -> void:
	var found := matching()
	var lit := found.filter(func(id): return _skills[id].stage > Archive.SHADOW)
	label(_list, Loc.t("archive.count", {"n": found.filter(func(id): return _skills[id].stage == Archive.KNOWN).size(), "all": found.size()}), 18, PaperBox.SOFT)
	var stage := -1
	for id in lit.slice(0, _shown):
		var info: Dictionary = _skills[id]
		if info.stage != stage:
			stage = info.stage
			heading(_list, Loc.t(["", "archive.skill_stage.hint", "archive.skill_stage.exact", "archive.skill_stage.known"][stage]))
		var s := DB.get_entry("skills", id)
		var about := _short(s)
		if stage < Archive.KNOWN:
			about = Archive.skill_source(id, info, GameState.roster)
		_card(_skill_picture(id), [[Loc.name_of("skills", id), 22, PaperBox.TEXT], [about, 17, PaperBox.SOFT]], _show_skill.bind(id))
	if lit.size() > _shown:
		button(_list, Loc.t("archive.more", {"n": lit.size() - _shown}), func():
			_shown += PAGE
			_queue(), 20).custom_minimum_size.y = z(44)
	if found.size() > lit.size():
		label(_list, Loc.t("archive.dark_skills", {"n": found.size() - lit.size()}), 17, PaperBox.SOFT)


## The item that teaches a skill or the weapon it needs, framed in the colour of its element.
func _skill_picture(id: String, side := 54.0) -> Control:
	var s := DB.get_entry("skills", id)
	var info: Dictionary = _skills[id]
	var shadow: bool = info.stage < Archive.EXACT
	var pic := Control.new()
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var item: String = info.items[0] if not info.items.is_empty() else ""
	var weapons: Array = s.get("requires_weapon", [])
	var off: Array = s.get("requires_offhand", [])
	var letter := PaperBox.label(Loc.name_of("skills", id).substr(0, 1), z(28), Color("#f1e2bf"))
	if item == "" and weapons.is_empty() and off.is_empty():
		letter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pic.add_child(letter)
	else:
		letter.queue_free()
	pic.draw.connect(func():
		var r := Rect2(Vector2.ZERO, pic.size)
		if item != "":
			InventoryGrid.draw_item(pic, item, r)
		elif not weapons.is_empty() or not off.is_empty():
			InventoryGrid.draw_type(pic, (weapons + off)[0], r))
	pic.modulate = DARK if shadow else Color.WHITE
	var color: Color = UnitIcon.ELEMENT_COLORS.get(s.get("element", ""), Color("#b98d4a"))
	return _framed(pic, side, "#d9c69c" if shadow else "#4a3322", color.to_html(false))


## Kind, element and weapon in one line.
func _short(s: Dictionary) -> String:
	var parts := [Loc.t("archive.kind." + ("fusion" if s.get("skill_tier", "base") != "base" else String(s.kind)))]
	if s.has("element"):
		parts.append(Loc.name_of("elements", s.element))
	parts.append_array(s.get("requires_weapon", []).slice(0, 2).map(func(w): return Loc.name_of("weapon_types", w)))
	return ", ".join(parts)


func _show_skill(id: String) -> void:
	var s := DB.get_entry("skills", id)
	var info: Dictionary = _skills[id]
	var list := open_sheet(Loc.name_of("skills", id))
	var top := row_in(list, 10)
	top.add_child(_skill_picture(id, 64))
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(texts)
	label(texts, _short(s), 18, PaperBox.SOFT)
	if info.stage >= Archive.EXACT:
		if s.has("scaling") and float(s.scaling.base) > 0.0:
			var sc: Dictionary = s.scaling
			var line := "%d %% %s" % [roundi(100.0 * float(sc.base)), Loc.t("stat." + sc.stat)]
			if sc.has("secondary_stat"):
				line += " + %d %% %s" % [roundi(100.0 * float(sc.secondary_ratio)), Loc.t("stat." + sc.secondary_stat)]
			if s.has("range"):
				line += ", " + Loc.t("archive.reach", {"n": int(s.range[1]), "rounds": int(s.get("cooldown", 0))})
			label(texts, line, 18)
		if Loc.desc_of("skills", id) != "":
			label(list, Loc.desc_of("skills", id), 19)
	heading(list, Loc.t("archive.source"))
	label(list, Archive.skill_source(id, info, GameState.roster), 19)
	var bound := LearningSystem.bound_to(s)
	if not bound.is_empty():
		label(list, Loc.t("archive.for_classes", {"list": ", ".join(bound.map(func(b): return Loc.name_of("classes", b) if _stage(b) > Archive.SHADOW else "???"))}), 18, PaperBox.SOFT)
	if info.stage < Archive.EXACT:
		label(list, Loc.t("archive.more_later"), 17, PaperBox.SOFT)
		return
	var people := []
	for c in GameState.roster:
		if c.is_learned(id):
			people.append([c.display_name + ": " + Loc.t("archive.level", {"n": LearningSystem.skill_level(c, id)}), OK])
		elif c.knew(id):
			people.append([c.display_name + ": " + Loc.t("archive.spent"), PaperBox.SOFT])
		elif c.skills.has(id) and int(c.skill_state(id).progress) > 0:
			var p := LearningSystem.learn_progress(c, id)
			people.append(["%s: %d/%d" % [c.display_name, p.x, p.y], PaperBox.TEXT])
	if not people.is_empty():
		heading(list, Loc.t("archive.people"))
		for p: Array in people:
			label(list, p[0], 18, p[1])
	var into := {}
	for r in DB.get_all("fusions"):
		if r.inputs.has(id):
			into[r.result] = true
	var lit := into.keys().filter(func(x): return _skills[x].stage > Archive.SHADOW)
	if not into.is_empty():
		heading(list, Loc.t("archive.fuses_into"))
		for x in lit:
			button(list, Loc.name_of("skills", x), _show_skill.bind(x), 20).alignment = HORIZONTAL_ALIGNMENT_LEFT
		if lit.size() < into.size():
			label(list, Loc.t("archive.dark_skills", {"n": into.size() - lit.size()}), 17, PaperBox.SOFT)
	_leads_to(list, DB.get_all("classes").filter(func(k): return k.get("requires", {}).get("skills", []).has(id)).map(func(k): return k.id))


# --- Monsters --------------------------------------------------------------------

func _build_monsters() -> void:
	var all := DB.get_all("monsters")
	var known := all.filter(func(m): return GameState.known_monsters.has(m.id))
	label(_list, Loc.t("archive.count", {"n": known.size(), "all": all.size()}), 18, PaperBox.SOFT)
	for m in known:
		var about := BookWindow.about(m)
		_card(_monster_picture(m.id, false), [[about[0], 22, PaperBox.TEXT], [about[1], 17, PaperBox.SOFT]], Callable())
	if known.size() == all.size():
		return
	heading(_list, Loc.t("archive.stage.shadow"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", z(6))
	flow.add_theme_constant_override("v_separation", z(6))
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	_list.add_child(flow)
	for m in all:
		if not known.has(m):
			flow.add_child(_monster_picture(m.id, true))
	label(_list, Loc.t("archive.dark_monsters"), 17, PaperBox.SOFT)


func _monster_picture(id: String, shadow: bool) -> Control:
	var sheet: Dictionary = CombatantFactory.from_monster(id, 1).msprite
	var pic := Control.new()
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not sheet.is_empty() and ResourceLoader.exists(sheet.get("file", "")):
		var tex: Texture2D = load(sheet.file)
		pic.draw.connect(func():
			var src := UnitIcon.crop(sheet, tex)
			var s := minf(pic.size.x / src.size.x, pic.size.y / src.size.y)
			pic.draw_texture_rect_region(tex, Rect2((pic.size - src.size * s) / 2.0, src.size * s), src))
	pic.modulate = DARK if shadow else Color.WHITE
	return _framed(pic, 58, "#d9c69c" if shadow else "#4a3322")

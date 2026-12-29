extends HBoxContainer
## "Team" tab: pick a character, switch class, equip a weapon, see skills and learning
## progress, fuse skills, set the basic skill's rule, the 5 active slots (skill + condition +
## target) and passives.
## Reads state from GameState and only calls GameState to change it.

var _selected := 0
var _char_buttons: Array[Button] = []
var _inventory_label: Label
var _scroll: ScrollContainer
var _content: VBoxContainer
var _rebuild_queued := false


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 92
	add_child(left)
	var group := ButtonGroup.new()
	for i in GameState.roster.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_select.bind(i))
		left.add_child(b)
		_char_buttons.append(b)
	_char_buttons[0].button_pressed = true
	# Team formation: start positions in battle; member 1 takes place 1, and so on.
	var f_title := Label.new()
	f_title.text = Loc.t("ui.team.formation")
	f_title.add_theme_color_override("font_color", Color("#ffd75e"))
	left.add_child(f_title)
	var formation := OptionButton.new()
	formation.tooltip_text = Loc.t("ui.team.formation_tooltip")
	for id in Formation.ids_for("team"):
		formation.add_item(Loc.name_of("formations", id))
		formation.set_item_metadata(formation.item_count - 1, id)
		if id == GameState.formation_id:
			formation.select(formation.item_count - 1)
	formation.item_selected.connect(func(i): GameState.set_formation(formation.get_item_metadata(i)))
	left.add_child(formation)
	var inv_title := Label.new()
	inv_title.text = Loc.t("ui.team.inventory")
	inv_title.add_theme_color_override("font_color", Color("#ffd75e"))
	left.add_child(inv_title)
	_inventory_label = Label.new()
	_inventory_label.add_theme_font_size_override("font_size", 7)
	_inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_inventory_label.custom_minimum_size.x = 92
	left.add_child(_inventory_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(spacer)
	var reset := Button.new()
	reset.text = Loc.t("ui.team.new_game")
	reset.pressed.connect(_confirm_reset)
	left.add_child(reset)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_content)

	GameState.changed.connect(_queue_rebuild)
	_rebuild()


func _select(i: int) -> void:
	_selected = i
	_scroll.scroll_vertical = 0
	_queue_rebuild()


func _queue_rebuild() -> void:
	if not _rebuild_queued:
		_rebuild_queued = true
		_rebuild.call_deferred()


func _char() -> CharacterData:
	return GameState.roster[clampi(_selected, 0, GameState.roster.size() - 1)]


func _rebuild() -> void:
	_rebuild_queued = false
	var keep_scroll := _scroll.scroll_vertical
	for i in _char_buttons.size():
		var c: CharacterData = GameState.roster[i]
		_char_buttons[i].text = Loc.t("ui.team.char_button", {"name": c.display_name, "level": c.level(), "class": Loc.name_of("classes", c.active_class_id)})
	# Only the weapons the selected character's class can use; the full list is the Inventory tab.
	var c_sel := _char()
	var types: Array = DataRegistry.get_entry("classes", c_sel.active_class_id).get("weapon_types", [])
	var inv := [Loc.t("ui.team.weapons_for", {"class": Loc.name_of("classes", c_sel.active_class_id)})]
	for item_id in GameState.inventory:
		if not types.has(DataRegistry.get_entry("items", item_id).get("weapon_type", "")):
			continue
		var total := int(GameState.inventory[item_id])
		inv.append("%s %d/%d" % [Loc.name_of("items", item_id), total - GameState.equipped_count(item_id), total])
	_inventory_label.text = "\n".join(inv) + "\n" + Loc.t("ui.team.free_total")
	for child in _content.get_children():
		child.queue_free()
	_build_character(_char())
	await get_tree().process_frame
	_scroll.scroll_vertical = keep_scroll


# --- Sections --------------------------------------------------------------------

func _build_character(c: CharacterData) -> void:
	var lvl := StatCalculator.character_level_info(c.xp)
	var head := _row()
	var portrait := LayeredSprite.new()
	portrait.custom_minimum_size = Vector2(30, 42)
	portrait.set_layers(Appearance.layers_for(c))
	head.add_child(portrait)
	var title := Label.new()
	title.text = Loc.t("ui.team.title", {"name": c.display_name, "level": lvl.level, "into": lvl.into, "needed": lvl.needed})
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color("#ffd75e"))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)

	var row := _row()
	_small(row, Loc.t("ui.team.class"))
	var class_opt := OptionButton.new()
	for cls in DataRegistry.get_all("classes"):
		var open := ClassRules.is_unlocked(c, cls.id)
		class_opt.add_item(Loc.name_of("classes", cls.id) + ("" if open else Loc.t("ui.class.locked")))
		class_opt.set_item_metadata(class_opt.item_count - 1, cls.id)
		class_opt.set_item_disabled(class_opt.item_count - 1, not open)
		if cls.id == c.active_class_id:
			class_opt.select(class_opt.item_count - 1)
	class_opt.item_selected.connect(func(i): GameState.switch_class(c, class_opt.get_item_metadata(i)))
	row.add_child(class_opt)
	var cl := StatCalculator.class_level_info(int(c.class_xp.get(c.active_class_id, 0)))
	_small(row, Loc.t("ui.team.class_level", {"level": cl.level, "into": cl.into, "needed": cl.needed, "bonus": "%.1f" % (100.0 * StatCalculator.class_level_bonus(cl.level))}))

	var trait_id: String = DataRegistry.get_entry("classes", c.active_class_id).get("trait", "")
	if trait_id != "":
		_label(Loc.t("ui.class.trait", {"name": Loc.name_of("class_traits", trait_id), "desc": Loc.desc_of("class_traits", trait_id)}), 7, Color("#c8e0a0"))

	row = _row()
	_small(row, Loc.t("ui.team.weapon"))
	var weapon_opt := OptionButton.new()
	weapon_opt.add_item(Loc.t("ui.team.no_weapon"))
	weapon_opt.set_item_metadata(0, "")
	for item_id in GameState.equippable_items(c):
		weapon_opt.add_item(Loc.name_of("items", item_id))
		weapon_opt.set_item_metadata(weapon_opt.item_count - 1, item_id)
		if item_id == c.weapon_id:
			weapon_opt.select(weapon_opt.item_count - 1)
	weapon_opt.item_selected.connect(func(i): GameState.equip(c, weapon_opt.get_item_metadata(i)))
	row.add_child(weapon_opt)
	for slot in [["armor", "armor_types", "ui.team.armor", c.armor_id], ["offhand", "offhand_types", "ui.team.offhand", c.offhand_id], ["head", "head_types", "ui.team.head", c.head_id],
			["hands", "hands_types", "ui.team.hands", c.gear.get("hands", "")], ["feet", "feet_types", "ui.team.feet", c.gear.get("feet", "")],
			["ear1", "", "ui.team.ear1", c.gear.get("ear1", "")], ["ear2", "", "ui.team.ear2", c.gear.get("ear2", "")],
			["neck", "", "ui.team.neck", c.gear.get("neck", "")], ["belt", "", "ui.team.belt", c.gear.get("belt", "")]]:
		if slot[1] != "" and DataRegistry.get_entry("classes", c.active_class_id).get(slot[1], []).is_empty():
			continue
		row = _row()
		_small(row, Loc.t(slot[2]))
		var opt := OptionButton.new()
		opt.add_item(Loc.t("ui.team.no_weapon"))
		opt.set_item_metadata(0, "")
		for item_id in GameState.equippable_items(c, slot[0]):
			opt.add_item(Loc.name_of("items", item_id))
			opt.set_item_metadata(opt.item_count - 1, item_id)
			if item_id == slot[3]:
				opt.select(opt.item_count - 1)
		var slot_name: String = slot[0]
		opt.item_selected.connect(func(i): GameState.equip(c, opt.get_item_metadata(i), slot_name))
		row.add_child(opt)
	var teaches := []
	for s in LearningSystem.granted_skill_ids(c):
		teaches.append(Loc.name_of("skills", s))
	if not teaches.is_empty():
		_small(row, Loc.t("ui.team.teaches", {"skills": ", ".join(teaches)}))

	var u := CombatantFactory.from_character(c)
	var st: Dictionary = u.stats
	var parts := []
	for s in StatCalculator.STATS:
		parts.append("%s %d" % [Loc.t("stat." + s), roundi(st[s])])
	_label(Loc.t("ui.team.stats", {"stats": "  ".join(parts), "hp": int(st.hp), "def": "%.1f" % st.def, "res": "%.1f" % st.res,
		"crit": "%.0f" % (100.0 * StatCalculator.crit_chance(st.dex, u.crit_bonus))}), 7)
	var aff := []
	for s in StatCalculator.STATS:
		aff.append("%s %d %%" % [Loc.t("stat." + s), roundi(100.0 * float(c.affinity.get(s, 1.0)))])
	_label(Loc.t("ui.team.affinity", {"values": "  ".join(aff)}), 7, Color(0.75, 0.75, 0.75))

	_build_followers(c)
	_header(Loc.t("ui.team.skills"))
	_build_skills(c)
	_build_fusions(c)
	_header(Loc.t("ui.team.active_slots", {"class": Loc.name_of("classes", c.active_class_id)}))
	_build_slots(c)
	_header(Loc.t("ui.team.passive_slots"))
	_build_passives(c)


## Which classes grow out of the active one and what is still missing for them.
func _build_followers(c: CharacterData) -> void:
	var ids := ClassRules.followers(c.active_class_id)
	if ids.is_empty():
		return
	_header(Loc.t("ui.class.follow"))
	for id in ids:
		var needs := ClassRules.requirements(c, id)
		if needs.all(func(q): return q.ok):
			_label(Loc.t("ui.class.open", {"class": Loc.name_of("classes", id)}), 7, Color("#8fe07f"))
			continue
		_label(Loc.name_of("classes", id), 7, Color("#ffd75e"))
		for q in needs:
			_label("   " + q.text, 7, Color("#8fe07f") if q.ok else Color(0.8, 0.8, 0.8))


func _build_skills(c: CharacterData) -> void:
	var shown := 0
	for s in DataRegistry.get_all("skills"):
		var learned := c.is_learned(s.id)
		var granted := LearningSystem.granted_skill_ids(c).has(s.id)
		var xp := int(c.skills.get(s.id, {}).get("xp", 0))
		var learn_deed: String = s.get("learn", {}).get("deed", "")
		var by_deed: bool = learn_deed != "" and LearningSystem.fits_class(s, c.active_class_id) \
				and (s.get("requires_offhand", []).is_empty() or s.requires_offhand.any(func(o): return DataRegistry.get_entry("classes", c.active_class_id).get("offhand_types", []).has(o)))
		if not (learned or granted or xp > 0 or by_deed):
			continue
		shown += 1
		var text := ""
		var color := Color.WHITE
		var info := StatCalculator.skill_level_info(xp, s.get("skill_tier", "base"))
		var skill_name := Loc.name_of("skills", s.id)
		if learned:
			text = Loc.t("ui.skill.learned", {"name": skill_name, "level": info.level, "into": info.into, "needed": info.needed})
		elif by_deed:
			text = Loc.t("ui.skill.learning_deed", {"name": skill_name, "deed": Loc.t("deed." + learn_deed, {"have": int(c.skills.get(s.id, {}).get("progress", 0)), "need": int(s.learn.count)})})
			color = Color("#9fd0ff")
		elif granted:
			var p := LearningSystem.learn_progress(c, s.id)
			var learn: Dictionary = s.get("learn", {})
			var args := {"name": skill_name, "progress": p.x, "needed": p.y}
			if learn.get("type", "") == "crit":
				args.weapon = Loc.name_of("weapon_types", learn.get("weapon_type", ""))
				text = Loc.t("ui.skill.learning_crits", args)
			else:
				text = Loc.t("ui.skill.learning_uses", args)
			if xp > 0:
				text += Loc.t("ui.skill.remembers", {"level": info.level})
			color = Color("#9fd0ff")
		else:
			text = Loc.t("ui.skill.forgotten", {"name": skill_name, "level": info.level})
			color = Color(0.6, 0.6, 0.6)
		if s.has("scaling"):
			var sc: Dictionary = s.scaling
			text += "   %d %% %s" % [roundi(100.0 * StatCalculator.skill_multiplier(sc, info.level)), Loc.t("stat." + sc.stat)]
			if sc.has("secondary_stat"):
				text += " + %d %% %s" % [roundi(100.0 * float(sc.secondary_ratio)), Loc.t("stat." + sc.secondary_stat)]
		if (learned or granted) and not LearningSystem.can_use(c, s.id):
			text += Loc.t("ui.skill.unusable", {"reason": _why_unusable(c, s)})
			color = Color(0.85, 0.55, 0.45)
		_label(text, 7, color)
		var desc := Loc.desc_of("skills", s.id)
		if desc != "" and (learned or granted or by_deed):
			_label("   " + desc, 7, Color(0.7, 0.7, 0.7))
	if shown == 0:
		_label(Loc.t("ui.skill.none"), 7)


func _why_unusable(c: CharacterData, s: Dictionary) -> String:
	if not LearningSystem.fits_class(s, c.active_class_id):
		return Loc.t("ui.skill.only_class", {"class": ", ".join(LearningSystem.bound_to(s).map(func(id): return Loc.name_of("classes", id)))})
	if s.has("requires_offhand") and not s.requires_offhand.has(DataRegistry.get_entry("items", c.offhand_id).get("item_type", "")):
		return Loc.t("ui.skill.needs_shield")
	return Loc.t("ui.skill.needs_weapon")


func _build_fusions(c: CharacterData) -> void:
	for r in LearningSystem.available_fusions(c):
		var b := Button.new()
		b.text = Loc.t("ui.fusion.button", {"a": Loc.name_of("skills", r.inputs[0]), "b": Loc.name_of("skills", r.inputs[1]),
			"result": Loc.name_of("skills", r.result)})
		b.tooltip_text = Loc.t("ui.fusion.tooltip")
		b.pressed.connect(func(): _show_message(GameState.fuse(c, r.id)))
		_content.add_child(b)
	for hint in LearningSystem.fusion_hints(c):
		_label(Loc.t("ui.fusion.hint", {"hint": Loc.t(hint)}), 7, Color("#c8a8ff"))


func _build_slots(c: CharacterData) -> void:
	var usable := LearningSystem.usable_skills(c, "active")
	var slots := c.active_slots()
	var count := int(DataRegistry.get_entry("classes", c.active_class_id).get("active_slots", 5))
	_build_basic_slot(c)
	for i in count:
		var slot: Dictionary = slots[i] if i < slots.size() else {"skill": "", "condition": "always", "value": 0, "target": "nearest"}
		var row := _row()
		_small(row, "%d." % (i + 1))
		var skill_opt := OptionButton.new()
		skill_opt.custom_minimum_size.x = 94
		skill_opt.clip_text = true
		skill_opt.fit_to_longest_item = false
		skill_opt.add_item(Loc.t("ui.slot.empty"))
		skill_opt.set_item_metadata(0, "")
		var options: Array = usable.duplicate()
		if slot.skill != "" and not options.has(slot.skill):
			options.append(slot.skill)
		for sid in options:
			var label := Loc.name_of("skills", sid)
			if not usable.has(sid):
				label += Loc.t("ui.slot.locked")
			skill_opt.add_item(label)
			skill_opt.set_item_metadata(skill_opt.item_count - 1, sid)
			if sid == slot.skill:
				skill_opt.select(skill_opt.item_count - 1)
		row.add_child(skill_opt)
		var rule := _add_rule(row, slot, func(r: Dictionary):
			r["skill"] = skill_opt.get_item_metadata(skill_opt.selected)
			GameState.set_slot(c, i, r))
		skill_opt.item_selected.connect(func(_x): rule.call())
	_label(Loc.t("ui.slot.note"), 7, Color(0.7, 0.7, 0.7))


## The basic skill: grey extra row above the numbered slots, fixed skill, own condition and target.
func _build_basic_slot(c: CharacterData) -> void:
	var panel := PanelContainer.new()
	var grey := StyleBoxFlat.new()
	grey.bg_color = Color(0.42, 0.42, 0.45)
	grey.set_corner_radius_all(2)
	grey.expand_margin_top = 1
	grey.expand_margin_bottom = 1
	panel.add_theme_stylebox_override("panel", grey)
	_content.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	panel.add_child(row)
	_small(row, "–")
	var skill := CombatantFactory.basic_skill_for(c)
	var text := Label.new()
	text.text = "%s %d %% %s" % [skill.name, roundi(100.0 * float(skill.scaling.base)), Loc.t("stat." + skill.scaling.stat)]
	text.tooltip_text = Loc.t("ui.slot.basic_tooltip")
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	text.custom_minimum_size.x = 94
	text.clip_text = true
	text.add_theme_font_size_override("font_size", 7)
	row.add_child(text)
	_add_rule(row, c.basic_slot(), func(r: Dictionary): GameState.set_basic_slot(c, r))


## Adds condition, value and target controls to a slot row. save gets {condition, value, target}
## on every change; the returned Callable triggers the same save.
func _add_rule(row: HBoxContainer, slot: Dictionary, save: Callable) -> Callable:
	var cond_opt := OptionButton.new()
	cond_opt.custom_minimum_size.x = 86
	cond_opt.clip_text = true
	cond_opt.fit_to_longest_item = false
	for cd in BattleRules.CONDITIONS:
		cond_opt.add_item(Loc.t("cond." + cd.id))
		cond_opt.set_item_metadata(cond_opt.item_count - 1, cd.id)
		if cd.id == slot.get("condition", "always"):
			cond_opt.select(cond_opt.item_count - 1)
	row.add_child(cond_opt)
	var value := SpinBox.new()
	value.min_value = 0
	value.max_value = 100
	value.step = 1
	value.custom_minimum_size.x = 40
	value.value = float(slot.get("value", 0))
	value.visible = BattleRules.condition_def(slot.get("condition", "always")).has_value
	row.add_child(value)
	var target_opt := OptionButton.new()
	target_opt.custom_minimum_size.x = 76
	target_opt.clip_text = true
	target_opt.fit_to_longest_item = false
	for t in BattleRules.TARGETS:
		target_opt.add_item(Loc.t("target." + t.id))
		target_opt.set_item_metadata(target_opt.item_count - 1, t.id)
		if t.id == slot.get("target", "nearest"):
			target_opt.select(target_opt.item_count - 1)
	row.add_child(target_opt)
	var commit := func(_x = null):
		var cond: String = cond_opt.get_item_metadata(cond_opt.selected)
		var v := value.value
		if cond != slot.get("condition", "always"):
			v = BattleRules.condition_def(cond).default
		save.call({"condition": cond, "value": v, "target": target_opt.get_item_metadata(target_opt.selected)})
	cond_opt.item_selected.connect(commit)
	target_opt.item_selected.connect(commit)
	value.value_changed.connect(commit)
	return commit


func _build_passives(c: CharacterData) -> void:
	var usable := LearningSystem.usable_skills(c, "passive")
	if usable.is_empty():
		_label(Loc.t("ui.passive.none"), 7)
		return
	var limit := int(DataRegistry.get_entry("classes", c.active_class_id).get("passive_slots", 5))
	for sid in usable:
		var cb := CheckBox.new()
		var lvl := LearningSystem.skill_level(c, sid) if c.is_learned(sid) else 1
		var extra := "" if c.is_learned(sid) else Loc.t("ui.passive.borrowed")
		cb.text = Loc.t("ui.passive.entry", {"name": Loc.name_of("skills", sid), "level": lvl, "desc": Loc.desc_of("skills", sid), "extra": extra})
		cb.button_pressed = c.passives.has(sid)
		cb.disabled = not cb.button_pressed and LearningSystem.active_passives(c).size() >= limit
		cb.toggled.connect(func(on): GameState.toggle_passive(c, sid, on))
		_content.add_child(cb)


# --- Helpers ----------------------------------------------------------------------

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	_content.add_child(row)
	return row


func _label(text: String, size: int = 8, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	_content.add_child(l)
	return l


func _small(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 7)
	parent.add_child(l)


func _header(text: String) -> void:
	var sep := HSeparator.new()
	_content.add_child(sep)
	_label(text, 8, Color("#ffd75e"))


func _show_message(text: String) -> void:
	if text == "":
		return
	var d := AcceptDialog.new()
	d.title = Loc.t("ui.fusion.title")
	d.dialog_text = text
	add_child(d)
	d.popup_centered()
	d.confirmed.connect(d.queue_free)


func _confirm_reset() -> void:
	var d := ConfirmationDialog.new()
	d.title = Loc.t("ui.reset.title")
	d.dialog_text = Loc.t("ui.reset.text")
	add_child(d)
	d.popup_centered()
	d.confirmed.connect(_reset)


func _reset() -> void:
	GameState.new_game()
	_select(0)

class_name TeamSkills
extends RefCounted
## The skills page of a character in the TeamView: the slots used in battle with their rules, passives,
## fusions and everything known or being learned.

const LEARNING := Color("#2f6a8f")

var _v: TeamView
var _c: CharacterData


func _init(view: TeamView, c: CharacterData) -> void:
	_v = view
	_c = c


func build(parent: Control) -> void:
	_v.heading(parent, Loc.t("ui.team.in_battle"))
	_slots(parent)
	_v.heading(parent, Loc.t("ui.team.passive_slots"))
	_passives(parent)
	_v.heading(parent, Loc.t("ui.team.skills"))
	_fusions(parent)
	_known(parent)


func _card(parent: Control, color: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _v._flat(color, 6))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", _v.z(4))
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(list)
	return list


func _slots(parent: Control) -> void:
	# The basic skill, grey, stands above the slots; it is used when none of them fits.
	var basic := CombatantFactory.basic_skill_for(_c)
	var grey := _card(parent, Color("#d9d3c6"))
	_v.label(grey, Loc.t("ui.team.basic", {"skill": basic.name, "power": roundi(100.0 * float(basic.scaling.base)), "stat": Loc.t("stat." + basic.scaling.stat)}), 19)
	_rule(grey, _c.basic_slot(), func(change: Dictionary):
		var s := _c.basic_slot().duplicate()
		s.merge(change, true)
		GameState.set_basic_slot(_c, s))
	var usable := LearningSystem.usable_skills(_c, "active")
	var slots := _c.active_slots()
	for i in int(DB.get_entry("classes", _c.active_class_id).get("active_slots", 5)):
		var slot: Dictionary = slots[i] if i < slots.size() else {"skill": "", "condition": "always", "value": 0, "target": "nearest"}
		var card := _card(parent, PaperBox.CARD)
		var row := _v.row_in(card, 6)
		var number := PaperBox.label(str(i + 1), _v.z(22), PaperBox.ACCENT)
		number.custom_minimum_size.x = _v.z(18)
		row.add_child(number)
		var entries := [["", Loc.t("ui.slot.empty")]]
		for id in usable + ([slot.skill] if slot.skill != "" and not usable.has(slot.skill) else []):
			entries.append([id, Loc.name_of("skills", id) + ("" if usable.has(id) else Loc.t("ui.slot.locked"))])
		var save := func(change: Dictionary):
			var s := slot.duplicate()
			s.merge(change, true)
			GameState.set_slot(_c, i, s)
		_v.option(row, entries, slot.skill, func(id): save.call({"skill": id}))
		if slot.skill != "":
			_rule(card, slot, save)
	_v.label(parent, Loc.t("ui.team.slots_note"), 16, PaperBox.SOFT)


## When a skill is used, and on whom.
func _rule(parent: Control, slot: Dictionary, save: Callable) -> void:
	var row := _v.row_in(parent, 6)
	var cond: String = slot.get("condition", "always")
	var pick := _v.option(row, BattleRules.CONDITIONS.map(func(d): return [d.id, Loc.t("cond." + d.id)]), cond,
		func(id): save.call({"condition": id, "value": BattleRules.condition_def(id).default}))
	pick.size_flags_stretch_ratio = 1.3
	if BattleRules.condition_def(cond).has_value:
		var value := float(slot.get("value", 0))
		var step := 1 if cond == "enemies_in_area" else 5
		for d in [-step, step]:
			if d > 0:
				var l := PaperBox.label(str(int(value)), _v.z(20))
				l.custom_minimum_size.x = _v.z(30)
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				row.add_child(l)
			var b := _v.button(row, "–" if d < 0 else "+", func(): save.call({"value": clampf(value + d, 0, 100)}), 22)
			PaperBox.style_button(b, PaperBox.PAPER, _v.z(22), PaperBox.ACCENT)
			b.custom_minimum_size = Vector2(_v.z(34), _v.z(34))
	_v.option(row, BattleRules.TARGETS.map(func(d): return [d.id, Loc.t("target." + d.id)]), slot.get("target", "nearest"), func(id): save.call({"target": id}))


func _passives(parent: Control) -> void:
	var usable := LearningSystem.usable_skills(_c, "passive")
	if usable.is_empty():
		_v.label(parent, Loc.t("ui.passive.none"), 18, PaperBox.SOFT)
	var limit := int(DB.get_entry("classes", _c.active_class_id).get("passive_slots", 5))
	var full := LearningSystem.active_passives(_c).size() >= limit
	for id in usable:
		var on: bool = _c.passives.has(id)
		var card := _card(parent, PaperBox.CARD)
		var row := _v.row_in(card, 8)
		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.add_theme_constant_override("separation", 0)
		row.add_child(texts)
		_v.label(texts, Loc.t("ui.team.skill_level", {"name": Loc.name_of("skills", id), "level": LearningSystem.skill_level(_c, id) if _c.is_learned(id) else 1}) + ("" if _c.is_learned(id) else Loc.t("ui.passive.borrowed")), 19)
		_v.label(texts, Loc.desc_of("skills", id), 16, PaperBox.SOFT)
		var b := _v.button(row, Loc.t("ui.team.on" if on else "ui.team.off"), func(): GameState.toggle_passive(_c, id, not on), 19, on)
		b.custom_minimum_size = Vector2(_v.z(70), _v.z(40))
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.disabled = full and not on


func _fusions(parent: Control) -> void:
	for r in LearningSystem.available_fusions(_c):
		var planned: bool = _c.planned_fusions.has(r.id)
		var text := Loc.t("ui.fusion.button", {"a": Loc.name_of("skills", r.inputs[0]), "b": Loc.name_of("skills", r.inputs[1]), "result": Loc.name_of("skills", r.result)})
		var b := _v.button(parent, text + (Loc.t("ui.team.planned") if planned else ""), _ask_fusion.bind(r, planned), 19, planned)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.y = _v.z(44)
	for hint in LearningSystem.fusion_hints(_c):
		_v.label(parent, Loc.t("ui.fusion.hint", {"hint": Loc.t(hint)}), 17, Color("#6f4a9a"))


func _ask_fusion(r: Dictionary, planned: bool) -> void:
	if planned:
		GameState.fuse(_c, r.id)
		return
	var list := _v.open_sheet(Loc.name_of("skills", r.result))
	_v.label(list, Loc.desc_of("skills", r.result), 19)
	_v.label(list, Loc.t("ui.fusion.tooltip"), 18, PaperBox.SOFT)
	_v.button(list, Loc.t("ui.team.fuse_later" if GameState.is_away(_c) else "ui.team.fuse_now"), func():
		_v.close_sheet()
		_v.tell(GameState.fuse(_c, r.id)), 22, true).custom_minimum_size.y = _v.z(48)


func _known(parent: Control) -> void:
	var shown := 0
	var granted := LearningSystem.granted_skill_ids(_c)
	for s in DB.get_all("skills"):
		var learned := _c.is_learned(s.id)
		var xp := int(_c.skills.get(s.id, {}).get("xp", 0))
		var deed: String = s.get("learn", {}).get("deed", "")
		var by_deed: bool = deed != "" and LearningSystem.fits_class(s, _c.active_class_id) and (s.get("requires_offhand", []).is_empty() \
				or s.requires_offhand.any(func(o): return DB.get_entry("classes", _c.active_class_id).get("offhand_types", []).has(o)))
		if not (learned or granted.has(s.id) or xp > 0 or by_deed):
			continue
		shown += 1
		var info := StatCalculator.skill_level_info(xp, s.get("skill_tier", "base"))
		var name := Loc.name_of("skills", s.id)
		var card := _card(parent, PaperBox.CARD)
		var text := ""
		var color := PaperBox.TEXT
		if learned:
			text = Loc.t("ui.skill.learned", {"name": name, "level": info.level, "into": info.into, "needed": info.needed})
		elif by_deed:
			text = Loc.t("ui.skill.learning_deed", {"name": name, "deed": Loc.t("deed." + deed, {"have": int(_c.skills.get(s.id, {}).get("progress", 0)), "need": int(s.learn.count)})})
			color = LEARNING
		elif granted.has(s.id):
			var p := LearningSystem.learn_progress(_c, s.id)
			var learn: Dictionary = s.get("learn", {})
			var crits: bool = learn.get("type", "") == "crit"
			text = Loc.t("ui.skill.learning_crits" if crits else "ui.skill.learning_uses", {"name": name, "progress": p.x, "needed": p.y, "weapon": Loc.name_of("weapon_types", learn.get("weapon_type", "")) if crits else ""})
			if xp > 0:
				text += Loc.t("ui.skill.remembers", {"level": info.level})
			color = LEARNING
		else:
			text = Loc.t("ui.skill.forgotten", {"name": name, "level": info.level})
			color = PaperBox.SOFT
		_v.label(card, text, 19, color)
		if s.has("scaling"):
			var sc: Dictionary = s.scaling
			var line := "%d %% %s" % [roundi(100.0 * StatCalculator.skill_multiplier(sc, info.level)), Loc.t("stat." + sc.stat)]
			if sc.has("secondary_stat"):
				line += " + %d %% %s" % [roundi(100.0 * float(sc.secondary_ratio)), Loc.t("stat." + sc.secondary_stat)]
			_v.label(card, line, 16, PaperBox.SOFT)
		if (learned or granted.has(s.id)) and not LearningSystem.can_use(_c, s.id):
			_v.label(card, Loc.t("ui.skill.unusable", {"reason": _why_unusable(s)}).strip_edges(), 16, PaperBox.ACCENT)
		if (learned or granted.has(s.id) or by_deed) and Loc.desc_of("skills", s.id) != "":
			_v.label(card, Loc.desc_of("skills", s.id), 16, PaperBox.SOFT)
	if shown == 0:
		_v.label(parent, Loc.t("ui.skill.none"), 18)


func _why_unusable(s: Dictionary) -> String:
	if not LearningSystem.fits_class(s, _c.active_class_id):
		return Loc.t("ui.skill.only_class", {"class": ", ".join(LearningSystem.bound_to(s).map(func(id): return Loc.name_of("classes", id)))})
	if s.has("requires_offhand") and not s.requires_offhand.has(DB.get_entry("items", _c.offhand_id).get("item_type", "")):
		return Loc.t("ui.team.needs_offhand", {"types": ", ".join(s.requires_offhand.map(func(t): return Loc.name_of("item_categories", t)))})
	return Loc.t("ui.skill.needs_weapon")

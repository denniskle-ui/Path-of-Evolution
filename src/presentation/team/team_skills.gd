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


func build(into: Control) -> void:
	var parent := _v.sheet_in(into, 8, [0.5])
	_v.heading(parent, Loc.t("ui.team.in_battle"))
	_v.label(parent, Loc.t("ui.skills.order"), 16, PaperBox.SOFT)
	_slots(parent)
	_v.heading(parent, Loc.t("ui.team.passive_slots"))
	_passives(parent)
	_fusions(parent)
	_v.heading(parent, Loc.t("ui.skills.learning"))
	_learning(parent)


func _card(parent: Control, color: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _v.card_box(color, 6))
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
	var rule := _c.basic_slot()
	var saying := Loc.t("say.basic") if rule.get("condition", "always") == "always" else ""
	_slot_card(parent, "", _item_icon(_c.weapon_id), basic.name, saying + ", " + Loc.t("say.to." + rule.get("target", "nearest")) if saying != "" else sentence(rule), PaperBox.SOFT, _edit_basic, Color("#d9d3c6"))
	var slots := _c.active_slots()
	var cards := VBoxContainer.new()
	cards.add_theme_constant_override("separation", _v.z(7))
	cards.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(cards)
	for i in _count():
		var slot := _slot(i)
		if slot.skill == "":
			_slot_card(cards, str(i + 1), SkillIcon.make("", _v.z(50)), Loc.t("ui.skills.free"), Loc.t("ui.skills.fits", {"n": _choices(i).size()}), PaperBox.SOFT, _edit.bind(i))
			continue
		var works := LearningSystem.can_use(_c, slot.skill)
		var row := _slot_card(cards, str(i + 1), SkillIcon.make(slot.skill, _v.z(50), not works), Loc.name_of("skills", slot.skill),
			sentence(slot) if works else why_not(_c, slot.skill), PaperBox.SOFT if works else PaperPage.BAD, _edit.bind(i))
		if slots.size() > 1:
			_handle(row, cards, i)


func _count() -> int:
	return int(DB.get_entry("classes", _c.active_class_id).get("active_slots", 5))


func _slot(i: int) -> Dictionary:
	var slots := _c.active_slots()
	return slots[i] if i < slots.size() else {"skill": "", "condition": "always", "value": 0, "target": "nearest"}


## When a skill is used and on whom, as one sentence.
static func sentence(slot: Dictionary) -> String:
	return "%s, %s" % [Loc.t("say." + slot.get("condition", "always"), {"v": int(slot.get("value", 0))}), Loc.t("say.to." + slot.get("target", "nearest"))]


## Number, picture, name and sentence; a tap opens the settings. Returns the row.
func _slot_card(parent: Control, number: String, icon: Control, title: String, text: String, color: Color, tapped: Callable, field := PaperBox.CARD) -> HBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _v.card_box(field, 6))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(card)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(tapped)
	card.add_child(b)
	var row := _v.row_in(card, 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := PaperBox.label(number, _v.z(24), PaperBox.ACCENT)
	n.custom_minimum_size.x = _v.z(14)
	row.add_child(n)
	row.add_child(icon)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_theme_constant_override("separation", 0)
	row.add_child(texts)
	_v.label(texts, title, 21)
	_v.label(texts, text, 17, color)
	return row


func _item_icon(item: String) -> Control:
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(_v.z(50), _v.z(50))
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.draw.connect(func():
		icon.draw_rect(Rect2(Vector2.ZERO, icon.size), PaperBox.EDGE)
		icon.draw_rect(Rect2(Vector2.ZERO, icon.size).grow(-_v.z(3)), Color("#4a443c"))
		if item != "":
			InventoryGrid.draw_item(icon, item, Rect2(Vector2.ZERO, icon.size).grow(-_v.z(6))))
	return icon


## Three lines to pull: the card lands where it is let go.
func _handle(row: HBoxContainer, cards: Control, i: int) -> void:
	var h := Control.new()
	h.custom_minimum_size = Vector2(_v.z(40), _v.z(48))
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_STOP
	h.draw.connect(func():
		for n in 3:
			h.draw_rect(Rect2(_v.z(9), _v.z(14 + n * 8), _v.z(22), _v.z(3)), PaperBox.SOFT))
	var card: Control = row.get_parent()
	h.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			card.position.y += e.relative.y
			card.z_index = 1
			h.accept_event()
		elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			var middle := card.position.y + card.size.y / 2.0
			var to := 0
			for other in cards.get_children():
				if other != card and other.position.y + other.size.y / 2.0 < middle:
					to += 1
			h.accept_event()
			if to == i:
				_v._queue()
			else:
				_move(i, to))
	row.add_child(h)


## Empty places stay behind the filled ones.
func _move(from: int, to: int) -> void:
	var slots := range(_count()).map(_slot)
	var moved: Dictionary = slots.pop_at(from)
	slots.insert(to, moved)
	GameState.set_slots(_c, slots.filter(func(s): return s.skill != ""))


## Skills that can go into a place: usable and not in another one.
func _choices(i: int) -> Array:
	var taken := range(_count()).filter(func(n): return n != i).map(func(n): return _slot(n).skill)
	return LearningSystem.usable_skills(_c, "active").filter(func(id): return not taken.has(id))


func _edit(i: int) -> void:
	var slot := _slot(i)
	var list := _v.open_sheet(Loc.t("ui.skills.place", {"n": i + 1}))
	var save := func(change: Dictionary):
		var s := slot.duplicate()
		s.merge(change, true)
		GameState.set_slot(_c, i, s)
		_edit(i)
	if slot.skill != "":
		_rule(list, slot, save)
	_v.heading(list, Loc.t("ui.skills.which"))
	var choices := _choices(i)
	if slot.skill != "" and not choices.has(slot.skill):
		choices.push_front(slot.skill)
	for id in choices:
		var level := LearningSystem.skill_level(_c, id) if _c.is_learned(id) else 0
		_slot_card(list, "", SkillIcon.make(id, _v.z(50)), Loc.name_of("skills", id) + (", " + Loc.t("archive.level", {"n": level}) if level > 0 else ""),
			_about(id), PaperBox.SOFT, save.bind({"skill": id}), Color("#f3d77f") if id == slot.skill else PaperBox.CARD)
	if slot.skill != "":
		_v.button(list, Loc.t("ui.skills.clear"), func():
			_v.close_sheet()
			GameState.set_slot(_c, i, {"skill": "", "condition": "always", "value": 0, "target": "nearest"}), 20).custom_minimum_size.y = _v.z(44)


func _edit_basic() -> void:
	var list := _v.open_sheet(Loc.t("ui.skills.basic"))
	_v.label(list, Loc.t("ui.team.slots_note"), 18, PaperBox.SOFT)
	_rule(list, _c.basic_slot(), func(change: Dictionary):
		var s := _c.basic_slot().duplicate()
		s.merge(change, true)
		GameState.set_basic_slot(_c, s)
		_edit_basic())


## Strength and what it does.
func _about(id: String) -> String:
	var s := DB.get_entry("skills", id)
	var parts := []
	if s.has("scaling") and float(s.scaling.get("base", 0)) > 0.0:
		var sc: Dictionary = s.scaling
		var line := "%d %% %s" % [roundi(100.0 * StatCalculator.skill_multiplier(sc, LearningSystem.skill_level(_c, id))), Loc.t("stat." + sc.stat)]
		if sc.has("secondary_stat"):
			line += " + %d %% %s" % [roundi(100.0 * float(sc.secondary_ratio)), Loc.t("stat." + sc.secondary_stat)]
		parts.append(line)
	if Loc.desc_of("skills", id) != "":
		parts.append(Loc.desc_of("skills", id))
	return ". ".join(parts)


## Buttons for when a skill is used, and on whom.
func _rule(parent: Control, slot: Dictionary, save: Callable) -> void:
	var cond: String = slot.get("condition", "always")
	_v.heading(parent, Loc.t("ui.skills.when"))
	_v.option(parent, BattleRules.CONDITIONS.map(func(d): return [d.id, Loc.t("say." + d.id, {"v": int(slot.get("value", 0)) if d.id == cond else int(d.default)})]), cond,
		func(id): save.call({"condition": id, "value": BattleRules.condition_def(id).default})).custom_minimum_size.y = _v.z(42)
	if BattleRules.condition_def(cond).has_value:
		var row := _v.row_in(parent, 6)
		var value := float(slot.get("value", 0))
		var step := 1 if cond == "enemies_in_area" else 5
		for d in [-step, step]:
			if d > 0:
				var l := PaperBox.label(str(int(value)), _v.z(24))
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				row.add_child(l)
			var b := _v.button(row, "–" if d < 0 else "+", func(): save.call({"value": clampf(value + d, 0, 100)}), 26)
			b.custom_minimum_size = Vector2(_v.z(110), _v.z(42))
	_v.heading(parent, Loc.t("ui.skills.whom"))
	_v.option(parent, BattleRules.TARGETS.map(func(d): return [d.id, Loc.t("target." + d.id)]), slot.get("target", "nearest"), func(id): save.call({"target": id})).custom_minimum_size.y = _v.z(42)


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


## What the equipment and the class are teaching right now; everything else is in the archive.
func _learning(parent: Control) -> void:
	var granted := LearningSystem.granted_skill_ids(_c)
	for s in DB.get_all("skills"):
		if _c.is_learned(s.id):
			continue
		var learn: Dictionary = s.get("learn", {})
		var deed: String = learn.get("deed", "")
		var by_deed: bool = deed != "" and LearningSystem.fits_class(s, _c.active_class_id) and (s.get("requires_offhand", []).is_empty() \
				or s.requires_offhand.any(func(o): return DB.get_entry("classes", _c.active_class_id).get("offhand_types", []).has(o)))
		if not (granted.has(s.id) or by_deed):
			continue
		var p := LearningSystem.learn_progress(_c, s.id)
		var text := Loc.t("deed." + deed, {"have": p.x, "need": p.y}) if by_deed else "%s (%d/%d)" % [Loc.t("ui.skills.by_crits" if learn.get("type", "") == "crit" else "ui.skills.by_use"), p.x, p.y]
		var works := by_deed or LearningSystem.can_use(_c, s.id)
		var card := _slot_card(parent, "", SkillIcon.make(s.id, _v.z(50)), Loc.name_of("skills", s.id), text if works else why_not(_c, s.id), LEARNING if works else PaperPage.BAD, _tell.bind(s.id))
		_v._bar(card.get_child(2), float(p.x) / maxf(1.0, p.y), "")
	_v.label(parent, Loc.t("ui.skills.archive"), 17, PaperBox.SOFT)


func _tell(id: String) -> void:
	var list := _v.open_sheet(Loc.name_of("skills", id))
	_v.label(list, _about(id), 20)


## Why a skill cannot be used right now.
static func why_not(c: CharacterData, id: String) -> String:
	var s := DB.get_entry("skills", id)
	if not LearningSystem.fits_class(s, c.active_class_id):
		return Loc.t("ui.skill.only_class", {"class": ", ".join(LearningSystem.bound_to(s).map(func(k): return Loc.name_of("classes", k)))})
	if not (c.is_learned(id) or LearningSystem.granted_skill_ids(c).has(id)):
		return Loc.t("ui.skills.not_learned")
	if s.has("requires_offhand") and not s.requires_offhand.has(DB.get_entry("items", c.offhand_id).get("item_type", "")):
		return Loc.t("ui.team.needs_offhand", {"types": ", ".join(s.requires_offhand.map(func(t): return Loc.name_of("item_categories", t)))})
	return Loc.t("ui.skills.needs_weapon", {"list": ", ".join(s.get("requires_weapon", []).map(func(w): return Loc.name_of("weapon_types", w)))})

class_name TeamSkills
extends RefCounted
## The skills page of a character in the TeamView. Above lies the bar with the places used in battle, in
## the middle the chosen skill, below the supply of everything that fits. A tap on a skill of the supply
## puts it on the next free place, dragging puts it on a certain one, changes places or takes it off.
## Passive skills work the same way; what is still to learn or to fuse has its own tab.

const LEARNING := Color("#2f6a8f")
const BASIC := "#basic"

static var _tab := "active"
static var _picked := ""  # skill looked at, BASIC = the basic skill

var _v: TeamView
var _c: CharacterData


func _init(view: TeamView, c: CharacterData) -> void:
	_v = view
	_c = c


func build(into: Control) -> void:
	var parent := _v.sheet_in(into, 8, [0.5])
	var tabs := _v.row_in(parent, 6)
	for tab in ["active", "passive", "learn"]:
		var b := _v.button(tabs, Loc.t("ui.skills.tab_" + tab) + (" (%d)" % _ready_to_fuse() if tab == "learn" and _ready_to_fuse() > 0 else ""), func():
			_tab = tab
			_picked = ""
			_v._queue(), 19)
		if tab == _tab:
			PaperBox.style_button(b, PaperBox.LEATHER, _v.z(19))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = _v.z(42)
	match _tab:
		"active": _active(parent)
		"passive": _passive(parent)
		"learn":
			_fusions(parent)
			_v.heading(parent, Loc.t("ui.skills.learning"))
			_learning(parent)
			for hint in LearningSystem.fusion_hints(_c):
				_v.label(parent, Loc.t("ui.fusion.hint", {"hint": Loc.t(hint)}), 17, Color("#6f4a9a"))


func _ready_to_fuse() -> int:
	return LearningSystem.available_fusions(_c).size()


func _look_at(id: String) -> void:
	_picked = id
	_v._queue()


# --- Active skills ---------------------------------------------------------------

func _active(parent: Control) -> void:
	var usable := LearningSystem.usable_skills(_c, "active")
	var placed := range(_count()).map(func(i): return _slot(i).skill)
	if _picked != BASIC and not (placed + usable + _asleep()).has(_picked) or _picked == "":
		_picked = placed[0] if placed[0] != "" else BASIC
	var head := _v.row_in(parent, 6)
	_v.title(head, Loc.t("ui.skills.bar"), 22).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var auto := _v.button(head, Loc.t("ui.skills.auto"), _fill_up, 17)
	auto.custom_minimum_size = Vector2(_v.z(124), _v.z(36))
	auto.disabled = usable.all(func(id): return placed.has(id)) or next_place(_c) < 0
	var bar := _v.row_in(parent, 5)
	for i in _count():
		var id: String = placed[i]
		_tile(bar, id, str(i + 1), id != "" and not LearningSystem.can_use(_c, id), {"skill": id, "from": i}, func(): if id != "": _look_at(id), func(data): _drop(data, i))
	# The basic skill at the end: it is used when none of the places is ready.
	var gap := Control.new()
	gap.custom_minimum_size.x = _v.z(6)
	bar.add_child(gap)
	_tile(bar, BASIC, "", false, {}, _look_at.bind(BASIC), Callable())
	_chosen(parent, placed)
	_supply(parent, usable, placed, func(id): _take(id, placed), func(data): _take_off(data.skill))
	if not _asleep().is_empty():
		_v.heading(parent, Loc.t("ui.skills.asleep"))
		var flow := _flow(parent)
		for id in _asleep():
			_tile(flow, id, "", true, {}, _look_at.bind(id), Callable())


## Learned, but not to be used with this class or equipment.
func _asleep() -> Array:
	return DB.get_all("skills").filter(func(s): return s.get("kind", "") == "active" and _c.is_learned(s.id) and not LearningSystem.can_use(_c, s.id)).map(func(s): return s.id)


func _count() -> int:
	return int(DB.get_entry("classes", _c.active_class_id).get("active_slots", 5))


func _slot(i: int) -> Dictionary:
	var slots := _c.active_slots()
	return slots[i] if i < slots.size() else {"skill": "", "condition": "always", "value": 0, "target": "nearest"}


## Where the next skill goes: a free place, else one with a skill that the character does not know; -1 = none.
static func next_place(c: CharacterData) -> int:
	var slots := c.active_slots()
	var limit := int(DB.get_entry("classes", c.active_class_id).get("active_slots", 5))
	for i in limit:
		if i >= slots.size() or slots[i].get("skill", "") == "":
			return i
	return range(limit).filter(func(i): return not c.is_learned(slots[i].skill) and not LearningSystem.granted_skill_ids(c).has(slots[i].skill)).reduce(func(_a, i): return i, -1)


## A place for a skill with the rule that suits it: the one of the class or of the skill itself.
static func rule_for(c: CharacterData, id: String) -> Dictionary:
	for s in DB.get_entry("classes", c.active_class_id).get("default_slots", []):
		if s.skill == id:
			return s.duplicate()
	var slot := {"skill": id, "condition": "always", "value": 0, "target": "nearest"}
	slot.merge(DB.get_entry("skills", id).get("slot_rule", {}), true)
	return slot


func _take(id: String, placed: Array) -> void:
	_picked = id
	var to := next_place(_c)
	if placed.has(id) or to < 0:
		_v._queue()
	else:
		GameState.set_slot(_c, to, rule_for(_c, id))


func _drop(data: Dictionary, to: int) -> void:
	_picked = data.skill
	var slots := range(_count()).map(_slot)
	var from := slots.find_custom(func(s): return s.skill == data.skill)
	if from < 0:
		slots[to] = rule_for(_c, data.skill)
	else:
		var other: Dictionary = slots[to]
		slots[to] = slots[from]
		slots[from] = other
	_save(slots)


func _take_off(id: String) -> void:
	_save(range(_count()).map(_slot).filter(func(s): return s.skill != id))


## Free places stay behind the filled ones.
func _save(slots: Array) -> void:
	GameState.set_slots(_c, slots.filter(func(s): return s.skill != ""))


## Free places get what is left in the supply, suggestions of the class first.
func _fill_up() -> void:
	var left := LearningSystem.usable_skills(_c, "active").filter(func(id): return not _c.active_slots().any(func(s): return s.skill == id))
	var wanted: Array = DB.get_entry("classes", _c.active_class_id).get("default_slots", []).map(func(s): return s.skill)
	var order := wanted.filter(func(id): return left.has(id)) + left.filter(func(id): return not wanted.has(id))
	for id in order:
		var to := next_place(_c)
		if to < 0:
			break
		GameState.set_slot(_c, to, rule_for(_c, id))


## The skill looked at: what it does, and for one on a place when and on whom it is used.
func _chosen(parent: Control, placed: Array) -> void:
	var at := placed.find(_picked)
	var card := _card(parent, PaperBox.CARD)
	card.custom_minimum_size.y = _v.z(150)
	var head := _v.row_in(card, 6)
	if _picked == BASIC:
		_v.label(head, CombatantFactory.basic_skill_for(_c).name, 22)
		_v.label(card, Loc.t("ui.team.slots_note"), 17, PaperBox.SOFT)
		_rule(card, _c.basic_slot(), func(change: Dictionary):
			var s := _c.basic_slot().duplicate()
			s.merge(change, true)
			GameState.set_basic_slot(_c, s))
		return
	_name(head, _picked)
	if at >= 0:
		_off_button(head, func(): _take_off(_picked))
	if _about(_picked) != "":
		_v.label(card, _about(_picked), 17, PaperBox.SOFT)
	if not LearningSystem.can_use(_c, _picked):
		_v.label(card, why_not(_c, _picked), 17, PaperPage.BAD)
	elif at < 0:
		_v.label(card, Loc.t("ui.skills.full"), 17, PaperBox.ACCENT)
	if at >= 0:
		_rule(card, _slot(at), func(change: Dictionary):
			var s := _slot(at).duplicate()
			s.merge(change, true)
			GameState.set_slot(_c, at, s))


func _name(row: Control, id: String) -> void:
	var level := LearningSystem.skill_level(_c, id) if _c.is_learned(id) else 0
	_v.label(row, Loc.name_of("skills", id) + (", " + Loc.t("archive.level", {"n": level}) if level > 0 else ""), 22).size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _off_button(row: Control, cb: Callable) -> void:
	var b := _v.button(row, Loc.t("ui.skills.clear"), cb, 16)
	b.custom_minimum_size = Vector2(_v.z(100), _v.z(34))
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN


# --- Passive skills --------------------------------------------------------------

func _passive(parent: Control) -> void:
	var usable := LearningSystem.usable_skills(_c, "passive")
	var placed := LearningSystem.active_passives(_c)
	var limit := int(DB.get_entry("classes", _c.active_class_id).get("passive_slots", 5))
	if not usable.has(_picked):
		_picked = placed[0] if not placed.is_empty() else usable[0] if not usable.is_empty() else ""
	_v.title(parent, Loc.t("ui.skills.bar_passive", {"n": placed.size(), "all": limit}), 22)
	var bar := _v.row_in(parent, 5)
	for i in limit:
		var id: String = placed[i] if i < placed.size() else ""
		_tile(bar, id, "", false, {"skill": id, "from": i}, func(): if id != "": _look_at(id), func(data): _swap_passive(data.skill, id))
	if usable.is_empty():
		_v.label(parent, Loc.t("ui.passive.none"), 18, PaperBox.SOFT)
		return
	var card := _card(parent, PaperBox.CARD)
	card.custom_minimum_size.y = _v.z(100)
	var head := _v.row_in(card, 6)
	_name(head, _picked)
	if placed.has(_picked):
		_off_button(head, func(): GameState.toggle_passive(_c, _picked, false))
	_v.label(card, Loc.desc_of("skills", _picked) + ("" if _c.is_learned(_picked) else Loc.t("ui.passive.borrowed")), 17, PaperBox.SOFT)
	if not placed.has(_picked) and placed.size() >= limit:
		_v.label(card, Loc.t("ui.skills.full"), 17, PaperBox.ACCENT)
	_supply(parent, usable, placed, func(id):
		_picked = id
		if placed.has(id) or placed.size() >= limit:
			_v._queue()
		else:
			GameState.toggle_passive(_c, id, true), func(data): GameState.toggle_passive(_c, data.skill, false))


## Puts a passive skill on a place; what was there goes back to the supply.
func _swap_passive(id: String, old: String) -> void:
	_picked = id
	if _c.passives.has(id):
		_v._queue()
		return
	if old != "":
		_c.passives.erase(old)
	GameState.toggle_passive(_c, id, true)


# --- Tiles -----------------------------------------------------------------------

func _flow(parent: Control) -> HFlowContainer:
	var flow := HFlowContainer.new()
	for side in ["h_separation", "v_separation"]:
		flow.add_theme_constant_override(side, _v.z(5))
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(flow)
	return flow


## Everything that fits; what is on a place already is pale. Skills pulled here from the bar are taken off.
func _supply(parent: Control, ids: Array, placed: Array, tapped: Callable, back: Callable) -> void:
	_v.heading(parent, Loc.t("ui.skills.supply"))
	var flow := _flow(parent)
	flow.custom_minimum_size.y = _v.z(72)
	var can := func(_at, data): return data is Dictionary and int(data.get("from", -1)) >= 0
	flow.set_drag_forwarding(Callable(), can, func(_at, data): back.call(data))
	for id in ids:
		var b := _tile(flow, id, "", false, {"skill": id, "from": -1}, tapped.bind(id), Callable())
		b.set_drag_forwarding(b.get_meta("drag"), can, func(_at, data): back.call(data))
		if placed.has(id):
			b.modulate = Color(1, 1, 1, 0.4)
		elif not _c.is_learned(id):
			_badge(b, Loc.t("ui.skills.learns"))
	_v.label(parent, Loc.t("ui.skills.supply_note"), 16, PaperBox.SOFT)


## A skill as a picture to tap and to drag, `drop` = something may be put here.
func _tile(parent: Control, id: String, number: String, dark: bool, data: Dictionary, tapped: Callable, drop: Callable) -> Button:
	var side := _v.z(72)
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side)
	b.focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.mouse_filter = Control.MOUSE_FILTER_STOP if not data.is_empty() and id != "" else Control.MOUSE_FILTER_PASS
	b.pressed.connect(tapped)
	parent.add_child(b)
	if id == _picked and id != "":
		var ring := ColorRect.new()
		ring.color = Color("#e0702a")
		ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ring)
	var icon: Control = _item_icon(_c.weapon_id) if id == BASIC else SkillIcon.make(id, side, dark)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0)
	for edge in [SIDE_LEFT, SIDE_TOP]:
		icon.set_offset(edge, _v.z(3))
	for edge in [SIDE_RIGHT, SIDE_BOTTOM]:
		icon.set_offset(edge, -_v.z(3))
	icon.custom_minimum_size = Vector2.ZERO
	b.add_child(icon)
	if number != "":
		var n := PaperBox.label(number, _v.z(18), Color.WHITE)
		n.add_theme_color_override("font_outline_color", Color("#1c110a"))
		n.add_theme_constant_override("outline_size", _v.z(6))
		n.position = Vector2(_v.z(8), _v.z(1))
		b.add_child(n)
	var drag := func(_at):
		if data.is_empty() or id == "":
			return null
		var pic := SkillIcon.make(id, side)
		pic.size = Vector2(side, side)
		pic.position = -pic.size / 2.0
		var holder := Control.new()
		holder.add_child(pic)
		b.set_drag_preview(holder)
		return data
	b.set_meta("drag", drag)
	b.set_drag_forwarding(drag, func(_at, what): return drop.is_valid() and what is Dictionary and what.has("skill"), func(_at, what): drop.call(what))
	return b


func _badge(tile: Control, text: String) -> void:
	var l := PaperBox.label(text, _v.z(14), Color.WHITE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = LEARNING
	sb.content_margin_left = _v.z(4)
	sb.content_margin_right = _v.z(4)
	l.add_theme_stylebox_override("normal", sb)
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tile.add_child(l)


func _card(parent: Control, color: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _v.card_box(color, 9))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", _v.z(5))
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(list)
	return list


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
		StyleArt.stamp(icon, "field_plain", Rect2(Vector2.ZERO, icon.size), Color("#b4b4b4"))
		if item != "":
			InventoryGrid.draw_item(icon, item, Rect2(Vector2.ZERO, icon.size).grow(-_v.z(10))))
	return icon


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


## When a skill is used, and on whom.
func _rule(parent: Control, slot: Dictionary, save: Callable) -> void:
	var cond: String = slot.get("condition", "always")
	var value := float(slot.get("value", 0))
	_line(parent, "ui.skills.when", BattleRules.CONDITIONS.map(func(d): return [d.id, Loc.t("say." + d.id, {"v": int(value) if d.id == cond else int(d.default)})]), cond,
		func(id): save.call({"condition": id, "value": BattleRules.condition_def(id).default}))
	if BattleRules.condition_def(cond).has_value:
		var row := _v.row_in(parent, 6)
		var step := 1 if cond == "enemies_in_area" else 5
		for d in [-step, step]:
			if d > 0:
				var l := PaperBox.label(str(int(value)), _v.z(22))
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				row.add_child(l)
			var b := _v.button(row, "–" if d < 0 else "+", func(): save.call({"value": clampf(value + d, 0, 100)}), 24)
			b.custom_minimum_size = Vector2(_v.z(110), _v.z(38))
	_line(parent, "ui.skills.whom", BattleRules.TARGETS.map(func(d): return [d.id, Loc.t("target." + d.id)]), slot.get("target", "nearest"), func(id): save.call({"target": id}))


func _line(parent: Control, word: String, entries: Array, current: String, picked: Callable) -> void:
	var row := _v.row_in(parent, 6)
	var l := PaperBox.label(Loc.t(word), _v.z(17), PaperBox.SOFT)
	l.custom_minimum_size.x = _v.z(66)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	_v.option(row, entries, current, picked).custom_minimum_size.y = _v.z(40)


# --- Learning --------------------------------------------------------------------

func _fusions(parent: Control) -> void:
	for r in LearningSystem.available_fusions(_c):
		var planned: bool = _c.planned_fusions.has(r.id)
		var text := Loc.t("ui.fusion.button", {"a": Loc.name_of("skills", r.inputs[0]), "b": Loc.name_of("skills", r.inputs[1]), "result": Loc.name_of("skills", r.result)})
		var b := _v.button(parent, text + (Loc.t("ui.team.planned") if planned else ""), _ask_fusion.bind(r, planned), 19, planned)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.y = _v.z(44)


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

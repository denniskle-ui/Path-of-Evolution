class_name MealWindow
extends ShopWindow
## The kitchen: every dish with what it does and needs; the cook's button makes and serves it.


func _init() -> void:
	_keeper = "tavern"


func _title() -> String:
	return Loc.t("ui.talk.cook")


func _fill() -> void:
	_gold.text = str(GameState.gold)
	for c in _groups.get_children():
		_groups.remove_child(c)
		c.queue_free()
	var text := Loc.t("ui.meal.none")
	if not GameState.meal.is_empty():
		var n := int(GameState.meal.left)
		text = Loc.t("ui.meal.now" if n > 1 else "ui.meal.now_one", {"dish": Loc.t("dish." + GameState.meal.id), "n": n})
	var now := PaperBox.label(text, 18, PaperBox.SOFT if GameState.meal.is_empty() else PaperBox.ACCENT)
	now.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_groups.add_child(now)
	for d in DB.get_entry("interiors", "tavern").options:
		_groups.add_child(_dish(d))


func _dish(d: Dictionary) -> Control:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PaperBox.CARD
	sb.border_color = Color("#d9bd88")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(h)
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(texts)
	texts.add_child(PaperBox.label(Loc.t("dish." + d.id), 22))
	var does := PaperBox.label(effect(d), 17, PaperBox.SOFT)
	does.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(does)
	var needs := HFlowContainer.new()
	needs.mouse_filter = Control.MOUSE_FILTER_PASS
	texts.add_child(needs)
	for id in d.items:
		var icon := _icon(id)
		icon.custom_minimum_size = Vector2(24, 24)
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_PASS
		needs.add_child(pair)
		pair.add_child(icon)
		var have := GameState.free_count(id)
		pair.add_child(PaperBox.label("%d/%d %s " % [mini(have, int(d.items[id])), int(d.items[id]), Loc.name_of("items", id)], 17,
				Color("#4c7a34") if have >= int(d.items[id]) else PaperBox.ACCENT))
	var b := Button.new()
	b.custom_minimum_size = Vector2(92, 40)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	var closed := GameState.house_stage("tavern") < int(d.stage)
	b.text = Loc.t("ui.meal.stage", {"n": int(d.stage)}) if closed else Loc.t("ui.meal.cook")
	b.disabled = closed or not GameState.can_pay(d)
	PaperBox.style_button(b, Color("#d8c9a4") if b.disabled else PaperBox.GOLD, 20)
	b.pressed.connect(func():
		GameState.cook(d.id)
		_fill())
	h.add_child(b)
	return card


## "+15 % HP, no poison, 3 hunts"
static func effect(d: Dictionary) -> String:
	var parts: PackedStringArray = []
	for s in d.bonus:
		parts.append("+%d %% %s" % [roundi(float(d.bonus[s]) * 100), Loc.t("ui.meal.hp" if s == "hp" else "stat." + s)])
	if not d.get("immune", []).is_empty():
		parts.append(Loc.t("ui.meal.immune"))
	if int(d.hunts) > 1:
		parts.append(Loc.t("ui.meal.hunts", {"n": int(d.hunts)}))
	return ", ".join(parts)

class_name QuestView
extends PaperPage
## Quests, opened from the town: who needs help, what is under way with its progress, and what is done.


signal closed


func _build() -> void:
	var head := row_in(_box, 8)
	button(head, "‹ " + Loc.t("ui.nav.town"), func(): closed.emit(), 21).custom_minimum_size = Vector2(z(120), z(44))
	label(head, Loc.t("ui.quest.title"), 26, PaperBox.ACCENT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", z(8))
	scroll.add_child(list)
	var at_hand := GameState.quests_at()
	if at_hand.is_empty():
		label(list, Loc.t("ui.quest.none"), 20, PaperBox.SOFT)
	for group in ["active", "open"]:
		var ids := at_hand.filter(func(id): return GameState.quests.status(id) == group)
		if ids.is_empty():
			continue
		heading(list, Loc.t("ui.quest.active" if group == "active" else "ui.quest.new"))
		for id in ids:
			_card(list, id, group == "active")
	var done := DB.get_all("quests").filter(func(q): return GameState.quests.is_done(q.id))
	if not done.is_empty():
		heading(list, Loc.t("ui.quest.done"))
		for q in done:
			label(list, Loc.name_of("quests", q.id), 19, TeamView.OK)


func _card(parent: Control, id: String, active: bool) -> void:
	var q := DB.get_entry("quests", id)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", card_box(PaperBox.CARD, 10))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", z(4))
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(list)
	label(list, Loc.name_of("quests", id), 22)
	var keeper: String = Loc.t("keeper." + DB.get_entry("interiors", q.giver).keeper)
	label(list, Loc.t("ui.quest.where", {"keeper": keeper, "house": Loc.name_of("town", q.giver)}), 17, PaperBox.SOFT)
	if not active:
		return
	label(list, Loc.desc_of("quests", id), 18)
	var needs := GameState.quests.needs(id, GameState.free_count)
	var lines := need_lines(id)
	for i in needs.size():
		label(list, lines[i], 20, TeamView.OK if needs[i].have >= needs[i].need else PaperBox.TEXT)
	if GameState.quests.is_ready(id, GameState.free_count):
		label(list, Loc.t("ui.quest.ready", {"keeper": keeper.get_slice(",", 0)}), 20, PaperBox.ACCENT)
	label(list, reward_line(id), 17, PaperBox.SOFT)


static func need_lines(id: String) -> Array:
	return GameState.quests.needs(id, GameState.free_count).map(func(n):
		return Loc.t("ui.quest.in_area" if n.area != "" else "ui.quest.progress", {"have": n.have, "need": n.need, "what": n.what, "area": Loc.name_of("areas", n.area)}) + (Loc.t("ui.quest.carried") if n.carried else ""))


static func reward_line(id: String) -> String:
	var q := DB.get_entry("quests", id)
	return Loc.t("ui.quest.reward", {"class": Loc.name_of("classes", q["class"]), "item": Loc.name_of("items", q.reward),
		"house": Loc.t("ui.quest.reward_house", {"house": Loc.name_of("town", q.opens)}) if q.has("opens") else ""})


## The yellow sign of a quest, 20 units high at scale 1.
static func draw_mark(ci: CanvasItem, at: Vector2, s: float) -> void:
	for r: Array in [[Rect2(-7, -10, 14, 20), PaperBox.EDGE], [Rect2(-9, -8, 18, 16), PaperBox.EDGE], [Rect2(-7, -8, 14, 16), PaperBox.GOLD], [Rect2(-1, -6, 3, 7), PaperBox.EDGE], [Rect2(-1, 3, 3, 3), PaperBox.EDGE]]:
		ci.draw_rect(Rect2(at + r[0].position * s, r[0].size * s), r[1])

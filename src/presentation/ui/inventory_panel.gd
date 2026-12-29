class_name InventoryView
extends PaperPage
## "Inventory" tab: everything the group owns, without limits by class. Cells up to inventory/slots
## (data/balance.json) under quick filters in three levels: group (Equipment / Items) -> subgroup
## (Weapons, Head, ...) -> type (bow, ...) from data/item_categories. A tap shows the details.

## Chosen category per filter level ("" = all).
var _filter: Array = ["", "", ""]
var _all_slots: Array = []
var _shown: Array = []
var _scroll: ScrollContainer
var _grid: InventoryGrid


func _build() -> void:
	var at := _scroll.scroll_vertical if _scroll != null else 0
	_all_slots = InventoryModel.build_slots(GameState.inventory, GameState.equipped_map())
	var category := _category()
	_shown = InventoryModel.filter_slots(_all_slots, category)
	var head := row_in(_box, 8)
	var title := PaperBox.label(Loc.t("ui.nav.inventory"), z(26), PaperBox.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(PaperBox.label(Loc.t("ui.inv.places", {"used": _all_slots.size(), "total": InventoryModel.capacity()}), z(19), PaperBox.SOFT))
	_build_filters()
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(_scroll)
	_grid = InventoryGrid.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.slot_selected.connect(_show_details)
	_scroll.add_child(_grid)
	_build_legend()
	await get_tree().process_frame
	if not is_instance_valid(_grid):
		return
	# As many columns as fit with cells of about 62, stretched to the full width.
	var room := _scroll.size.x - _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	_grid.cell = maxi(8, int(room / maxi(1, int(room / z(62)))))
	# Without a filter every slot up to the capacity shows, with one only the matches and a filled page.
	var page := _grid.columns() * ceili(_scroll.size.y / _grid.cell)
	_grid.set_slots(_shown, InventoryModel.capacity() if category == "" else maxi(_shown.size(), page))
	await get_tree().process_frame
	if is_instance_valid(_scroll):
		_scroll.scroll_vertical = at


func _category() -> String:
	for level in range(2, -1, -1):
		if _filter[level] != "":
			return _filter[level]
	return ""


## One row per level; kinds nobody owns are left out.
func _build_filters() -> void:
	var counts := InventoryModel.count_by_category(_all_slots)
	for level in 3:
		var parent := "" if level == 0 else String(_filter[level - 1])
		if level > 0 and parent == "":
			break
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", z(5))
		row.add_theme_constant_override("v_separation", z(5))
		_box.add_child(row)
		_filter_button(row, level, "", Loc.t("ui.inv.all", {"n": counts.get(parent, 0) if parent != "" else _all_slots.size()}))
		for id in InventoryModel.children(parent):
			var n := int(counts.get(id, 0))
			if n > 0 or _filter[level] == id:
				_filter_button(row, level, id, "%s %d" % [Loc.name_of("item_categories", id), n])


func _filter_button(row: Control, level: int, id: String, text: String) -> void:
	var b := button(row, " %s " % text, _set_filter.bind(level, id), 21 - level * 2, _filter[level] == id)
	b.custom_minimum_size.y = z(40 - level * 3)


func _set_filter(level: int, id: String) -> void:
	_filter[level] = id
	for deeper in range(level + 1, 3):
		_filter[deeper] = ""
	_scroll.scroll_vertical = 0
	_queue()


func _build_legend() -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", z(16))
	_box.add_child(row)
	for active in [true, false]:
		var part := row_in(row, 6)
		var mark := Control.new()
		mark.custom_minimum_size = Vector2(z(18), z(18))
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mark.draw.connect(func():
			mark.draw_rect(Rect2(Vector2.ZERO, mark.size), InventoryGrid.FIELD)
			if active:
				mark.draw_rect(Rect2(Vector2.ZERO, mark.size).grow(-z(3)), InventoryGrid.WORN)
			else:
				mark.draw_rect(Rect2(Vector2.ZERO, mark.size).grow(-z(5)), InventoryGrid.RESTING, false, z(3)))
		part.add_child(mark)
		part.add_child(PaperBox.label(Loc.t("ui.inv.mark_worn" if active else "ui.inv.mark_resting"), z(17), PaperBox.SOFT))


func _show_details(index: int) -> void:
	if index < 0 or index >= _shown.size():
		return
	var s: Dictionary = _shown[index]
	var item := DB.get_entry("items", s.item)
	var path := InventoryModel.path_of(s.item)
	var list := open_sheet(Loc.name_of("items", s.item))
	var row := row_in(list, 12)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(z(120), z(120))
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.draw.connect(func():
		pic.draw_rect(Rect2(Vector2.ZERO, pic.size), InventoryGrid.FIELD)
		InventoryGrid.draw_item(pic, s.item, Rect2(Vector2.ZERO, pic.size).grow(-z(8))))
	row.add_child(pic)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", z(4))
	row.add_child(texts)
	label(texts, ", ".join(path.slice(1).map(func(id): return Loc.name_of("item_categories", id))), 18, PaperBox.SOFT)
	if int(s.count) > 1:
		label(texts, Loc.t("ui.inv.stack", {"n": s.count, "max": InventoryModel.stack_max()}), 20)
	var about := TeamView.about_item(s.item)
	if about != "":
		label(texts, about, 20)
	if String(s.equipped_by) != "":
		label(texts, Loc.t("ui.inv.equipped_by" if s.active else "ui.inv.resting", {"name": s.equipped_by, "sets": ", ".join(s.sets.map(str))}), 20, TeamView.OK if s.active else PaperBox.ACCENT)
	if InventoryModel.type_of(s.item) == "ring":
		label(texts, Loc.t("ui.inv.no_slot"), 18, PaperBox.SOFT)
	if item.get("sample", false):
		label(texts, Loc.t("ui.inv.sample"), 18, PaperBox.SOFT)
	for id in item.get("teaches", []):
		var desc := Loc.desc_of("skills", id)
		if desc != "":
			label(list, "%s: %s" % [Loc.name_of("skills", id), desc], 18)
	_who_gains(list, s.item)


## For the active team: what the item would change for whoever may wear it, with a button to put it on.
func _who_gains(list: Control, item: String) -> void:
	if not ItemForge.is_equipment(item):
		return
	for c in GameState.members():
		for slot in GameState.SLOT_KEYS:
			if slot == "ear2" or not GameState.fits_slot(c, item, slot):
				continue
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", _flat(PaperBox.CARD, 7))
			card.mouse_filter = Control.MOUSE_FILTER_PASS
			list.add_child(card)
			var row := row_in(card, 8)
			var texts := VBoxContainer.new()
			texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			texts.add_theme_constant_override("separation", 0)
			row.add_child(texts)
			label(texts, c.display_name, 20)
			if GameState.worn_in(c, slot) == item:
				label(texts, Loc.t("ui.team.worn_here"), 17, TeamView.OK)
				continue
			show_diff(texts, GearDiff.between(c, GameState.with_item(c, item, slot)))
			if GameState.equippable_items(c, slot).has(item):
				button(row, Loc.t("ui.team.put_on"), func():
					close_sheet()
					GameState.equip(c, item, slot), 19, true).custom_minimum_size = Vector2(z(110), z(44))

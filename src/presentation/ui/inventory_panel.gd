extends HBoxContainer
## "Inventory" tab: the item grid (up to inventory/slots cells, data/balance.json) with quick
## filters above it in three levels: group (Equipment / Items) -> subgroup (Weapons, Off-hand,
## Head, ...) -> type (one-handed sword, bow, ...). The tree comes from data/item_categories.
## Tapping a slot shows its details on the right.

const InventoryGrid := preload("res://src/presentation/ui/inventory_grid.gd")

## Chosen category per filter level ("" = all).
var _filter: Array = ["", "", ""]
var _header: Label
var _rows: Array[HFlowContainer] = []
var _scroll: ScrollContainer
var _grid: Control
var _details: VBoxContainer
var _all_slots: Array = []
var _shown: Array = []
var _rebuild_queued := false


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	add_child(left)
	_header = Label.new()
	_header.add_theme_color_override("font_color", Color("#ffd75e"))
	left.add_child(_header)
	for level in 3:
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 2)
		row.add_theme_constant_override("v_separation", 2)
		left.add_child(row)
		_rows.append(row)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(_scroll)
	_grid = InventoryGrid.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_grid)
	_grid.slot_selected.connect(_show_details)

	var right := PanelContainer.new()
	right.custom_minimum_size.x = 118
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#232f5c")
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	right.add_theme_stylebox_override("panel", sb)
	add_child(right)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 1)
	right.add_child(_details)

	GameState.changed.connect(_queue_rebuild)
	_rebuild()


func _queue_rebuild() -> void:
	if not _rebuild_queued:
		_rebuild_queued = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	_all_slots = InventoryModel.build_slots(GameState.inventory, GameState.equipped_map())
	_header.text = Loc.t("ui.inv.header", {"used": _all_slots.size(), "total": InventoryModel.capacity()})
	_build_filters()
	_apply_filter()


func _current_category() -> String:
	for level in range(2, -1, -1):
		if _filter[level] != "":
			return _filter[level]
	return ""


func _build_filters() -> void:
	var counts := InventoryModel.count_by_category(_all_slots)
	for level in 3:
		var row := _rows[level]
		for child in row.get_children():
			child.queue_free()
		var parent := "" if level == 0 else String(_filter[level - 1])
		row.visible = level == 0 or parent != ""
		if not row.visible:
			continue
		var group := ButtonGroup.new()
		var all_key := "ui.inv.all" if level == 0 else "ui.inv.all_in"
		_add_filter_button(row, group, level, "", Loc.t(all_key, {"n": counts.get(parent, _all_slots.size()) if parent != "" else _all_slots.size()}))
		for id in InventoryModel.children(parent):
			var n := int(counts.get(id, 0))
			_add_filter_button(row, group, level, id, "%s %d" % [Loc.name_of("item_categories", id), n], n == 0)


func _add_filter_button(row: HFlowContainer, group: ButtonGroup, level: int, id: String, text: String, empty := false) -> void:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.text = text
	b.add_theme_font_size_override("font_size", 7)
	if empty:
		b.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
	b.button_pressed = _filter[level] == id
	b.pressed.connect(_set_filter.bind(level, id))
	row.add_child(b)


func _set_filter(level: int, id: String) -> void:
	_filter[level] = id
	for deeper in range(level + 1, 3):
		_filter[deeper] = ""
	_build_filters.call_deferred()
	_grid.selected = -1
	_scroll.scroll_vertical = 0
	_apply_filter()


func _apply_filter() -> void:
	var category := _current_category()
	_shown = InventoryModel.filter_slots(_all_slots, category)
	# Unfiltered the grid shows every slot up to the capacity; filtered only the matches
	# (padded to fill the visible area).
	var cells := InventoryModel.capacity() if category == "" else _shown.size()
	if category != "":
		var visible_cells: int = _grid.columns() * maxi(1, int(_scroll.size.y) / _grid.CELL)
		cells = maxi(cells, visible_cells)
	_grid.set_slots(_shown, cells)
	_show_details(_grid.selected)


func _show_details(index: int) -> void:
	for child in _details.get_children():
		child.queue_free()
	if index < 0 or index >= _shown.size():
		_add_line(Loc.t("ui.inv.pick"), Color(0.7, 0.7, 0.8))
		_add_line(Loc.t("ui.inv.legend"), Color(0.7, 0.7, 0.8))
		return
	var s: Dictionary = _shown[index]
	var item := DataRegistry.get_entry("items", s.item)
	var path := InventoryModel.path_of(s.item)
	var tint := Color(String(InventoryModel.category_value(s.item, "color", "#cccccc"))).lightened(0.35)
	_add_line(Loc.name_of("items", s.item), tint)
	var art_path := String(item.get("art", {}).get("sprite", ""))
	if art_path != "" and ResourceLoader.exists(art_path):
		# The in-hand image at 2x (integer scale keeps the pixels square).
		var pic := TextureRect.new()
		pic.texture = load(art_path)
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.custom_minimum_size = pic.texture.get_size() * 2
		pic.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_details.add_child(pic)
	_add_line(" › ".join(path.map(func(id): return Loc.name_of("item_categories", id))), Color(0.75, 0.75, 0.8))
	if int(s.count) > 1:
		_add_line(Loc.t("ui.inv.stack", {"n": s.count, "max": InventoryModel.stack_max()}))
	var bonus: Dictionary = item.get("stat_bonus", {})
	if not bonus.is_empty():
		var parts := []
		for stat in bonus:
			parts.append("%s %+d" % [Loc.t("stat." + stat), int(bonus[stat])])
		_add_line(", ".join(parts))
	var attack: Dictionary = item.get("attack", {})
	if not attack.is_empty():
		var rng: Array = attack.get("range", [1, 1])
		_add_line(Loc.t("ui.inv.attack", {"power": roundi(float(attack.get("power", 1.0)) * 100), "min": int(rng[0]), "max": int(rng[1])}))
	if item.has("crit_chance"):
		_add_line(Loc.t("ui.inv.crit", {"crit": roundi(float(item.crit_chance) * 100)}))
	var teaches: Array = item.get("teaches", [])
	if not teaches.is_empty():
		_add_line(Loc.t("ui.team.teaches", {"skills": ", ".join(teaches.map(func(id): return Loc.name_of("skills", id)))}))
	var races: Array = InventoryModel.category_value(s.item, "races", [])
	if not races.is_empty():
		_add_line(Loc.t("ui.inv.races", {"races": ", ".join(races.map(func(id): return Loc.name_of("races", id)))}), Color("#ffb38a"))
	if String(s.equipped_by) != "":
		_add_line(Loc.t("ui.inv.equipped_by", {"name": s.equipped_by}), Color("#ffd75e"))
	if path.has("equipment") and not item.has("weapon_type") and not path.has("body") and not path.has("offhand") and not path.has("head") and not path.has("hands") and not path.has("feet") \
			and not ["earring", "amulet", "belt"].has(InventoryModel.type_of(s.item)):
		_add_line(Loc.t("ui.inv.not_equippable_yet"), Color(0.7, 0.7, 0.8))
	if item.get("sample", false):
		_add_line(Loc.t("ui.inv.sample"), Color("#8fd3ff"))


func _add_line(text: String, color := Color.WHITE) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 110
	l.add_theme_font_size_override("font_size", 7)
	l.add_theme_color_override("font_color", color)
	_details.add_child(l)

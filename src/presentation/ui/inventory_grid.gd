extends Control
## The inventory raster: cells of CELL px, as many columns as fit the width, rows grow
## downwards inside a ScrollContainer. Only the visible rows are drawn, so 9999 slots stay cheap.
## Items with "art.icon" show that image; others simple shapes per item type (data/item_categories "icon"), tinted by subgroup color.

signal slot_selected(index: int)

const CELL := 22
const PAD := 1

## Filled slots: { "item", "count", "equipped_by" } (see InventoryModel.build_slots).
var slots: Array = []
## Cells to show in total (filled + empty).
var total_cells := 0
var selected := -1
var _press_pos := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(_update_size)
	var scroll := get_parent() as ScrollContainer
	if scroll:
		scroll.get_v_scroll_bar().value_changed.connect(func(_v): queue_redraw())
		scroll.resized.connect(_update_size)


func set_slots(new_slots: Array, cells: int) -> void:
	slots = new_slots
	total_cells = maxi(cells, slots.size())
	if selected >= slots.size():
		selected = -1
	_update_size()


func columns() -> int:
	var w := size.x
	var scroll := get_parent() as ScrollContainer
	if scroll:
		w = scroll.size.x - 8
	return maxi(1, int(w) / CELL)


func _update_size() -> void:
	var rows := ceili(float(total_cells) / columns())
	custom_minimum_size.y = rows * CELL
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	# Select on release, and only if the finger/mouse barely moved, so dragging to scroll
	# does not pick slots. (Touch arrives as emulated mouse events.)
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press_pos = event.global_position
		return
	if event.global_position.distance_to(_press_pos) > 4:
		return
	var col := int(event.position.x) / CELL
	if col >= columns():
		return
	var index := int(event.position.y) / CELL * columns() + col
	selected = index if index < slots.size() else -1
	queue_redraw()
	slot_selected.emit(selected)


func _draw() -> void:
	var cols := columns()
	var top := 0.0
	var height := size.y
	var scroll := get_parent() as ScrollContainer
	if scroll:
		top = scroll.scroll_vertical
		height = scroll.size.y
	var first_row := int(top) / CELL
	var last_row := mini(ceili(float(total_cells) / cols), int(top + height) / CELL + 1)
	var font := get_theme_default_font()
	for row in range(first_row, last_row):
		for col in cols:
			var i := row * cols + col
			if i >= total_cells:
				return
			var r := Rect2(col * CELL + PAD, row * CELL + PAD, CELL - 2 * PAD, CELL - 2 * PAD)
			if i >= slots.size():
				draw_rect(r, Color("#232f5c"))
				continue
			var s: Dictionary = slots[i]
			var tint := Color(String(InventoryModel.category_value(s.item, "color", "#888888")))
			draw_rect(r, Color("#2f3f73"))
			draw_rect(r, tint.darkened(0.35), false, 1.0)
			var tex := _art_icon(s.item)
			if tex:
				# Real item art (data/items "art.icon"), drawn 1:1 when it fits, otherwise halved.
				var scale := 1.0 if maxf(tex.get_width(), tex.get_height()) <= r.size.x else 0.5
				var sz := tex.get_size() * scale
				draw_texture_rect(tex, Rect2((r.get_center() - sz / 2).floor(), sz), false)
			else:
				_draw_icon(String(InventoryModel.category_value(s.item, "icon", "")), r.get_center(), tint.lightened(0.35), font, s.item)
			if int(s.count) > 1:
				draw_string(font, Vector2(r.position.x, r.end.y - 1), str(s.count), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 1, 6, Color.WHITE)
			if String(s.equipped_by) != "":
				draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(5, 5)), Color("#ffd75e"))
			if DB.get_entry("items", s.item).get("sample", false):
				draw_rect(Rect2(r.end - Vector2(4, r.size.y - 1), Vector2(3, 3)), Color("#8fd3ff"))
			if i == selected:
				draw_rect(r.grow(0.5), Color("#ffd75e"), false, 1.0)


static var _icon_cache := {}


## Inventory icon from the item's "art" (AI weapon images), null if it has none.
static func _art_icon(item_id: String) -> Texture2D:
	if not _icon_cache.has(item_id):
		var path := String(DB.get_entry("items", item_id).get("art", {}).get("icon", ""))
		_icon_cache[item_id] = load(path) if path != "" and ResourceLoader.exists(path) else null
	return _icon_cache[item_id]


## Tiny item glyphs, about 16x16 around c (items without art).
func _draw_icon(icon: String, c: Vector2, col: Color, font: Font, item_id: String) -> void:
	var dark := col.darkened(0.5)
	var metal := Color("#d8dde8")
	match icon:
		"sword":
			draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), metal, 2)
			draw_line(c + Vector2(-6, 2), c + Vector2(-2, 6), col, 2)
			draw_line(c + Vector2(-7, 7), c + Vector2(-5, 5), dark, 2)
		"greatsword":
			draw_line(c + Vector2(-5, 5), c + Vector2(7, -7), metal, 3)
			draw_line(c + Vector2(-7, 2), c + Vector2(-2, 7), col, 2)
			draw_line(c + Vector2(-8, 8), c + Vector2(-5, 5), dark, 2)
		"axe":
			draw_line(c + Vector2(-5, 7), c + Vector2(3, -5), Color("#8a6f5a"), 2)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, -4), c + Vector2(4, 2), c + Vector2(1, -2)]), metal)
		"spear":
			draw_line(c + Vector2(-7, 7), c + Vector2(4, -4), Color("#8a6f5a"), 1.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(7, -7), c + Vector2(2, -4), c + Vector2(4, -2)]), metal)
		"dagger":
			draw_line(c + Vector2(-2, 2), c + Vector2(4, -4), metal, 2)
			draw_line(c + Vector2(-4, 0), c + Vector2(0, 4), col, 2)
			draw_line(c + Vector2(-5, 5), c + Vector2(-2, 2), dark, 2)
		"staff":
			draw_line(c + Vector2(-5, 7), c + Vector2(4, -4), Color("#8a6f5a"), 2)
			draw_circle(c + Vector2(5, -5), 2.5, col)
		"wand":
			draw_line(c + Vector2(-4, 5), c + Vector2(3, -2), Color("#5a4636"), 2)
			draw_circle(c + Vector2(4, -3), 1.5, Color("#ffb347"))
		"bow":
			draw_arc(c + Vector2(-3, 0), 7, -PI / 2.6, PI / 2.6, 8, Color("#b0884a"), 2)
			draw_line(c + Vector2(0, -6), c + Vector2(0, 6), metal, 1)
		"shield":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -6), c + Vector2(6, -6), c + Vector2(5, 2), c + Vector2(0, 7), c + Vector2(-5, 2)]), col)
			draw_line(c + Vector2(0, -6), c + Vector2(0, 6), dark, 1)
		"book":
			draw_rect(Rect2(c - Vector2(5, 6), Vector2(10, 12)), col)
			draw_line(c + Vector2(-3, -6), c + Vector2(-3, 6), dark, 1)
		"quiver":
			draw_rect(Rect2(c + Vector2(-3, -3), Vector2(6, 10)), Color("#8a6f5a"))
			for k in 3:
				draw_line(c + Vector2(-2 + k * 2, -3), c + Vector2(-2 + k * 2, -7), metal, 1)
		"helmet":
			draw_arc(c + Vector2(0, 2), 6, PI, TAU, 8, metal, 4)
			draw_line(c + Vector2(-6, 3), c + Vector2(6, 3), col, 2)
		"hat":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(4, 3), c + Vector2(-4, 3)]), col)
			draw_line(c + Vector2(-7, 4), c + Vector2(7, 4), col.darkened(0.2), 2)
		"armor":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-7, -5), c + Vector2(-3, -6), c + Vector2(0, -4), c + Vector2(3, -6), c + Vector2(7, -5), c + Vector2(5, 0), c + Vector2(4, 7), c + Vector2(-4, 7), c + Vector2(-5, 0)]), col)
		"robe":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-3, -7), c + Vector2(3, -7), c + Vector2(7, 7), c + Vector2(-7, 7)]), col)
			draw_line(c + Vector2(0, -7), c + Vector2(0, 7), dark, 1)
		"boots":
			draw_rect(Rect2(c + Vector2(-5, -6), Vector2(5, 10)), col)
			draw_rect(Rect2(c + Vector2(-5, 2), Vector2(10, 4)), col)
		"ring":
			draw_arc(c + Vector2(0, 1), 4.5, 0, TAU, 12, Color("#ffd75e"), 2)
			draw_circle(c + Vector2(0, -4), 2, Color("#8fd3ff"))
		"amulet":
			draw_arc(c + Vector2(0, -3), 5, 0, PI, 8, Color("#ffd75e"), 1)
			draw_circle(c + Vector2(0, 4), 3, Color("#c05090"))
		"potion":
			draw_circle(c + Vector2(0, 2), 5, Color("#d04848"))
			draw_rect(Rect2(c + Vector2(-1.5, -7), Vector2(3, 5)), metal)
		"pelt":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -5), c + Vector2(6, -6), c + Vector2(7, 5), c + Vector2(0, 7), c + Vector2(-7, 4)]), Color("#9a7a5a"))
		"ore":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 3), c + Vector2(-3, -5), c + Vector2(4, -6), c + Vector2(7, 2), c + Vector2(1, 6)]), Color("#8a8f9a"))
			draw_circle(c + Vector2(1, -1), 1.5, Color("#d8b070"))
		"herb":
			draw_line(c + Vector2(0, 7), c + Vector2(0, -5), Color("#3f7a3a"), 1)
			draw_circle(c + Vector2(-3, -2), 3, Color("#6fbf5a"))
			draw_circle(c + Vector2(3, -4), 3, Color("#6fbf5a"))
		_:
			var label := Loc.name_of("items", item_id).substr(0, 2)
			draw_string(font, c + Vector2(-9, 3), label, HORIZONTAL_ALIGNMENT_CENTER, 18, 7, col)

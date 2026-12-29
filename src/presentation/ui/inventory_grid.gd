class_name InventoryGrid
extends Control
## The inventory raster: cells of `cell` px, as many columns as fit the width, rows grow
## downwards inside a ScrollContainer. Only the visible rows are drawn, so 9999 slots stay cheap.
## Items with "art.icon" show that image; others simple shapes per item type (data/item_categories "icon"), tinted by subgroup color.

signal slot_selected(index: int)

## Side of a cell, set by the page (larger on phones).
var cell := 56
const PAD := 1
## Free cells.
const EMPTY := Color("#cdb078")
const EMPTY_LINE := Color("#b8975c")
## Marks of items somebody wears, and of items that wait in a set nobody has on right now.
const WORN := Color("#ffd75e")
const RESTING := Color("#ff9a5e")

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
		w = scroll.size.x - scroll.get_v_scroll_bar().get_combined_minimum_size().x
	return maxi(1, int(w) / cell)


func _update_size() -> void:
	var rows := ceili(float(total_cells) / columns())
	custom_minimum_size.y = rows * cell
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	# Select on release, and only if the finger/mouse barely moved, so dragging to scroll
	# does not pick slots. (Touch arrives as emulated mouse events.)
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press_pos = event.global_position
		return
	if event.global_position.distance_to(_press_pos) > 8:
		return
	var col := int(event.position.x) / cell
	if col >= columns():
		return
	var index := int(event.position.y) / cell * columns() + col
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
	var first_row := int(top) / cell
	var last_row := mini(ceili(float(total_cells) / cols), int(top + height) / cell + 1)
	var font := PaperBox.font()
	for row in range(first_row, last_row):
		for col in cols:
			var i := row * cols + col
			if i >= total_cells:
				return
			var r := Rect2(col * cell + PAD, row * cell + PAD, cell - 2 * PAD, cell - 2 * PAD)
			if i >= slots.size():
				draw_rect(r, EMPTY_LINE)
				draw_rect(r.grow(-maxf(1.0, roundf(cell / 28.0))), EMPTY)
				continue
			var s: Dictionary = slots[i]
			var u := cell / 28.0  # the marks grow with the cell
			var line := maxf(1.0, roundf(u))
			draw_field(self, r, Color(String(InventoryModel.category_value(s.item, "color", "#888888"))).lightened(0.25))
			draw_item(self, s.item, r.grow(-3.0 * u))
			if int(s.count) > 1:
				var at := Vector2(r.position.x, r.end.y - 2.0 * u)
				draw_string_outline(font, at, str(s.count), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 3.0 * u, roundi(10 * u), roundi(3 * u), FIELD)
				draw_string(font, at, str(s.count), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 3.0 * u, roundi(10 * u), Color.WHITE)
			if String(s.equipped_by) != "":
				var mark := Rect2(r.position + Vector2(2, 2) * u, Vector2(6, 6) * u)
				if s.active:
					draw_rect(mark, WORN)
				else:
					draw_rect(mark, FIELD)
					draw_rect(mark.grow(-u * 0.75), RESTING, false, u * 1.5)
			if DB.get_entry("items", s.item).get("sample", false):
				draw_rect(Rect2(r.position + Vector2(r.size.x - 6.0 * u, 2.0 * u), Vector2(4, 4) * u), Color("#8fd3ff"))
			if i == selected:
				draw_rect(r, PaperBox.GOLD, false, line * 2.0)


static var _icon_cache := {}


## Inventory icon from the item's "art" (AI weapon images), null if it has none.
static func _art_icon(item_id: String) -> Texture2D:
	if not _icon_cache.has(item_id):
		var path := String(DB.get_entry("items", item_id).get("art", {}).get("icon", ""))
		_icon_cache[item_id] = _outlined(load(path)) if path != "" and ResourceLoader.exists(path) else null
	return _icon_cache[item_id]


## The picture with a light line around it, one pixel wide.
static func _outlined(tex: Texture2D) -> Texture2D:
	var img := tex.get_image()
	if img == null:
		return tex  # headless
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var out := Image.create_empty(img.get_width() + 2, img.get_height() + 2, false, Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					out.set_pixel(x + 1 + d.x, y + 1 + d.y, Color("#e9dcc0"))
	out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ONE)
	return ImageTexture.create_from_image(out)


static var _shapes := {}


## Outline of the first picture of an item type, one colour: the sign of an empty place. null without any.
static func _shape(type: String) -> Texture2D:
	if not _shapes.has(type):
		_shapes[type] = null
		for item in DB.get_all("items"):
			var path := String(item.get("art", {}).get("icon", ""))
			if InventoryModel.type_of(item.id) != type or path == "" or not ResourceLoader.exists(path):
				continue
			var img: Image = load(path).get_image()
			if img == null:
				break
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					# Three tones are left of the picture, so it stays readable.
					img.set_pixel(x, y, Color.from_hsv(0, 0, 0.55 + 0.15 * floorf(c.get_luminance() * 3.99)) if c.a > 0.5 else Color.TRANSPARENT)
			_shapes[type] = ImageTexture.create_from_image(img)
			break
	return _shapes[type]


## Tiny item glyphs, about 16x16 around c (items without art).
static func _draw_icon(ci: CanvasItem, icon: String, c: Vector2, col: Color, font: Font, item_id: String) -> void:
	var dark := col.darkened(0.5)
	var metal := Color("#d8dde8")
	match icon:
		"sword":
			ci.draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), metal, 2)
			ci.draw_line(c + Vector2(-6, 2), c + Vector2(-2, 6), col, 2)
			ci.draw_line(c + Vector2(-7, 7), c + Vector2(-5, 5), dark, 2)
		"greatsword":
			ci.draw_line(c + Vector2(-5, 5), c + Vector2(7, -7), metal, 3)
			ci.draw_line(c + Vector2(-7, 2), c + Vector2(-2, 7), col, 2)
			ci.draw_line(c + Vector2(-8, 8), c + Vector2(-5, 5), dark, 2)
		"axe":
			ci.draw_line(c + Vector2(-5, 7), c + Vector2(3, -5), Color("#8a6f5a"), 2)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, -4), c + Vector2(4, 2), c + Vector2(1, -2)]), metal)
		"spear":
			ci.draw_line(c + Vector2(-7, 7), c + Vector2(4, -4), Color("#8a6f5a"), 1.5)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(7, -7), c + Vector2(2, -4), c + Vector2(4, -2)]), metal)
		"dagger":
			ci.draw_line(c + Vector2(-2, 2), c + Vector2(4, -4), metal, 2)
			ci.draw_line(c + Vector2(-4, 0), c + Vector2(0, 4), col, 2)
			ci.draw_line(c + Vector2(-5, 5), c + Vector2(-2, 2), dark, 2)
		"staff":
			ci.draw_line(c + Vector2(-5, 7), c + Vector2(4, -4), Color("#8a6f5a"), 2)
			ci.draw_circle(c + Vector2(5, -5), 2.5, col)
		"wand":
			ci.draw_line(c + Vector2(-4, 5), c + Vector2(3, -2), Color("#5a4636"), 2)
			ci.draw_circle(c + Vector2(4, -3), 1.5, Color("#ffb347"))
		"bow":
			ci.draw_arc(c + Vector2(-3, 0), 7, -PI / 2.6, PI / 2.6, 8, Color("#b0884a"), 2)
			ci.draw_line(c + Vector2(0, -6), c + Vector2(0, 6), metal, 1)
		"shield":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -6), c + Vector2(6, -6), c + Vector2(5, 2), c + Vector2(0, 7), c + Vector2(-5, 2)]), col)
			ci.draw_line(c + Vector2(0, -6), c + Vector2(0, 6), dark, 1)
		"book":
			ci.draw_rect(Rect2(c - Vector2(5, 6), Vector2(10, 12)), col)
			ci.draw_line(c + Vector2(-3, -6), c + Vector2(-3, 6), dark, 1)
		"quiver":
			ci.draw_rect(Rect2(c + Vector2(-3, -3), Vector2(6, 10)), Color("#8a6f5a"))
			for k in 3:
				ci.draw_line(c + Vector2(-2 + k * 2, -3), c + Vector2(-2 + k * 2, -7), metal, 1)
		"helmet":
			ci.draw_arc(c + Vector2(0, 2), 6, PI, TAU, 8, metal, 4)
			ci.draw_line(c + Vector2(-6, 3), c + Vector2(6, 3), col, 2)
		"hat":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(4, 3), c + Vector2(-4, 3)]), col)
			ci.draw_line(c + Vector2(-7, 4), c + Vector2(7, 4), col.darkened(0.2), 2)
		"armor":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-7, -5), c + Vector2(-3, -6), c + Vector2(0, -4), c + Vector2(3, -6), c + Vector2(7, -5), c + Vector2(5, 0), c + Vector2(4, 7), c + Vector2(-4, 7), c + Vector2(-5, 0)]), col)
		"robe":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-3, -7), c + Vector2(3, -7), c + Vector2(7, 7), c + Vector2(-7, 7)]), col)
			ci.draw_line(c + Vector2(0, -7), c + Vector2(0, 7), dark, 1)
		"boots":
			ci.draw_rect(Rect2(c + Vector2(-5, -6), Vector2(5, 10)), col)
			ci.draw_rect(Rect2(c + Vector2(-5, 2), Vector2(10, 4)), col)
		"glove":
			ci.draw_rect(Rect2(c + Vector2(-4, -2), Vector2(8, 7)), col)
			for k in 4:
				ci.draw_rect(Rect2(c + Vector2(-4 + k * 2.1, -6 + absf(k - 1.5)), Vector2(1.7, 5)), col)
			ci.draw_line(c + Vector2(4, 1), c + Vector2(7, -2), col, 2)
			ci.draw_rect(Rect2(c + Vector2(-4, 5), Vector2(8, 2)), dark)
		"belt":
			ci.draw_rect(Rect2(c + Vector2(-8, -2.5), Vector2(16, 5)), Color("#8a6f5a"))
			ci.draw_rect(Rect2(c + Vector2(-3, -3.5), Vector2(6, 7)), Color("#ffd75e"), false, 1.5)
		"earring":
			ci.draw_arc(c + Vector2(0, -3), 3, 0, TAU, 10, Color("#ffd75e"), 1.5)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 0), c + Vector2(3, 4), c + Vector2(0, 8), c + Vector2(-3, 4)]), Color("#8fd3ff"))
		"ring":
			ci.draw_arc(c + Vector2(0, 1), 4.5, 0, TAU, 12, Color("#ffd75e"), 2)
			ci.draw_circle(c + Vector2(0, -4), 2, Color("#8fd3ff"))
		"amulet":
			ci.draw_arc(c + Vector2(0, -3), 5, 0, PI, 8, Color("#ffd75e"), 1)
			ci.draw_circle(c + Vector2(0, 4), 3, Color("#c05090"))
		"potion":
			ci.draw_circle(c + Vector2(0, 2), 5, Color("#d04848"))
			ci.draw_rect(Rect2(c + Vector2(-1.5, -7), Vector2(3, 5)), metal)
		"pelt":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -5), c + Vector2(6, -6), c + Vector2(7, 5), c + Vector2(0, 7), c + Vector2(-7, 4)]), Color("#9a7a5a"))
		"ore":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 3), c + Vector2(-3, -5), c + Vector2(4, -6), c + Vector2(7, 2), c + Vector2(1, 6)]), Color("#8a8f9a"))
			ci.draw_circle(c + Vector2(1, -1), 1.5, Color("#d8b070"))
		"herb":
			ci.draw_line(c + Vector2(0, 7), c + Vector2(0, -5), Color("#3f7a3a"), 1)
			ci.draw_circle(c + Vector2(-3, -2), 3, Color("#6fbf5a"))
			ci.draw_circle(c + Vector2(3, -4), 3, Color("#6fbf5a"))
		_:
			var label := Loc.name_of("items", item_id).substr(0, 2)
			ci.draw_string(font, c + Vector2(-9, 3), label, HORIZONTAL_ALIGNMENT_CENTER, 18, 7, col)


## Dark field behind items on the light paper windows.
const FIELD := Color("#2c3550")
const FIELD_LIGHT := Color("#46527a")


## Cool field with a lighter middle, so wood, leather and steel all stand out; `rim` = colour of the frame.
static func draw_field(ci: CanvasItem, rect: Rect2, rim := Color("#c79a55")) -> void:
	var u := maxf(1.0, roundf(rect.size.y / 40.0))
	ci.draw_rect(rect, PaperBox.EDGE)
	ci.draw_rect(rect.grow(-u), rim)
	ci.draw_rect(rect.grow(-2.0 * u), PaperBox.EDGE)
	ci.draw_rect(rect.grow(-3.0 * u), FIELD)
	var room := rect.grow(-3.0 * u)
	var glow := Rect2(room.get_center(), Vector2.ZERO)
	for i in 3:  # steps instead of a gradient, like the pixel art
		var half := room.size * (0.42 - 0.1 * i)
		var r := Rect2(glow.position - half, half * 2.0)
		ci.draw_rect(Rect2(r.position + Vector2(u * 2, 0), r.size - Vector2(u * 4, 0)), FIELD.lerp(FIELD_LIGHT, (i + 1) / 3.0))
		ci.draw_rect(Rect2(r.position + Vector2(0, u * 2), r.size - Vector2(0, u * 4)), FIELD.lerp(FIELD_LIGHT, (i + 1) / 3.0))


## Quality of improved equipment as golden points in the corner, set gems in their own colour.
static func draw_quality(ci: CanvasItem, item_id: String, rect: Rect2) -> void:
	if not item_id.contains("+"):
		return
	var u := maxf(1.0, roundf(rect.size.x / 24.0))
	var work := ItemForge.parse(item_id)
	for i in int(work.quality):
		var r := Rect2(rect.position.x + i * 5.0 * u, rect.end.y - 4.0 * u, 4.0 * u, 4.0 * u)
		ci.draw_rect(r, Color("#3a2412"))
		ci.draw_rect(r.grow(-u), PaperBox.GOLD)
	for i in ItemForge.places(item_id):
		var r := Rect2(rect.end.x - 4.0 * u, rect.position.y + i * 5.0 * u, 4.0 * u, 4.0 * u)
		ci.draw_rect(r, Color("#3a2412"))
		ci.draw_rect(r.grow(-u), Color(String(DB.get_entry("items", work.gems[i]).get("color", "#ffffff"))) if i < work.gems.size() else Color("#8a6a48"))


## The same on top of a picture that is a control.
static func mark_quality(c: Control, item_id: String) -> void:
	if item_id.contains("+"):
		c.draw.connect(func(): draw_quality(c, item_id, Rect2(Vector2.ZERO, c.size)))


## Draws an item into a square of any size, for lists and equipment slots. "dim" = only a hint of it.
static func draw_item(ci: CanvasItem, item_id: String, rect: Rect2, dim := false) -> void:
	var tex := _art_icon(item_id)
	if tex == null:
		draw_type(ci, InventoryModel.type_of(item_id), rect, dim, item_id)
		draw_quality(ci, item_id, rect)
		return
	var room := minf(rect.size.x / tex.get_width(), rect.size.y / tex.get_height())
	var sz := tex.get_size() * (floorf(room * 2.0) / 2.0 if room >= 1.0 else room)
	ci.draw_texture_rect(tex, Rect2((rect.get_center() - sz / 2).round(), sz), false, Color(1, 1, 1, 0.35) if dim else Color.WHITE)
	draw_quality(ci, item_id, rect)


## The glyph of an item type.
static func draw_type(ci: CanvasItem, type: String, rect: Rect2, dim := false, item_id := "") -> void:
	var shape := _shape(type) if item_id == "" else null
	if shape != null:
		var room := minf(rect.size.x / shape.get_width(), rect.size.y / shape.get_height())
		var sz := shape.get_size() * (floorf(room * 2.0) / 2.0 if room >= 1.0 else room)
		ci.draw_texture_rect(shape, Rect2((rect.get_center() - sz / 2).round(), sz), false, Color("#8fa0d0", 0.75) if dim else Color("#d5dcf2"))
		return
	var icon := ""
	var tint := "#888888"
	for id in InventoryModel.path_of_type(type):
		var c := DB.get_entry("item_categories", id)
		icon = c.get("icon", icon)
		tint = c.get("color", tint)
	ci.draw_set_transform(rect.get_center(), 0.0, Vector2.ONE * minf(rect.size.x, rect.size.y) / 20.0)
	_draw_icon(ci, icon, Vector2.ZERO, Color(tint).lightened(0.35), ThemeDB.fallback_font, item_id)
	ci.draw_set_transform(Vector2.ZERO)
	if dim:
		ci.draw_rect(rect, Color(FIELD, 0.62))

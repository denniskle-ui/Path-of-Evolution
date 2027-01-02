class_name PaperPage
extends Control
## A full page of light paper, rebuilt from GameState whenever something changes (_build), with the
## pieces such pages share. All sizes are written for a phone screen 540 wide and go through z().

## Colour of what gets worse.
const BAD := Color("#a83224")

## Scale of all sizes.
var k := 1.0
var _box: VBoxContainer
var _sheet: Control
var _queued := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", StyleArt.table(16))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	_box = VBoxContainer.new()
	panel.add_child(_box)
	GameState.changed.connect(_queue)
	visibility_changed.connect(_queue)
	resized.connect(_queue)
	_queue()


## Fills _box.
func _build() -> void:
	pass


func wide() -> bool:
	return size.x > size.y


func z(n: float) -> int:
	return maxi(1, roundi(n * k))


func _queue() -> void:
	if not _queued and is_visible_in_tree():
		_queued = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_queued = false
	if size.x < 10.0:
		return
	k = size.y / 560.0 if wide() else size.x / 540.0
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_box.add_theme_constant_override("separation", z(8))
	_build()


## A window from below with a list; returns the list.
func open_sheet(title: String) -> VBoxContainer:
	close_sheet()
	_sheet = Control.new()
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_sheet)
	var shade := ColorRect.new()
	shade.color = Color("#14131c", 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e): if e is InputEventMouseButton and not e.pressed: close_sheet())
	_sheet.add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PaperBox.make(12, PaperBox.DESK))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_top = 6 if wide() else size.y * 0.22
	if wide():
		panel.offset_left = size.x * 0.2
		panel.offset_right = -size.x * 0.2
	_sheet.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", z(8))
	panel.add_child(box)
	var head := row_in(box, 8)
	self.title(head, title, 27).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button(head, Loc.t("ui.battle.close"), close_sheet, 20).custom_minimum_size = Vector2(z(110), z(40))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", z(6))
	scroll.add_child(list)
	return list


func close_sheet() -> void:
	if _sheet != null:
		_sheet.queue_free()
		_sheet = null


func row_in(parent: Control, gap: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", z(gap))
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(row)
	return row


func label(parent: Control, text: String, font_size: float, color := PaperBox.TEXT) -> Label:
	var l := PaperBox.label(text, z(font_size), color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


## A sheet of paper lying on the table with a list in it, held by brass pins (see StyleArt.pin).
func sheet_in(parent: Control, gap := 6.0, pins := []) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PaperBox.make(z(14)))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	StyleArt.pin(panel, pins)
	parent.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", z(gap))
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(list)
	return list


## A name or heading in small capitals.
func title(parent: Control, text: String, font_size: float, color := PaperBox.ACCENT) -> Label:
	var l := label(parent, text, font_size, color)
	l.add_theme_font_override("font", PaperBox.title_font())
	return l


func heading(parent: Control, text: String) -> void:
	title(parent, text, 24)


func button(parent: Control, text: String, cb: Callable, font_size: float, strong := false) -> Button:
	var b := Button.new()
	b.text = text
	PaperBox.style_button(b, PaperBox.GOLD if strong else PaperBox.BUTTON, z(font_size))
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## A choice out of [[id, text]]; `picked` gets the id.
func option(parent: Control, entries: Array, current: Variant, picked: Callable) -> OptionButton:
	var o := OptionButton.new()
	PaperBox.style_button(o, PaperBox.BUTTON, z(18))
	o.fit_to_longest_item = false
	o.clip_text = true
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.custom_minimum_size.y = z(34)
	o.mouse_filter = Control.MOUSE_FILTER_PASS
	for e: Array in entries:
		o.add_item(e[1])
		o.set_item_metadata(o.item_count - 1, e[0])
		if e[0] == current:
			o.select(o.item_count - 1)
	var popup := o.get_popup()
	popup.add_theme_font_override("font", PaperBox.font())
	popup.add_theme_font_size_override("font_size", z(21))
	popup.add_theme_constant_override("v_separation", z(8))
	popup.add_theme_stylebox_override("panel", PaperBox.make(8))
	popup.add_theme_stylebox_override("hover", _flat(PaperBox.GOLD, 2))
	for c in ["font_color", "font_hover_color"]:
		popup.add_theme_color_override(c, PaperBox.TEXT)
	o.item_selected.connect(func(i): picked.call(o.get_item_metadata(i)))
	parent.add_child(o)
	return o


## The outlined card of all pages.
func card_box(color: Color, margin: float) -> StyleArt:
	return PaperBox.card(color, z(margin), z(2))


func _flat(color: Color, margin: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_content_margin_all(z(margin))
	return sb


## A picture in a place of its own, `field` = piece of the menu style.
func framed(pic: Control, side: float, field := "field_plain") -> Control:
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(z(side), z(side))
	frame.size = frame.custom_minimum_size
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func():
		StyleArt.stamp(frame, field, Rect2(Vector2.ZERO, frame.size)))
	pic.position = Vector2(z(4), z(4))
	pic.size = frame.size - Vector2(z(8), z(8))
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	return frame


## The standing monster in a frame.
func monster_picture(id: String) -> Control:
	var sheet: Dictionary = CombatantFactory.from_monster(id, 1).msprite
	var pic := Control.new()
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not sheet.is_empty() and ResourceLoader.exists(sheet.get("file", "")):
		var tex: Texture2D = load(sheet.file)
		pic.draw.connect(func():
			var src := UnitIcon.crop(sheet, tex)
			var s := minf(pic.size.x / src.size.x, pic.size.y / src.size.y)
			pic.draw_texture_rect_region(tex, Rect2((pic.size - src.size * s) / 2.0, src.size * s), src))
	return framed(pic, 58, "field_jewel")


## What a change brings (GearDiff.between): only the difference of each value, skills learned, resting or back.
func show_diff(parent: Control, diff: Dictionary) -> void:
	if not diff.stats.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", z(12))
		flow.add_theme_constant_override("v_separation", 0)
		flow.mouse_filter = Control.MOUSE_FILTER_PASS
		parent.add_child(flow)
		for s: Array in diff.stats:
			var better: bool = s[2] > s[1]
			var name := Loc.t("ui.team.crit" if s[0] == "crit" else "ui.team." + s[0] if ["hp", "def", "res"].has(s[0]) else "stat." + s[0])
			flow.add_child(PaperBox.label("%s %s%d" % [name, "+" if better else "−", absi(s[2] - s[1])], z(19), TeamView.OK if better else BAD))
	for line: Array in [["learns", "ui.diff.learns", Color("#2f6a8f")], ["wakes", "ui.diff.wakes", TeamView.OK], ["stops", "ui.diff.stops", BAD]]:
		if not diff[line[0]].is_empty():
			label(parent, Loc.t(line[1], {"list": ", ".join(diff[line[0]].map(func(id): return Loc.name_of("skills", id)))}), 17, line[2])
	if diff.stats.is_empty() and diff.learns.is_empty() and diff.wakes.is_empty() and diff.stops.is_empty():
		label(parent, Loc.t("ui.diff.same"), 17, PaperBox.SOFT)

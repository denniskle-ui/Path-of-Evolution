class_name ShopWindow
extends Control
## Buying and selling: items in groups that open and close, a tap on the price tag trades one.

signal closed

var _keeper := ""
var _stage := 1
var _selling := false
var _open := {}
var _panel := PanelContainer.new()
var _groups := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _medal := PortraitMedal.new()
var _gold: Label
var _note: Label
var _back := Button.new()
var _head := HBoxContainer.new()
var _list := VBoxContainer.new()


func setup(keeper: String, stage: int, selling: bool) -> void:
	_keeper = keeper
	_stage = stage
	_selling = selling


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("#14131c", 0.5)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_panel.add_theme_stylebox_override("panel", PaperBox.make(12, PaperBox.DESK))
	add_child(_panel)
	_list.add_theme_constant_override("separation", 6)
	_panel.add_child(_list)
	_head.custom_minimum_size.y = 46
	_list.add_child(_head)
	var gap := Control.new()
	gap.custom_minimum_size.x = 88
	_head.add_child(gap)
	var title := PaperBox.label(_title(), 26, PaperBox.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(title)
	_gold = PaperBox.label("", 24, Color("#8a5a14"))
	_head.add_child(_gold)
	_head.add_child(_coin())
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.add_child(_scroll)
	_groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_groups.add_theme_constant_override("separation", 6)
	_scroll.add_child(_groups)
	_note = PaperBox.label("", 18, PaperBox.SOFT)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_child(_note)
	_back.text = Loc.t("ui.talk.back")
	_back.custom_minimum_size.y = 40
	PaperBox.style_button(_back, PaperBox.CARD, 21, PaperBox.ACCENT)
	_back.pressed.connect(func(): closed.emit())
	_list.add_child(_back)
	_medal.setup(_keeper)
	add_child(_medal)
	resized.connect(_layout)
	_fill()
	_layout()


func _title() -> String:
	return Loc.t("ui.talk.sell" if _selling else "ui.talk.buy")


func _items() -> Array:
	if not _selling:
		return ShopModel.stock(_stage)
	return GameState.inventory.keys().filter(func(id): return GameState.free_count(id) > 0)


func _clear() -> void:
	_gold.text = str(GameState.gold)
	for c in _groups.get_children():
		_groups.remove_child(c)
		c.queue_free()


## Fills anew and stays at the same place of the list.
func _refill() -> void:
	var at := _scroll.scroll_vertical
	_fill()
	_scroll.set_deferred("scroll_vertical", at)


# --- Parts for the windows of the crafts ----------------------------------------------

func _line(parent: Control, text: String, font_size: int, color: Color) -> void:
	var l := PaperBox.label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)


## Column for the texts of a row.
func _texts(row: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(v)
	return v


func _card(content: Control, color := PaperBox.CARD) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = PaperBox.RIM
	sb.set_border_width_all(2)
	sb.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(content)
	return card


## What something costs, each part green if there is enough of it.
func _needs(price: Dictionary) -> Control:
	var flow := HFlowContainer.new()
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	var parts := []
	if price.has("gold"):
		parts.append([_coin(), GameState.gold, int(price.gold), ""])
	for id in price.items:
		var icon := _icon(id)
		icon.custom_minimum_size = Vector2(24, 24)
		parts.append([icon, GameState.free_count(id), int(price.items[id]), Loc.name_of("items", id)])
	for p in parts:
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_PASS
		flow.add_child(pair)
		pair.add_child(p[0])
		var text := str(p[2]) if p[3] == "" else "%d/%d %s" % [mini(p[1], p[2]), p[2], p[3]]
		pair.add_child(PaperBox.label(text + " ", 17, Color("#4c7a34") if p[1] >= p[2] else PaperBox.ACCENT))
	return flow


func _do_button(text: String, blocked: bool, does: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(96, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.text = text
	b.disabled = blocked
	PaperBox.style_button(b, Color("#d8c9a4") if blocked else PaperBox.GOLD, 19)
	b.pressed.connect(does)
	return b


## A group that opens and closes: { "id", "title", "copies" }, one row per entry made by `row`.
func _fold(g: Dictionary, row: Callable) -> Control:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	var head := Button.new()
	head.custom_minimum_size.y = 34
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	PaperBox.style_button(head, PaperBox.CARD, 22)
	head.text = "%s  %s (%d)" % ["-" if _open[g.id] else "+", g.title, g.copies.size()]
	head.pressed.connect(func():
		_open[g.id] = not _open[g.id]
		_refill())
	list.add_child(head)
	if _open[g.id]:
		for c in g.copies:
			list.add_child(_card(row.call(c), PaperBox.PAPER))
	return _card(list)


## Name of a copy ({ "item", "who", "n" }) with the one who wears it or how many there are.
func _name_of(c: Dictionary) -> String:
	var name := Loc.name_of("items", c.item)
	if c.who != "":
		return "%s (%s)" % [name, GameState.character(c.who).display_name]
	return "%d x %s" % [c.n, name] if int(c.n) > 1 else name


func _fill() -> void:
	_clear()
	var groups := ShopModel.groups(_items())
	if groups.is_empty():
		var l := PaperBox.label(Loc.t("ui.shop.empty"), 20)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_groups.add_child(l)
	for i in groups.size():
		var g: Dictionary = groups[i]
		if not _open.has(g.id):
			_open[g.id] = i == 0
		_groups.add_child(_group(g))


func _group(g: Dictionary) -> Control:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PaperBox.CARD
	sb.border_color = PaperBox.RIM
	sb.set_border_width_all(2)
	sb.set_content_margin_all(2)
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	card.add_child(list)
	var head := Button.new()
	head.custom_minimum_size.y = 42
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	PaperBox.style_button(head, PaperBox.CARD, 22)
	for state in ["normal", "hover", "pressed"]:
		head.get_theme_stylebox(state).content_margin_left = 52  # room for the picture
	head.text = Loc.name_of("item_categories", g.id)
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.pressed.connect(func():
		_open[g.id] = not _open[g.id]
		_fill())
	var count := PaperBox.label(Loc.t("ui.shop.item") if g.items.size() == 1 else Loc.t("ui.shop.items", {"n": g.items.size()}), 17, PaperBox.SOFT)
	count.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	count.grow_vertical = Control.GROW_DIRECTION_BOTH
	count.offset_right = -32
	head.add_child(count)
	var icon := _icon(g.items[-1])
	icon.position = Vector2(4, 1)
	head.add_child(icon)
	head.draw.connect(func():
		var c := Vector2(head.size.x - 16, head.size.y / 2.0)
		head.draw_rect(Rect2(c - Vector2(5, 1), Vector2(10, 2)), Color("#a8741a"))
		if not _open[g.id]:
			head.draw_rect(Rect2(c - Vector2(1, 5), Vector2(2, 10)), Color("#a8741a")))
	list.add_child(head)
	if _open[g.id]:
		for id in g.items:
			list.add_child(_row(id))
	return card


func _row(id: String) -> Control:
	var row := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PaperBox.PAPER
	sb.set_content_margin_all(4)
	row.add_theme_stylebox_override("panel", sb)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(h)
	h.add_child(_icon(id))
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", -2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(texts)
	var name := PaperBox.label(Loc.name_of("items", id), 20)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(name)
	var about := PaperBox.label(_about(id), 16, PaperBox.SOFT)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(about)
	h.add_child(_tag(id))
	return row


func _about(id: String) -> String:
	var item := DB.get_entry("items", id)
	var parts: PackedStringArray = []
	for s in item.get("stat_bonus", {}):
		parts.append("%+d %s" % [int(item.stat_bonus[s]), Loc.t("stat." + s)])
	if item.has("block"):
		parts.append(Loc.t("ui.inv.block", {"block": roundi(float(item.block) * 100)}))
	for s in item.get("teaches", []):
		parts.append(Loc.t("ui.shop.teaches", {"skill": Loc.name_of("skills", s)}))
	if ItemForge.places(id) > 0:
		parts.append(GemWindow.places_text(id))
	if item.has("gem"):
		parts.append(GemWindow.gem_text(id, 0))
	var n := GameState.free_count(id) if _selling else int(GameState.inventory.get(id, 0))
	if n > (1 if _selling else 0):
		parts.append(Loc.t("ui.shop.owned", {"n": n}))
	return ", ".join(parts)


## The price tag is the button.
func _tag(id: String) -> Button:
	var price := ShopModel.sell_price(id) if _selling else ShopModel.price(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(88, 40)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	var poor := not _selling and price > GameState.gold
	PaperBox.style_button(b, Color(0, 0, 0, 0), 22)
	b.text = "%d    " % price
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.draw.connect(func():
		var col := Color("#d8c9a4") if poor else PaperBox.GOLD.darkened(0.12) if b.button_pressed else PaperBox.GOLD
		var hh := b.size.y / 2.0
		b.draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(b.size.x, 0), b.size, Vector2(12, b.size.y), Vector2(0, hh)]), col)
		b.draw_circle(Vector2(12, hh), 3, PaperBox.PAPER)
		_draw_coin(b, Vector2(b.size.x - 14, hh)))
	b.show_behind_parent = false
	# The text has to lie on top of the drawn tag.
	var l := PaperBox.label(str(price), 22, Color(PaperBox.TEXT, 0.5 if poor else 1.0))
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_right = -26
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.text = ""
	b.add_child(l)
	b.pressed.connect(_trade.bind(id))
	return b


func _trade(id: String) -> void:
	var name := Loc.name_of("items", id)
	if _selling:
		_note.text = Loc.t("ui.shop.sold", {"item": name}) if GameState.sell_item(id) else ""
	elif GameState.gold < ShopModel.price(id):
		_note.text = Loc.t("ui.shop.poor")
	elif GameState.buy_item(id):
		_note.text = Loc.t("ui.shop.bought", {"item": name})
	else:
		_note.text = Loc.t("ui.shop.full")
	_refill()


static func _icon(id: String) -> TextureRect:
	var t := TextureRect.new()
	var path := String(DB.get_entry("items", id).get("art", {}).get("icon", ""))
	if path != "" and ResourceLoader.exists(path):
		t.texture = load(path)
	t.custom_minimum_size = Vector2(40, 40)
	t.size = t.custom_minimum_size
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	InventoryGrid.mark_quality(t, id)
	return t


static func _coin() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(20, 20)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): _draw_coin(c, Vector2(10, c.size.y / 2.0)))
	return c


static func _draw_coin(on: Control, at: Vector2) -> void:
	at = at.round()
	for r: Array in [[Rect2(-5, -7, 10, 14), "#6b4310"], [Rect2(-7, -5, 14, 10), "#6b4310"], [Rect2(-5, -5, 10, 10), "#e8b53a"], [Rect2(-5, -5, 8, 2), "#ffe79a"], [Rect2(-5, -5, 2, 8), "#ffe79a"], [Rect2(-3, 3, 8, 2), "#b57c17"], [Rect2(3, -3, 2, 8), "#b57c17"]]:
		on.draw_rect(Rect2(at + r[0].position, r[0].size), Color(r[1]))


func _layout() -> void:
	var w := minf(size.x - 16, 460)
	var top := 28.0
	# On a phone lying on its side the list needs the height: the way back moves into the head.
	var wide := size.x > size.y * 1.3
	var parent: Control = _head if wide else _list
	if _back.get_parent() != parent:
		_back.reparent(parent, false)
	_back.text = " %s " % Loc.t("ui.room.back") if wide else Loc.t("ui.talk.back")
	_note.visible = not wide
	_panel.position = Vector2((size.x - w) / 2.0, top).round()
	_panel.size = Vector2(w, size.y - top - 8).round()
	_medal.position = _panel.position + Vector2(8, -22)

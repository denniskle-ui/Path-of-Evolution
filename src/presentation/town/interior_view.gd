class_name InteriorView
extends Control
## The inside of a building (data/interiors): one picture per stage, guests who walk around the
## furniture, flickering fires and a panel with the rooms and what the building offers.
## The stage is only chosen here for looking at it, until buildings can really be extended.

signal left

## Interface pixels kept free for the panel.
const PANEL_HEIGHT := 128.0
## The door in the pictures of all side rooms.
const BACK_DOOR := Rect2(74, 108, 34, 68)

## Chosen stage per building, kept while the game runs.
static var stages := {}

var entry: Dictionary
var _world := Node2D.new()
var _fires: Array[Sprite2D] = []
var _clock := 0.0
var _panel := PanelContainer.new()
var _list := VBoxContainer.new()
var _room := 0


func setup(p_entry: Dictionary) -> void:
	entry = p_entry


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var bg := ColorRect.new()
	bg.color = Color("#14131c")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	add_child(_world)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1d2b53", 0.94)
	sb.border_color = Color("#ffce3a")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(6)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	_list.add_theme_constant_override("separation", 3)
	_panel.add_child(_list)
	_panel.minimum_size_changed.connect(_layout.call_deferred)  # wrapped texts know their height late
	resized.connect(_layout)
	_show()


func stage() -> int:
	return stages.get(entry.id, 1)


func _show() -> void:
	_build_room()
	_build_panel()
	_layout()


func _build_room() -> void:
	for c in _world.get_children():
		c.queue_free()
	_fires.clear()
	var n := stage()
	var room: Dictionary = entry.rooms[_room]
	var now: Dictionary = room.stages[n]
	var file := "res://assets/town/interior/%s_%s_%d" % [entry.id, room.id, n]
	var picture := Sprite2D.new()
	picture.centered = false
	picture.texture = load(file + ".png")
	_world.add_child(picture)
	var depth: Texture2D = load(file + "_depth.png")
	if int(now.guests) > 0:
		# The walkers of the town work here too; the room is a very small town to them.
		var walk := TownWalk.new(now)
		var place := entry.merged({"doors": room.doors})
		var shadow := TownView._shadow_texture()
		var figures: Array = DB.get_entry("town", "home").walkers.duplicate()
		figures.shuffle()
		for id in figures.slice(0, int(now.guests)):
			var w := TownWalker.new()
			w.setup(place, walk, Appearance.resolved_sheet(id), depth, shadow)
			w.speed = randf_range(1.6, 2.4)  # tiles are half as big as outside
			w.tile = walk.random_point()
			_world.add_child(w)
	for f in now.fires:
		var glow := Sprite2D.new()
		glow.texture = TownMotion._glow_texture()
		glow.position = Vector2(f[0], f[1])
		glow.scale = Vector2.ONE * float(f[2]) * 2.0 / glow.texture.get_width()
		glow.material = CanvasItemMaterial.new()
		glow.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.set_meta("strength", float(f[3]))
		_world.add_child(glow)
		_fires.append(glow)


func _process(delta: float) -> void:
	_clock += delta
	for i in _fires.size():
		var t := _clock + i * 1.7
		_fires[i].modulate.a = float(_fires[i].get_meta("strength")) * (0.34 + 0.06 * sin(t * 7.0) + 0.05 * sin(t * 17.3))


# --- Panel --------------------------------------------------------------------------

func _build_panel() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var head := _row()
	var title := _label(head, Loc.name_of("town", entry.id), 14, Color("#ffce3a"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(head, Loc.t("ui.room.back"), func(): left.emit())

	var rooms := _row()
	for i in entry.rooms.size():
		_button(rooms, Loc.t("room." + entry.rooms[i].id), _go_to_room.bind(i), i == _room)

	var id: String = entry.rooms[_room].id
	if id == "backroom":
		_text(Loc.t("room.backroom.desc"))
	elif stage() == 0:
		_text(Loc.t("ui.room.closed"))
	else:
		var parts: PackedStringArray = []
		for o in entry.options:
			var name := Loc.t("dish." + o.id)
			if int(o.stage) > stage():
				name += " (%s)" % Loc.t("ui.room.from_stage", {"n": int(o.stage)})
			parts.append(name)
		if id == "kitchen":
			_text(Loc.t("room.kitchen.desc"))
		_text("%s: %s. %s." % [Loc.t("ui.room.dishes"), ", ".join(parts), Loc.t("ui.town.later")])

	var look := _row()
	_label(look, Loc.t("ui.room.stage"), 10, Color.WHITE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in entry.rooms[_room].stages.size():
		_button(look, str(i), _set_stage.bind(i), i == stage())


func _go_to_room(i: int) -> void:
	_room = i
	_show()


func _set_stage(i: int) -> void:
	stages[entry.id] = i
	_show()


func _row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	_list.add_child(r)
	return r


func _label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _text(text: String) -> void:
	_label(_list, text, 10, Color.WHITE).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _button(parent: Control, text: String, cb: Callable, chosen := false) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(28, 26)
	b.add_theme_font_size_override("font_size", 11)
	if chosen:
		b.add_theme_color_override("font_color", Color("#ffce3a"))
	b.pressed.connect(cb)
	parent.add_child(b)


# --- Layout -------------------------------------------------------------------------

func _layout() -> void:
	if size.x < 1 or size.y < 1:
		return
	# A phone lying on its side has the panel next to the room.
	var wide := size.x > size.y * 1.3
	var w := minf(size.x - 8, 420) if not wide else minf(size.x * 0.4, 260)
	_panel.custom_minimum_size.x = w
	_panel.reset_size()
	_panel.position = (Vector2(size.x - w - 4, (size.y - _panel.size.y) / 2.0) if wide
			else Vector2((size.x - w) / 2.0, size.y - _panel.size.y - 4)).round()
	var area := Vector2(size.x - w - 4, size.y) if wide else Vector2(size.x, size.y - maxf(PANEL_HEIGHT, _panel.size.y))
	var room := Vector2(entry.size[0], entry.size[1])
	# Whole screen pixels per picture pixel, so the pixel art stays even; a small part of the outer posts
	# may be cut when the next bigger size nearly fits.
	var px := maxf(1.0, get_tree().root.get_final_transform().get_scale().x)
	var fit := minf(area.x / (room.x - 30.0), area.y / (room.y - 40.0))
	var zoom := maxf(floorf(fit * px + 0.15), 1.0) / px
	_world.scale = Vector2.ONE * zoom
	_world.position = ((area - room * zoom) / 2.0 * px).round() / px


## A door leads to the next room; from there the only door leads back to the first one.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not event.pressed:
		var at: Vector2 = (event.position - _world.position) / _world.scale
		if _room > 0:
			if BACK_DOOR.has_point(at):
				_go_to_room(0)
			return
		for i in entry.rooms.size():
			var d: Array = entry.rooms[i].get("door", [])
			if not d.is_empty() and Rect2(d[0], d[1], d[2], d[3]).has_point(at):
				_go_to_room(i)

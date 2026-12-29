class_name TownView
extends Control
## "Town" tab, the home of the game: a baked town picture (day and evening) with strolling people,
## running water and flickering fires (TownMotion).
## Drag to look around, pinch or use the wheel to zoom. Yellow markers show the places to tap; the
## list in the corner jumps to a place. Places, markers and lights come from data/town.
## The picture is drawn at whole steps of screen pixels, so the pixel art stays even.

## A page is wanted: that of a place ("team", "inventory", "hunt"), "quests" or "settings".
signal open_requested(tab: String)

enum Light { AUTO, DAY, EVENING }

const ICON := Vector2(46, 55)
const ICONS_PER_ROW := 6
## Interface pixels of the town to be seen at the start: across / from top to bottom.
const START_AREA := Vector2(520, 420)
const MAX_ZOOM := 2.0
## A touch that moves less than this is a tap.
const TAP_SLOP := 8.0
const FADE_TIME := 1.5
const ENTER_TIME := 0.7

## Kept while the game runs, also when the interface is rebuilt.
static var light := Light.AUTO

var town: Dictionary
var _world := Node2D.new()
var _evening_picture := Sprite2D.new()
var _markers := {}  # building id -> Sprite2D
var _quest_marks := {}  # building id -> Node2D, seen when somebody there has a quest
var _motion := TownMotion.new()
var _walkers: Array[TownWalker] = []
var _walk: TownWalk
var _patients: Array[TownPatient] = []
## Start of the recovery the patients belong to (GameState.recovery).
var _patients_from := 0.0
var _depth_image: Image
var _focus := Vector2.ZERO
var _zoom := 0.0
var _evening := 0.0
var _clock := 0.0
var _touches := {}  # finger -> position
var _moved := 0.0
var _glide: Tween
## The picture follows the beaten team until it is home or the player looks elsewhere.
var _follow := false
var _icons: Texture2D
var _light_btn: Button
var _quests_btn: Button
var _places: ScrollContainer
var _card: PanelContainer
var _card_icon: TextureRect
var _card_name: Label
var _card_text: Label
var _card_open: Button
var _selected: Dictionary = {}
var _curtain := ColorRect.new()
var _outside_zoom := 1.0  # as it was before entering a house
var _interior: InteriorView


## Tile position (x down-right, y down-left) to a pixel of the town picture.
static func to_map(entry: Dictionary, tile: Vector2) -> Vector2:
	return Vector2(entry.origin[0], entry.origin[1]) + Vector2(tile.x - tile.y, tile.x + tile.y) * Vector2(entry.tile[0], entry.tile[1]) / 2.0


func _ready() -> void:
	clip_contents = true
	town = DB.get_entry("town", "home")
	_icons = load("res://assets/town/town_icons.png")
	add_child(_world)
	for picture in ["day", "evening"]:
		var s := _evening_picture if picture == "evening" else Sprite2D.new()
		s.centered = false
		s.texture = load("res://assets/town/town_%s.webp" % picture)
		_world.add_child(s)
	var depth: Texture2D = load("res://assets/town/town_depth.png")
	_depth_image = depth.get_image()
	_motion.setup(town, depth)
	_world.add_child(_motion)
	_add_walkers(depth)
	for b in town.buildings:
		var m := Sprite2D.new()
		m.texture = _icon(b)
		m.offset = Vector2(0, -ICON.y / 2.0)
		m.position = Vector2(b.marker[0], b.marker[1])
		_world.add_child(m)
		_markers[b.id] = m
		var mark := Node2D.new()
		mark.draw.connect(func(): QuestView.draw_mark(mark, Vector2.ZERO, 1.0))
		mark.position = Vector2(ICON.x / 2.0 - 4, -ICON.y + 4)
		m.add_child(mark)
		_quest_marks[b.id] = mark
	_update_quest_marks()
	GameState.changed.connect(_update_quest_marks)
	_build_ui()
	_curtain.color = Color(0.03, 0.03, 0.06, 0.0)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.hide()
	add_child(_curtain)
	_evening = 1.0 if _is_evening() else 0.0
	_focus = _place_focus(_building(town.start_focus))
	resized.connect(_on_resized)
	visibility_changed.connect(_on_visibility_changed)
	_on_resized()


func _add_walkers(depth: Texture2D) -> void:
	var walk := TownWalk.new(town)
	_walk = walk
	var shadow := _shadow_texture()
	for id in town.walkers:
		var w := TownWalker.new()
		w.setup(town, walk, Appearance.resolved_sheet(id), depth, shadow)
		w.speed = randf_range(0.8, 1.3)
		w.tile = w.stroll_target()
		_walkers.append(w)
	for id in town.animals:
		var a := TownWalker.new()
		a.setup(town, walk, DB.get_entry("monsters", id).sprite, depth, shadow)
		a.speed = 0.6
		a.paddock = Rect2(town.paddock[0], town.paddock[1], town.paddock[2], town.paddock[3])
		a.tile = a.paddock.position + Vector2(randf(), randf()) * a.paddock.size
		_walkers.append(a)
	for w in _walkers:
		_world.add_child(w)


## A beaten team comes in from the forest's edge and goes to the house of healing.
func _update_patients() -> void:
	if GameState.is_recovering() and _patients_from != GameState.recovery.from:
		_patients_from = GameState.recovery.from
		for p in _patients:
			_walkers.erase(p)
			p.queue_free()
		_patients.clear()
		var from := _building(town.way_home[0])
		var to := _building(town.way_home[1])
		var way := _walk.path(Vector2(from.door[0], from.door[1]), Vector2(to.door[0], to.door[1]))
		for c in GameState.members():
			var sheet: Dictionary = CombatantFactory.from_character(c).get("msprite", {})
			if sheet.is_empty():
				continue  # classic figures have no town pictures
			var p := TownPatient.new()
			p.setup(town, _walk, sheet, load("res://assets/town/town_depth.png"), _shadow_texture())
			p.lag = _patients.size() * 1.1
			p.set_way(way)
			_patients.append(p)
			_walkers.append(p)
			_world.add_child(p)
	if _selected.get("id", "") == town.way_home[1]:
		_card_text.text = GameState.recovery_text() if GameState.is_recovering() else Loc.desc_of("town", _selected.id)
		_layout_card()  # the text changes, and right after a fight the size of the tab does too


## Opens the card of the house of healing and follows the team on its way there.
func show_patients() -> void:
	_update_patients()
	_places.hide()
	_select(_building(town.way_home[1]))
	if _glide:
		_glide.kill()
	if _curtain.visible or _interior:  # the player was inside a house
		if _interior:
			_interior.queue_free()
			_interior = null
		_world.show()
		_curtain.hide()
		_zoom = _outside_zoom
	_follow = true


## A flat ellipse in whole pixels.
static func _shadow_texture() -> Texture2D:
	var img := Image.create_empty(24, 10, false, Image.FORMAT_RGBA8)
	for y in 10:
		for x in 24:
			if (Vector2(x - 11.5, y - 4.5) / Vector2(11.5, 4.5)).length_squared() <= 1.0:
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)


func _icon(b: Dictionary) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = _icons
	t.region = Rect2(Vector2(int(b.icon) % ICONS_PER_ROW, int(b.icon) / ICONS_PER_ROW) * ICON, ICON)
	return t


func _update_quest_marks() -> void:
	for id in _quest_marks:
		_quest_marks[id].visible = GameState.has_quest_mark(id)
	if _quests_btn:
		var n := GameState.quests_at().size()
		_quests_btn.text = Loc.t("ui.tab.quests") + (" (%d)" % n if n > 0 else "")


func _building(id: String) -> Dictionary:
	for b in town.buildings:
		if b.id == id:
			return b
	return {}


# --- Controls on top ----------------------------------------------------------------

func _build_ui() -> void:
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	top.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(top)
	_quests_btn = _button(top, "", func(): open_requested.emit("quests"))
	_light_btn = _button(top, "", _cycle_light)
	_button(top, Loc.t("ui.town.places"), func(): _places.visible = not _places.visible)
	var gear := _button(top, "", func(): open_requested.emit("settings"))
	gear.tooltip_text = Loc.t("ui.tab.settings")
	gear.draw.connect(_draw_gear.bind(gear))
	_update_quest_marks()
	_show_light_name()

	_places = ScrollContainer.new()
	_places.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_places.hide()
	add_child(_places)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	_places.add_child(list)
	for b in town.buildings:
		var btn := _button(list, Loc.name_of("town", b.id), _jump_to.bind(b))
		btn.icon = _icon(b)
		btn.expand_icon = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.mouse_filter = Control.MOUSE_FILTER_PASS  # dragging over the buttons scrolls the list

	_card = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1d2b53", 0.94)
	sb.border_color = Color("#ffce3a")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(6)
	_card.add_theme_stylebox_override("panel", sb)
	_card.hide()
	add_child(_card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_card.add_child(row)
	_card_icon = TextureRect.new()
	_card_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_card_icon)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(texts)
	_card_name = Label.new()
	_card_name.add_theme_font_size_override("font_size", 14)
	_card_name.add_theme_color_override("font_color", Color("#ffce3a"))
	texts.add_child(_card_name)
	_card_text = Label.new()
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.add_theme_font_size_override("font_size", 10)
	texts.add_child(_card_text)
	_card_open = _button(row, Loc.t("ui.town.open"), _open_selected)
	_card_open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var close_btn := _button(row, "×", _select.bind({}))
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(26, 26)
	b.add_theme_font_size_override("font_size", 11)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _on_resized() -> void:
	if size.x < 1 or size.y < 1:
		return
	if _zoom == 0.0:
		_zoom = _even_zoom(minf(size.x / START_AREA.x, size.y / START_AREA.y))
	_places.position = Vector2(size.x - 134, 36)
	_places.size = Vector2(130, minf(size.y - 40, 28.0 * town.buildings.size()))
	_layout_card()
	_apply_camera()


func _layout_card() -> void:
	var w := minf(size.x - 8, 420)
	_card.size = Vector2(w, 0)
	_card.reset_size()
	_card.size.x = w
	_card.position = Vector2((size.x - w) / 2.0, size.y - _card.size.y - 4).round()


## Shows the card of a place; {} closes it.
func _select(b: Dictionary) -> void:
	_selected = b
	_card.visible = not b.is_empty()
	if b.is_empty():
		return
	_card_icon.texture = _icon(b)
	_card_name.text = Loc.name_of("town", b.id)
	var inside := DB.has_entry("interiors", b.id)
	var opens: bool = inside or b.has("opens")
	_card_open.text = Loc.t("ui.town.enter" if inside else "ui.town.open")
	_card_text.text = Loc.desc_of("town", b.id) + ("" if opens else "\n" + Loc.t("ui.town.later")) + ("\n" + Loc.t("ui.quest.marker") if GameState.has_quest_mark(b.id) else "")
	_card_open.visible = opens
	_layout_card()
	_layout_card.call_deferred()  # once more when the wrapped text knows its height


func _jump_to(b: Dictionary) -> void:
	_follow = false
	_places.hide()
	_select(b)
	if _glide:
		_glide.kill()
	_glide = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_glide.tween_property(self, "_focus", _place_focus(b), 0.6)


func _open_selected() -> void:
	if DB.has_entry("interiors", _selected.id):
		_enter(_selected)
	else:
		if _selected.has("area"):
			GameState.area_id = _selected.area  # the hunt tab shows this area then
		open_requested.emit(_selected.opens)


## Zooms to the door of a house and fades over to the room behind it.
func _enter(b: Dictionary) -> void:
	if _interior or _curtain.visible:
		return
	_places.hide()
	_select({})
	var from := _zoom
	_outside_zoom = from
	if _glide:
		_glide.kill()
	_curtain.show()
	_curtain.color.a = 0.0
	_glide = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_glide.tween_property(self, "_focus", to_map(town, Vector2(b.door[0], b.door[1])) - Vector2(0, 20), ENTER_TIME)
	_glide.parallel().tween_property(self, "_zoom", from * 3.0, ENTER_TIME)
	_glide.parallel().tween_property(_curtain, "color:a", 1.0, ENTER_TIME * 0.4).set_delay(ENTER_TIME * 0.6)
	_glide.tween_callback(func():
		_interior = InteriorView.new()
		_interior.setup(DB.get_entry("interiors", b.id))
		_interior.left.connect(_leave.bind(from))
		_interior.open_requested.connect(func(tab: String): open_requested.emit(tab))
		_interior.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_interior)
		move_child(_curtain, -1)
		_world.hide())
	_glide.tween_property(_curtain, "color:a", 0.0, ENTER_TIME * 0.5)
	_glide.tween_callback(_curtain.hide)


func _leave(zoom: float) -> void:
	if _curtain.visible:
		return
	_curtain.show()
	_glide = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_glide.tween_property(_curtain, "color:a", 1.0, ENTER_TIME * 0.4)
	_glide.tween_callback(func():
		_interior.queue_free()
		_interior = null
		_world.show())
	_glide.tween_property(self, "_zoom", zoom, ENTER_TIME)
	_glide.parallel().tween_property(_curtain, "color:a", 0.0, ENTER_TIME * 0.5)
	_glide.tween_callback(_curtain.hide)


## The marker of a house sits near its roof; the middle of the picture should be the house itself.
func _place_focus(b: Dictionary) -> Vector2:
	return Vector2(b.marker[0], b.marker[1] + 70)


# --- Day and evening ----------------------------------------------------------------

func _is_evening() -> bool:
	if light != Light.AUTO:
		return light == Light.EVENING
	var hour: int = Time.get_time_dict_from_system().hour
	return hour >= int(town.evening.from) or hour < int(town.evening.to)


func _cycle_light() -> void:
	light = (light + 1) % Light.size() as Light
	_show_light_name()


func _show_light_name() -> void:
	_light_btn.text = Loc.t(["ui.town.auto", "ui.town.day", "ui.town.evening"][light])


# --- Camera -------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_update_patients()
	if _follow:
		if _patients.is_empty() or GameState.way_home_done() >= 1.0 or not GameState.is_recovering():
			_follow = false
		else:
			_focus = to_map(town, _patients[0].tile) - Vector2(0, 20)
	var target := 1.0 if _is_evening() else 0.0
	if _evening != target:
		_evening = move_toward(_evening, target, delta / FADE_TIME)
		queue_redraw()
	_evening_picture.visible = _evening > 0.0
	_evening_picture.modulate.a = _evening
	_motion.evening = _evening
	for w in _walkers:
		w.evening = _evening
	_apply_camera()


func _on_visibility_changed() -> void:
	# Nobody walks while another tab is open.
	_touches.clear()
	_world.process_mode = Node.PROCESS_MODE_INHERIT if is_visible_in_tree() else Node.PROCESS_MODE_DISABLED
	set_process(is_visible_in_tree())


func _pixel_scale() -> float:
	return maxf(1.0, get_tree().root.get_final_transform().get_scale().x) if is_inside_tree() else 1.0


## The closest zoom that shows every pixel of the picture as a whole number of screen pixels.
func _even_zoom(z: float) -> float:
	var px := _pixel_scale()
	return clampf(maxf(roundf(z * px), 1.0) / px, 1.0 / px, MAX_ZOOM)


func _apply_camera() -> void:
	var area := Rect2(Vector2.ZERO, Vector2(town.size[0], town.size[1])).grow(-minf(120.0, size.x / 4.0))
	_focus = _focus.clamp(area.position, area.end)
	var px := _pixel_scale()
	_world.scale = Vector2.ONE * _zoom
	_world.position = ((size / 2.0 - _focus * _zoom) * px).round() / px
	var marker_scale := _marker_scale() / _zoom
	for id in _markers:
		var m: Sprite2D = _markers[id]
		m.scale = Vector2.ONE * marker_scale * (1.15 if id == _selected.get("id", "") else 1.0)
		m.offset.y = -ICON.y / 2.0 + roundf(sin(_clock * 2.5 + m.position.x) * 1.5)


## Markers keep their size on screen at every zoom; small on low screens (phone lying on its side).
func _marker_scale() -> float:
	return 1.0 if minf(size.x, size.y) >= 400.0 else 0.6


func _zoom_at(point: Vector2, z: float) -> void:
	var at := (point - _world.position) / _zoom
	_zoom = clampf(z, 1.0 / _pixel_scale(), MAX_ZOOM)
	_focus = at + (size / 2.0 - point) / _zoom
	_apply_camera()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(town.background).lerp(Color(town.evening.background), _evening))


# The mouse arrives as a touch too (emulate_touch_from_mouse), so only touches are handled here.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touches.is_empty():
				_moved = 0.0
			_touches[event.index] = event.position
			_follow = false
			if _glide:
				_glide.kill()
		elif _touches.erase(event.index):
			if _touches.is_empty() and _moved < TAP_SLOP:
				_tap(event.position)
			elif _touches.is_empty():
				_zoom_at(size / 2.0, _even_zoom(_zoom))
	elif event is InputEventScreenDrag and _touches.has(event.index):
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step := (1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0) / _pixel_scale()
		_zoom_at(event.position, _even_zoom(_zoom + step))


func _drag(finger: int, to: Vector2) -> void:
	var from: Vector2 = _touches[finger]
	_moved += from.distance_to(to)
	_touches[finger] = to
	if _touches.size() == 1:
		_focus -= (to - from) / _zoom
	elif _touches.size() == 2:
		var other: Vector2 = _touches.values()[0] if _touches.keys()[1] == finger else _touches.values()[1]
		_focus -= (to - from) / 2.0 / _zoom
		_zoom_at((to + other) / 2.0, _zoom * to.distance_to(other) / maxf(from.distance_to(other), 1.0))
	_apply_camera()


## A marker or any visible part of the house selects a place.
func _tap(point: Vector2) -> void:
	_places.hide()
	_select(_place_at((point - _world.position) / _zoom))


func _place_at(p: Vector2) -> Dictionary:
	var icon := ICON * _marker_scale() / _zoom
	for b in town.buildings:
		var at := Vector2(b.marker[0], b.marker[1])
		if Rect2(at - Vector2(icon.x / 2.0, icon.y), icon).grow(4.0 / _zoom).has_point(p):
			return b
	if Rect2(Vector2.ZERO, _depth_image.get_size()).has_point(p):
		var number := int(roundf(_depth_image.get_pixelv(Vector2i(p)).b8 / 20.0))
		if number > 0:
			return town.buildings[number - 1]
	return {}


static func _draw_gear(b: Button) -> void:
	var c := b.size / 2.0
	var r := b.size.y * 0.23
	for i in 8:
		var d := Vector2.from_angle(TAU * i / 8.0)
		b.draw_line(c + d * r, c + d * r * 1.55, Color.WHITE, r * 0.5)
	b.draw_arc(c, r * 0.85, 0, TAU, 24, Color.WHITE, r * 0.6)

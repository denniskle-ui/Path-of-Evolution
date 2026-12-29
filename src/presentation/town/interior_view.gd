class_name InteriorView
extends Control
## The inside of a building (data/interiors): one picture of the whole house per stage, larger than
## the screen and moved with the finger, guests who walk around the furniture, flickering fires and
## the person who works here. A tap on them opens the talk window, there also the shop, quests and what
## the next stage of the house brings and costs. A card at the bottom only shows where nobody works yet
## and while the next stage is looked at.

signal left
## The talk leads to a tab of the game ("team").
signal open_requested(tab: String)

const TAP_SLOP := 8.0

## Stage to look at per building instead of the built one.
static var stages := {}

var entry: Dictionary
var _world := Node2D.new()
var _fires: Array[Sprite2D] = []
var _clock := 0.0
var _plate := Label.new()  # name of the house
var _exit: Button
var _panel := PanelContainer.new()
var _list := VBoxContainer.new()
var _focus := Vector2.ZERO
var _zoom := 1.0
var _moved := 0.0
var _keeper: Sprite2D
var _bubble: Sprite2D
var _talk: TalkWindow
var _shop: ShopWindow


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
	_panel.add_theme_stylebox_override("panel", PaperBox.make(12))
	add_child(_panel)
	_list.add_theme_constant_override("separation", 6)
	_panel.add_child(_list)
	_panel.minimum_size_changed.connect(_layout.call_deferred)  # wrapped texts know their height late
	_plate.add_theme_stylebox_override("normal", PaperBox.make(7))
	_plate.add_theme_font_override("font", PaperBox.font())
	_plate.add_theme_font_size_override("font_size", 19)
	_plate.add_theme_color_override("font_color", PaperBox.ACCENT)
	_plate.text = Loc.name_of("town", entry.id)
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.position = Vector2(4, 4)
	add_child(_plate)
	_exit = _button(self, Loc.t("ui.room.back"), _leave)
	resized.connect(_layout)
	_show()
	_look_at(now().views.keys()[0])


func stage() -> int:
	return stages.get(entry.id, GameState.house_stage(entry.id))


func now() -> Dictionary:
	return entry.stages[stage()]


func _show() -> void:
	_build_house()
	_build_panel()
	_layout()


func _build_house() -> void:
	for c in _world.get_children():
		c.queue_free()
	_fires.clear()
	_keeper = null
	_bubble = null
	var state := now()
	var file := "res://assets/town/interior/%s_%d" % [entry.id, stage()]
	var picture := Sprite2D.new()
	picture.centered = false
	picture.texture = load(file + ".png")
	_world.add_child(picture)
	var depth: Texture2D = load(file + "_depth.png")
	var place := entry.merged(state)
	var shadow := TownView._shadow_texture()
	if int(state.guests) > 0:
		# The walkers of the town come here too; the house is a very small town to them.
		var walk := TownWalk.new(state)
		var figures: Array = DB.get_entry("town", "home").walkers.duplicate()
		figures.shuffle()
		for i in int(state.guests):
			var w := TownWalker.new()
			w.setup(place, walk, Appearance.resolved_sheet(figures[i % figures.size()]), depth, shadow)
			w.speed = randf_range(1.6, 2.4)  # tiles are half as big as outside
			w.tile = walk.random_point()
			_world.add_child(w)
	if not state.keeper.is_empty():
		_add_keeper(place, depth, shadow)
	for f in state.fires:
		var glow := Sprite2D.new()
		glow.texture = TownMotion._glow_texture()
		glow.position = Vector2(f[0], f[1])
		glow.scale = Vector2.ONE * float(f[2]) * 2.0 / glow.texture.get_width()
		glow.material = CanvasItemMaterial.new()
		glow.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.set_meta("strength", float(f[3]))
		_world.add_child(glow)
		_fires.append(glow)


## The person who works here, standing at their place, with a bubble that asks for a tap.
func _add_keeper(place: Dictionary, depth: Texture2D, shadow: Texture2D) -> void:
	var tile := Vector2(now().keeper[0], now().keeper[1])
	_keeper = Sprite2D.new()
	_keeper.texture = load("res://assets/town/keepers/%s.png" % entry.keeper)
	_keeper.centered = false
	_keeper.position = TownView.to_map(place, tile).round()
	_keeper.offset = Vector2(-floorf(_keeper.texture.get_width() / 2.0), 3 - _keeper.texture.get_height())
	var ground := Sprite2D.new()
	ground.texture = shadow
	ground.position = _keeper.position
	ground.modulate = Color(0, 0, 0, 0.3)
	for s: Sprite2D in [ground, _keeper]:
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/presentation/town/town_depth.gdshader")
		m.set_shader_parameter("depth_map", depth)
		m.set_shader_parameter("map_size", Vector2(place.size[0], place.size[1]))
		m.set_shader_parameter("map_pos", s.position)
		m.set_shader_parameter("depth", tile.x + tile.y)
		s.material = m
		_world.add_child(s)
	_bubble = Sprite2D.new()
	_bubble.texture = preload("res://assets/town/keepers/bubble.png")
	_bubble.position = _keeper.position + Vector2(0, _keeper.offset.y - 9)
	_bubble.z_index = 1
	_world.add_child(_bubble)


func _process(delta: float) -> void:
	_clock += delta
	if _bubble:
		_bubble.visible = _talk == null
		_bubble.offset.y = roundf(sin(_clock * 3.0) * 1.5)
	for i in _fires.size():
		var t := _clock + i * 1.7
		_fires[i].modulate.a = float(_fires[i].get_meta("strength")) * (0.34 + 0.06 * sin(t * 7.0) + 0.05 * sin(t * 17.3))


# --- Panel --------------------------------------------------------------------------

func _build_panel() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var built := GameState.house_stage(entry.id)
	_panel.visible = _talk == null and (stage() != built or not _keeper)
	if stage() != built:
		_text(Loc.t("ui.house.preview", {"n": stage()}))
		_button(_list, Loc.t("ui.house.preview_end"), func():
			_set_stage(built)
			open_talk())
		return
	if _keeper:
		return
	_text(Loc.t("ui.room.closed"))
	var quest := GameState.house_quest(entry.id)
	if quest != "" and built == 0:
		var giver: String = DB.get_entry("quests", quest).giver
		_text(Loc.t("ui.quest.house_unknown") if GameState.quests.status(quest) == "hidden" else Loc.t("ui.quest.house_closed", {"name": Loc.name_of("quests", quest), "house": Loc.name_of("town", giver)}))
	if not GameState.house_cost(entry.id).is_empty():
		_text(TalkWindow.next_stage_text(entry.id))
		_list.add_child(TalkWindow.needs(GameState.house_cost(entry.id)))
		_button(_list, Loc.t("ui.house.open"), _extend).disabled = not GameState.can_pay(GameState.house_cost(entry.id))


func _extend() -> void:
	if GameState.extend_house(entry.id):
		_set_stage(GameState.house_stage(entry.id))


func _set_stage(i: int) -> void:
	if i == GameState.house_stage(entry.id):
		stages.erase(entry.id)
	else:
		stages[entry.id] = i
	_show()
	_look_at(now().views.keys()[0])


## The next visit shows the house as it is built.
func _leave() -> void:
	stages.erase(entry.id)
	left.emit()


func _text(text: String) -> void:
	var l := PaperBox.label(text, 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(l)


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = " %s " % text
	b.custom_minimum_size = Vector2(28, 36)
	PaperBox.style_button(b, PaperBox.CARD, 19)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# --- Talking ------------------------------------------------------------------------

func open_talk() -> void:
	if _talk or not _keeper:
		return
	_talk = TalkWindow.new()
	var kitchen := "cook"
	var actions: Array = entry.actions.filter(func(a): return a != kitchen or GameState.quests.is_done(kitchen))
	if entry.get("costs", []).size() > 0:
		actions = actions.filter(func(a): return a != "talk") + ["extend", "talk"]
	_talk.setup(entry.keeper, actions, entry.id)
	_talk.chosen.connect(_on_chosen)
	add_child(_talk)
	for part: Control in [_panel, _plate, _exit]:
		part.hide()
	_layout()
	_layout.call_deferred()


func close_talk() -> void:
	if _talk:
		_talk.queue_free()
		_talk = null
	_plate.show()
	_exit.show()
	_build_panel()
	_layout()


func _on_chosen(action: String) -> void:
	match action:
		"leave": close_talk()
		"team":
			close_talk()
			open_requested.emit("team")
		"travel":
			close_talk()
			open_requested.emit("hunt")
		"buy", "sell": _open_shop(action == "sell")
		"quest_done": pass
		"extended":
			close_talk()
			_set_stage(GameState.house_stage(entry.id))
			open_talk()
		"preview":
			close_talk()
			_set_stage(GameState.house_stage(entry.id) + 1)
		"cook", "devices", "potions", "companions": _open_window(SupplyWindow.new().for_house(entry.id))
		"forge": _open_window(ForgeWindow.new().for_house(entry.id))
		"gems": _open_window(GemWindow.new())
		"book": _open_window(BookWindow.new())


func _open_shop(selling: bool) -> void:
	var shop := ShopWindow.new()
	shop.setup(entry.keeper, GameState.house_stage(entry.id), selling)
	_open_window(shop)


func _open_window(window: ShopWindow) -> void:
	_talk.hide()
	_shop = window
	_shop.closed.connect(func():
		_shop.queue_free()
		_shop = null
		_talk.show())
	add_child(_shop)


# --- Camera and touch ---------------------------------------------------------------

func _look_at(view: String) -> void:
	var at: Array = now().views[view]
	_focus = Vector2(at[0], at[1])
	_layout()


## The part of the screen that is not covered by the panel.
func _area() -> Rect2:
	if _talk:
		return _talk.free_area()
	if not _panel.visible:
		return Rect2(Vector2.ZERO, size)
	if _is_wide():
		return Rect2(0, 0, _panel.position.x, size.y)
	return Rect2(0, 0, size.x, _panel.position.y)


## A phone lying on its side has the panel next to the room.
func _is_wide() -> bool:
	return size.x > size.y * 1.3


func _layout() -> void:
	if size.x < 1 or size.y < 1:
		return
	_exit.reset_size()
	_exit.position = Vector2(size.x - _exit.size.x - 4, 4)
	var w := minf(size.x - 8, 420) if not _is_wide() else minf(size.x * 0.4, 260)
	_panel.custom_minimum_size.x = w
	_panel.reset_size()
	w = _panel.size.x
	_panel.position = (Vector2(size.x - w - 4, (size.y - _panel.size.y) / 2.0) if _is_wide()
			else Vector2((size.x - w) / 2.0, size.y - _panel.size.y - 4)).round()
	if not _talk:
		# Whole screen pixels per picture pixel, chosen so that the main room about fills the screen.
		var area := _area()
		var px := _pixel_scale()
		var fit := minf(area.size.x / (float(now().room) + 10.0), area.size.y / 230.0)
		_zoom = maxf(roundf(fit * px + 0.2), 1.0) / px
	_apply_camera()


func _pixel_scale() -> float:
	return maxf(1.0, get_tree().root.get_final_transform().get_scale().x)


func _apply_camera() -> void:
	var area := _area()
	var house := Vector2(now().size[0], now().size[1])
	var at := _focus
	if _talk and _keeper:
		# Next to the tail of the bubble.
		var head := area.position + (Vector2(area.size.x * 0.5, area.size.y * 0.4) if _is_wide() else Vector2(area.size.x * 0.5, 30))
		at = _keeper.position + Vector2(0, _keeper.offset.y) + (area.get_center() - head) / _zoom
	else:
		# The house stays in view: no farther than its edge in the middle third of the screen.
		var half := area.size / 2.0 / _zoom
		for k in 2:
			var low := minf(half[k] - 24.0, house[k] / 2.0)
			at[k] = clampf(at[k], low, house[k] - low)
		_focus = at
	var px := _pixel_scale()
	_world.scale = Vector2.ONE * _zoom
	_world.position = ((area.get_center() - at * _zoom) * px).round() / px
	if _talk and _keeper:
		_talk.target = _to_screen(_keeper.position + Vector2(0, _keeper.offset.y + 14))


func _to_screen(p: Vector2) -> Vector2:
	return _world.position + p * _zoom


func _gui_input(event: InputEvent) -> void:
	if _talk:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_moved = 0.0
		elif _moved < TAP_SLOP:
			_tap((event.position - _world.position) / _zoom)
	elif event is InputEventScreenDrag:
		_moved += event.relative.length()
		_focus -= event.relative / _zoom
		_apply_camera()


func _tap(p: Vector2) -> void:
	if _keeper and Rect2(_keeper.position + _keeper.offset - Vector2(0, 18), _keeper.texture.get_size() + Vector2(0, 18)).grow(6).has_point(p):
		open_talk()

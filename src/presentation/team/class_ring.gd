class_name ClassRing
extends Control
## Changing the class: the figures of all classes stand on a turning ring, the one in front is looked
## at. Drag, tap a figure or use the arrows to turn it. Below it stands what the class would change.
## Classes of the next step are black figures with what is known about them (Archive).

signal closed

## Figures around the whole ring; with more classes only the nearest are seen.
const SEATS := 9
const SHOWN := 4

var c: CharacterData
var k := 1.0
var _filter := "all"
var _ids: Array = []
var _stages := {}
var _at := 0.0  # which figure is in front; whole numbers when at rest
var _front := -1
var _figures := {}  # id -> FigureSprite
var _stage := Control.new()
var _body := VBoxContainer.new()
var _page: PaperPage
var _drag := false
var _moved := 0.0
var _tween: Tween
var _flash := 0.0


func setup(page: PaperPage, who: CharacterData) -> void:
	_page = page
	c = who
	k = page.k


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PaperBox.make(10))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var halves: BoxContainer = HBoxContainer.new() if _page.wide() else VBoxContainer.new()
	halves.add_theme_constant_override("separation", _page.z(8))
	panel.add_child(halves)
	var upper := VBoxContainer.new()
	upper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upper.size_flags_stretch_ratio = 1.1
	upper.add_theme_constant_override("separation", _page.z(6))
	halves.add_child(upper)
	var head := _page.row_in(upper, 8)
	_page.label(head, Loc.t("ui.team.class_title", {"name": c.display_name}), 25, PaperBox.ACCENT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.button(head, Loc.t("ui.battle.close"), func(): closed.emit(), 20).custom_minimum_size = Vector2(_page.z(110), _page.z(42))
	var tabs := _page.row_in(upper, 5)
	for f in ["all", "played", "next"]:
		var b := _page.button(tabs, Loc.t("ui.ring." + f), func(): _choose_filter(f), 19)
		b.name = f
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = _page.z(38)
	_stage.custom_minimum_size.y = _page.z(150 if _page.wide() else 430)
	if _page.wide():
		_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	_stage.draw.connect(_draw_stage)
	_stage.gui_input.connect(_on_input)
	_stage.resized.connect(_place)
	upper.add_child(_stage)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	halves.add_child(scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", _page.z(6))
	scroll.add_child(_body)
	for k_ in DB.get_all("classes"):
		_stages[k_.id] = Archive.KNOWN if ClassRules.is_unlocked(c, k_.id) else mini(Archive.EXACT, Archive.class_stage(GameState.roster, k_.id, GameState.house_stage("library") >= 3))
	_choose_filter("all")


## The classes on the ring: played ones first, then the other open ones, then the next step.
func classes(filter: String) -> Array:
	var played := []
	var open := []
	var next := []
	for id in _stages:
		if _stages[id] == Archive.KNOWN:
			(played if c.class_xp.has(id) or id == c.active_class_id else open).append(id)
		elif _stages[id] > Archive.SHADOW:
			next.append(id)
	played.sort_custom(func(a, b): return c.class_level(a) > c.class_level(b))
	match filter:
		"played": return played
		"next": return next
	return played + open + next


func _choose_filter(f: String) -> void:
	_filter = f
	for b in find_children("*", "Button", true, false):
		if String(b.name) in ["all", "played", "next"]:
			PaperBox.style_button(b, PaperBox.GOLD if String(b.name) == f else PaperBox.CARD, _page.z(19))
	_ids = classes(f)
	for id in _figures:
		_figures[id].queue_free()
	_figures.clear()
	_front = -1
	_at = float(maxi(0, _ids.find(c.active_class_id)))
	_place()


## Turns until class number `index` stands in front, the short way round.
func turn_to(index: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v: float):
		_at = v
		_place(), _at, index, clampf(absf(index - _at) * 0.14, 0.2, 0.6))


func _seats() -> int:
	return maxi(5, mini(SEATS, _ids.size()))


## Distance of a figure from the front, around the ring.
func _distance(i: int) -> float:
	var n := float(_ids.size())
	if n < 2.0:
		return 0.0
	return fposmod(i - _at + n / 2.0, n) - n / 2.0


func _place() -> void:
	if _ids.is_empty():
		_fill()
		_stage.queue_redraw()
		return
	var mid := Vector2(_stage.size.x / 2.0, _stage.size.y * 0.5)
	var reach := Vector2(_stage.size.x * 0.4, _stage.size.y * 0.23)
	var tall := _stage.size.y * 0.54
	for i in _ids.size():
		var id: String = _ids[i]
		var d := _distance(i)
		if absf(d) > minf(SHOWN, _seats() / 2.0) + 0.01:
			if _figures.has(id):
				_figures[id].hide()
			continue
		if not _figures.has(id):
			_figures[id] = _figure(id)
		var f: FigureSprite = _figures[id]
		var angle := d * TAU / _seats()
		var depth := (cos(angle) + 1.0) / 2.0  # 1 = in front
		var s := lerpf(0.42, 1.0, depth * depth)
		f.show()
		f.size = Vector2(tall * 1.2, tall) * s
		f.position = mid + Vector2(sin(angle) * reach.x, cos(angle) * reach.y + tall * 0.33) - Vector2(f.size.x / 2.0, f.size.y * (1.0 - f.feet))
		f.z_index = roundi(depth * 20.0)
		f.modulate = Color.WHITE.lerp(Color("#8a7a88"), 1.0 - depth)
		f.queue_redraw()
	var front := posmod(roundi(_at), _ids.size())
	if front != _front:
		_front = front
		_fill()
	_stage.queue_redraw()


func _figure(id: String) -> FigureSprite:
	var f := FigureSprite.new()
	f.setup(GameState.with_class(c, id) if _stages[id] == Archive.KNOWN else _plain(id), _stages[id] < Archive.KNOWN)
	f.zoom = 1.2
	_stage.add_child(f)
	return f


func _plain(id: String) -> CharacterData:
	var x := CharacterData.new()
	x.id = "ring_" + id
	x.body = c.body
	x.hair = c.hair
	x.race_id = c.race_id
	x.active_class_id = id
	return x


func _draw_stage() -> void:
	var r := Rect2(Vector2.ZERO, _stage.size)
	_stage.draw_rect(r, Color("#2a2036"))
	var mid := Vector2(r.size.x / 2.0, r.size.y * 0.5 + r.size.y * 0.54 * 0.33)
	var reach := Vector2(r.size.x * 0.4, r.size.y * 0.23)
	for ring: Array in [[1.28, "#4a3a4e"], [1.2, "#6b5262"], [0.78, "#4a3a4e"], [0.72, "#3a2c42"]]:
		_stage.draw_colored_polygon(_ellipse(mid, reach * ring[0]), Color(ring[1]))
	# Marks on the ring turn along.
	for i in 18:
		var a := TAU * i / 18.0 - _at * TAU / _seats()
		var dir := Vector2(sin(a), cos(a))
		_stage.draw_line(mid + dir * reach * 0.82, mid + dir * reach * 1.16, Color("#80647a"), 2.0)
	var spot := mid + Vector2(0, reach.y)
	_stage.draw_colored_polygon(_ellipse(spot, Vector2(reach.x * 0.34, reach.y * 0.42)), Color(PaperBox.GOLD, 0.45 + 0.5 * _flash))
	if _flash > 0.0:
		_stage.draw_rect(Rect2(spot.x - reach.x * 0.3 * _flash, 0, reach.x * 0.6 * _flash, spot.y), Color(1, 0.95, 0.7, 0.55 * _flash))


static func _ellipse(mid: Vector2, reach: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 40:
		out.append(mid + Vector2.from_angle(TAU * i / 40.0) * reach)
	return out


func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_drag = true
			_moved = 0.0
			if _tween:
				_tween.kill()
		elif _drag:
			_drag = false
			if _moved < 8.0 * k:
				_tap(e.position)
			else:
				turn_to(roundf(_at))
		_stage.accept_event()
	elif e is InputEventMouseMotion and _drag:
		_moved += absf(e.relative.x)
		_at -= e.relative.x / (_stage.size.x * 0.24)
		_place()
		_stage.accept_event()


## The figure under the finger comes to the front; beside all of them the ring turns by one.
func _tap(at: Vector2) -> void:
	var best := ""
	for id in _figures:
		var f: FigureSprite = _figures[id]
		if f.visible and Rect2(f.position + f.size * Vector2(0.28, 0.1), f.size * Vector2(0.44, 0.85)).has_point(at) and (best == "" or f.z_index > _figures[best].z_index):
			best = id
	if best != "":
		turn_to(roundf(_at) + roundf(_distance(_ids.find(best)) + _at - roundf(_at)))
	else:
		turn_to(roundf(_at) + (1.0 if at.x > _stage.size.x / 2.0 else -1.0))


func _fill() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	if _ids.is_empty():
		_page.label(_body, Loc.t("ui.ring.none"), 20, PaperBox.SOFT)
		return
	var id: String = _ids[_front]
	var stage: int = _stages[id]
	var name := _page.row_in(_body, 6)
	for step in [-1, 1]:
		if step > 0:
			var title := _page.label(name, Loc.name_of("classes", id), 28, PaperBox.ACCENT)
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var b := _page.button(name, "‹" if step < 0 else "›", func(): turn_to(roundf(_at) + step), 28)
		b.custom_minimum_size = Vector2(_page.z(64), _page.z(46))
	if stage < Archive.KNOWN:
		_fill_next(id, stage)
		return
	var k_ := DB.get_entry("classes", id)
	if id == c.active_class_id:
		_centered(Loc.t("ui.ring.active", {"level": c.class_level(id)}), TeamView.OK)
	else:
		_centered(Loc.t("ui.ring.level", {"level": c.class_level(id)}), PaperBox.SOFT)
		_page.button(_body, Loc.t("ui.ring.change", {"class": Loc.name_of("classes", id)}), _change.bind(id), 23, true).custom_minimum_size.y = _page.z(52)
	if id != c.active_class_id:
		_page.show_diff(_body, GearDiff.between(c, GameState.with_class(c, id)))
	_page.label(_body, Loc.t("archive.weapons", {"list": ", ".join(k_.get("weapon_types", []).map(func(w): return Loc.name_of("weapon_types", w)))}), 18)
	if k_.has("trait"):
		_page.label(_body, Loc.t("ui.class.trait", {"name": Loc.name_of("class_traits", k_.trait), "desc": Loc.desc_of("class_traits", k_.trait)}), 17, PaperBox.SOFT)


func _fill_next(id: String, stage: int) -> void:
	_centered(Loc.t("ui.ring.locked"), PaperBox.SOFT)
	if stage == Archive.HINT:
		_page.label(_body, Archive.class_hint(GameState.roster, id), 19)
		return
	for q in ClassRules.requirements(c, id):
		_page.label(_body, ("✓ " if q.ok else "· ") + q.text, 19, TeamView.OK if q.ok else PaperBox.TEXT)


func _centered(text: String, color: Color) -> void:
	_page.label(_body, text, 19, color).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _change(id: String) -> void:
	GameState.switch_class(c, id)
	var f: FigureSprite = _figures[id]
	f.setup(c)
	f.act("attack")
	create_tween().tween_method(func(v: float):
		_flash = v
		_stage.queue_redraw(), 1.0, 0.0, 0.7)
	_fill()

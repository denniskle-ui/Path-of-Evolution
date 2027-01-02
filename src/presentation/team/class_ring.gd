class_name ClassRing
extends Control
## Changing the class: one turning ring for each step of the classes, base classes on the innermost, what
## grows out of them on the rings around it. One ring is looked at, the camera is close to it; the figure
## in front counts, and below stands what the class would change. Drag, tap a figure or use the arrows to
## turn it; drag up or down, tap a figure of another ring or use the buttons to change the ring.
## Classes of the next step are black figures with what is known about them (Archive).

signal closed

## Figures around the whole ring; with more classes only the nearest are seen.
const SEATS := 9
const SHOWN := 4

var c: CharacterData
var k := 1.0
var _rings: Array = []  # [{ "ids", "at" (which figure is in front; whole numbers when at rest) }]
var _ring := 0
var _eye := 0.0  # ring the camera is at; between two while it moves
var _ids: Array:  # of the ring looked at
	get: return _rings[_ring].ids
var _at: float:
	get: return _rings[_ring].at
	set(v): _rings[_ring].at = v
var _stages := {}
var _front := -1
var _figures := {}  # id -> FigureSprite
var _stage := Control.new()
var _body: VBoxContainer
var _page: PaperPage
var _drag := false
var _moved := Vector2.ZERO
var _tabs := {}  # ring -> its button
var _camera: Tween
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
	panel.add_theme_stylebox_override("panel", StyleArt.table(16))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var lower := VBoxContainer.new()  # filled as soon as the ring has its place
	lower.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body = _page.sheet_in(lower)
	var halves: BoxContainer = HBoxContainer.new() if _page.wide() else VBoxContainer.new()
	halves.add_theme_constant_override("separation", _page.z(8))
	panel.add_child(halves)
	var upper := VBoxContainer.new()
	upper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upper.size_flags_stretch_ratio = 1.1
	upper.add_theme_constant_override("separation", _page.z(6))
	halves.add_child(upper)
	var head := _page.row_in(upper, 8)
	_page.title(head, Loc.t("ui.team.class_title", {"name": c.display_name}), 26).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.button(head, Loc.t("ui.battle.close"), func(): closed.emit(), 20).custom_minimum_size = Vector2(_page.z(110), _page.z(42))
	var tabs := _page.row_in(upper, 5)
	for k_ in DB.get_all("classes"):
		_stages[k_.id] = Archive.KNOWN if ClassRules.is_unlocked(c, k_.id) else mini(Archive.EXACT, Archive.class_stage(GameState.roster, k_.id, GameState.house_stage("library") >= 3))
	for ids in rings():
		_rings.append({"ids": ids, "at": 0.0})
		if ids.has(c.active_class_id):
			_ring = _rings.size() - 1
			_at = float(ids.find(c.active_class_id))
	_eye = _ring
	for i in _rings.size():
		var b := _page.button(tabs, Loc.t("ui.ring.base") if i == 0 else Loc.t("ui.ring.step", {"n": i + 1}), look_at_ring.bind(i), 19)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = _page.z(38)
		_tabs[i] = b
	if _stages.keys().any(func(id): return _stages[id] == Archive.SHADOW and Archive.step(id) == _rings.size() + 1):
		tabs.add_child(UnknownTile.make(_page.z(38)))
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
	scroll.add_child(lower)
	_show_tabs()
	_place()


## The classes of every ring: played ones first, then the other open ones, then the next step.
func rings() -> Array:
	var out := []
	for id in _stages:
		if _stages[id] == Archive.SHADOW:
			continue
		var n := Archive.step(id)
		while out.size() < n:
			out.append([])
		out[n - 1].append(id)
	var rank := func(id: String) -> int:
		if _stages[id] < Archive.KNOWN:
			return 2
		return 0 if c.class_xp.has(id) or id == c.active_class_id else 1
	for ids: Array in out:
		var order := {}
		for id in ids:
			order[id] = [rank.call(id), -c.class_level(id), order.size()]
		ids.sort_custom(func(a, b): return order[a] < order[b])
	return out


func _show_tabs() -> void:
	for i in _tabs:
		PaperBox.style_button(_tabs[i], PaperBox.GOLD if i == _ring else PaperBox.BUTTON, _page.z(19))


## The camera moves to another ring.
func look_at_ring(i: int) -> void:
	i = clampi(i, 0, _rings.size() - 1)
	if i == _ring:
		return
	if _tween:
		_tween.kill()
		_at = roundf(_at)
	_ring = i
	_front = -1
	_show_tabs()
	if _camera:
		_camera.kill()
	_camera = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_camera.tween_method(func(v: float):
		_eye = v
		_place(), _eye, float(i), 0.5)


## Turns until class number `index` stands in front, the short way round.
func turn_to(index: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v: float):
		_at = v
		_place(), _at, index, clampf(absf(index - _at) * 0.14, 0.2, 0.6))


func _seats(ring: int) -> int:
	return maxi(5, mini(SEATS, _rings[ring].ids.size()))


## Distance of a figure from the front, around its ring.
func _distance(i: int, ring := _ring) -> float:
	var n := float(_rings[ring].ids.size())
	if n < 2.0:
		return 0.0
	return fposmod(i - _rings[ring].at + n / 2.0, n) - n / 2.0


## How large a ring looks from where the camera is: 1 = the one looked at.
func _wide(ring: int) -> float:
	var q := ring - _eye
	return 1.0 + 0.66 * q if q >= 0.0 else 1.0 / (1.0 - 0.85 * q)


func _middle() -> Vector2:
	return Vector2(_stage.size.x / 2.0, _stage.size.y * 0.68)


func _reach() -> Vector2:
	return Vector2(_stage.size.x * 0.4, _stage.size.y * 0.23)


func _place() -> void:
	var tall := _stage.size.y * 0.5
	for ring in _rings.size():
		var q := ring - _eye
		for i in _rings[ring].ids.size():
			var id: String = _rings[ring].ids[i]
			var d := _distance(i, ring)
			var angle := d * TAU / _seats(ring)
			var depth := (cos(angle) + 1.0) / 2.0  # 1 = in front
			# Of the rings outside only the far side is in the picture, the near one is behind the camera.
			var there := clampf(1.0 - q * smoothstep(0.3, 0.55, depth), 0.0, 1.0) if q > 0.0 else 1.0
			if absf(q) > 1.5 or there <= 0.01 or absf(d) > minf(SHOWN, _seats(ring) / 2.0) + 0.01:
				if _figures.has(id):
					_figures[id].hide()
				continue
			if not _figures.has(id):
				_figures[id] = _figure(id)
			var f: FigureSprite = _figures[id]
			var s := lerpf(0.42, 1.0, depth * depth) * (lerpf(1.0, 0.5, minf(absf(q), 1.0)) if q < 0.0 else 1.0)
			f.show()
			f.size = Vector2(tall * 1.2, tall) * s
			f.position = _middle() + Vector2(sin(angle), cos(angle)) * _reach() * _wide(ring) - Vector2(f.size.x / 2.0, f.size.y * (1.0 - f.feet))
			f.z_index = clampi(roundi(f.position.y + f.size.y * (1.0 - f.feet)), 0, 4000)
			f.modulate = Color(Color.WHITE.lerp(Color("#8a7a88"), clampf(1.0 - depth + 0.3 * absf(q), 0.0, 1.0)), there)
	var front := posmod(roundi(_at), _ids.size())
	if front != _front:
		_front = front
		_fill()
	_stage.queue_redraw()


func _figure(id: String) -> FigureSprite:
	var f := FigureSprite.new()
	f.setup(GameState.with_class(c, id) if _stages[id] == Archive.KNOWN else _plain(id), _stages[id] < Archive.KNOWN)
	f.zoom = 1.2
	f.rim = Color("#a98fb8") if f.shadow else PaperBox.LIGHT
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
	var mid := _middle()
	var reach := _reach()
	for ring in range(_rings.size() - 1, -1, -1):
		var w := _wide(ring)
		var near := clampf(1.0 - absf(ring - _eye), 0.0, 1.0)  # 1 = the ring looked at
		for band: Array in [[1.26, "#4a3a4e", "#5a465c"], [1.19, "#4b3b50", "#7d6072"], [0.8, "#3a2c42", "#4a3a4e"], [0.74, "#2a2036", "#33273c"]]:
			_stage.draw_colored_polygon(_ellipse(mid, reach * w * band[0]), Color(band[1]).lerp(Color(band[2]), near))
		# Marks on the ring turn along.
		for i in 18:
			var a: float = TAU * i / 18.0 - _rings[ring].at * TAU / _seats(ring)
			var dir := Vector2(sin(a), cos(a))
			_stage.draw_line(mid + dir * reach * w * 0.84, mid + dir * reach * w * 1.15, Color("#80647a", 0.4 + 0.6 * near), 2.0)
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
			_moved = Vector2.ZERO
			if _tween:
				_tween.kill()
		elif _drag:
			_drag = false
			if _moved.length() < 8.0 * k:
				_tap(e.position)
			elif absf(_moved.y) > absf(_moved.x) * 1.3:
				turn_to(roundf(_at))
				if absf(_moved.y) > 40.0 * k:
					look_at_ring(_ring + (1 if _moved.y > 0.0 else -1))  # pulling the outer ring near
			else:
				turn_to(roundf(_at))
		_stage.accept_event()
	elif e is InputEventMouseMotion and _drag:
		_moved += e.relative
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
	var ring := _rings.find_custom(func(g): return g.ids.has(best))
	if best != "" and ring != _ring:
		_rings[ring].at = roundf(_rings[ring].at + _distance(_rings[ring].ids.find(best), ring))
		look_at_ring(ring)
	elif best != "":
		turn_to(roundf(_at) + roundf(_distance(_ids.find(best)) + _at - roundf(_at)))
	else:
		turn_to(roundf(_at) + (1.0 if at.x > _stage.size.x / 2.0 else -1.0))


func _fill() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var id: String = _ids[_front]
	var stage: int = _stages[id]
	var name := _page.row_in(_body, 6)
	for step in [-1, 1]:
		if step > 0:
			var title := _page.label(name, Archive.title(GameState.roster, id), 28, PaperBox.ACCENT)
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

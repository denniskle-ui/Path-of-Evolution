class_name ClassRing
extends Control
## Changing the class: the base classes stand on a turning wheel, below grows the tree of the one in front.
## Every row of the tree holds what grows out of the class chosen in the row above. Turning and tapping
## only looks; the large button below changes the class or tells what is still missing.
## Classes of the next step are black figures with what is known about them (Archive).

signal closed

## Figures around the whole wheel; with more classes only the nearest are seen.
const SEATS := 9
const SHOWN := 4
const OPEN := Color("#8fb573")
const LINE := Color("#e0aa3c")

var c: CharacterData
var k := 1.0
var _ids: Array = []  # base classes on the wheel
var _at := 0.0  # which figure is in front; a whole number when at rest
var _front := -1
var _path: Array = []  # the chosen class of every step: the one in front, a follow-up class of it, ...
var _stages := {}
var _figures := {}  # id -> FigureSprite on the wheel
var _stage := Control.new()
var _name: Label
var _tree_scroll := ScrollContainer.new()
var _tree: VBoxContainer
var _rows: Array = []  # [{ "scroll", "nodes": {id: Control} }]
var _body: VBoxContainer
var _below := VBoxContainer.new()  # the large button
var _page: PaperPage
var _drag := false
var _moved := Vector2.ZERO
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
	var halves: BoxContainer = HBoxContainer.new() if _page.wide() else VBoxContainer.new()
	halves.add_theme_constant_override("separation", _page.z(6))
	panel.add_child(halves)
	var upper := _half(halves)
	var lower := _half(halves) if _page.wide() else upper
	var head := _page.row_in(upper, 8)
	_page.title(head, Loc.t("ui.team.class_title", {"name": c.display_name}), 24).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.button(head, Loc.t("ui.battle.close"), func(): closed.emit(), 20).custom_minimum_size = Vector2(_page.z(110), _page.z(42))
	for entry in DB.get_all("classes"):
		_stages[entry.id] = Archive.KNOWN if ClassRules.is_unlocked(c, entry.id) else mini(Archive.EXACT, Archive.class_stage(GameState.roster, entry.id, GameState.house_stage("library") >= 3))
	_ids = _stages.keys().filter(func(id): return Archive.step(id) == 1 and _stages[id] != Archive.SHADOW)
	_ids = _sorted(_ids)
	_path = _way_to(c.active_class_id)
	_at = float(maxi(0, _ids.find(_path[0])))
	_front = roundi(_at)

	_stage.custom_minimum_size.y = _page.z(150 if _page.wide() else 300)
	if _page.wide():
		_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	_stage.draw.connect(_draw_stage)
	_stage.gui_input.connect(_on_input)
	upper.add_child(_stage)
	_name = _page.title(_stage, "", 27, PaperBox.LIGHT)
	_name.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_name.offset_top = _page.z(8)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for step: int in [-1, 1]:
		var b := _page.button(_stage, "‹" if step < 0 else "›", func(): turn_to(roundf(_at) + step), 30)
		b.set_anchors_preset(Control.PRESET_TOP_LEFT if step < 0 else Control.PRESET_TOP_RIGHT)
		b.offset_left = _page.z(8) if step < 0 else -_page.z(66)
		b.offset_right = b.offset_left + _page.z(58)
		b.offset_top = _page.z(8)
		b.offset_bottom = _page.z(58)
		b.z_index = 4001  # in front of the figures

	_tree_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lower.add_child(_tree_scroll)
	_tree = VBoxContainer.new()
	_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree.add_theme_constant_override("separation", 0)
	_tree.draw.connect(_draw_lines)
	_tree_scroll.add_child(_tree)
	var sheet := _page.sheet_in(lower, 4, [0.5])
	var scroll := ScrollContainer.new()  # always the same height, or the tree above would jump
	scroll.custom_minimum_size.y = _page.z(158)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", _page.z(3))
	scroll.add_child(_body)
	lower.add_child(_below)
	_stage.resized.connect(_place)
	_place()
	_fill_tree(0)
	_fill()


func _half(parent: Control) -> VBoxContainer:
	var half := VBoxContainer.new()
	half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	half.size_flags_vertical = Control.SIZE_EXPAND_FILL
	half.add_theme_constant_override("separation", _page.z(6))
	parent.add_child(half)
	return half


## Played classes first, then the other open ones, then the next step.
func _sorted(ids: Array) -> Array:
	var order := {}
	for id in ids:
		var rank := 2 if _stages[id] < Archive.KNOWN else 0 if c.class_xp.has(id) or id == c.active_class_id else 1
		order[id] = [rank, -c.class_level(id), order.size()]
	var out := ids.duplicate()
	out.sort_custom(func(a, b): return order[a] < order[b])
	return out


## From a base class to this one, over classes the character has played where that is possible.
func _way_to(id: String) -> Array:
	var parents: Array = DB.get_entry("classes", id).get("parents", []).filter(func(p): return _stages[p] != Archive.SHADOW)
	if parents.is_empty():
		return [id] if _ids.has(id) else [_ids[0]]
	return _way_to(_sorted(parents)[0]) + [id]


## What the tree shows as growing out of a class.
func followers(id: String) -> Array:
	return _sorted(ClassRules.followers(id).filter(func(f): return _stages[f] != Archive.SHADOW)) if _stages[id] == Archive.KNOWN else []


## Looks at a class of the tree, `row` = 0 for the first one below the wheel.
func choose(row: int, id: String) -> void:
	_path = _path.slice(0, row + 1) + [id]
	_fill_tree(row + 1)
	_fill()


## Turns until class number `index` stands in front, the short way round.
func turn_to(index: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v: float):
		_at = v
		_place(), _at, index, clampf(absf(index - _at) * 0.14, 0.2, 0.6))
	_tween.tween_callback(_settle)


## The wheel stands still: the tree of the class in front grows.
func _settle() -> void:
	_tree.modulate.a = 1.0
	if _path[0] != _ids[_front]:
		_path = [_ids[_front]]
		_fill_tree(0)
		_fill()


func _seats() -> int:
	return maxi(5, mini(SEATS, _ids.size()))


## Distance of a figure from the front, around the wheel.
func _distance(i: int) -> float:
	var n := float(_ids.size())
	if n < 2.0:
		return 0.0
	return fposmod(i - _at + n / 2.0, n) - n / 2.0


func _middle() -> Vector2:
	return Vector2(_stage.size.x / 2.0, _stage.size.y * 0.66)


func _reach() -> Vector2:
	return Vector2(_stage.size.x * 0.4, _stage.size.y * 0.2)


func _place() -> void:
	var tall := _stage.size.y * 0.62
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
		f.show()
		f.size = Vector2(tall * 1.2, tall) * lerpf(0.42, 1.0, depth * depth)
		f.position = _middle() + Vector2(sin(angle), cos(angle)) * _reach() - Vector2(f.size.x / 2.0, f.size.y * (1.0 - f.feet))
		f.z_index = clampi(roundi(f.position.y + f.size.y * (1.0 - f.feet)), 0, 4000)
		f.modulate = Color.WHITE.lerp(Color("#8a7a88"), 1.0 - depth)
	_front = posmod(roundi(_at), _ids.size())
	_name.text = Archive.title(GameState.roster, _ids[_front])
	if _path[0] != _ids[_front]:
		_tree.modulate.a = 0.35
	_stage.queue_redraw()


func _figure(id: String) -> FigureSprite:
	var f := _sprite(id)
	f.zoom = 1.2
	_stage.add_child(f)
	return f


func _sprite(id: String) -> FigureSprite:
	var f := FigureSprite.new()
	f.setup(GameState.with_class(c, id) if _stages[id] == Archive.KNOWN else _plain(id), _stages[id] < Archive.KNOWN)
	f.rim = Color("#a98fb8") if f.shadow else PaperBox.LIGHT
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
	_stage.draw_rect(Rect2(Vector2.ZERO, _stage.size), Color("#2a2036"))
	var mid := _middle()
	var reach := _reach()
	_stage.draw_colored_polygon(_ellipse(mid + Vector2(0, reach.y * 0.16), reach * 1.26), Color("#21150f"))
	for band: Array in [[1.26, "#8a5a2c"], [1.19, "#5a3722"], [0.81, "#8a5a2c"], [0.77, "#4a2c1c"]]:
		_stage.draw_colored_polygon(_ellipse(mid, reach * band[0]), Color(band[1]))
	# Marks on the wheel turn along.
	for i in 18:
		var a: float = TAU * i / 18.0 - _at * TAU / _seats()
		var dir := Vector2(sin(a), cos(a))
		_stage.draw_line(mid + dir * reach * 0.84, mid + dir * reach * 1.15, Color("#a9743c", 0.7), 2.0)
	var spot := mid + Vector2(0, reach.y)
	_stage.draw_colored_polygon(_ellipse(spot, Vector2(reach.x * 0.34, reach.y * 0.46)), Color("#ffd75e") if _path.size() == 1 else Color("#c98f2e"))
	_stage.draw_colored_polygon(_ellipse(spot, Vector2(reach.x * 0.3, reach.y * 0.37)), Color("#e9a52f") if _path.size() == 1 else Color("#8f6226"))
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
			else:
				turn_to(roundf(_at))
		_stage.accept_event()
	elif e is InputEventMouseMotion and _drag:
		_moved += e.relative
		_at -= e.relative.x / (_stage.size.x * 0.24)
		_place()
		_stage.accept_event()


## The figure under the finger comes to the front; beside all of them the wheel turns by one.
func _tap(at: Vector2) -> void:
	var best := ""
	for id in _figures:
		var f: FigureSprite = _figures[id]
		if f.visible and Rect2(f.position + f.size * Vector2(0.28, 0.1), f.size * Vector2(0.44, 0.85)).has_point(at) and (best == "" or f.z_index > _figures[best].z_index):
			best = id
	if best == "":
		turn_to(roundf(_at) + (1.0 if at.x > _stage.size.x / 2.0 else -1.0))
	elif best == _ids[_front]:
		turn_to(roundf(_at))
		if _path.size() > 1:
			_path = [best]
			_fill_tree(0)
			_fill()
	else:
		turn_to(roundf(roundf(_at) + _distance(_ids.find(best)) + _at - roundf(_at)))


# --- The tree --------------------------------------------------------------------

## Builds the rows from number `from` on; those above only show the new choice.
func _fill_tree(from: int) -> void:
	while _rows.size() > from:
		var old: Dictionary = _rows.pop_back()
		_tree.remove_child(old.box)
		old.box.queue_free()
	for row in range(from, _path.size()):
		var ids := followers(_path[row])
		var more: bool = _stages[_path[row]] == Archive.KNOWN and ids.size() < ClassRules.followers(_path[row]).size()
		if ids.is_empty() and not more:
			break
		_rows.append(_row(row, ids, more))
	for row in _rows:
		for id in row.nodes:
			row.nodes[id].queue_redraw()
	_stage.queue_redraw()
	_tree.queue_redraw()
	_bring_near.call_deferred()


func _row(row: int, ids: Array, more: bool) -> Dictionary:
	var box := MarginContainer.new()
	box.add_theme_constant_override("margin_top", _page.z(20))  # room for the lines
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	_tree.add_child(box)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.get_h_scroll_bar().value_changed.connect(func(_v): _tree.queue_redraw())
	box.add_child(scroll)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_theme_constant_override("separation", _page.z(4))
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.sort_children.connect(func(): _tree.queue_redraw())
	scroll.add_child(line)
	var nodes := {}
	for id in ids:
		nodes[id] = _node(line, row, id)
	if more:
		var rest := _page.row_in(line, 0)
		rest.custom_minimum_size = Vector2(_page.z(70), _page.z(112))
		rest.alignment = BoxContainer.ALIGNMENT_CENTER
		rest.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		rest.add_child(UnknownTile.make(_page.z(42)))
		nodes[""] = rest
	return {"box": box, "scroll": scroll, "nodes": nodes}


## A class in the tree: its figure in a round field, name and how far it is.
func _node(parent: Control, row: int, id: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(_page.z(146), _page.z(158))
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	for s in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.pressed.connect(choose.bind(row, id))
	parent.add_child(b)
	var side := _page.z(112)
	var at := Vector2((b.custom_minimum_size.x - side) / 2.0, 0)
	b.draw.connect(func():
		var mid := at + Vector2(side, side) / 2.0
		var chosen: bool = _path.size() > row + 1 and _path[row + 1] == id
		if chosen:
			b.draw_circle(mid, side * 0.5, Color("#ffd75e"))
		elif _stages[id] == Archive.KNOWN:
			b.draw_circle(mid, side * 0.47, OPEN)
		StyleArt.stamp(b, "round_plain", Rect2(at, Vector2(side, side)).grow(-_page.z(5)), Color.WHITE if _stages[id] == Archive.KNOWN else Color("#a89878")))
	var f := _sprite(id)
	f.fit = true
	f.zoom = 1.0
	f.size = Vector2(side, side) * 0.82
	f.position = at + Vector2(side, side) * 0.09
	b.add_child(f)
	for text: Array in [[Archive.title(GameState.roster, id), 18.0, PaperBox.TEXT, 110], [_state(row, id), 16.0, PaperBox.TEXT, 132]]:
		var l := PaperBox.label(text[0], _page.z(text[1]), text[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.position = Vector2(0, _page.z(text[3]))
		l.size = Vector2(b.custom_minimum_size.x, _page.z(22))
		b.add_child(l)
	return b


## How far a class is, in two or three words.
func _state(row: int, id: String) -> String:
	if _stages[id] == Archive.KNOWN:
		return Loc.t("ui.ring.level", {"level": c.class_level(id)}) if c.class_xp.has(id) or id == c.active_class_id else Loc.t("ui.ring.free")
	if _stages[id] == Archive.HINT:
		var others: Array = DB.get_entry("classes", id).get("parents", []).filter(func(p): return p != _path[row] and Archive.class_stage(GameState.roster, p) == Archive.KNOWN)
		return "" if others.is_empty() else "+ " + Loc.name_of("classes", others[0])
	var gap := _level_gap(id, _path[row])
	if gap.is_empty():
		return Loc.t("ui.ring.left", {"n": ClassRules.requirements(c, id).filter(func(q): return not q.ok).size()})
	if gap.id == _path[row]:
		return Loc.t("ui.ring.of", {"have": gap.have, "need": gap.need})
	return "+ %s %d" % [Loc.name_of("classes", gap.id), gap.need]


## The class level that is still missing for a class, `first` is looked at first; empty if none is.
func _level_gap(id: String, first := "") -> Dictionary:
	var r: Dictionary = DB.get_entry("classes", id).get("requires", {})
	var needs: Dictionary = r.get("classes", {})
	var gaps := []
	for p in needs:
		if c.class_level(p) < int(needs[p]):
			gaps.append({"id": p, "have": c.class_level(p), "need": int(needs[p])})
	if gaps.is_empty() or (r.get("any", false) and gaps.size() < needs.size()):
		return {}
	var at := gaps.find_custom(func(g): return g.id == first)
	return gaps[maxi(0, at)]


## Lines from the chosen class of a row to everything in the row below it.
func _draw_lines() -> void:
	var lines := []
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var top: float = row.box.position.y
		var y := top + _page.z(10)
		var from := _tree.size.x / 2.0
		if i > 0:
			from = clampf(_x_of(_rows[i - 1].nodes[_path[i]]), 0, _tree.size.x)
		var all := [from]
		for node: Control in row.nodes.values():
			var x := _x_of(node)
			all.append(clampf(x, 0, _tree.size.x))
			if x > 0 and x < _tree.size.x:
				lines.append(Rect2(x, y, 0, top + _page.z(25 if node is Button else 55) - y))
		lines.append(Rect2(all.min(), y, all.max() - all.min(), 0))
		lines.append(Rect2(from, top, 0, y - top))
	for line: Rect2 in lines:
		_tree.draw_rect(line.grow(_page.z(4)), Color("#3b2616"))
	for line: Rect2 in lines:
		_tree.draw_rect(line.grow(_page.z(2)), LINE)


func _x_of(node: Control) -> float:
	return node.global_position.x + node.size.x / 2.0 - _tree.global_position.x


## The chosen classes and the last row come into view.
func _bring_near() -> void:
	await get_tree().process_frame
	for i in _rows.size():
		if _path.size() > i + 1 and _rows[i].nodes.has(_path[i + 1]):
			_rows[i].scroll.ensure_control_visible(_rows[i].nodes[_path[i + 1]])
	if _path.size() > 1 and not _rows.is_empty():
		_tree_scroll.ensure_control_visible(_rows.back().box)
	_tree.queue_redraw()


# --- The class looked at ---------------------------------------------------------

func _fill() -> void:
	for box in [_body, _below]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_body.get_parent().scroll_vertical = 0
	var id: String = _path.back()
	var open: bool = _stages[id] == Archive.KNOWN
	var active := id == c.active_class_id
	var entry := DB.get_entry("classes", id)
	var name := _page.row_in(_body, 8)
	_page.title(name, Archive.title(GameState.roster, id), 27).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side := _page.label(name, Loc.t("ui.ring.level", {"level": c.class_level(id)}) if open else Loc.t("ui.ring.locked"), 18, PaperBox.SOFT)
	side.autowrap_mode = TextServer.AUTOWRAP_OFF
	if open:
		if not active:
			_page.show_diff(_body, GearDiff.between(c, GameState.with_class(c, id)))
		_page.label(_body, Loc.t("archive.weapons", {"list": ", ".join(entry.get("weapon_types", []).map(func(w): return Loc.name_of("weapon_types", w)))}), 17)
		if entry.has("trait"):
			_page.label(_body, Loc.t("ui.class.trait", {"name": Loc.name_of("class_traits", entry.trait), "desc": Loc.desc_of("class_traits", entry.trait)}), 17, PaperBox.SOFT)
	elif _stages[id] == Archive.HINT:
		_page.label(_body, Archive.class_hint(GameState.roster, id), 19)
	else:
		for q in ClassRules.requirements(c, id):
			_page.label(_body, ("✓ " if q.ok else "· ") + q.text, 18, TeamView.OK if q.ok else PaperBox.TEXT)
	var text := Loc.t("ui.ring.change", {"class": Loc.name_of("classes", id)})
	if active:
		text = Loc.t("ui.ring.active", {"level": c.class_level(id)})
	elif not open:
		var gap: Dictionary = _level_gap(id, _path[maxi(0, _path.size() - 2)]) if _stages[id] == Archive.EXACT else {}
		var asks := ClassRules.requirements(c, id)
		if _stages[id] == Archive.HINT:
			text = Loc.t("ui.ring.locked")
		elif gap.is_empty():
			text = Loc.t("ui.ring.conditions", {"n": asks.filter(func(q): return not q.ok).size(), "all": asks.size()})
		else:
			text = Loc.t("ui.ring.missing" if gap.need - gap.have > 1 else "ui.ring.missing_one", {"n": gap.need - gap.have, "class": Loc.name_of("classes", gap.id)})
	var b := _page.button(_below, text, _change.bind(id), 24, true)
	b.custom_minimum_size.y = _page.z(60)
	if active or not open:
		PaperBox.style_button(b, PaperBox.LEATHER, _page.z(22), PaperBox.LIGHT)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.focus_mode = Control.FOCUS_NONE


func _change(id: String) -> void:
	GameState.switch_class(c, id)
	_fill_tree(0)
	_fill()
	if _path.size() == 1:
		_figures[id].setup(c)
		_figures[id].act("attack")
	create_tween().tween_method(func(v: float):
		_flash = v
		_stage.queue_redraw(), 1.0, 0.0, 0.7)

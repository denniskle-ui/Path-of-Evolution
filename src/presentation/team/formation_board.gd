class_name FormationBoard
extends Control
## The formation of a team seen from above, the enemies come from the right. Drag a figure to a place, or
## tap the figure and then the place; whoever stands there changes over.

const HEIGHT := 240.0

var _k: Callable
var _team := 0
var _who: Array = []
var _places: Array = []  # of the members, see GameState.places_of
var _figures: Array = []
var _count := 0
var _picked := -1  # number of the member that is to move
var _drag := false
var _moved := 0.0
var _finger := Vector2.ZERO


func setup(team: int, who: Array, scaled: Callable) -> void:
	_team = team
	_who = who
	_k = scaled
	_places = GameState.places_of(team)
	_count = maxi(DB.get_entry("formations", GameState.teams[team].formation).get("slots", []).size(), who.size())
	custom_minimum_size.y = _z(HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	for c in who:
		var f := FigureSprite.new()
		f.setup(c)
		f.rim = PaperBox.LIGHT
		f.fit = true
		f.feet = 0.04
		f.size = Vector2(_z(104), _z(92))
		add_child(f)
		_figures.append(f)
	resized.connect(_place)


func _z(v: float) -> int:
	return _k.call(v)


func _spot(place: int) -> Dictionary:
	return Formation.spot(GameState.teams[_team].formation, place)


## Middle of a place on the board.
func at_place(place: int) -> Vector2:
	var all := range(_count).map(_spot)
	var ranks: Array = all.map(func(s): return s.rank)
	var files: Array = all.map(func(s): return s.file)
	var field := Rect2(_z(10), _z(106), size.x - _z(92), size.y - _z(106) - _z(28))
	var step := Vector2(minf(_z(112), field.size.x / (ranks.max() - ranks.min() + 1)), minf(_z(56), field.size.y / maxf(1.0, files.max() - files.min())))
	var s := _spot(place)
	# Seen a little from the side, so that three next to each other do not hide each other.
	var lean := Vector2(-_z(20) * s.file, 0)
	return field.get_center() + lean + Vector2((ranks.max() + ranks.min()) / 2.0 - s.rank, s.file - (files.max() + files.min()) / 2.0) * step


func _place() -> void:
	for i in _figures.size():
		var f: FigureSprite = _figures[i]
		var foot := _finger + Vector2(0, _z(26)) if _drag and i == _picked else at_place(_places[i])
		f.position = foot - Vector2(f.size.x / 2.0, f.size.y * (1.0 - f.feet))
		f.z_index = 50 if _drag and i == _picked else 0
	# Who stands nearer to the viewer covers the others.
	var order := range(_figures.size())
	order.sort_custom(func(a, b): return _figures[a].position.y < _figures[b].position.y)
	for i in order.size():
		move_child(_figures[order[i]], i)
	queue_redraw()


func _draw() -> void:
	draw_style_box(StyleArt.make("map"), Rect2(Vector2.ZERO, size))
	var color := TeamStage.color_of(_team)
	var half := Vector2(_z(40), _z(17))
	var slots: int = DB.get_entry("formations", GameState.teams[_team].formation).get("slots", []).size()
	var near := _nearest(_finger) if _drag else -1
	for p in _count:
		var mid := at_place(p)
		var open: bool = _picked >= 0 and _places[_picked] != p
		draw_colored_polygon(TeamStage._round(mid, half + Vector2.ONE * _z(3)), Color("#ffd75e") if open else PaperBox.EDGE)
		draw_colored_polygon(TeamStage._round(mid, half), PaperBox.LIGHT if p == near else color.lightened(0.1) if _places.has(p) else PaperBox.RIM if p < slots else PaperBox.SOFT)
		draw_colored_polygon(TeamStage._round(mid, half * 0.72), Color("#e9d3a0") if _places.has(p) else PaperBox.DESK)
		_draw_bonus(p, mid + Vector2(0, half.y + _z(13)))
	# The side of the enemies.
	var w := float(_z(66))
	draw_style_box(StyleArt.make("leather_red"), Rect2(size.x - w, 0, w, size.y))
	var tip := Vector2(size.x - w * 0.24, size.y * 0.42)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-w * 0.3, -w * 0.28), tip + Vector2(-w * 0.3, -w * 0.11), tip + Vector2(-w * 0.54, -w * 0.11), tip + Vector2(-w * 0.54, w * 0.11), tip + Vector2(-w * 0.3, w * 0.11), tip + Vector2(-w * 0.3, w * 0.28)]), PaperBox.LIGHT)
	draw_string(PaperBox.font(), Vector2(size.x - w + _z(3), size.y * 0.42 + w * 0.62), Loc.t("ui.team.front"), HORIZONTAL_ALIGNMENT_CENTER, w - _z(3), _z(18), PaperBox.LIGHT)
	var hint := Loc.t("ui.team.place_then", {"name": _who[_picked].display_name}) if _picked >= 0 else Loc.t("ui.team.place_away" if not GameState.team_trip(_team).is_empty() else "ui.team.place_hint")
	draw_string(PaperBox.font(), Vector2(_z(16), _z(28)), hint, HORIZONTAL_ALIGNMENT_LEFT, size.x - w - _z(20), _z(17), PaperBox.TEXT)


## What only this place gives.
func _draw_bonus(place: int, at: Vector2) -> void:
	var own: Array = DB.get_entry("formations", GameState.teams[_team].formation).get("bonus", {}).get("slots", [])
	if place >= own.size():
		return
	var text := ", ".join(own[place].filter(func(e): return e.has("stat")).map(func(e):
		var stat := Loc.t("ui.team." + e.stat if ["hp", "def", "res", "crit"].has(e.stat) else "stat." + e.stat)
		return "%s %+d %%" % [stat, int(e.pct)] if e.has("pct") else "%s %+d" % [stat, int(e.get("add", 0))]))
	if text != "":
		draw_string(PaperBox.font(), at - Vector2(_z(60), 0), text, HORIZONTAL_ALIGNMENT_CENTER, _z(120), _z(14), PaperBox.TEXT)


## The member whose figure or place is under the finger, -1 = nobody.
func _member_at(at: Vector2) -> int:
	for n in range(get_child_count() - 1, -1, -1):
		var f: FigureSprite = get_child(n)
		if Rect2(f.position + f.size * Vector2(0.2, 0.0), f.size * Vector2(0.6, 1.0)).grow(_z(4)).has_point(at):
			return _figures.find(f)
	return _places.find(_nearest(at))


## The place at a point, -1 = none near enough.
func _nearest(at: Vector2) -> int:
	var best := -1
	var best_d := INF
	for p in _count:
		var d := ((at - at_place(p)) * Vector2(1.0, 1.6)).length()
		if d < best_d and d < _z(70):
			best = p
			best_d = d
	return best


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		if _drag or _member_at(e.position) >= 0:
			accept_event()  # the page must not scroll along
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press(e.position)
		else:
			_release(e.position)
	elif e is InputEventMouseMotion and _drag:
		_finger = e.position
		_moved += e.relative.length()
		if _moved > _z(8):
			_place()
		accept_event()


func _press(at: Vector2) -> void:
	_moved = 0.0
	_finger = at
	if _picked >= 0:
		accept_event()  # the second tap names the place
		return
	_picked = _member_at(at)
	_drag = _picked >= 0
	if _drag:
		accept_event()
		queue_redraw()


func _release(at: Vector2) -> void:
	if _picked < 0:
		return
	accept_event()
	var member := _picked
	if _drag and _moved <= _z(8):
		_drag = false  # a tap: the figure waits for its place
		_place()
		return
	_drag = false
	_picked = -1
	var place := _nearest(at)
	if place < 0 and _member_at(at) >= 0:
		place = _places[_member_at(at)]
	_place()
	if place >= 0:
		GameState.set_place(_team, _who[member], place)

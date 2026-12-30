class_name TurnBar
extends Control
## Latest replay snapshot, read left to right. The actor can change during a turn (counter),
## and a beat has no actor. Only the scheduled turn consumes a place in the queue.

signal tapped(uid: int)

const HEIGHT := 46.0
const INK := Color("#090f21")
const GOLD := Color("#ffda79")
const ICE := Color("#97eaff")
const SILVER := Color("#bacdef")
const WHITE := Color("#fff9e6")

var view: BattleView
var selected := -1:
	set(value):
		selected = value
		queue_redraw()

var _turn_uid := -1
var _actor := -1
var _beat := 0
var _action := ""
var _state := ""
var _element := ""
var _time := 0.0
var _since := {}
var _rescheduled := {}  # old cast / fallen unit no longer has a valid place until the next snapshot
var _targets := {}  # drawn Rect2 -> uid (a counter can also have a scheduled turn)
var _numbers := {}
var _glint := 0.0


func _ready() -> void:
	custom_minimum_size.y = HEIGHT
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func reset() -> void:
	_turn_uid = -1
	_actor = -1
	_beat = 0
	_action = ""
	_state = ""
	_time = 0.0
	_since.clear()
	_rescheduled.clear()
	_targets.clear()
	_glint = 0.0
	queue_redraw()


## BattleScreen emits this just before BattleView applies the event. Read live units at draw time.
func on_event(e: Dictionary) -> void:
	match e.type:
		"fight_start", "battle_end":
			reset()
		"turn", "beat":
			_rescheduled.clear()
			_turn_uid = e.get("uid", -1)
			_actor = _turn_uid
			_beat = e.turn
			_state = "ready"
			if e.type == "turn":
				_time = e.timeline[0].at
				_since[_actor] = _time
				_action = Loc.t("ui.order.ready")
			else:
				_time = (_beat - 1) * float(DB.bal("combat/timeline/beat", 100))
				_action = Loc.t("ui.order.effects")
			_glint = 1.0
		"move", "leap", "wait", "windup", "action":
			_actor = e.uid
			_state = e.type
			_element = e.get("element", "")
			match _state:
				"move": _action = Loc.t("ui.order.moving")
				"leap": _action = Loc.t("ui.order.leap")
				"wait": _action = Loc.t("ui.order.waiting")
				_: _action = e.skill_name
		"spawn":
			_since[e.unit.uid] = _time
		"rise", "interrupt":
			_since[e.uid] = _time
			_rescheduled[e.uid] = true
			if e.type == "interrupt" and e.uid == _actor:
				_action = Loc.t("battle.interrupted")
				_state = "interrupt"
	queue_redraw()


func _process(delta: float) -> void:
	if _glint > 0.0 and view.can_process():
		_glint = maxf(0.0, _glint - delta * 4.5 * view.time_scale)
		queue_redraw()


func _alive(uid: int) -> bool:
	return view.units.has(uid) and view.units[uid].alive


func _pending() -> Array:
	return view.timeline.filter(func(e):
		return e.has("beat") or (e.uid != _turn_uid and not _rescheduled.has(e.uid) and _alive(e.uid)))


## Fraction of this unit's own wait. The simulation clock advances on turns and beats,
## never by wall time during a movement, hit animation or pause. Tied units are ready together.
func _progress(e: Dictionary) -> float:
	var start: float = _since.get(e.uid, 0.0)
	return 1.0 if e.at <= _time else clampf((_time - start) / (e.at - start), 0.0, 1.0)


func _casting(e: Dictionary) -> bool:
	return e.has("casting") and view.units[e.uid].casting != ""


func detail(uid: int) -> String:
	if _beat == 0 or not _alive(uid):
		return ""
	if uid == _actor:
		return Loc.t("ui.order.now") + " · " + _action
	var state := Loc.t("ui.order.next")
	for e in _pending():
		if e.has("uid"):
			if e.uid == uid:
				var label := Loc.t("ui.order.casting") if _casting(e) else state
				return Loc.t("ui.order.progress", {"state": label, "n": floori(100 * _progress(e))})
			state = Loc.t("ui.order.waiting")
	return ""


func _has_point(point: Vector2) -> bool:
	return _targets.keys().any(func(r): return r.has_point(point))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for rect in _targets:
			if rect.has_point(event.position):
				tapped.emit(_targets[rect])
				return


# --- Layout -----------------------------------------------------------------------

func _draw() -> void:
	_targets.clear()
	if _beat == 0:
		return
	_numbers = UnitIcon.numbers(view, view.column_uids("a"))
	_numbers.merge(UnitIcon.numbers(view, view.column_uids("b")))
	var pending := _pending()
	var next := pending.find_custom(func(e): return e.has("uid"))
	# Reserve the first two positions before fitting the remaining portraits.
	var space := size.x - 12.0
	var compact := space < 450
	var now_w := minf(119 if compact else 164, floorf(space * 0.43))
	var next_w := minf(84 if compact else 113, floorf(space * 0.31)) if next >= 0 else 0.0
	var tail := pending.slice(next + 1)
	var slots := pending.size() - int(next >= 0)
	if compact:
		# Spend spare space on long names before widening the gaps between icons.
		var spare := clampf(space - now_w - next_w - 25 * slots, 0, 30)
		now_w += floorf(spare / 2)
		if next >= 0:
			next_w += ceilf(spare / 2)
	var slot := clampf(floorf((space - now_w - next_w) / maxi(1, slots)), 25, 34)
	var fit := mini(slots, floori((space - now_w - next_w) / slot))
	var w := now_w + next_w + fit * slot
	var x := floorf((size.x - w) / 2.0)
	_panel(x, w, now_w)
	_current(x, now_w)
	x += now_w
	# If a beat comes first, name it above the next unit instead of shifting the whole queue.
	if next >= 0:
		next_w += maxi(0, fit - tail.size()) * slot
		fit = mini(fit, tail.size())
		_upcoming(x, next_w, pending[next], pending[next - 1].beat if next > 0 else 0)
		x += next_w
	if fit >= 2:
		_heading(x, fit * slot)
	for i in fit:
		var e: Dictionary = tail[i]
		if i == fit - 1 and tail.size() > fit:
			var hidden := tail.slice(i).filter(func(p): return p.has("uid")).size()
			if hidden > int(e.has("uid")):
				_text("+%d" % hidden, x, 32, slot, 16, SILVER, true)
				break
		if e.has("beat"):
			_marker(x, slot, e.beat)
		else:
			var r := Rect2(x + floorf((slot - 20) / 2), 14, 20, 20)
			_portrait(e.uid, r, GOLD if _casting(e) else BattleView.TEAM_COLORS[view.units[e.uid].team])
			_meter(e, Rect2(r.position.x, 36, 20, 3))
			_targets[Rect2(x, 2, slot, HEIGHT - 4)] = e.uid
		x += slot


func _panel(x: float, w: float, now_w: float) -> void:
	var r := Rect2(x - 4, 1, w + 8, HEIGHT - 3)
	draw_rect(r.grow_individual(-2, 0, -2, 0), INK)
	draw_rect(r.grow_individual(0, -2, 0, -2), INK)
	draw_rect(r.grow(-1), Color("#667fa8"))
	draw_rect(Rect2(x - 1, 2, w + 2, 1), SILVER)
	_fade(r.grow(-2), Color("#2a4168"), Color("#0f142d"))
	var edge := x + now_w
	var rim := GOLD.lerp(Color.WHITE, _glint)
	_fade(Rect2(x - 2, 3, now_w + 1, 39), Color("#5b4056").lerp(Color("#966549"), _glint), Color("#251d39"))
	draw_rect(Rect2(x - 2, 2, now_w + 1, 1), rim)
	draw_rect(Rect2(x - 2, 42, now_w + 1, 1), Color("#bf8352"))
	draw_rect(Rect2(edge - 1, 3, 1, 39), INK)
	draw_rect(Rect2(edge - 2, 5, 1, 35), Color("#91705a"))
	_star(Vector2(edge - 2, 22), rim)


func _fade(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)],
		[top, top, bottom, bottom])


func _heading(x: float, w: float) -> void:
	var label := Loc.t("ui.order.waiting").to_upper()
	var line := maxf(0, floorf((w - _width(label, 12)) / 2) - 8)
	draw_rect(Rect2(x + 4, 8, line, 1), Color("#647fac"))
	draw_rect(Rect2(x + w - line - 4, 8, line, 1), Color("#647fac"))
	_text(label, x, 12, w, 12, SILVER, true)


func _current(x: float, w: float) -> void:
	var r := Rect2(x + 4, 8, 29, 29)
	var title := Loc.t("ui.order.now").to_upper()
	var actor_name := ""
	if view.units.has(_actor):
		_portrait(_actor, r, GOLD.lerp(Color.WHITE, _glint), 2)
		_targets[Rect2(x, 1, w, HEIGHT - 2)] = _actor
		actor_name = view.units[_actor].name
	else:
		_hourglass(r.get_center().round())
		actor_name = Loc.t("ui.order.beat") + " " + str(_beat)
	var label_w := _width(title, 14)
	draw_rect(Rect2(x + 38, 7, label_w + 4, 13), GOLD)
	_text(title, x + 40, 18, label_w, 14, INK)
	_text(actor_name, x + 46 + label_w, 18, w - 51 - label_w, 18, WHITE)
	var indent := 0
	if _width(_action, 13) <= w - 59:
		_symbol(Vector2(x + 44, 30))
		indent = 14
	_text(_action, x + 38 + indent, 35, w - 44 - indent, 17, GOLD if _state == "windup" else WHITE)


func _upcoming(x: float, w: float, e: Dictionary, after_beat: int) -> void:
	var r := Rect2(x + 6, 8, 25, 25)
	_portrait(e.uid, r, GOLD if _casting(e) else ICE)
	_targets[Rect2(x, 1, w, HEIGHT - 2)] = e.uid
	if after_beat > 0:
		var after := Loc.t("ui.order.after", {"n": after_beat})
		if _width(after, 13) > w - 40:
			after = Loc.t("ui.order.beat") + " " + str(after_beat)
		_text(after, x + 36, 16, w - 40, 14, GOLD)
	else:
		_text(Loc.t("ui.order.next").to_upper(), x + 36, 16, w - 40, 14, ICE)
	if after_beat == 0 and w >= 110:
		var percent := "%d%%" % floori(100 * _progress(e))
		_text(percent, x + w - _width(percent, 13) - 6, 16, 30, 13, SILVER)
	_text(view.units[e.uid].name, x + 36, 32, w - 40, 17, WHITE)
	_meter(e, Rect2(x + 6, 36, w - 13, 3))
	draw_rect(Rect2(x + w - 1, 7, 1, 32), Color("#52698f"))


func _portrait(uid: int, r: Rect2, color: Color, line := 1.0) -> void:
	draw_rect(r.grow(line + 1), WHITE if selected == uid else INK)
	UnitIcon.draw(self, view, view.units[uid], r, color, line)
	if _numbers.has(uid):
		UnitIcon.badge(self, r, _numbers[uid])


func _meter(e: Dictionary, r: Rect2) -> void:
	var casting := _casting(e)
	var color := GOLD if casting else ICE
	draw_rect(r.grow(1), INK)
	draw_rect(r, Color("#354360"))
	r.size.x = roundf(r.size.x * _progress(e))
	draw_rect(r, color.darkened(0.4))
	r.size.y = 1
	draw_rect(r, color)
	if casting:
		_hourglass(r.position + Vector2(4, -22 if r.size.x > 20 else -18))


func _marker(x: float, w: float, n: int) -> void:
	_text(Loc.t("ui.order.beat").to_upper(), x, 24, w, 12, GOLD, true)
	_hourglass(Vector2(x + floorf(w / 2) - 6, 33))
	_text(str(n), x + floorf(w / 2), 38, w / 2, 15, GOLD)


func _symbol(p: Vector2) -> void:
	match _state:
		"windup", "wait":
			_hourglass(p)
		"move", "leap":
			for offset in [Vector2(-4, 0), Vector2(1, -4)]:
				draw_rect(Rect2(p + offset, Vector2(3, 4)), ICE)
				draw_rect(Rect2(p + offset + Vector2(0, 5), Vector2(3, 2)), ICE)
		"action":
			if UnitIcon.ELEMENT_COLORS.has(_element):
				_star(p, UnitIcon.ELEMENT_COLORS[_element])
			else:
				# Blade with a gold guard.
				for i in 7:
					draw_rect(Rect2(p + Vector2(i - 2, 1 - i), Vector2(2, 2)), WHITE)
				for i in 5:
					draw_rect(Rect2(p + Vector2(i - 5, i), Vector2(2, 2)), GOLD)
				draw_rect(Rect2(p + Vector2(-5, 4), Vector2(2, 2)), SILVER)
		_:
			_star(p, GOLD)


func _star(p: Vector2, color: Color) -> void:
	draw_rect(Rect2(p - Vector2(2, 2), Vector2(5, 5)), color)
	draw_rect(Rect2(p - Vector2(4, 0), Vector2(9, 1)), color)
	draw_rect(Rect2(p - Vector2(0, 5), Vector2(1, 11)), color)
	draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), WHITE)


func _hourglass(p: Vector2) -> void:
	draw_rect(Rect2(p - Vector2(5, 6), Vector2(11, 13)), INK)
	for sign_y in [-1, 1]:
		draw_rect(Rect2(p + Vector2(-4, 5 * sign_y), Vector2(9, 1)), GOLD)
		for i in 4:
			draw_rect(Rect2(p + Vector2(-i, i * sign_y), Vector2(2 * i + 1, 1)), GOLD)


func _width(s: String, pixels: int) -> float:
	return ceilf(PaperBox.font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x)


func _text(s: String, x: float, y: float, w: float, pixels: int, tint: Color, center := false) -> void:
	if w <= 0:
		return
	if _width(s, pixels) > w:
		s = s.get_slice(" Lv", 0)
		while pixels > 13 and _width(s, pixels) > w:
			pixels -= 1
		if _width(s, pixels) > w:
			while s.length() > 0 and _width(s + "..", pixels) > w:
				s = s.left(-1)
			s += ".."
	var align := HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(PaperBox.font(), Vector2(x, y), s, align, w, pixels, tint)

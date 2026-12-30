class_name TurnBar
extends Control
## Latest replay snapshot, read left to right. The actor can change during a turn (counter),
## and a beat has no actor. Only the scheduled turn consumes a place in the queue.

signal tapped(uid: int)

const HEIGHT := 39.0
const SLOT_MIN := 25.0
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
var _time := 0.0
var _since := {}
var _rescheduled := {}  # old cast / fallen unit no longer has a valid place until the next snapshot
var _targets := {}  # drawn Rect2 -> uid (a counter can also have a scheduled turn)
var _numbers := {}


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
		"move", "leap", "wait", "windup", "action":
			_actor = e.uid
			_state = e.type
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
	var allies := view.column_uids("a")
	var enemies := view.column_uids("b")
	_numbers = UnitIcon.numbers(view, allies)
	_numbers.merge(UnitIcon.numbers(view, enemies))
	# Measure the roster, not the current pair, so long names don't move the bar each turn.
	var longest := 0.0
	for uid in allies + enemies:
		longest = maxf(longest, _width(UnitIcon.short_name(view.units[uid]), 13))
	var pending := _pending()
	var next := pending.find_custom(func(e): return e.has("uid"))
	var tail := pending.slice(next + 1)
	var slots := pending.size() - int(next >= 0)
	# Reserve the first two positions before fitting the remaining portraits.
	var space := size.x - 12.0
	var now_w := minf(116, floorf(space * 0.43))
	var next_w := minf(82, floorf(space * 0.31)) if next >= 0 else 0.0
	var spare := floorf(maxf(0, space - now_w - next_w - SLOT_MIN * slots) / 2)
	var title := Loc.t("ui.order.now").to_upper()
	now_w = minf(now_w + spare, maxf(140, 45 + _width(title, 13) + longest))
	if next >= 0:
		next_w = minf(next_w + spare, maxf(96, 39 + longest))
	var slot := clampf(floorf((space - now_w - next_w) / maxi(1, slots)), SLOT_MIN, 30)
	var fit := mini(slots, floori((space - now_w - next_w) / slot))
	var w := now_w + next_w + fit * slot
	var x := floorf((size.x - w) / 2.0)
	_panel(x, w, now_w)
	_current(x, now_w, title)
	x += now_w
	# If a beat comes first, name it above the next unit instead of shifting the whole queue.
	if next >= 0:
		next_w += maxi(0, fit - tail.size()) * slot
		fit = mini(fit, tail.size())
		_upcoming(x, next_w, pending[next], pending[next - 1].beat if next > 0 else 0)
		x += next_w
	for i in fit:
		var e: Dictionary = tail[i]
		if i == fit - 1 and tail.size() > fit:
			var hidden := tail.slice(i).filter(func(p): return p.has("uid")).size()
			if hidden > int(e.has("uid")):
				_text("+%d" % hidden, x, 25, slot, 16, SILVER, true)
				break
		if e.has("beat"):
			_marker(x, slot, e.beat)
		else:
			var r := Rect2(x + floorf((slot - 20) / 2), 7, 20, 20)
			var team: Color = BattleView.TEAM_COLORS[view.units[e.uid].team]
			_queued(e, r, team.lerp(INK, 0.36))
			_targets[Rect2(x, 2, slot, HEIGHT - 4)] = e.uid
		x += slot


func _panel(x: float, w: float, now_w: float) -> void:
	var r := Rect2(x - 4, 1, w + 8, HEIGHT - 3)
	draw_rect(r.grow_individual(-2, 0, -2, 0), INK)
	draw_rect(r.grow_individual(0, -2, 0, -2), INK)
	draw_rect(r.grow(-1), Color("#536889"))
	var inner := r.grow(-2)
	var top := Color("#233555")
	var bottom := Color("#10172d")
	draw_polygon([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)],
		[top, top, bottom, bottom])
	draw_rect(Rect2(x - 2, 2, now_w + 1, 1), GOLD)
	draw_rect(Rect2(x + now_w, 7, 1, HEIGHT - 15), Color("#536889"))


func _current(x: float, w: float, title: String) -> void:
	var r := Rect2(x + 3, 6, 26, 26)
	var actor_name := ""
	if view.units.has(_actor):
		_portrait(_actor, r, GOLD)
		_targets[Rect2(x, 1, w, HEIGHT - 2)] = _actor
		actor_name = UnitIcon.short_name(view.units[_actor])
		if _state == "windup":
			_hourglass(r.position + Vector2(4, 5))
	else:
		actor_name = Loc.t("ui.order.beat") + " " + str(_beat)
		_hourglass(r.get_center())
	var label_w := _width(title, 13)
	_text(title, x + 36, 16, label_w, 13, GOLD)
	_text(actor_name, x + 40 + label_w, 16, w - 45 - label_w, 17, WHITE)
	_text(_action, x + 36, 31, w - 41, 16, GOLD if _state == "windup" else SILVER)


func _upcoming(x: float, w: float, e: Dictionary, after_beat: int) -> void:
	_queued(e, Rect2(x + 7, 6, 22, 22), ICE)
	_targets[Rect2(x, 1, w, HEIGHT - 2)] = e.uid
	if after_beat > 0:
		var after := Loc.t("ui.order.after", {"n": after_beat})
		if _width(after, 13) > w - 39:
			after = Loc.t("ui.order.beat") + " " + str(after_beat)
		_text(after, x + 35, 16, w - 39, 13, SILVER)
	else:
		_text(Loc.t("ui.order.next").to_upper(), x + 35, 16, w - 39, 13, ICE)
	_text(UnitIcon.short_name(view.units[e.uid]), x + 35, 31, w - 39, 16, WHITE)


func _portrait(uid: int, r: Rect2, color: Color) -> void:
	if selected == uid:
		draw_rect(r.grow(2), WHITE)
	UnitIcon.draw(self, view, view.units[uid], r, color)
	if _numbers.has(uid):
		UnitIcon.badge(self, r, _numbers[uid])


func _queued(e: Dictionary, r: Rect2, frame: Color) -> void:
	var casting := _casting(e)
	_portrait(e.uid, r, GOLD if casting else frame)
	if casting:
		_hourglass(r.position + Vector2(4, 5))
	var track := Rect2(r.position.x, 30, r.size.x, 2)
	draw_rect(track, Color("#405170"))
	track.size.x = roundf(track.size.x * _progress(e))
	draw_rect(track, GOLD if casting else ICE)


func _marker(x: float, w: float, n: int) -> void:
	_text(Loc.t("ui.order.beat"), x, 16, w, 13, SILVER, true)
	_text(str(n), x, 30, w, 16, WHITE, true)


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
		while pixels > 13 and _width(s, pixels) > w:
			pixels -= 1
		if _width(s, pixels) > w:
			while s.length() > 0 and _width(s + "..", pixels) > w:
				s = s.left(-1)
			s += ".."
	var align := HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(PaperBox.font(), Vector2(x, y), s, align, w, pixels, tint)

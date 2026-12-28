class_name TurnBar
extends Control
## Order bar at the bottom of the screen: who acts next, from left (now) to right, with the beats
## as lines in between. Shows the timeline of the latest "turn" / "beat" event (BattleView.timeline);
## icons slide to their new place, so units pushed back or forward can be followed.

const HEIGHT := 30.0
const ICON := 24.0
const GAP := 4.0
const BEAT_WIDTH := 16.0
const SLIDE := 10.0

var view: BattleView
## Entry key -> current x position
var _x := {}


func _ready() -> void:
	custom_minimum_size.y = HEIGHT
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _key(e: Dictionary) -> String:
	return "u%d" % e.uid if e.has("uid") else "b%d" % e.beat


## Entries still worth showing: fallen units drop out at once, not only at the next turn.
func _entries() -> Array:
	return view.timeline.filter(func(e): return not e.has("uid") or view.units[e.uid].alive)


func _process(delta: float) -> void:
	var x := GAP
	var seen := {}
	for e in _entries():
		var key := _key(e)
		seen[key] = lerpf(_x.get(key, maxf(size.x, x)), x, 1.0 - exp(-delta * SLIDE * view.time_scale))
		x += (ICON if e.has("uid") else BEAT_WIDTH) + GAP
	_x = seen
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#12182c", 0.8))
	draw_line(Vector2(0, size.y / 2), Vector2(size.x, size.y / 2), Color("#3a4a7a"), 2.0)
	var font := get_theme_default_font()
	var entries := _entries()
	# Beats first, so sliding icons pass in front of them.
	for e in entries:
		if e.has("beat") and _x.has(_key(e)):
			var x: float = _x[_key(e)] + BEAT_WIDTH / 2.0
			draw_line(Vector2(x, 10), Vector2(x, size.y - 1), Color("#ffd75e"), 2.0)
			draw_string(font, Vector2(x - 20, 8), str(e.beat), HORIZONTAL_ALIGNMENT_CENTER, 40, 8, Color("#ffd75e"))
	for i in entries.size():
		var e: Dictionary = entries[entries.size() - 1 - i]
		if not e.has("uid") or not _x.has(_key(e)):
			continue
		var u: Dictionary = view.units[e.uid]
		var frame: Color = BattleView.TEAM_COLORS[u.team]
		if u.casting != "":
			frame = BattleView.CAST_COLOR
		elif e.uid == view.actor_uid:
			frame = BattleView.ACTOR_COLOR
		UnitIcon.draw(self, view, u, Rect2(_x[_key(e)], (size.y - ICON) / 2.0, ICON, ICON), frame, 2.0)

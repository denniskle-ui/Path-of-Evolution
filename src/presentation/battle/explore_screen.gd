class_name ExploreScreen
extends BattleScreen
## Full-screen exploration of an area: replays an Expedition without a break. When a stretch has been
## shown, `stretch_requested` asks for the next one, which goes on in the same picture. Only a lost
## fight ends it with the result card.

signal stretch_requested
## The screen is closed and the team stays; `rest` = what has not been shown yet.
signal team_left(rest: Array)

const TOAST_TIME := 3.5
const TOAST_LINES := 4

var _mini: MiniMap
var _toast: RichTextLabel
var _toasts: Array = []  # [line, seconds left]
var _ended := false
## The team is called home: closing ends the exploration.
var going_home := false


func _make_view() -> BattleView:
	return ExploreView.new()


func _ready() -> void:
	next_key = "ui.explore.again"
	super._ready()
	_auto.hide()  # exploring always goes on by itself
	_button(_controls, Loc.t("ui.trip.call"), func():
		going_home = true
		close())
	_close_btn.text = Loc.t("ui.trip.leave")
	var shade := StyleBoxFlat.new()  # the log lies on the forest here
	shade.bg_color = Color(0.05, 0.07, 0.13, 0.55)
	log_label.add_theme_stylebox_override("normal", shade)
	_mini = MiniMap.new()
	_mini.view = view
	_root.add_child(_mini)
	_toast = RichTextLabel.new()
	_toast.bbcode_enabled = true
	_toast.fit_content = true
	_toast.scroll_active = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_constant_override("outline_size", 4)
	_toast.add_theme_color_override("font_outline_color", Color(0.05, 0.07, 0.13))
	_root.add_child(_toast)
	_root.move_child(_result, -1)


func play(area_id: String, events: Array, header: String, result_lines: Array) -> void:
	_ended = false
	going_home = false
	_mini.overview = false
	_toasts = []
	super.play(area_id, events, header, result_lines)


## Goes on with the next stretch; `last` = the team has to go home after it.
func append(events: Array, last: bool, result_lines: Array) -> void:
	_events = events
	_idx = 0
	_ended = last
	_result_lines = result_lines


## Closing leaves the team where it is, unless it is beaten or called home.
func close() -> void:
	if not going_home and not _ended:
		team_left.emit(_events.slice(_idx))
	super.close()


## Between two stretches there is no result card.
func _finish() -> void:
	if _ended:
		super._finish()


## The minimap takes the top left corner, the close button moves to the right.
func _layout() -> void:
	super._layout()
	if not visible or _mini == null:
		return
	_close_btn.position = Vector2(_root.size.x - _close_btn.size.x - 3, 2)
	_controls.position.x = _close_btn.position.x - _controls.size.x - 4
	var room := _controls.position.x - 6
	_mini.position = Vector2(3, 3 if room >= 96 else _close_btn.position.y + _close_btn.size.y + 4)
	_mini.size = (MiniMap.SIZE * clampf(room, 96, MiniMap.SIZE.x) / MiniMap.SIZE.x).floor()
	var below := _mini.position.y + _mini.size.y + 4
	_columns[0].size.y -= below - _columns[0].position.y
	_columns[0].position.y = below
	_info.position.y = below
	var left := _mini.position.x + _mini.size.x + 4
	_toast.position = Vector2(left, 4)
	_toast.size = Vector2(_controls.position.x - left - 4, 10)
	if _toast.size.x < EnemyCast.MIN_WIDTH:  # upright phones: under the buttons
		_toast.position.y = _close_btn.position.y + _close_btn.size.y + 4
		_toast.size.x = _columns[1].position.x - left - 4
		if _toast.size.x < EnemyCast.MIN_WIDTH:
			_toast.position = Vector2(view.inset_begin.x, below)
			_toast.size.x = _columns[1].position.x - _toast.position.x - 4
	view.cast_bounds = Rect2(_toast.position, Vector2(_toast.size.x, EnemyCast.HEIGHT))


## Shows a line for a moment (loot, level-ups).
func toast(line: String) -> void:
	_toasts.append([line, TOAST_TIME])
	if _toasts.size() > TOAST_LINES:
		_toasts.pop_front()
	_show_toasts()


func _show_toasts() -> void:
	_toast.text = "[center]%s[/center]" % "\n".join(_toasts.map(func(t): return t[0]))


func _process(delta: float) -> void:
	if _team != null:
		return
	if visible and not is_replaying() and not _ended:
		stretch_requested.emit()
	super._process(delta)
	if _toasts.is_empty():
		return
	_toast.position.y = view.cast_bounds.position.y + (EnemyCast.HEIGHT + 2 if view.cast.visible() else 0)
	for t in _toasts:
		t[1] -= delta
	if _toasts[0][1] <= 0.0:
		_toasts = _toasts.filter(func(t): return t[1] > 0.0)
		_show_toasts()

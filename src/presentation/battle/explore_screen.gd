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
## Everything shown by toast() since the screen was opened.
var _loot: RichTextLabel
var _toasts: Array = []  # [line, seconds left]
var _found := false
var _ended := false
## The team is called home: closing ends the exploration.
var going_home := false


func _make_view() -> BattleView:
	return ExploreView.new()


func _ready() -> void:
	next_key = "ui.explore.again"
	super._ready()
	_loot = BattleSheet.new_page()
	_mini = MiniMap.new()
	_mini.view = view
	_root.add_child(_mini)
	_toast = RichTextLabel.new()
	_toast.bbcode_enabled = true
	_toast.fit_content = true
	_toast.scroll_active = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_override("normal_font", PaperBox.font())
	_toast.add_theme_font_size_override("normal_font_size", 17)
	_toast.add_theme_constant_override("outline_size", 5)
	_toast.add_theme_color_override("font_outline_color", Color("#2e2019"))
	_root.add_child(_toast)
	_root.move_child(_result, -1)


func _exit_tree() -> void:
	super._exit_tree()
	if _loot.get_parent() == null:
		_loot.free()


func _bar_items() -> Array:
	return ["speed", "team", "loot", "more"]


func _more_items() -> Array:
	return [_row("log"), _row("leave"), _row("home")]


func _use(id: String) -> void:
	match id:
		"loot": _show_page("loot", _loot)
		"home":
			going_home = true
			close()
		_: super._use(id)


func play(area_id: String, events: Array, header: String, result_lines: Array) -> void:
	_ended = false
	going_home = false
	_mini.overview = false
	_toasts = []
	_show_toasts()
	_loot.text = Loc.t("ui.battle.no_loot") + "\n"
	_found = false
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


## The minimap takes the top left corner; loot rises above the order bar.
func _layout() -> void:
	super._layout()
	if not visible or _mini == null:
		return
	_mini.position = Vector2(3, 3)
	_mini.size = MiniMap.SIZE
	var below := _mini.position.y + _mini.size.y + 4
	_columns[0].size.y -= below - _columns[0].position.y
	_columns[0].position.y = below
	_info.position.y = below
	var left := _mini.position.x + _mini.size.x + 4
	view.cast_bounds = Rect2(left, 4, _columns[1].position.x - left - 4, EnemyCast.HEIGHT)
	_toast.size.x = _root.size.x - 2 * view.inset_begin.x
	_toast.position.x = view.inset_begin.x


## Shows a line for a moment (loot, level-ups).
func toast(line: String) -> void:
	if not _found:
		_loot.clear()
		_found = true
	_loot.append_text(line + "\n")
	_toasts.append([line, TOAST_TIME])
	if visible:
		Sound.play("loot")
	if _toasts.size() > TOAST_LINES:
		_toasts.pop_front()
	_show_toasts()


func _show_toasts() -> void:
	_toast.text = "\n".join(_toasts.map(func(t): return t[0]))


func _process(delta: float) -> void:
	if _team != null:
		return
	if visible and not is_replaying() and not _ended:
		stretch_requested.emit()
	super._process(delta)
	if _toasts.is_empty():
		return
	_toast.position.y = _order_bar.position.y - _toast.get_content_height() - 4
	for t in _toasts:
		t[1] -= delta
	if _toasts[0][1] <= 0.0:
		_toasts = _toasts.filter(func(t): return t[1] > 0.0)
		_show_toasts()

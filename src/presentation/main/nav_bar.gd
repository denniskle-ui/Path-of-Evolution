class_name NavBar
extends HBoxContainer
## The five areas of the game in a bar at the bottom, big enough for a thumb.

signal chosen(page: String)

const PAGES := ["town", "hunt", "team", "inventory", "archive"]
const EDGE := Color("#5a3a22")
const PALE := Color("#e8d3a4")
## Line icons in a field of 24 x 24.
const ICONS := {
	"town": [[[3, 21], [3, 10], [8, 5], [13, 10], [13, 21]], [[13, 13], [21, 13], [21, 21]], [[2, 21], [22, 21]], [[7, 21], [7, 16], [9, 16], [9, 21]]],
	"hunt": [[[4, 4], [17, 17]], [[20, 4], [7, 17]], [[14, 19], [19, 14]], [[10, 19], [5, 14]], [[17, 17], [20, 20]], [[7, 17], [4, 20]]],
	"team": [[[5, 5], [11, 5], [11, 11], [5, 11], [5, 5]], [[2, 20], [2, 15], [14, 15], [14, 20]], [[15, 6], [20, 6], [20, 11], [15, 11]], [[17, 15], [22, 15], [22, 20]]],
	"inventory": [[[5, 9], [19, 9], [20, 21], [4, 21], [5, 9]], [[8, 9], [8, 4], [16, 4], [16, 9]], [[4, 14], [20, 14]], [[12, 14], [12, 17]]],
	"archive": [[[12, 6], [9, 4], [3, 4], [3, 19], [9, 19], [12, 21], [15, 19], [21, 19], [21, 4], [15, 4], [12, 6]], [[12, 6], [12, 21]]],
}

var page := "town":
	set(value):
		page = value
		for id in _buttons:
			_color(id)
var _buttons := {}
var _out := 0


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	for id in PAGES:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): chosen.emit(id))
		b.draw.connect(_draw_button.bind(b, id))
		b.tooltip_text = Loc.t("ui.nav." + id)
		add_child(b)
		_buttons[id] = b
		_color(id)


## Height for a screen of this size.
static func height(screen: Vector2) -> float:
	return clampf(screen.x * 0.135, 34, 60) if screen.y > screen.x else 34.0


func _color(id: String) -> void:
	PaperBox.style_button(_buttons[id], PaperBox.GOLD if id == page else EDGE, 8)
	_buttons[id].queue_redraw()


## The number of teams out hunting stands at the picture of the hunt.
func _process(_delta: float) -> void:
	if GameState.trips.size() != _out:
		_out = GameState.trips.size()
		_buttons["hunt"].queue_redraw()


func _draw_button(b: Button, id: String) -> void:
	var color := PaperBox.TEXT if id == page else PALE
	var beside := b.size.x > b.size.y * 2.6  # lying screens: the name beside the picture
	var px := int(b.size.y * (0.42 if beside else 0.3))
	var side := b.size.y * (0.7 if beside else 0.52)
	var name := Loc.t("ui.nav." + id)
	var text := PaperBox.font().get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := Vector2((b.size.x - side - text - 4) / 2.0, (b.size.y - side) / 2.0) if beside else Vector2((b.size.x - side) / 2.0, b.size.y * 0.08)
	for line: Array in ICONS[id]:
		var points := PackedVector2Array(line.map(func(p): return at + Vector2(p[0], p[1]) * side / 24.0))
		b.draw_polyline(points, color, side / 11.0)
	b.draw_string(PaperBox.font(), Vector2(at.x + side + 4, b.size.y * 0.5 + px * 0.33) if beside else Vector2(0, b.size.y * 0.9), name,
		HORIZONTAL_ALIGNMENT_LEFT if beside else HORIZONTAL_ALIGNMENT_CENTER, -1 if beside else b.size.x, px, color)
	if id == "hunt" and _out > 0:
		var r := side * 0.28
		var spot := at + (Vector2(-r * 0.9, r) if beside else Vector2(side + r * 0.4, r))
		b.draw_circle(spot, r + maxf(1.0, r * 0.15), EDGE)
		b.draw_circle(spot, r, Color("#5a9a3a"))
		b.draw_string(PaperBox.font(), spot + Vector2(-r, r * 0.55), str(_out), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 1.6), Color.WHITE)

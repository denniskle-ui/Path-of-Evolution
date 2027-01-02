class_name WorldMap
extends Control
## The painted land around the town with the areas on it ("map_at" in data/areas): a round picture, name
## and levels of each. A tap chooses an area; where a team is out, its name stands below.

signal chosen(area: String)
signal town_chosen

const TOWN := Vector2(0.83, 0.865)
const PICTURE := 76.0  # side of the round picture

var _k := 1.0
var _spots := {}  # area id or "town" -> Button


static func make(areas: Array, scaled: float) -> WorldMap:
	var m := WorldMap.new()
	m._k = scaled
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for a: Dictionary in areas:
		if a.has("map_at"):
			m._add_area(a)
	m._add_town()
	m.resized.connect(m._place)
	return m


## As big as the room allows, in the shape of the painting.
func fit(room: Vector2) -> void:
	var pic := StyleArt.picture("world").get_size()
	custom_minimum_size = (pic * minf(room.x / pic.x, maxf(room.y, pic.y * _k) / pic.y)).floor()


func _draw() -> void:
	draw_texture_rect(StyleArt.picture("world"), Rect2(Vector2.ZERO, size), false)


func _z(n: float) -> float:
	return roundf(n * _k)


func _spot(id: String, lines: Array, picture: String, tapped: Callable) -> void:
	var font := PaperBox.font()
	var big := PaperBox.title_font()
	var width := big.get_string_size(lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(_z(21))).x
	for line in lines.slice(1):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(_z(18))).x)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.tooltip_text = lines[0]
	var top := _z(PICTURE - 10) if picture != "" else 0.0
	b.size = Vector2(maxf(width + _z(26), _z(PICTURE)), top + _z(32) + _z(20) * (lines.size() - 1)).round()
	b.pressed.connect(tapped)
	b.draw.connect(func():
		var here := id == GameState.area_id
		if picture != "":
			var round_ := Rect2(Vector2((b.size.x - _z(PICTURE)) / 2.0, 0), Vector2.ONE * _z(PICTURE))
			if here:
				b.draw_circle(round_.get_center(), round_.size.x / 2.0 + _z(5), Color("#1c110a"))
				b.draw_circle(round_.get_center(), round_.size.x / 2.0 + _z(3.5), Color("#ffd46a"))
			StyleArt.stamp(b, picture, round_)
		var paper := Rect2(0, top, b.size.x, b.size.y - top)
		b.draw_style_box(StyleArt.make("leather" if here else "strip", 0, Color("#8a2c21") if here else Color("#f4e8c8"), true), paper)
		b.draw_string(big, Vector2(0, top + _z(22)), lines[0], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, int(_z(21)), PaperBox.LIGHT if here else PaperBox.ACCENT)
		for i in range(1, lines.size()):
			b.draw_string(font, Vector2(0, top + _z(22 + 19 * i)), lines[i], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, int(_z(18)), Color.WHITE if here else PaperBox.TEXT))
	add_child(b)
	_spots[id] = b


func _add_area(a: Dictionary) -> void:
	var lines := [Loc.name_of("areas", a.id), Loc.t("ui.hunt.levels", {"min": int(a.level_range[0]), "max": int(a.level_range[1])})]
	if GameState.trips.has(a.id):
		lines.append(GameState.team_name(GameState.team_in(a.id)))
	_spot(a.id, lines, "area_" + a.id, func(): chosen.emit(a.id))
	_spots[a.id].set_meta("at", Vector2(a.map_at[0], a.map_at[1]))


func _add_town() -> void:
	_spot("town", [Loc.t("ui.nav.town")], "", func(): town_chosen.emit())
	_spots.town.set_meta("at", TOWN)


## The middle of the picture lies on the place, names stay on the map.
func _place() -> void:
	for id in _spots:
		var b: Button = _spots[id]
		var at: Vector2 = b.get_meta("at") * size - Vector2(b.size.x / 2.0, _z(PICTURE) / 2.0 if id != "town" else 0.0)
		b.position = at.clamp(Vector2.ONE * _z(6), size - b.size - Vector2.ONE * _z(6)).round()

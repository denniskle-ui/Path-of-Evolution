class_name WorldMap
extends Control
## The painted land around the town, or the hole below it, with the areas on it ("map_at" and the way
## there, "way", in data/areas): a round picture, name and levels of each, black where nobody has been
## yet. Teams walk along their way with their name below. A tap chooses an area.

signal chosen(area: String)
signal town_chosen

const START := {"land": Vector2(0.835, 0.6), "hole": Vector2(0.5, 0.04)}
const TOWN_NAME := Vector2(0.835, 0.63)
## Places that are not open yet.
const DARK := {"land": [Vector2(0.165, 0.165), Vector2(0.505, 0.75)], "hole": [Vector2(0.5, 0.85)]}
const PICTURE := 76.0  # side of the round picture
const FIGURE := 62.0

var _k := 1.0
var _place_id := "land"
var _spots: Array = []  # [Button, place on the map, height of what stands above it]
var _marks := {}  # team -> Control
var _signs: Control  # teams, above everything


static func make(place: String, areas: Array, scaled: float) -> WorldMap:
	var m := WorldMap.new()
	m._k = scaled
	m._place_id = place
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for at: Vector2 in DARK[place]:
		m._spot(at, "", ["???"], "", Callable())
	for a: Dictionary in areas:
		m._spot(Vector2(a.map_at[0], a.map_at[1]), a.id, [Loc.name_of("areas", a.id), Loc.t("ui.hunt.levels", {"min": int(a.level_range[0]), "max": int(a.level_range[1])})], "area_" + a.id, func(): m.chosen.emit(a.id))
	if place == "land":
		m._spot(TOWN_NAME, "town", [Loc.t("ui.nav.town")], "", func(): m.town_chosen.emit())
	m._signs = Control.new()
	m._signs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(m._signs)
	m.resized.connect(m._place)
	return m


## As wide as the room.
func fit(width: float) -> void:
	var pic := _picture().get_size()
	custom_minimum_size = (pic * width / pic.x).floor()


func _picture() -> Texture2D:
	return StyleArt.picture("world" if _place_id == "land" else "hole")


func _draw() -> void:
	draw_texture_rect(_picture(), Rect2(Vector2.ZERO, size), false)
	for team in GameState.teams.size():
		var t := _travel(team)
		if t.is_empty() or t.still:
			continue
		var line := _line(t.area)
		for i in line.size() - 1:
			draw_line(line[i] * size, line[i + 1] * size, Color("#f6e8be"), _z(7))
			draw_circle(line[i + 1] * size, _z(3.5), Color("#f6e8be"))
		for i in line.size() - 1:
			draw_dashed_line(line[i] * size, line[i + 1] * size, TeamStage.color_of(team), _z(3.5), _z(9))


func _z(n: float) -> float:
	return roundf(n * _k)


func _spot(at: Vector2, id: String, lines: Array, picture: String, tapped: Callable) -> void:
	var font := PaperBox.font()
	var big := PaperBox.title_font()
	var width := big.get_string_size(lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(_z(21))).x
	for line in lines.slice(1):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(_z(18))).x)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.disabled = not tapped.is_valid()
	b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	var with_picture := id != "town"
	var side := _z(PICTURE if picture != "" else PICTURE * 0.8)
	var top := side - _z(10) if with_picture else 0.0
	b.size = Vector2(maxf(width + _z(26), side), top + _z(32) + _z(20) * (lines.size() - 1)).round()
	if tapped.is_valid():
		b.pressed.connect(tapped)
	b.draw.connect(func():
		var here := id != "" and id == GameState.area_id
		var round_ := Rect2(Vector2((b.size.x - side) / 2.0, 0), Vector2.ONE * side)
		if here:
			b.draw_circle(round_.get_center(), side / 2.0 + _z(5), Color("#1c110a"))
			b.draw_circle(round_.get_center(), side / 2.0 + _z(3.5), Color("#ffd46a"))
		if picture != "":
			StyleArt.stamp(b, picture, round_)
		elif with_picture:
			b.draw_circle(round_.get_center(), side / 2.0, Color("#5a3a22"))
			b.draw_circle(round_.get_center(), side / 2.0 - _z(3), Color("#17131c"))
			b.draw_string(big, Vector2(0, side * 0.66), "?", HORIZONTAL_ALIGNMENT_CENTER, b.size.x, int(_z(32)), PaperBox.GOLD)
		var paper := Rect2(0, top, b.size.x, b.size.y - top)
		b.draw_style_box(StyleArt.make("leather" if here else "strip", 0, Color("#8a2c21") if here else Color("#f4e8c8"), true), paper)
		b.draw_string(big, Vector2(0, top + _z(22)), lines[0], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, int(_z(21)), PaperBox.LIGHT if here else PaperBox.ACCENT)
		for i in range(1, lines.size()):
			b.draw_string(font, Vector2(0, top + _z(22 + 19 * i)), lines[i], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, int(_z(18)), Color.WHITE if here else PaperBox.TEXT))
	add_child(b)
	_spots.append([b, at, side / 2.0 if with_picture else 0.0])


## The middle of the picture lies on the place, names stay on the map.
func _place() -> void:
	for s in _spots:
		var b: Button = s[0]
		var at: Vector2 = s[1] * size - Vector2(b.size.x / 2.0, s[2])
		b.position = at.clamp(Vector2.ONE * _z(6), size - b.size - Vector2.ONE * _z(6)).round()
	_signs.size = size
	_update_marks()


# --- Teams -------------------------------------------------------------------------

## Where a team is on this map: { "area", "share" of the way out, "still", "back", "text" }, {} = not on it.
func _travel(team: int) -> Dictionary:
	var trip := GameState.team_trip(team)
	var name := GameState.team_name(team)
	var out := {}
	if not trip.is_empty():
		var share := GameState.way_done(trip)
		var left := GameState.way_left(trip)
		var key := "ui.trip.returning" if trip.home else "ui.trip.going" if trip.exp == null else "ui.trip.exploring"
		out = {"area": trip.area, "share": share, "still": share >= 1.0 and not trip.home, "back": trip.home,
			"text": Loc.t(key, {"team": name, "time": "%d:%02d" % [left / 60, left % 60], "map": trip.exp.map_number if trip.exp != null else 1})}
	elif GameState.is_recovering(team) and GameState.way_home_done(team) < 1.0:
		out = {"area": GameState.teams[team].recovery.get("area", ""), "share": 1.0 - GameState.way_home_done(team), "still": false, "back": true, "text": Loc.t("ui.trip.limping", {"team": name})}
	if out.is_empty() or DB.get_entry("areas", out.area).get("place", "land") != _place_id or not DB.get_entry("areas", out.area).has("map_at"):
		return {}
	return out


## Corners of the way from the town to an area.
func _line(area: String) -> Array:
	var a := DB.get_entry("areas", area)
	return [START[_place_id]] + (a.get("way", []) + [a.map_at]).map(func(p): return Vector2(p[0], p[1]))


func _on_line(line: Array, share: float) -> Vector2:
	var long := 0.0
	for i in line.size() - 1:
		long += (line[i + 1] * size - line[i] * size).length()
	var left := long * share
	for i in line.size() - 1:
		var part: float = (line[i + 1] * size - line[i] * size).length()
		if left <= part and part > 0.0:
			return (line[i] as Vector2).lerp(line[i + 1], left / part) * size
		left -= part
	return line[-1] * size


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_update_marks()


func _update_marks() -> void:
	for team in GameState.teams.size():
		var t := _travel(team)
		if t.is_empty():
			if _marks.has(team):
				_marks[team].queue_free()
				_marks.erase(team)
				queue_redraw()
			continue
		if not _marks.has(team):
			_marks[team] = _mark(team)
			queue_redraw()
		var mark: Control = _marks[team]
		if mark.get_meta("still", not t.still) != t.still:
			mark.set_meta("still", t.still)
			queue_redraw()
		if mark.get_meta("text", "") != t.text:
			mark.set_meta("text", t.text)
			var width := PaperBox.font().get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(_z(17))).x + _z(20)
			mark.size = Vector2(width, _z(FIGURE + 26))
			var n := mark.get_child_count()
			for i in n:
				mark.get_child(i).size = Vector2(_z(FIGURE), _z(FIGURE))
				mark.get_child(i).position = Vector2(width / 2.0 + (i - (n - 1) / 2.0) * _z(30) - _z(FIGURE) / 2.0, 0)
			mark.queue_redraw()
		# An exploring team stands beside the picture of its area, a walking one on the way.
		var at := _on_line(_line(t.area), t.share) - Vector2(mark.size.x / 2.0, _z(FIGURE))
		if t.still:
			at += Vector2(0, -_z(PICTURE * 0.5 + 24))
		else:
			at.y -= absf(sin(Time.get_ticks_msec() / 130.0)) * _z(3)
		mark.position = at.clamp(Vector2.ONE * _z(4), size - mark.size - Vector2.ONE * _z(4)).round()


func _mark(team: int) -> Control:
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in GameState.members(team):
		var f := FigureSprite.new()
		f.setup(c)
		f.feet = 0.0
		f.zoom = 1.35
		f.rim = PaperBox.LIGHT
		mark.add_child(f)
	mark.draw.connect(func():
		var flag := Rect2(0, _z(FIGURE - 3), mark.size.x, _z(28))
		mark.draw_style_box(StyleArt.make("leather", 0, TeamStage.color_of(team).darkened(0.25), true), flag)
		mark.draw_string(PaperBox.font(), flag.position + Vector2(0, _z(20)), mark.get_meta("text", ""), HORIZONTAL_ALIGNMENT_CENTER, flag.size.x, int(_z(17)), Color("#fff0c8")))
	_signs.add_child(mark)
	return mark

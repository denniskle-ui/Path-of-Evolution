class_name StyleArt
extends StyleBox
## A painted piece of the menu style (assets/ui/style, made by tools/menu_style.py) in any size: corners
## stay, edges and middle repeat mirrored. Paper and plain leather are white pictures, `tint` colours them.

const DIR := "res://assets/ui/style/"
## Pixels of a corner that are never repeated.
const CORNERS := {"sheet": 14, "strip": 8, "leather": 8, "leather_red": 8, "leather_brown": 8, "map": 12, "desk": 14}

## Size of one picture pixel in units of the window, three units of a page 540 wide. Main sets it.
static var unit := 2.67
static var _pictures := {}

var art := "sheet"
var tint := Color.WHITE
var shadow := false
## Wood below, the piece lies a little smaller on it: the ground of full pages.
var on_wood := false
var _picture: Texture2D
var _wood: Texture2D


static func make(piece: String, margin := 0.0, color := Color.WHITE, with_shadow := false) -> StyleArt:
	var s := StyleArt.new()
	s.art = piece
	s.tint = color
	s.shadow = with_shadow
	s._picture = picture(piece)
	s.set_content_margin_all(margin)
	return s


## The wooden table with the map on it.
static func table(margin: float) -> StyleArt:
	var s := make("map", margin)
	s.on_wood = true
	s._wood = picture("wood")
	return s


static func picture(piece: String) -> Texture2D:
	if not _pictures.has(piece):
		_pictures[piece] = load(DIR + piece + ".png")  # kept, or the drawing loses it
	return _pictures[piece]


## Fits the size of the pixels to a window.
static func fit(screen: Vector2) -> void:
	unit = 3.0 * (screen.y / 560.0 if screen.x > screen.y else screen.x / 540.0)


func _draw(item: RID, rect: Rect2) -> void:
	var r := Rect2(rect.position.round(), rect.size.round())
	if on_wood:
		_repeat(item, _wood, r, Rect2(Vector2.ZERO, _wood.get_size()), unit, Color.WHITE)
		r = r.grow(-2.0 * unit)
	var c: float = CORNERS.get(art, 0)
	var u := unit if c == 0 else minf(unit, minf(r.size.x, r.size.y) / (2.0 * c))
	var s := _picture.get_size()
	if c == 0:
		_repeat(item, _picture, r, Rect2(Vector2.ZERO, s), u, tint)
		return
	if shadow:
		_row(item, Rect2(r.position + Vector2(0, 1.3 * u), r.size), c, u, 2, Color(0.08, 0.04, 0.02, 0.38))
	for row in 3:
		_row(item, r, c, u, row, tint)


## Top, middle or bottom of the piece with both its corners.
func _row(item: RID, r: Rect2, c: float, u: float, row: int, color: Color) -> void:
	var s := _picture.get_size()
	var from: Array = [[0.0, c], [c, s.y - 2.0 * c], [s.y - c, c]][row]
	var to: Array = [[0.0, c * u], [c * u, r.size.y - 2.0 * c * u], [r.size.y - c * u, c * u]][row]
	if to[1] <= 0.0:
		return
	_repeat(item, _picture, Rect2(r.position + Vector2(0, to[0]), Vector2(c * u, to[1])), Rect2(0, from[0], c, from[1]), u, color)
	_repeat(item, _picture, Rect2(r.position + Vector2(c * u, to[0]), Vector2(r.size.x - 2.0 * c * u, to[1])), Rect2(c, from[0], s.x - 2.0 * c, from[1]), u, color)
	_repeat(item, _picture, Rect2(r.position + Vector2(r.size.x - c * u, to[0]), Vector2(c * u, to[1])), Rect2(s.x - c, from[0], c, from[1]), u, color)


## Fills `to` with the part `from` of the picture, every second one mirrored so that no seam shows.
static func _repeat(item: RID, pic: Texture2D, to: Rect2, from: Rect2, u: float, color: Color) -> void:
	var step := from.size * u
	for axis in 2:  # a whole number of parts where that takes only a little stretching
		var fitting := to.size[axis] / maxf(1.0, roundf(to.size[axis] / maxf(0.01, step[axis])))
		if absf(fitting / step[axis] - 1.0) < 0.3:
			step[axis] = fitting
	var y := 0
	while y * step.y < to.size.y - 0.01:
		var h := minf(step.y, to.size.y - y * step.y)
		var x := 0
		while x * step.x < to.size.x - 0.01:
			var w := minf(step.x, to.size.x - x * step.x)
			var part := Rect2(from.position, Vector2(w, h) / step * from.size)
			var at := Rect2(to.position + Vector2(x, y) * step, Vector2(w, h))
			if color.a == 1.0:  # a hair of overlap, or the ground shines through between two parts
				at.size += Vector2(0.5 if (x + 1) * step.x < to.size.x - 0.01 else 0.0, 0.5 if (y + 1) * step.y < to.size.y - 0.01 else 0.0)
			if x % 2 == 1:
				part.position.x = from.end.x - part.size.x
				at.size.x *= -1.0
			if y % 2 == 1:
				part.position.y = from.end.y - part.size.y
				at.size.y *= -1.0
			RenderingServer.canvas_item_add_texture_rect_region(item, at, pic.get_rid(), part, color)
			x += 1
		y += 1


# --- Single pictures -------------------------------------------------------------

## A whole piece stretched into a field, e.g. a round place for a thing or the seal.
static func stamp(ci: CanvasItem, piece: String, rect: Rect2, color := Color.WHITE) -> void:
	ci.draw_texture_rect(picture(piece), rect, false, color)


## Brass pins on the upper edge of a sheet, `at` = places from 0 (left) to 1 (right).
static func pin(sheet: Control, at: Array) -> void:
	sheet.draw.connect(func():
		var pic := picture("pin")
		for x: float in at:
			sheet.draw_texture_rect(pic, Rect2((Vector2(lerpf(5.0 * unit, sheet.size.x - 5.0 * unit, x), 3.0 * unit) - pic.get_size() * unit / 2.0).round(), pic.get_size() * unit), false))

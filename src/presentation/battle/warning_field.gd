extends RefCounted
## The light belongs to the whole attack area. Each corner of a diamond needs only
## two neighbours and their diagonal to know how far the light reaches inward.

enum Patch { FILL, EDGE_X, EDGE_Y, OUTER, INNER, SOURCE }
const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SIZE := 32
const RADIUS := 0.38

var origin := Vector2.ZERO
var age := 0.0

static var _atlas: CanvasTexture
static var _uv: Array[PackedVector2Array] = []


static func _static_init() -> void:
	# One small strip, shared by every shape and zoom. Filter only this light,
	# keeping the terrain and figures on their normal nearest-pixel sampling.
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.07, 0.15, 0.32, 0.62, 1.0])
	ramp.colors = PackedColorArray([Color("#ffac58", 0.20), Color("#fff9d6"), Color("#ffcf7e", 0.96),
		Color("#ffa555", 0.77), Color("#ff853f", 0.59), Color("#ff7533", 0.54)])
	var atlas := Image.create_empty(SIZE * Patch.size(), SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x, y) / (SIZE - 1)
			var d := minf(p.x, p.y)
			# Round the very tips of exposed corners, never expanding into cover.
			if maxf(p.x, p.y) < RADIUS:
				d = RADIUS - p.distance_to(Vector2.ONE * RADIUS)
			atlas.set_pixel(Patch.FILL * SIZE + x, y, ramp.sample(1.0))
			atlas.set_pixel(Patch.EDGE_X * SIZE + x, y, ramp.sample(p.x))
			atlas.set_pixel(Patch.EDGE_Y * SIZE + x, y, ramp.sample(p.y))
			atlas.set_pixel(Patch.OUTER * SIZE + x, y, ramp.sample(d) if d >= 0.0 else Color.TRANSPARENT)
			atlas.set_pixel(Patch.INNER * SIZE + x, y, ramp.sample(p.length()))
			var r := (p * 2.0 - Vector2.ONE).length()
			atlas.set_pixel(Patch.SOURCE * SIZE + x, y, Color(ramp.sample(r), 1.0 - smoothstep(0.3, 1.0, r)))
	_atlas = CanvasTexture.new()
	_atlas.diffuse_texture = ImageTexture.create_from_image(atlas)
	_atlas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for i in Patch.size():
		var rect := Rect2(i * SIZE + 0.5, 0.5, SIZE - 1, SIZE - 1)
		var a := rect.position / Vector2(atlas.get_size())
		var b := rect.end / Vector2(atlas.get_size())
		_uv.append(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]))


## Sample the same wave on both sides of each seam. Undo the 2:1 projection so
## the light travels equally fast along both ground axes.
func _light(p: Vector2, tint: Color) -> Color:
	var distance := ((p - origin) * Vector2(1, 2)).length()
	var wave := 0.5 + 0.5 * cos(distance * 0.067 - age * 3.4)
	return tint.lerp(Color.WHITE, wave * wave * wave)


func draw_source(canvas: CanvasItem, radius: float) -> void:
	var size := Vector2.ONE * radius * 2.0
	var src := Rect2(Patch.SOURCE * SIZE, 0, SIZE, SIZE)
	canvas.draw_texture_rect_region(_atlas, Rect2(-size * 0.5, size), src, _light(origin, Color(1.0, 0.88, 0.72, 0.83)))


## Top, right, bottom, left. A missing diagonal leaves a pocket of cover even
## when the two sides meet. A change in elevation also breaks the surface.
static func corners(cell: Vector2i, tiles: Variant, heights: Dictionary) -> PackedByteArray:
	var level: int = heights.get(cell, 0)
	var joined: Array[bool] = []
	for side in SIDES:
		var neighbour: Vector2i = cell + side
		joined.append(tiles.has(neighbour) and heights.get(neighbour, 0) == level)
	var patches := PackedByteArray()
	for i in 4:
		if joined[i] and joined[i - 1]:
			var diagonal: Vector2i = cell + SIDES[i] + SIDES[i - 1]
			patches.append(Patch.FILL if tiles.has(diagonal) and heights.get(diagonal, 0) == level else Patch.INNER)
		elif joined[i]:
			patches.append(Patch.EDGE_X)
		elif joined[i - 1]:
			patches.append(Patch.EDGE_Y)
		else:
			patches.append(Patch.OUTER)
	return patches


func draw(canvas: CanvasItem, poly: PackedVector2Array, cell: Vector2i, tiles: Variant, heights: Dictionary, tint: Color, pulse := false) -> void:
	# Float one map pixel above the surface. The next row of terrain would
	# otherwise cut little notches in the light along every shared edge.
	for i in 4:
		poly[i].y -= 1.0
	var center := (poly[0] + poly[2]) * 0.5
	var patches := corners(cell, tiles, heights)
	for i in 4:
		var a := (poly[i] + poly[(i + 1) % 4]) * 0.5
		var b := (poly[i] + poly[i - 1]) * 0.5
		var points := PackedVector2Array([poly[i], a, center, b])
		var uv := _uv[patches[i]]
		if pulse:
			var colors := PackedColorArray([_light(poly[i], tint), _light(a, tint), _light(center, tint), _light(b, tint)])
			canvas.draw_polygon(points, colors, uv, _atlas)
		else:
			canvas.draw_colored_polygon(points, tint, uv, _atlas)

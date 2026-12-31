class_name MiniMapArt
extends RefCounted
## Static trail in half-size field pixels. Rebuilt on a terrain change, never for a moving
## marker or a zoom. Only the current area's cutouts are kept between maps.

const SCALE := 0.5
const PATTERN := Vector2i(256, 192)

var texture: Texture2D
var fog: Texture2D
var origin: Vector2
var bounds: Rect2
var back: Color
var paths := {}  # map number -> trail in the same coordinates as the painted terrain
var _area := ""
var _pattern: Image
var _tiles := {}
var _sheets := {}


func bake(view: ExploreView) -> void:
	if _pattern == null or _area != view.area_id:
		_area = view.area_id
		_tiles.clear()
		_pattern = _scenery(view)

	var cells := view._cells.keys()
	cells.sort_custom(func(a, b): return a.x + a.y < b.x + b.y)
	var box := Rect2i(Vector2i(view._top(cells[0]) * SCALE), Vector2i.ONE)
	for c in cells:
		box = box.expand(Vector2i(view._top(c) * SCALE))
	bounds = Rect2(box)
	_trace(view)
	# Room for scenery around the party, even at the ends of the trail.
	box = box.grow_individual(144, 96, 224, 128)
	origin = Vector2(box.position)
	var image := Image.create_empty(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
	for y in range(-posmod(box.position.y, PATTERN.y), box.size.y, PATTERN.y):
		for x in range(-posmod(box.position.x, PATTERN.x), box.size.x, PATTERN.x):
			image.blit_rect(_pattern, Rect2i(Vector2i.ZERO, PATTERN), Vector2i(x, y))
	if view._terrain.surroundings.has("front"):
		_shore(view, image)

	var shade := Color("#0a1834")
	var mask := Image.create_empty(box.size.x / 4, box.size.y / 4, false, Image.FORMAT_RGBA8)
	mask.fill(Color(shade, 0.78))
	# Reuse the field's pictures, including cliffs, stairs, bridges and mirrored objects.
	for c in cells:
		if not view._pictures.has(c):
			view._make_cell(c)
		for p in view._pictures[c]:
			_stamp(image, p, origin)
		_stamp(image, view._objects[c], origin)
		var m := Vector2i((view._top(c) * SCALE - origin) / 4.0)
		mask.fill_rect(Rect2i(m - Vector2i.ONE, Vector2i(3, 2)), Color(shade, 0.05))
	# Downsample the footprint of the playable cells to feather the shore and treeline.
	mask.resize(box.size.x / 24, box.size.y / 24, Image.INTERPOLATE_TRILINEAR)
	fog = ImageTexture.create_from_image(mask)
	image.adjust_bcs(1.03, 1.04, 0.74)
	image.generate_mipmaps()
	texture = ImageTexture.create_from_image(image)
	_sheets.clear()


## Keep the joins between maps and soften the turns of the one-cell-wide trail.
func _trace(view: ExploreView) -> void:
	paths.clear()
	var prev := Vector2.ZERO
	for s in view.segments:
		var line := PackedVector2Array()
		if not paths.is_empty():
			line.append(prev)
		for c in s.path:
			line.append(view._top(c) * SCALE)
		prev = line[-1]
		var smooth := PackedVector2Array([line[0]])
		for i in range(1, line.size() - 1):
			smooth.append((line[i - 1] + 2 * line[i] + line[i + 1]) * 0.25)
		smooth.append(prev)
		paths[s.n] = smooth


## A repeating surround, anchored in world space so it stays put as segments change.
func _scenery(view: ExploreView) -> Image:
	back = Color(view._terrain.get("minimap", {}).get("back", "#132925"))
	var image := Image.create_empty(PATTERN.x, PATTERN.y, false, Image.FORMAT_RGBA8)
	image.fill(back)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(view.area_id)
	var surroundings: Dictionary = view._terrain.surroundings
	for y in range(0, PATTERN.y + 4, 4):
		for x in range(y * 2 % 16, PATTERN.x + 8, 16):
			var tile := BattleMap.pick(rng, surroundings.tiles)
			_stamp(image, view._item_picture(view._terrain.tiles, tile, Vector2(x, y) / SCALE), Vector2.ZERO)
	# Repeat a fringe of trees across the seams.
	for y in range(0, PATTERN.y + 64, 16):
		for x in range(-32, PATTERN.x + 32, 16):
			rng.seed = hash(Vector2i(posmod(x, PATTERN.x), posmod(y, PATTERN.y)))
			var p := Vector2(x + rng.randi_range(-7, 7), y + rng.randi_range(-7, 7))
			var item := BattleMap.pick(rng, surroundings.trees)
			_stamp(image, view._item_picture(view._terrain.deco, item, p / SCALE, 0, rng.randf() < 0.5), Vector2.ZERO)
	image.adjust_bcs(0.62, 1.0, 0.84)
	return image


## The nearest bank is followed by bands of sea or lava, as defined by the area.
func _shore(view: ExploreView, image: Image) -> void:
	var front := {}
	for c in view._cells:
		var p := Vector2i(view._iso(c) * SCALE)
		front[p.x] = maxi(p.y, front.get(p.x, p.y))
	var bands: Array = view._terrain.surroundings.front
	var rng := RandomNumberGenerator.new()
	for x in front:
		for i in 16:
			var at := Vector2(x, front[x] + (i + 1) * 8)
			rng.seed = hash(at)
			var row: Array = bands[-1]
			for band in bands:
				if i < band[0]:
					row = band
					break
			var item := BattleMap.pick(rng, row[1])
			var sheet: Dictionary = view._terrain.tiles if view._terrain.tiles.items.has(item) else view._terrain.cliffs
			_stamp(image, view._item_picture(sheet, item, at / SCALE), origin)


func _stamp(image: Image, pic: Array, offset: Vector2) -> void:
	if pic.is_empty():
		return
	var tex: Texture2D = pic[0]
	var rect: Rect2 = pic[1]
	var src := Rect2i(pic[2])
	var key := [tex, src, rect.size.x < 0]
	if not _tiles.has(key):
		if not _sheets.has(tex):
			var sheet := tex.get_image()
			if sheet.is_compressed():
				sheet.decompress()
			sheet.convert(Image.FORMAT_RGBA8)
			_sheets[tex] = sheet
		var part: Image = _sheets[tex].get_region(src)
		part.resize(roundi(src.size.x * SCALE), roundi(src.size.y * SCALE), Image.INTERPOLATE_BILINEAR)
		if rect.size.x < 0:
			part.flip_x()
		_tiles[key] = part
	var tile: Image = _tiles[key]
	image.blend_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), Vector2i((rect.position * SCALE - offset).round()))

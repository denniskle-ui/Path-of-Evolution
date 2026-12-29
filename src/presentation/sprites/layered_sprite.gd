class_name LayeredSprite
extends Control
## Draws a stacked LPC character (see Appearance) and offers a static helper so
## BattleView can draw the same layers. Sheets: 9 columns x 4 rows of 64x64 frames,
## rows = up, left, down, right; column 0 = standing, 1-8 = walk cycle.

const FRAME := 64
const DIR_UP := 0
const DIR_LEFT := 1
const DIR_DOWN := 2
const DIR_RIGHT := 3
const PATH := "res://assets/sprites/lpc/%s.png"
const ANIM_PATH := "res://assets/sprites/lpc/%s/%s.png"
const BIG := 128
## Action animations (128px cells, figure centred): frame counts as imported by tools/lpc_import.py.
const ANIM_FRAMES := {"slash": 6, "thrust": 8, "shoot": 13, "spellcast": 7, "hurt": 6}
## Frame at which the hit / release happens (projectile leaves, blade connects).
const ANIM_HIT_FRAME := {"slash": 3, "thrust": 4, "shoot": 8, "spellcast": 4, "hurt": 5}

static var _cache: Dictionary = {}

var layers: Array = []
var direction := DIR_DOWN
## Part of the 64x64 frame to show (crops empty space around the figure).
var crop := Rect2(12, 8, 40, 56)


static func texture(id: String) -> Texture2D:
	if not _cache.has(id):
		var layer: Dictionary = DB.get_entry("sprite_layers", id)
		var path: String = layer.get("file", PATH % id)
		_cache[id] = load(path) if ResourceLoader.exists(path) else null
		if _cache[id] != null and layer.has("recolor"):  # stand-in figures share a sheet in other colours
			_cache[id] = SpriteRecolor.texture(path, _cache[id], layer.get("color_groups", {}), layer.recolor)
	return _cache[id]


static func anim_texture(id: String, anim: String) -> Texture2D:
	var key := anim + "/" + id
	if not _cache.has(key):
		var path := ANIM_PATH % [anim, id]
		_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _cache[key]


## Draws one frame of an action animation. `dest` is the 64x64 frame rectangle used for walking;
## the 128px action cells are drawn around it. Layers without that animation show their standing pose.
static func draw_layers_anim(ci: CanvasItem, ids: Array, dest: Rect2, dir: int, anim: String, frame: int, modulate: Color = Color.WHITE) -> void:
	var big := Rect2(dest.position - dest.size / 2, dest.size * 2)
	for id in ids:
		var tex := anim_texture(id, anim)
		if tex:
			ci.draw_texture_rect_region(tex, big, Rect2(frame * BIG, dir * BIG, BIG, BIG), modulate)
		else:
			var walk := texture(id)
			if walk:
				ci.draw_texture_rect_region(walk, dest, Rect2(0, dir * FRAME, FRAME, FRAME), modulate)


static func draw_layers(ci: CanvasItem, ids: Array, dest: Rect2, dir: int, frame: int, src_crop: Rect2 = Rect2(0, 0, FRAME, FRAME), modulate: Color = Color.WHITE) -> void:
	var src := Rect2(frame * FRAME + src_crop.position.x, dir * FRAME + src_crop.position.y, src_crop.size.x, src_crop.size.y)
	for id in ids:
		var tex := texture(id)
		if tex:
			ci.draw_texture_rect_region(tex, dest, src, modulate)


func set_layers(ids: Array, dir: int = DIR_DOWN) -> void:
	layers = ids
	direction = dir
	queue_redraw()


func _draw() -> void:
	var s := minf(size.x / crop.size.x, size.y / crop.size.y)
	var dest_size := crop.size * s
	draw_layers(self, layers, Rect2((size - dest_size) / 2, dest_size), direction, 0, crop)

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

static var _cache: Dictionary = {}

var layers: Array = []
var direction := DIR_DOWN
## Part of the 64x64 frame to show (crops empty space around the figure).
var crop := Rect2(12, 8, 40, 56)


static func texture(id: String) -> Texture2D:
	if not _cache.has(id):
		var path: String = DB.get_entry("sprite_layers", id).get("file", PATH % id)
		_cache[id] = load(path) if ResourceLoader.exists(path) else null
	return _cache[id]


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

class_name PortraitMedal
extends Control
## Round picture of the person somebody talks to, a little larger than the window's edge.

const SIZE := 84.0

var _picture: Texture2D


func setup(keeper: String) -> void:
	_picture = load("res://assets/town/keepers/%s_portrait.png" % keeper)
	custom_minimum_size = Vector2.ONE * SIZE
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size / 2.0
	draw_circle(c, 42, PaperBox.EDGE)
	draw_circle(c, 39, PaperBox.PAPER)
	draw_circle(c, 36, Color("#c9b27a"))
	# The picture row by row, cut to the circle in its own pixels (each two units large).
	var w := _picture.get_width()
	for y in _picture.get_height():
		var dy := (y + 0.5) * 2.0 - 46.0
		if absf(dy) >= 36.0:
			continue
		var half := sqrt(36.0 * 36.0 - dy * dy)
		var from := maxf(0.0, ceilf(w / 2.0 - half / 2.0))
		var to := minf(w, floorf(w / 2.0 + half / 2.0))
		draw_texture_rect_region(_picture, Rect2(c.x - w + from * 2.0, c.y + dy - 1.0, (to - from) * 2.0, 2.0), Rect2(from, y, to - from, 1))

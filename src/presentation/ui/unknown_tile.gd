class_name UnknownTile
extends Control
## A black tile with a question mark: something more is possible here, and nothing else is told.


static func make(side: float) -> UnknownTile:
	var t := UnknownTile.new()
	t.custom_minimum_size = Vector2(side, side)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _draw() -> void:
	var u := maxf(1.0, roundf(size.x / 18.0))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#5a3a22"))
	draw_rect(Rect2(Vector2.ZERO, size).grow(-u), Color("#17131c"))
	var px := int(size.y * 0.7)
	draw_string(PaperBox.font(), Vector2(0, size.y * 0.5 + px * 0.32), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, px, PaperBox.GOLD)

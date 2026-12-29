class_name PaperBox
extends StyleBox
## Light paper with a stepped pixel outline: the windows for talking and trading.

const PAPER := Color("#fbf3df")
const LINE := Color("#e0c896")
const EDGE := Color("#5a3a22")
const TEXT := Color("#4a2f1c")
const SOFT := Color("#8a6a48")
const ACCENT := Color("#8c3b2a")
const GOLD := Color("#e8b53a")
const CARD := Color("#f1e2bf")


static func make(margin: float = 12.0) -> PaperBox:
	var b := PaperBox.new()
	b.set_content_margin_all(margin)
	return b


func _draw(item: RID, rect: Rect2) -> void:
	var r := Rect2(rect.position.round(), rect.size.round())
	RenderingServer.canvas_item_add_rect(item, Rect2(r.position + Vector2(2, 0), r.size - Vector2(4, 0)), EDGE)
	RenderingServer.canvas_item_add_rect(item, Rect2(r.position + Vector2(0, 2), r.size - Vector2(0, 4)), EDGE)
	RenderingServer.canvas_item_add_rect(item, r.grow(-2), PAPER)
	RenderingServer.canvas_item_add_rect(item, r.grow(-4), LINE)
	RenderingServer.canvas_item_add_rect(item, r.grow(-6), PAPER)


static func font() -> Font:
	return preload("res://assets/fonts/jersey15.woff2")


static func label(text: String, font_size: int, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", -2)
	return l


## Flat button of one color, darker while pressed.
static func style_button(b: Button, color: Color, font_size: int, text_color: Color = TEXT) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color.darkened(0.12) if state == "pressed" else color
		if state == "focus":
			sb.draw_center = false
		sb.set_content_margin_all(4)
		b.add_theme_stylebox_override(state, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, text_color)
	b.add_theme_color_override("font_disabled_color", Color(text_color, 0.45))
	b.add_theme_font_override("font", font())
	b.add_theme_font_size_override("font_size", font_size)

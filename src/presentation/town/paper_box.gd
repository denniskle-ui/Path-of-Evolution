class_name PaperBox
extends StyleBox
## Light paper with a stepped pixel outline: the windows for talking and trading.

const PAPER := Color("#fbf3df")
## Darker ground of full pages, so the light cards on it stand out.
const DESK := Color("#dcc18c")
const LINE := Color("#e0c896")
## Outline of cards and buttons.
const RIM := Color("#8a5f36")
const EDGE := Color("#5a3a22")
const TEXT := Color("#4a2f1c")
const SOFT := Color("#75532f")
const ACCENT := Color("#8c3b2a")
const GOLD := Color("#e8b53a")
const CARD := Color("#fdf3da")
## Line around figures on dark ground.
const LIGHT := Color("#ffe9b8")

var fill := PAPER


static func make(margin: float = 12.0, ground := PAPER) -> PaperBox:
	var b := PaperBox.new()
	b.fill = ground
	b.set_content_margin_all(margin)
	return b


func _draw(item: RID, rect: Rect2) -> void:
	var r := Rect2(rect.position.round(), rect.size.round())
	RenderingServer.canvas_item_add_rect(item, Rect2(r.position + Vector2(2, 0), r.size - Vector2(4, 0)), EDGE)
	RenderingServer.canvas_item_add_rect(item, Rect2(r.position + Vector2(0, 2), r.size - Vector2(0, 4)), EDGE)
	RenderingServer.canvas_item_add_rect(item, r.grow(-2), fill.lightened(0.4))
	RenderingServer.canvas_item_add_rect(item, r.grow(-4), LINE if fill == PAPER else fill.darkened(0.16))
	RenderingServer.canvas_item_add_rect(item, r.grow(-6), fill)


static func font() -> Font:
	var f: Font = preload("res://assets/fonts/jersey15.woff2")
	if f.fallbacks.is_empty():
		f.fallbacks = [preload("res://assets/fonts/signs.ttf")]  # arrows and ticks, which the web has no other font for
	return f


## A light card with a dark outline and a heavier lower edge; `line` = width of the outline.
static func card(color: Color, margin: float, line := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = RIM
	sb.set_border_width_all(line)
	sb.border_width_bottom = line * 2
	sb.set_content_margin_all(margin + line)
	return sb


static func label(text: String, font_size: int, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", -2)
	return l


## Button of one colour with an outline, darker while pressed; on plain paper it has none.
static func style_button(b: Button, color: Color, font_size: int, text_color: Color = TEXT) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color.darkened(0.12) if state == "pressed" else color
		if color != PAPER:
			sb.border_color = EDGE if color == GOLD else RIM
			sb.set_border_width_all(maxi(1, roundi(font_size / 11.0)))
			sb.border_width_bottom *= 1 if state == "pressed" else 2
		if state == "focus":
			sb.draw_center = false
			sb.set_border_width_all(0)
		sb.set_content_margin_all(4)
		b.add_theme_stylebox_override(state, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, text_color)
	b.add_theme_color_override("font_disabled_color", Color(text_color, 0.45))
	b.add_theme_font_override("font", font())
	b.add_theme_font_size_override("font_size", font_size)

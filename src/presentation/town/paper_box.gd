class_name PaperBox
extends RefCounted
## Colours, fonts and boxes of the menu style: sheets of paper, leather and wood (StyleArt).

const PAPER := Color("#f4e8c8")
## Darker ground of windows, so the light cards on it stand out.
const DESK := Color("#dcc18c")
const LINE := Color("#e0c896")
## Outline of cards and buttons.
const RIM := Color("#8a5f36")
const EDGE := Color("#3b2616")
const TEXT := Color("#3a2616")
const SOFT := Color("#664e33")
const ACCENT := Color("#7a2117")
## Asks for a button or field that stands out; as a button it is red leather.
const GOLD := Color("#e8b53a")
## As a button: brown leather, for the open part of a page.
const LEATHER := Color("#4c2f1d")
const CARD := Color("#f8eed4")
## Ordinary buttons, a little darker than the sheets they lie on.
const BUTTON := Color("#e3cf9c")
## Line around figures on dark ground, writing on leather.
const LIGHT := Color("#ffe9b8")


static func make(margin: float = 12.0, ground := PAPER) -> StyleArt:
	if ground == DESK:
		return StyleArt.make("desk", margin)
	return StyleArt.make("sheet", margin, ground, true)


static func font() -> Font:
	return _with_signs(preload("res://assets/fonts/alegreya.woff2"))


## Small capitals for headings and buttons.
static func title_font() -> Font:
	return _with_signs(preload("res://assets/fonts/alegreya_sc.woff2"))


static func _with_signs(f: Font) -> Font:
	if f.fallbacks.is_empty():
		f.fallbacks = [preload("res://assets/fonts/signs.ttf")]  # arrows and ticks, which the web has no other font for
	return f


## A light sheet, `margin` from its outline; `line` = width of the outline.
static func card(color: Color, margin: float, line := 2) -> StyleArt:
	var s := StyleArt.make("strip", margin + line, color, true)
	s.content_margin_left += StyleArt.unit
	s.content_margin_right += StyleArt.unit
	return s


static func label(text: String, font_size: int, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", -2)
	return l


## Button of paper in one colour, darker while pressed. GOLD gives red leather with light writing, on
## plain paper (PAPER) or without a colour it has no edge.
static func style_button(b: Button, color: Color, font_size: int, text_color: Color = TEXT) -> void:
	var plain := color == PAPER or color.a == 0.0
	var strong := color == GOLD or color == LEATHER
	if strong:
		text_color = LIGHT
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb: StyleBox
		var shade := Color(0.86, 0.86, 0.86) if state == "pressed" else Color.WHITE
		if state == "focus" or color.a == 0.0:
			sb = StyleBoxEmpty.new()
		elif plain:
			sb = StyleBoxFlat.new()
			sb.bg_color = color * shade
		else:
			sb = StyleArt.make("leather_red" if color == GOLD else "leather_brown" if strong else "strip", 0, shade if strong else color * shade, state != "pressed")
		sb.set_content_margin_all(maxf(4, font_size * 0.28))
		if not plain:
			for side in [SIDE_LEFT, SIDE_RIGHT]:
				sb.set_content_margin(side, maxf(4, font_size * 0.28) + StyleArt.unit * 1.5)
		b.add_theme_stylebox_override(state, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, text_color)
	b.add_theme_color_override("font_disabled_color", Color(text_color, 0.5))
	b.add_theme_font_override("font", font() if plain else title_font())
	b.add_theme_font_size_override("font_size", font_size)

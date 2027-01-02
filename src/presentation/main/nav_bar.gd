class_name NavBar
extends HBoxContainer
## The five areas of the game in a bar at the bottom, big enough for a thumb.

signal chosen(page: String)

const PAGES := ["town", "hunt", "team", "inventory", "archive"]
var page := "town":
	set(value):
		page = value
		for id in _buttons:
			_color(id)
var _buttons := {}
var _out := 0




func _ready() -> void:
	add_theme_constant_override("separation", 0)
	for id in PAGES:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): chosen.emit(id))
		b.draw.connect(_draw_button.bind(b, id))
		b.tooltip_text = Loc.t("ui.nav." + id)
		PaperBox.style_button(b, Color(0, 0, 0, 0), 8)
		add_child(b)
		_buttons[id] = b


## Height for a screen of this size.
static func height(screen: Vector2) -> float:
	return clampf(screen.x * 0.185, 44, 84) if screen.y > screen.x else 38.0


## The bar: a strip of paper on the wood, the seal of the open page stands out above it.
func _draw() -> void:
	draw_style_box(StyleArt.make("wood"), Rect2(Vector2.ZERO, size))
	var top := 0.0 if _beside() else size.y * 0.14
	draw_style_box(StyleArt.make("sheet", 0, Color("#efe0b8"), true), Rect2(size.x * 0.012, top + size.y * 0.02, size.x * 0.976, size.y * 0.94 - top))


## Lying screens: the names stand beside the pictures.
func _beside() -> bool:
	return size.x > size.y * 8.0


func _color(id: String) -> void:
	_buttons[id].queue_redraw()


## The number of teams out hunting stands at the picture of the hunt.
func _process(_delta: float) -> void:
	if GameState.trips.size() != _out:
		_out = GameState.trips.size()
		_buttons["hunt"].queue_redraw()


func _draw_button(b: Button, id: String) -> void:
	var on := id == page
	var beside := _beside()
	var px := int(b.size.y * (0.42 if beside else 0.2))
	var side := b.size.y * (0.74 if beside else 0.44)
	var name := Loc.t("ui.nav." + id)
	var font := PaperBox.title_font() if beside else PaperBox.font()
	var text := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var mid := Vector2((b.size.x - side * 0.62 - 4 - text) / 2.0, b.size.y * 0.5) if beside else Vector2(b.size.x / 2.0, b.size.y * (0.35 if on else 0.47))
	if on:
		var seal := b.size.y * (0.94 if beside else 0.68)
		StyleArt.stamp(b, "seal", Rect2(mid - Vector2.ONE * seal / 2.0, Vector2.ONE * seal))
	var pic := StyleArt.picture("nav_%s%s" % [id, "_on" if on else ""])
	var sz := pic.get_size() * side / maxf(pic.get_width(), pic.get_height())
	b.draw_texture_rect(pic, Rect2((mid - sz / 2.0).round(), sz), false)
	b.draw_string(font, Vector2(mid.x + side * 0.62 + 4, b.size.y * 0.5 + px * 0.33) if beside else Vector2(0, b.size.y * 0.89), name,
		HORIZONTAL_ALIGNMENT_LEFT if beside else HORIZONTAL_ALIGNMENT_CENTER, -1 if beside else b.size.x, px, PaperBox.ACCENT if on else PaperBox.TEXT)
	if id == "hunt" and _out > 0:
		var r := side * 0.3
		var spot := mid + Vector2(-side * 0.62 if beside else side * 0.66, -side * 0.3)
		b.draw_circle(spot, r + maxf(1.0, r * 0.15), PaperBox.EDGE)
		b.draw_circle(spot, r, Color("#4f8a34"))
		b.draw_string(PaperBox.font(), spot + Vector2(-r, r * 0.55), str(_out), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 1.6), Color.WHITE)

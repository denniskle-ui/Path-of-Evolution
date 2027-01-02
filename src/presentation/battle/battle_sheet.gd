class_name BattleSheet
extends Control
## A sheet of paper over the fight: the rare functions behind the seal, or a page of lines (log, loot).
## Tapping beside it closes it.

signal chosen(id: String)

const WIDTH := 266.0
const ROW := 46.0

var _box: PanelContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box = PanelContainer.new()
	_box.add_theme_stylebox_override("panel", StyleArt.make("sheet", 10, PaperBox.PAPER))
	add_child(_box)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		accept_event()
		queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))


## `rows`: [id, title, explanation]; `corner` = where the lower right corner of the sheet goes.
func show_menu(rows: Array, corner: Vector2) -> void:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	_box.add_child(list)
	for row in rows:
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(WIDTH - 20, ROW)
		b.draw.connect(func():
			BattleBar.draw_icon(b, row[0], Vector2(22, ROW / 2))
			b.draw_string(PaperBox.font(), Vector2(50, 20), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, PaperBox.ACCENT)
			b.draw_string(PaperBox.font(), Vector2(50, 36), row[2], HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 72, 15, PaperBox.TEXT))
		b.pressed.connect(func():
			queue_free()
			chosen.emit(row[0]))
		list.add_child(b)
	_box.size = Vector2(WIDTH, rows.size() * ROW + 20)
	_box.position = (corner - _box.size).max(Vector2(4, 4)).round()


## `page` shows its lines on dark ground. It stays with whoever lent it.
func show_page(title: String, page: RichTextLabel, room: Rect2) -> void:
	var list := VBoxContainer.new()
	_box.add_child(list)
	list.add_child(PaperBox.label(title, 21, PaperBox.ACCENT))
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(page)
	tree_exiting.connect(func(): list.remove_child(page))
	_box.size = room.size
	_box.position = room.position


## A page for show_page.
static func new_page() -> RichTextLabel:
	var page := RichTextLabel.new()
	page.bbcode_enabled = true
	page.scroll_following = true
	page.add_theme_font_override("normal_font", PaperBox.font())
	page.add_theme_font_override("bold_font", PaperBox.font())
	page.add_theme_font_size_override("normal_font_size", 16)
	page.add_theme_font_size_override("bold_font_size", 16)
	page.add_theme_stylebox_override("normal", dark(6))
	return page


static func dark(margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#2e2019", 0.96)
	box.border_color = PaperBox.RIM
	box.set_border_width_all(1)
	box.set_content_margin_all(margin + 1)
	box.set_corner_radius_all(2)
	return box

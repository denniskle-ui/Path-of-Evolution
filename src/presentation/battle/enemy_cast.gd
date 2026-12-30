class_name EnemyCast
extends RefCounted
## The enemy's announced skill. Only a fixed area supplied by the simulator can put a
## hero in danger. Other casts (e.g. the Goblin King's feast) just get the cast bar.

const GOLD := Color("#ffd688")
const SAFE := Color("#75ead5")
const INK := Color("#111627")
const WIDTH := 198
const MIN_WIDTH := 150
const HEIGHT := 24

var uid := -1
var skill := ""
var tiles := {}  # Vector2i -> true
var progress := 0.0
var result := ""
var _start := 0.0
var _remaining := 0.0


func start(caster: int, title: String, timeline: Array) -> void:
	uid = caster
	skill = title
	progress = 0.0
	tiles.clear()
	result = ""
	_start = timeline[0].at if not timeline.is_empty() else 0.0


## Combat time advances by turns. The caster's next turn can move when stunned.
func advance(timeline: Array) -> void:
	if uid < 0:
		return
	for entry in timeline:
		if entry.get("uid", -1) == uid and entry.at > _start:
			progress = clampf((timeline[0].at - _start) / (entry.at - _start), 0.0, 1.0)
			return


func finish(message := "") -> void:
	uid = -1
	tiles.clear()
	result = message
	_remaining = 1.0


## Keep the outcome legible even at 4x playback.
func tick(delta: float) -> void:
	if result != "":
		_remaining -= delta
		if _remaining <= 0.0:
			result = ""


func visible() -> bool:
	return uid >= 0 or result != ""


## The same mark on the field and the portrait, even when the sprite is hidden.
static func badge(canvas: CanvasItem, center: Vector2, danger: bool, scale: float) -> void:
	var shape := PackedVector2Array([Vector2(0, -7), Vector2(7, 5), Vector2(-7, 5)]) if danger else PackedVector2Array([
		Vector2(-6, -5), Vector2(6, -5), Vector2(6, 1), Vector2(0, 7), Vector2(-6, 1)])
	var points := PackedVector2Array()
	for p in shape:
		points.append(center + p * scale)
	canvas.draw_colored_polygon(points, GOLD if danger else SAFE)
	points.append(points[0])
	canvas.draw_polyline(points, INK, 1.25 * scale)
	if danger:
		canvas.draw_rect(Rect2(center + Vector2(-1, -3) * scale, Vector2(2, 4) * scale), INK)
		canvas.draw_rect(Rect2(center + Vector2(-1, 2) * scale, Vector2(2, 2) * scale), INK)
	else:
		canvas.draw_polyline(PackedVector2Array([center + Vector2(-3, 0) * scale, center + Vector2(-1, 2) * scale,
			center + Vector2(3, -2) * scale]), INK, 1.6 * scale)


func draw_bar(canvas: Control, bounds: Rect2, exposed: int) -> void:
	var w := minf(WIDTH, bounds.size.x)
	var p := Vector2(bounds.get_center().x - w / 2.0, bounds.position.y).round()
	var caption := result
	if not tiles.is_empty():
		caption = Loc.t("battle.in_danger", {"n": exposed}) if exposed else Loc.t("battle.safe")
	var color := SAFE if result != "" or (not tiles.is_empty() and exposed == 0) else GOLD
	var font := canvas.get_theme_default_font()
	var right := ceilf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x)
	var title_width := w - right - 16
	var font_size := 10
	while font_size > 8 and font.get_string_size(skill, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > title_width:
		font_size -= 1
	var box := Rect2(p, Vector2(w, HEIGHT))
	canvas.draw_rect(box, Color(INK, 0.95))
	canvas.draw_rect(box, Color(color, 0.7), false, 1.0)
	canvas.draw_string(font, p + Vector2(6, 13), skill, HORIZONTAL_ALIGNMENT_LEFT, title_width, font_size)
	if caption != "":
		canvas.draw_string(font, p + Vector2(w - right - 6, 13), caption, HORIZONTAL_ALIGNMENT_LEFT, right, 9, color)
	var bar := Rect2(p + Vector2(6, 17), Vector2(w - 12, 3))
	canvas.draw_rect(bar, Color("#44495a"))
	bar.size.x = roundf(bar.size.x * (progress if uid >= 0 else 1.0))
	canvas.draw_rect(bar, color)

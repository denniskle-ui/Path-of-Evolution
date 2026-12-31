class_name UnitColumn
extends Control
## One side's units next to the battlefield: portrait, HP bar, status dots; monsters also show their
## element as a corner mark. The acting unit is framed yellow, one that winds up orange, fallen ones
## are dimmed. Only reads BattleView. Tapping a card emits `tapped`.

signal tapped(uid: int)

const WIDTH := 30.0
const CARD := 38.0
const HP_COLORS := [Color("#e0483a"), Color("#e8b83a"), Color("#5cc85c")]

var view: BattleView
var team := "a"
var selected := -1


func _ready() -> void:
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(_delta: float) -> void:
	queue_redraw()


func _uids() -> Array:
	return view.column_uids(team)


## Card rectangle; cards shrink when a big team needs more height than there is.
func _card(i: int, count: int) -> Rect2:
	var k := minf(1.0, size.y / (count * CARD))
	var w := WIDTH * k
	return Rect2((size.x - w) / 2.0, i * CARD * k, w, CARD * k)


func _draw() -> void:
	var uids := _uids()
	var numbers := UnitIcon.numbers(view, uids)
	for i in uids.size():
		var u: Dictionary = view.units[uids[i]]
		var card := _card(i, uids.size())
		var k := card.size.x / WIDTH
		var icon := Rect2(card.position + Vector2(2, 1) * k, Vector2(26, 26) * k)
		var frame := Color(0, 0, 0, 0.8)
		if u.alive and u.casting != "":
			frame = BattleView.CAST_COLOR
		elif u.alive and uids[i] == view.actor_uid:
			frame = BattleView.ACTOR_COLOR
		elif uids[i] == selected:
			frame = Color.WHITE
		UnitIcon.draw(self, view, u, icon, frame, 1.0 if frame.a < 1.0 else 2.0)
		if numbers.has(uids[i]):
			UnitIcon.badge(self, icon, numbers[uids[i]])
		if UnitIcon.ELEMENT_COLORS.has(u.element):
			var dot := icon.position + Vector2(4, 4) * k
			draw_circle(dot, 3.5 * k, Color.BLACK)
			draw_circle(dot, 2.5 * k, UnitIcon.ELEMENT_COLORS[u.element])
		if team == "a" and u.alive and not view.cast.tiles.is_empty():
			EnemyCast.badge(self, icon.position + Vector2(22, 5) * k, view.in_danger(u), 0.85 * k)
		var frac := clampf(float(u.hp) / u.max_hp, 0.0, 1.0)
		var bar := Rect2(icon.position.x, icon.end.y + 1, icon.size.x, 4 * k)
		draw_rect(bar, Color.BLACK)
		view.draw_hp(self, u, bar.grow(-0.5), HP_COLORS[0 if frac < 0.3 else (1 if frac < 0.6 else 2)])
		if u.alive:
			for s in u.statuses.size():
				draw_rect(Rect2(icon.position.x + s * 5 * k, icon.end.y + 6 * k, 4 * k, 3 * k),
					BattleView.STATUS_COLORS.get(u.statuses[s], Color.WHITE))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var uids := _uids()
		for i in uids.size():
			if _card(i, uids.size()).has_point(event.position):
				tapped.emit(uids[i])
				return
		tapped.emit(-1)

class_name BattleView
extends Control
## Draws the tile battlefield and replays BattleLog events one by one.
## Placeholder graphics: coloured squares with a letter, HP bars, highlighted range/area tiles.

const TILE := 24
const TEAM_COLORS := {"a": Color("#7fb2ff"), "b": Color("#ff7f7f")}

var grid_w := 10
var grid_h := 7
## uid -> { name, label, color, team, pos, hp, max_hp, alive }
var units: Dictionary = {}
var highlight: Array = []
var highlight_color := Color(1, 0.6, 0.2, 0.45)
var actor_uid := -1
## [{ pos: Vector2i, text, color, ttl }]
var floaters: Array = []


func _ready() -> void:
	custom_minimum_size = Vector2(grid_w * TILE, grid_h * TILE)


func setup(start_event: Dictionary) -> void:
	grid_w = int(start_event.get("width", 10))
	grid_h = int(start_event.get("height", 7))
	custom_minimum_size = Vector2(grid_w * TILE, grid_h * TILE)
	units.clear()
	for u in start_event.units:
		units[u.uid] = {"name": u.name, "label": u.label, "color": Color(u.color), "team": u.team,
			"pos": u.pos, "hp": u.hp, "max_hp": u.max_hp, "alive": true, "sprite": u.get("sprite", []),
			"dir": LayeredSprite.DIR_RIGHT if u.team == "a" else LayeredSprite.DIR_LEFT, "walk": 0.0}
	highlight = []
	floaters = []
	actor_uid = -1
	queue_redraw()


## Applies one log event to the view. Returns the pause (seconds) before the next event.
func apply_event(e: Dictionary) -> float:
	match e.type:
		"move":
			var mu: Dictionary = units[e.uid]
			var d: Vector2i = e.to - e.from
			if absi(d.x) >= absi(d.y):
				mu.dir = LayeredSprite.DIR_RIGHT if d.x > 0 else LayeredSprite.DIR_LEFT
			else:
				mu.dir = LayeredSprite.DIR_DOWN if d.y > 0 else LayeredSprite.DIR_UP
			mu.walk = 0.35
			mu.pos = e.to
			actor_uid = e.uid
			highlight = []
			queue_redraw()
			return 0.25
		"action":
			actor_uid = e.uid
			var au: Dictionary = units[e.uid]
			var t: Vector2i = e.target
			if t != au.pos:
				var dd: Vector2i = t - au.pos
				if absi(dd.x) >= absi(dd.y):
					au.dir = LayeredSprite.DIR_RIGHT if dd.x > 0 else LayeredSprite.DIR_LEFT
				else:
					au.dir = LayeredSprite.DIR_DOWN if dd.y > 0 else LayeredSprite.DIR_UP
			highlight = e.tiles
			highlight_color = Color(1, 0.55, 0.15, 0.5) if e.get("element", "") == "fire" else Color(1, 1, 0.6, 0.4)
			if e.skill != "attack":
				_float(units[e.uid].pos, e.skill_name, Color.WHITE)
			queue_redraw()
			return 0.35
		"damage":
			var u: Dictionary = units[e.uid]
			u.hp = e.hp
			var col := Color(1, 0.9, 0.2) if e.crit else Color(1, 0.4, 0.4)
			var txt := str(e.amount) + ("!" if e.crit else "")
			_float(u.pos, txt, col)
			queue_redraw()
			return 0.2
		"miss":
			_float(units[e.uid].pos, "Verfehlt", Color(0.8, 0.8, 0.8))
			return 0.15
		"defeat":
			units[e.uid].alive = false
			queue_redraw()
			return 0.2
		"wait":
			return 0.05
	highlight = []
	queue_redraw()
	return 0.1


func _float(pos: Vector2i, text: String, color: Color) -> void:
	floaters.append({"pos": pos, "text": text, "color": color, "ttl": 0.7})


func _process(delta: float) -> void:
	var walking := false
	for uid in units:
		if units[uid].walk > 0.0:
			units[uid].walk = maxf(0.0, units[uid].walk - delta)
			walking = true
	if floaters.is_empty():
		if walking:
			queue_redraw()
		return
	for f in floaters:
		f.ttl -= delta
	floaters = floaters.filter(func(f): return f.ttl > 0)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for y in grid_h:
		for x in grid_w:
			var c := Color("#3d6b3a") if (x + y) % 2 == 0 else Color("#447541")
			draw_rect(Rect2(x * TILE, y * TILE, TILE, TILE), c)
	for t in highlight:
		draw_rect(Rect2(t.x * TILE, t.y * TILE, TILE, TILE), highlight_color)
	var order := units.keys()
	order.sort_custom(func(a, b): return units[a].pos.y < units[b].pos.y if units[a].pos.y != units[b].pos.y else a < b)
	for uid in order:
		var u: Dictionary = units[uid]
		if not u.sprite.is_empty():
			_draw_sprite_unit(uid, u)
			continue
		var r := Rect2(u.pos.x * TILE + 3, u.pos.y * TILE + 2, TILE - 6, TILE - 7)
		if not u.alive:
			draw_line(r.position, r.end, Color(0.2, 0.2, 0.2), 2)
			draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), Color(0.2, 0.2, 0.2), 2)
			continue
		draw_rect(r, u.color)
		draw_rect(r, Color.WHITE if uid == actor_uid else TEAM_COLORS[u.team], false, 1.0)
		draw_string(font, Vector2(r.position.x, r.position.y + 12), u.label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, Color.WHITE)
		var frac := clampf(float(u.hp) / u.max_hp, 0, 1)
		draw_rect(Rect2(r.position.x, r.end.y + 1, r.size.x, 2), Color(0.15, 0.15, 0.15))
		draw_rect(Rect2(r.position.x, r.end.y + 1, r.size.x * frac, 2), TEAM_COLORS[u.team])
	for f in floaters:
		var p := Vector2(f.pos.x * TILE - 2 * TILE, f.pos.y * TILE - 2 + 10 * (f.ttl - 0.7))
		draw_string_outline(font, p, f.text, HORIZONTAL_ALIGNMENT_CENTER, TILE * 5, 8, 3, Color(0, 0, 0, 0.8))
		draw_string(font, p, f.text, HORIZONTAL_ALIGNMENT_CENTER, TILE * 5, 8, f.color)


## LPC unit: shadow, stacked sprite (feet on the tile), HP bar under the tile.
func _draw_sprite_unit(uid: int, u: Dictionary) -> void:
	var tile := Rect2(u.pos.x * TILE, u.pos.y * TILE, TILE, TILE)
	var center := tile.get_center()
	if not u.alive:
		draw_line(tile.position + Vector2(6, 6), tile.end - Vector2(6, 6), Color(0.2, 0.2, 0.2), 2)
		draw_line(Vector2(tile.end.x - 6, tile.position.y + 6), Vector2(tile.position.x + 6, tile.end.y - 6), Color(0.2, 0.2, 0.2), 2)
		return
	var shadow := Color(1, 1, 0.5, 0.8) if uid == actor_uid else Color(0, 0, 0, 0.35)
	draw_set_transform(Vector2(center.x, tile.end.y - 4), 0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, 8, shadow)
	draw_set_transform(Vector2.ZERO)
	var frame := 0
	if u.walk > 0.0:
		frame = 1 + int(Time.get_ticks_msec() / 70.0) % 8
	var scale := 0.75
	var dest := Rect2(center.x - 32 * scale, tile.end.y - 3 - 64 * scale, 64 * scale, 64 * scale)
	LayeredSprite.draw_layers(self, u.sprite, dest, u.dir, frame)
	var frac := clampf(float(u.hp) / u.max_hp, 0, 1)
	draw_rect(Rect2(tile.position.x + 3, tile.end.y - 2, TILE - 6, 2), Color(0.15, 0.15, 0.15))
	draw_rect(Rect2(tile.position.x + 3, tile.end.y - 2, (TILE - 6) * frac, 2), TEAM_COLORS[u.team])

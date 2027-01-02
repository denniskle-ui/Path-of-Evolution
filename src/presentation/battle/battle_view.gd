class_name BattleView
extends Control
## Draws the isometric tile battlefield and replays BattleLog events with animation:
## walking, attack animations (LPC slash/shoot/spellcast/hurt), projectiles, impact
## bursts, hit flash + shake, crit screen shake, area telegraphs, floating numbers.
## Projectiles and bursts are drawn procedurally from data/effects/*.json (no art needed).
## The view runs on its own clock (time_scale = replay speed), so visuals match the pacing.
## Isometric: grid +x runs down-right on screen, +y down-left. Combat logic stays on the plain grid;
## only this view projects it (see _iso). Units are drawn back to front by x + y.

## Diamond tile size on screen (2:1).
const TILE_W := 32
const TILE_H := 16
## Space above the back border row for trees and the tallest sprites.
const HEADROOM := 72
## Screen pixels per height level (half a tile, like FFTA).
const LEVEL_PX := 8
## Extra brightness of a tile per height level.
const HEIGHT_LIGHT := 0.07
## Order of the patches and sides in the pictures of tools/calm_ground.py.
const CALM_KINDS := ["way", "soil", "moss", "water"]
const CALM_SIDES := [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)]
## The map keeps one extra row of cells behind the grid (x = -1 and y = -1) for scenery:
## raised border blocks with trees and rocks. Not part of the combat grid.
const RING := 1
## Units are laid out in a virtual 24px box whose bottom (minus 3px) sits on the tile centre.
const UNIT_BOX := 24
const TEAM_COLORS := {"a": Color("#7fb2ff"), "b": Color("#ff7f7f")}
const ACTOR_COLOR := Color("#ffe83a")
## Units winding up a master skill.
const CAST_COLOR := Color("#ff9a2a")
## LPC figures are drawn 1:1 (non-integer scaling makes pixel art soft and uneven).
const SPRITE_SCALE := 1.0
## The camera never gets closer than this many map pixels.
const MIN_VISIBLE := Vector2(210, 150)
const FRAME_TIME := 0.07
## Moves drawn for one skill show more than the basic attack and stay a little longer.
const SKILL_FRAME_TIME := 0.1
const MOVE_TIME := 0.22
## Height of a leap's arc (skills with "leap") in pixels.
const LEAP_PX := 16.0
const STATUS_COLORS := {"poison": Color("#c070f0"), "slow": Color("#7ddc6a"), "corroded": Color("#4ad0b0"),
	"blessed": Color("#ffe27a"), "riposte": Color("#8fc8ff"),
	"taunted": Color("#ff7050"), "covered": Color("#d8dde8"), "snared": Color("#b08850"), "enraged": Color("#ff3030"),
	"burning": Color("#ff8a30"), "wet": Color("#6ac0ff"), "exposed": Color("#b090ff"), "laid_bare": Color("#b090ff"), "guard_broken": Color("#d08850"),
	"inspired": Color("#ffd75e"), "harnessed": Color("#c0c8d8"), "banished": Color("#8060f0"), "warded": Color("#90e8e0"), "blood_marked": Color("#e02040"),
	"spell_parry": Color("#c8a8ff"), "opening": Color("#ffffff"), "airborne": Color("#a0e0ff"), "light_feet": Color("#a0e0ff"), "dueling": Color("#ff7050"),
	"bleeding": Color("#d02030"), "blood_poison": Color("#e050a0"), "numbed": Color("#a090d0"), "brew": Color("#90c040"), "second_wind": Color("#80ff90"),
	"honor_guard": Color("#ffe27a"), "shielded": Color("#80c0ff"), "shields_up": Color("#a8d0ff"), "watching": Color("#c0c8d8"), "intercepted": Color("#d8dde8")}

var grid_w := 10
var grid_h := 7
var time_scale := 1.0
## When true (instant fights), events only update state, no effects are spawned.
var skip_fx := false
## uid -> unit state (see setup)
var units: Dictionary = {}
var actor_uid := -1
## Order of the next turns and beats, see CombatSimulator._timeline().
var timeline: Array = []
var _clock := 0.0
var _sounds: Array = []  # of [time, effect], waiting for the move they belong to
var _highlight: Array = []
var _highlight_color := Color(1, 1, 0.6, 0.4)
var _highlight_until := 0.0
var _hostile_area := false
var _impact_at := 0.0
var _warning_field := preload("res://src/presentation/battle/warning_field.gd").new()
var cast := EnemyCast.new()
var cast_bounds := Rect2()
var _traps := {}  # Vector2i -> true
var _shadows := {}  # Vector2i -> true
var _zones := {}  # Vector2i -> { kind: true }
const ZONE_COLORS := {
	"warning": Color("#a388ff"), "burn": Color("#ff8020"), "ash": Color("#807070"), "poison": Color("#80c030"), "miasma": Color("#609020"),
	"green": Color("#50d050"), "holy": Color("#ffe890"), "rune": Color("#b080ff"), "ice": Color("#a0e0ff"), "water": Color("#4090e0"),
	"seal": Color("#e0c060"), "acid": Color("#c0e020"), "smoke": Color("#a0a0a8"), "spores": Color("#c0a050"), "crack": Color("#805030"),
	"star": Color("#f0f0ff"), "gravity": Color("#7050c0"), "dark": Color("#603080"), "storm": Color("#f0f060"), "web": Color("#d8d8e0"), "pitch": Color("#403028"),
}
var _fx: Array = []
var _floaters: Array = []
var _screen_shake_until := 0.0
var _screen_shake_amp := 0.0
var _draw_offset := Vector2.ZERO
## Area whose "terrain" (data/areas) is drawn; set before setup(). Without terrain: plain diamonds.
var area_id := ""
var _terrain: Dictionary = {}
var _ground: Dictionary = {}  # Vector2i -> tile name
var _ground_deco: Array = []  # [Vector2i, deco name, flip]
var _border: Array = []  # [Vector2i, tile name, deco name or "", flip], back to front
var _obstacles: Dictionary = {}  # Vector2i -> [deco name, flip(, other cell of a 2-cell piece)]
var _heights: Dictionary = {}  # Vector2i -> level
var _walls: Dictionary = {}  # Vector2i -> [wall block, top edge block] (terrain "cliffs" sheet)
var _stairs: Dictionary = {}  # Vector2i -> [stairs name, flip]
var _deco_at: Dictionary = {}  # Vector2i -> [deco name, flip], built from _ground_deco
## While > 0, _draw_unit draws a see-through copy (units hidden behind higher ground).
var _ghost := 0.0
## Camera: frames all living units by itself, so nobody has to pan or zoom to follow the fight.
## `_focus` is the map point in the middle of the free area, `_z` the current zoom. Dragging pans
## by hand and pauses the follow for a moment.
## Space covered by controls on top of the view (icons, bars); the camera keeps units out of it.
var inset_begin := Vector2.ZERO
var inset_end := Vector2.ZERO
var _focus := Vector2.ZERO
var _z := 1.0
var _z_target := 1.0
## Since when a closer zoom step would fit (view clock); see _update_zoom_target.
var _closer_since := -1.0
var _cam_manual_until := -1.0
var _outline: Dictionary = {}


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(160, 120)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _map_size() -> Vector2:
	var n := grid_w + grid_h + 2 * RING
	return Vector2(n * TILE_W / 2.0, HEADROOM + n * TILE_H / 2.0 + 12)


func setup(start_event: Dictionary) -> void:
	grid_w = int(start_event.get("width", 10))
	grid_h = int(start_event.get("height", 7))
	units.clear()
	for u in start_event.units:
		units[u.uid] = _new_unit(u)
	_fx.clear()
	_floaters.clear()
	_highlight = []
	cast = EnemyCast.new()
	_traps.clear()
	_shadows.clear()
	_zones.clear()
	timeline = []
	actor_uid = -1
	_outline = DB.bal("view/outline", {})
	_load_map(start_event)
	_cam_manual_until = -1.0
	snap_camera()
	queue_redraw()


## State of a unit from its description (CombatSimulator.describe).
func _new_unit(u: Dictionary) -> Dictionary:
	return {"name": u.name, "label": u.label, "color": Color(u.color), "team": u.team, "minion": u.get("minion", false), "tint": u.get("tint", ""), "boss": u.get("boss", false),
		"pos": u.pos, "hp": u.hp, "max_hp": u.max_hp, "alive": true, "sprite": u.get("sprite", []),
		"attack_anim": u.get("attack_anim", ""), "msprite": u.get("msprite", {}),
		"dir": LayeredSprite.DIR_RIGHT if u.team == "a" else LayeredSprite.DIR_LEFT,
		"facing": Vector2i(1, 0) if u.team == "a" else Vector2i(-1, 0),
		"from": Vector2(u.pos), "move_t0": -10.0, "anim": "", "anim_t0": 0.0, "anim_hold": false,
		"lunge_to": Vector2.ZERO, "leap": false, "leap_anim": "attack", "frame_time": FRAME_TIME, "statuses": [], "casting": "", "element": u.get("element", "neutral"), "flash_until": 0.0, "shake_until": 0.0}


## Units shown in the icon column of a side.
func column_uids(team: String) -> Array:
	return units.keys().filter(func(uid): return units[uid].team == team and not units[uid].minion)


# --- Terrain ----------------------------------------------------------------------

## Takes the battle map from the battle_start event (BattleMap.to_dict()); the area's
## "terrain" (data/areas) says which sheets and items to draw.
func _load_map(start_event: Dictionary) -> void:
	_terrain = DB.get_entry("areas", area_id).get("terrain", {}) if area_id != "" else {}
	var m: Dictionary = start_event.get("map", {})
	_ground = m.get("ground", {})
	_ground_deco = m.get("deco", [])
	_obstacles = m.get("obstacles", {})
	_border = m.get("border", [])
	_heights = m.get("heights", {})
	_walls = m.get("walls", {})
	_stairs = m.get("stairs", {})
	_deco_at.clear()
	for d in _ground_deco:
		_deco_at[d[0]] = [d[1], d[2]]


var _terrain_tex := {}
var _scaled_tex := {}


## Returns [texture, source rect, anchor, lift] for an item of a terrain sheet, or [] if unknown.
## Items are an index, [index, lift] or {"index", "lift", "scale"}; scaled items (smaller ferns,
## mushrooms) are shrunk once with area filtering and cached, so they stay crisp.
func _sheet_item(sheet: Dictionary, name: String) -> Array:
	var item: Variant = sheet.get("items", {}).get(name)
	if item == null:
		return []
	var index := 0
	var lift := 0
	var scale := 1.0
	var mirrored := false
	if item is Dictionary:
		index = int(item.index)
		mirrored = item.get("flip", false)
		lift = int(item.get("lift", 0))
		scale = float(item.get("scale", 1.0))
	elif item is Array:
		index = int(item[0])
		lift = int(item[1])
	else:
		index = int(item)
	var path: String = sheet.file
	if not _terrain_tex.has(path):
		_terrain_tex[path] = load(path) if ResourceLoader.exists(path) else null
	if _terrain_tex[path] == null:
		return []
	var cell := Vector2(float(sheet.cell[0]), float(sheet.cell[1]))
	var cols := int(sheet.get("columns", 8))
	var src := Rect2(Vector2(index % cols, index / cols) * cell, cell)
	var anchor := Vector2(float(sheet.anchor[0]), float(sheet.anchor[1]))
	if scale == 1.0:
		return [_terrain_tex[path], src, anchor, lift, mirrored]
	var key := "%s:%d:%.2f" % [path, index, scale]
	if not _scaled_tex.has(key):
		_scaled_tex[key] = _shrink(_terrain_tex[path], src, scale)
	var tex: Texture2D = _scaled_tex[key]
	return [tex, Rect2(Vector2.ZERO, tex.get_size()), (anchor * scale).round(), lift, mirrored]


static func _shrink(tex: Texture2D, src: Rect2, scale: float) -> Texture2D:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img = img.get_region(Rect2i(src))
	img.convert(Image.FORMAT_RGBA8)
	var size := (src.size * scale).round()
	img.resize(int(size.x), int(size.y), Image.INTERPOLATE_LANCZOS)
	# Hard alpha edge again, like the original pixel art.
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			c.a = 1.0 if c.a >= 0.5 else 0.0
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## Draws a terrain sheet item with its anchor on the given point (tile centre or deco base),
## optionally mirrored around the anchor. Returns the item's own lift.
func _draw_item(sheet: Dictionary, name: String, at: Vector2, lift_extra: int = 0, flip := false, color := Color.WHITE) -> int:
	var p := _item_picture(sheet, name, at, lift_extra, flip, color)
	if p.is_empty():
		return 0
	draw_texture_rect_region(p[0], p[1], p[2], p[3])
	return p[4]


## The same as arguments for draw_texture_rect_region: [texture, rect, source rect, color, own lift],
## [] if unknown. A negative width mirrors the picture.
func _item_picture(sheet: Dictionary, name: String, at: Vector2, lift_extra: int = 0, flip := false, color := Color.WHITE) -> Array:
	# Big objects (trees, logs, boulders) come from "deco_big" in their own size when listed there.
	var big: Dictionary = _terrain.get("deco_big", {})
	if not big.is_empty() and is_same(sheet, _terrain.get("deco")) and big.items.has(name):
		sheet = big
	var it := _sheet_item(sheet, name)
	if it.is_empty():
		return []
	var lift: int = it[3] + lift_extra
	var anchor: Vector2 = it[2]
	if it[4]:
		flip = not flip  # item defined as a mirrored variant ({"index", "flip": true})
	var rect := Rect2(at - anchor - Vector2(0, lift), it[1].size)
	if flip:
		rect.position.x = at.x + anchor.x - rect.size.x
		rect.size.x = -rect.size.x
	return [it[0], rect, it[1], color, it[3]]


func _level(cell: Vector2i) -> int:
	return int(_heights.get(cell, 0))


## Height a unit stands at: the cell's level, half a level more on stairs.
func _stand(cell: Vector2i) -> float:
	return _level(cell) + (0.5 if _stairs.has(cell) else 0.0)


## Screen point of a cell's top surface (its height included).
func _top(cell: Vector2i) -> Vector2:
	return _iso(Vector2(cell)) - Vector2(0, LEVEL_PX * _level(cell))


## One ground cell: wall blocks for each level it is raised (terrain "cliffs"), then its top tile,
## its small decoration and the action highlight.
func _draw_cell(cell: Vector2i, tile: String) -> int:
	var lift := 0
	for p in _cell_pictures(cell, tile):
		draw_texture_rect_region(p[0], p[1], p[2], p[3])
		lift = p[4]
	if _deco_at.has(cell):
		# Low decoration sits on the back corner so it does not cover the unit's feet.
		var d: Array = _deco_at[cell]
		_draw_item(_terrain.deco, d[0], _top(cell) + Vector2(0, -3), 0, d[1])
	if _traps.has(cell) or _shadows.has(cell):
		_draw_trap(cell)
	_draw_zone(cell)
	if _clock < _highlight_until and _highlight.has(cell):
		_draw_highlight(cell)
	return lift


## Pictures (see _item_picture) of the bare cell, the top tile last.
func _cell_pictures(cell: Vector2i, tile: String) -> Array:
	var out := []
	var base := _iso(Vector2(cell))
	var h := _level(cell)
	if h > 0 and _terrain.has("cliffs"):
		var w: Array = _walls.get(cell, ["", ""])
		for j in range(1, h + 1):
			# The top level gets the grass edge block (overhang), lower ones the rock wall,
			# a bit darker further down so cliffs read as depth.
			var shade := 0.78 + 0.07 * j
			var piece: String = w[1] if j == h and w[1] != "" else w[0]
			var at := base - Vector2(0, LEVEL_PX * j)
			var block := _item_picture(_terrain.cliffs, piece, at, 0, false, Color(shade, shade, shade))
			if _terrain.has("calm") and not _stairs.has(cell) and _terrain.calm.as.has(tile) and not block.is_empty():
				# Only its two sides: the rough rim of its top would show as seams in the calm ground.
				var cut: float = at.y - block[1].position.y
				block[1] = block[1].grow_side(SIDE_TOP, -cut)
				block[2] = Rect2(block[2]).grow_side(SIDE_TOP, -cut)
			out.append(block)
	# Higher ground slightly brighter (like FFTA's light from above).
	var light := 1.0 + HEIGHT_LIGHT * h
	if _terrain.has("calm") and not _stairs.has(cell):
		var calm := _calm_pictures(cell, tile, base - Vector2(0, LEVEL_PX * h), Color(light, light, light))
		if not calm.is_empty():
			return out.filter(func(p): return not p.is_empty()) + calm
	if _stairs.has(cell):
		# Stairs fill the cell from its own level up to the next one (towards the back).
		out.append(_item_picture(_terrain.cliffs, _stairs[cell][0], base - Vector2(0, LEVEL_PX * (h + 1)), 0, _stairs[cell][1], Color(light, light, light)))
	else:
		var sheet: Dictionary = _terrain.tiles if _terrain.tiles.items.has(tile) else _terrain.get("cliffs", _terrain.tiles)
		out.append(_item_picture(sheet, tile, base - Vector2(0, LEVEL_PX * h), 0, false, Color(light, light, light)))
	return out.filter(func(p): return not p.is_empty())


## The top of a cell where the area has a calm ground (terrain "calm", drawn by tools/calm_ground.py):
## a piece of the large repeating ground, on it a patch, way or water whose outline depends on the
## neighbours, then shade below higher cells and light on the edges to lower ones. [] for tiles that
## "calm" does not know (stone slabs): they stay as they are.
func _calm_pictures(cell: Vector2i, tile: String, at: Vector2, color: Color) -> Array:
	var calm: Dictionary = _terrain.calm
	if not calm.as.has(tile):
		return []
	var out := [_calm_picture(posmod(cell.y, 8) * 8 + posmod(cell.x, 8), at, color)]
	var kind: String = calm.as[tile]
	var bridge := ["bridge_x", "bridge_y"].find(kind)
	if bridge >= 0:
		kind = "water"
	var row := CALM_KINDS.find(kind)
	if row >= 0:
		var shape := 0
		if not _ground.has(cell):
			shape = 15  # scenery around the map: whole cells
		for i in CALM_SIDES.size():
			var other: String = calm.as.get(_ground.get(cell + CALM_SIDES[i], ""), "")
			if other == kind or (kind == "water" and other.begins_with("bridge")) or (kind == "way" and other.begins_with("bridge")):
				shape |= 1 << i
		out.append(_calm_picture(64 + row * 16 + shape, at, color))
	var extra := 64 + CALM_KINDS.size() * 16
	if bridge >= 0:
		out.append(_calm_picture(extra + bridge, at, color))
	var level := _level(cell)
	for i in 4:
		if i >= 2 and not _ground.has(cell + CALM_SIDES[i]):
			continue
		var other := _level(cell + CALM_SIDES[i])
		if i < 2 and other > level:
			out.append(_calm_picture(extra + 2 + i, at, Color.WHITE))
		elif i >= 2 and other < level and kind != "water":
			out.append(_calm_picture(extra + (5 if i == 2 else 4), at, Color.WHITE))
	return out


func _calm_picture(index: int, at: Vector2, color: Color) -> Array:
	var path: String = _terrain.calm.file
	if not _terrain_tex.has(path):
		_terrain_tex[path] = load(path)
	return [_terrain_tex[path], Rect2(at - Vector2(16, 12), Vector2(32, 32)), Rect2(Vector2(index % 8, index / 8) * 32, Vector2(32, 32)), color, 0]


## Draw after the terrain cache, before anything standing on the tile.
func _draw_zone(cell: Vector2i) -> void:
	if _zones.has(cell):
		for kind in _zones[cell]:
			var glow: Color = ZONE_COLORS.get(kind, Color.WHITE)
			draw_colored_polygon(_diamond(Vector2(cell)), Color(glow, 0.3 + 0.08 * sin(_clock * 4.0 + cell.x + cell.y)))
	if cast.tiles.has(cell):
		var tint := Color(1.0, 0.79, 0.60, 0.78 + 0.13 * cast.progress)
		_warning_field.draw(self, _diamond(cell), cell, cast.tiles, _heights, tint, true)


func _draw_highlight(cell: Vector2i) -> void:
	if _hostile_area:
		var tint := Color(1.0, 0.90, 0.76, 0.94)
		if _clock >= _impact_at:
			tint = Color(Color.WHITE, (_highlight_until - _clock) / (_highlight_until - _impact_at))
		_warning_field.draw(self, _diamond(cell), cell, _highlight, _heights, tint)
		return
	if not cast.tiles.is_empty():
		return  # keep friendly area flashes off the escape route
	var col := _highlight_color
	col.a *= 0.75 + 0.25 * sin(_clock * 20.0)
	var poly := _diamond(Vector2(cell))
	draw_colored_polygon(poly, col)
	poly.append(poly[0])
	draw_polyline(poly, Color(col, 0.9), 1.0)


## Laid trap: open steel jaws flat on the ground.
func _draw_trap(cell: Vector2i) -> void:
	if _shadows.has(cell):
		var mid := _tile_center(Vector2(cell))
		draw_colored_polygon(PackedVector2Array([mid + Vector2(-13, 0), mid + Vector2(-5, -5), mid + Vector2(7, -5), mid + Vector2(13, 1), mid + Vector2(4, 6), mid + Vector2(-7, 5)]), Color(0.12, 0.05, 0.22, 0.6))
	if not _traps.has(cell):
		return
	var c := _tile_center(Vector2(cell))
	var ring := PackedVector2Array()
	for i in 13:
		ring.append(c + Vector2(cos(TAU * i / 12.0) * 8.0, sin(TAU * i / 12.0) * 4.0))
	draw_polyline(ring, Color("#20202a"), 3.0)
	draw_polyline(ring, Color("#a0a8b8"), 1.0)
	for i in 12:
		draw_line(ring[i], ring[i] + Vector2(0, -3), Color("#e0e6f0"), 1.0)


## Obstacles are drawn between the units, back to front. One that hides a unit standing
## behind it (its picture overlaps the unit) turns see-through.
func _draw_obstacle(cell: Vector2i) -> void:
	var o: Array = _obstacles[cell]
	if o[0] == "":
		return  # back cell of a two-cell obstacle: drawn with its front cell
	var at := _top(cell) + Vector2(0, 3)
	if o.size() > 2:
		at = (at + _top(o[2]) + Vector2(0, 3)) / 2.0  # two cells: centred between them
	_draw_item(_terrain.deco, o[0], at, 0, o[1], _fade_color(cell, o[0]))


func _fade_color(cell: Vector2i, item: String) -> Color:
	var sheet: Dictionary = _terrain.get("deco_big", {})
	if sheet.is_empty() or not sheet.items.has(item):
		sheet = _terrain.deco
	var it := _sheet_item(sheet, item)
	if it.is_empty():
		return Color.WHITE
	var at := _top(cell) + Vector2(0, 3)
	var pic := Rect2(at - it[2] - Vector2(0, it[3]), it[1].size).grow_individual(-it[1].size.x * 0.15, -4, -it[1].size.x * 0.15, -4)
	for uid in units:
		var u: Dictionary = units[uid]
		var p := _unit_tile_pos(u)
		if not u.alive or p.x + p.y >= cell.x + cell.y:
			continue
		var foot := _tile_center(p)
		if pic.intersects(Rect2(foot - Vector2(9, 40), Vector2(18, 40))):
			return Color(1, 1, 1, 0.5)
	return Color.WHITE


## Back-to-front list of everything that can overlap: [depth, kind, id]; kind 0 = border cell,
## 1 = ground cell, 2 = obstacle, 3 = unit (later kinds win on the same diagonal).
func _draw_world(offset: Vector2) -> void:
	var order: Array = []
	if not _terrain.is_empty():
		for i in _border.size():
			var c: Vector2i = _border[i][0]
			order.append([c.x + c.y, 0, i])
		for cell in _ground:
			order.append([cell.x + cell.y, 1, cell])
		for cell in _obstacles:
			order.append([cell.x + cell.y, 2, cell])
	for uid in units:
		var p := _unit_tile_pos(units[uid])
		order.append([int(ceil(p.x + p.y - 0.001)), 3, uid])
	order.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1] < b[1] or (a[1] == b[1] and a[1] == 3 and a[2] < b[2]))))
	for o in order:
		match o[1]:
			0:
				var b: Array = _border[o[2]]
				var lift := _draw_cell(b[0], b[1])
				if b[2] != "":
					_draw_item(_terrain.deco, b[2], _top(b[0]) + Vector2(0, 3), lift, b[3], _fade_color(b[0], b[2]))
			1:
				_draw_cell(o[2], _ground[o[2]])
			2:
				_draw_obstacle(o[2])
			3:
				_draw_unit(o[2], units[o[2]], offset)


## The same see-through pass for higher ground and for heroes hidden by a large boss.
func _draw_obscured(offset: Vector2) -> void:
	var bosses := []
	for u in units.values():
		if u.alive and u.boss and not u.has("waiting"):
			bosses.append(_unit_tile_pos(u))
	for uid in units:
		var u: Dictionary = units[uid]
		if not u.alive:
			continue
		_ghost = 0.4 if _hidden_by_ground(u.pos) else 0.0
		if u.team == "a" and not bosses.is_empty():
			var p := _unit_tile_pos(u)
			for boss in bosses:
				var diff := _tile_center(p) - _tile_center(boss)
				if p.x + p.y < boss.x + boss.y and absf(diff.x) < TILE_W and absf(diff.y) < TILE_H * 4:
					_ghost = 0.68
		if _ghost > 0.0:
			_draw_unit(uid, u, offset)
			_ghost = 0.0


func _hidden_by_ground(cell: Vector2i) -> bool:
	var h := _level(cell)
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		if _level(cell + d) > h:
			return true
	for d in [Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)]:
		if _level(cell + d) > h + 1:
			return true
	return false


# --- Events ---------------------------------------------------------------------

## Applies one log event. Returns the pause (view seconds) before the next event.
func apply_event(e: Dictionary) -> float:
	match e.type:
		"turn":
			timeline = e.timeline
			actor_uid = e.uid
			cast.advance(timeline)
			return 0.05
		"beat":
			timeline = e.timeline
			return 0.05
		"windup":
			units[e.uid].casting = e.skill_name
			if units[e.uid].boss:
				_hear("windup")
			if units[e.uid].team == "b" and not skip_fx:
				cast.start(e.uid, e.skill_name, timeline)
			elif not skip_fx:
				_float(units[e.uid].pos, e.skill_name + " …", CAST_COLOR)
			return 0.4
		"interrupt":
			units[e.uid].casting = ""
			_hear("interrupt")
			if units[e.uid].team == "b" and not skip_fx:
				cast.finish(Loc.t("battle.interrupted"))
			elif not skip_fx:
				_float(units[e.uid].pos, Loc.t("battle.interrupted"), CAST_COLOR)
			return 0.3
		"move", "leap":
			var u: Dictionary = units[e.uid]
			u.leap = e.type == "leap"
			if u.leap:
				_hear("leap")
			u.leap_anim = e.get("skill", "") if not u.msprite.is_empty() and _sheet_has(u.msprite, e.get("skill", "")) else "attack"
			_face(u, e.to - e.from)
			u.from = Vector2(e.from)
			u.move_t0 = _clock
			u.pos = e.to
			actor_uid = e.uid
			return MOVE_TIME + 0.03
		"push":
			var u: Dictionary = units[e.uid]
			u.leap = false
			u.from = Vector2(e.from)
			u.move_t0 = _clock
			u.pos = e.to
			return MOVE_TIME * 0.6
		"action":
			return _apply_action(e)
		"damage":
			var u: Dictionary = units[e.uid]
			u.before_hit = u.hp
			u.hp = e.hp
			if not e.has("status"):
				_hear("crit" if e.crit else "hit")
			if not u.msprite.is_empty() and _sheet_has(u.msprite, "hit") and u.alive:
				u.anim = "hit"
				u.frame_time = FRAME_TIME
				u.anim_t0 = _clock
				u.anim_hold = false
			if not skip_fx:
				u.flash_until = _clock + 0.12
				u.shake_until = _clock + 0.2
				var tint: Color = STATUS_COLORS.get(e.get("status", ""), Color(1, 0.45, 0.45))
				_float(u.pos, str(e.amount) + ("!" if e.crit else ""), Color(1, 0.9, 0.2) if e.crit else tint, 1.35 if e.crit else 1.15)
				if e.crit:
					_screen_shake_until = _clock + 0.25
					_screen_shake_amp = 2.5
			return 0.3 if e.has("status") else 0.12
		"heal":
			units[e.uid].hp = e.hp
			_hear("heal")
			if not skip_fx:
				_float(units[e.uid].pos, "+%d" % e.amount, Color(0.5, 1, 0.5))
			return 0.12
		"status":
			if not units[e.uid].statuses.has(e.status):
				units[e.uid].statuses.append(e.status)
			return 0.0
		"status_end":
			units[e.uid].statuses.erase(e.status)
			return 0.0
		"shadow":
			for c in e.tiles:
				_shadows[c] = true
			return 0.0
		"zone":
			# Only a caster's locked area threatens the party. Delayed player skills
			# also emit "warning" zones and can overlap these exact same cells.
			if e.has("uid") and e.uid == cast.uid and e.kind == "warning":
				_warning_field.origin = _tile_center(units[e.uid].pos)
				_warning_field.age = 0.0
				for c in e.tiles:
					cast.tiles[c] = true
				return 0.05
			for c in e.tiles:
				_zones.get_or_add(c, {})[e.kind] = true
			return 0.05
		"zone_end":
			if e.has("uid") and e.uid == cast.uid and e.kind == "warning":
				# If everyone got out, there is no subsequent action event.
				units[e.uid].casting = ""
				cast.finish(Loc.t("battle.evaded") if _exposed() == 0 else "")
				return 0.0
			for c in e.tiles:
				if _zones.has(c):
					_zones[c].erase(e.kind)
					if _zones[c].is_empty():
						_zones.erase(c)
			return 0.0
		"arm":  # another weapon in the hands
			var ms: Dictionary = units[e.uid].msprite.duplicate()
			for key in ["weapon", "offhand"]:
				ms.erase(key)
				if not e.art[key].is_empty() and ms.has({"weapon": "grips", "offhand": "offgrips"}[key]):
					ms[key] = e.art[key]
			units[e.uid].msprite = ms
			return 0.0
		"spawn":
			units[e.unit.uid] = _new_unit(e.unit)
			return 0.15
		"vanish":
			units[e.uid].alive = false
			units[e.uid]["gone"] = true
			return 0.05
		"rise":
			var u: Dictionary = units[e.uid]
			u.alive = true
			u.hp = e.hp
			u.pos = e.pos
			u.from = Vector2(e.pos)
			u.statuses = []
			u.anim = ""
			u.anim_hold = false
			return 0.4
		"effect":
			if not skip_fx:
				if e.skill_name != "":
					_float(e.pos, e.skill_name, Color("#d8c8ff"), 0.8)
					_floaters[-1]["lift"] = 14.0
				_burst(e.pos, e.get("impact", ""))
			return 0.15
		"shadow_end":
			for c in e.tiles:
				_shadows.erase(c)
			return 0.0
		"trap_set":
			_traps[e.pos] = true
			return 0.1
		"trap":
			_traps.erase(e.pos)
			_hear("trap")
			if not skip_fx:
				_float(e.pos, e.skill_name, Color("#ffd75e"), 0.9)
				_burst(e.pos, e.get("impact", ""))
			return 0.25
		"steal":
			_hear("steal")
			if not skip_fx:
				_float(units[e.uid].pos, Loc.t("battle.steal"), Color("#ffd75e"))
			return 0.2
		"block":
			_hear("block")
			if not skip_fx:
				_float(units[e.uid].pos, Loc.t("battle.block"), Color("#a8d0ff"))
				_floaters[-1]["lift"] = 14.0  # the damage number follows right below
			return 0.05
		"miss":
			_hear("miss")
			if not skip_fx:
				_float(units[e.uid].pos, Loc.t("battle.miss"), Color(0.85, 0.85, 0.85))
			return 0.12
		"defeat":
			var u: Dictionary = units[e.uid]
			_hear("down")
			u.alive = false
			u.casting = ""
			if e.uid == cast.uid:
				cast.finish()
			u.anim = "hurt"
			u.frame_time = FRAME_TIME
			u.anim_t0 = _clock
			u.anim_hold = true
			return 0.3
		"battle_end":
			_clear_fields()
		"wait":
			return 0.05
	return 0.1


func _hear(effect: String) -> void:
	if not skip_fx and is_visible_in_tree():
		Sound.play(effect)


func _clear_fields() -> void:
	_traps.clear()
	_shadows.clear()
	_zones.clear()
	_highlight = []
	cast.finish()
	for u in units.values():
		u.casting = ""


func _burst(at: Vector2i, id: String) -> void:
	var impact := DataRegistry.get_entry("effects", id)
	if not impact.is_empty():
		_fx.append({"kind": "burst", "def": impact, "t0": _clock, "dur": float(impact.get("duration", 0.4)),
			"pos": _tile_center(at) + Vector2(0, -6), "radius_mult": 1.0, "seed": int(_clock * 100)})


func _apply_action(e: Dictionary) -> float:
	var u: Dictionary = units[e.uid]
	u.casting = ""
	if e.uid == cast.uid:
		cast.finish()
	var target: Vector2i = e.target
	if target != u.pos:
		_face(u, target - u.pos)
	var anim: String = e.get("anim", "")
	if anim == "":
		anim = u.attack_anim
	var heard := Sound.of_action(anim, e.get("element", ""))
	if anim == "" or u.sprite.is_empty():
		anim = "lunge" if u.sprite.is_empty() else "slash"
	var frames: int = LayeredSprite.ANIM_FRAMES.get(anim, 5)
	var hit_t: float = LayeredSprite.ANIM_HIT_FRAME.get(anim, 2) * FRAME_TIME
	var landed := 0.0
	u.frame_time = FRAME_TIME
	if not u.msprite.is_empty():
		# Own rows of the sheet: the one of this skill, one that several skills share, or the usual move.
		var special: Array = [e.skill, e.get("sheet_anim", "")].filter(func(row): return row != "" and _sheet_has(u.msprite, row))
		anim = special[0] if not special.is_empty() else _sheet_anim(u.msprite, anim)
		frames = _sheet_frames(u, anim)
		u.frame_time = SKILL_FRAME_TIME if anim == e.skill else FRAME_TIME
		hit_t = float(u.msprite.get("hit_frames", {}).get(anim, u.msprite.get("hit_frame", 2))) * u.frame_time
		if anim == e.skill and u.leap and _clock - u.move_t0 < MOVE_TIME * 2.0:
			landed = u.frame_time  # the jump itself was seen on the way, go on with its stretched pose
			hit_t -= landed
	u.anim = anim
	u.anim_t0 = _clock - landed
	u.anim_hold = false
	u.lunge_to = (_tile_center(Vector2(target)) - _tile_center(Vector2(u.pos))).normalized() if target != u.pos else Vector2.ZERO
	var travel := 0.0
	var proj := DataRegistry.get_entry("effects", e.get("projectile", ""))
	var from_px := _tile_center(u.pos) + Vector2(0, -10)
	var center: Vector2i = e.get("center", target)
	var to_px := _tile_center(center) + Vector2(0, -6)
	if not proj.is_empty():
		travel = from_px.distance_to(to_px) / (float(proj.get("speed", 12)) * UNIT_BOX)
	var impact_t := _clock + hit_t + travel
	if skip_fx:
		return 0.0
	_highlight = e.tiles
	_hostile_area = u.team == "b" and e.tiles.size() > 1 and DB.get_entry("skills", e.skill).get("targets", "enemies") == "enemies"
	_impact_at = impact_t
	_sounds.append([_clock + maxf(0.0, hit_t - 0.1), heard[0]])
	if heard[1] != "":
		_sounds.append([impact_t, heard[1]])
	_highlight_until = impact_t + (0.22 if _hostile_area else 0.1)
	_highlight_color = Color(1, 0.5, 0.15, 0.55) if e.get("element", "") == "fire" else Color(1, 1, 0.6, 0.35)
	if not proj.is_empty():
		# "per_tile": one projectile for every tile of the area (arrow rain).
		for t in (e.tiles if proj.get("per_tile", false) else [center]):
			_fx.append({"kind": "projectile", "def": proj, "t0": _clock + hit_t, "dur": travel, "from": from_px, "to": to_px + _tile_center(t) - _tile_center(center)})
	var impact := DataRegistry.get_entry("effects", e.get("impact", ""))
	if not impact.is_empty():
		var radius_mult := 1.8 if e.tiles.size() > 1 else 1.0
		_fx.append({"kind": "burst", "def": impact, "t0": impact_t, "dur": float(impact.get("duration", 0.4)),
			"pos": to_px, "radius_mult": radius_mult, "seed": e.uid * 31 + int(_clock * 100)})
	if e.skill != CombatantFactory.BASIC_ID and not e.get("repeat", false):
		_float(u.pos, e.skill_name, Color.WHITE, 0.9)
	var anim_rest := maxf(0.0, frames * u.frame_time - landed - hit_t) * 0.3
	return hit_t + travel + anim_rest + 0.04


## Sheet row for an action animation: LPC names map to sheet rows where the sheet has them
## (spellcast -> cast), everything else falls back to "attack". A skill's optional "sheet_anim"
## (data/skills) picks its own row first, e.g. "strong_shot" for Starker Schuss.
func _sheet_anim(ms: Dictionary, anim: String) -> String:
	var row: String = {"spellcast": "cast"}.get(anim, anim)
	return row if _sheet_has(ms, row) else "attack"


## Isometric sheets have per-direction rows "<anim>_front" (facing down-right) and "<anim>_back"
## (facing up-right), mirrored for the left-facing directions; plain "<anim>" rows serve all directions.
func _sheet_has(ms: Dictionary, anim: String) -> bool:
	return ms.frames.has(anim) or ms.frames.has(anim + "_front")


func _sheet_row(u: Dictionary, anim: String) -> String:
	var side := "back" if u.facing.x < 0 or u.facing.y < 0 else "front"
	if u.msprite.frames.has(anim + "_" + side):
		return anim + "_" + side
	return anim if u.msprite.frames.has(anim) else anim + "_front"


func _sheet_frames(u: Dictionary, anim: String) -> int:
	return int(u.msprite.frames.get(_sheet_row(u, anim), 1))


## Facing on the grid (dominant axis) for iso sheets, plus the LPC/monster direction by where the
## move points on screen: right/left from the screen x, up/down only for straight vertical moves.
func _face(u: Dictionary, d: Vector2i) -> void:
	if d == Vector2i.ZERO:
		return
	u.facing = Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	var sx := d.x - d.y
	if sx != 0:
		u.dir = LayeredSprite.DIR_RIGHT if sx > 0 else LayeredSprite.DIR_LEFT
	elif u.msprite.is_empty():
		u.dir = LayeredSprite.DIR_DOWN if d.x + d.y > 0 else LayeredSprite.DIR_UP


func _float(pos: Vector2i, text: String, color: Color, size_mult: float = 1.0) -> void:
	_floaters.append({"pos": pos, "text": text, "color": color, "t0": _clock, "size": size_mult})


## Drops all running effects (used after instant fights).
func clear_fx() -> void:
	_fx.clear()
	_floaters.clear()
	_highlight = []
	for uid in units:
		units[uid].move_t0 = -10.0
		if not units[uid].anim_hold:
			units[uid].anim = ""


func _process(delta: float) -> void:
	cast.tick(delta)
	if not cast.tiles.is_empty():
		_warning_field.age += delta  # Keep the light slow even at 4x playback.
	_clock += delta * time_scale
	_update_zoom_target()
	_z = lerpf(_z, _z_target, 1.0 - exp(-delta * 4.0 * time_scale))
	if absf(_z - _z_target) < 0.004:
		_z = _z_target
	if _clock >= _cam_manual_until:
		_focus = _focus.lerp(_focus_target(), 1.0 - exp(-delta * 3.0 * time_scale))
	for s in _sounds.filter(func(x): return x[0] <= _clock):
		_sounds.erase(s)
		_hear(s[1])
	_fx = _fx.filter(func(f): return _clock < f.t0 + f.dur + 0.05)
	_floaters = _floaters.filter(func(f): return _clock - f.t0 < 0.8)
	queue_redraw()


# --- Camera -----------------------------------------------------------------------

## Jumps to the framing of all units (new battle, changed screen size).
func snap_camera() -> void:
	_closer_since = -1.0
	_z_target = _fitting_zoom(1.0)
	_z = _z_target
	_focus = _focus_target()


## Map area taken by the living units.
func _units_box() -> Rect2:
	var box := Rect2()
	var first := true
	for uid in units:
		var u: Dictionary = units[uid]
		if not u.alive:
			continue
		var p := _tile_center(Vector2(u.pos))
		var r := Rect2(p - Vector2(20, 48), Vector2(40, 60))
		box = r if first else box.merge(r)
		first = false
	return box


## The part of the view not covered by controls.
func _free_rect() -> Rect2:
	return Rect2(inset_begin, (size - inset_begin - inset_end).max(Vector2(40, 40)))


func _focus_target() -> Vector2:
	var box := _units_box()
	var focus := box.get_center()
	var free := _free_rect().size / _z_target
	# Only if the field is too wide even for the smallest zoom: stay with the acting unit.
	if (box.size.x > free.x + 1.0 or box.size.y > free.y + 1.0) and units.has(actor_uid):
		focus = _tile_center(Vector2(units[actor_uid].pos)) - Vector2(0, 12)
	return focus


## Screen pixels per interface pixel (window stretch).
func _pixel_scale() -> float:
	return maxf(1.0, get_tree().root.get_final_transform().get_scale().x) if is_inside_tree() else 1.0


## Largest zoom that shows all living units. Steps of whole screen pixels keep the pixel art
## even; only very wide spread units get an uneven, smaller zoom. margin > 1 asks for spare room.
func _fitting_zoom(margin: float) -> float:
	var free := _free_rect().size
	var box := _units_box().size.max(MIN_VISIBLE) * margin
	var px := _pixel_scale()
	var fit := minf(free.x / box.x, free.y / box.y) * px
	return (floorf(fit) if fit >= 2.0 else maxf(fit, 1.0)) / px


## Zooms out at once when a unit would leave the picture, but closer only after the units have
## stayed together for a while, so the picture stays calm.
func _update_zoom_target() -> void:
	var fit := _fitting_zoom(1.0)
	if fit < _z_target:
		_z_target = fit
		_closer_since = -1.0
	elif _fitting_zoom(1.1) > _z_target:
		if _closer_since < 0.0:
			_closer_since = _clock
		elif _clock - _closer_since > 1.2:
			_z_target = _fitting_zoom(1.1)
			_closer_since = -1.0
	else:
		_closer_since = -1.0


## Top-left of the visible part of the map (map pixels). Stops at the map edges, but lets the map
## move out from under the controls; a map smaller than the free area is centred in it.
func _cam_pos() -> Vector2:
	var m := _map_size()
	var free := _free_rect()
	var out := _focus - free.get_center() / _z
	for i in 2:
		if m[i] <= free.size[i] / _z:
			out[i] = m[i] / 2.0 - free.get_center()[i] / _z
		else:
			out[i] = clampf(out[i], -free.position[i] / _z, m[i] - free.end[i] / _z)
	return out


## draw_set_transform in map pixels (applies the zoom).
func _xf(pos: Vector2, scl := Vector2.ONE) -> void:
	draw_set_transform(pos * _z, 0, scl * _z)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_focus = _cam_pos() + _free_rect().get_center() / _z - event.relative / _z
		_cam_manual_until = _clock + 3.0 * time_scale
		accept_event()


# --- Drawing ----------------------------------------------------------------------

## Screen position of a tile's centre (fractional tiles allowed, for movement).
func _iso(p: Vector2) -> Vector2:
	return Vector2((grid_h + RING) * TILE_W / 2.0 + (p.x - p.y) * TILE_W / 2.0,
		HEADROOM + TILE_H / 2.0 + (p.x + p.y + 2 * RING) * TILE_H / 2.0)


func _tile_center(p: Vector2) -> Vector2:
	return _iso(p) - Vector2(0, LEVEL_PX * _level(Vector2i(p.round())))


func _diamond(p: Vector2) -> PackedVector2Array:
	var c := _tile_center(p)
	return PackedVector2Array([c + Vector2(0, -TILE_H / 2.0), c + Vector2(TILE_W / 2.0, 0),
		c + Vector2(0, TILE_H / 2.0), c + Vector2(-TILE_W / 2.0, 0)])


func _unit_tile_pos(u: Dictionary) -> Vector2:
	var t := clampf((_clock - u.move_t0) / MOVE_TIME, 0.0, 1.0)
	return u.from.lerp(Vector2(u.pos), t)


## Match the position in the replay. The logical destination is set before walking starts.
func in_danger(u: Dictionary) -> bool:
	return cast.tiles.has(Vector2i(_unit_tile_pos(u).round()))


func _exposed() -> int:
	var count := 0
	for u in units.values():
		if u.alive and u.team == "a" and in_danger(u):
			count += 1
	return count


func _draw_cast(offset: Vector2) -> void:
	if not cast.tiles.is_empty():
		for u in units.values():
			if u.alive and u.team == "a":
				var foot := (_tile_center(_unit_tile_pos(u)) + offset) * _z
				var at := foot - Vector2(0, (UNIT_BOX if u.minion else 52) * _z + 12)
				if at.y < cast_bounds.end.y + 8:
					at = foot + Vector2(0, 8 * _z + 10)
				EnemyCast.badge(self, at.round(), in_danger(u), 1.1)
	if cast_bounds.size.x > 0:
		cast.draw_bar(self, cast_bounds, _exposed())


func _draw() -> void:
	var step := _z * _pixel_scale()
	var offset := -(_cam_pos() * step).round() / step
	if _clock < _screen_shake_until:
		offset += (Vector2(sin(_clock * 90.0), cos(_clock * 70.0)) * _screen_shake_amp).round()
	_draw_offset = offset
	_xf(offset)
	if _terrain.is_empty():
		_draw_plain_ground()
		if _clock < _highlight_until:
			for t in _highlight:
				_draw_highlight(t)
	_draw_world(offset)
	_draw_obscured(offset)
	for f in _fx:
		if _clock >= f.t0:
			if f.kind == "projectile":
				_draw_projectile(f)
			else:
				_draw_burst(f)
	# Texts keep their size at every zoom, so they stay readable.
	draw_set_transform(Vector2.ZERO)
	var font := get_theme_default_font()
	for f in _floaters:
		var age: float = _clock - f.t0
		var p := (_tile_center(Vector2(f.pos)) + Vector2(0, -22 - 14 * age - float(f.get("lift", 0.0))) + offset) * _z - Vector2(60, 0)
		var size := int(round(9 * f.size))
		var col: Color = f.color
		col.a = clampf(1.6 - age * 2.0, 0, 1)
		draw_string_outline(font, p, f.text, HORIZONTAL_ALIGNMENT_CENTER, 120, size, 3, Color(0, 0, 0, 0.8 * col.a))
		draw_string(font, p, f.text, HORIZONTAL_ALIGNMENT_CENTER, 120, size, col)
	if cast.visible():
		_draw_cast(offset)


## Ground without terrain data: a plain green slab with a checker pattern.
func _draw_plain_ground() -> void:
	var depth := Vector2(0, 5)
	var left := _iso(Vector2(-0.5, grid_h - 0.5))
	var front := _iso(Vector2(grid_w - 0.5, grid_h - 0.5))
	var right := _iso(Vector2(grid_w - 0.5, -0.5))
	draw_colored_polygon(PackedVector2Array([left, front, front + depth, left + depth]), Color("#2c4a2a"))
	draw_colored_polygon(PackedVector2Array([front, right, right + depth, front + depth]), Color("#233d22"))
	for y in grid_h:
		for x in grid_w:
			var c := Color("#3d6b3a") if (x + y) % 2 == 0 else Color("#447541")
			draw_colored_polygon(_diamond(Vector2(x, y)), c)
			_draw_zone(Vector2i(x, y))


func _draw_unit(uid: int, u: Dictionary, offset: Vector2) -> void:
	if u.has("gone"):
		return
	var tp := _unit_tile_pos(u)
	var walk := clampf((_clock - u.move_t0) / MOVE_TIME, 0.0, 1.0)
	var foot := _iso(tp) - Vector2(0, LEVEL_PX * lerpf(_stand(Vector2i(u.from.round())), _stand(u.pos), walk))
	if u.leap and walk < 1.0:
		foot.y -= LEAP_PX * 4.0 * walk * (1.0 - walk)
	elif u.alive and u.statuses.has("airborne"):
		foot.y -= LEAP_PX * 0.6
	var tile := Rect2(foot.x - UNIT_BOX / 2.0, foot.y + 3 - UNIT_BOX, UNIT_BOX, UNIT_BOX)
	var center := tile.get_center()
	var anim_age: float = _clock - u.anim_t0
	var frames: int = LayeredSprite.ANIM_FRAMES.get(u.anim, 5)
	if not u.msprite.is_empty():
		frames = _sheet_frames(u, u.anim if _sheet_has(u.msprite, u.anim) else "idle")
	var anim_running: bool = u.anim != "" and (u.anim_hold or anim_age < frames * u.frame_time)
	var shake := Vector2.ZERO
	if _clock < u.shake_until:
		shake.x = sin(_clock * 120.0) * 1.5
	var flash: bool = _clock < u.flash_until
	var modulate := Color(2, 2, 2, 1) if flash else Color.WHITE
	if u.tint != "" and not flash:
		modulate = Color(u.tint)
	if _ghost > 0.0:
		modulate.a = _ghost
	if not u.alive and anim_age > frames * u.frame_time:
		modulate.a = clampf(1.0 - (anim_age - frames * u.frame_time) * 0.8, 0.35, 1.0)

	if u.alive and _ghost == 0.0:
		_xf(offset + Vector2(center.x, tile.end.y - 4), Vector2(1, 0.45))
		var radius := 14 if u.boss else 8
		if uid == cast.uid and not cast.tiles.is_empty():
			_warning_field.draw_source(self, radius)
		else:
			var shadow := Color(1, 1, 0.5, 0.8) if uid == actor_uid else Color(0, 0, 0, 0.35)
			if u.casting != "":
				shadow = Color(CAST_COLOR, 0.7 + 0.3 * sin(_clock * 10.0))
			draw_circle(Vector2.ZERO, radius, shadow)
		_xf(offset)

	if not u.msprite.is_empty():
		_draw_sheet_unit(u, tile, shake, anim_running, anim_age, frames, modulate)
	elif u.sprite.is_empty():
		_draw_square_unit(u, tile, shake, flash, anim_running, anim_age, modulate)
	else:
		var dest := Rect2(center.x - 32 * SPRITE_SCALE + shake.x, tile.end.y - 3 - 64 * SPRITE_SCALE, 64 * SPRITE_SCALE, 64 * SPRITE_SCALE)
		if anim_running and LayeredSprite.ANIM_FRAMES.has(u.anim):
			var frame := mini(int(anim_age / FRAME_TIME), frames - 1)
			for o in _outline_offsets():
				LayeredSprite.draw_layers_anim(self, u.sprite, Rect2(dest.position + o, dest.size), u.dir, u.anim, frame, _outline_color(modulate))
			LayeredSprite.draw_layers_anim(self, u.sprite, dest, u.dir, u.anim, frame, modulate)
		else:
			var walk_frame := 0
			if _clock - u.move_t0 < MOVE_TIME:
				walk_frame = 1 + int((_clock - u.move_t0) / MOVE_TIME * 8.0) % 8
			for o in _outline_offsets():
				LayeredSprite.draw_layers(self, u.sprite, Rect2(dest.position + o, dest.size), u.dir, walk_frame, Rect2(0, 0, 64, 64), _outline_color(modulate))
			LayeredSprite.draw_layers(self, u.sprite, dest, u.dir, walk_frame, Rect2(0, 0, 64, 64), modulate)
	if u.alive:
		var bar := Rect2(tile.position.x + 3, tile.end.y + 1, UNIT_BOX - 6, 2)
		draw_rect(bar, Color(0.15, 0.15, 0.15))
		draw_hp(self, u, bar, TEAM_COLORS[u.team])
		# One coloured dot per active status below the HP bar.
		for i in u.statuses.size():
			var dot := Rect2(tile.position.x + 3 + i * 5, tile.end.y + 4, 4, 3)
			draw_rect(dot.grow(1), Color(0, 0, 0, 0.7))
			draw_rect(dot, STATUS_COLORS.get(u.statuses[i], Color.WHITE))


## Briefly leave the lost HP behind the new fill, also visible on the portrait.
func draw_hp(canvas: CanvasItem, u: Dictionary, bar: Rect2, color: Color) -> void:
	var frac := clampf(float(u.hp) / u.max_hp, 0.0, 1.0)
	var left := clampf((u.flash_until + 0.48 - _clock) / 0.48, 0.0, 1.0)
	if left > 0 and u.has("before_hit") and u.before_hit > u.hp:
		var loss := bar
		loss.size.x *= lerpf(frac, float(u.before_hit) / u.max_hp, left)
		canvas.draw_rect(loss, Color("#ffe4aa"))
	bar.size.x *= frac
	if frac > 0.0:
		canvas.draw_rect(bar, color)


## Single-sheet units (data/monsters "sprite", or a character's "battle_sheet"): one row per animation,
## by default idle, walk, attack, death ("rows" overrides the order and may add cast / hit);
## drawn facing right, mirrored when facing left. Without a death row they squash and fade.
func _draw_sheet_unit(u: Dictionary, tile: Rect2, shake: Vector2, anim_running: bool, anim_age: float, frames: int, modulate: Color) -> void:
	var ms: Dictionary = u.msprite
	var tex := sheet_texture(ms)
	if tex == null:
		return
	var cell := Vector2(float(ms.cell[0]), float(ms.cell[1]))
	var scale := float(ms.get("scale", 0.75))
	var row_names: Array = ms.get("rows", ["idle", "walk", "attack", "death"])
	var anim := "idle"
	var has_death := _sheet_has(ms, "death")
	if not u.alive:
		anim = "death" if has_death else "idle"
	elif anim_running and _sheet_has(ms, u.anim):
		anim = u.anim
	elif _clock - u.move_t0 < MOVE_TIME:
		anim = u.leap_anim if u.leap else "walk"
	var row_name := _sheet_row(u, anim)
	var n := int(ms.frames.get(row_name, 1))
	var frame := 0
	if anim == "walk":
		frame = int((_clock - u.move_t0) / MOVE_TIME * float(n)) % n
	elif anim == "idle":
		frame = int(_clock / float(ms.get("idle_time", 0.15))) % n
	elif u.leap and u.alive and not anim_running:
		frame = mini(int(ms.get("hit_frames", {}).get("attack", 1)), n - 1)  # stretched pose in the air
	else:
		frame = mini(int(anim_age / u.frame_time), n - 1)
	var row := row_names.find(row_name)
	var size := cell * scale
	var foot := float(ms.get("foot", cell.y)) * scale
	var dest := Rect2(tile.get_center().x - size.x / 2 + shake.x, tile.end.y - 3 - foot, size.x, size.y)
	var hover := float(ms.get("hover", 0))
	if hover > 0 and u.alive:
		# Flying monsters float above their shadow with a slow bob.
		dest.position.y -= hover + roundf(sin(_clock * 4.0 + float(u.pos.x)) * 1.5)
	if not u.alive and not has_death:
		var k := clampf(anim_age / 0.35, 0, 1)
		dest = Rect2(dest.position.x - 2 * k, dest.end.y - dest.size.y * (1 - 0.6 * k), dest.size.x + 4 * k, dest.size.y * (1 - 0.6 * k))
	var src := Rect2(frame * cell.x, row * cell.y, cell.x, cell.y)
	var mirrored: bool = u.dir == LayeredSprite.DIR_LEFT
	# Held items: [art, grip] for the weapon (right hand / bow hand), the off-hand item (shield in
	# the left hand, quiver on the back) and the hat / helmet at the head anchor ("headgrips").
	# Face "in" shows the item's second image: the other side of a shield, quiver or hat ("back"),
	# a bow's drawn state ("drawn"); off-hand items and hats default to it in the rows seen from behind.
	var held := []
	for slot in [["weapon", "grips", false], ["offhand", "offgrips", true], ["head", "headgrips", true]]:
		var g := _weapon_grip(ms, row_name, frame, slot[0], slot[1])
		if g.is_empty():
			continue
		var art: Dictionary = ms[slot[0]]
		var face := String(g[4]) if g.size() > 4 else ("in" if slot[2] and row_name.ends_with("_back") else "out")
		if face == "in":
			art = _alt_art(art)
		held.append([art, g])
	for h in held:
		if String(h[1][3]) == "back":
			_draw_weapon(h[0], h[1], dest, scale, mirrored, modulate)
	if mirrored:
		# Mirror around the sprite's centre line.
		var cx := dest.get_center().x
		_xf(_draw_offset + Vector2(2.0 * cx, 0), Vector2(-1, 1))
		_draw_outlined(tex, dest, src, modulate)
		_xf(_draw_offset)
	else:
		_draw_outlined(tex, dest, src, modulate)
	for h in held:
		if String(h[1][3]) != "back":
			_draw_weapon(h[0], h[1], dest, scale, mirrored, modulate)


## Swappable weapons: a sheet drawn without weapon has "grips" { row: [[x, y, angle, layer] or null per
## frame] } (hand position in cell pixels, rotation in degrees clockwise from the weapon image's own
## 45 degree pose, "front"/"back" of the body). The equipped item's "art" arrives as msprite.weapon.
## "offgrips" (same format) is the left hand for the off-hand item (msprite.offhand, e.g. a shield,
## angle 0 = upright as drawn). Optional extra entries per frame: [.., face, width, height]:
## face "out"/"in" = which side of a shield shows (default: inner side in rows seen from behind),
## width / height in percent = item turned around its upright / cross axis (negative = mirrored).
## Returns [] when nothing is to be drawn (no weapon, no grip for this frame).
func _weapon_grip(ms: Dictionary, row_name: String, frame: int, art_key := "weapon", grips_key := "grips") -> Array:
	if not ms.has(art_key) or not ms.has(grips_key):
		return []
	var frames: Array = ms[grips_key].get(row_name, [])
	if frame >= frames.size() or frames[frame] == null:
		return []
	return frames[frame]


func _draw_weapon(art: Dictionary, grip: Array, dest: Rect2, scale: float, mirrored: bool, modulate: Color) -> void:
	var tex := _monster_texture(String(art.get("sprite", "")))
	if tex == null:
		return
	var z := _z
	var unit := Transform2D(0.0, Vector2(z, z), 0.0, _draw_offset * z)
	if mirrored:
		var cx := dest.get_center().x
		unit = unit * Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(2.0 * cx, 0))
	var hand := dest.position + Vector2(float(grip[0]), float(grip[1])) * scale
	var wg: Array = art.get("grip", [0, 0])
	# Optional turn around the item's own axes: width / height in percent (negative = mirrored).
	var sx := squash(grip, 5)
	var sy := squash(grip, 6)
	var local := Transform2D(deg_to_rad(float(grip[2])), Vector2(scale, scale), 0.0, hand) \
		* Transform2D(0.0, Vector2(sx, sy), 0.0, Vector2.ZERO) \
		* Transform2D(0.0, -Vector2(float(wg[0]) + 0.5, float(wg[1]) + 0.5))
	draw_set_transform_matrix(unit * local)
	for o in _outline_offsets():
		draw_texture(tex, o, _outline_color(modulate))
	draw_texture(tex, Vector2.ZERO, modulate)
	_xf(_draw_offset)


func _alt_art(art: Dictionary) -> Dictionary:
	var out := art.duplicate()
	if art.has("back"):
		out["sprite"] = art.back
		out["grip"] = art.get("back_grip", art.get("grip", [0, 0]))
	elif art.has("drawn"):
		out["sprite"] = art.drawn.sprite
		out["grip"] = art.drawn.get("grip", art.get("grip", [0, 0]))
	return out


static func squash(grip: Array, i: int) -> float:
	if grip.size() <= i:
		return 1.0
	var v := float(grip[i]) / 100.0
	return signf(v) * maxf(absf(v), 0.1) if v != 0.0 else 1.0


## Unit outline (data/balance.json view/outline): the sprite's silhouette drawn in the outline colour
## at 1..width pixel offsets before the sprite itself. Same look for AI sheets, LPC figures, monsters.
func _outline_offsets() -> Array:
	if _ghost > 0.0:
		return []  # the see-through copy has no outline (it would darken the whole figure)
	var w := int(_outline.get("width", 0))
	var out: Array = []
	for r in range(1, w + 1):
		out.append_array([Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)])
		if _outline.get("diagonal", false):
			out.append_array([Vector2(r, r), Vector2(-r, r), Vector2(r, -r), Vector2(-r, -r)])
	return out


func _outline_color(modulate: Color) -> Color:
	var c := Color(_outline.get("color", "#000000"))
	c.a = float(_outline.get("alpha", 1.0)) * clampf(modulate.a, 0.0, 1.0)
	return c


func _draw_outlined(tex: Texture2D, dest: Rect2, src: Rect2, modulate: Color) -> void:
	for o in _outline_offsets():
		draw_texture_rect_region(tex, Rect2(dest.position + o, dest.size), src, _outline_color(modulate))
	draw_texture_rect_region(tex, dest, src, modulate)


## A unit's sheet with its armour tint; null if the file is missing.
func sheet_texture(ms: Dictionary) -> Texture2D:
	var tex := _monster_texture(ms.get("file", "res://assets/sprites/monsters/%s.png" % ms.sheet))
	if ms.has("recolor") and tex != null:
		tex = SpriteRecolor.texture(ms.get("file", ""), tex, ms.get("color_groups", {}), ms.recolor)
	return tex


var _monster_tex := {}


func _monster_texture(path: String) -> Texture2D:
	if not _monster_tex.has(path):
		_monster_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _monster_tex[path]


## Placeholder monsters: coloured square that lunges towards its target and squashes when defeated.
func _draw_square_unit(u: Dictionary, tile: Rect2, shake: Vector2, flash: bool, anim_running: bool, anim_age: float, modulate: Color) -> void:
	var r := Rect2(tile.position.x + 3, tile.position.y + 2, UNIT_BOX - 6, UNIT_BOX - 7)
	if anim_running and u.anim == "lunge":
		var k := sin(clampf(anim_age / (5 * FRAME_TIME), 0, 1) * PI)
		r.position += u.lunge_to * 6.0 * k
	if not u.alive:
		var k := clampf(anim_age / 0.35, 0, 1)
		r = Rect2(r.position.x - 2 * k, r.end.y - r.size.y * (1 - 0.7 * k), r.size.x + 4 * k, r.size.y * (1 - 0.7 * k))
	r.position += shake
	var col: Color = Color.WHITE if flash else u.color
	col.a = modulate.a
	draw_rect(r, col)
	if u.alive:
		draw_rect(r, TEAM_COLORS[u.team], false, 1.0)
		draw_string(get_theme_default_font(), Vector2(r.position.x, r.position.y + 12), u.label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, Color.WHITE)


func _draw_projectile(f: Dictionary) -> void:
	var d: Dictionary = f.def
	var t := clampf((_clock - f.t0) / maxf(f.dur, 0.001), 0.0, 1.0)
	var arc := float(d.get("arc", 0))
	var pos := _arc_point(f, t, arc)
	var ahead := _arc_point(f, clampf(t + 0.05, 0, 1), arc)
	var dir: Vector2 = (ahead - pos).normalized() if ahead != pos else (f.to - f.from).normalized()
	var color := Color(d.get("color", "#ffffff"))
	var size := float(d.get("size", 4))
	var orb: bool = d.get("shape", "") == "orb"
	if d.has("trail"):
		var trail := Color(d.trail)
		for i in range(1, 5):
			trail.a = 0.5 - i * 0.1
			draw_circle(_arc_point(f, clampf(t - i * 0.04, 0, 1), arc), maxf(1.0, (size if orb else 2.0) * (1.0 - i * 0.18)), trail)
	if orb:
		draw_circle(pos, size * 1.8, Color(color, 0.25))
		draw_circle(pos, size, color)
		draw_circle(pos, size * 0.45, Color(1, 1, 0.9))
	else:
		draw_line(pos - dir * size, pos, color, 1.5)
		draw_line(pos, pos - dir * 3 + dir.orthogonal() * 2, color, 1.0)
		draw_line(pos, pos - dir * 3 - dir.orthogonal() * 2, color, 1.0)


func _arc_point(f: Dictionary, t: float, arc: float) -> Vector2:
	return f.from.lerp(f.to, t) + Vector2(0, -arc * 4.0 * t * (1.0 - t))


func _draw_burst(f: Dictionary) -> void:
	var d: Dictionary = f.def
	var t := clampf((_clock - f.t0) / maxf(f.dur, 0.001), 0.0, 1.0)
	var ease_t := 1.0 - pow(1.0 - t, 2.0)
	var radius := float(d.get("radius", 10)) * float(f.radius_mult)
	var c1 := Color(d.get("color", "#ffffff"))
	var c2 := Color(d.get("color2", "#ffffff"))
	draw_arc(f.pos, maxf(0.5, radius * ease_t), 0, TAU, 20, Color(c2, (1.0 - t) * 0.8), 1.5)
	if t < 0.3:
		draw_circle(f.pos, radius * 0.5 * (1.0 - t / 0.3), Color(c2, 0.6))
	var n := int(d.get("particles", 8))
	for i in n:
		var h := absi(hash([f.seed, i]))
		var ang := TAU * i / n + float(h % 100) / 100.0 * 0.6
		var dist := radius * ease_t * (0.6 + float((h >> 8) % 100) / 250.0)
		var p: Vector2 = f.pos + Vector2(cos(ang), sin(ang)) * dist + Vector2(0, -6.0 * t)
		var col := c2.lerp(c1, t)
		col.a = 1.0 - t
		draw_circle(p, maxf(0.6, 2.2 * (1.0 - t)), col)

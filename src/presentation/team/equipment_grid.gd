class_name EquipmentGrid
extends Control
## The equipment as framed tiles in a fixed raster, ordered as on the body: head on top, both hands at
## the sides of the armor, gloves, belt and shoes below. Quivers and capes count as the second hand's item.

signal slot_tapped(slot: String)

const COLUMNS := 4
const ROWS := 3
## slot, column, row, columns wide
const TILES := [["ear1", 0, 0, 1], ["head", 1, 0, 1], ["neck", 2, 0, 1], ["ear2", 3, 0, 1],
	["weapon", 0, 1, 1], ["armor", 1, 1, 2], ["offhand", 3, 1, 1],
	["hands", 0, 2, 1], ["belt", 1, 2, 2], ["feet", 3, 2, 1]]
## Size of a tile, its caption and the gap, in design units.
const TILE := Vector2(118, 104)
const CAPTION := 20.0
const GAP := 8.0
const DESIGN := Vector2(COLUMNS * TILE.x + (COLUMNS - 1) * GAP, ROWS * (TILE.y + CAPTION) + (ROWS - 1) * GAP)

var c: CharacterData
var _press := Vector2.INF


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func two_handed(ch: CharacterData) -> bool:
	return ch.weapon_id != "" and int(InventoryModel.category_value(ch.weapon_id, "hands", 1)) >= 2


## What a tile shows: { "item", "types" (what may go there), "state": "" / "none" (the class has nothing
## for it) / "both" (the weapon needs the second hand too) }. A two-handed weapon leaves room only for
## what is worn on the back, e.g. a quiver beside the bow.
static func tile(ch: CharacterData, slot: String) -> Dictionary:
	var item := GameState.worn_in(ch, slot)
	var types := GameState.slot_types(ch, slot)
	if slot == "offhand" and two_handed(ch):
		types = types.filter(func(t): return DB.get_entry("item_categories", t).get("anchor", "hand") == "back")
		if types.is_empty():
			return {"item": ch.weapon_id, "types": [], "state": "both"}
	return {"item": item, "types": types, "state": "none" if types.is_empty() else ""}


static func caption(slot: String) -> String:
	return Loc.t("ui.slotname." + slot)


func _k() -> float:
	return minf(size.x / DESIGN.x, size.y / DESIGN.y)


func _rect(t: Array) -> Rect2:
	var k := _k()
	var at := Vector2(t[1] * (TILE.x + GAP), t[2] * (TILE.y + CAPTION + GAP))
	var box := Vector2(t[3] * TILE.x + (t[3] - 1) * GAP, TILE.y)
	var r := Rect2(((size - DESIGN * k) / 2.0 + at * k), box * k)
	return Rect2(r.position.round(), r.size.round())


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press = event.global_position
	elif event.global_position.distance_to(_press) <= 8:
		for t: Array in TILES:
			if _rect(t).grow_side(SIDE_BOTTOM, CAPTION * _k()).has_point(event.position):
				slot_tapped.emit(t[0])
				return


func _draw() -> void:
	if c != null:
		for t: Array in TILES:
			_draw_tile(t, tile(c, t[0]))


func _draw_tile(t: Array, what: Dictionary) -> void:
	var k := _k()
	var r := _rect(t)
	var u := maxf(1.0, roundf(2.0 * k))
	var off: bool = what.state != ""
	var worn: bool = what.item != "" and not off
	# A stepped frame like the paper windows: dark edge, wood, dark edge, field.
	var wood := PaperBox.GOLD if worn else Color("#b08d5c")
	draw_rect(r.grow_individual(-u, 0, -u, 0), PaperBox.EDGE)
	draw_rect(r.grow_individual(0, -u, 0, -u), PaperBox.EDGE)
	draw_rect(r.grow(-u), wood if not off else Color("#cdb68c"))
	draw_rect(Rect2(r.position + Vector2(u, u), Vector2(r.size.x - 2 * u, u)), wood.lightened(0.45))
	draw_rect(r.grow(-3 * u), PaperBox.EDGE)
	draw_rect(r.grow(-4 * u), InventoryGrid.FIELD if not off else Color("#7a624a"))
	var room := r.grow(-6 * u)
	room = Rect2(room.get_center() - Vector2.ONE * room.size.y / 2.0, Vector2.ONE * room.size.y) if room.size.x > room.size.y else room
	if what.state == "none":
		var m := room.get_center()
		draw_line(m - Vector2(8, 8) * k, m + Vector2(8, 8) * k, Color(PaperBox.PAPER, 0.35), u)
		draw_line(m - Vector2(8, -8) * k, m + Vector2(8, -8) * k, Color(PaperBox.PAPER, 0.35), u)
	elif what.item != "":
		InventoryGrid.draw_item(self, what.item, room, off)
	else:
		InventoryGrid.draw_type(self, what.types[0], room, true)
	var font := PaperBox.font()
	var fs := maxi(8, roundi(17.0 * k))
	draw_string(font, Vector2(r.position.x, r.end.y + CAPTION * k * 0.8), caption(t[0]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, PaperBox.TEXT if worn else PaperBox.SOFT)

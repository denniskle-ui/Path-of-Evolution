class_name EquipmentGrid
extends Control
## The equipment as round places, all of the same size with the same gaps, ordered as on the body: jewels
## and head in a row of four, below it both hands beside the armor, then gloves, belt and shoes. Quivers and capes count as the second hand's item.

signal slot_tapped(slot: String)

## Places by kind: red for what strikes and guards, blue for clothes, green for jewels.
const KINDS := {"weapon": "weapon", "offhand": "weapon", "ear1": "jewel", "ear2": "jewel", "neck": "jewel", "belt": "jewel"}
## The three rows, each centred.
const TILES := [["ear1", "head", "neck", "ear2"], ["weapon", "armor", "offhand"], ["hands", "belt", "feet"]]
## Side of a tile, its caption and the gap, in design units.
const TILE := 94.0
const CAPTION := 22.0
const GAP := 12.0
const DESIGN := Vector2(4 * TILE + 3 * GAP, 3 * (TILE + CAPTION) + 2 * GAP)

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


func _rect(slot: String) -> Rect2:
	var k := _k()
	for row in TILES.size():
		var col: int = TILES[row].find(slot)
		if col >= 0:
			var left: float = (DESIGN.x - TILES[row].size() * (TILE + GAP) + GAP) / 2.0
			var at := Vector2(left + col * (TILE + GAP), row * (TILE + CAPTION + GAP))
			return Rect2(((size - DESIGN * k) / 2.0 + at * k).round(), Vector2.ONE * roundf(TILE * k))
	return Rect2()


static func slots() -> Array:
	return TILES[0] + TILES[1] + TILES[2]


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press = event.global_position
	elif event.global_position.distance_to(_press) <= 8:
		for slot in slots():
			if _rect(slot).grow_side(SIDE_BOTTOM, CAPTION * _k()).has_point(event.position):
				slot_tapped.emit(slot)
				return


func _draw() -> void:
	if c != null:
		for slot in slots():
			_draw_tile(slot, tile(c, slot))


func _draw_tile(slot: String, what: Dictionary) -> void:
	var k := _k()
	var r := _rect(slot)
	var u := maxf(1.0, roundf(2.0 * k))
	var off: bool = what.state != ""
	StyleArt.stamp(self, "round_" + KINDS.get(slot, "armor"), r, Color(0.6, 0.56, 0.5) if off else Color.WHITE)
	var room := r.grow(-6 * u)
	if what.state == "none":
		var m := room.get_center()
		draw_line(m - Vector2(8, 8) * k, m + Vector2(8, 8) * k, Color(PaperBox.PAPER, 0.35), u)
		draw_line(m - Vector2(8, -8) * k, m + Vector2(8, -8) * k, Color(PaperBox.PAPER, 0.35), u)
	elif what.item != "":
		InventoryGrid.draw_item(self, what.item, room, off)
	else:
		InventoryGrid.draw_type(self, what.types[0], room, true)
	var font := PaperBox.font()
	var fs := maxi(8, roundi(18.0 * k))
	draw_string(font, Vector2(r.position.x - GAP * k / 2.0, r.end.y + CAPTION * k * 0.8), caption(slot), HORIZONTAL_ALIGNMENT_CENTER, r.size.x + GAP * k, fs, PaperBox.TEXT)

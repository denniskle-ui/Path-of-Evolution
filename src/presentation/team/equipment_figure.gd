class_name EquipmentFigure
extends Control
## The outline of a person with the equipment slots where the things are worn. The off-hand item has
## two places: the free hand (shield, tome, hand crossbow, parry dagger) and the back (quiver, cape);
## a two-handed weapon takes the free hand as well.

## `anchor` tells the two places of the off-hand item apart ("hand" / "back"), "" for other slots.
signal slot_tapped(slot: String, anchor: String)

const DESIGN := Vector2(500, 560)
## slot, anchor, centre, size
const PLACES := [
	["ear1", "", Vector2(150, 58), Vector2(56, 56)], ["head", "", Vector2(250, 62), Vector2(78, 78)], ["ear2", "", Vector2(350, 58), Vector2(56, 56)],
	["neck", "", Vector2(250, 144), Vector2(56, 56)], ["armor", "", Vector2(250, 232), Vector2(96, 102)], ["belt", "", Vector2(250, 322), Vector2(96, 50)],
	["hands", "", Vector2(118, 252), Vector2(72, 72)], ["offhand", "back", Vector2(384, 178), Vector2(76, 84)],
	["weapon", "", Vector2(70, 384), Vector2(104, 136)], ["offhand", "hand", Vector2(430, 384), Vector2(104, 136)],
	["feet", "", Vector2(250, 508), Vector2(96, 72)]]
const BODY := Color("#d3b588")
const BODY_EDGE := Color("#b08d5c")

var c: CharacterData
## Slot whose choice is open, as "slot/anchor".
var chosen := ""
var _press := Vector2.INF


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Off-hand types of the class for one place.
static func offhand_types(ch: CharacterData, anchor: String) -> Array:
	return DB.get_entry("classes", ch.active_class_id).get("offhand_types", []).filter(func(t): return DB.get_entry("item_categories", t).get("anchor", "hand") == anchor)


static func two_handed(ch: CharacterData) -> bool:
	return ch.weapon_id != "" and int(InventoryModel.category_value(ch.weapon_id, "hands", 1)) >= 2


## What a place shows: { "item", "types" (what may go there), "state": "" / "none" (the class has nothing
## for it) / "both" (the weapon needs this hand too) }; {} = the place is left out.
static func place(ch: CharacterData, slot: String, anchor: String) -> Dictionary:
	var item := GameState.worn_in(ch, slot)
	if anchor == "":
		return {"item": item, "types": GameState.slot_types(ch, slot), "state": "" if not GameState.slot_types(ch, slot).is_empty() else "none"}
	var types := offhand_types(ch, anchor)
	var here := item if types.has(InventoryModel.type_of(item)) else ""
	if anchor == "back":
		return {} if types.is_empty() else {"item": here, "types": types, "state": ""}
	if two_handed(ch):
		return {"item": ch.weapon_id, "types": types, "state": "both"}
	return {"item": here, "types": types, "state": "none" if types.is_empty() else ""}


func _k() -> float:
	return minf(size.x / DESIGN.x, size.y / DESIGN.y)


func _rect(centre: Vector2, box: Vector2) -> Rect2:
	var k := _k()
	return Rect2((size - DESIGN * k) / 2.0 + (centre - box / 2.0) * k, box * k)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press = event.global_position
		return
	if event.global_position.distance_to(_press) > 8:
		return
	for p: Array in PLACES:
		if _rect(p[2], p[3]).has_point(event.position) and not place(c, p[0], p[1]).is_empty():
			slot_tapped.emit(p[0], p[1])
			return


func _draw() -> void:
	if c == null:
		return
	_draw_body(BODY_EDGE, 5.0)
	_draw_body(BODY, 0.0)
	for p: Array in PLACES:
		var what := place(c, p[0], p[1])
		if not what.is_empty():
			_draw_slot(p, what)


func _draw_body(color: Color, grow: float) -> void:
	var k := _k()
	var o := (size - DESIGN * k) / 2.0
	var limb := func(points: Array, width: float) -> void:
		for i in points.size():
			var at: Vector2 = o + points[i] * k
			draw_circle(at, (width / 2.0 + grow) * k, color)
			if i > 0:
				draw_line(o + points[i - 1] * k, at, color, (width + grow * 2.0) * k)
	limb.call([Vector2(250, 66)], 122.0)
	limb.call([Vector2(250, 110), Vector2(250, 150)], 50.0)
	limb.call([Vector2(190, 172), Vector2(136, 270), Vector2(104, 372)], 52.0)
	limb.call([Vector2(310, 172), Vector2(364, 270), Vector2(396, 372)], 52.0)
	limb.call([Vector2(214, 350), Vector2(206, 515)], 68.0)
	limb.call([Vector2(286, 350), Vector2(294, 515)], 68.0)
	limb.call([Vector2(196, 522), Vector2(178, 526)], 50.0)
	limb.call([Vector2(304, 522), Vector2(322, 526)], 50.0)
	limb.call([Vector2(196, 180), Vector2(304, 180)], 64.0)
	var torso := [Vector2(166, 176), Vector2(334, 176), Vector2(314, 290), Vector2(322, 356), Vector2(178, 356), Vector2(186, 290)]
	var middle := Vector2(250, 260)
	draw_colored_polygon(PackedVector2Array(torso.map(func(p): return o + (p + (p - middle).normalized() * grow) * k)), color)


func _draw_slot(p: Array, what: Dictionary) -> void:
	var k := _k()
	var r := _rect(p[2], p[3])
	r = Rect2(r.position.round(), r.size.round())
	var free: bool = what.item == ""
	var off: bool = what.state != ""
	var line := maxf(1.0, roundf(3.0 * k))
	draw_rect(r, Color(InventoryGrid.FIELD, 0.45 if what.state == "none" else 1.0))
	var edge := PaperBox.GOLD if not free else Color("#8f6f4a")
	draw_rect(r.grow(-line / 2.0), PaperBox.ACCENT if chosen == "%s/%s" % [p[0], p[1]] else Color(edge, 0.4) if off else edge, false, line)
	var room := r.grow(-7.0 * k)
	if what.state == "none":
		draw_line(room.position + room.size * 0.35, room.end - room.size * 0.35, Color(PaperBox.SOFT, 0.5), line)
	elif not free:
		InventoryGrid.draw_item(self, what.item, room, off)
	elif not what.types.is_empty():
		# What may go here: up to three kinds, one below the other in the high slots.
		var side := minf(room.size.x, room.size.y) if p[1] == "" else minf(room.size.x, room.size.y / maxi(1, mini(3, what.types.size())))
		if p[1] == "":
			InventoryGrid.draw_type(self, what.types[0], Rect2(room.get_center() - Vector2.ONE * side / 2.0, Vector2.ONE * side), true)
		else:
			for i in mini(3, what.types.size()):
				var middle := room.get_center().y + (i - (mini(3, what.types.size()) - 1) / 2.0) * side
				InventoryGrid.draw_type(self, what.types[i], Rect2(room.get_center().x - side / 2.0, middle - side / 2.0, side, side), true)

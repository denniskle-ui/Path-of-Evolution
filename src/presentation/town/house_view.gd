class_name HouseView
extends InteriorView
## A house that several places of the town share (data/houses), e.g. the inn with guild, tavern and
## house of healing. Every area has its own stages, drawn as pictures that lie over each other, and its
## own person to talk to. `entry` is always the area the player looks at.

## Guests who sit at the tables (assets/town/guests), everybody is there only once.
const SEATED: Array[String] = ["warrior", "knight", "herb_child", "archer", "old_man", "orc", "hooded", "girl"]
## Picture pixels from the pillow of a bed up to the mattress a patient sits on.
const BED_HEIGHT := 7.0
## Picture pixels from the feet of a figure up to where the blanket begins.
const WAIST := 22.0

var house: Dictionary
## area id -> {"sprite", "bubble"}
var _people := {}
var _spots: Array[Dictionary] = []
var _areas := HBoxContainer.new()
var _patients := ""
## Everybody in the house, those further down in the picture in front.
var _crowd: Node2D


## The house in which a place of the town lies, {} = it has its own.
static func of(place: String) -> Dictionary:
	for h in DB.get_all("houses"):
		if h.areas.has(place):
			return h
	return {}


func setup_area(p_house: Dictionary, area: String) -> void:
	house = p_house
	setup(DB.get_entry("interiors", area))


func _ready() -> void:
	add_child(_areas)
	_areas.add_theme_constant_override("separation", 4)
	for id in house.names:
		_button(_areas, Loc.name_of("town", id), _look_at.bind(id)).name = id
	super._ready()
	move_child(_areas, -1)
	_plate.text = Loc.t("house." + house.id)


func stage_of(area: String) -> int:
	return stages.get(area, GameState.house_stage(area))


func part(area: String) -> Dictionary:
	return house.areas[area][stage_of(area)]


func now() -> Dictionary:
	var views := {}
	for id in house.names:
		views[id] = part(id).view
	return {"size": house.size, "room": 256, "views": views}


func _build_house() -> void:
	for c in _world.get_children():
		c.queue_free()
	_fires.clear()
	_people.clear()
	_patients = ""
	var size_px := Vector2i(int(house.size[0]), int(house.size[1]))
	var depth_image := Image.create(size_px.x, size_px.y, false, Image.FORMAT_RGBA8)
	var found := {}
	for id in house.names:
		for l in part(id).layers:
			found[l.name] = l
	for id in house.order:
		var l: Dictionary = found[id]
		var file := "res://assets/town/houses/" + String(l.file)
		var picture := Sprite2D.new()
		picture.centered = false
		picture.texture = load(file + ".png")
		picture.position = Vector2(l.at[0], l.at[1])
		_world.add_child(picture)
		var d: Image = load(file + "_depth.png").get_image()
		d.convert(Image.FORMAT_RGBA8)
		depth_image.blit_rect_mask(d, d, Rect2i(Vector2i.ZERO, d.get_size()), Vector2i(int(l.at[0]), int(l.at[1])))
	var depth := ImageTexture.create_from_image(depth_image)
	_crowd = Node2D.new()
	_crowd.y_sort_enabled = true
	_world.add_child(_crowd)
	var shadow := TownView._shadow_texture()
	var place := house.merged({"grid": ways(), "doors": [house.door]})
	var walk := TownWalk.new(place.merged({"origin": [0, 0]}, true))
	var figures: Array = DB.get_entry("town", "home").walkers.duplicate()
	figures.shuffle()
	var seated := SEATED.duplicate()
	seated.shuffle()
	_spots.clear()
	for id in house.names:
		for s in part(id).spots:
			_spots.append({"area": id, "at": Vector2(s[0], s[1]), "back": s[2] > 0, "by": null})
	for id in house.names:
		for i in int(part(id).guests):
			var w := HouseGuest.new()
			w.setup(place, walk, Appearance.resolved_sheet(figures.pop_back()), depth, shadow)
			w.speed = randf_range(1.6, 2.4)  # tiles are half as big as outside
			w.spots = _spots
			w.area = id
			w.start()
			_crowd.add_child(w)
		_add_seated(id, seated, depth)
		for s in part(id).staff:
			if s.has("person"):
				var at := Vector2(s.at[0], s.at[1])
				_make_keeper(s.person, at, TownWalker.ground_height(place, at), place, depth, shadow)[1].queue_free()
				continue
			var w := TownWalker.new()
			w.setup(place, walk, Appearance.resolved_sheet(s.sheet), depth, shadow)
			w.tile = Vector2(s.at[0], s.at[1])
			w.stays = true
			_crowd.add_child(w)
		if not part(id).keeper.is_empty():
			_add_person(id, place, depth, shadow)
		for f in part(id).fires:
			_add_fire(f)
	_keeper = _people[entry.id].sprite if _people.has(entry.id) else null


## All walkable cells of the built areas, one text per row.
func ways() -> Array:
	var out: Array = part(house.names[0]).grid.duplicate()
	for i in range(1, house.names.size()):
		var more: Array = part(house.names[i]).grid
		for y in out.size():
			var row: String = out[y]
			for x in row.length():
				if more[y][x] == "#":
					row[x] = "#"
			out[y] = row
	return out


func _people_layer() -> Node2D:
	return _crowd


func _add_seated(id: String, who: Array[String], depth: Texture2D) -> void:
	var seats: Array = part(id).seats.duplicate()
	seats.shuffle()
	for i in mini(int(part(id).seated), who.size()):
		var guest := SeatedGuest.new()
		guest.setup(who.pop_back(), seats[i], depth, Vector2(house.size[0], house.size[1]))
		_crowd.add_child(guest)


func _add_person(id: String, place: Dictionary, depth: Texture2D, shadow: Texture2D) -> void:
	var at: Array = part(id).keeper
	var made := _make_keeper(DB.get_entry("interiors", id).keeper, Vector2(at[0], at[1]), TownWalker.ground_height(place, Vector2(at[0], at[1])), place, depth, shadow)
	_people[id] = {"sprite": made[0], "bubble": made[1]}


func _process(delta: float) -> void:
	super._process(delta)
	for id in _people:
		_people[id].bubble.visible = _talk == null
		_people[id].bubble.offset.y = roundf(sin(_clock * 3.0) * 1.5)
	_update_patients()


## The beaten team recovers in the beds: its members sit there until they are well.
func _update_patients() -> void:
	var ill := GameState.ill_team()
	var now_in := "" if ill < 0 or GameState.way_home_done(ill) < 1.0 else str(ill)
	if now_in == _patients:
		return
	_patients = now_in
	for c in get_tree().get_nodes_in_group("bed_patients"):
		if _world.is_ancestor_of(c):
			c.queue_free()
	if now_in == "":
		return
	var beds: Array = part("healer").beds if house.areas.has("healer") else []
	var i := 0
	for c in GameState.members(ill):
		var sheet: Dictionary = CombatantFactory.from_character(c).get("msprite", {})
		if sheet.is_empty() or i >= beds.size():
			continue
		var at := Vector2(beds[i][0], beds[i][1])
		var s := Polygon2D.new()
		s.texture = load(sheet.get("file", "res://assets/sprites/monsters/%s.png" % sheet.get("sheet", "")))
		if sheet.has("recolor"):
			s.texture = SpriteRecolor.texture(sheet.get("file", ""), s.texture, sheet.get("color_groups", {}), sheet.recolor)
		# Head and chest, mirrored; the lower edge follows the fold of the blanket.
		var mid := float(sheet.cell[0]) / 2.0
		var top := maxi(sheet.rows.find("idle_front"), 0) * float(sheet.cell[1])
		var waist := top + float(sheet.get("foot", sheet.cell[1])) - WAIST
		s.uv = PackedVector2Array([Vector2(mid + 16, top), Vector2(mid - 16, top), Vector2(mid - 16, waist + 8), Vector2(mid + 16, waist - 8)])
		s.polygon = PackedVector2Array([Vector2(-16, top - waist), Vector2(16, top - waist), Vector2(16, 8), Vector2(-16, -8)])
		s.position = (TownView.to_map(house, at) - Vector2(2, TownWalker.ground_height(house, at) + BED_HEIGHT)).round()
		s.add_to_group("bed_patients")
		_crowd.add_child(s)
		i += 1


# --- The area the player looks at -----------------------------------------------------

func _look_at(area: String) -> void:
	entry = DB.get_entry("interiors", area)
	_keeper = _people[area].sprite if _people.has(area) else null
	_build_panel()
	_focus = Vector2(part(area).view[0], part(area).view[1])
	_layout()


func _first_view() -> String:
	return entry.id


func _leave() -> void:
	for id in house.names:
		stages.erase(id)
	left.emit()


func _layout() -> void:
	super._layout()
	_areas.visible = _talk == null
	_areas.reset_size()
	var free := _area()  # above or beside the card
	_areas.position = Vector2(free.get_center().x - _areas.size.x / 2.0, free.end.y - _areas.size.y - 6).round()


func _tap(p: Vector2) -> void:
	for id in _people:
		var s: Sprite2D = _people[id].sprite
		if _hits(s, p):
			if stages.has(id):
				return
			entry = DB.get_entry("interiors", id)
			_keeper = s
			open_talk()
			return

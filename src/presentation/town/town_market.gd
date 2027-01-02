class_name TownMarket
extends RefCounted
## The open market of the town (data/town "market"): three traders behind their counters to talk to and
## a travelling one for the eye. The building follows the stage of the shop; the places of the others
## show their own stage and are covered until they open. Pictures per stage of the building
## (assets/town/market): the market, below it every place at its stages 0 to 3 next to each other.

const LAST := 3

var _town: Dictionary
var _pictures: Array[Sprite2D] = []  # day, evening
var _bays := {}  # house id -> [day, evening]
var _keepers := {}  # house id -> {person, shadow, bubble}
var _depth_image: Image
var _depth: ImageTexture
var changed := false  # the last update() brought another building
var _trader: TownVendor
var _building := 0
var _clock := 0.0


## `pictures` are the town pictures by day and in the evening; the depth picture follows the building.
func setup(town: Dictionary, pictures: Array[Sprite2D], depth_image: Image, depth: ImageTexture) -> void:
	_town = town
	_depth_image = depth_image
	_depth = depth
	for id in town.market.bays:
		_bays[id] = []
	for p in pictures:
		var whole := part_of(p, Vector2(town.market.at[0], town.market.at[1]))
		_pictures.append(whole)
		for id in _bays:
			var at: Array = town.market.bays[id]
			_bays[id].append(part_of(whole, Vector2(at[0], at[1])))


## A piece of a picture that lies over `parent`.
static func part_of(parent: Sprite2D, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.region_enabled = true
	s.texture_filter = parent.texture_filter
	s.material = parent.material
	s.position = at
	parent.add_child(s)
	return s


## The three who can be talked to and the travelling trader.
func add_people(world: Node2D, trader: TownVendor) -> void:
	_trader = trader
	for id in _town.market.keepers:
		var person := TownPerson.new()
		person.setup(DB.get_entry("interiors", id).keeper)
		person.material = ShaderMaterial.new()
		person.material.shader = preload("res://src/presentation/town/town_depth.gdshader")
		person.material.set_shader_parameter("depth_map", _depth)
		person.material.set_shader_parameter("map_size", Vector2(_town.size[0], _town.size[1]))
		world.add_child(person)
		var bubble := Sprite2D.new()
		bubble.texture = preload("res://assets/town/keepers/bubble.png")
		bubble.position = Vector2(0, person.offset.y - 9)
		person.add_child(bubble)
		_keepers[id] = {"person": person, "bubble": bubble}


func has(id: String) -> bool:
	return id in _town.market.keepers


## Shows the built stages, `preview` {house id: stage} replaces single ones.
func update(preview := {}) -> void:
	var stage := func(id: String) -> int: return preview.get(id, GameState.house_stage(id))
	var building := clampi(stage.call("shop"), 1, LAST)
	var size := Vector2(_town.market.size[0], _town.market.size[1])
	changed = building != _building
	if changed:
		_building = building
		for i in 2:
			var texture: Texture2D = load("res://assets/town/market/%s_%d.webp" % [["day", "evening"][i], building])
			_pictures[i].texture = texture
			_pictures[i].region_rect = Rect2(Vector2.ZERO, size)
			for id in _bays:
				_bays[id][i].texture = texture
		var at: Array = _town.market.trader.at[building - 1]
		_trader.tile = Vector2(at[0], at[1])
	var y := size.y
	for id in _bays:
		var r: Array = _town.market.bays[id]
		for s: Sprite2D in _bays[id]:
			s.region_rect = Rect2(r[2] * clampi(stage.call(id), 0, LAST), y, r[2], r[3])
		y += r[3]
	for id in _keepers:
		var person: Sprite2D = _keepers[id].person
		var at: Array = _town.market.keepers[id][building - 1]
		var tile := Vector2(at[0], at[1])
		person.visible = stage.call(id) > 0
		person.position = TownView.to_map(_town, tile).round()
		person.material.set_shader_parameter("map_pos", person.position)
		person.material.set_shader_parameter("depth", tile.x + tile.y)


## The building in the depth picture of the town.
func draw_depth() -> void:
	var depth: Image = (load("res://assets/town/market/depth_%d.png" % _building) as Texture2D).get_image()
	depth.convert(_depth_image.get_format())
	_depth_image.blit_rect(depth, Rect2i(Vector2i.ZERO, depth.get_size()), Vector2i(int(_town.market.at[0]), int(_town.market.at[1])))


func process(delta: float, evening: float, talking: bool) -> void:
	_clock += delta
	for id in _keepers:
		var k: Dictionary = _keepers[id]
		k.person.self_modulate = Color.WHITE.lerp(TownWalker.light_at(_town, k.person.position), evening)
		k.bubble.visible = not talking
		k.bubble.offset.y = roundf(sin(_clock * 3.0) * 1.5)


## Top of the head of a person, a pixel of the town picture.
func head(id: String) -> Vector2:
	var person: Sprite2D = _keepers[id].person
	return person.position + Vector2(0, person.offset.y)


## Who stands at this pixel of the town picture, "" = nobody.
func person_at(p: Vector2) -> String:
	for id in _keepers:
		var s: Sprite2D = _keepers[id].person
		if s.visible and Rect2(s.position + s.offset - Vector2(0, 18), s.texture.get_size() + Vector2(0, 2)).has_point(p):
			return id
	return ""

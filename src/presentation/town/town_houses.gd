class_name TownHouses
extends RefCounted
## The big open houses from outside (data/town "outside"): every part of a house shows its own stage, for
## example a new chimney over the guild hall beside the old roof of the house of healing. assets/town/outside
## holds the stages of a part next to each other, only the pixels that differ from the town picture.

const LAST := 3

var _town: Dictionary
var _parts := {}  # house id -> [day, evening]
var _depth_image: Image
var _plain: Image  # the depth picture without stages
var _shown := {}  # house id -> stage


## `pictures` are the town pictures by day and in the evening.
func setup(town: Dictionary, pictures: Array[Sprite2D], depth_image: Image) -> void:
	_town = town
	_depth_image = depth_image
	_plain = depth_image.duplicate()
	for part in town.outside:
		_parts[part.id] = []
		for i in 2:
			var s := TownMarket.part_of(pictures[i], Vector2(part.at[0], part.at[1]))
			s.texture = load("res://assets/town/outside/%s_%s.webp" % [part.id, ["day", "evening"][i]])
			_parts[part.id].append(s)


## Shows the built stages. Returns true if the depth picture changed; `market` lies between the plain
## town and the houses in it.
func update(market: TownMarket) -> bool:
	var stages := {}
	for part in _town.outside:
		stages[part.id] = clampi(GameState.house_stage(part.id), int(part.first), LAST)
	if stages == _shown and not market.changed:
		return false
	_shown = stages
	for part in _town.outside:
		var area := _area(part)
		for s: Sprite2D in _parts[part.id]:
			s.region_rect = area
		_depth_image.blit_rect(_plain, Rect2i(_at(part), area.size), _at(part))
	market.draw_depth()
	for part in _town.outside:
		var depth := (load("res://assets/town/outside/%s_depth.png" % part.id) as Texture2D).get_image()
		var mask := depth.duplicate() as Image
		depth.convert(_depth_image.get_format())
		_depth_image.blit_rect_mask(depth, mask, _area(part), _at(part))
	return true


## The picture of the shown stage in the row of stages.
func _area(part: Dictionary) -> Rect2i:
	return Rect2i(int(part.size[0]) * (_shown[part.id] - int(part.first)), 0, int(part.size[0]), int(part.size[1]))


static func _at(part: Dictionary) -> Vector2i:
	return Vector2i(int(part.at[0]), int(part.at[1]))

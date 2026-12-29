class_name TownVendor
extends TownWalker
## Somebody selling at a stall or cart of the festival: stands there all day, looks around now and
## then. Just for the eye, nothing to tap. The places come from data/town "vendors".

const TURN_TIME := Vector2(3.0, 9.0)
## The bunch of balloons floats above the hand; sizes in map pixels.
const HAND := Vector2(9, -20)
const STRING := 34.0

var _turn_in := randf() * TURN_TIME.y
var _balloons: Sprite2D
var _strings: Line2D


func hold_balloons() -> void:
	var mat: ShaderMaterial = _materials[1].duplicate()
	_materials.append(mat)
	_strings = Line2D.new()
	_strings.material = mat
	_strings.width = 1.0
	_strings.default_color = Color("#5b4636")
	add_child(_strings)
	_balloons = Sprite2D.new()
	_balloons.material = mat.duplicate()
	_materials.append(_balloons.material)
	_balloons.texture = preload("res://assets/town/town_balloons.png")
	add_child(_balloons)


func _process(delta: float) -> void:
	_clock += delta
	_turn_in -= delta
	if _turn_in <= 0.0:
		_turn_in = randf_range(TURN_TIME.x, TURN_TIME.y)
		_sprite.flip_h = not _sprite.flip_h
	_update()
	if _balloons and visible:
		var side := -1.0 if _sprite.flip_h else 1.0
		var hand := HAND * Vector2(side, 1)
		var top := hand + Vector2(side * 3.0 + sin(_clock * 1.1) * 2.5, -STRING + sin(_clock * 1.7)).round()
		_balloons.position = top - Vector2(0, _balloons.texture.get_height() / 2.0)
		_materials[-1].set_shader_parameter("map_pos", position + _balloons.position)
		_strings.points = PackedVector2Array([hand, top + Vector2(0, -2)])
		_balloons.modulate = Color.WHITE.lerp(_light, evening)
		_strings.modulate = _balloons.modulate


## Sellers always look at their customers.
func _face(_d: Vector2) -> void:
	pass

class_name TownPerson
extends Sprite2D
## Somebody who works at one place (assets/town/keepers): stands there and now and then does a bit of
## work. The picture holds three cells: standing and two pictures of the working motion.

const CYCLE := 8.0
const WORK_TIME := 0.45

var _clock := randf() * CYCLE


func setup(id: String) -> void:
	texture = load("res://assets/town/keepers/%s.png" % id)
	hframes = 3
	centered = false
	offset = Vector2(-floorf(cell().x / 2.0), 3 - cell().y)


func cell() -> Vector2:
	return Vector2(texture.get_width() / 3.0, texture.get_height())


func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, CYCLE)
	var work := _clock - CYCLE * 0.45
	frame = 0 if work < 0.0 else 1 + int(work / WORK_TIME) % 2

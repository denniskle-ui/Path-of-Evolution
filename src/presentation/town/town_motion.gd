class_name TownMotion
extends Node2D
## What moves in the town besides the people: running water, flickering fires with their glow in the
## evening, sparks and smoke over the campfire. Everything sits on top of the baked town picture;
## the pictures come from the same export as the town (data/town "flames", assets/town).

const FRAME_TIME := 0.11
## Glow of a fire in the evening: map pixels around it, for a torch and for the campfire.
const GLOW_TORCH := 60.0
const GLOW_CAMPFIRE := 150.0

## 0 = day, 1 = evening.
var evening := 0.0

var _water := Sprite2D.new()
var _fires: Array[Dictionary] = []  # {flame, glow, kind, offset}
var _frames := 1
var _clock := 0.0


func setup(town: Dictionary, depth: Texture2D) -> void:
	_water.texture = load("res://assets/town/town_water.png")
	_water.centered = false
	_water.scale = Vector2(2, 2)
	_water.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_water.material = ShaderMaterial.new()
	_water.material.shader = preload("res://src/presentation/town/town_water.gdshader")
	add_child(_water)
	_frames = int(town.flames.frames)
	var sheet: Texture2D = load("res://assets/town/town_flames.png")
	var glow := _glow_texture()
	var campfire: int = town.flames.campfire
	for at in town.flames.at:
		var kind: Array = town.flames.kinds[at[0]]
		var flame := Sprite2D.new()
		flame.texture = sheet
		flame.centered = false
		flame.region_enabled = true
		flame.position = Vector2(at[1], at[2])
		# Hidden behind houses like the walking people.
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://src/presentation/town/town_depth.gdshader")
		mat.set_shader_parameter("depth_map", depth)
		mat.set_shader_parameter("map_size", depth.get_size())
		mat.set_shader_parameter("map_pos", flame.position)
		mat.set_shader_parameter("depth", float(at[3]) + 0.5)
		flame.material = mat
		var big := int(at[0]) == campfire
		var light := Sprite2D.new()
		light.texture = glow
		light.position = flame.position + Vector2(kind[2], kind[3]) / 2.0
		light.scale = Vector2.ONE * (GLOW_CAMPFIRE if big else GLOW_TORCH) * 2.0 / glow.get_width()
		light.material = CanvasItemMaterial.new()
		light.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		add_child(light)
		if big:
			add_child(_rising(flame.position + Vector2(kind[2] / 2.0, kind[3] * 0.4), true))
		add_child(flame)
		if big:
			add_child(_rising(flame.position + Vector2(kind[2] / 2.0, kind[3] * 0.6), false))
		_fires.append({"flame": flame, "glow": light, "kind": kind, "offset": randf() * 10.0})


## Soft round light in few flat steps.
static func _glow_texture() -> Texture2D:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.6)
			img.set_pixel(x, y, Color(1.0, 0.62, 0.28, a))
	return ImageTexture.create_from_image(img)


## Smoke or sparks that rise from the campfire.
func _rising(at: Vector2, smoke: bool) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = at
	p.amount = 9 if smoke else 12
	p.local_coords = true  # they stay with the town when the camera moves
	p.lifetime = 3.6 if smoke else 1.5
	p.preprocess = p.lifetime
	p.direction = Vector2(0.15, -1)
	p.spread = 10.0 if smoke else 22.0
	p.gravity = Vector2(3, 0) if smoke else Vector2(0, -14)
	p.initial_velocity_min = 14.0 if smoke else 18.0
	p.initial_velocity_max = 22.0 if smoke else 40.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(6, 2) if smoke else Vector2(11, 4)
	p.scale_amount_min = 4.0 if smoke else 1.0
	p.scale_amount_max = 7.0 if smoke else 2.0
	var fade := Gradient.new()
	if smoke:
		fade.set_color(0, Color(0.62, 0.62, 0.66, 0.30))
		fade.set_color(1, Color(0.62, 0.62, 0.66, 0.0))
	else:
		fade.set_color(0, Color("#ffe08a"))
		fade.set_color(1, Color("#e8481c", 0.0))
	p.color_ramp = fade
	return p


func _process(delta: float) -> void:
	_clock += delta
	_water.material.set_shader_parameter("evening", evening)
	for f in _fires:
		var t: float = _clock + f.offset
		var frame := int(t / FRAME_TIME) % _frames
		var k: Array = f.kind
		f.flame.region_rect = Rect2(k[0] * frame, k[1], k[2], k[3])
		f.glow.visible = evening > 0.0
		f.glow.modulate.a = evening * (0.42 + 0.07 * sin(t * 7.0) + 0.05 * sin(t * 17.3))

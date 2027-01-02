class_name SeatedGuest
extends Polygon2D
## A guest on a chair or bench (assets/town/guests). `seat` comes from data/houses "seats": place of the
## seat in the picture, whether the guest is seen from behind or mirrored, and the line below which the
## furniture hides them.

## Picture pixels from the lowest row of a guest up to the seat.
const SEAT := 14.0


func setup(id: String, seat: Dictionary, depth_map: Texture2D, map_size: Vector2) -> void:
	texture = load("res://assets/town/guests/%s.png" % id)
	var w := texture.get_width() / 2.0
	var h := float(texture.get_height())
	var body := PackedVector2Array([Vector2(-w / 2, SEAT - h), Vector2(w / 2, SEAT - h), Vector2(w / 2, SEAT), Vector2(-w / 2, SEAT)])
	if not seat.clip.is_empty():
		var seen := PackedVector2Array([Vector2(-60, -90), Vector2(60, -90)])
		var line: Array = seat.clip
		seen.append(Vector2(60, line[-1]))
		for i in range(line.size() - 2, -1, -2):
			seen.append(Vector2(line[i], line[i + 1]))
		seen.append(Vector2(-60, line[1]))
		body = Geometry2D.intersect_polygons(body, seen)[0]
	polygon = body
	var points := PackedVector2Array()
	for p in body:
		points.append(Vector2((-p.x if seat.flip else p.x) + w / 2 + (w if seat.back else 0.0), p.y + h - SEAT))
	uv = points
	position = Vector2(seat.at[0], seat.at[1]).round()
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/presentation/town/town_depth.gdshader")
	m.set_shader_parameter("depth_map", depth_map)
	m.set_shader_parameter("map_size", map_size)
	m.set_shader_parameter("map_pos", position)
	m.set_shader_parameter("depth", seat.depth)
	material = m

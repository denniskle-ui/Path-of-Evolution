shader_type canvas_item;
// Hides the part of a walking figure that stands behind a house, tree or fence of the baked town
// picture. The depth picture holds x + y of whatever is drawn at a pixel (red = whole tiles,
// green = fraction); the figure's own x + y is `depth`.

uniform sampler2D depth_map : filter_nearest, repeat_disable;
uniform vec2 map_size;
uniform vec2 map_pos;
uniform float depth;

varying vec2 map_px;

void vertex() {
	map_px = map_pos + VERTEX;
}

void fragment() {
	vec4 d = texture(depth_map, map_px / map_size);
	if (floor(d.r * 255.0 + 0.5) + d.g > depth) {
		COLOR.a = 0.0;
	}
}

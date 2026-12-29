shader_type canvas_item;
// Moving water on top of the baked town picture. The water map (half size) tells for every pixel:
// red = way along the river (8 tiles = 1.0), green = way across, blue = kind: 0 land, 1/3 river,
// 2/3 lake, 1 waterfall. On a waterfall red counts pixels down (64 = 1.0) and green pixels across.
// Colours stay flat and steps whole, so it fits the pixel art.

uniform float evening = 0.0;

const vec3 CREST = vec3(0.80, 0.95, 1.0);
const vec3 TROUGH = vec3(0.10, 0.36, 0.55);

varying flat vec2 map_size;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130) + 0.07);
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.y * 7.13);
}

void vertex() {
	map_size = 2.0 / TEXTURE_PIXEL_SIZE;
}

void fragment() {
	vec4 map = texture(TEXTURE, UV);
	float kind = floor(map.b * 3.0 + 0.5);
	vec4 c = vec4(0.0);
	if (kind == 1.0) {
		// Streaks drift down the river, faster in the middle.
		float across = map.g * 255.0 / 80.0 - 1.6;
		float lane = floor(across * 14.0);
		float along = map.r * 48.0 - TIME * (2.6 - abs(across) * 2.2) - hash(vec2(lane, 3.0)) * 48.0;
		float h = hash(vec2(mod(floor(along), 48.0), lane + 20.0));
		if (h > 0.80) {
			c = vec4(CREST, 0.42);
		} else if (h < 0.10) {
			c = vec4(TROUGH, 0.30);
		}
	} else if (kind == 2.0) {
		// Small glints that come and go, and wide slow ripples.
		vec2 px = floor(UV * map_size);
		float row = floor(px.y / 3.0);
		float cell = floor((px.x + hash(vec2(row, 1.0)) * 40.0 + sin(TIME * 0.6 + row) * 3.0) / 9.0);
		float h = hash(vec2(cell, row));
		float blink = sin(TIME * (0.7 + h) + h * 40.0);
		if (h > 0.55 && blink > 0.72) {
			c = vec4(CREST, blink > 0.9 ? 0.55 : 0.28);
		} else if (h < 0.2 && blink > 0.6) {
			c = vec4(TROUGH, 0.22);
		}
	} else if (kind == 3.0) {
		float column = floor(map.g * 255.0 / 6.0);
		float drop = map.r * 64.0 - TIME * (46.0 + 12.0 * hash(vec2(column, 5.0)));
		float h = hash(vec2(mod(floor(drop / 4.0), 16.0), column));
		if (h > 0.62) {
			c = vec4(1.0, 1.0, 1.0, 0.70);
		} else if (h < 0.25) {
			c = vec4(TROUGH, 0.35);
		}
	}
	c.rgb = mix(c.rgb, c.rgb * vec3(0.55, 0.65, 0.95), evening);
	c.a *= mix(1.0, 0.6, evening);
	COLOR = c;
}

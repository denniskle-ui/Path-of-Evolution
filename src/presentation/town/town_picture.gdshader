shader_type canvas_item;
// The town pictures are axis-aligned. Keep the original colours at whole
// zoom steps, even when the camera is near a pixel boundary.

varying vec4 tint;
varying flat vec2 pixel_scale;

void vertex() {
	tint = COLOR;
	mat4 screen = CANVAS_MATRIX * MODEL_MATRIX;
	pixel_scale = vec2(screen[0].x, screen[1].y);
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	if (all(lessThan(abs(pixel_scale - round(pixel_scale)), vec2(0.0001)))) {
		COLOR = texelFetch(TEXTURE, ivec2(p), 0) * tint;
	} else {
		// Blend across one screen pixel at each edge. Below 1:1 this
		// reduces to ordinary bilinear filtering.
		vec2 edge = floor(p + 0.5);
		vec2 offset = (p - edge) * max(pixel_scale, vec2(1.0));
		vec2 sample_pos = edge + clamp(offset, vec2(-0.5), vec2(0.5));
		COLOR = texture(TEXTURE, sample_pos * TEXTURE_PIXEL_SIZE) * tint;
	}
}

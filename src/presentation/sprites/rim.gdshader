shader_type canvas_item;
// The whole picture in one colour: the line around a figure (RimmedPicture.rim).
uniform vec4 rim : source_color = vec4(1.0);

void fragment() {
	COLOR = vec4(rim.rgb, rim.a * step(0.5, texture(TEXTURE, UV).a));
}

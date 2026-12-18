// Darkens the top and bottom of the title screen so the logo and buttons read.
shader_type canvas_item;

void fragment() {
	float top = smoothstep(0.45, 0.0, UV.y) * 0.55;
	float bottom = smoothstep(0.5, 1.0, UV.y) * 0.65;
	COLOR = vec4(0.06, 0.03, 0.14, max(top, bottom) + 0.12);
}

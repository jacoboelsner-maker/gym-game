// Inverted-hull outline: draws the back faces slightly pushed out, in a dark ink colour.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 ink_color : source_color = vec4(0.10, 0.07, 0.14, 1.0);
uniform float thickness = 0.018;

void vertex() {
	VERTEX += normalize(NORMAL) * thickness;
}

void fragment() {
	ALBEDO = ink_color.rgb;
}

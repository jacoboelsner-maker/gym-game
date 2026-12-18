// Inverted-hull outline: draws the back faces pushed out, in a dark ink colour.
// Width grows with distance so lines stay a steady thickness on screen,
// clamped so close-ups don't get fat and far-away props don't lose their ink.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 ink_color : source_color = vec4(0.10, 0.07, 0.14, 1.0);
uniform float thickness = 0.018;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float depth = max(-v.z, 0.1);
	v.xyz += n * clamp(thickness * 0.28 * depth, thickness * 0.5, thickness * 2.2);
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	ALBEDO = ink_color.rgb;
}

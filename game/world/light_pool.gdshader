// Fake light pool on the ground: a soft additive disc. No real light, no shadows.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.55, 1.0);
uniform float strength = 0.0;

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float fall = 1.0 - smoothstep(0.0, 1.0, r);
	fall *= fall;
	// Fade far-away pools gently (fog is off for additive blending).
	float dist = length(VERTEX);
	float far = 1.0 - smoothstep(60.0, 220.0, dist);
	ALBEDO = tint.rgb * fall * strength * far;
}

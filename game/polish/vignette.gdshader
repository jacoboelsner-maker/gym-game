// Red-edged "strain" vignette shown while pushing a heavy rep.
shader_type canvas_item;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.55, 0.0, 0.05, 1.0);

void fragment() {
	vec2 d = UV - vec2(0.5);
	d.x *= 1.4;
	float r = length(d);
	float v = smoothstep(0.35, 0.85, r) * strength;
	float pulse = 0.85 + 0.15 * sin(TIME * 9.0);
	COLOR = vec4(tint.rgb, v * pulse);
}

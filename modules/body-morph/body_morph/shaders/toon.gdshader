// Cartoon (cel) shader for the body morph characters.
// Banded diffuse, soft rim light, "redness" for strain/sunburn gags and "oil" for posing shine.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float bands : hint_range(1.0, 6.0) = 2.0;
uniform float band_softness : hint_range(0.0, 0.5) = 0.08;
uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float rim_amount : hint_range(0.0, 1.0) = 0.35;
uniform float redness : hint_range(0.0, 1.0) = 0.0;
uniform vec4 red_color : source_color = vec4(0.95, 0.22, 0.18, 1.0);
uniform float oil : hint_range(0.0, 1.0) = 0.0;
uniform float unlit = 0.0;

void fragment() {
	vec3 base = mix(albedo.rgb, red_color.rgb, redness * 0.6);
	ALBEDO = base;
	ROUGHNESS = 1.0;
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(0.6, 0.68, fres) * rim_amount;
	EMISSION = rim_color.rgb * rim * base + base * unlit;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), -1.0, 1.0) * 0.5 + 0.5;
	float lit = ndl * ATTENUATION;
	float q = lit * bands;
	float stepped = (floor(q) + smoothstep(1.0 - band_softness, 1.0, fract(q))) / bands;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * stepped;
	if (oil > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float s = pow(max(dot(NORMAL, h), 0.0), 40.0);
		SPECULAR_LIGHT += LIGHT_COLOR / PI * smoothstep(0.45, 0.55, s) * oil * 1.6 * ATTENUATION;
	}
}

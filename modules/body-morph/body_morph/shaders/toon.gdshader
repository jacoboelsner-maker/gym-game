// Cartoon (cel) shader for the body morph characters.
// Banded diffuse with coloured (not muddy) shadows, a warm band where light
// turns to shadow (skin), a soft cartoon sheen that shows off muscle shapes,
// rim light, "redness" for strain/sunburn gags and "oil" for posing shine.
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
// Colour the shadow side leans toward, and how much the sun fills it in.
uniform vec4 shadow_tint : source_color = vec4(0.55, 0.5, 0.85, 1.0);
uniform float shadow_fill : hint_range(0.0, 1.0) = 0.22;
// Warm band along the light/shadow edge (skin looks alive, not plastic).
uniform vec4 terminator_color : source_color = vec4(1.0, 0.35, 0.25, 1.0);
uniform float terminator : hint_range(0.0, 1.0) = 0.0;
// Soft painted highlight. Oil makes it tighter and brighter.
uniform float gloss : hint_range(0.0, 1.0) = 0.0;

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
	stepped = clamp(stepped, 0.0, 1.0);
	// The partly lit band leans toward the shadow colour (hue shift, like paint).
	vec3 tint = mix(shadow_tint.rgb, vec3(1.0), stepped);
	vec3 diffuse = stepped * tint;
	// The sun also fills its own shadows with that colour, so dark sides read
	// as a colour instead of grey-green mud. Scales with the sun (dark at night).
	if (LIGHT_IS_DIRECTIONAL) {
		diffuse += (1.0 - stepped) * shadow_tint.rgb * shadow_fill;
	}
	float edge = smoothstep(0.32, 0.5, lit) * (1.0 - smoothstep(0.5, 0.72, lit));
	diffuse += edge * terminator * terminator_color.rgb * 0.45;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * diffuse;
	float shine = max(gloss, oil);
	if (shine > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, h), 0.0);
		float soft = smoothstep(0.5, 0.62, pow(ndh, 12.0)) * gloss * 0.35;
		float sharp = smoothstep(0.45, 0.55, pow(ndh, 40.0)) * oil * 1.6;
		SPECULAR_LIGHT += LIGHT_COLOR / PI * (soft + sharp) * ATTENUATION;
	}
}

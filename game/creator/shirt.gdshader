// Shirt shell for the character creator: draws the torso mesh again a bit
// bigger, but only between y_min and y_max (mesh space), optionally with
// stringer-vest holes. Lighting matches the body-morph toon shader.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float y_min = 0.2;
uniform float y_max = 0.74;
uniform float holes = 0.0;
uniform float bands = 2.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	if (local_pos.y < y_min || local_pos.y > y_max) {
		discard;
	}
	if (holes > 0.5) {
		float a = atan(local_pos.x, local_pos.z) * 9.0;
		vec2 cell = fract(vec2(a, local_pos.y * 38.0)) - 0.5;
		if (length(cell) < 0.3) {
			discard;
		}
	}
	ALBEDO = albedo.rgb;
	ROUGHNESS = 1.0;
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = albedo.rgb * smoothstep(0.6, 0.68, fres) * 0.3;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), -1.0, 1.0) * 0.5 + 0.5;
	float q = ndl * ATTENUATION * bands;
	float stepped = (floor(q) + smoothstep(0.92, 1.0, fract(q))) / bands;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * stepped;
}

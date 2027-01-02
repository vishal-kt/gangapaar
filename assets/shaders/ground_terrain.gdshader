shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Lightweight world-space ground/terrain shader for Shuklaganj Streets (Mobile renderer safe).
// Uses world-space XZ projection so adjacent 96m chunks align seamlessly with zero UV stretching.
uniform vec4 base_color : source_color = vec4(0.44, 0.35, 0.24, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.54, 0.44, 0.30, 1.0);
uniform vec4 accent_color : source_color = vec4(0.36, 0.44, 0.24, 1.0);
uniform float macro_scale : hint_range(0.01, 1.0) = 0.09;
uniform float detail_scale : hint_range(0.5, 16.0) = 3.2;
uniform float secondary_mix : hint_range(0.0, 1.0) = 0.42;
uniform float accent_mix : hint_range(0.0, 1.0) = 0.14;
uniform float base_roughness : hint_range(0.4, 1.0) = 0.94;
uniform bool use_detail = false;
uniform bool use_ao = false;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.3);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float macro = value_noise(v_world_pos.xz * macro_scale);
	float patch_n = value_noise(v_world_pos.xz * (macro_scale * 2.7) + vec2(17.3, 9.1));
	vec3 col = mix(base_color.rgb, secondary_color.rgb, macro * secondary_mix);
	col = mix(col, accent_color.rgb, smoothstep(0.48, 0.85, patch_n) * accent_mix);
	float rough = base_roughness;

	if (use_detail) {
		float grit = value_noise(v_world_pos.xz * detail_scale);
		col *= mix(0.91, 1.07, grit);
		rough = clamp(base_roughness + (grit - 0.5) * 0.10, 0.70, 0.99);
		float n_dx = value_noise((v_world_pos.xz + vec2(0.12, 0.0)) * detail_scale) - grit;
		float n_dz = value_noise((v_world_pos.xz + vec2(0.0, 0.12)) * detail_scale) - grit;
		vec3 view_bump = (VIEW_MATRIX * vec4(-n_dx, 0.0, -n_dz, 0.0)).xyz;
		NORMAL = normalize(NORMAL + view_bump * 0.28);
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	if (use_ao) {
		AO = mix(0.88, 1.0, macro);
	}
}

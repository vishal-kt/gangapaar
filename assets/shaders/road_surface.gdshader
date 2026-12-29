shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Lightweight world-space Indian concrete / dusty village road shader (Mobile renderer safe).
uniform vec4 base_color : source_color = vec4(0.27, 0.27, 0.28, 1.0);
uniform vec4 secondary_color : source_color = vec4(0.42, 0.37, 0.30, 1.0);
uniform float noise_scale : hint_range(0.05, 4.0) = 0.28;
uniform float detail_scale : hint_range(0.5, 16.0) = 4.2;
uniform float dust_amount : hint_range(0.0, 1.0) = 0.38;
uniform float base_roughness : hint_range(0.4, 1.0) = 0.90;
uniform bool use_detail = false;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float macro = value_noise(v_world_pos.xz * noise_scale);
	vec3 col = mix(base_color.rgb, secondary_color.rgb, macro * dust_amount);
	float rough = base_roughness;

	if (use_detail) {
		float speck = value_noise(v_world_pos.xz * detail_scale);
		col *= mix(0.90, 1.08, speck);
		rough = clamp(base_roughness + (speck - 0.5) * 0.14, 0.55, 0.98);
		float n_dx = value_noise((v_world_pos.xz + vec2(0.08, 0.0)) * detail_scale) - speck;
		float n_dz = value_noise((v_world_pos.xz + vec2(0.0, 0.08)) * detail_scale) - speck;
		vec3 view_bump = (VIEW_MATRIX * vec4(-n_dx, 0.0, -n_dz, 0.0)).xyz;
		NORMAL = normalize(NORMAL + view_bump * 0.35);
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.0;
}

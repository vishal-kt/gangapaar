shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Painted and weathered small-town plaster shader with damp base darkening and macro variation.
uniform vec4 paint_color : source_color = vec4(0.86, 0.78, 0.62, 1.0);
uniform vec4 wear_color : source_color = vec4(0.55, 0.49, 0.40, 1.0);
uniform float wear_strength : hint_range(0.0, 1.0) = 0.32;
uniform float damp_height : hint_range(0.1, 2.5) = 0.95;
uniform float base_roughness : hint_range(0.4, 1.0) = 0.86;
uniform bool use_detail = false;
uniform bool use_ao = false;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 19.19);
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
	vec2 wp = v_world_pos.xz + vec2(v_world_pos.y * 0.7, -v_world_pos.y * 0.4);
	float macro = value_noise(wp * 0.35);
	float damp = 1.0 - smoothstep(0.0, damp_height, max(v_world_pos.y, 0.0));
	float mask = clamp(macro * wear_strength + damp * 0.45, 0.0, 0.85);
	vec3 col = mix(paint_color.rgb, wear_color.rgb, mask);

	if (use_detail) {
		float micro = value_noise(wp * 3.8);
		col *= mix(0.93, 1.05, micro);
		ROUGHNESS = clamp(base_roughness + (micro - 0.5) * 0.14, 0.58, 0.98);
	} else {
		ROUGHNESS = base_roughness;
	}

	ALBEDO = col;
	METALLIC = 0.0;
	if (use_ao) {
		AO = mix(1.0, 0.78, damp);
	}
}

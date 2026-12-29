shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Lightweight world-space Indian red-brick running-bond shader (zero UV seams or tiling).
uniform vec4 brick_color_a : source_color = vec4(0.58, 0.25, 0.17, 1.0);
uniform vec4 brick_color_b : source_color = vec4(0.45, 0.20, 0.14, 1.0);
uniform vec4 mortar_color : source_color = vec4(0.58, 0.55, 0.49, 1.0);
uniform vec2 brick_scale = vec2(2.6, 5.2);
uniform float mortar_thickness : hint_range(0.04, 0.22) = 0.10;
uniform bool use_detail = false;
uniform bool use_ao = false;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = abs(v_world_normal.x) > abs(v_world_normal.z) ? v_world_pos.zy : v_world_pos.xy;
	vec2 grid = uv * brick_scale;
	float row = floor(grid.y);
	grid.x += mod(row, 2.0) * 0.5;
	vec2 cell = floor(grid);
	vec2 f = fract(grid);

	float edge_x = min(f.x, 1.0 - f.x);
	float edge_y = min(f.y, 1.0 - f.y);
	float is_mortar = 1.0 - step(mortar_thickness, min(edge_x, edge_y));

	float tone = hash21(cell);
	vec3 brick_col = mix(brick_color_a.rgb, brick_color_b.rgb, tone);
	vec3 col = mix(brick_col, mortar_color.rgb, is_mortar);

	if (use_detail) {
		float grit = hash21(floor(uv * 24.0));
		col *= mix(0.92, 1.06, grit);
		vec3 view_bump = (VIEW_MATRIX * vec4(0.0, (0.5 - is_mortar) * 0.14, 0.0, 0.0)).xyz;
		NORMAL = normalize(NORMAL + view_bump);
	}

	ALBEDO = col;
	ROUGHNESS = mix(0.84, 0.96, is_mortar);
	METALLIC = 0.0;
	if (use_ao) {
		AO = mix(1.0, 0.72, is_mortar);
	}
}

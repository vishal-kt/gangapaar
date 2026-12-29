shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Corrugated metal shopfront rolling shutter shader (Kirana, Sweets, roadside stalls).
uniform vec4 metal_color : source_color = vec4(0.32, 0.42, 0.48, 1.0);
uniform float rib_frequency : hint_range(6.0, 40.0) = 20.0;
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.58;
uniform bool use_detail = false;

void fragment() {
	float rib = sin(UV.y * rib_frequency * 6.28318);
	float shade = mix(0.84, 1.08, rib * 0.5 + 0.5);
	ALBEDO = metal_color.rgb * shade;
	METALLIC = metallic_amount;
	ROUGHNESS = mix(0.38, 0.62, 1.0 - (rib * 0.5 + 0.5));
	if (use_detail) {
		vec3 view_bump = (VIEW_MATRIX * vec4(0.0, rib * 0.22, 0.0, 0.0)).xyz;
		NORMAL = normalize(NORMAL + view_bump);
	}
}

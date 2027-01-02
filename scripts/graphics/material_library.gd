# MaterialLibrary — Shared cached procedural & PBR-ready material catalog for Shuklaganj Streets.
# Reuses material instances to minimize draw calls, shader switches, and VRAM on Android Mobile renderer.
# Future ASTC/ETC2 baked texture sets can be injected via register_pbr_textures() without changing scenes.
class_name MaterialLibrary
extends RefCounted

const KEY_CONCRETE_ROAD: String = "concrete_road"
const KEY_DUSTY_ROAD: String = "dusty_road"
const KEY_BRICK_WALL: String = "brick_wall"
const KEY_PLASTER_DHABA: String = "plaster_dhaba"
const KEY_PLASTER_KIRANA: String = "plaster_kirana"
const KEY_PLASTER_SWEETS: String = "plaster_sweets"
const KEY_PLASTER_CREAM: String = "plaster_cream"
const KEY_SOIL_MUD: String = "soil_mud"
const KEY_GRASS_VEG: String = "grass_vegetation"
const KEY_BAZAAR_GROUND: String = "bazaar_ground"
const KEY_FARMLAND_SOIL: String = "farmland_soil"
const KEY_CROP_GREEN: String = "crop_green"
const KEY_CROP_MUSTARD: String = "crop_mustard"
const KEY_POND_WATER: String = "pond_water"
const KEY_PLASTER_TEMPLE: String = "plaster_temple"
const KEY_PLASTER_TEMPLE_SPIRE: String = "plaster_temple_spire"
const KEY_PLASTER_SCHOOL: String = "plaster_school"
const KEY_PLASTER_HOUSE_OCHRE: String = "plaster_house_ochre"
const KEY_PLASTER_HOUSE_SAGE: String = "plaster_house_sage"
const KEY_SHOP_SHUTTER: String = "shop_shutter"
const KEY_AWNING_BLUE: String = "awning_blue"
const KEY_WOOD_BENCH: String = "wood_bench"
const KEY_ROAD_MARKING_WHITE: String = "road_marking_white"
const KEY_ROAD_MARKING_YELLOW: String = "road_marking_yellow"
const KEY_METAL_POLE: String = "metal_pole"
const KEY_ROOF_TRIM: String = "roof_trim"

const SHADER_ROAD_PATH: String = "res://assets/shaders/road_surface.gdshader"
const SHADER_GROUND_PATH: String = "res://assets/shaders/ground_terrain.gdshader"
const SHADER_BRICK_PATH: String = "res://assets/shaders/brick_wall.gdshader"
const SHADER_PLASTER_PATH: String = "res://assets/shaders/weathered_plaster.gdshader"
const SHADER_SHUTTER_PATH: String = "res://assets/shaders/shop_shutter.gdshader"

static var _cache: Dictionary = {}
static var _shared_noise_normal: NoiseTexture2D = null
static var _shared_noise_roughness: NoiseTexture2D = null


static func get_all_keys() -> Array[String]:
	return [
		KEY_CONCRETE_ROAD,
		KEY_DUSTY_ROAD,
		KEY_BRICK_WALL,
		KEY_PLASTER_DHABA,
		KEY_PLASTER_KIRANA,
		KEY_PLASTER_SWEETS,
		KEY_PLASTER_CREAM,
		KEY_SOIL_MUD,
		KEY_GRASS_VEG,
		KEY_BAZAAR_GROUND,
		KEY_FARMLAND_SOIL,
		KEY_CROP_GREEN,
		KEY_CROP_MUSTARD,
		KEY_POND_WATER,
		KEY_PLASTER_TEMPLE,
		KEY_PLASTER_TEMPLE_SPIRE,
		KEY_PLASTER_SCHOOL,
		KEY_PLASTER_HOUSE_OCHRE,
		KEY_PLASTER_HOUSE_SAGE,
		KEY_SHOP_SHUTTER,
		KEY_AWNING_BLUE,
		KEY_WOOD_BENCH,
		KEY_ROAD_MARKING_WHITE,
		KEY_ROAD_MARKING_YELLOW,
		KEY_METAL_POLE,
		KEY_ROOF_TRIM,
	]


static func get_material(key: String, detail_enabled: bool = false, ao_enabled: bool = false) -> Material:
	if _cache.has(key):
		var cached: Material = _cache[key] as Material
		_apply_quality_to_material(cached, detail_enabled, ao_enabled)
		return cached

	var mat: Material = _build_material(key, detail_enabled, ao_enabled)
	_cache[key] = mat
	return mat


static func apply_quality_preset(detail_enabled: bool, ao_enabled: bool) -> void:
	for key: Variant in _cache.keys():
		var mat: Material = _cache[key] as Material
		_apply_quality_to_material(mat, detail_enabled, ao_enabled)


static func register_pbr_textures(
	key: String,
	albedo: Texture2D,
	normal: Texture2D = null,
	roughness: Texture2D = null,
	ao: Texture2D = null
) -> StandardMaterial3D:
	# Allows drop-in replacement with ASTC/ETC2 compressed texture maps in Phase 7.
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = albedo
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
	if roughness != null:
		mat.roughness_texture = roughness
	if ao != null:
		mat.ao_enabled = true
		mat.ao_texture = ao
	_cache[key] = mat
	return mat


static func clear_cache() -> void:
	_cache.clear()


static func _apply_quality_to_material(mat: Material, detail_enabled: bool, ao_enabled: bool) -> void:
	if mat is ShaderMaterial:
		var sm: ShaderMaterial = mat as ShaderMaterial
		sm.set_shader_parameter("use_detail", detail_enabled)
		if sm.shader != null and _shader_has_ao(sm.shader.resource_path):
			sm.set_shader_parameter("use_ao", ao_enabled)
	elif mat is StandardMaterial3D:
		var std: StandardMaterial3D = mat as StandardMaterial3D
		std.normal_enabled = detail_enabled and std.normal_texture != null
		std.ao_enabled = ao_enabled and std.ao_texture != null


static func _shader_has_ao(path: String) -> bool:
	return path == SHADER_BRICK_PATH or path == SHADER_PLASTER_PATH or path == SHADER_GROUND_PATH


static func _build_material(key: String, detail_enabled: bool, ao_enabled: bool) -> Material:
	match key:
		KEY_CONCRETE_ROAD:
			return _make_road_shader(Color(0.25, 0.25, 0.26), Color(0.42, 0.37, 0.30), 0.34, 0.89, detail_enabled)
		KEY_DUSTY_ROAD:
			return _make_road_shader(Color(0.50, 0.42, 0.30), Color(0.64, 0.54, 0.39), 0.62, 0.96, detail_enabled)
		KEY_BRICK_WALL:
			return _make_brick_shader(detail_enabled, ao_enabled)
		KEY_PLASTER_DHABA:
			return _make_plaster_shader(Color(0.80, 0.41, 0.26), Color(0.50, 0.31, 0.22), detail_enabled, ao_enabled)
		KEY_PLASTER_KIRANA:
			return _make_plaster_shader(Color(0.88, 0.78, 0.46), Color(0.56, 0.50, 0.34), detail_enabled, ao_enabled)
		KEY_PLASTER_SWEETS:
			return _make_plaster_shader(Color(0.90, 0.56, 0.56), Color(0.58, 0.38, 0.36), detail_enabled, ao_enabled)
		KEY_PLASTER_CREAM:
			return _make_plaster_shader(Color(0.86, 0.82, 0.72), Color(0.56, 0.52, 0.44), detail_enabled, ao_enabled)
		KEY_PLASTER_TEMPLE:
			return _make_plaster_shader(Color(0.94, 0.89, 0.78), Color(0.70, 0.63, 0.52), detail_enabled, ao_enabled)
		KEY_PLASTER_TEMPLE_SPIRE:
			return _make_plaster_shader(Color(0.92, 0.50, 0.20), Color(0.68, 0.34, 0.14), detail_enabled, ao_enabled)
		KEY_PLASTER_SCHOOL:
			return _make_plaster_shader(Color(0.68, 0.78, 0.88), Color(0.48, 0.55, 0.62), detail_enabled, ao_enabled)
		KEY_PLASTER_HOUSE_OCHRE:
			return _make_plaster_shader(Color(0.84, 0.72, 0.62), Color(0.58, 0.48, 0.40), detail_enabled, ao_enabled)
		KEY_PLASTER_HOUSE_SAGE:
			return _make_plaster_shader(Color(0.76, 0.82, 0.72), Color(0.52, 0.57, 0.49), detail_enabled, ao_enabled)
		KEY_SOIL_MUD:
			return _make_ground_shader(Color(0.48, 0.39, 0.27), Color(0.58, 0.49, 0.35), Color(0.38, 0.43, 0.25), 0.48, 0.12, 0.95, detail_enabled, ao_enabled)
		KEY_BAZAAR_GROUND:
			return _make_ground_shader(Color(0.52, 0.45, 0.35), Color(0.61, 0.54, 0.43), Color(0.42, 0.38, 0.32), 0.45, 0.18, 0.93, detail_enabled, ao_enabled)
		KEY_FARMLAND_SOIL:
			return _make_ground_shader(Color(0.46, 0.43, 0.29), Color(0.55, 0.51, 0.35), Color(0.36, 0.46, 0.24), 0.45, 0.24, 0.96, detail_enabled, ao_enabled)
		KEY_GRASS_VEG:
			return _make_ground_shader(Color(0.34, 0.50, 0.24), Color(0.42, 0.56, 0.27), Color(0.48, 0.45, 0.26), 0.42, 0.20, 0.92, detail_enabled, ao_enabled)
		KEY_CROP_GREEN:
			return _make_ground_shader(Color(0.34, 0.55, 0.23), Color(0.44, 0.62, 0.26), Color(0.28, 0.44, 0.18), 0.50, 0.28, 0.93, detail_enabled, ao_enabled)
		KEY_CROP_MUSTARD:
			return _make_ground_shader(Color(0.76, 0.66, 0.20), Color(0.84, 0.74, 0.24), Color(0.44, 0.54, 0.22), 0.48, 0.22, 0.92, detail_enabled, ao_enabled)
		KEY_POND_WATER:
			return _make_pbr_standard(Color(0.24, 0.46, 0.52), 0.24, 0.08, detail_enabled, false)
		KEY_SHOP_SHUTTER:
			return _make_shutter_shader(Color(0.31, 0.43, 0.49), detail_enabled)
		KEY_AWNING_BLUE:
			return _make_pbr_standard(Color(0.18, 0.44, 0.62), 0.72, 0.05, detail_enabled, false)
		KEY_WOOD_BENCH:
			return _make_pbr_standard(Color(0.42, 0.28, 0.17), 0.86, 0.0, detail_enabled, ao_enabled)
		KEY_ROAD_MARKING_WHITE:
			return _make_flat_standard(Color(0.86, 0.85, 0.81), 0.88, 0.0)
		KEY_ROAD_MARKING_YELLOW:
			return _make_flat_standard(Color(0.84, 0.70, 0.28), 0.88, 0.0)
		KEY_METAL_POLE:
			return _make_flat_standard(Color(0.49, 0.51, 0.53), 0.55, 0.35)
		KEY_ROOF_TRIM:
			return _make_flat_standard(Color(0.62, 0.58, 0.52), 0.86, 0.0)
		_:
			return _make_pbr_standard(Color(0.7, 0.7, 0.7), 0.88, 0.0, detail_enabled, false)


static func _make_ground_shader(
	base: Color,
	secondary: Color,
	accent: Color,
	sec_mix: float,
	acc_mix: float,
	rough: float,
	detail: bool,
	ao: bool
) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = load(SHADER_GROUND_PATH) as Shader
	sm.set_shader_parameter("base_color", base)
	sm.set_shader_parameter("secondary_color", secondary)
	sm.set_shader_parameter("accent_color", accent)
	sm.set_shader_parameter("secondary_mix", sec_mix)
	sm.set_shader_parameter("accent_mix", acc_mix)
	sm.set_shader_parameter("base_roughness", rough)
	sm.set_shader_parameter("use_detail", detail)
	sm.set_shader_parameter("use_ao", ao)
	return sm


static func _make_flat_standard(albedo: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


static func _make_road_shader(base: Color, dust: Color, dust_amt: float, rough: float, detail: bool) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = load(SHADER_ROAD_PATH) as Shader
	sm.set_shader_parameter("base_color", base)
	sm.set_shader_parameter("secondary_color", dust)
	sm.set_shader_parameter("dust_amount", dust_amt)
	sm.set_shader_parameter("base_roughness", rough)
	sm.set_shader_parameter("use_detail", detail)
	return sm


static func _make_brick_shader(detail: bool, ao: bool) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = load(SHADER_BRICK_PATH) as Shader
	sm.set_shader_parameter("use_detail", detail)
	sm.set_shader_parameter("use_ao", ao)
	return sm


static func _make_plaster_shader(paint: Color, wear: Color, detail: bool, ao: bool) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = load(SHADER_PLASTER_PATH) as Shader
	sm.set_shader_parameter("paint_color", paint)
	sm.set_shader_parameter("wear_color", wear)
	sm.set_shader_parameter("use_detail", detail)
	sm.set_shader_parameter("use_ao", ao)
	return sm


static func _make_shutter_shader(col: Color, detail: bool) -> ShaderMaterial:
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = load(SHADER_SHUTTER_PATH) as Shader
	sm.set_shader_parameter("metal_color", col)
	sm.set_shader_parameter("use_detail", detail)
	return sm


static func _make_pbr_standard(
	albedo: Color,
	roughness: float,
	metallic: float,
	detail: bool,
	ao: bool
) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.4, 0.4, 0.4)

	var normal_tex: NoiseTexture2D = _get_shared_normal_noise()
	var rough_tex: NoiseTexture2D = _get_shared_roughness_noise()
	mat.normal_texture = normal_tex
	mat.normal_scale = 0.35
	mat.normal_enabled = detail
	mat.roughness_texture = rough_tex
	mat.ao_texture = rough_tex
	mat.ao_enabled = ao
	return mat


static func _get_shared_normal_noise() -> NoiseTexture2D:
	if _shared_noise_normal != null:
		return _shared_noise_normal
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 41
	noise.frequency = 0.08
	noise.fractal_octaves = 2
	var tex: NoiseTexture2D = NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = 3.0
	tex.noise = noise
	_shared_noise_normal = tex
	return tex


static func _get_shared_roughness_noise() -> NoiseTexture2D:
	if _shared_noise_roughness != null:
		return _shared_noise_roughness
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 97
	noise.frequency = 0.05
	noise.fractal_octaves = 2
	var tex: NoiseTexture2D = NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.noise = noise
	_shared_noise_roughness = tex
	return tex

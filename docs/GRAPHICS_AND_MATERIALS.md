# Graphics & Material Library Documentation — Shuklaganj Streets

- **Engine:** Godot 4.3-stable · **Renderer:** Mobile (Vulkan Mobile)
- **Target Hardware:** Android 4 GB (Low preset) & 6–8 GB (Medium preset)

---

## 1. MaterialLibrary API (`scripts/graphics/material_library.gd`)

All surfaces share cached `Material` instances via `MaterialLibrary.get_material(key, detail_enabled, ao_enabled)` to minimize draw calls, shader switches, and VRAM.

| Key | Type | Use Case | Tiling Prevention |
|---|---|---|---|
| `concrete_road` | `road_surface.gdshader` | Main paved town road | World-space XZ macro dust noise |
| `dusty_road` | `road_surface.gdshader` | Village tracks & side lanes | World-space XZ macro dust noise |
| `brick_wall` | `brick_wall.gdshader` | Compound walls & masonry | World-space running-bond brick + per-brick hash tone |
| `plaster_dhaba` | `weathered_plaster.gdshader` | Ganga Raam Dhaba | World-space wear + base damp darkening |
| `plaster_kirana` | `weathered_plaster.gdshader` | Kirana Store | World-space wear + base damp darkening |
| `plaster_sweets` | `weathered_plaster.gdshader` | Bholenath Sweets | World-space wear + base damp darkening |
| `plaster_cream` | `weathered_plaster.gdshader` | Houses / civic buildings | World-space wear + base damp darkening |
| `soil_mud` | PBR `StandardMaterial3D` | Open dirt ground | Triplanar + shared `128×128` `FastNoiseLite` normal/roughness/AO |
| `grass_vegetation` | PBR `StandardMaterial3D` | Grass verges / fields | Triplanar + shared noise maps |
| `shop_shutter` | `shop_shutter.gdshader` | Rolling metal shop shutters | Ribbed sine normal/metallic shading |
| `awning_blue` | PBR `StandardMaterial3D` | Roadside tarps/awnings | Shared PBR noise |
| `wood_bench` | PBR `StandardMaterial3D` | Tea benches / stalls | Shared PBR noise |

### Future ASTC/ETC2 Baked PBR Drop-In
Call `MaterialLibrary.register_pbr_textures(key, albedo, normal, roughness, ao)` in Phase 7 to swap any procedural material with Blender-baked, VRAM-compressed ASTC/ETC2 `.png` maps **without editing chunk scenes**.

---

## 2. EnvironmentManager (`scripts/graphics/environment_manager.gd`)

- Drives lighting **exclusively** from the existing `TimeOfDay` clock via `EventBus.world_time_changed` — **no duplicate day/night clock**.
- Blends 4 natural lighting phases:
  - **Morning (06:00–10:30):** Warm golden sun, gentle hazy fog.
  - **Afternoon (10:30–16:00):** Crisp bright daylight, lower fog density.
  - **Evening (16:00–19:30):** Warm amber/peach low sun and twilight haze.
  - **Dusk/Night (19:30–06:00):** Soft cool ambient floor so streets remain readable.
- Updates `DirectionalLight3D` color/energy/shadow splits, `ProceduralSkyMaterial` horizon colors, fog, and `Environment` color grading (`adjustment_contrast`, `adjustment_saturation`, `adjustment_brightness`).

---

## 3. Graphics Presets (`SettingsManager`)

Persisted in `user://settings.cfg` alongside existing keys (`camera_sensitivity`, `control_opacity`, etc.):

| Setting | LOW (4 GB RAM default) | MEDIUM (6–8 GB RAM) |
|---|---|---|
| 3D Viewport Scale | `0.75×` (UI stays native) | `0.90×` |
| Directional Shadow Atlas | `512 px` (`ORTHOGONAL`, `38 m`, blur `0.7`) | `1024 px` (`PARALLEL_2_SPLITS`, `65 m`, blur `1.4`) |
| Shader Detail / Normal Maps | `false` | `true` |
| Procedural AO | `false` | `true` |
| Outdoor Dust Particles (`CPUParticles3D`) | Disabled (`0`) | Enabled (`28` specks) |
| Color Grading | Subtle baseline | Enhanced saturation/contrast |
| Active NPC Cap | `12` (`6` navigating) | `24` (`14` navigating) |

---

## 4. Mobile Renderer Limitations & Deferred Effects

- **Implemented:** Procedural world-space shaders, shared `FastNoiseLite` PBR maps (albedo/normal/roughness/AO), dynamic time-of-day grading, shadow cascades (`PARALLEL_2_SPLITS` on Medium), lightweight `CPUParticles3D` dust motes.
- **Simulated / Approximated:** Damp wall base darkening & mortar AO are computed analytically in shaders instead of real baked GI/SSAO; micro-bump normals use lightweight world-space derivatives.
- **Deferred (Post-Phase 3):** Baked ASTC/ETC2 trim sheets (Phase 7), tree wind vertex sway, headlight/lamp pools for dusk/night, puddle reflections.
- **Unsupported / Avoided on Godot 4.3 Mobile Renderer:** Screen-Space Reflections (SSR), Screen-Space Indirect Lighting (SSIL), SDFGI, Volumetric Fog/Lighting, and expensive Subsurface Scattering (SSS) are intentionally omitted or unavailable in Mobile renderer to protect Android GPU fill-rate and compatibility.

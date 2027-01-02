# Shuklaganj Streets — Phase 8 Implementation Report

**Branch:** `feat/phase8-visual-overhaul`  
**Base Commit:** `4356511184c54a953753a51dc9a44c7b64839eff`  
**Engine:** Godot `4.3-stable` · **Renderer:** `Mobile` · **SaveSchema:** `v2` (unchanged)

---

## 1. Stage-by-Stage Summary

### Stage 8.0 — Audit, Baseline & Visual Plan
- Audited all 9 chunks, shaders, `MaterialLibrary`, `EnvironmentManager`, `SettingsManager`, `Player`, `NPC`, `Motorcycle`, `Traffic`, `CameraRig`, and HUD scenes.
- Published [PHASE_8_VISUAL_AUDIT.md](file:///c:/Users/VISHAL/Desktop/gangapaar/docs/PHASE_8_VISUAL_AUDIT.md) and [PHASE_8_VISUAL_STYLE_GUIDE.md](file:///c:/Users/VISHAL/Desktop/gangapaar/docs/PHASE_8_VISUAL_STYLE_GUIDE.md).

### Stage 8.1 — Terrain, Ground & Surface Materials
- **Added:** `assets/shaders/ground_terrain.gdshader` (world-space XZ noise projection with tier-gated detail bump and AO so `±48 m` chunk borders align seamlessly without UV stretching).
- **Modified:** `scripts/graphics/material_library.gd` (added `bazaar_ground`, `farmland_soil`, `crop_green`, `crop_mustard`, `pond_water`, `plaster_temple`, `plaster_temple_spire`, `plaster_school`, `plaster_house_ochre`, `plaster_house_sage`, `road_marking_white`, `road_marking_yellow`, `metal_pole`, `roof_trim`).
- **Modified:** All 8 remaining chunks (`chunk_1_0.tscn`, `chunk_-1_0.tscn`, `chunk_0_1.tscn`, `chunk_0_-1.tscn`, `chunk_1_1.tscn`, `chunk_1_-1.tscn`, `chunk_-1_1.tscn`, `chunk_-1_-1.tscn`) wired with `SurfaceMaterialApplier`.

### Stage 8.2 — Roads, Pavements & Junctions
- **Added:** `scripts/graphics/road_details_builder.gd` — generates batched single-draw-call `SurfaceTool` `ArrayMesh`es for dashed road centerlines, junction stop bars, zebra crossings matching `data/locations/road_network.json` (`cross_bazaar_west`, `cross_bazaar_east`, `cross_bazaar_south`, `cross_mohalla_north`), non-blocking roadside shoulders, and a compacted `BazaarPlazaApron` around Central Bazaar.
- **Modified:** `chunk_0_0.tscn`, `chunk_1_0.tscn`, `chunk_-1_0.tscn`, `chunk_0_1.tscn`.

### Stage 8.3 — Buildings, Shops & Town Identity
- **Added:** `scripts/graphics/building_facade_builder.gd` — adds plinths, roof parapets, doors, framed windows with chhajja sunshades, awning support posts, stepped temple shikhara tiers + brass kalash, rooftop water tanks, and readable `Label3D` signboards (`GANGA RAAM DHABA`, `KIRANA STORE`, `BHOLENATH SWEETS`, `GOKUL BABA TEMPLE`, `SHUKLAGANJ VIDYALAYA`) with zero extra `CollisionShape3D` nodes.
- **Modified:** `chunk_0_0.tscn`, `chunk_1_0.tscn`, `chunk_-1_0.tscn`, `chunk_0_1.tscn`, `chunk_-1_1.tscn`.

### Stage 8.4 — Sky, Lighting, Shadows & Atmosphere
- **Modified:** `scenes/world/sky_lighting.tscn` (tuned `ProceduralSkyMaterial` sun/sky/ground curves, `shadow_bias = 0.04`, `shadow_normal_bias = 1.6`, `directional_shadow_fade_start = 0.8`, `tonemap_white = 1.2`, `fog_aerial_perspective = 0.35`).
- **Modified:** `scripts/graphics/environment_manager.gd` (time-of-day sky top color blending and tier-scaled shadow/fog settings while preserving `compute_lighting_profile()` compatibility).

### Stage 8.5 — Vegetation & Environmental Storytelling
- **Added:** `scripts/graphics/chunk_environment_populator.gd` — deterministically populates `MultiMeshInstance3D` trees (trunk + canopy) and grass tufts (density scaled by `LOW` 35% / `MEDIUM` 70% / `HIGH` 100%), streetlamp poles along roads, market *thela* carts in Bazaar, and entrance gate pillars at Temple and School.
- **Modified:** All 9 chunk `.tscn` files; removed the trunkless floating `OrchardTree1`/`OrchardTree2` cubes from `chunk_1_-1.tscn`.

### Stage 8.6 — Player, NPC & Vehicle Presentation
- **Modified:** `scenes/player/player.tscn` — upgraded player from a blue `CapsuleMesh` + yellow box visor to a grounded low-poly articulated humanoid (shirt, head, hair, sunglasses visor, trousers, shoes, arms, backpack) matching NPC/motorcycle scale (`1.75 m`) while preserving `CollisionShape3D`, `InteractionDetector`, `VisualRoot`, and `player_controller.gd`.

### Stage 8.7 — Camera, HUD & Mobile Presentation
- **Modified:** `scenes/player/camera_rig.tscn` & `scripts/camera/third_person_camera.gd` — tuned framing (`follow_offset.y = 1.62`, `default_arm_length = 4.5`, initial pitch `-14°`, `SpringArm3D.margin = 0.18`).
- **Modified:** `scenes/ui/game_hud.tscn` & `scenes/ui/vehicle_hud.tscn` — applied cohesive warm-charcoal & saffron-gold `StyleBoxFlat` themes with pressed states and `◀`/`▶` steer icons while preserving all `NodePath`s, touch zones, `DebugPanel` toggle, and `GFX` tier toggle.

### Stage 8.8 — Performance, Validation & Regression Gate
- **Executed:** PowerShell `.tscn` structural check across all 14 modified scene files — all `load_steps` counts verified exact (`ext_resource + sub_resource + 1`).
- **Not Executed (Environment Limitation):**
  - `python3 tools/validate_project.py` (Python is not installed in this Windows environment).
  - `godot --headless --path . res://tests/verify_scripts.tscn` and `res://tests/run_tests.tscn` (Godot `4.3-stable` binary is not installed in this Windows environment).
  - Android ARM64 APK export and on-device FPS/draw-call profiling (`godot-android-ci.yml` handles this in CI or on a local Godot/Android machine).

---

## 2. Systems Preserved (Verified Unchanged)
- `project.godot` autoloads (7 autoloads, unchanged).
- `SaveSchema` v2 (`scripts/save/save_schema.gd` untouched).
- `TrafficManager`, `RoadNetwork`, `JunctionController`, `PedestrianCrossingAdvisor`, `TrafficPlayerAwareness`, `TrafficLodScheduler`, and `data/locations/road_network.json`.
- `PlayerController`, `MotorcycleController`, `NpcController`, `WorldManager`, `ChunkLoader`, and `SettingsManager` (`low` / `medium` / `high` tiers).

---

## 3. Deferred Ideas (Out of Scope for Phase 8)
- Baked Blender `.glb` character/vehicle meshes with skeletal animations.
- Mission engine (`MissionManager`) and 2D town map overlay (`map_overlay.tscn`).
- Expanding the `3×3` chunk grid to `5×5` and adding auto-rickshaw traffic.

# Shuklaganj Streets — Phase 8 Visual Audit (Stage 8.0)

**Branch:** `main`  
**Commit SHA:** `4356511184c54a953753a51dc9a44c7b64839eff`  
**Working Tree:** Clean (at start of Stage 8.0)  
**Engine:** Godot `4.3-stable` · **Renderer:** `Mobile` (`renderer/rendering_method="mobile"`) · **SaveSchema:** `v2`

---

## 1. Repository & System Inventory (Verified on Disk)

### 1.1 Main World & Chunk Architecture
- **Main Scene:** `res://scenes/boot/main_world.tscn` (`MainWorld`)
  - Autoloads in `project.godot`: `EventBus`, `SettingsManager`, `DataRegistry`, `InputManager`, `GameManager`, `SaveManager`, `AudioManager` (7 autoloads — must remain unchanged).
  - World orchestration: `WorldManager` (`scripts/world/world_manager.gd`), `ChunkLoader` (`scripts/world/chunk_loader.gd`), `WorldStateStore` (`scripts/world/world_state_store.gd`), `TimeOfDay` (`scripts/world/time_of_day.gd`).
- **Chunk Manifest:** `data/locations/world_chunks.json` (`3 × 3` grid, `96.0 m × 96.0 m` per chunk, centered origin).
  - `scenes/world/chunk_base.tscn` (template with `NavigationRegion3D/{Terrain, Roads, Buildings}`, `Props`, `Foliage`, `Interactables`, `MissionZones`, `SpawnPoints/{NPCSpawns, VehicleSpawns}`).
  - 9 chunk scenes under `scenes/world/chunks/`:
    - `chunk_0_0.tscn` (Central Bazaar Crossroad, biome `bazaar`)
    - `chunk_1_0.tscn` (Gokul Baba Temple & East Road, biome `temple_road`)
    - `chunk_-1_0.tscn` (Local School & West Road, biome `school_road`)
    - `chunk_0_1.tscn` (Residential Mohalla South, biome `residential`)
    - `chunk_0_-1.tscn` (North Track & Fields, biome `farmland`)
    - `chunk_1_1.tscn` (Southeast Agricultural Fields, biome `farmland`)
    - `chunk_-1_1.tscn` (Southwest Lane & Houses, biome `residential`)
    - `chunk_1_-1.tscn` (Northeast Orchards & Pond, biome `farmland`)
    - `chunk_-1_-1.tscn` (Northwest Farmland, biome `farmland`)

### 1.2 Terrain, Ground, Roads & Junctions
- **Terrain:** Every chunk uses a `StaticBody3D` (`Terrain`) at `y = -0.5` with a `96 × 1 × 96` `BoxShape3D` and `BoxMesh` (`collision_layer = 65`: `world_static` + `camera_blocker`).
- **Roads:** Flat `BoxMesh` strips at `y = 0.04` (top surface `y = 0.08`, thickness `0.08 m`, width `8 m` for `MainRoadEW`, `6 m` for `MarketLaneNS`/`MohallaLaneNS`, `5 m` for `MohallaCrossEW`/`DirtTrackNS`/`FieldTrackEW`/`LaneEW`).
- **Road Network & Traffic Data:** `data/locations/road_network.json` (`driving_side: "left"`, `surface_y_default: 0.08`, `ground_collision_y_default: 0.0`), 2 junctions (`junc_bazaar_central` signalized, `junc_mohalla_cross` priority `ns`), 4 pedestrian crossings (`cross_bazaar_west`, `cross_bazaar_east`, `cross_bazaar_south`, `cross_mohalla_north`).
- **Traffic System:** `TrafficManager` (`scripts/traffic/traffic_manager.gd`), `TrafficPool`, `JunctionController`, `TrafficSignalVisual` (lightweight unshaded poles spawned at runtime), `PedestrianCrossingAdvisor`, `TrafficPlayerAwareness`, `TrafficAudioPool`, `TrafficLodScheduler`.

### 1.3 Buildings & Landmarks
- All buildings are currently inline `StaticBody3D` + `BoxMesh` primitives inside chunk `.tscn` files (there are no separate `scenes/world/buildings/` or `scenes/props/` scenes on disk yet, despite `docs/ARCHITECTURE.md` listing them as future structure):
  - `chunk_0_0.tscn`: `GangaRaamDhaba` (`14×4.4×9` + awning), `KiranaStore` (`12×4.2×8` + awning + shutter), `BholenathSweets` (`12×4.2×8` + awning + shutter), `BrickCompoundWall` (`10×2.2×0.6`), `DhabaBench`, `GrassVergeWest`.
  - `chunk_1_0.tscn`: `GokulBabaTemple` (`14×5×12` hall + `5.5×9×5.5` `Shikhara` box).
  - `chunk_-1_0.tscn`: `SchoolMainWing` (`26×6×9`), `SchoolWestWing` (`7×5×14`).
  - `chunk_0_1.tscn`: `HouseNW`, `HouseNE`, `HouseSW`, `HouseSE` (`11×4.6×10` boxes).
  - `chunk_-1_1.tscn`: `HouseA`, `HouseB` (`11×4.4×9` boxes).
  - `chunk_-1_-1.tscn`: `TubeWellShed` (`6×3.2×5` box), `FarmlandPlot` (`38×0.25×38` box).
  - `chunk_0_-1.tscn`: `CropWest`, `CropEast` (`32×0.25×36` boxes).
  - `chunk_1_1.tscn`: `MustardPlot`, `WheatPlot` (`36×0.3×30` boxes).
  - `chunk_1_-1.tscn`: `PondPlaceholder` (`26×0.1×22` box), `OrchardTree1`, `OrchardTree2` (`4×3.5×4` floating green boxes at `y = 3.5` with no trunks!).

### 1.4 Existing Shaders, Materials & Graphics Settings
- **Shaders (`assets/shaders/`):**
  - `road_surface.gdshader`: world-space XZ value noise + optional detail bump.
  - `brick_wall.gdshader`: world-space running-bond brick + mortar + optional AO/detail.
  - `weathered_plaster.gdshader`: world-space plaster wear + damp base darkening (`damp_height`) + optional AO/detail.
  - `shop_shutter.gdshader`: corrugated UV sine-ribbed metal shutter.
- **Material System:** `MaterialLibrary` (`scripts/graphics/material_library.gd`) caches 12 keys (`concrete_road`, `dusty_road`, `brick_wall`, `plaster_dhaba`, `plaster_kirana`, `plaster_sweets`, `plaster_cream`, `soil_mud`, `grass_vegetation`, `shop_shutter`, `awning_blue`, `wood_bench`) and `SurfaceMaterialApplier` (`scripts/graphics/surface_material_applier.gd`) applies them.
  - **Key Finding:** Only `chunk_0_0.tscn` uses `SurfaceMaterialApplier`! All 8 other chunks still use inline flat-color `StandardMaterial3D` subresources.
- **Sky & Lighting:** `scenes/world/sky_lighting.tscn` (`SunLight` `DirectionalLight3D` + `WorldEnvironment` with `ProceduralSkyMaterial` + `fog_enabled = true`) driven by `EnvironmentManager` (`scripts/graphics/environment_manager.gd`) via `EventBus.world_time_changed`.
- **Quality Presets:** `SettingsManager` (`scripts/managers/settings_manager.gd`) + `MobileControlMath.get_tier_profile()` (`scripts/utils/mobile_control_math.gd`) support `low`, `medium`, and `high`:
  - `low`: `scaling_3d=0.72`, `shadow_atlas=512` (`ORTHOGONAL`, `38 m`), `camera_far=190`, `detail_maps=false`, `ao_enabled=false`, `dust_enabled=false`, `npc_active_cap=12`, `traffic_active_cap=3`.
  - `medium`: `scaling_3d=0.88`, `shadow_atlas=1024` (`PARALLEL_2_SPLITS`, `65 m`), `camera_far=280`, `detail_maps=true`, `ao_enabled=true`, `dust_enabled=true`, `npc_active_cap=24`, `traffic_active_cap=6`.
  - `high`: `scaling_3d=1.0`, `shadow_atlas=2048` (`PARALLEL_2_SPLITS`, `90 m`), `camera_far=360`, `detail_maps=true`, `ao_enabled=true`, `dust_enabled=true`, `npc_active_cap=32`, `traffic_active_cap=10`.

### 1.5 Player, NPC, Vehicles, Camera & HUD
- **Player (`scenes/player/player.tscn`):** Blue `CapsuleMesh` (`r=0.34, h=1.72`) + yellow `BoxMesh` visor (`FacingVisor`).
- **NPCs (`scenes/npcs/npc_base.tscn`):** Articulated 6-box humanoid (`Torso`, `Head`, `LeftLeg`, `RightLeg`, `LeftArm`, `RightArm`) + 5 toggleable box accessories (`AccApron`, `AccCap`, `AccGlasses`, `AccBackpack`, `AccDupatta`).
- **Player Motorcycle (`scenes/vehicles/motorcycle.tscn`):** Multi-part primitive commuter bike (`ChassisFrame`, `FuelTank`, `Seat`, `Handlebar`, `Headlight`, `TailLight`, `FrontWheel`, `RearWheel`, `Mudguard`, `Exhaust`) with `StandardMaterial3D` materials.
- **Traffic Vehicles (`scenes/traffic/vehicles/traffic_car.tscn`, `traffic_motorcycle.tscn`):** Multi-part primitive hatchback and commuter bike + rider.
- **Camera (`scenes/player/camera_rig.tscn`):** `Node3D` -> `PitchPivot` -> `SpringArm3D` (`spring_length = 4.8`, `collision_mask = 64`) -> `Camera3D` (`fov = 60.0`, `near = 0.2`, `far = 190.0`).
- **HUD (`scenes/ui/game_hud.tscn`, `scenes/ui/vehicle_hud.tscn`):** Prototype `StyleBoxFlat` dark-navy translucent panels and circular/rounded buttons (`GFX: LOW`, `HUD: OFF`, `MENU`, `INTERACT`, `SPRINT`, `JUMP`, `<`, `>`).

---

## 2. Baseline Visual & Tooling Status

- **Baseline Screenshots & Live Device Metrics:** **Not captured in this environment.** Neither `godot` (4.3-stable) nor `python` is installed in this local Windows shell, so headless test execution, live scene rendering, and Android APK profiling could not be run locally.
- **Existing CI / Historical Baseline:** `docs/PHASE_7_FINAL_REPORT.md` records 215 checks across 14 suites in `tests/run_tests.gd` (validated in CI workflow `.github/workflows/godot-android-ci.yml`).

---

## 3. Prioritised Visual Issue Inventory (Ranked by Impact & Risk)

| Rank | Issue | Impact | Risk | Mapped Files / Systems | Target Stage |
|---|---|---|---|---|---|
| 1 | **8 of 9 chunks lack `MaterialLibrary` shaders** — flat untextured `StandardMaterial3D` boxes for terrain, roads, buildings, and crops | Very High | Low | `scenes/world/chunks/chunk_*.tscn`, `scripts/graphics/material_library.gd`, `scripts/graphics/surface_material_applier.gd` | 8.1 |
| 2 | **Buildings are unadorned plain boxes** — no roofs/parapets, plinths, doors, windows, pillars, temple shikhara tiers, or readable shop signage | Very High | Low–Med | `scenes/world/chunks/chunk_0_0.tscn`, `chunk_1_0.tscn`, `chunk_-1_0.tscn`, `chunk_0_1.tscn`, `chunk_-1_1.tscn`, new reusable `scenes/world/props/` or `buildings/` components | 8.3 |
| 3 | **Roads & junctions look like flat strips** — no kerbs/shoulders, zebra crossings (despite `road_network.json` crossings), lane/stop lines, or surface wear | High | Low | `chunk_0_0.tscn`, `chunk_1_0.tscn`, `chunk_-1_0.tscn`, `chunk_0_1.tscn`, `chunk_-1_1.tscn`, `assets/shaders/road_surface.gdshader` | 8.2 |
| 4 | **Sparse vegetation & floating orchard cubes** — `chunk_1_-1.tscn` has trunkless floating `4×3.5×4` boxes; no roadside neem/peepal trees, shrubs, poles, stalls, or drains | High | Low | `scenes/world/chunks/*.tscn`, new low-poly `scenes/props/` + `MultiMeshInstance3D` where appropriate | 8.5 |
| 5 | **Player is a blue capsule with a yellow box visor** — clashes with articulated NPCs and multi-part motorcycle | High | Low | `scenes/player/player.tscn`, `scripts/player/player_controller.gd` (preserve movement/collision) | 8.6 |
| 6 | **Ground/terrain uniformity & flat crop blocks** — `96×96` flat `BoxMesh`es with no roadside verges, field bunds, or pond/water detail | Medium–High | Low | `scenes/world/chunks/*.tscn`, `scripts/graphics/material_library.gd` | 8.1 / 8.5 |
| 7 | **HUD & VehicleHUD look like prototype debug UI** — raw text labels (`GFX: LOW`, `HUD: OFF`, `<`, `>`), basic styling, no cohesive palette | Medium | Low | `scenes/ui/game_hud.tscn`, `scenes/ui/vehicle_hud.tscn`, `scripts/ui/hud_controller.gd`, `scripts/ui/vehicle_hud_ui.gd` | 8.7 |
| 8 | **Sky, horizon & shadow tuning** — `ProceduralSkyMaterial` ground/horizon transition is basic; shadow bias/distance and preset differentiation can be refined | Medium | Low | `scenes/world/sky_lighting.tscn`, `scripts/graphics/environment_manager.gd`, `scripts/utils/mobile_control_math.gd` | 8.4 |
| 9 | **Vehicle & NPC material/silhouette polish** — boxy headlights/tires/riders; shared materials can be unified and grounded | Medium | Low | `scenes/vehicles/motorcycle.tscn`, `scenes/traffic/vehicles/*.tscn`, `scenes/npcs/npc_base.tscn` | 8.6 |

---

## 4. Systems Explicitly Preserved (Do Not Break)

- `SaveSchema` v2 (`scripts/save/save_schema.gd`) — zero schema changes.
- All 7 autoloads and their names/order in `project.godot`.
- `TrafficManager`, `RoadNetwork`, `JunctionController`, `PedestrianCrossingAdvisor`, `TrafficPlayerAwareness`, `TrafficLodScheduler`, left-hand traffic rules, and `data/locations/road_network.json` coordinates (`surface_y = 0.08`, lane offsets).
- `WorldManager` / `ChunkLoader` `3×3` `96 m` chunk streaming and `NavigationRegion3D` structure.
- `PlayerController` / `MotorcycleController` physics, collision layers/masks, speeds, and `Interactable` `Area3D` triggers.
- `SettingsManager` `low` / `medium` / `high` presets and `user://settings.cfg`.

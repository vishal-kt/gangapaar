# Phase 2 Report — Shuklaganj Streets

- **Pinned Engine Version:** **Godot 4.3-stable** (`config_version=5`, `Mobile` renderer — unchanged, not upgraded)
- **Phase 1 Status:** Implementation-complete, **runtime-testing-pending**
- **Phase 2 Status:** Implementation-complete, static-audited, **runtime-testing-pending**

> **Honesty Statement:** Godot Engine and Android hardware are **not** available in this cloud workspace. Zero runtime tests, editor launches, or physical phone benchmarks have been executed here. Do **not** treat any feature as runtime-verified until you run the scenes and tests locally.

---

## 1. Pre-Phase 2 Static Audit of Phase 1 & Fixes Applied

Before implementing Phase 2, every Phase 1 script, scene, `project.godot`, and `export_presets.cfg` was statically audited for GDScript 2.0 syntax/typing, `NodePath`s, signal wiring, physics layers/masks, input handling, camera/player integration, and Android export configuration.

### Issues Identified & Fixed
1. **Pause/Input Decoupling Gap (`input_manager.gd`, `game_manager.gd`):** Paused states did not block `jump`/`interact`/`move`/`sprint` reads in `InputManager`. Fixed by adding `InputManager.gameplay_input_enabled` (driven by `GameManager.set_state`) and `process_mode = Node.PROCESS_MODE_ALWAYS` — preserving strict acyclicity (zero `InputManager -> GameManager` ref).
2. **Initial Player Facing Direction (`scenes/player/player.tscn`):** `VisualRoot` faced `+Z` toward the camera instead of `-Z` toward the road/north wall. Fixed by rotating `VisualRoot` 180° around Y (`Transform3D(-1, 0, 0, 0, 1, 0, 0, 0, -1, 0, 0, 0)`).
3. **Dynamic Safe Area on 180° Flip (`scripts/ui/hud_controller.gd`):** Safe-area margins only ran once in `_ready()`. Connected `get_viewport().size_changed` to `_apply_safe_area()` so flipping `sensor_landscape` re-applies notch insets.
4. **Headless CLI Safety & Save Error Logging (`settings_manager.gd`, `game_manager.gd`):** Added `DisplayServer.get_name() == "headless"` guards before `screen_set_keep_on` / `directional_shadow_atlas_set_size`, and logged warnings when `ConfigFile.save()` returns an error.
5. **Android APK Exclusion (`export_presets.cfg`):** Added `tests/*` to `exclude_filter` so automated test scripts stay out of exported Android APKs.
6. **Scene `load_steps` Exactness (`player.tscn` + 5 chunk scenes):** Corrected `load_steps` headers to match exact resource counts (`0 warnings` across all 18 scenes).

*(No Godot 3 APIs, broken `NodePath`s, invalid input actions, or network permissions were found.)*

---

## 2. Implemented Features (Phase 2)

### Expandable Offline Data & Utilities
- `scripts/utils/json_loader.gd` — Safe offline JSON parser with explicit error logging.
- `scripts/utils/math_utils.gd` — Pure centered chunk-grid math (`chunk_size = 96 m`), ring generators (Manhattan for Low tier, Chebyshev for Medium tier, arbitrary radius), distance sorting, and `12 m` unload hysteresis math.
- `scripts/managers/data_registry.gd` — New autoload registered after `SettingsManager` and before `InputManager`. Loads arbitrary integer `(cx, cz)` chunks from JSON with **no hard-coded 3×3 limit**.
- `data/locations/world_chunks.json` — Expandable manifest mapping the initial 9 chunks (`-1..1`, `-1..1`).
- `data/locations/landmarks.json` — Editable definitions for all 9 initial fictionalized Shuklaganj/Maswasi landmark categories.

### Chunk Streaming, Clock & World State
- `scripts/world/world_state_store.gd` — Zero-autoload-dependency runtime delta store (local `flag_changed` signal, collected IDs, per-chunk deltas, `to_dict()` / `from_dict()` ready for Phase 4 save integration).
- `scripts/world/time_of_day.gd` — Lightweight integer-minute town clock driving `DirectionalLight3D` sun angle and emitting `EventBus.world_time_changed`.
- `scripts/world/chunk_data.gd` — Chunk root script exposing `chunk_coord`, `biome`, `NavigationRegion3D`, spawn markers, world-state hooks, and an edge-matched flat CCW `NavigationMesh` fallback (leaving any editor-baked mesh untouched).
- `scripts/world/chunk_loader.gd` — Threaded `ResourceLoader.load_threaded_request` loader capped at **1 instantiation/frame** with clean cancellation & failure guards.
- `scripts/world/world_manager.gd` — Manifest-driven streaming orchestrator (`Low` tier: Manhattan radius 1 = 5 chunks; `Medium` tier: Chebyshev radius 1 = 9 chunks; expandable by adding JSON entries), `12 m` unload hysteresis, `NavigationServer3D` edge connection margin (`0.5 m`), and `EventBus` signal forwarding.
- `scripts/world/landmark_trigger.gd` — Lightweight `Area3D` (layer 8 `mission_zone`, mask 2 `player`) announcing landmark entry via `EventBus`.

### World Scenes (Greybox 3 × 3 Starting Area)
- `scenes/world/sky_lighting.tscn` — Mobile-tuned sun & procedural sky driven by `TimeOfDay`.
- `scenes/world/chunk_base.tscn` — Standardized template hierarchy matching `ARCHITECTURE.md`.
- `scenes/world/chunks/chunk_0_0.tscn` — Central Bazaar, Ganga Raam Dhaba, Kirana Store, Bholenath Sweets, crossroad roads, NPC/vehicle spawn markers.
- `scenes/world/chunks/chunk_1_0.tscn` — Gokul Baba Temple & east road.
- `scenes/world/chunks/chunk_-1_0.tscn` — Local School & west road.
- `scenes/world/chunks/chunk_0_1.tscn` — Residential Mohalla.
- `scenes/world/chunks/chunk_0_-1.tscn`, `chunk_1_1.tscn`, `chunk_-1_1.tscn`, `chunk_1_-1.tscn`, `chunk_-1_-1.tscn` — Dirt tracks, crop fields, orchard/pond placeholder, residential lane, and tube-well shed.
- `scenes/boot/main_world.tscn` — Wired to `SkyLighting` + `WorldManager` (`ChunkLoader`, `WorldStateStore`, `TimeOfDay`, `LoadedChunks`) + `Player` + `CameraRig` + `GameHUD`. *(Phase 1 `scenes/world/phase1_greybox.tscn` preserved untouched.)*
- `scripts/ui/hud_controller.gd` — Extended debug readout (strictly via `EventBus`) to display `Chunk: (x,z) [N loaded]` and last entered `Area`.

### Safeguard Test Assets
- `scenes/tests/nav_seam_test.tscn` + `scripts/tests/nav_seam_test.gd` — Standalone `NavigationRegion3D` stitching verification scene (`chunk_0_0` + `chunk_1_0`, checks path crossing seam `x = 48.0 m`).
- `tests/run_tests.gd` + `tests/test_chunk_math.gd` — Headless pure-logic suite testing chunk math, expandable rings, unload hysteresis, `WorldStateStore` round-trip, and JSON manifests (preloaded directly for cold CLI runs).

---

## 3. Static Verification Results

Ran automated Python static validator across **all 21 `.gd` scripts, 18 `.tscn` scenes, 2 `.json` manifests, `project.godot`, and `export_presets.cfg`**:

| Check | Result |
|---|---|
| `project.godot` pinned to `4.3` + `Mobile` + `sensor_landscape` | **PASS** |
| Autoload boot order & acyclicity (`EventBus` → `SettingsManager` → `DataRegistry` → `InputManager` → `GameManager`) | **PASS** (`EventBus:[]`, `SettingsManager:['EventBus']`, `DataRegistry:[]`, `InputManager:['EventBus','SettingsManager']`, `GameManager:['EventBus','InputManager']`) |
| `export_presets.cfg` offline check (`internet=false`, `access_network_state=false`, `arm64-v8a=true`) | **PASS** |
| Zero network/HTTP/WebSocket APIs in GDScript | **PASS** |
| Zero Godot 3 deprecated APIs | **PASS** |
| Input actions match `project.godot` | **PASS** |
| Unique `class_name`s, zero autoload collisions | **PASS** |
| JSON syntax, unique IDs, landmark→chunk cross-refs, existing scene paths | **PASS** (9 chunks, 9 landmarks) |
| All `res://` refs, `ExtResource`, `SubResource`, `Transform3D` 12-float format, `NodePath` resolution | **PASS** |
| Chunk `chunk_coord` matches `world_chunks.json` & standard sub-nodes exist | **PASS** |
| Exact `.tscn` `load_steps` counts | **PASS (0 errors, 0 warnings)** |
| Python mirror test of `MathUtils` chunk & hysteresis equations | **PASS** |

---

## 4. Runtime-Tested Features

- **None.** Neither Godot 4.3-stable nor an Android emulator/device is present in this environment. No FPS, memory, navigation stitching, or touch-responsiveness claims are made yet.

---

## 5. How to Run Local Verification Tests (Before Phase 3)

1. **Headless Unit Tests:**
   ```bash
   godot --headless -s res://tests/run_tests.gd
   ```
   Expected: `Result: 5 passed, 0 failed` (exit code `0`).
2. **Navigation Seam Test Scene:**
   - Open `res://scenes/tests/nav_seam_test.tscn` in Godot 4.3-stable → press **F6**.
   - Expected on-screen label: `NavSeamTest: PASS: ... | crossed x=48.0 | goal dist=...`
3. **Main World Streaming Run:**
   - Press **F5** (`res://scenes/boot/main_world.tscn`).
   - Walk east into `chunk_1_0` (Gokul Baba Temple), west into `chunk_-1_0` (Local School), south into `chunk_0_1` (Residential Mohalla), and southeast into `chunk_1_1` (Countryside). Confirm `Chunk: (x,z)` and `Area:` update cleanly, roads meet flush at seams, and `GFX: LOW` (5 chunks) vs `GFX: MEDIUM` (9 chunks) changes loaded count cleanly without freezing.

---

## 6. Known Issues & Limitations

1. **Flat Fallback `NavigationMesh` Ignores Greybox Building Footprints:** `ChunkData._create_flat_edge_matched_navmesh()` covers the full `96 × 96 m` ground plane so seam stitching can be verified immediately. Before Phase 3 NPCs walk around buildings, bake proper obstacle-carved `NavigationMesh` resources per chunk in Godot 4.3 (making sure seam edges stay aligned).
2. **`Low` Tier Diagonal Visibility Gap:** With `low_tier_use_manhattan = true` and `radius = 1`, diagonal chunks (e.g. `(1, 1)` when standing at `(0, 0)`) are unloaded until the player steps closer — fine with distance fog, and configurable via `WorldManager.low_tier_use_manhattan`.
3. **No Save Slot File Yet:** `WorldStateStore` holds runtime deltas across chunk unloads/reloads in memory; disk persistence (`slot_0.json` + `.bak` + recovery) arrives in Phase 4.
4. **Placeholder Primitives Only:** Buildings, crops, and pond are colored box meshes with zero textures, audio, NPCs, or vehicles yet.
5. **Phase 1 & Phase 2 Remain Runtime-Unverified:** Must be executed on PC and Android before moving to Phase 3.

---

## 7. Features Requiring Physical Android Device Testing

- [ ] Phase 1 multi-touch joystick + right camera drag + `JUMP` / `SPRINT` / `INTERACT` ergonomics.
- [ ] `sensor_landscape` 180° flip dynamically re-applying camera cutout safe margins.
- [ ] Threaded chunk loading (`ResourceLoader.load_threaded_request`) frame-time spikes on real 4 GB and 6–8 GB devices (watch `FPS` & `Draws` while crossing seams).
- [ ] `GFX: LOW` (5 chunks, `0.75×` scale) vs `GFX: MEDIUM` (9 chunks, `0.9×` scale) real RAM (PSS) and thermal behavior.
- [ ] Offline launch & full chunk traversal with Airplane Mode ON.
- [ ] `TimeOfDay` sun rotation shadow flicker/shimmer check on mobile GPU drivers (Adreno / Mali).
- [ ] `NavSeamTest` PASS confirmation on Godot 4.3-stable runtime (`edge_connection_margin = 0.5`).

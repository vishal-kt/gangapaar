# Changelog — Shuklaganj Streets

All notable changes to the Godot 4.3-stable project plan, architecture, and implementation phases are recorded here.

## [0.7.9] — Phase 7 Complete: Stages 4–9 Living Town & Traffic Ecosystem (2026-12-28)

### Status Honesty
- **Static Audit & Python Mirror Checks:** **PASS — EXECUTED (`0 errors, 0 warnings`)** across `78 .gd`, `27 .tscn`, `4 .gdshader`, `13 data/*.json`, `14 project .json` (`111` incl. `build/.gradle`).
- **Godot 4.3-stable CLI / Gameplay / Android APK / Device Profiling:** **BLOCKED / NOT TESTED** (`NO_GODOT_CLI`). **Phase 8 NOT started.**

### Added & Integrated
- **Stage 4 (TrafficManager & Pooling):** Persistent `MainWorld/TrafficManager/ActivePool` (zero new autoloads), `TrafficPool`, `TrafficSpawnPolicy`, and single-source-of-truth active caps (`LOW=3`, `MEDIUM=6`, `HIGH=10`) via `MobileControlMath` / `SettingsManager`. Fixed `coord` array parsing in `test_phase7_traffic_vehicles.gd`.
- **Stage 5 (Traffic Rules & Intersections):** `JunctionController` (`junc_bazaar_central` signal cycle + `junc_mohalla_cross` priority/FIFO/deadlock expiry) and unshaded `TrafficSignalVisual` poles (zero edits to `chunk_0_0.tscn`).
- **Stage 6 (Pedestrian Awareness):** `PedestrianCrossingAdvisor` over the 4 Stage 2 crossings with staggered `0.25–0.40 s` updates and `6.0 s` deadlock guard; minimal non-breaking `NpcController` & `NpcSpawner` integration with pool reset.
- **Stage 7 (Player Interaction & Audio):** `TrafficPlayerAwareness` (protects player, riding/parked motorcycle, lead vehicle; pause/overlay gating) and bounded `TrafficAudioPool` (**max 2 `AudioStreamPlayer3D` voices** reusing `AudioManager.BUS_SFX`). Player masks untouched (`motorcycle=21`, `player=29`).
- **Stage 8 (Optimization):** `TrafficLodScheduler` (NEAR 1× / MED ½× / FAR ¼× staggered `dt`, `12 m` hysteresis, tier-gated shadows) and `TrafficManager.get_perf_snapshot()`.
- **Stage 9 (Final Audit & Docs):** Added 78 checks across Stages 4–9 (**215 total cumulative checks** in `tests/run_tests.gd`, all 137 prior checks preserved). Published `TRAFFIC_SYSTEM.md`, `PHASE_7_FINAL_REPORT.md`, `PHASE_7_FINAL_AUDIT.md`, and stage docs 4–8. `SaveSchema` remains v2.

## [0.7.3] — Phase 7 Stage 3: AI Traffic Vehicle Foundation (2026-12-28)

### Status Honesty
- **Static Audit & Python Mirror Check:** **PASS — EXECUTED (`0 errors, 0 warnings`)** across `63 .gd`, `27 .tscn`, `4 .gdshader`, `13 data/*.json`, `14 project .json` (`111` incl. `build/.gradle`).
- **Godot CLI / Runtime:** **BLOCKED / NOT TESTED** (Godot 4.3-stable CLI unavailable here). **Stage 4 NOT started.**

### Added & Updated
- **Zero-Autoload Vehicle Scripts (`scripts/traffic/vehicles/`):** `TrafficVehicleData`, `TrafficVehicleMath` (`-Z` forward yaw, Indian LHT compatibility, stop-distance speed cap, anti-overshoot waypoint stepping, lean & wheel-spin math), `TrafficVehicleBase` (`CharacterBody3D`, `collision_layer = 8`, `collision_mask = 1`), `TrafficMotorcycle` (visual lean + 2-wheel spin), and `TrafficCar` (level hatchback + 4-wheel spin, conservative turn rate). Zero `RigidBody3D`, zero raycasts, zero per-vehicle audio, zero `InputManager`/`TrafficManager` coupling.
- **Unbranded Low-Poly Scenes (`scenes/traffic/vehicles/`):** `traffic_motorcycle.tscn` (with rider silhouette) and `traffic_car.tscn` (compact hatchback with continuous tinted glass band, zero interior mesh). Player `scenes/vehicles/motorcycle.tscn` remains untouched (`collision_mask = 21`).
- **Tests & Docs:** Added `tests/test_phase7_traffic_vehicles.gd` (18 checks) and registered it in `tests/run_tests.gd` (**137 total checks**; all 119 prior checks untouched). Published `docs/TRAFFIC_VEHICLES.md` and `docs/PHASE_7_STAGE_3_REPORT.md`.

## [0.7.2] — Phase 7 Stage 2: Road Network Foundation (2026-12-28)

### Status Honesty
- **Static Audit & Python Road Mirror Validator:** **PASS — EXECUTED (`0 errors`)** across `57 .gd`, `25 .tscn`, `4 .gdshader`, `13 data/*.json` (`111` total `.json`).
- **Godot CLI / Runtime:** **BLOCKED / NOT TESTED** (Godot 4.3-stable CLI unavailable here). **Stage 3 NOT started.**

### Added & Updated
- **Road Network Data (`data/locations/road_network.json`):** 26 directed multi-point lane segments strictly matching the 7 existing road-bearing chunks (zero invented roads), Indian left-hand traffic offsets (`eb: -Z`, `wb: +Z`, `sb: +X`, `nb: -X`), separate `surface_y` / `ground_collision_y`, 2 junctions (`junc_bazaar_central`, `junc_mohalla_cross`), 4 crossing metadata entries, 6 spawn ports, and 6 despawn ports. Narrow `5.0 m` lanes and the north `MarketLaneNS` connector arm are restricted to `motorcycle` only to avoid unsafe two-way car clearances or dead ends.
- **Pure Validator (`scripts/traffic/road_network.gd`):** Zero-autoload `RefCounted` parser, lane-offset math, route-chain validator, and strict schema/clearance/chunk/junction/self-loop checker.
- **Registry Integration (`scripts/managers/data_registry.gd`):** Loads and validates `road_network.json` after `world_chunks.json`; exposes `get_road_network()` with zero new autoloads.
- **Tests & Docs:** Added `tests/test_phase7_road_network.gd` (14 checks) and registered it in `tests/run_tests.gd` (**119 total checks**; all 105 prior checks untouched). Published `docs/ROAD_NETWORK.md` and `docs/PHASE_7_STAGE_2_REPORT.md`.

## [0.7.1] — Phase 6.5: Gameplay Verification & Stabilization (2026-12-28)

### Status Honesty
- **Static Audit:** **PASS — EXECUTED (`0 errors, 0 warnings`)** across `55 .gd`, `25 .tscn`, `4 .gdshader`, `12 data/*.json` (`110` total `.json`).
- **Godot CLI / Gameplay / Android Export:** **BLOCKED / NOT TESTED** (Godot 4.3-stable CLI and Android device/SDK are unavailable in this environment). No Phase 7 features were started.

### Fixed (Confirmed Defects Only)
- **Critical Parse Fix (`scripts/save/save_schema.gd`):** Removed duplicate local `var meta` declaration in `_migrate_v0_to_v1()` (line 226) that would have caused a GDScript 2.0 parse error in Godot 4.3-stable.
- **Interaction Prompt Recovery (`scripts/player/interaction_detector.gd`):** Cleared `_focused` and emitted `EventBus.interact_prompt_changed.emit(false, "")` when leaving `PLAYING`, ensuring `"RIDE"`/`"TALK"` prompts reliably re-appear after dismounting, dialogue, or shop close.
- **Clock Gating (`scripts/save/save_coordinator.gd`):** Synced `TimeOfDay.paused` via `EventBus.game_state_changed` (disconnected in `_exit_tree()`, synced in `_ready()`) so the town clock does not advance during `BOOT`, `MAIN_MENU`, or `LOADING` while keeping `TimeOfDay` free of autoload references.
- **Shop Close Guard (`scripts/ui/shop_ui.gd`):** Guarded `EventBus.shop_closed.emit(closed_id)` with `if not closed_id.is_empty():` in `_on_close_pressed()`.
- **High-Tier Radius Mapping (`scripts/world/world_manager.gd`):** Updated `get_active_radius()` so `TIER_HIGH` returns `medium_tier_radius` (both currently `1`).
- **Version Metadata Alignment (`scripts/managers/save_manager.gd`, `export_presets.cfg`):** Updated `SaveManager.build_metadata()` fallback from `"0.4.0"` to `"0.6.0"` and synced `export_presets.cfg` to `version/code=3` / `version/name="0.6.0-phase6"` (offline permissions and `arm64-v8a` unchanged).

### Added (Tests & Docs)
- Added `tests/test_phase6_5_regression.gd` (8 non-duplicate regression checks) and registered it in `tests/run_tests.gd` (**105 total checks**, preserving all 97 prior checks).
- Published `docs/PHASE_6_5_BASELINE.md`, `docs/PHASE_6_5_REPORT.md`, and `docs/PHASE_6_5_FINAL_AUDIT.md`. Corrected prior report discrepancies (`12 data/*.json` vs `110` total `.json`, and comment-stripped `SaveManager: [EventBus]` DAG).

## [0.7.0] — Phase 6: Vehicles & Transportation (2026-12-28)

### Status Honesty
- **Phases 1–6:** Implementation-complete, static-audited (**0 errors, 0 warnings**), **runtime-testing-pending** (Godot 4.3-stable CLI and Android hardware are unavailable in this environment).

### Added & Updated
- **First Drivable Motorcycle:** Unbranded low-poly Indian commuter motorcycle (`scenes/vehicles/motorcycle.tscn`) parked at `(-8, 0.2, 6)` matching `MotorcycleBazaarSpot` under persistent `MainWorld/Vehicles` (never inside `chunk_0_0.tscn`), driven by `CharacterBody3D` arcade controller (`MotorcycleController`), pure `VehicleMath`, `VehicleData`, `VehicleInteraction`, and `VehicleAudioController` on the shared `AudioManager` `SFX` bus.
- **Safety & Lifecycle:** `GameState.RIDING` with `_state_before_pause` and `resume_from_pause()` across all pause/resume paths (`toggle_pause`, `SaveMenuUI` Resume button, `ui_cancel`/Back); speed-gated + ground-ray + capsule-overlap dismount validation (`DismountLeft`/`Right`/`Rear`, toast `"Cannot dismount here."`); chunk residency tracking that never freezes/hides/unloads an occupied bike and avoids duplicates.
- **Controls, Camera & Audio:** Dedicated `scenes/ui/vehicle_hud.tscn` + `VehicleHUDUI` (steer left/right, gas, brake/reverse, exit, speedometer, dynamic `TouchCameraZone` exclusion registration); `HudController` keeps top bar/toast visible in `RIDING` while hiding foot controls and fixing `"Ride Motorcycle"` button text to `"RIDE"`; `ThirdPersonCamera` applies smooth reversible relative arm/height/FOV deltas and gentle follow-yaw while respecting all user `SettingsManager` preferences; `ProceduralSfx` adds `engine_idle` (`LOOP_FORWARD`), `vehicle_mount`, `vehicle_dismount`, and `vehicle_brake`.
- **Save Schema v2 & Migration:** Bumped `SaveSchema.SAVE_VERSION` to `2` with additive `vehicles` section separating `exists`, `available`, `owned`, `position`, `rotation_y`, and `chunk`. New games start with `motorcycle_01` (`exists=true, available=true, owned=true`); migrated v0/v1 saves receive (`exists=true, available=true, owned=false`) without inventing ownership or overwriting progress. `SaveCoordinator` supports saving/autosaving/lifecycle saving in `RIDING` and always restores the player on foot and the motorcycle safely parked.
- **Physics & Version:** Updated `scenes/player/player.tscn` `collision_mask` from `21` to `29` (adds layer `4` `vehicle = 8`); bumped `project.godot` `config/version` to `"0.6.0"`.
- **Tests & Docs:** Added `tests/test_phase6_vehicles.gd` (24 checks), aligned `test_phase4_save.gd` `_test_10` to `SaveSchema.SAVE_VERSION`, expanded `tests/run_tests.gd` to **97 total checks**, and published `docs/PHASE_6_REPORT.md` and `docs/PHASE_6_FINAL_AUDIT.md`.

## [0.6.0] — Phase 5: Complete Mobile Experience (2026-12-28)

### Status Honesty
- **Phases 1–5:** Implementation-complete, static-audited (**0 errors, 0 warnings**), **runtime-testing-pending** (not executed in Godot or on Android yet).

### Added & Improved
- **Mobile Controls:** Pure `MobileControlMath` (radial deadzone, smooth ramp, sensitivity, diagonal unit clamp, `±96 px` look-delta spike clamp, sprint math, safe dB conversion, 3-tier profiles); hardened `VirtualJoystick`, `TouchCameraZone`, `ThirdPersonCamera`, `InteractionDetector` (`PLAYING` gate + `0.25 s` debounce), and `InputManager` against pause/focus-out stuck touches.
- **Settings & Graphics:** Extended existing `SettingsManager` with `HIGH` tier, `target_fps` (`30`/`60`), `joystick_sensitivity`, `camera_max_pitch_deg`, `control_layout` (`standard`/`compact`), missing scale/opacity setters, `keep_screen_on`, audio bus volumes/mute, and `reset_to_defaults`.
- **Offline Audio Foundation:** Added pure 16-bit mono PCM `ProceduralSfx` bank (`< 150 KB` RAM, zero external assets) and pooled `AudioManager` autoload (`SFX`, `Ambient`, `UI` buses, Android suspend muting, `EventBus` & player footstep/jump/land hooks).
- **UI & Export Prep:** Extracted modular tabbed `SettingsPanelBuilder` (`Graphics`/`Controls`/`Audio`/`System`, `>= 48dp` targets), added 2-tap save delete confirmation in `SaveMenuUI`, idle `InteractButton` dimming & 3-tier cycle in `HudController`, bumped `project.godot` to `0.5.0` and `export_presets.cfg` to `version/code=2` / `0.5.0-phase5` (offline `arm64-v8a`).
- **Tests & Docs:** Added `tests/test_phase5_mobile.gd` (24 checks), expanded `tests/run_tests.gd` to **73 total checks**, published `docs/PHASE_5_REPORT.md` and `docs/PHASE_5_FINAL_AUDIT.md`.

## [0.5.0] — Phase 4: Save/Load System & Persistent World State (2026-12-28)

### Status Honesty
- **Phases 1–4:** Implementation-complete, static-audited (**0 errors, 0 warnings**), **runtime-testing-pending** (not executed in Godot or on Android yet).

### Added
- **Save Core (Pure Offline):** `SaveSchema` (v1 schema, JSON-safety, strict validation, v0→v1 migration, future-version protection, coordinate/building sanitizer), `SaveStorage` (3-slot `user://saves`, atomic-style `tmp → verify → bak → main → verify`, corrupt `.corrupt` quarantine, read-only summaries, refuses `res://`), `SaveAutosaveScheduler` (`3.0 s` debounce, `240.0 s` interval, overlap guards, dirty retention on failure).
- **Orchestration & Integration:** `SaveManager` (6th autoload), `SaveCoordinator` (chunk-gated player restore, world→clock→shop→NPC→player load ordering, lifecycle pause/close save attempts), `EventBus` save/pause signals, `GameManager` `MAIN_MENU` & `LOADING` states.
- **Persistent Hooks:** `WorldStateStore` `unlocked_locations`, `WorldManager` chunk-request/label helpers, `NpcController`/`NpcSpawner` pool-safe persistent flags keyed by stable `npc_id`, `PlayerController`/`ThirdPersonCamera` yaw & snap helpers, `SettingsManager`/`EnvironmentManager` live detail/AO setters (global `user://settings.cfg` remains isolated from gameplay saves).
- **UI:** Safe-area-aware, scrollable `save_menu.tscn` + `SaveMenuUI` (`PROCESS_MODE_ALWAYS`: Main Menu, Pause Menu, 3-slot Save/Load picker, Global Settings, Loading view); `PauseButton` and `StatusToast` wired into `game_hud.tscn` + `HudController`.
- **Tests & Docs:** `tests/test_phase4_save.gd` (32 checks using isolated `user://test_saves_phase4`), updated `tests/run_tests.gd` (**49 total checks**), `docs/PHASE_4_REPORT.md`, `docs/PHASE_4_FINAL_AUDIT.md`.

## [0.4.1] — Phase 3 Final Integration & Architecture Audit (2026-12-28)
- Completed 10-area review and published `docs/PHASE_3_FINAL_AUDIT.md`. Fixed 18 static/integration findings (pooled NPC state & collision reset, orphaned dialogue on chunk unload, saved graphics toggle preservation, deferred `TimeOfDay` initial broadcast, live NPC cap trim, `DialogueRunner`/`DialogueUI`/`ShopUI` guards & `ScrollContainer`, `InputManager` gating, `DataRegistry` safe casts, `ChunkLoader.cancel_except()`, dusk/dawn blend continuity, `VIEW_MATRIX` shader bumps, `EventBus` `_exit_tree()` disconnects). Expanded headless suite to 17 checks (5 Phase 2 + 12 Phase 3). **Phases 1–3 remain runtime-testing-pending.**

## [0.4.0] — Phase 3: Interaction, Offline NPCs, Working Shop & Visual Foundation (2026-12-28)

### Status Honesty
- **Phases 1–3:** Implementation-complete, static-audited, **runtime-testing-pending** (not executed in Godot or on Android yet).

### Added
- **Interaction & NPCs:** `Interactable`, `InteractionDetector` (10 Hz), `NpcSchedule` (normal & overnight wrap), `NpcController` (FSM, staggered `NavigationAgent3D`, limb swing, proximity reaction, static material tint cache), `NpcSpawner` (pooled, `12`/`24` caps, chunk load/unload hooks), `DialogueRunner`, `ShopService`.
- **Offline Data:** `data/items/items.json`, `data/locations/shops.json`, `data/npc_profiles/npcs.json` (7 NPCs across all 5 required archetypes: shopkeeper, student, teacher, pedestrian, resident), and 7 branching dialogue files under `data/dialogue/`.
- **Graphics Foundation (Mobile renderer):** 4 lightweight world-space shaders (`road_surface`, `brick_wall`, `weathered_plaster`, `shop_shutter`), cached `MaterialLibrary` (with PBR `FastNoiseLite` maps + ASTC/ETC2 override hook), `SurfaceMaterialApplier`, `EnvironmentManager` (synced strictly to `TimeOfDay`), `dust_motes.tscn` + `DustEffectController`.
- **UI & Demo Neighbourhood:** `dialogue_panel.tscn` + `DialogueUI`, `shop_panel.tscn` + `ShopUI`, `npc_base.tscn`, upgraded `chunk_0_0.tscn` demonstration neighbourhood, updated `player.tscn`, `hud_controller.gd`, and `main_world.tscn`.
- **Settings & Game State:** Added `DIALOGUE`/`SHOP` states to `GameManager`; extended `SettingsManager` with persistent `dust_particles`, `detail_maps`, and `ao_enabled` preset flags.
- **Tests & Docs:** `tests/test_phase3_systems.gd`, updated `tests/run_tests.gd` (12 checks total), `docs/GRAPHICS_AND_MATERIALS.md`, `docs/NPC_SYSTEM.md`, `docs/PHASE_3_REPORT.md`.

## [0.3.0] — Phase 2: Expandable Chunk World & Shuklaganj/Maswasi Blockout (2026-12-28)
- Implemented `JsonLoader`, `MathUtils`, `DataRegistry`, `WorldStateStore`, `TimeOfDay`, `ChunkData`, `ChunkLoader`, `WorldManager`, `LandmarkTrigger`, `sky_lighting.tscn`, `chunk_base.tscn`, 9 greybox chunks, `nav_seam_test.tscn`, headless tests, and `docs/PHASE_2_REPORT.md`. Fixed 6 pre-Phase 2 static audit findings.

## [0.2.0] — Phase 1: Core Foundation & Greybox Mobile Controls (2026-12-25)
- Created `project.godot` pinned to **Godot 4.3-stable**, `export_presets.cfg`, autoloads, player, camera, multi-touch HUD, greybox yard, and `docs/PHASE_1_REPORT.md`.

## [0.1.0] — Pre-Phase 1 Architecture Baseline (2026-12-25)
- Created `docs/ARCHITECTURE.md` and named project `Shuklaganj Streets`.

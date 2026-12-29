# Phase 3 Final Integration & Architecture Review — Shuklaganj Streets

- **Engine Target:** Godot **4.3-stable** (pinned, `config_version=5`, **Mobile** renderer)
- **Review Date:** 2026-12-28
- **Scope Constraint:** Integration hardening and bug fixes only. **No new gameplay features were added**, and **Phase 4 has NOT begun**.
- **Verification Honesty:** Static audit only. **No Godot runtime or Android device execution has been performed** in this environment.

---

## 1. Review Scope (10 Integration Areas + Cross-Cutting Checks)

| # | Area Reviewed | Result |
|---|---|---|
| 1 | NPC schedules, overnight transitions & `TimeOfDay` integration | Reviewed & hardened (`NpcSchedule` wrap validated; deferred initial `TimeOfDay` broadcast fixed late-listener drift) |
| 2 | NPC state persistence across chunk unload/reload | Partially complete by design (see §4 Remaining Issues — schedule hour & home spawn restore; mid-patrol position/index do not persist yet) |
| 3 | NPC pooling limits & duplicate spawning prevention | Reviewed & fixed (stale `TALK` state & active physics collision on pooled NPCs fixed; live cap trim on `MEDIUM → LOW` added) |
| 4 | `NavigationAgent3D` behaviour & `NavigationRegion3D` boundaries | Reviewed (flat fallback edge-matched navmesh + `edge_connection_margin = 0.5`; obstacle avoidance requires editor-baked navmeshes — see §4) |
| 5 | Dialogue branching & interaction state transitions | Reviewed & fixed (re-entrancy guard, safe JSON casts, `begin_talk` deferred until start succeeds, orphan dialogue closed on chunk unload) |
| 6 | `ShopService` transaction logic, prices, currency & inventory | Reviewed & hardened (item existence/non-negative price checks in `ShopUI`; negative money/inventory sanitization in `ShopService.from_dict()`) |
| 7 | Dialogue & shop UI behaviour with mobile touch input | Reviewed & fixed (`DialoguePanel` wrapped in `ScrollContainer` for short screens; modal backdrop blocks world touch; external state-change auto-close) |
| 8 | `EnvironmentManager` integration with graphics settings | Reviewed & fixed (preserved user-saved toggles on boot in `SettingsManager`; smoothed dusk/dawn transitions; single clock verified) |
| 9 | Shader compatibility with Godot 4.3 Mobile renderer | Reviewed & fixed (all 4 shaders Mobile-safe with zero screen/depth/SSS textures; bump offsets transformed via `VIEW_MATRIX`) |
| 10 | Chunk streaming integration with NPCs, interactions & effects | Reviewed & fixed (`ChunkLoader.cancel_except()`, `DustEffectController` leak fix, `WorldManager` `is_instance_valid` checks) |

**Cross-Cutting Checks:**
- **Circular dependencies:** Autoload DAG and `preload` graph checked — strictly acyclic.
- **Resource leaks / duplicate signal connections:** All `EventBus` and local signals connected at runtime now have matching `_exit_tree()` disconnections; `NpcSpawner._acquire_npc()` checks `is_connected` before connecting `talk_requested`.
- **Unreleased NPC instances:** Pooled NPCs remain parented under `NpcSpawner/ActivePool` and are reused without duplicate instantiation.
- **Invalid `NodePath`s:** Two-pass validator checked every `NodePath(...)` across all 22 `.tscn` scenes — 0 broken paths.
- **Process modes:** `GameManager` and `InputManager` run `PROCESS_MODE_ALWAYS`; pooled NPCs run `PROCESS_MODE_DISABLED` (and now disable collision layers/masks).
- **Scene transition safety:** Added `DialogueRunner._exit_tree()`, `DialogueUI`/`ShopUI` `game_state_changed` auto-close, and `is_instance_valid` guards across `NpcController`, `NpcSpawner`, `WorldManager`, and `ThirdPersonCamera`.

---

## 2. Issues Discovered

| ID | Severity | Location | Description |
|---|---|---|---|
| F-01 | **High** | `scripts/npcs/npc_controller.gd` | `deactivate_to_pool()` did not reset `current_state`, `_pause_timer`, `_walk_cycle`, `_patrol_index`, `_player_ref`, limb rotations, or `_nav_agent.target_position`. Recycling an NPC deactivated during `TALK` left it permanently stuck in `TALK` (`apply_schedule_for_hour()` returned early). |
| F-02 | **High** | `scripts/npcs/npc_controller.gd` | Pooled NPCs kept `collision_layer = 4`, `collision_mask = 1`, and `_interactable.monitorable = true` while hidden and disabled — allowing the player to bump into or scan invisible pooled NPCs. |
| F-03 | **High** | `scripts/npcs/npc_spawner.gd` | If an NPC's home chunk unloaded while the player was in dialogue with that NPC, the NPC was pooled without ending dialogue, leaving `DialoguePanel` and `GameState.DIALOGUE` orphaned. |
| F-04 | **High** | `scripts/managers/settings_manager.gd` | `_ready()` called `_sync_flags_from_tier()` immediately after `load_settings()`, silently overwriting any user-saved `dust_particles`, `detail_maps`, or `ao_enabled` overrides back to tier defaults on every launch. |
| F-05 | **Medium** | `scripts/world/time_of_day.gd` + `scenes/boot/main_world.tscn` | `TimeOfDay._ready()` emitted `world_time_changed` before `NpcSpawner` and `GameHUD` ran `_ready()`, so both missed the initial clock value if `start_minutes` differed from `480` (`08:00`). |
| F-06 | **Medium** | `scripts/npcs/npc_spawner.gd` | Downgrading `graphics_tier` from `MEDIUM` to `LOW` did not trim already-spawned active NPCs down to the `LOW` cap (`12`). |
| F-07 | **Medium** | `scripts/npcs/npc_controller.gd` | `_on_interacted()` locked the NPC into `TALK` before verifying `DialogueRunner.start_npc_dialogue()` succeeded; failed dialogue loads or blocked states left the NPC stuck in `TALK`. |
| F-08 | **Medium** | `scripts/npcs/npc_controller.gd`, `npc_spawner.gd`, `world_manager.gd`, `third_person_camera.gd` | Missing `is_instance_valid(...)` checks on cached node references (`_player_ref`, `_player`, `_target`, pooled NPCs, chunk nodes). |
| F-09 | **Medium** | `scripts/npcs/dialogue_runner.gd` + `scenes/boot/main_world.tscn` | Unused `@export var shop_service_path`, missing re-entrancy guard in `start_npc_dialogue()`, no `_exit_tree()` cleanup, and unguarded `as Dictionary` / `as Array` casts on dialogue JSON data. |
| F-10 | **Medium** | `scripts/managers/input_manager.gd` | `request_jump()` and `request_interact()` did not check `gameplay_input_enabled`, allowing direct calls during `PAUSED`/`DIALOGUE`/`SHOP` to buffer actions or emit `interact_requested`. |
| F-11 | **Medium** | `scripts/managers/data_registry.gd` | `_load_items()`, `_load_shops()`, and `_load_npcs()` performed unguarded `data.get(..., []) as Array` casts that could fail on malformed JSON. |
| F-12 | **Medium** | `scenes/ui/dialogue_panel.tscn` + `scripts/ui/dialogue_ui.gd` | Fixed-height `Card` (`246 px`) had no `ScrollContainer` around `BodyLabel` + `Choices`, risking overflow on shorter phones or longer multi-choice branches. `DialogueUI` also lacked `game_state_changed` auto-close and `choices[i] is Dictionary` guard. |
| F-13 | **Medium** | `scripts/ui/shop_ui.gd` + `scripts/economy/shop_service.gd` | `ShopUI` did not auto-close when `GameManager.current_state` left `SHOP` externally and did not skip unknown items or negative prices. `ShopService.from_dict()` did not clamp negative saved money or drop invalid inventory quantities. |
| F-14 | **Medium** | Multiple scripts (`npc_spawner.gd`, `environment_manager.gd`, `dust_effect_controller.gd`, `dialogue_ui.gd`, `shop_ui.gd`, `hud_controller.gd`, `virtual_joystick.gd`, `world_manager.gd`, `third_person_camera.gd`) | Signals connected to autoload `EventBus` (and viewport `size_changed` / `ShopService` / `ChunkLoader` / `WorldStateStore`) were never disconnected in `_exit_tree()`. Most critical for `DustEffectController`, which lives inside streamed chunks that load and unload repeatedly. |
| F-15 | **Medium** | `scripts/world/chunk_loader.gd` + `scripts/world/world_manager.gd` | Pending threaded chunk loads were not cancelled when the player moved away or reduced tier radius before loading finished. |
| F-16 | **Low** | `scripts/graphics/environment_manager.gd` | `compute_lighting_profile()` snapped abruptly at `m = 1170` (`evening → dusk`) and `m = 360` (`dusk → morning`). |
| F-17 | **Low** | `assets/shaders/{road_surface,brick_wall,shop_shutter}.gdshader` | Procedural bump vectors were added directly to view-space `NORMAL` without transforming from world space via `VIEW_MATRIX`. |
| F-18 | **Low** | `scripts/graphics/dust_effect_controller.gd` | Only listened for `&"graphics_tier"` and ignored `&"dust_particles"` if toggled individually later. |

---

## 3. Issues Fixed

- **F-01, F-02, F-07, F-08 (`scripts/npcs/npc_controller.gd`):** Fully reset FSM state, timers, patrol index, limb rotations, `_player_ref`, and nav target on `deactivate_to_pool()`; disable `collision_layer`/`collision_mask`/`monitorable` when pooled and restore on activation; added `is_instance_valid(_player_ref)` and `is_inside_tree()` guards; guarded JSON casts; deferred `begin_talk()` to `NpcSpawner` confirmation.
- **F-03, F-06, F-08, F-14 (`scripts/npcs/npc_spawner.gd`):** End active dialogue if its NPC's chunk unloads; trim excess active NPCs (farthest non-talking first) when switching to `LOW`; call `begin_talk()` only after `start_npc_dialogue()` returns `true`; added `is_instance_valid` checks, `is_connected` guard, and `_exit_tree()` disconnects.
- **F-04 (`scripts/managers/settings_manager.gd`):** Removed redundant `_sync_flags_from_tier()` in `_ready()` so persisted custom toggles survive restarts.
- **F-05 (`scripts/world/time_of_day.gd`):** Broadcast initial `world_time_changed` via `call_deferred("_emit_initial_time")` so every sibling receives the true start time regardless of tree order.
- **F-09 (`scripts/npcs/dialogue_runner.gd`, `scenes/boot/main_world.tscn`):** Removed unused `shop_service_path` export and scene wiring; added `get_active_npc_id()`, re-entrancy guard, `_exit_tree()` cleanup, and safe `is Dictionary` / `is Array` guards.
- **F-10 (`scripts/managers/input_manager.gd`):** Gated `request_jump()` and `request_interact()` on `gameplay_input_enabled`.
- **F-11 (`scripts/managers/data_registry.gd`):** Guarded JSON array casts in `_load_items()`, `_load_shops()`, and `_load_npcs()`.
- **F-12 (`scenes/ui/dialogue_panel.tscn`, `scripts/ui/dialogue_ui.gd`):** Wrapped `BodyLabel` and `Choices` inside `BodyScroll/ScrollContent` (`ScrollContainer`); added `game_state_changed` auto-close, `is Dictionary` guard, and `_exit_tree()` disconnects.
- **F-13 (`scripts/ui/shop_ui.gd`, `scripts/economy/shop_service.gd`):** Added `game_state_changed` auto-close, unknown-item and negative-price skipping, `_exit_tree()` disconnects, and non-negative/sanitized deserialization in `ShopService.from_dict()`.
- **F-14 (`world_manager.gd`, `environment_manager.gd`, `dust_effect_controller.gd`, `hud_controller.gd`, `virtual_joystick.gd`, `third_person_camera.gd`):** Added `_exit_tree()` signal disconnections across all remaining listeners.
- **F-15 (`scripts/world/chunk_loader.gd`, `scripts/world/world_manager.gd`):** Added `ChunkLoader.cancel_except(desired_keys)` and called it in `WorldManager._refresh_streaming_set()`; added `is_instance_valid` checks on `_player` and `chunk_node`.
- **F-16 (`scripts/graphics/environment_manager.gd`):** Added continuous blend ramps at `1170..1260` (evening → dusk) and `270..360` (pre-dawn → morning).
- **F-17 (`assets/shaders/{road_surface,brick_wall,shop_shutter}.gdshader`):** Transformed procedural bump offsets by `VIEW_MATRIX` before perturbing view-space `NORMAL`.
- **F-18 (`scripts/graphics/dust_effect_controller.gd`):** React to both `&"graphics_tier"` and `&"dust_particles"`.

**Automated Test Suite Expanded (`tests/test_phase3_systems.gd`):**
Added 5 headless, autoload-free unit tests (total now **17 checks**: 5 Phase 2 + 12 Phase 3):
1. `_test_environment_lighting_continuity` (dawn/dusk continuity & wrap `< 0` / `>= 1440`)
2. `_test_dialogue_shop_actions_valid` (every `open_shop` action targets a real shop)
3. `_test_npc_schedule_boundaries` (inclusive bounds, midnight, `24`/`-1` wrap, malformed entries)
4. `_test_npc_pool_state_reset` (`TALK` → pool → reactivate state & collision layer/mask reset)
5. `_test_shop_service_edge_cases_and_serialization` (empty ID, negative/zero price, round-trip, negative/malformed save sanitization)

---

## 4. Remaining Issues & Known Limitations

1. **NPC Mid-Session State Not Persisted Across Unload (Architectural, Deferred):** When a chunk unloads and reloads, an NPC respawns at its home marker and re-evaluates its current `TimeOfDay` schedule block. Its last mid-patrol position and `_patrol_index` are **not** stored in `WorldStateStore` yet. Acceptable for the Phase 3 prototype; add per-NPC state snapshots in Phase 4+ only if quests require it.
2. **Flat Fallback NavigationMesh Ignores Building Footprints:** `ChunkData` generates a flat edge-matched quad when `navigation_mesh == null`. Real obstacle avoidance around shops/walls requires baking `NavigationMesh` geometry inside Godot 4.3 Editor once Blender/greybox geometry is finalized.
3. **Phase 3 Visuals & NPCs Only Populated in `chunk_0_0`:** The remaining 8 starter chunks (`chunk_-1_-1` … `chunk_1_1`) remain Phase 2 greybox blocks pending future art/content passes.
4. **Dust Motes Material Is Opaque:** `scenes/effects/dust_motes.tscn` defines `albedo_color` alpha `0.65` without `transparency = 1` (`ALPHA`). Intentionally left opaque to avoid transparent overdraw on low-end mobile GPUs; tune visually once tested on-device.
5. **`InteractionDetector` Does Not Weight Facing Direction:** Target selection scores strictly by `priority * 4.0 - distance` (adequate for current sparse interactions; refine if dense prop clusters appear).
6. **`HudController` Counters Are Delta-Based:** `_loaded_chunks_count` and `_active_npc_count` increment/decrement on `EventBus` signals rather than querying managers directly. Works cleanly because `GameHUD` initializes in `main_world.tscn` before `WorldManager` threaded loads finish, but any future mid-session HUD respawn would need a snapshot query.
7. **Shop Purchase Double-Tap Feedback:** `ShopUI` rebuilds stock rows via `queue_free()` on every purchase. Safe against invalid overspending (`ShopService.buy_item` checks funds), but visual polish/debouncing should be verified on a touch screen.
8. **Zero Runtime Verification Completed:** See §6 below.

---

## 5. Static Verification Results

Executed via custom Python static validator against the full workspace on 2026-12-28:

| Check | Scope | Result |
|---|---|---|
| GDScript files scanned | `35 .gd` (`scripts/` + `tests/`) | **0 errors, 0 warnings** |
| Shaders scanned | `4 .gdshader` (`assets/shaders/`) | **0 errors, 0 warnings** (Mobile-safe, balanced, `VIEW_MATRIX` bumps) |
| Scenes scanned (2-pass) | `22 .tscn` (`scenes/`) | **0 errors, 0 warnings** (`load_steps`, `ExtResource`, `SubResource`, `NodePath`) |
| JSON files & cross-refs | `12 .json` (`data/`) | **0 errors, 0 warnings** (items, shops, prices, NPCs, dialogues, `open_shop`, `chunk_0_0` markers) |
| Autoload DAG & `preload` graph | `5` autoloads + all scripts | **Acyclic** (`EventBus:[]`, `DataRegistry:[]`, `SettingsManager:['EventBus']`, `InputManager:['EventBus','SettingsManager']`, `GameManager:['EventBus','InputManager','SettingsManager']`) |
| `EventBus` connect/disconnect pairing | All `scripts/**/*.gd` | **0 unpaired connections** |
| Network / Cloud / AI API scan | All `.gd` scripts | **0 matches** (100% offline) |
| Engine pin & export filter | `project.godot`, `export_presets.cfg` | **`4.3` + `Mobile`**, `sensor_landscape`, `tests/*` excluded |

---

## 6. Runtime Verification Status

**Status: NOT EXECUTED (Runtime-Testing-Pending).**

Godot 4.3-stable, Android export templates, an emulator, and a physical Android device are **not available** in this cloud workspace. Do **not** assume Phases 1–3 are runtime-clean until you execute these checks locally in **Godot 4.3-stable**:

1. **Headless logic suite:**
   ```bash
   godot --headless -s res://tests/run_tests.gd
   ```
   Confirm `17 passed, 0 failed` and zero engine errors/warnings (note: also watch for any `ObjectDB instances leaked` lines on exit).
2. **Navigation seam scene:** Open `res://scenes/tests/nav_seam_test.tscn` and verify continuous cross-chunk pathfinding.
3. **Playable desktop smoke test (`main_world.tscn`):**
   - Confirm `TimeOfDay` broadcasts start time to HUD and `NpcSpawner`.
   - Talk to all 7 NPCs (verify `DialoguePanel` scrolling, branching, `open_shop` transition, and clean return to `PLAYING`).
   - Test `Kirana Store`, `Ganga Raam Dhaba`, and `Bholenath Sweets` purchases, insufficient-funds message, and wallet updates.
   - Toggle `GFX: LOW` ↔ `MEDIUM` and verify `EnvironmentManager`, shaders, `DustMotes`, and shadows update without shader compile errors.
   - Walk to distant chunks and back to confirm NPC pooling, zero invisible collisions, and no leaked nodes.
4. **Physical mid-range Android test (Mobile renderer):**
   - Export APK (`export_presets.cfg`, ARM64-v8a) and verify Vulkan shader compilation, simultaneous joystick + camera drag + button multi-touch, safe-area insets, thermal behavior, and actual FPS/draw calls.

---

## 7. Phase 4 Readiness Assessment

- **Architecture & Code Quality:** **READY** (pending user authorization). Dependencies remain strictly acyclic, signal cleanup is complete across all listeners, `ShopService` and `WorldStateStore` already expose `to_dict()`/`from_dict()` snapshots designed for Phase 4's `SaveManager` and `ProgressionManager`, and static verification reports **0 errors / 0 warnings**.
- **Runtime Confidence:** **PENDING.** Because no Godot 4.3 or Android runtime test has been executed yet, it is strongly recommended to run the §6 headless test + desktop smoke test in Godot 4.3-stable before Phase 4 expands save/progression complexity.
- **Next Gate:** **Awaiting explicit user authorization** to begin Phase 4. No Phase 4 files have been created.

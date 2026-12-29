# Phase 4 Implementation Report — Save/Load System & Persistent World State

- **Project:** Shuklaganj Streets (Godot 4.3-stable, Mobile renderer, strictly typed GDScript 2.0)
- **Phase Status:** **Implementation complete — static audit passed, runtime testing pending.**
- **Date:** 2026-12-28
- **Environment Limitation:** Godot 4.3-stable and Android devices/emulators are not installed in this workspace container. No Godot runtime execution or headless CLI run has been executed here.

---

## 1. Existing Systems Reused (No Duplicates Introduced)
| System | Reused Role in Phase 4 |
|---|---|
| `SettingsManager` (`user://settings.cfg`) | Kept as the single global settings store (`ConfigFile`). Gameplay save slots never duplicate or overwrite device settings. |
| `WorldStateStore` | Extended with `_unlocked_locations`, `unlock_location()`, `is_location_unlocked()`, and `get_unlocked_locations()` inside existing `to_dict()` / `from_dict()` / `clear_all()`. |
| `TimeOfDay` | Persisted existing `total_minutes` and `day_count`; restored via `set_time()`, driving `EnvironmentManager` and `NpcSpawner` schedules automatically. |
| `ShopService` | Persisted authoritative `money` and `inventory` via existing `to_dict()` / `from_dict()` (no invented player health/XP systems). |
| `NpcController` & `NpcSpawner` | Added persistent per-`npc_id` interaction flags (`has_talked`, `interaction_count`, `_persistent_flags`), reset cleanly inside `deactivate_to_pool()` before pool reuse. |
| `WorldManager` | Added `ensure_chunk_requested()`, `has_chunk_failed()`, `reapply_all_loaded_chunk_states()`, and `get_chunk_label()` for chunk-gated restoration. |
| `PlayerController` & `ThirdPersonCamera` | Added `get_facing_yaw()`, `set_facing_yaw()`, `reset_transient_state()`, and `snap_to_target(yaw_rad)`. |
| `EnvironmentManager` | Connected `&"detail_maps"` and `&"ao_enabled"` settings changes to live material quality updates. |

---

## 2. New Files Created
- `scripts/save/save_schema.gd` (`SaveSchema`, pure `RefCounted`) — `SAVE_VERSION = 1`, `MIN_SUPPORTED_VERSION = 0`, `build_default_save()`, `is_json_safe()`, `read_version()`, `migrate()` (v0→v1 legacy migration + future-version protection), `validate()`, `sanitize_player_position()` (NaN/Inf, Y-bounds, valid chunk bounds, `CHUNK_0_0_BLOCKERS` solid building avoidance → fallback `Vector3(0.0, 0.2, 6.0)`).
- `scripts/save/save_storage.gd` (`SaveStorage`, pure `RefCounted`) — offline `user://saves` 3-slot storage (`slot_N.{json,tmp,bak,corrupt}`), refuses `res://`, safe `tmp → flush → verify → bak → bak verify → main → verify → cleanup tmp`, restores `.bak` on write failure, refuses overwriting future save versions, preserves corrupt main saves as `.corrupt`, read-only `get_slot_summary()` (`preserve_corrupt = false`).
- `scripts/save/save_autosave_scheduler.gd` (`SaveAutosaveScheduler`, pure `RefCounted`) — dirty-state tracking, `3.0 s` debounce, `240.0 s` (4 min) interval, `is_saving`/`is_loading` overlap guards, clears dirty on success, retains dirty on failure.
- `scripts/managers/save_manager.gd` (`SaveManager`, 6th Autoload) — orchestrates 3 slots, metadata, `SaveStorage`, `SaveAutosaveScheduler`, and `EventBus` save signals with zero scene `NodePath` dependencies.
- `scripts/save/save_coordinator.gd` (`SaveCoordinator`) — scene-level bridge collecting/restoring snapshots in strict order (`WorldStateStore` → `TimeOfDay` → `ShopService` → `NpcSpawner` → chunk-gated `Player`/`CameraRig`), lifecycle save attempts on `NOTIFICATION_APPLICATION_PAUSED` and `NOTIFICATION_WM_CLOSE_REQUEST`, and ignores transient signals during `LOADING` / `MAIN_MENU`.
- `scripts/ui/save_menu_ui.gd` & `scenes/ui/save_menu.tscn` — safe-area-aware, scrollable (`ScrollContainer`), `PROCESS_MODE_ALWAYS` Main Menu, Pause Menu, 3-slot Save/Load picker, Global Settings panel, and Loading view.
- `tests/test_phase4_save.gd` — 32 pure headless test cases using isolated `user://test_saves_phase4` storage cleaned before/after each case.
- `docs/PHASE_4_REPORT.md` & `docs/PHASE_4_FINAL_AUDIT.md`.

---

## 3. Existing Files Updated
- `project.godot` (`config/version="0.4.0"`, added `SaveManager` autoload; **Godot 4.3** + **Mobile** unchanged).
- `export_presets.cfg` (`version/name="0.4.0-phase4"`; offline permissions preserved: `internet=false`, `access_network_state=false`, `arm64-v8a=true`).
- `scripts/managers/event_bus.gd` (added `save_completed`, `save_failed`, `save_recovered`, `save_loaded`, `pause_menu_requested`).
- `scripts/managers/game_manager.gd` (added `MAIN_MENU` and `LOADING` states; boots into `MAIN_MENU`).
- `scripts/managers/input_manager.gd` (emits `pause_menu_requested` on `ui_cancel`).
- `scripts/managers/settings_manager.gd` (added setters for `invert_y`, `sprint_toggle_mode`, `dust_particles_enabled`, `detail_maps_enabled`, `ao_enabled`).
- `scripts/player/player_controller.gd`, `scripts/camera/third_person_camera.gd`, `scripts/world/world_state_store.gd`, `scripts/world/world_manager.gd`, `scripts/npcs/npc_controller.gd`, `scripts/npcs/npc_spawner.gd`, `scripts/graphics/environment_manager.gd`.
- `scripts/ui/hud_controller.gd` & `scenes/ui/game_hud.tscn` (added `PauseButton`, excluded from `TouchCameraZone`, added `StatusToast`, synced initial HUD visibility to `PLAYING`).
- `scenes/boot/main_world.tscn` (bumped `load_steps=18`, wired `SaveCoordinator` and `SaveMenu`).
- `tests/run_tests.gd` (now runs 49 total checks: 5 Phase 2 + 12 Phase 3 + 32 Phase 4).
- `docs/ARCHITECTURE.md` & `docs/CHANGELOG.md`.

---

## 4. Save Safety, Recovery & Migration Flow
1. **Atomic-style write:** Payload validated for JSON-safety (`is_json_safe`) and schema (`validate`) → write `.tmp` → flush & re-read verify → copy valid main save to `.bak` & verify (aborting if main is a newer unsupported future version) → write main → verify main (restore `.bak` on failure) → delete `.tmp`.
2. **Corrupt save recovery:** On load, empty/invalid JSON/schema-invalid main save is copied to `.corrupt` (skipped during read-only slot summaries), then `.bak` is validated and loaded if valid. If both are corrupt, returns `all_copies_corrupt` cleanly.
3. **Future-version protection:** Saves with `save_version > SAVE_VERSION` return `unsupported_future_version` on both load and write so older builds never downgrade or overwrite newer saves.
4. **Legacy migration:** Includes pure v0→v1 migration in `SaveSchema.migrate()`.
5. **Restore ordering:** World state deltas & `unlocked_locations` → `TimeOfDay` → `ShopService` wallet/inventory → `NpcSpawner` persistent flags & schedule recalculation → chunk-gated `Player` & `CameraRig` placement (with safe Bazaar fallback and toast notice if coordinates are invalid/out-of-world/inside building or chunk fails/times out).

---

## 5. Verification Status
| Category | Status |
|---|---|
| **Static Verification** | **Passed — 0 errors, 0 warnings** (`42 .gd`, `23 .tscn`, `4 .gdshader`, `13 .json`; details in `PHASE_4_FINAL_AUDIT.md`) |
| **Headless Logic Tests Written** | **49 checks ready** (5 Phase 2 + 12 Phase 3 + 32 Phase 4 in `tests/run_tests.gd`) |
| **Headless CLI Execution** | **Not executed** (Godot 4.3-stable binary unavailable in container) |
| **Runtime / Android Verification** | **Pending** (requires Godot 4.3-stable editor + physical Android device) |

### Known Issues & Deferred Scope
- No health, stamina, XP, mission, or vehicle persistence exists yet because those gameplay systems are out of scope for Phase 4 (deferred to later phases).
- `SaveCoordinator` lifecycle save on `NOTIFICATION_APPLICATION_PAUSED` uses synchronous JSON writes of small (<10 KB) snapshots; real Android flash latency must be verified on device.
- Save deletion currently executes directly from the slot card button without a second confirmation modal — verify UX comfort during Android QA.

### Physical Android QA Checklist (Required Before Phase 5)
1. Run `godot --headless -s res://tests/run_tests.gd` locally and confirm `49 passed, 0 failed`.
2. Launch on Android: confirm `MainMenu` appears (`Continue` disabled with no save; `GameHUD` hidden).
3. Start New Game, buy items at shop, talk to NPCs, enter a landmark, save to Slot 1/2/3, force-close and relaunch, test `Continue` and `Load Game`.
4. Confirm saved position, yaw, clock/lighting, NPC schedule, money, inventory, and `unlocked_locations` match pre-close state.
5. Corrupt `slot_1.json` manually in app storage and confirm automatic `.bak` recovery toast + `.corrupt` preservation.
6. Confirm changing global Settings (`GFX`, sensitivity, invert Y) persists across `New Game` and loading older saves.
7. Background the app via Home button while dirty and confirm lifecycle autosave completes cleanly.

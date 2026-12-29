# Phase 6.5 — Gameplay Verification & Stabilization Report
**Project:** Shuklaganj Streets (`Godot 4.3-stable`, Mobile renderer, landscape Android, 100% offline)  
**Phase:** 6.5 — Gameplay Verification & Stabilization (NO new features added)  
**Date:** 2026-12-28

---

## 1. Objective & Scope
Verify and stabilize Phases 1–6 prior to considering Phase 7, fixing only confirmed real defects with minimal safe edits and adding focused, non-duplicate regression tests. **No Phase 7 features** (traffic, AI vehicles, new motorcycles, police, missions, locations, multiplayer, or online services) were introduced.

---

## 2. Verification Labels Used
- `PASS — EXECUTED`: Tool/script actually ran and passed in this environment.
- `FAIL — EXECUTED`: Tool/script actually ran and failed.
- `BLOCKED`: Cannot execute because required tooling (Godot 4.3-stable CLI / Android SDK / device) is absent.
- `STATICALLY VERIFIED`: Verified by reading source code and/or automated static inspection only.
- `NOT TESTED`: Requires interactive playtesting or target hardware measurement.

---

## 3. Confirmed Defects Fixed (7 Minimal Fixes)
| # | Severity | File | Defect | Minimal Fix Applied |
|---|---|---|---|---|
| 1 | **CRITICAL** | `scripts/save/save_schema.gd` (`_migrate_v0_to_v1`, line 226) | Duplicate local `var meta: Dictionary` declared twice in same function scope (lines 198 & 226) — guaranteed **GDScript 2.0 parse error** in Godot 4.3-stable | Removed redundant `var meta` declaration on line 226; reuses existing `meta` Dictionary reference |
| 2 | **HIGH** | `scripts/player/interaction_detector.gd` (lines 32–36) | Returning early outside `PLAYING` left `_focused` set; after dismounting motorcycle or closing dialogue/shop inside range, `interact_prompt_changed(true, ...)` would never re-emit until walking out and back in | Clear `_focused = null` and emit `EventBus.interact_prompt_changed.emit(false, "")` when leaving `PLAYING` |
| 3 | **MEDIUM** | `scripts/save/save_coordinator.gd` | `TimeOfDay` checked only local `paused` flag, so the town clock advanced during `BOOT`, `MAIN_MENU`, and `LOADING` | Connected `EventBus.game_state_changed` (disconnected in `_exit_tree()`, synced in `_ready()`) to set `_time_of_day.paused` during `BOOT`/`MAIN_MENU`/`LOADING` without adding autoload coupling to `TimeOfDay` |
| 4 | **LOW** | `scripts/ui/shop_ui.gd` (line 82) | `_on_close_pressed()` emitted `EventBus.shop_closed.emit("")` when `_active_shop_id` was empty | Guarded with `if not closed_id.is_empty():` (matching `_on_game_state_changed()`) |
| 5 | **LOW** | `scripts/world/world_manager.gd` (lines 76–79) | `get_active_radius()` mapped `TIER_HIGH` to `low_tier_radius` instead of `medium_tier_radius` | Updated check to include `TIER_HIGH` (both currently default to `1`; streaming radius unchanged) |
| 6 | **LOW** | `scripts/managers/save_manager.gd` (line 91) | Fallback `game_version` string was stale `"0.4.0"` | Updated fallback to `"0.6.0"` |
| 7 | **LOW** | `export_presets.cfg` (lines 25–26) | Android export version stayed at `version/code=2` / `0.5.0-phase5` while `project.godot` was `0.6.0` | Updated to `version/code=3` / `version/name="0.6.0-phase6"` (offline permissions and `arm64-v8a` unchanged) |

---

## 4. Regression Tests Added (Preserving All 97 Prior Checks)
Added zero-autoload `tests/test_phase6_5_regression.gd` (**8 non-duplicate checks**) and registered it in `tests/run_tests.gd`:
1. `_test_01_v0_migration_produces_valid_v2_and_preserves_flags` (covers `_migrate_v0_to_v1` duplicate-`var` fix, flags/pickups preservation, and `owned=false`)
2. `_test_02_vehicle_pos_sanitizer_rejects_nan_inf_and_height_bounds` (`NAN`, `INF`, low/high `Y`, valid chunk `(1, 0)`)
3. `_test_03_vehicle_validation_rejects_bad_chunk_and_rotation` (1-element chunk, float chunk, `NAN` `rotation_y`)
4. `_test_04_v2_explicit_owned_false_round_trip` (atomic write/load keeps `owned=false` separate from `exists`/`available`)
5. `_test_05_vehicle_math_reverse_to_forward_and_stopped_lean` (reverse→forward braking transition and zero lean when stopped)
6. `_test_06_world_state_clear_all_resets_everything` (`flags`, `collected_world_pickups`, `chunk_deltas`, `unlocked_locations`)
7. `_test_07_autosave_scheduler_end_session_and_loading_gate` (`end_session()` reset and `is_loading` guard)
8. `_test_08_export_and_project_version_sync` (`project.godot` version prefix matches `export_presets.cfg`, offline/`arm64-v8a` preserved)

**Total automated checks in `tests/run_tests.gd`:** **105** (`5 + 12 + 32 + 24 + 24 + 8`).  
**Godot CLI execution status:** **BLOCKED** (Godot 4.3-stable is not installed in this environment).

---

## 5. Subsystems Verified Healthy (Unchanged)
- `GameManager` state machine (`BOOT`, `MAIN_MENU`, `LOADING`, `PLAYING`, `PAUSED`, `DIALOGUE`, `SHOP`, `RIDING`), `_state_before_pause`, `resume_from_pause()`, `toggle_pause()` — **STATICALLY VERIFIED**
- `DialogueRunner` & `ShopUI` state-change auto-close — **STATICALLY VERIFIED**
- `SaveStorage` atomic write, `.bak` backup retention, `.corrupt` quarantine, future-version protection, read-only slot summary, `res://` rejection — **STATICALLY VERIFIED**
- `MotorcycleController` persistent placement under `MainWorld/Vehicles/Motorcycle` (outside `chunk_0_0.tscn`), `Player` `collision_mask = 29`, dismount ground-ray + capsule overlap check — **STATICALLY VERIFIED**
- `ThirdPersonCamera` base distance/FOV/sensitivity/pitch preservation and single Y-invert handling — **STATICALLY VERIFIED**
- `VehicleAudioController` on `AudioManager.BUS_SFX` with pause/menu/loading suspension — **STATICALLY VERIFIED**
- Strict offline policy (`permissions/internet=false`, `permissions/access_network_state=false`, zero network/AI/cloud APIs) — **PASS — EXECUTED** (static scan)

---

## 6. Pending Verification Requiring External Godot 4.3-stable & Android Hardware
- Headless execution of `godot --headless -s res://tests/run_tests.gd` (`105 passed, 0 failed` target) — **BLOCKED**
- Live gameplay verification (foot controls, NPC dialogues/schedules, shop purchases, chunk streaming seams, day/night transitions, motorcycle mount/dismount/riding/collision, prompt re-appearance after dismount/dialogue/shop, save/load/v1 migration/slot switch, Pause/Resume/Back/backgrounding) — **NOT TESTED**
- Android APK export & profiling on a ~4 GB RAM device (frame pacing, multi-touch exclusions, audio focus/suspension, thermal/memory footprint) — **BLOCKED / NOT TESTED**

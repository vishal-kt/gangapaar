# Phase 6.5 — Stage 1 Baseline Assessment
**Project:** Shuklaganj Streets (`Godot 4.3-stable`, Mobile renderer, landscape Android, 100% offline)  
**Phase:** 6.5 — Gameplay Verification & Stabilization (NO new gameplay features)  
**Assessment Date:** 2026-12-28

---

## 1. Environment & Tooling Status
| Capability | Status | Notes |
|---|---|---|
| Godot 4.3-stable CLI (`godot --headless`) | **BLOCKED** | Not installed in this container |
| Android SDK / Godot Export / APK Build | **BLOCKED** | Cannot export or sign Godot APK here |
| Physical Android Device (~4 GB RAM) / Emulator | **BLOCKED** | No runtime frame-time, touch, or audio profiling |
| Python Static & Structural Audit | **PASS — EXECUTED** | Runs directly against workspace files |

No unexecuted Godot test, runtime flow, or APK export is reported as passed.

---

## 2. Verified Baseline Inventory
- **`.gd` scripts:** `54`
- **`.tscn` scenes:** `25`
- **`.gdshader` shaders:** `4`
- **`.json` files:** `12` under `res://data/`, `110` total across repository (including platform/template JSON files)
- **Autoloads (7, comment-stripped DAG verified acyclic):**
  - `EventBus: []`
  - `DataRegistry: []`
  - `SettingsManager: ['EventBus']`
  - `InputManager: ['EventBus', 'SettingsManager']`
  - `GameManager: ['EventBus', 'SettingsManager', 'InputManager']`
  - `SaveManager: ['EventBus']`
  - `AudioManager: ['EventBus', 'SettingsManager']`

### Automated Test Suite Baseline (`tests/run_tests.gd` — 97 checks)
| Suite | File | Checks | Execution Status |
|---|---|---:|---|
| Phase 2 | `tests/test_chunk_math.gd` | 5 | **BLOCKED** (Godot CLI unavailable) |
| Phase 3 | `tests/test_phase3_systems.gd` | 12 | **BLOCKED** (Godot CLI unavailable) |
| Phase 4 | `tests/test_phase4_save.gd` | 32 | **BLOCKED** (Godot CLI unavailable) |
| Phase 5 | `tests/test_phase5_mobile.gd` | 24 | **BLOCKED** (Godot CLI unavailable) |
| Phase 6 | `tests/test_phase6_vehicles.gd` | 24 | **BLOCKED** (Godot CLI unavailable) |
| **Total** | | **97** | **BLOCKED** (awaiting Godot 4.3-stable CLI) |

---

## 3. Report-vs-Repository Discrepancies Found
1. **JSON file count mismatch:** Prior docs referenced `13 .json` (Phase 5) vs `110 .json` (Phase 6). Actual repository contains `12` JSON files under `res://data/` plus root/template JSON files totaling `110` (all valid JSON).
2. **`SaveManager` autoload DAG over-reporting:** `docs/PHASE_6_FINAL_AUDIT.md` listed `SaveManager: [EventBus, GameManager, SettingsManager]`, whereas stripping `#` comments shows `save_manager.gd` only calls `EventBus` (the other two names appeared only in line 2 header comment stating they are NOT referenced).
3. **`export_presets.cfg` version drift:** `project.godot` is `config/version="0.6.0"`, while `export_presets.cfg` remained at `version/code=2` and `version/name="0.5.0-phase5"`.
4. **Unread historical reports:** Detailed line-by-line review focused on active source files, `tests/`, `project.godot`, `export_presets.cfg`, `docs/PHASE_6_FINAL_AUDIT.md`, `docs/ARCHITECTURE.md` (header/overview), and `docs/CHANGELOG.md`.

---

## 4. Confirmed Real Defects Queued for Minimal Fix
1. **CRITICAL — GDScript 2.0 parse error in `scripts/save/save_schema.gd` (`_migrate_v0_to_v1`, line 226):**
   - `var meta: Dictionary = out["metadata"] as Dictionary` is declared twice in the same function scope (lines 198 and 226). Godot 4.3-stable rejects duplicate local `var` declarations at parse time, which would break both gameplay loading and headless test execution.
   - **Minimal fix:** Remove the redundant `var meta` declaration on line 226 and mutate the existing `meta` reference.
2. **HIGH — Stale `InteractionDetector._focused` prompt (`scripts/player/interaction_detector.gd`, line 32–33):**
   - Early return when `GameManager.current_state != PLAYING` does not clear `_focused`. After dismounting the motorcycle or closing dialogue/shop while still inside the interaction sphere, `best != _focused` evaluates `false` and the `"RIDE"`/`"TALK"` prompt never re-emits until exiting and re-entering the area.
   - **Minimal fix:** Clear `_focused = null` and emit `EventBus.interact_prompt_changed.emit(false, "")` when leaving `PLAYING`.
3. **MEDIUM — `TimeOfDay` advances during `BOOT`, `MAIN_MENU`, and `LOADING` (`scripts/save/save_coordinator.gd`):**
   - `TimeOfDay._process()` checks only its local `paused` flag, so the clock advances on Main Menu and during loading.
   - **Minimal fix:** Sync `_time_of_day.paused` from `EventBus.game_state_changed` (and in `_ready()`, disconnecting cleanly in `_exit_tree()`) without coupling `TimeOfDay` to autoloads.
4. **LOW — Unconditional empty `shop_closed("")` emit (`scripts/ui/shop_ui.gd`, line 82):**
   - `_on_close_pressed()` emits `shop_closed` even when `_active_shop_id` is empty, unlike `_on_game_state_changed()`.
   - **Minimal fix:** Guard with `if not closed_id.is_empty():`.
5. **LOW — `WorldManager.get_active_radius()` maps `TIER_HIGH` to `low_tier_radius` (`scripts/world/world_manager.gd`, lines 76–79):**
   - **Minimal fix:** Return `medium_tier_radius` for both `TIER_MEDIUM` and `TIER_HIGH` (both currently default to `1`; streaming radius is unchanged).
6. **LOW — Stale fallback game version `"0.4.0"` (`scripts/managers/save_manager.gd`, line 91):**
   - **Minimal fix:** Align fallback string to `"0.6.0"`.
7. **LOW — Stale Android export version (`export_presets.cfg`, lines 25–26):**
   - **Minimal fix:** Update to `version/code=3` and `version/name="0.6.0-phase6"` while leaving offline permissions and `arm64-v8a` untouched.

---

## 5. Stabilization Scope & Non-Goals
- Fix only the 7 confirmed defects above.
- Preserve all Phases 1–6 working systems (`GameManager`, `DialogueRunner`, `SaveStorage`, `MotorcycleController`, `ThirdPersonCamera`, `VehicleAudioController`, `chunk_0_0.tscn`, `main_world.tscn`).
- Preserve all 97 existing tests and add a small, non-duplicate `tests/test_phase6_5_regression.gd` suite targeting real untested edge cases.
- **Do NOT start Phase 7** (no traffic, AI vehicles, new vehicles, police, missions, locations, multiplayer, or online services).

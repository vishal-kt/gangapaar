# Phase 6.5 Final Static Audit
**Project:** Shuklaganj Streets (`Godot 4.3-stable`, Mobile renderer, 100% offline)  
**Audit Date:** 2026-12-28  
**Static Audit Result:** **PASS — EXECUTED (`0 ERRORS, 0 WARNINGS`)**  
**Runtime / Android Result:** **BLOCKED / NOT TESTED** (Godot 4.3-stable CLI and Android device/SDK unavailable in this environment)

---

## 1. Verified Repository Inventory
- `.gd` scripts: **55** (+1 `tests/test_phase6_5_regression.gd`)
- `.tscn` scenes: **25**
- `.gdshader` shaders: **4**
- `.json` files: **12** under `res://data/`, **110** total across repository (all valid JSON)

---

## 2. Static Checks Matrix
| Check | Label | Result |
|---|---|---|
| JSON syntax validation (110 total, 12 in `res://data/`) | **PASS — EXECUTED** | 0 invalid files |
| `class_name` uniqueness across 55 `.gd` files | **PASS — EXECUTED** | 0 duplicates |
| Duplicate top-level `func`/`var`/`const`/`signal`/`enum` | **PASS — EXECUTED** | 0 duplicates |
| Duplicate local `var` declarations in same function scope | **PASS — EXECUTED** | 0 duplicates (caught & fixed `save_schema.gd:226` `var meta`) |
| Local `var` shadowing function parameters | **PASS — EXECUTED** | 0 occurrences |
| All `"res://..."` paths exist on disk | **PASS — EXECUTED** | 0 missing paths |
| String/comment-aware bracket balance `() [] {}` | **PASS — EXECUTED** | 0 mismatches |
| `EventBus` connect/disconnect pairing | **PASS — EXECUTED** | 0 unpaired signals |
| Comment-stripped Autoload DAG acyclic check | **PASS — EXECUTED** | 7 autoloads, 0 cycles |
| `.tscn` `load_steps` exact count (25 scenes) | **PASS — EXECUTED** | 0 mismatches |
| `ExtResource` & `SubResource` IDs defined | **PASS — EXECUTED** | 0 undefined IDs |
| 2-pass `NodePath` resolution (expanded sub-scenes) | **PASS — EXECUTED** | 0 unresolved paths |
| `motorcycle.tscn` NOT inside `chunk_0_0.tscn` | **PASS — EXECUTED** | Verified |
| `player.tscn` `collision_mask = 29` | **PASS — EXECUTED** | Verified |
| Offline policy (no network/AI/cloud APIs; internet permissions `false`) | **PASS — EXECUTED** | 0 violations |
| `project.godot` (`4.3`, `mobile`, `0.6.0`) ↔ `export_presets.cfg` (`version/code=3`, `0.6.0-phase6`) | **PASS — EXECUTED** | Synced |
| Pure Python mirror sanity check (`max_fwd = 12.5 m/s`) | **PASS — EXECUTED** | Verified |
| Godot headless test runner (`godot --headless -s res://tests/run_tests.gd`) | **BLOCKED** | Godot CLI not installed |
| Interactive gameplay QA (Phases 1–6 flows) | **NOT TESTED** | Requires Godot / device |
| Android APK export & ~4 GB RAM device profiling | **BLOCKED** | Godot export / device unavailable |

---

## 3. Verified Comment-Stripped Autoload DAG
```text
EventBus:        []
DataRegistry:    []
SettingsManager: [EventBus]
InputManager:    [EventBus, SettingsManager]
GameManager:     [EventBus, InputManager, SettingsManager]
SaveManager:     [EventBus]
AudioManager:    [EventBus, SettingsManager]
```
Strictly acyclic (0 cycles). Note: `SaveManager` references `GameManager` and `SettingsManager` only in header comments explaining they are NOT referenced; earlier Phase 6 audit text had misread those comments.

---

## 4. Test Suite Inventory (`tests/run_tests.gd` — 105 checks)
| Suite | File | Checks | Status |
|---|---|---:|---|
| Phase 2 | `tests/test_chunk_math.gd` | 5 | Preserved — **BLOCKED** (Godot CLI) |
| Phase 3 | `tests/test_phase3_systems.gd` | 12 | Preserved — **BLOCKED** (Godot CLI) |
| Phase 4 | `tests/test_phase4_save.gd` | 32 | Preserved — **BLOCKED** (Godot CLI) |
| Phase 5 | `tests/test_phase5_mobile.gd` | 24 | Preserved — **BLOCKED** (Godot CLI) |
| Phase 6 | `tests/test_phase6_vehicles.gd` | 24 | Preserved — **BLOCKED** (Godot CLI) |
| Phase 6.5 | `tests/test_phase6_5_regression.gd` | 8 | Added — **BLOCKED** (Godot CLI) |
| **Total** | | **105** | **BLOCKED** (awaiting Godot 4.3-stable CLI) |

---

## 5. Manual Runtime Checklist Before Phase 7
1. Run `godot --headless -s res://tests/run_tests.gd` in Godot 4.3-stable and confirm `105 passed, 0 failed` (especially `_test_01` verifying the `_migrate_v0_to_v1` parse fix).
2. Confirm `TimeOfDay` stays paused on Main Menu and during Loading, then resumes normally in `PLAYING` / `RIDING`.
3. Mount and dismount the motorcycle in range of `MotorcycleBazaarSpot` (`-8, 0.2, 6`) and confirm `"RIDE"` prompt re-appears immediately upon dismount (and `"TALK"` re-appears after closing dialogue/shop).
4. Test high-speed and wall-blocked dismount rejection, steering/braking/reverse/lean, and chunk boundary traversal without duplicating the motorcycle.
5. Test Pause/Resume (HUD, `ui_cancel`, backgrounding), Save/Load while riding, real v1 save migration (`owned = false`), New Game reset, and slot switching.
6. Export an `arm64-v8a` APK from Godot 4.3-stable and profile FPS, touch controls, camera exclusion zones, and audio focus on a ~4 GB RAM Android phone.

**STOP:** Phase 7 has **NOT** been started.

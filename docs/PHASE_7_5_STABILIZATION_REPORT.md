# Phase 7.5 — Stabilization, Verification & Baseline Report

**Project:** Shuklaganj Streets  
**Engine:** Godot `4.3-stable` (LOCKED — `config_version=5`, `Mobile` renderer, strictly typed GDScript 2.0, `orientation=4` landscape, 100% offline)  
**Date:** 2026-12-29  
**Version After Phase 7.5 Demo Prep:** `0.7.5` (`export_presets.cfg`: `version/code=4`, `version/name="0.7.5-demo"`)

---

## 1. Baseline Repository & Tooling Inspection

### 1.1 Repository & Engine Config
- **Git status:** Not a git repository (`fatal: not a git repository (or any of the parent directories): .git`).
- **Inventory:** `78 .gd`, `27 .tscn`, `4 .gdshader`, `13 data/*.json`, `111` project `.json` files.
- **Entry scene:** `run/main_scene="res://scenes/boot/main_world.tscn"` (opens with `GameManager.GameState.MAIN_MENU` displaying `SaveMenuUI`).
- **Renderer & platform:** `config/features=PackedStringArray("4.3", "Mobile")`, `renderer/rendering_method="mobile"`, `window/handheld/orientation=4` (sensor landscape).
- **Autoloads (7, unchanged, strictly acyclic DAG):** `EventBus`, `SettingsManager`, `DataRegistry`, `InputManager`, `GameManager`, `SaveManager`, `AudioManager`.
- **Save compatibility:** `SaveSchema.SAVE_VERSION = 2` (unchanged; zero save migration bump).
- **Collision layers/masks (unchanged):**
  - `scenes/player/player.tscn`: `layer=2`, `mask=29`
  - `scenes/vehicles/motorcycle.tscn`: `layer=8`, `mask=21`
  - `scenes/traffic/vehicles/traffic_motorcycle.tscn`: `layer=8`, `mask=1`
  - `scenes/traffic/vehicles/traffic_car.tscn`: `layer=8`, `mask=1`
- **Road network:** `26` segments, `2` junctions (`junc_bazaar_central`, `junc_mohalla_cross`), `4` crossings, `6` spawn ports, `6` despawn ports (Indian left-hand traffic).
- **Test registration:** All `14` test suites registered in `tests/run_tests.gd` (**215 checks total**: `5 + 12 + 32 + 24 + 24 + 8 + 14 + 18 + 14 + 14 + 12 + 12 + 12 + 14`).

### 1.2 Environment Tooling Check (Actual Executed Outputs)
| Tool | Status | Finding |
|---|---|---|
| Godot `4.3-stable` CLI (`godot`, `godot4`, `godot-4.3`) | **MISSING** | Not installed in `/usr/local/bin`, `/opt`, or filesystem search (`NO_GODOT`). |
| Godot `4.3` Android export templates | **MISSING** | `/home/appuser/.local/share/godot/export_templates` does not exist (`NO_TEMPLATES`). |
| Android SDK / Java / `adb` | **PRESENT** | `ANDROID_SDK_ROOT=/opt/android/sdk`, `java`/`javac`, `adb`, `sdkmanager` available. |
| Attached Android device (`adb devices`) | **NONE** | Empty `List of devices attached`. |

> Note: The Android SDK alone cannot export a Godot `.tscn`/GDScript APK without Godot `4.3-stable` and matching `4.3` Android export templates.

---

## 2. Confirmed Defects Found & Fixed in Phase 7.5

Earlier Phase 7 static audits checked syntax/JSON/scenes but missed **cross-file method existence, autoload usage inside `SceneTree -s` tests, and runtime boot/reset gating**. Phase 7.5 deep static auditing caught and fixed **4 real defects** plus **2 demo-readiness misalignments**:

| # | Severity | File(s) | Defect Found | Minimal Fix Applied |
|---|---|---|---|---|
| 1 | **CRITICAL** | `tests/test_phase7_stage9_integration.gd:178` | Called nonexistent `SaveSchema.create_default_save()` — guaranteed parse/runtime failure in Godot `4.3-stable` | Replaced with `SaveSchema.build_default_save("0.7.5", 0)`. |
| 2 | **HIGH** | `tests/test_phase7_stage7_player_audio.gd:82-87,94-96`, `tests/test_phase7_stage9_integration.gd:138` | Referenced autoload singleton `GameManager.GameState.*` directly inside zero-autoload `SceneTree` (`-s`) test scripts | Replaced with `const _GameManagerScript := preload("res://scripts/managers/game_manager.gd")` and `_GameManagerScript.GameState.*`. |
| 3 | **HIGH** | `scripts/traffic/traffic_manager.gd:67` | `_ready()` subscribed to `EventBus.game_state_changed` without syncing initial `GameManager.current_state`, leaving AI traffic unpaused (`_simulation_paused = false`) on `MAIN_MENU` at boot | Called `_on_game_state_changed(GameManager.current_state, GameManager.current_state)` at the end of `_ready()`. |
| 4 | **MEDIUM** | `scripts/traffic/traffic_manager.gd:434,538` | Starting New Game or loading another save (`GameState.LOADING`) left stale active AI vehicles and junction reservations frozen inside `ActivePool` | Added `clear_active_traffic()` (returns active vehicles to inactive pool, clears reservations/LOD/timers while preserving loaded chunk tracking) and invoked it on `GameState.LOADING`. |
| 5 | **LOW (Demo)** | `scripts/managers/settings_manager.gd:26,83,136`, `scenes/ui/game_hud.tscn` | `show_debug_hud` defaulted to `true`, showing raw developer telemetry over the top-left corner on client launch | Defaulted `show_debug_hud` to `false` (scene initial `visible = false`, button `"HUD: OFF"`); QA/profiling toggle remains accessible on HUD and in Settings → System. |
| 6 | **LOW (Demo)** | `project.godot`, `export_presets.cfg`, `scripts/managers/save_manager.gd` | Version metadata remained stale at `0.6.0` / `version/code=3` / `"0.6.0-phase6"` with empty `export_path=""` | Aligned to `0.7.5` / `version/code=4` / `"0.7.5-demo"` and `export_path="build/demo/shuklaganj_streets_demo_arm64.apk"`. Offline permissions (`internet=false`, `access_network_state=false`) and `arm64-v8a=true` untouched. |

### Noted Doc Drift (Informational — Not Code Defects)
- `scripts/traffic/junction_controller.gd` uses `DEFAULT_GREEN_SEC = 10.0`, `DEFAULT_AMBER_SEC = 2.5`, `DEFAULT_ALL_RED_SEC = 1.5` (`28.0 s` full cycle, matching `docs/TRAFFIC_RULES.md`), whereas the earlier `docs/PHASE_7_STAGE_1_PLAN.md` proposed `14 / 3 / 1.5 / 10 / 3 / 1.5` (`33.0 s`). Verified `0` EW/NS signal conflicts over `60 s` at `0.1 s` steps using the actual `28.0 s` cycle.

---

## 3. Deep Static Audit Matrix

| Audit Check | Status | Details |
|---|---|---|
| JSON validity (`111` project `.json`, `13` in `data/`) | **PASS** | `0` invalid files |
| `res://` path existence (`.gd`, `.tscn`, `project.godot`) | **PASS** | `0` missing paths |
| `class_name` uniqueness & duplicate funcs/vars/consts/signals | **PASS** | `0` duplicates |
| Duplicate local `var` declarations / bracket balance | **PASS** | `0` errors |
| Cross-file static method & member existence + arity check | **PASS** | `0` errors (caught & fixed `SaveSchema.create_default_save()`) |
| Zero-autoload hygiene across all `14` test suites | **PASS** | `0` direct autoload refs in `tests/*.gd` (caught & fixed `GameManager.GameState.*`) |
| `EventBus` signal existence & connect/disconnect pairing | **PASS** | `0` unknown signals, `0` warnings |
| Autoload DAG acyclic check | **PASS** | `7` autoloads, `0` cycles |
| `.tscn` `load_steps`, `ExtResource`, `SubResource`, `NodePath` (27 scenes) | **PASS** | `0` errors |
| Offline policy (zero network APIs, `internet=false`) | **PASS** | `0` violations |
| Traffic core physics (`RigidBody3D`, `VehicleBody3D`, `RayCast3D`, `intersect_ray`) | **PASS** | `0` occurrences in `scripts/traffic/` |
| Road network cross-references (`26` segs, `2` juncs, `4` crossings, `6/6` ports) | **PASS** | `0` broken references (`seg_does_not_exist` in negative test expected) |
| Bazaar signal `60 s` exclusivity mirror (`10/2.5/1.5`, `28.0 s` cycle) | **PASS** | `0` conflicts |
| `SaveSchema.SAVE_VERSION` & player/vehicle collision masks | **PASS** | `v2`, Player `2/29`, Moto `8/21`, AI `8/1` |
| Test runner registration (`tests/run_tests.gd`) | **PASS** | `14` suites, `215` tests |

---

## 4. Verification Claims Matrix (Strict Separation)

| Claim | Status | Notes |
|---|---|---|
| **Implemented** | **YES** | Phases 1–7.5 source & test fixes on disk |
| **Static-audit passed** | **YES** | Executed via Python deep cross-reference auditor (`0` errors) |
| **Headless tests passed (215 checks)** | **BLOCKED / NOT TESTED** | Godot `4.3-stable` CLI absent in container |
| **Gameplay tested (15 flows)** | **BLOCKED / NOT TESTED** | Requires Godot `4.3-stable` runtime / emulator |
| **APK exported** | **BLOCKED / NOT TESTED** | Requires Godot `4.3-stable` + `4.3` Android export templates |
| **Device verified** | **BLOCKED / NOT TESTED** | `adb devices` returned 0 devices |

---

## 5. Exact Local Verification Commands (Godot 4.3-stable Machine)

```bash
# 1. Run all 215 headless tests (must print 215 passed, 0 failed and exit 0)
godot --headless -s res://tests/run_tests.gd

# 2. Verify clean project import / script parse
godot --headless --quit
```

---

## 6. 15-Flow Live Gameplay Walkthrough Checklist (All `BLOCKED / NOT TESTED`)

| # | Flow | Verification Step | Status |
|---|---|---|---|
| 1 | Boot & Main Menu | Launch app → lands cleanly on `Shuklaganj Streets` Main Menu; Debug HUD hidden; NO traffic audio or movement behind menu | **BLOCKED / NOT TESTED** |
| 2 | New Game Start | Tap **New Game** → spawns in Bazaar `(0, 0)` cleanly, zero stale vehicles, clock runs from `08:00` | **BLOCKED / NOT TESTED** |
| 3 | Mobile Controls | Left virtual joystick + right drag camera simultaneously + Jump/Sprint/Interact touch responsiveness | **BLOCKED / NOT TESTED** |
| 4 | Chunk Streaming | Walk across `(-1,0) ↔ (0,0) ↔ (1,0)` and `(0,0) ↔ (0,1)` seams without stalls or falling | **BLOCKED / NOT TESTED** |
| 5 | NPC Dialogue | Approach shopkeepers & residents → `"TALK"` prompt appears → open/close dialogue → prompt reappears | **BLOCKED / NOT TESTED** |
| 6 | Shop Purchase | Open shop panel → buy item → currency/inventory update → close cleanly | **BLOCKED / NOT TESTED** |
| 7 | Day/Night Cycle | Confirm lighting shifts with clock, pauses in `MAIN_MENU` / `LOADING` / `PAUSED` | **BLOCKED / NOT TESTED** |
| 8 | Motorcycle Mount/Dismount | Walk to parked starter bike `(-8, 0.2, 6)` → `"RIDE"` → drive → dismount safely (blocked near walls/high speed) | **BLOCKED / NOT TESTED** |
| 9 | Traffic Spawning & LHT | Confirm AI motorcycles/cars appear on road edges only, stay in Indian left-hand lanes, respect tier caps (`3/6/10`) | **BLOCKED / NOT TESTED** |
| 10 | Bazaar Signal Poles | Verify `BazaarSignalEW` / `BazaarSignalNS` poles at `junc_bazaar_central` sit cleanly outside curbs, lights match stops | **BLOCKED / NOT TESTED** |
| 11 | Mohalla Yield Junction | Observe `junc_mohalla_cross` NS priority vs EW brief yield and deadlock-free flow | **BLOCKED / NOT TESTED** |
| 12 | Pedestrian Crossings | Watch `npc_pedestrian_raju` pause safely for approaching traffic at `cross_bazaar_west` and resume | **BLOCKED / NOT TESTED** |
| 13 | Player/Bike Protection | Stand or park motorcycle on road → oncoming AI slows/stops cleanly without pushing or deleting bike | **BLOCKED / NOT TESTED** |
| 14 | Pause, Save & Slot Switch | Pause (`MENU` / Back), save to Slot 1, return to Main Menu, Load/Continue → exact player/bike/world restored; stale traffic cleared | **BLOCKED / NOT TESTED** |
| 15 | Settings, Audio & GFX Tiers | Cycle `LOW`/`MEDIUM`/`HIGH` presets, toggle `HUD: ON`/`OFF`, verify volume/mute and Android backgrounding suspend audio | **BLOCKED / NOT TESTED** |

# CI Compilation & Headless Test Runner Fix Report — Shuklaganj Streets

**Project:** Shuklaganj Streets (`0.7.5`, Godot `4.3-stable`, Mobile renderer, `arm64-v8a`)  
**Repository:** `https://github.com/vishal-kt/gangapaar`  
**Status:** Fixes applied on disk; **Godot 4.3 compilation, test execution, and APK export remain PENDING live CI rerun** because this container does not include the Godot `4.3-stable` binary, export templates, or a `.git` repository.

---

## 1. Original Errors & Root Causes

| # | Original Error (from attached CI logs) | Actual Root Cause |
|---|---|---|
| A | `Identifier not found: EventBus` (`environment_manager.gd:23`, `game_manager.gd:26`, `motorcycle_controller.gd:96`), `DataRegistry` (`traffic_manager.gd:58`), `AudioManager` (`traffic_audio_pool.gd:19`) | Running `godot --headless -s res://tests/run_tests.gd` executes standalone script mode, which bypasses normal project scene bootstrap and does **not** register `project.godot` Autoload singletons before parsing `run_tests.gd` and its top-level `preload()` / `class_name` dependencies. Notice `godot_import.log` did **not** emit missing-autoload errors — all 7 autoloads in `project.godot` are valid. |
| B | `Member "priority" redefined (original in native class 'Area3D')` (`scripts/player/interactable.gd:21`) and `Could not resolve external class member "priority"` (`scripts/npcs/npc_controller.gd:125`, `scripts/player/interaction_detector.gd:81`) | Godot `4.3`'s native `Area3D` already declares a `priority: int` property (for physics/audio area override ordering). `Interactable extends Area3D` redeclared `@export var priority: int = 1`, breaking parse in `interactable.gd` and cascading to `npc_controller.gd`, `npc_spawner.gd`, `interaction_detector.gd`, `motorcycle_controller.gd`, `save_coordinator.gd`, `vehicle_interaction.gd`, and tests referencing `NpcController`. |
| C | `Too many arguments for "_test_05_dismounted_player_near_parked_bike_safe()" call. Expected at most 1 but received 2.` (`tests/test_phase7_stage9_integration.gd:18`) | Line 18 passed `(state, rn)`, while the function signature on line 125 only accepts `(state: Dictionary)` and does not use `rn`. |
| D | Downstream `Invalid call. Nonexistent function 'compute_lighting_profile' / 'new' / 'run_all' in base 'GDScript'` across `test_phase3_systems.gd`, `test_phase4_save.gd`, `test_phase7_stage4_manager.gd`, `test_phase7_stage6_pedestrians.gd`, `test_phase7_stage7_player_audio.gd`, `test_phase7_stage8_optimization.gd`, `run_tests.gd` | Consequences of root causes A, B, and C: failed script reload leaves the referenced `GDScript` resource uncompiled, producing cascading `Nonexistent function` runtime errors. |
| E | Test runner hung ~15 minutes until GitHub Actions cancelled the job | `tests/run_tests.gd` used top-level `const := preload(...)` for all 14 suites and called `run_all()` directly inside `_init()`. When compilation failed, `_init()` aborted on `Nonexistent function 'run_all' in base 'GDScript'` at line 23 **before reaching `quit(...)` on line 57**, leaving Godot alive in an empty `SceneTree` loop with no CI command timeout. |

---

## 2. Files Modified & Created

### Modified
- `scripts/player/interactable.gd` — renamed `@export var priority: int = 1` → `@export var interaction_priority: int = 1` (avoids redefining native `Area3D.priority`).
- `scripts/player/interaction_detector.gd` — updated `cand.priority` → `cand.interaction_priority`.
- `scripts/npcs/npc_controller.gd` — updated `_interactable.priority` → `_interactable.interaction_priority`.
- `scenes/vehicles/motorcycle.tscn` — updated serialized Interactable property `priority = 2` → `interaction_priority = 2`.
- `tests/test_phase7_stage9_integration.gd` — fixed line 18 call to `_test_05_dismounted_player_near_parked_bike_safe(state)`.
- `tests/run_tests.gd` — removed all 14 top-level `preload()` constants; defers dynamic execution to `_initialize()` via `tests/test_suite_runner.gd`; always calls `quit(exit_code)` (never hangs).
- `tools/validate_project.py` — added Godot 4.3 native property redefinition check, quote-aware local `static func` arity check in `tests/*.gd`, runner-scene presence checks, and suite registration lookup from `tests/test_suite_runner.gd`.
- `.github/workflows/godot-android-ci.yml` — added `timeout --kill-after=15s` on all Godot commands, script-error log gating on resource import, dedicated GDScript compilation check step (`tests/verify_scripts.tscn`), scene-based headless test execution (`tests/run_tests.tscn`) with `passed/failed/skipped` parsing, `script_compile.log` upload, and explicit `if: ${{ !cancelled() && success() && ... }}` gating on `export-android-arm64`.

### Created
- `tests/test_suite_runner.gd` — shared fail-fast loader/runner for all 14 suites. Verifies all 7 autoloads exist in `root`, dynamically `load()`s and compile-checks (`can_instantiate()` + `run_all` in `get_script_method_list()`) all 14 suites **before** executing any test, aborts without executing dependent tests on load/compile error, and reports `passed`, `failed`, `skipped`, loaded suites, and duration.
- `tests/run_tests_scene.gd` & `tests/run_tests.tscn` — scene-based test runner that boots Godot `4.3` normally so all 7 `project.godot` autoloads are registered and initialized cleanly.
- `tests/verify_scripts.gd` & `tests/verify_scripts.tscn` — explicit headless compilation check for every `.gd` file under `res://scripts/` and `res://tests/` with all 7 autoloads active.
- `docs/CI_COMPILATION_FIX_REPORT.md` — this report.

---

## 3. Project Constraints Preserved

- Godot `4.3-stable` pinned (no upgrade).
- Mobile renderer unchanged (`project.godot`).
- Strictly typed GDScript 2.0 preserved across all modified/added scripts.
- Zero hacks or modifications to the 7 `project.godot` autoloads (`EventBus`, `SettingsManager`, `DataRegistry`, `InputManager`, `GameManager`, `SaveManager`, `AudioManager`).
- `SaveSchema` v2 unchanged.
- Player (`layer=2, mask=29`), starter motorcycle (`layer=8, mask=21`), and AI vehicle (`layer=8, mask=1`) collision masks unchanged.
- `Interactable` default priority (`1`), shopkeeper priority (`2`), motorcycle priority (`2`), and interaction scoring math (`float(cand.interaction_priority) * 4.0 - dist`) preserved.
- All 14 test suites (215 test functions) preserved; zero tests removed, disabled, or bypassed.
- `export_presets.cfg` already excludes `tests/*`, so new test runner files are not bundled into the APK.
- Zero gameplay feature additions (no Phase 8 work).

---

## 4. Verification Commands & Status

| Check | Command | Status in This Environment | Notes |
|---|---|---|---|
| Check 1 — Static validation | `python3 tools/validate_project.py --report build/ci/static_validation_report.md` | **PASS** | `0` errors, `0` warnings across `81 .gd`, `29 .tscn`, `4 .gdshader`, `14 .json` (`13` in `data/`), `14` suites / `215` test funcs, `30` signals, `26` segments / `2` junctions. |
| Check 2 — Resource import | `timeout --kill-after=15s 180s godot --headless --import --quit` | **BLOCKED (pending CI rerun)** | Godot `4.3-stable` binary is not installed in this container (`NO_GODOT`). |
| Check 3 — Script compilation | `timeout --kill-after=15s 120s godot --headless --path . res://tests/verify_scripts.tscn` | **BLOCKED (pending CI rerun)** | Runs in GitHub Actions `validate-and-test` job with all 7 autoloads active. |
| Check 4 — Complete test suite | `timeout --kill-after=15s 300s godot --headless --path . res://tests/run_tests.tscn` | **BLOCKED (pending CI rerun)** | Runs all 14 suites (215 test functions); exits `0` only if `passed > 0`, `failed == 0`, `skipped == 0`, `14/14` suites loaded, and no script errors appear. |
| Check 5 — Android ARM64 APK export | `timeout --kill-after=15s 600s godot --headless --export-debug "Android" build/demo/shuklaganj_streets_demo_arm64.apk` | **BLOCKED (pending CI rerun)** | Runs only if `validate-and-test` succeeds (`!cancelled() && success()`). Export templates are not installed in this container. |

- **Actual executed Godot test counts:** NOT YET RUN in this container (`NO_GODOT`). Expected baseline from disk inventory: `14` suites, `215` test functions.
- **Runtime duration:** NOT YET MEASURED in Godot `4.3-stable` (pending CI rerun).
- **Android APK export:** NOT YET PERFORMED (pending CI rerun).
- **Git branch/commit:** No `.git` directory exists in this workspace, so changes could not be committed to a branch or pushed here. Transfer the modified/created files onto a separate branch (e.g., `fix/ci-compilation-and-runner`) in `vishal-kt/gangapaar` and open a PR to verify live in GitHub Actions.

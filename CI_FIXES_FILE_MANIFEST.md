# CI Fixes File Manifest — Shuklaganj Streets

**Package:** `Shuklaganj_CI_Fixes.zip`  
**Package Size:** `33523` bytes  
**Package SHA-256:** `113dcd0415d33cb797c9913d1295fe6fdbf88655edbbf003c2d5724c97c51634`  
**Packaged File Count:** `14` (`8` modified, `6` created)  
**Target Repository:** `https://github.com/vishal-kt/gangapaar`  
**Git Baseline Warning:** This workspace has **no `.git` directory**, so this package has **not** been compared against the latest remote GitHub branch. Extract onto a separate review branch (e.g., `fix/ci-compilation-and-runner`) and inspect `git diff` before merging.

---

## Complete File Inventory & SHA-256 Checksums

| # | Path | Status | Scope | Bytes | SHA-256 | What Changed & Why |
|---|---|---|---|---:|---|---|
| 1 | `scripts/player/interactable.gd` | Modified | Gameplay (bug fix) | 837 | `36b5c061c8944578c1ede18e48f66c09d0e1adaf41baa9b49982a2e78f18f098` | Renamed `@export var priority: int = 1` to `@export var interaction_priority: int = 1` to fix Godot `4.3` parse error redefining native `Area3D.priority`. |
| 2 | `scripts/player/interaction_detector.gd` | Modified | Gameplay (bug fix) | 2609 | `dcd12689e0d915197c7ff5b2d373efc8aeee38069ee77d09e864cbe8b50f4dcf` | Updated focus scoring from `cand.priority` to `cand.interaction_priority`; scoring formula unchanged (`float(cand.interaction_priority) * 4.0 - dist`). |
| 3 | `scripts/npcs/npc_controller.gd` | Modified | Gameplay (bug fix) | 14468 | `16ea7dc1fdf4bb367512273ff05c35bedcbca6448ae15ad56a3f1f036f9dab68` | Updated `_interactable.priority` to `_interactable.interaction_priority`; values unchanged (`2` for shopkeeper, `1` otherwise). |
| 4 | `scenes/vehicles/motorcycle.tscn` | Modified | Gameplay (bug fix) | 7358 | `f62a519a416afce3c2e3e7c739fe11f7a367f3869e7d7bfc70404612f748c2f9` | Updated serialized `Interactable` property `priority = 2` to `interaction_priority = 2`; collision layer/mask unchanged (`8` / `21`). |
| 5 | `tests/test_phase7_stage9_integration.gd` | Modified | Testing | 12312 | `143c8fabc69e4390b6db06df5c32e3d81e10d6cffafcd3bc91d818cfb0cc4158` | Fixed call at line 18 from `_test_05_dismounted_player_near_parked_bike_safe(state, rn)` to `_test_05_dismounted_player_near_parked_bike_safe(state)` to match line 125 signature. |
| 6 | `tests/run_tests.gd` | Modified | Testing | 1195 | `f3df105ba792214b7c59919c613735127dcd497e09bedc57f8608b9926d964de` | Removed 14 top-level `preload()` calls; defers dynamic load to `_initialize()` via `tests/test_suite_runner.gd`; always calls `quit(0|1)` to prevent hangs. |
| 7 | `tools/validate_project.py` | Modified | CI / Tooling | 33780 | `f8b0ce5b3fb1e6b03881ca625eac4e38c5fc0106a0024ba1a6a126500fe173d4` | Added native Godot property redefinition check, quote-aware local test arity check, runner file existence checks, and suite registration lookup from `tests/test_suite_runner.gd`. |
| 8 | `.github/workflows/godot-android-ci.yml` | Modified | CI only | 19031 | `b02b0905d43696c23cf6fd95e2ce669826cea3ef874c13866a3244c1f0dbd047` | Added `timeout --kill-after=15s` on Godot steps, import script-error gating, explicit `verify_scripts.tscn` step, scene-based `run_tests.tscn` test step with `passed/failed/skipped` parsing, `script_compile.log` artifact upload, and explicit `if: ${{ !cancelled() && success() && ... }}` gating on `export-android-arm64`. |
| 9 | `tests/test_suite_runner.gd` | Created | Testing | 6912 | `1ee76febf9d693f23409f1f0862312cf17fdc1782a85759f210504fa53238103` | Shared fail-fast loader/runner for all 14 suites. Checks all 7 autoloads exist, dynamically loads & compile-checks (`can_instantiate()` + `run_all` in `get_script_method_list()`) every suite before running tests, aborts on any load/compile failure, and prints `passed / failed / skipped`. |
| 10 | `tests/run_tests_scene.gd` | Created | Testing | 1089 | `19a79fdd51b6dc8bfeb1894af833fb9ab14804a6a24344be90d517062199de7d` | Scene-based headless test runner script (`extends Node`); defers execution via `call_deferred("_execute")` and always calls `get_tree().quit(0 if ok else 1)`. |
| 11 | `tests/run_tests.tscn` | Created | Testing | 184 | `6dc09e0d930aaa7e0dfad22de17c94e484dedbb95ef22af5f47ddbe95f6b0453` | Minimal Godot `4.3` scene booting full project autoloads before running `tests/run_tests_scene.gd`. |
| 12 | `tests/verify_scripts.gd` | Created | Testing / CI | 1966 | `70ecaa98c81e739a963d50e4881edeb4f5f7a5ebe781b11c7d9bf82666016a18` | Recursively loads and compile-checks (`can_instantiate()`) every `.gd` file in `res://scripts/` and `res://tests/` with live autoloads; emits `CompileResult: <ok> ok, <failed> failed` and quits `0|1`. |
| 13 | `tests/verify_scripts.tscn` | Created | Testing / CI | 188 | `fcaa4f8df8d937a78f174072c56f3c4bffe1e2a2ccc52fd0f58c69d7034a1280` | Minimal Godot `4.3` scene booting full project autoloads before running `tests/verify_scripts.gd`. |
| 14 | `docs/CI_COMPILATION_FIX_REPORT.md` | Created | Docs | 8691 | `c9aa0f1cbed7d2c3e731bb4ae68021921ff09a433f72175acc17d6605d4064b6` | Engineering report documenting original errors, root causes, fixes, verification commands, and remaining environment blockers. |

---

## Excluded Items
Confirmed not packaged in `Shuklaganj_CI_Fixes.zip`: `.godot/`, `build/`, `debug.keystore`, `debug.keystore.base64`, `.env`, `.gradle/`, `.kotlin/`, `.build-outputs/`, `.aistudio/`, and `project.godot` (unchanged). Note: `export_presets.cfg` already excludes `tests/*`, so new test runner files are not bundled into the Android APK.

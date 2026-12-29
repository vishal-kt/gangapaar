# CI Fixes Consistency Audit & Workflow Review — Shuklaganj Streets

**Baseline Status:** **No `.git` directory exists in this workspace**, so these files have **not** been diffed against the latest remote branch of `https://github.com/vishal-kt/gangapaar`. **No Godot `4.3-stable` binary exists in this workspace**, so runtime compilation, test execution, and APK export remain **NOT TESTED** until run in GitHub Actions.

---

## 1. Consistency Audit Findings

### A. Old `Interactable.priority` references
Scanned `scripts/`, `scenes/`, `tests/`, `data/`, and `assets/` (`.gd`, `.tscn`, `.tres`, `.json`) for `\bpriority\b`:
- **Remaining `Interactable.priority` references:** **`0`**
- **Unrelated `priority` hits (traffic intersection / dismount comments only — intentionally untouched):**
  - `scripts/traffic/junction_controller.gd:1,158,195` (`control_type = "priority"`)
  - `scripts/traffic/road_network.gd:8` (`VALID_JUNCTION_TYPES`)
  - `scripts/traffic/traffic_manager.gd:363` (comment)
  - `scripts/vehicles/vehicle_math.gd:139` (comment)
  - `tests/test_phase7_road_network.gd:69,155` (`control_type == "priority"`)
  - `tests/test_phase7_stage5_intersections.gd:3,143` (Mohalla priority axis)
  - `data/locations/road_network.json:49` (`"control_type": "priority"`)

### B. All `interaction_priority` references (consistent across scripts & scenes)
- `scripts/player/interactable.gd:21` — `@export var interaction_priority: int = 1`
- `scripts/player/interaction_detector.gd:81` — `var score: float = float(cand.interaction_priority) * 4.0 - dist`
- `scripts/npcs/npc_controller.gd:125` — `_interactable.interaction_priority = 2 if archetype == "shopkeeper" else 1`
- `scenes/vehicles/motorcycle.tscn:193` — `interaction_priority = 2`

### C. Native Godot property name redefinitions
- Checked **`81`** `.gd` scripts across `scripts/` and `tests/` against inherited native properties (`Node`, `Node3D`, `CollisionObject3D`, `Area3D`, `CharacterBody3D`, `Control`, `CanvasItem`, `CanvasLayer`, `Resource`).
- **Collisions found:** **`0`**.

### D. All 14 registered test suites (`tests/test_suite_runner.gd`)
| Suite | Path | Exists | Test Funcs |
|---|---|---|---:|
| Phase 2 | `res://tests/test_chunk_math.gd` | Yes | 5 |
| Phase 3 | `res://tests/test_phase3_systems.gd` | Yes | 12 |
| Phase 4 | `res://tests/test_phase4_save.gd` | Yes | 32 |
| Phase 5 | `res://tests/test_phase5_mobile.gd` | Yes | 24 |
| Phase 6 | `res://tests/test_phase6_vehicles.gd` | Yes | 24 |
| Phase 6.5 | `res://tests/test_phase6_5_regression.gd` | Yes | 8 |
| Phase 7.2 | `res://tests/test_phase7_road_network.gd` | Yes | 14 |
| Phase 7.3 | `res://tests/test_phase7_traffic_vehicles.gd` | Yes | 18 |
| Phase 7.4 | `res://tests/test_phase7_stage4_manager.gd` | Yes | 14 |
| Phase 7.5 | `res://tests/test_phase7_stage5_intersections.gd` | Yes | 14 |
| Phase 7.6 | `res://tests/test_phase7_stage6_pedestrians.gd` | Yes | 12 |
| Phase 7.7 | `res://tests/test_phase7_stage7_player_audio.gd` | Yes | 12 |
| Phase 7.8 | `res://tests/test_phase7_stage8_optimization.gd` | Yes | 12 |
| Phase 7.9 | `res://tests/test_phase7_stage9_integration.gd` | Yes | 14 |
| **Total** | **14 suites** | **14/14** | **215** |

### E. Test runner entry points
- `tests/run_tests.tscn` → `tests/run_tests_scene.gd` → `tests/test_suite_runner.gd` (**primary CI & local command**: `godot --headless --path . res://tests/run_tests.tscn`).
- `tests/verify_scripts.tscn` → `tests/verify_scripts.gd` (**compilation check**: `godot --headless --path . res://tests/verify_scripts.tscn`).
- `tests/run_tests.gd` (`SceneTree` fallback for `-s`; always reports missing autoloads cleanly and calls `quit(1)` instead of hanging).

### F. Remaining top-level `preload()` dependencies in `tests/*.gd`
- **Runner/verifier scripts (`run_tests.gd`, `run_tests_scene.gd`, `test_suite_runner.gd`, `verify_scripts.gd`):** **`0`** top-level `preload()` calls.
- **Individual suite scripts:** Intentionally retain top-level `preload()` calls (including `environment_manager.gd` in `test_phase3_systems.gd`, `npc_controller.gd` in `test_phase3_systems.gd` / `test_phase4_save.gd`, and `game_manager.gd` in `test_phase7_stage7_player_audio.gd` / `test_phase7_stage9_integration.gd`). Because `run_tests.tscn` initializes all 7 autoloads before executing tests, those suites compile cleanly under `run_tests.tscn` — whereas standalone `-s` execution cannot resolve autoloads without rewriting production gameplay scripts.

### G. Project invariants preserved
- `project.godot`: `PackedStringArray("4.3", "Mobile")`, `renderer/rendering_method="mobile"`, `7` autoloads (unchanged).
- `SaveSchema.SAVE_VERSION = 2` (unchanged).
- Collision masks: Player `29`, starter motorcycle `21` (unchanged).
- `python3 tools/validate_project.py`: **`0` errors, `0` warnings**.

---

## 2. CI Workflow Logic Review (`.github/workflows/godot-android-ci.yml`)

| Check | Verified | Evidence |
|---|---|---|
| Resource import runs before compilation | **PASS** | `Import project resources (headless)` precedes `Verify all GDScript files compile (Godot 4.3-stable)`. |
| Script compilation runs before automated tests | **PASS** | `Verify all GDScript files compile` precedes `Run headless automated test suite`. |
| Tests run only after successful compilation | **PASS** | Sequential steps with `set -euo pipefail`, no `continue-on-error`; step fails on nonzero exit, timeout (`124`), missing `CompileResult:`, `failed > 0`, or script error strings. |
| Android export runs only after all tests pass | **PASS** | `export-android-arm64` declares `needs: validate-and-test` and `if: ${{ !cancelled() && success() && (github.event_name != 'workflow_dispatch' || inputs.export_android) }}`. |
| Timeouts terminate the actual Godot process | **PASS** | Uses `timeout --kill-after=15s <SEC>s godot ...` (`180s` import, `120s` compile, `300s` tests, `600s` export), sending `SIGTERM` then `SIGKILL` to `godot`, plus step-level `timeout-minutes:`. |
| Compile errors cannot pass as successful tests | **PASS** | Both import, compile, and test steps explicitly fail on `SCRIPT ERROR:`, `Parse Error:`, `Compile Error:`, and `Failed to load script`, and test step parses `Result: <P> passed, <F> failed, <S> skipped` requiring `P > 0`, `F == 0`, `S == 0`. |
| Logs and summaries preserved on failure | **PASS** | `Publish test summary` and `Upload test reports & logs artifact` use `if: always()` (uploading `static_validation_report.md`, `godot_import.log`, `script_compile.log`, `test_results.log`). Export failure log uses `if: failure()`. |
| YAML structure & bash syntax | **PASS** | 471 lines, zero tabs, all 13 multiline bash blocks pass `bash -n`. |

---

## 3. Remaining Risks & Pre-Merge Steps
1. **Unverified in live Godot `4.3-stable`:** `verify_scripts.tscn`, `run_tests.tscn`, and `export-android-arm64` have **not** been executed in this container (`NO_GODOT`). Watch the PR Actions run carefully for any unexpected Godot `4.3` runtime warnings or errors.
2. **No Git diff against remote `main`:** Confirm your local `vishal-kt/gangapaar` branch matches these base files (especially `scenes/vehicles/motorcycle.tscn`, `scripts/npcs/npc_controller.gd`, and `.github/workflows/godot-android-ci.yml`) before committing.
3. **Standalone `-s` flag behavior:** Running `godot --headless -s res://tests/run_tests.gd` directly will now exit `1` cleanly with a hint to run `res://tests/run_tests.tscn` instead of hanging — update any external docs/scripts if they still invoke `-s`.
4. **Integrate safely:** Extract `Shuklaganj_CI_Fixes.zip` onto a new branch (e.g., `fix/ci-compilation-and-runner`), verify `git status` / `git diff`, push the branch, open a PR into `main`, and do **not** commit the `.zip` file itself.

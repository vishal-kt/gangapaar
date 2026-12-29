# Phase 7 CI Runtime Gameplay Test Fix Report — Shuklaganj Streets

**Repository:** `https://github.com/vishal-kt/gangapaar`  
**Branch:** `fix/phase7-traffic-and-optimization-tests` (based on `main` @ `68296b9f83845918d06abebcd704638bfc22cb1c`)  
**Engine:** Godot `4.3-stable` (Mobile renderer, Android ARM64)  
**Baseline CI Run:** `https://github.com/vishal-kt/gangapaar/actions/runs/52567349818` (`209 passed, 6 failed, 0 skipped`)

---

## 1. Original Failing Tests & Root Causes

### Failure Group A — Intersection Reservation Timeout vs. Signal Phase Duration (3 failures)

Shared root cause across **Phase 7.5 (tests 08, 09)** and **Phase 7.9 (test 02)**:

1. **Phase 7.5 — `08 vehicle holding reservation keeps clearing after phase turns RED`** (`tests/test_phase7_stage5_intersections.gd:127-132`)
2. **Phase 7.5 — `09 conflicting axis waits until active reservation clears`** (`tests/test_phase7_stage5_intersections.gd:135-141`)
3. **Phase 7.9 — `02 multi-vehicle Bazaar intersection prevents simultaneous conflicting entry`** (`tests/test_phase7_stage9_integration.gd:65-75`)

- **Root Cause:** In `scripts/traffic/junction_controller.gd`, `RESERVATION_TIMEOUT_SEC` was set to `8.0` seconds while a single signal phase (`DEFAULT_GREEN_SEC + DEFAULT_AMBER_SEC + DEFAULT_ALL_RED_SEC` = `10.0 + 2.5 + 1.5`) is `14.0` seconds. When a vehicle acquired a reservation at `t = 0.0` and `jc.step(...)` advanced past the full `14.0s` phase (`14.5s` in test 08, `14.2s` in tests 09 and 02), `JunctionController.step()` expired and deleted the active reservation at `8.0s` before the signal even turned RED.
- **Fix:** Increased `RESERVATION_TIMEOUT_SEC` from `8.0` to `16.0` in `scripts/traffic/junction_controller.gd` (`> 14.0s` full signal phase) so legitimate reservations persist through a full `GREEN -> AMBER -> ALL_RED -> RED` transition while still bounding anti-deadlock expiry to `16.0s`.

---

### Failure Group B — Staggered LOD Delta-Time Accumulation (2 failures)

Shared root cause across **Phase 7.8 (tests 05, 06)**:

4. **Phase 7.8 — `05 MEDIUM bucket runs half the ticks and preserves total dt`** (`tests/test_phase7_stage8_optimization.gd:103-114`)
5. **Phase 7.8 — `06 FAR bucket runs quarter rate and preserves total dt`** (`tests/test_phase7_stage8_optimization.gd:117-128`)

- **Root Cause:** In `scripts/traffic/traffic_lod_scheduler.gd`, `consume_step_delta()` fired on `((_tick_index + absi(slot_hash)) % 2) == 0` for `MEDIUM` and `% 4 == 0` for `FAR`. Starting from `_tick_index = 0` with `slot_hash = 0`, `MEDIUM` fired on ticks `0` and `2` and left tick `3` (`0.05s`) unconsumed in `_accum_dt` (`total = 0.15` instead of `0.20`). Similarly, `FAR` fired on tick `0` and left ticks `1, 2, 3` (`0.15s`) unconsumed in `_accum_dt` (`total = 0.05` instead of `0.20`).
- **Fix:** Changed the stagger phase in `scripts/traffic/traffic_lod_scheduler.gd` to accumulate first and flush on the final tick of each period:
  - `SimBucket.MEDIUM`: `((_tick_index + absi(slot_hash)) % 2) == 1`
  - `SimBucket.FAR`: `((_tick_index + absi(slot_hash)) % 4) == 3`
  - Preserves even staggering across `slot_hash` values and preserves exact total `dt` (`0.20s` over 4 ticks of `0.05s`).

---

### Failure Group C — Forced Segment Spawn Blocked by Parked Motorcycle Clearance (1 failure)

6. **Phase 7.9 — `04 AI car yields to parked player motorcycle without moving it`** (`tests/test_phase7_stage9_integration.gd:106-119`)

- **Root Cause:** `test_04_player_bike_near_traffic_protected` places a parked `bike` at `Vector3(-140.0, 0.0, -1.9)` and calls `mgr.try_spawn_on_segment("seg_main_school_eb", "car", true)` (`force_ignore_player_dist = true`). Segment `seg_main_school_eb` starts at `[-144.0, 0.08, -1.9]`, which is `4.0m` from the parked bike. `TrafficManager.try_spawn_on_segment()` called `_collect_active_positions()`, which unconditionally appended `_player_motorcycle`'s position, causing `TrafficSpawnPolicy.is_valid_spawn_candidate()` to reject the spawn because `4.0m < MIN_SPAWN_VEHICLE_CLEARANCE_M (8.5m)`. As a result, `try_spawn_on_segment()` returned `""` and `v` was `null`.
- **Fix:** Parameterized `_collect_active_positions(include_player_motorcycle: bool = true)` in `scripts/traffic/traffic_manager.gd` and passed `not force_ignore_player_dist` from `try_spawn_on_segment()`. Normal gameplay spawns (`force_ignore_player_dist = false`) still respect the `8.5m` clearance from `_player_motorcycle`, while forced segment spawns (`force_ignore_player_dist = true`) can spawn on the segment and yield to the parked motorcycle via `TrafficPlayerAwareness`.

---

## 2. Production Files Modified

| File | Change |
|---|---|
| `scripts/traffic/junction_controller.gd` | `RESERVATION_TIMEOUT_SEC`: `8.0` → `16.0` |
| `scripts/traffic/traffic_lod_scheduler.gd` | `MEDIUM` stagger condition `== 0` → `== 1`; `FAR` stagger condition `== 0` → `== 3` |
| `scripts/traffic/traffic_manager.gd` | `_collect_active_positions(include_player_motorcycle: bool = true)` called with `not force_ignore_player_dist` |

No test files were modified; no test assertions were removed, disabled, or weakened.

---

## 3. Verification Status

| Check | Status | Notes |
|---|---|---|
| `git diff --check` | **PASS** | Clean diff, no whitespace or conflict markers |
| Static project validation (`tools/validate_project.py`) | **NOT RUN LOCALLY** | Python 3 runtime not installed in local Windows environment |
| Godot `4.3-stable` resource import | **NOT RUN LOCALLY** | Godot `4.3-stable` binary not installed in local Windows environment |
| GDScript compilation (`tests/verify_scripts.tscn`) | **NOT RUN LOCALLY** | Pending GitHub Actions CI run |
| Focused 6 failing tests | **NOT RUN LOCALLY** | Pending GitHub Actions CI run |
| Full 14-suite regression (`tests/run_tests.tscn`) | **NOT RUN LOCALLY** | Pending GitHub Actions CI run |

---

## 4. Remaining Limitations

- Local Windows environment does not have Godot `4.3-stable`, Android export templates, or Python 3 installed, so runtime verification of all 215 tests (`215 passed, 0 failed, 0 skipped`) must be confirmed via GitHub Actions on the pushed branch / PR.

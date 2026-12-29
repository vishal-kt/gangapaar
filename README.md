# Shuklaganj Streets (`gangapaar`)

**Version:** `0.7.5`  
**Engine:** Godot `4.3-stable` (Mobile renderer, strictly typed GDScript 2.0)  
**Target Platform:** Android (`arm64-v8a`), offline-first

An offline-first 3D open-world Android prototype set in fictionalized **Shuklaganj and Maswasi, Uttar Pradesh, India**, featuring chunked town streaming, Indian left-hand traffic, drivable commuter motorcycle physics, NPC schedules and interactions, and mobile-optimized rendering.

---

## Architecture & Core Invariants

- **Engine & Renderer:** Pinned to **Godot `4.3-stable`** with the **Mobile** renderer (`renderer/rendering_method="mobile"`).
- **Offline-First:** No network permissions (`permissions/internet=false`, `permissions/access_network_state=false`).
- **Autoloads (7):**
  1. `EventBus`
  2. `SettingsManager`
  3. `DataRegistry`
  4. `InputManager`
  5. `GameManager`
  6. `SaveManager`
  7. `AudioManager`
- **Persistence:** `SaveSchema` v2 (`scripts/save/save_schema.gd`).
- **Collision Layers / Masks:**
  - Player: `layer=2`, `mask=29`
  - Player Motorcycle: `layer=8`, `mask=21`
  - AI Traffic Vehicles: `layer=8`, `mask=1`

---

## What Has Been Built So Far

### Phases 1–6.5 — Core World, Town Systems & Player Motorcycle
- **Chunked World Streaming:** Deterministic chunk math, world streaming, and low-poly town layout (`data/locations/world_chunks.json`).
- **Player & Interactions:** Third-person character controller, `Interactable` (`interaction_priority`), and `InteractionDetector`.
- **Living Town Systems:** Pooled NPCs (`NpcController`) with daily schedules, dialogue/shop overlays, time-of-day lighting, and `SaveSchema` v2 save/load.
- **Mobile Controls & Graphics Tiers:** Touch/virtual controls and `low` / `medium` / `high` performance tiers (`MobileControlMath`).
- **Player Vehicle:** Drivable commuter motorcycle (`scenes/vehicles/motorcycle.tscn`) with mount/dismount, lean physics, and vehicle audio.

### Phase 7 — Living Traffic & Pedestrian Ecosystem
- **Road Network & Lane Rules:** Left-hand-traffic road segments, spawn/despawn ports, and vehicle-type lane restrictions (`data/locations/road_network.json`, `RoadNetwork`).
- **Pooled AI Traffic:** Reusable `TrafficPool` for `TrafficMotorcycle` and `TrafficCar` (`TrafficVehicleBase`) with zero `RigidBody3D` or per-frame raycasts.
- **Intersections & Signals:** Signalized Bazaar intersection (`junc_bazaar_central`) and priority-controlled Mohalla intersection (`junc_mohalla_cross`) managed by `JunctionController` with anti-deadlock reservations.
- **Pedestrian & Player Protection:** `PedestrianCrossingAdvisor` for NPC crossings and `TrafficPlayerAwareness` so AI traffic yields to the player on foot, riding, or parked motorcycle without moving it.
- **Distance-Based LOD Optimization:** `TrafficLodScheduler` (`NEAR` / `MEDIUM` / `FAR` buckets with hysteresis and staggered `dt` accumulation) and `TrafficAudioPool`.

### CI/CD, Static Validation & Runtime Fixes
- **Static & Headless Verification Pipeline:**
  - `tools/validate_project.py` — validates `project.godot`, `export_presets.cfg`, autoload DAG, collision masks, `SaveSchema` v2, `.tscn` integrity, `res://` paths, GDScript hygiene, and traffic/offline invariants.
  - `tests/verify_scripts.tscn` — compiles all 81 `.gd` scripts under `res://scripts/` and `res://tests/` with all 7 autoloads initialized.
  - `tests/run_tests.tscn` — runs all 14 automated test suites (**215 tests**) via `tests/test_suite_runner.gd`.
- **Recent Fixes (`fix/phase7-traffic-and-optimization-tests`):**
  - **`68296b9`:** Renamed `Interactable.priority` → `interaction_priority` to avoid colliding with Godot 4.3's native `Area3D.priority`, fixed test runner autoload bootstrap (`run_tests.tscn` / `verify_scripts.tscn`), and fixed test arity in `test_phase7_stage9_integration.gd`.
  - **`072d617`:** Fixed all 6 remaining Phase 7 runtime test failures (`JunctionController.RESERVATION_TIMEOUT_SEC` `8.0s` → `16.0s`, `TrafficLodScheduler` period-end `dt` flush for `MEDIUM`/`FAR`, and `TrafficManager._collect_active_positions()` respecting `force_ignore_player_dist`), achieving **215/215 passing tests** in CI (`Static Audit & Headless Tests`).
  - **`0073af9`:** Replaced the failing `android-actions/setup-android@v3` step in `.github/workflows/godot-android-ci.yml` with direct `ANDROID_HOME` / `cmdline-tools` setup and added full `aapt2` + `apksigner` APK validation.

---

## Repository Layout

```text
.github/workflows/   # GitHub Actions CI & Android ARM64 build workflow
assets/              # Project assets
data/                # JSON game data (road_network.json, world_chunks.json, NPCs, shops)
docs/                # Phase reports, architecture docs, and CI fix reports
scenes/              # Godot scenes (.tscn) for world, player, vehicles, NPCs, traffic, UI
scripts/             # Strictly typed GDScript 2.0 modules
tests/               # 14 automated test suites (215 tests) + headless runners
tools/               # Python static project validator (validate_project.py)
project.godot        # Godot 4.3-stable project configuration
export_presets.cfg   # Android ARM64 export preset
```

---

## Running Validation & Tests Locally

Requires **Python 3.11+** and **Godot `4.3-stable`**:

```bash
# 1. Static project audit
python3 tools/validate_project.py --report build/ci/static_validation_report.md

# 2. Headless resource import
godot --headless --import --quit

# 3. Compile-check all scripts with autoloads
godot --headless --path . res://tests/verify_scripts.tscn

# 4. Run all 14 test suites (215 tests)
godot --headless --path . res://tests/run_tests.tscn
```

## Exporting the Android ARM64 Debug APK

With **Godot `4.3-stable` export templates**, **JDK 17**, and **Android SDK** (`platform-tools`, `platforms;android-34`, `build-tools;34.0.0`) configured:

```bash
godot --headless --import --quit
godot --headless --export-debug "Android" build/demo/shuklaganj_streets_demo_arm64.apk
```

On GitHub Actions, the **`Shuklaganj-Streets-Android-ARM64`** artifact is uploaded by `.github/workflows/godot-android-ci.yml` after all static, compilation, and test checks pass.

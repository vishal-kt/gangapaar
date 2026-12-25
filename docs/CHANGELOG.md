# Changelog — Shuklaganj Streets

All notable changes to the Godot 4.3-stable project plan, architecture, and implementation phases are recorded here.

## [0.2.0] — Phase 1: Core Foundation & Greybox Mobile Controls (2026-12-25)

### Added
- `project.godot` pinned to **Godot 4.3-stable** (`Mobile` renderer, `sensor_landscape`, 1280×720 `canvas_items`/`expand`, 8 physics layers, ETC2/ASTC VRAM compression, desktop debug bindings).
- `export_presets.cfg` starter offline ARM64 Android preset (`permissions/internet=false`).
- Autoload singletons: `EventBus`, `SettingsManager`, `InputManager`, `GameManager`.
- `PlayerController` (`scripts/player/player_controller.gd`) + `scenes/player/player.tscn` with camera-relative walk/run/sprint, jump, coyote time, jump buffer, ground detection, and FSM.
- `ThirdPersonCamera` (`scripts/camera/third_person_camera.gd`) + `scenes/player/camera_rig.tscn` with `SpringArm3D` collision on `camera_blocker` layer 7.
- Multi-touch `VirtualJoystick`, `TouchCameraZone` (with button exclusion + desktop RMB drag), and `HudController` with `Jump`, `Sprint`, `Interact`, safe-area inset handling, Low/Medium graphics tier toggle, and toggleable telemetry readout.
- Greybox test world (`scenes/world/phase1_greybox.tscn`) with 96 m × 96 m ground, road strip, camera-collision wall, narrow alley, slope ramp, jump steps, and corner scale pillars.
- `docs/PHASE_1_REPORT.md` detailing file inventory, run/export steps, manual QA checklist, known issues, and honest testing/screenshot limitations.

### Status
- Phase 1 code authored; awaiting user verification in Godot 4.3-stable & on a physical Android device before starting Phase 2.

## [0.1.0] — Pre-Phase 1 Architecture Baseline (2026-12-25)

### Added
- Created `docs/ARCHITECTURE.md` defining the Godot 4.x offline-first technical architecture, schemas, performance budgets, and phased roadmap.
- Updated project metadata name to `Shuklaganj Streets`.

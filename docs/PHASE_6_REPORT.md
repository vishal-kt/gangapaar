# Phase 6 Implementation Report — Vehicles & Transportation
**Project:** Shuklaganj Streets  
**Engine:** Godot `4.3-stable` | **Renderer:** Mobile | **Language:** Strictly typed GDScript 2.0  
**Scope:** First single drivable unbranded Indian commuter motorcycle (`motorcycle_01`)  
**Status:** **Implementation-complete, static-audited (`0 ERRORS, 0 WARNINGS`), runtime-testing-pending.**

---

## 1. Summary of Changes

Implemented the first drivable commuter motorcycle without altering Phase 1–5 foundations or introducing Phase 7 scope (no cars, buses, traffic, dealerships, fuel, customization, racing, or multiplayer).

### New Files
- `scripts/vehicles/vehicle_math.gd` — Pure `RefCounted` kinematics, speed clamps (`45 km/h` forward / `8 km/h` reverse), steering authority curve, `±15°` visual lean, dismount speed gate & candidate priority selector, engine pitch & FOV delta math, and chunk-unload freeze predicate.
- `scripts/vehicles/vehicle_data.gd` — Typed `Resource` holding motorcycle tuning and relative camera deltas.
- `scripts/vehicles/motorcycle_controller.gd` — `CharacterBody3D` arcade controller (`layer 8`, `mask 21`) with visual lean separation on `VisualPivot`, wheel spin, safe mounting/dismounting, chunk residency tracking, and save/load serialization.
- `scripts/vehicles/vehicle_interaction.gd` — Thin adapter wiring child `Interactable(VEHICLE)` to `MotorcycleController.try_mount()`.
- `scripts/vehicles/vehicle_audio_controller.gd` — Lightweight looping engine player on the shared `AudioManager` `SFX` bus with pause/focus/menu suspension and mount/dismount/brake cues.
- `scenes/vehicles/motorcycle.tscn` — Low-poly unbranded commuter motorcycle with `VisualPivot`, wheels, `SeatAnchor`, `DismountLeft`/`DismountRight`/`DismountRear`, `Interactable`, `VehicleInteraction`, and `VehicleAudioController`.
- `scripts/ui/vehicle_hud_ui.gd` & `scenes/ui/vehicle_hud.tscn` — Multi-touch safe landscape riding HUD (`<`, `>`, `GAS`, `BRAKE`, `EXIT`, `km/h` readout) that auto-resets on pause/focus-out/visibility change and registers buttons with `TouchCameraZone`.
- `tests/test_phase6_vehicles.gd` — 24 headless tests covering math, dismount safety, chunk freeze guard, audio synthesis, v0/v1→v2 migration ownership separation, coordinate sanitization, slot isolation, and future v3 protection.

### Modified Files
- `scripts/managers/event_bus.gd` — Added `vehicle_mounted`, `vehicle_dismounted`, `vehicle_speed_updated`.
- `scripts/managers/game_manager.gd` — Added `GameState.RIDING`, `_state_before_pause`, and `resume_from_pause()`; updated `toggle_pause()` and `set_state()`.
- `scripts/managers/input_manager.gd` — Added vehicle throttle, brake, steer, dismount buffer, desktop keyboard fallbacks, and reset inside `clear_transient_inputs()`.
- `scripts/audio/procedural_sfx.gd` & `scripts/managers/audio_manager.gd` — Added `engine_idle` (`LOOP_FORWARD`), `vehicle_mount`, `vehicle_dismount`, `vehicle_brake`, and `get_stream()`.
- `scripts/ui/touch_camera_zone.gd` — Allowed `RIDING` look input and added `register_excluded_control()` / `unregister_excluded_control()`.
- `scripts/camera/third_person_camera.gd` — Added smooth reversible relative arm/height/FOV deltas and gentle follow-yaw when riding while preserving user `SettingsManager` sensitivity/pitch/far-clip and single Y-invert.
- `scripts/ui/hud_controller.gd` & `scenes/ui/game_hud.tscn` — Kept top bar/toast visible in `RIDING` while hiding `VirtualJoystick` and `RightButtons`; fixed prompt truncation so `"Ride Motorcycle"` displays `"RIDE"`.
- `scripts/ui/save_menu_ui.gd` — Allowed pausing from `RIDING` and updated both Resume paths (`_on_pause_menu_requested` and Resume button) to call `GameManager.resume_from_pause()`.
- `scripts/save/save_schema.gd` — Bumped `SAVE_VERSION = 2` with additive `vehicles` section (`exists`, `available`, `owned`, `position`, `rotation_y`, `chunk`), safe `v1 -> v2` migration (`owned = false`), validation, and `sanitize_vehicle_position()`.
- `scripts/save/save_coordinator.gd` — Wired `motorcycle_path`, enabled session clock/autosave/lifecycle save during `RIDING`, saved safe parked player position when riding, reset bike on new game, and always restored parked/on-foot on load.
- `scenes/player/player.tscn` — Updated `collision_mask` from `21` to `29` (`1 | 4 | 8 | 16`).
- `scenes/boot/main_world.tscn` — Added persistent `Vehicles/Motorcycle` at `(-8, 0.2, 6)` and `UILayer/VehicleHUD` wired to `../GameHUD/TouchCameraZone`; bumped `load_steps=20`.
- `project.godot` — Bumped `config/version="0.6.0"`.
- `tests/test_phase4_save.gd` — Updated line 253 legacy migration assertion from literal `1` to `_SaveSchema.SAVE_VERSION` (`2`, strict equality preserved).
- `tests/run_tests.gd` — Registered `TestPhase6Vehicles` (**97 total checks**: 5 + 12 + 32 + 24 + 24).
- `docs/ARCHITECTURE.md`, `docs/CHANGELOG.md` — Updated to v0.7.0.

---

## 2. Verification of Required Stage 1 Corrections

1. **Save migration & ownership separation:** `exists`, `available`, and `owned` are stored and validated separately. New games initialize `motorcycle_01` as `(exists=true, available=true, owned=true)`. Older `v0`/`v1` saves migrate to `v2` with `(exists=true, available=true, owned=false)` — ownership is never invented and existing progress is preserved.
2. **Pause and resume audit:** All pause/resume paths (`toggle_pause`, `HudController` pause button, `SaveMenuUI._on_pause_menu_requested`, Resume button, `ui_cancel`/Back, and `MAIN_MENU` exit) reset vehicle inputs, suspend `engine_idle`, keep player attached when pausing while riding, keep walking controls hidden/disabled, and resume back into `RIDING`.
3. **Camera settings preservation:** `ThirdPersonCamera` anchors deltas to its own base `default_arm_length`, `follow_offset`, and `fov`, never overrides `SettingsManager` sensitivity/pitch/far-clip, and keeps single Y-invert in `InputManager`.
4. **Dismount safety:** Checks speed gate (`<= 2.5 m/s`), finite/world/loaded-chunk bounds, downward `world_static` ground ray (`normal.y >= 0.65`), and capsule overlap against `world_static | npc | vehicle | props_dynamic` (`29`) across `DismountLeft`, `DismountRight`, and `DismountRear`. Rejects with `"Cannot dismount here."` if unsafe.
5. **Chunk lifecycle:** Persistent single instance under `MainWorld/Vehicles/Motorcycle` (never inside `chunk_0_0.tscn`). Never freezes/hides/unloads while occupied; freezes/hides safely when parked in an unloading chunk and restores on reload with zero duplicates.
6. **Save/load correctness:** Supports saving while parked, saving/autosaving/lifecycle-saving while riding (persisting a safe parked player offset), loading a riding save (always restores player on foot in `PLAYING` with bike parked), migrating v0/v1 saves safely, resetting on new game, and isolating slots when switching.
7. **Automated tests:** All 73 prior checks preserved; 24 new Phase 6 checks added (**97 total**).

---

## 3. Execution Status & Remaining Pending Tests

- **Executed in this container:**
  - Python static audit (`.gd` bracket/path/DAG/signal balance, `.tscn` `load_steps` & 2-pass `NodePath` resolution, JSON validity, offline policy, Phase 6 invariants): **0 ERRORS, 0 WARNINGS**.
  - Pure Python mirror check of speed/reverse clamping math: **PASS** (`12.5 m/s` forward, `-2.22 m/s` reverse).
- **PENDING (Godot 4.3-stable CLI and Android device/emulator unavailable here):**
  - Execution of `godot --headless -s res://tests/run_tests.gd` (all 97 checks).
  - Live 3D riding physics, lean feel, collision sliding, and dismount clearance testing in Godot 4.3-stable.
  - Multi-touch ergonomics, audio balance, pause/resume on Android hardware, and ~4 GB RAM performance profiling.

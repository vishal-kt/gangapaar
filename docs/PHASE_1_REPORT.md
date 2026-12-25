# Phase 1 Completion Report — Shuklaganj Streets

- **Pinned Engine Version:** **Godot 4.3-stable** (do not silently upgrade; `config_version=5`, `Mobile` renderer)
- **Phase Scope:** Core project configuration, autoload managers, `EventBus`, third-person `CharacterBody3D`, `SpringArm3D` camera, greybox collision test environment, landscape multi-touch joystick, touch-drag camera, jump/sprint/interact buttons.
- **Explicitly Excluded (per Phase 1 rules):** NPCs, missions, vehicles, detailed buildings, save slots, and chunk streaming.

> **Verification Honesty Note:** This cloud workspace does **not** have Godot Engine or a physical Android device/emulator installed, so Phase 1 files were **statically authored and cross-checked for Godot 4.3 syntax, `NodePath`s, physics bitmasks, and dependency cleanliness**, NOT executed at runtime. You must run the manual test checklist in Godot 4.3-stable and on a physical Android phone before approving Phase 2.

---

## 1. Complete List of Files Created / Modified

### Created (Godot 4.3-stable Project Root)
1. `/project.godot` — Pinned Godot 4.3-stable config, Mobile renderer, `sensor_landscape`, 1280×720 `canvas_items`/`expand`, 8 named physics layers, autoloads, ETC2/ASTC import, desktop debug input bindings.
2. `/export_presets.cfg` — Starter offline ARM64 Android preset (`permissions/internet=false`, `permissions/access_network_state=false`, excludes AI Studio template wrapper files & docs, no keystore secrets).
3. `/scripts/managers/event_bus.gd` — Zero-dependency typed signal hub.
4. `/scripts/managers/settings_manager.gd` — Local `user://settings.cfg` persistence & Low/Medium graphics tier applier (`0.75×` / `0.9×` 3D scale, shadow atlas `512` / `1024`).
5. `/scripts/managers/input_manager.gd` — Unified multi-touch + desktop keyboard input state.
6. `/scripts/managers/game_manager.gd` — Top-level state machine, `TARGET_GODOT_VERSION`, `CHUNK_SIZE_METERS = 96.0`, keep-screen-on, safe-area helper.
7. `/scripts/player/player_controller.gd` — Strictly typed `CharacterBody3D` FSM (`IDLE`, `WALK`, `RUN`, `JUMP`, `FALL`), camera-relative movement, coyote time, jump buffer, slope snapping.
8. `/scripts/camera/third_person_camera.gd` — Smooth follow rig, touch-drag yaw/pitch, pitch clamp, `SpringArm3D` collision avoidance excluding player capsule.
9. `/scripts/ui/virtual_joystick.gd` — Multi-touch safe left joystick with global `touch_index` tracking, deadzone remapping, adjustable scale/opacity, optional floating origin.
10. `/scripts/ui/touch_camera_zone.gd` — Right-side multi-touch drag area ignoring left joystick fingers & excluded right-side buttons, plus RMB drag for desktop editor testing.
11. `/scripts/ui/hud_controller.gd` — Wires `Jump`, `Sprint`, `Interact`, graphics tier toggle, safe-area notch margins, and toggleable debug readout.
12. `/scenes/player/player.tscn` — Greybox capsule player (`r=0.35`, `h=1.75`) with yellow facing visor.
13. `/scenes/player/camera_rig.tscn` — `CameraRig` → `PitchPivot` → `SpringArm3D` (mask `64`, layer 7 `camera_blocker`) → `Camera3D`.
14. `/scenes/ui/components/virtual_joystick.tscn` — Rounded thumb-friendly joystick base & knob.
15. `/scenes/ui/game_hud.tscn` — Landscape HUD with joystick, camera drag zone, `Interact`/`Sprint`/`Jump` buttons, safe margins, debug HUD.
16. `/scenes/world/phase1_greybox.tscn` — `96 m × 96 m` test yard with road strip, tall camera-collision wall, narrow alley, slope ramp, 3 jump steps, and 4 corner scale pillars.
17. `/scenes/boot/main_world.tscn` — Main entry scene assembling greybox world, `Player`, `CameraRig`, and `GameHUD`.
18. `/docs/PHASE_1_REPORT.md` — This report.

### Modified
1. `/docs/ARCHITECTURE.md` — Locked exact version `Godot 4.3-stable`, documented expandable chunk policy & verification gates.
2. `/docs/CHANGELOG.md` — Added `[0.2.0]` Phase 1 milestone entry.

---

## 2. Opening & Running Instructions (Godot 4.3-stable)

1. Export/download this project folder onto your computer.
2. Install **Godot Engine 4.3-stable** (standard GDScript build, **not** .NET).
3. Open Godot Project Manager → **Import** → select **`project.godot`** at the folder root → **Import & Edit**.
4. Wait ~10–20 seconds for Godot to scan scripts and register autoloads. Check the **Output** and **Debugger → Errors** panels — confirm zero parser errors.
5. Press **F5** (or click the Play button) to run `res://scenes/boot/main_world.tscn`.
6. **Desktop test controls:**
   - `W / A / S / D` or Arrow keys: Move (camera-relative)
   - `Shift`: Sprint
   - `Space`: Jump
   - `E`: Interact (flashes `NO TARGET` in Phase 1 to verify signal wiring)
   - **Right Mouse Button + Drag**: Rotate camera
   - `F3`: Toggle top-left telemetry HUD

---

## 3. Android Export Instructions (Godot 4.3-stable)

1. In Godot: **Editor → Manage Export Templates…** → download/install templates matching **4.3.stable**.
2. Install **OpenJDK 17** and **Android SDK** (Build-Tools, Platform-Tools, Command-line Tools, NDK matching Godot 4.3 docs).
3. In Godot: **Editor → Editor Settings → Export → Android**:
   - Set **Java SDK Path** and **Android SDK Path**.
   - Generate a local debug keystore (or point to Godot's auto-generated `debug.keystore`). Do **not** commit keystores into git.
4. Go to **Project → Export…** → select the pre-configured **Android** preset.
5. Confirm:
   - **Architecture:** `arm64-v8a` enabled
   - **Permissions:** `INTERNET` and `ACCESS_NETWORK_STATE` remain **unchecked**
   - **Screen Orientation:** Landscape (`sensor_landscape` in Project Settings)
6. Click **Export Project…** → save as `shuklaganj_phase1_debug.apk` → install on your Android phone via USB (`adb install -r shuklaganj_phase1_debug.apk`) or file transfer.
   *(Tip: Enable **Remote Debug / One-Click Deploy** in Godot to test directly over USB and watch real-time Profiler graphs.)*

---

## 4. Manual Testing Checklist

Run every check on **desktop** first, then on a **physical Android device** (ideally both a 6–8 GB mid-range phone and a 4 GB phone if available):

- [ ] **Boot & Orientation:** App opens straight into landscape (rotates 180° cleanly when flipped; never switches to portrait).
- [ ] **No Network Dependency:** Airplane mode enabled → app launches and runs identically with zero errors.
- [ ] **Multi-Touch Simultaneous Input:** Hold left joystick to walk/run AND simultaneously drag the right side to orbit the camera AND tap `Jump` with a second right-hand finger. Confirm `Touches:` counter shows `2–3` and joystick never drops.
- [ ] **Joystick Slide-Out:** Push joystick thumb outside the visible ring while walking → player keeps moving smoothly in that clamped direction; release → stops cleanly.
- [ ] **Touch-Button Isolation:** Drag starting on `Jump`, `Sprint`, `Interact`, `GFX`, or `HUD` buttons does **not** snap/rotate the camera.
- [ ] **Camera-Relative Movement:** Rotate camera 90° and 180° → joystick up always pushes the player away from the camera, visor rotates smoothly toward travel direction.
- [ ] **Sprint & Jump Feel:** `Sprint` visibly accelerates movement (`State: RUN`); `Jump` works on flat ground, ramp, and steps (`JUMP` → `FALL` → `IDLE`); brief jump press right after stepping off a step still fires (coyote time).
- [ ] **Interact Wiring:** Tapping `INTERACT` flashes `NO TARGET` for ~0.8 s (proves `InputManager` → `EventBus` → `HUD` round-trip before Phase 3 adds interactables).
- [ ] **Slope & Collision:** Walk up and down the green ramp smoothly without bouncing or snagging; climb/jump across the 3 grey steps; confirm player cannot pass through walls or corner pillars.
- [ ] **Camera Collision Avoidance:** Walk backwards against `CameraTestWallNorth` and walk down the narrow alley between `AlleyWallLeft` & `AlleyWallRight` → camera smoothly pulls forward and never clips behind the wall face.
- [ ] **Graphics Tier Toggle:** Tap `GFX: LOW` → `GFX: MEDIUM` → verify viewport sharpness/shadow sharpness changes without crash; kill & relaunch app → preference persists (`user://settings.cfg`).
- [ ] **Safe Area / Cutout:** Verify joystick, top readout, and right buttons sit comfortably clear of camera hole-punch / curved edges / gesture bar.
- [ ] **Pause/Background Resilience:** Press Android Home, switch apps for 10 seconds, return → scene resumes cleanly without stuck movement or frozen camera.

---

## 5. Known Issues & Limitations (Phase 1)

1. **No In-App Pause / Sensitivity Sliders Yet:** `SettingsManager` already persists `camera_sensitivity`, `invert_y`, `joystick_scale`, `button_scale`, `control_opacity`, and `sprint_toggle_mode`, but the UI settings menu is scheduled for **Phase 5**.
2. **Sprint Button Is Hold-Only by Default:** `sprint_toggle_mode` works in `InputManager` (`true`), though users cannot toggle it visually until Phase 5 Settings UI.
3. **Interact Button Placeholder Feedback:** Because no `Interactable` world objects exist until **Phase 3**, tapping `INTERACT` confirms wiring with a temporary `NO TARGET` label.
4. **Placeholder Primitive Visuals & No Animations:** Player is a capsule + visor with no skeletal rig or footsteps yet (audio & animations arrive in later phases).
5. **No Virtual Joystick Floating Toggle UI Yet:** `VirtualJoystick.floating_origin` is exposed in Inspector if you want to test fixed vs floating immediately on device.
6. **Single Greybox Chunk Only:** No chunk loader, `NavigationRegion3D`, NPCs, vehicles, or save slots yet (per Phase 1 scope).
7. **Not Yet Runtime-Verified in Godot:** Must be opened and verified by you in Godot 4.3-stable before Phase 2.

---

## 6. Performance Observations

- **Measured Data:** None yet — cannot run Godot Mobile renderer or Android hardware profiling inside this cloud workspace.
- **Static Expectations (to validate on device):**
  - Greybox scene uses **1 directional shadow-casting light**, **no transparency overdraw**, **~14 static boxes**, **~12–20 draw calls**, and **< 1k triangles** — far beneath the Low-tier budget (`≤ 120` draw calls, `≤ 90k` tris).
  - Record these real numbers from the top-left HUD (`FPS`, `Draws`) + Godot **Debugger → Monitors** on your test phone for both **LOW** (`0.75×` scale) and **MEDIUM** (`0.9×` scale), plus Android RAM (`adb shell dumpsys meminfo com.shuklaganjstreets.prototype` if using USB).

---

## 7. Screenshots / Recording

Because this environment has no Godot runtime or Android device, **I cannot generate genuine screenshots or recordings of the running prototype** (and will not fabricate mockups). Once you run Phase 1 on your PC and/or Android phone, please share:
1. A screenshot of the **landscape mobile HUD** (joystick + right buttons + debug readout visible).
2. A screenshot showing **camera collision inside the narrow alley** or next to the north wall.
3. A short screen recording (10–20 s) showing **simultaneous movement + camera drag + jumping** and your **observed FPS / draw-call readout**.

Once you confirm Phase 1 passes (or report any bugs/tweaks you want fixed), we will proceed cleanly to **Phase 2** (expandable chunk streaming + NavigationRegion3D boundary stitching test scene + Shuklaganj/Maswasi greybox landmarks).

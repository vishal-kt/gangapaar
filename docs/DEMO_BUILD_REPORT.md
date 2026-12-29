# Client-Ready Demo Build Report — Shuklaganj Streets

**Build Identifier:** `0.7.5-demo` (`version/code=4`, `project.godot` `config/version="0.7.5"`)  
**Engine:** Godot `4.3-stable` (`Mobile` renderer, 100% offline, Android landscape `sensor_landscape`)  
**Date:** 2026-12-29  
**APK Status:** **BLOCKED / NOT EXPORTED** (Godot `4.3-stable` CLI and `4.3` Android export templates are not installed in this build environment)

---

## 1. Demo Scope & What Is Included

This demo packages the completed Phases 1–7.5 playable offline prototype:
- **Entry flow:** Opens on `MainWorld` in `MAIN_MENU` (`New Game`, `Continue`, `Load Game`, `Settings`) with AI traffic and world clock paused.
- **Clean client presentation:** Debug telemetry overlay (`DebugPanel`) now defaults to **OFF** on fresh installs and Settings Reset, with an accessible toggle (`HUD: OFF` / Settings → System → Debug HUD) retained for QA/FPS inspection.
- **Playable open town (`3×3` chunks, `96×96 m` each):** Shuklaganj Bazaar, School road, Gokul Baba Temple corridor, Mohalla residential lanes, and surrounding fields with threaded chunk streaming.
- **On-foot & motorcycle traversal:** Mobile virtual joystick, drag camera, jump/sprint/interact buttons, plus the parked starter commuter motorcycle at `(-8, 0.2, 6)` with riding, steering, braking, lean, and safe dismount.
- **Offline NPCs, dialogue & shops:** Pooled residents/shopkeepers with schedules, dialogue panel, and shop UI backed by `SaveSchema` v2 (`user://saves`, atomic writes + `.bak` recovery, `3` slots).
- **Living town traffic ecosystem (Phase 7):** Indian left-hand traffic (`LOW=3 / MEDIUM=6 / HIGH=10`), Bazaar 4-way signalized intersection (`junc_bazaar_central`), Mohalla priority intersection (`junc_mohalla_cross`), staggered pedestrian crossing awareness, player & parked-bike stopping protection, distance LOD, and bounded 2-voice pooled procedural SFX.
- **Mobile settings & offline audio:** `LOW` / `MEDIUM` / `HIGH` graphics presets, FPS cap (`30`/`60`), control scale/opacity/layout, Master/SFX/Ambient/UI volumes, and procedural WAV audio bank (`0` network calls).

---

## 2. Export Configuration (`export_presets.cfg`)

| Setting | Value |
|---|---|
| Preset | `Android` (`preset.0`) |
| Output Path | `build/demo/shuklaganj_streets_demo_arm64.apk` |
| Package Name | `com.shuklaganjstreets.prototype` |
| Display Name | `Shuklaganj Streets` |
| Version | `version/code=4`, `version/name="0.7.5-demo"` |
| Architecture | `arm64-v8a=true` (`armeabi-v7a`, `x86`, `x86_64` all `false`) |
| Offline Permissions | `permissions/internet=false`, `permissions/access_network_state=false` |
| Signing | `package/signed=true` (uses local Godot debug keystore unless a release keystore is configured locally; no keystore committed to repo) |
| Launcher Icons | **Unset** (`launcher_icons/*=""` — known demo limitation; Godot default icon will appear until custom icons are provided) |
| Excluded Folders | `app/*,gradle/*,docs/*,tests/*,build.gradle.kts,settings.gradle.kts,gradle.properties,metadata.json,*.md,.env*` |

---

## 3. Why No APK Was Exported Here (Exact Blocker)
1. **Godot `4.3-stable` CLI** is not installed (`NO_GODOT`).
2. **Godot `4.3` Android export templates** are not installed (`/home/appuser/.local/share/godot/export_templates` missing).
3. **No Android device** is attached (`adb devices` returned empty).

No placeholder or fake APK was created. No checksum or APK size is claimed.

---

## 4. Exact Steps to Export, Checksum & Install Locally

On a machine with **Godot `4.3-stable`**, **Godot `4.3-stable` Android export templates**, and **Android SDK / OpenJDK 17** installed:

```bash
# 1. Verify headless tests pass before exporting
godot --headless -s res://tests/run_tests.gd

# 2. Ensure output folder exists
mkdir -p build/demo

# 3. Export ARM64-v8a debug-signed demo APK using the existing preset
godot --headless --export-debug "Android" build/demo/shuklaganj_streets_demo_arm64.apk

# 4. Record real file size and SHA-256 checksum
ls -lh build/demo/shuklaganj_streets_demo_arm64.apk
sha256sum build/demo/shuklaganj_streets_demo_arm64.apk

# 5. Install on an attached ARM64 Android phone (USB debugging enabled)
adb devices
adb install -r build/demo/shuklaganj_streets_demo_arm64.apk
```

*(Alternatively, copy `build/demo/shuklaganj_streets_demo_arm64.apk` to the phone and sideload directly after allowing "Install unknown apps".)*

---

## 5. Known Demo Limitations & Unverified Items
- **Headless test run (215 checks):** `BLOCKED / NOT TESTED` — run step 1 above on Godot `4.3-stable`.
- **Live gameplay walkthrough (15 flows):** `BLOCKED / NOT TESTED` — see `docs/PHASE_7_5_STABILIZATION_REPORT.md` §6.
- **On-device FPS / RAM / draw calls / thermals:** `BLOCKED / NOT TESTED` — profile on a ~4 GB RAM ARM64 Android phone across `LOW`, `MEDIUM`, and `HIGH` tiers (`TrafficManager.get_perf_snapshot()` and HUD toggle `"HUD: OFF" → "HUD: ON"`).
- **Art & audio fidelity:** Prototype uses procedural greybox/triplanar materials and procedural 16-bit mono WAV SFX (no Blender `.glb` assets, OGG ambient tracks, or vehicle horn/brake SFX yet).
- **Custom launcher icon:** Not yet wired in `export_presets.cfg`.
- **No mission engine / town map overlay yet:** See `docs/PHASE_8_PROPOSAL.md` for next-phase options awaiting owner approval.

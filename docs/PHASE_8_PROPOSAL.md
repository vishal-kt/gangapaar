# Phase 8 — Roadmap Ambiguity & Scoped Proposal (Awaiting Approval)

**Project:** Shuklaganj Streets  
**Engine:** Godot `4.3-stable` (LOCKED, `Mobile` renderer, 100% offline, `SaveSchema` v2)  
**Date:** 2026-12-29  
**Status:** **PROPOSAL ONLY — NO PHASE 8 CODE IMPLEMENTED**

---

## 1. Roadmap Discrepancy Found on Disk

`docs/ARCHITECTURE.md` §10 (written at Phase 0) is **out of sync** with what has actually been implemented across Phases 1–7:

| Feature / Milestone | `docs/ARCHITECTURE.md` §10 Plan | Actual Repository Status |
|---|---|---|
| Core Sandbox & Touch Controls | Phase 1 | **Implemented** |
| 3×3 Chunk World & Blockout | Phase 2 | **Implemented** |
| Interaction, NPCs & Dialogue | Phase 3 | **Implemented** |
| Save/Load (`SaveSchema` v2) | Phase 4 | **Implemented** |
| **Mission Engine (`MissionManager`, 3 starter missions, beacons)** | Phase 4 | **NOT IMPLEMENTED** |
| Mobile UI, Settings & Audio | Phase 5 | **Implemented** |
| **Town Map Overlay (`map_overlay.tscn`)** | Phase 5 | **NOT IMPLEMENTED** |
| Starter Motorcycle & Riding | Phase 6 | **Implemented** |
| **Blender `.glb` 3D Asset & OGG Audio Pass** | Phase 7 | **NOT IMPLEMENTED** (still greybox/procedural) |
| **Custom Android Launcher Icons** | Phase 5 / 9 | **NOT IMPLEMENTED** |
| **Living Town & Traffic Ecosystem** | Phase 8 | **Implemented EARLY in Phase 7** (`motorcycle` + `car` AI, Bazaar signal, Mohalla yield, pedestrian crossing awareness) |
| **5×5 Chunk World Expansion & Auto-Rickshaw Traffic** | Phase 8 | **NOT IMPLEMENTED** |
| **Android Profiling, QA & Release Prep** | Phase 9 | **Partially prepped** (`PHASE_7_5_STABILIZATION_REPORT.md`, `DEMO_BUILD_REPORT.md`; real Godot & device testing pending) |

Because the roadmap does not cleanly define a single unambiguous next Phase 8, **Phase 8 implementation is paused** pending owner selection below.

---

## 2. Proposed Options for Phase 8

### Option A — Gameplay Loop: Mission Engine + 3 Starter Missions + Town Map Overlay *(Recommended for Client Demos)*
- **Goal:** Give players clear objectives and replayable structure (starting with the documented *Bholenath Sweets → Ganga Raam Dhaba* delivery flow in `docs/ARCHITECTURE.md` §11).
- **Scope:**
  - Data-driven `data/missions/missions.json` + zero-autoload `MissionLogic` + `MissionManager` under `GameplaySystems` (no new autoloads).
  - 3 offline starter missions: Jalebi delivery (Bazaar), Temple visit exploration (`(1, 0)`), and Mohalla check-in.
  - Pooled 3D objective beacon (`mission_marker_pool.tscn`) + minimal active-objective label on HUD.
  - Lightweight 2D `map_overlay.tscn` rendered from existing `landmarks.json` + `world_chunks.json` + `road_network.json`.
  - **Save compatibility:** Store mission progress in existing `SaveSchema` v2 `world.flags` (zero schema bump required).
- **Risks / Trade-offs:** Higher script/UI surface than polish pass; requires thorough save/load/reset regression tests.
- **Test Plan:** Headless unit tests for mission state machine, reward idempotency, objective persistence in `world.flags`, and invalid mission JSON rejection.

### Option B — Visual Identity & Audio Polish Pass + Custom Launcher Icons
- **Goal:** Upgrade client-demo visual appeal and unmistakable small-town UP identity without adding new gameplay systems.
- **Scope:**
  - Custom adaptive Android launcher icons wired into `export_presets.cfg`.
  - Replace key greybox landmarks (Dhaba, Kirana, Sweets, Temple) with optimized shared-material low-poly assets (staying within draw-call and VRAM budgets).
  - Offline procedural/OGG audio upgrades: add `horn_short` and `vehicle_brake` layers to `TrafficAudioPool`, plus subtle ambient market bed.
  - Bazaar zebra-crossing flat decal visuals matching `road_network.json` crossings.
- **Risks / Trade-offs:** External `.glb`/OGG art production requires Blender/audio authoring outside GDScript; visual quality can only be confirmed in Godot/on-device.
- **Test Plan:** Asset budget audit (triangles/materials/draw calls), `export_presets.cfg` icon path check, audio voice cap regression tests.

### Option C — Traffic & World Expansion (Auto-Rickshaw + 5×5 Chunks)
- **Goal:** Expand the Phase 7 living town ecosystem horizontally.
- **Scope:**
  - Expand `road_network.json` and `world_chunks.json` from `3×3` to `5×5` chunks (16 new greybox chunks).
  - Add pooled unbranded AI auto-rickshaw vehicle variant under `TrafficManager`.
  - Add traffic activity tracker hooks (safe crossing, signal cycle observation, road ride) backed by `world.flags`.
- **Risks / Trade-offs:** Highest memory/RAM risk on ~4 GB Android devices before real Phase 7.5 baseline FPS profiling has even been measured!
- **Test Plan:** Road network connectivity audit across 25 chunks, tier cap enforcement, long-duration NaN/pool tests.

---

## 3. Recommended Sequencing
1. **First (Prerequisite Gate):** Execute `godot --headless -s res://tests/run_tests.gd`, run the 15-flow walkthrough, and export/profile the `0.7.5-demo` ARM64 APK on a real ~4 GB Android device.
2. **Then Approve Phase 8:** Pick **Option A** (gameplay loop), **Option B** (visual/audio polish), or **Option C** (expansion) — or a phased A → B → C order.

---

## 4. Approval Needed
Reply with your preferred Phase 8 choice (**A**, **B**, **C**, or custom scope) and confirm whether to keep `SaveSchema` strictly at `v2` (`world.flags` storage) before any Phase 8 code is written.

# Phase 7 — Stage 6 Report: Pedestrian Traffic Awareness

**Date:** 2026-12-28 | **Engine:** Godot 4.3-stable (LOCKED, Mobile renderer)

## Summary
Added `PedestrianCrossingAdvisor` wrapping the 4 Stage 2 crossing metadata entries with zero per-frame raycasts and a `6.0 s` deadlock guard. Integrated staggered crossing checks cleanly into existing `NpcController` (without replacing `NpcState`, schedules, dialogue, shopkeepers, or `npc_pedestrian_raju`), wired optional `traffic_manager_path` on `NpcSpawner`, and ensured full reset inside `deactivate_to_pool()`.

## Files Added / Modified
- Added: `scripts/traffic/pedestrian_crossing_advisor.gd`, `tests/test_phase7_stage6_pedestrians.gd` (12 checks), `docs/PEDESTRIAN_TRAFFIC.md`, `docs/PHASE_7_STAGE_6_REPORT.md`
- Modified: `scripts/npcs/npc_controller.gd`, `scripts/npcs/npc_spawner.gd`, `scenes/boot/main_world.tscn`

## Verification Status
- **Static Audit:** Executed at end of Stage 9 pipeline (full repo pass).
- **Godot 4.3-stable CLI / APK / On-Device:** **BLOCKED / NOT TESTED** (`NO_GODOT_CLI`).

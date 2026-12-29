# Traffic Manager & Chunk Integration — Shuklaganj Streets

**Phase:** 7 — Stage 4  
**Hierarchy:** `MainWorld/TrafficManager/ActivePool` (persistent, zero new autoloads)

## Responsibilities
- **`scripts/traffic/traffic_pool.gd` (`TrafficPool`):** Reusable pools for `"motorcycle"` and `"car"`, unique IDs (`tv_<cat>_<serial>`), anti-duplicate instance guard, full `reset_vehicle_state()` on release/reuse, safe `clear_and_free()`.
- **`scripts/traffic/traffic_spawn_policy.gd` (`TrafficSpawnPolicy`):** Pure zero-autoload validator for the 6 Stage 2 spawn ports, 6 despawn ports, chunk readiness, vehicle clearance (`8.5 m`), player clearance (`18 m` radial / `34 m` front cone), distance despawn (`175 m`), and vehicle-restricted route chaining.
- **`scripts/traffic/traffic_manager.gd` (`TrafficManager`):** Connects to `EventBus` (`chunk_loaded`, `chunk_unloading`, `settings_changed`, `game_state_changed`), disconnects in `_exit_tree()`, never owns chunk nodes, never deletes player motorcycle or NPCs.

## Active Traffic Caps
Single source of truth in `MobileControlMath.get_tier_profile()` exposed via `SettingsManager.get_traffic_active_cap()`:
- **LOW:** `3`
- **MEDIUM:** `6`
- **HIGH:** `10`

Live tier downgrades trim excess active vehicles furthest from the player first.

## Stage 4 Exclusions
Signals, stop lines, Mohalla priority rules, pedestrian crossing logic, player yielding gameplay, and pooled traffic audio are intentionally deferred to Stages 5–7.

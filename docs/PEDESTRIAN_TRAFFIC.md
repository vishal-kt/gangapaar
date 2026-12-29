# Pedestrian Traffic Awareness — Shuklaganj Streets

**Phase:** 7 — Stage 6  
**Source:** `scripts/traffic/pedestrian_crossing_advisor.gd`, minimal integration in `scripts/npcs/npc_controller.gd` and `scripts/npcs/npc_spawner.gd`

## Crossing States (Additive — Preserves `NpcState`)
`WALKING` → `APPROACHING_CROSSING` → `WAITING_FOR_TRAFFIC` → `CROSSING` → `RESUMING_WALK`

Uses **only** the 4 Stage 2 crossing entries (`cross_bazaar_west`, `cross_bazaar_east`, `cross_bazaar_south`, `cross_mohalla_north`).

## Performance & Compatibility
- Staggered `0.25–0.40 s` updates; zero per-frame raycasts.
- Ignores stationary vehicles and vehicles already past the crossing.
- `6.0 s` max-wait deadlock guard ensures pedestrians never freeze permanently.
- Shopkeepers (`archetype == "shopkeeper"`), dialogue, schedules, and `npc_pedestrian_raju`'s patrol are completely preserved.
- `deactivate_to_pool()` calls `reset_crossing_state()` so pooled NPCs and chunk unloads never leak crossing flags.

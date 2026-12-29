# Phase 7 — Stage 1 Architecture Inspection & Implementation Plan
**Project:** Shuklaganj Streets (`Godot 4.3-stable`, Mobile renderer, landscape Android, 100% offline)  
**Phase:** 7 — Living Town & Traffic Ecosystem  
**Stage:** 1 — Architecture Inspection & Plan (**NO gameplay scripts, scenes, resources, settings, or project configs modified**)  
**Date:** 2026-12-28  
**Previous Baseline:** Phase 6.5 (`55 .gd`, `25 .tscn`, `4 .gdshader`, `12 data/*.json` / `110` total `.json`, **105** headless checks — static audit `0 ERRORS, 0 WARNINGS`, runtime/Android pending)

---

## 1. Existing Architecture Findings (Verified on Disk)

### 1.1 Existing Road Geometry Across All 9 Chunks (`96 m × 96 m`, centered)
| Chunk `(cx, cz)` | World Bounds `(X, Z)` | Road Mesh Node | Axis | Width | Surface | Notes |
|---|---|---|---|---:|---|---|
| `(-1, 0)` | `X: -144..-48, Z: -48..48` | `MainRoadEW` | E–W (`z=0`) | `8 m` | Paved | School corridor |
| `(0, 0)` | `X: -48..48, Z: -48..48` | `MainRoadEW` | E–W (`z=0`) | `8 m` | Concrete | Primary Bazaar artery |
| `(0, 0)` | `X: -48..48, Z: -48..48` | `MarketLaneNS` | N–S (`x=0`) | `6 m` | Dusty | Central Market spine |
| `(1, 0)` | `X: 48..144, Z: -48..48` | `MainRoadEW` | E–W (`z=0`) | `8 m` | Paved | Gokul Baba Temple road |
| `(0, -1)` | `X: -48..48, Z: -144..-48` | `DirtTrackNS` | N–S (`x=0`) | `5 m` | Dirt | Farmland north track |
| `(0, 1)` | `X: -48..48, Z: 48..144` | `MohallaLaneNS` | N–S (`x=0`) | `6 m` | Paved | Residential spine |
| `(0, 1)` | `X: -48..48, Z: 48..144` | `MohallaCrossEW` | E–W (`z=96`) | `5 m` | Paved | Residential cross lane |
| `(-1, 1)` | `X: -144..-48, Z: 48..144` | `LaneEW` | E–W (`z=96`) | `5 m` | Paved | SW residential lane |
| `(1, 1)` | `X: 48..144, Z: 48..144` | `FieldTrackEW` | E–W (`z=96`) | `5 m` | Dirt | SE field track |
| `(-1, -1)` | `X: -144..-48, Z: -144..-48` | *(none)* | — | — | — | Farmland / tube-well |
| `(1, -1)` | `X: 48..144, Z: -144..-48` | *(none)* | — | — | — | Orchards / pond |

**Key spatial facts:**
- All road meshes are `MeshInstance3D` visuals sitting at `y = 0.04..0.042` (`0.08 m` tall, top at `y = 0.08 m`) with **no separate road collision bodies** (terrain `StaticBody3D` handles ground collision at `y = 0.0`, `collision_layer = 65`).
- Two natural **4-way intersections** already exist:
  1. `junc_bazaar_central` at `(0, 0)` in `chunk_0_0` (`8 m` EW × `6 m` NS)
  2. `junc_mohalla_cross` at `(0, 96)` in `chunk_0_1` (`5 m` EW × `6 m` NS)
- World-edge road termini sit at `x = ±144, z = 0`, `x = 0, z = -144`, `x = 0, z = 144`, and `x = ±144, z = 96` — clean natural spawn/despawn endpoints.
- **Starter player motorcycle** (`MainWorld/Vehicles/Motorcycle`) parks at `(-8, 0.2, 6)` — safely `2 m` **south** of `MainRoadEW`'s `z = +4` curb edge.
- **Existing NPC `npc_pedestrian_raju`** spawns at `(-10, 0.1, 1.5)` and patrols directly across `MainRoadEW` (`z = 1.5 -> -4.0 -> 0.0`), making the Bazaar corridor an authentic pedestrian-crossing testbed.

### 1.2 Chunk Streaming & World Ownership
- `WorldManager` streams chunks asynchronously via `ChunkLoader`, emitting `EventBus.chunk_loaded(coord, node)` and `EventBus.chunk_unloading(coord)`.
- `NpcSpawner` owns pooled NPCs under `MainWorld/NpcSpawner/ActivePool` (persistent across chunk scenes) and releases them by `home_chunk`.
- **Important difference for traffic:** AI vehicles travel *across* chunk seams. They MUST live under a persistent `MainWorld/TrafficManager/ActivePool` (just like the player motorcycle under `MainWorld/Vehicles`) and **never** be children of a chunk node, so unloading a chunk behind a moving vehicle never destroys it.

### 1.3 Existing NPC System (`NpcController` + `NpcSpawner`)
- `NpcState` enum currently has: `IDLE`, `WALK`, `TALK`, `REACT`, `SCHEDULE_WAIT`.
- `collision_layer = 4` (layer 3 `npc`), `collision_mask = 1` (`world_static`).
- Staggered `_repath_timer` (`0.32–0.52 s`) already exists.
- **Safe extension path:** Add non-breaking states (`APPROACHING_CROSSING`, `WAITING_FOR_TRAFFIC`, `CROSSING`, `RESUMING_WALK`) or a lightweight companion traffic-awareness helper (`NpcTrafficAwareness`) called from `_process_walking()` without replacing the FSM, dialogue, schedule, or pooling lifecycle.

### 1.4 Existing Player Motorcycle & Physics Layer Matrix
- `Player`: `collision_layer = 2` (layer 2), `collision_mask = 29` (`1 | 4 | 8 | 16` = static, NPC, vehicle, props).
- `Motorcycle` (player): `collision_layer = 8` (layer 4 `vehicle`), `collision_mask = 21` (`1 | 4 | 16` — does **not** currently collide with layer 4 `vehicle`).
- **Critical insight:** AI traffic vehicles should use `collision_layer = 8` (`vehicle`) with simple `BoxShape3D` / `CapsuleShape3D` **kinematic** movement (`Node3D` or lightweight `CharacterBody3D` — **NOT** `RigidBody3D`), AND in Stage 7 we will verify player-motorcycle `collision_mask` (`21 -> 29` only if bump-stop safe, or soft spatial awareness) so AI vehicles can **never** delete, launch, or damage the player motorcycle.

### 1.5 Existing Save, Settings & Audio Systems
- **`SaveSchema` v2 (`scripts/save/save_schema.gd`):** Contains `metadata`, `player`, `world`, `npcs`, `shops`, `vehicles`. **No save schema version bump is required** for Phase 7: ordinary AI traffic positions must NOT be saved (regenerated deterministically/via `TrafficManager` on load/new game). Optional small traffic activity completion flags already fit inside `world.flags`!
- **`SettingsManager` (`scripts/managers/settings_manager.gd`) & `MobileControlMath.get_tier_profile()`:** Already uses `low` / `medium` / `high` tiers with `user://settings.cfg` isolation. Adding `traffic_density` (`"low"` / `"medium"` / `"high"`, synced by default with graphics tier and independently adjustable in `SettingsPanelBuilder`'s existing tabs) integrates cleanly without creating a new settings screen.
- **`AudioManager` & `ProceduralSfx`:** Currently uses a fixed `SFX_POOL_SIZE = 6`, `UiPlayer`, and `AmbientPlayer` on `Master`/`SFX`/`Ambient`/`UI` buses, with automatic Android pause/focus muting. `ProceduralSfx` already generates lightweight 16-bit mono PCM WAV clips (`engine_idle`, `vehicle_brake`, `ambient_town`). Adding tiny procedural `car_engine_idle`, `horn_short`, and subtle `ambient_traffic` clips keeps the project 100% offline with zero per-vehicle permanent `AudioStreamPlayer` nodes.

### 1.6 Existing Test Suite
- `tests/run_tests.gd` executes **105** zero-autoload checks across 6 suites (`5 + 12 + 32 + 24 + 24 + 8`). All 105 must remain preserved and unmodified in Phase 7.

---

## 2. Proposed Phase 7 Architecture

```text
data/locations/road_network.json       (segments, lanes, junctions, crossings, spawn/despawn ports)
        │
        ▼
RoadNetwork (RefCounted, zero autoloads — loaded once by DataRegistry)
  ├── RoadSegment / Lane math (Indian LEFT-HAND traffic offsets!)
  ├── Junction / Signal definitions & route lookup
  └── Validation helpers (connected IDs, non-zero lengths, valid chunk refs)
        │
        ▼
TrafficManager (Node3D under MainWorld, owns ActivePool — NEVER inside chunks!)
  ├── TrafficPool (pre-allocated / reused AiTrafficVehicle instances)
  ├── Staggered spawner & distance-based despawner (strict cap: LOW=3, MED=6, HIGH=10)
  ├── IntersectionController (signal cycle + priority/stop FIFO + deadlock timeout)
  └── Shared TrafficAudioPool (max 2–3 pooled engine/horn emitters, distance-attenuated)
        │
        ├──► AiTrafficVehicle (lightweight Node3D/CharacterBody3D + TrafficDecisionMath)
        │      ├── Variants: Commuter Motorcycle (2–3 colors), Small Hatchback Car (2–3 colors)
        │      └── Separated concerns: visual rig, route follower, hazard sensor, pooling lifecycle
        │
        ├──► NpcController (extended non-breaking crossing states + NpcTrafficAwareness helper)
        │
        └──► TrafficActivityHook (reuses Interactable / LandmarkTrigger / WorldStateStore flags)
```

**Design guarantees:**
1. **Strictly acyclic autoload DAG preserved** — NO new autoload required! `RoadNetwork` is a pure `RefCounted` class cached by `DataRegistry` (which has `[]` autoload deps).
2. **Completely separate from player `MotorcycleController`** — AI traffic never reuses player input, camera, seat, mount, or `SaveSchema` `vehicles` slots.
3. **Chunk-independent simulation ownership** — `TrafficManager` listens to `EventBus.chunk_loaded` / `chunk_unloading` solely to gate *spawning* and check *eligibility*, never destroying an active vehicle crossing a chunk seam unless it leaves the active simulation radius or finishes its route.

---

## 3. Road Network Representation (`res://data/locations/road_network.json`)

**Driving rule:** **Indian Left-Hand Traffic** (facing direction determines left offset):
- Eastbound (`+X`): `z = -lane_offset`
- Westbound (`-X`): `z = +lane_offset`
- Southbound (`+Z`): `x = +lane_offset`
- Northbound (`-Z`): `x = -lane_offset`

Each segment record supports curved/multi-point `waypoints` (not limited to straight lines) so future town expansions require only JSON edits:
- `id` (e.g., `seg_main_w_eb`, `seg_main_c_wb`, `seg_market_n_sb`)
- `road_group` (`main_road_ew`, `market_lane_ns`, `mohalla_cross_ew`, `dirt_track_ns`)
- `waypoints` (`[[x, y, z], ...]`) — ordered polyline along the lane centerline (at `y = 0.08`)
- `direction` (`"eb" | "wb" | "nb" | "sb"` or derived tangent)
- `lane_count`, `lane_width_m`, `lane_offset_m`
- `speed_limit_mps` (e.g., `7.0` m/s Bazaar, `9.5` m/s East/West corridor, `5.5` m/s Mohalla/dirt tracks)
- `allowed_types` (`["motorcycle", "car"]`, or `["motorcycle"]` on very narrow rural tracks if desired)
- `chunks` (array of `[cx, cz]` touched by segment)
- `from_junction` / `to_junction`, `next_segments` (valid turn/straight continuations)
- `is_spawn_port` / `is_despawn_port`, `restrictions`

**Representative Intersections (`junctions` array):**
1. **`junc_bazaar_central` `(0, 0, 0)`** — `type: "signal"`
   - Deterministic offline cycle: **EW Green `14 s` → Yellow `3 s` → All-Red `1.5 s` → NS Green `10 s` → Yellow `3 s` → All-Red `1.5 s`**.
   - Visual low-poly 3-aspect signal pole (`Red` / `Yellow` / `Green` emissive lenses, zero dynamic point lights) + white zebra crossing stripes on `chunk_0_0`.
2. **`junc_mohalla_cross` `(0, 0, 96)`** — `type: "priority"` (with stop-yield on minor EW cross)
   - NS (`MohallaLaneNS`) has priority; EW yields until box is clear.
   - **Anti-deadlock guard:** FIFO reservation + max hold timeout (`6.0 s`) forces oldest waiting vehicle through one-at-a-time if both axes contend.

**Pedestrian Crossing Points (`crossings` array):**
- `cross_bazaar_west` at `(-6.5, 0, 0)` (across `MainRoadEW`, right beside `npc_pedestrian_raju`'s patrol path!)
- `cross_bazaar_east` at `(6.5, 0, 0)` (across `MainRoadEW`)
- `cross_bazaar_south` at `(0, 0, 6.5)` (across `MarketLaneNS`)
- `cross_mohalla_north` at `(0, 0, 90.0)` (across `MohallaLaneNS`)

---

## 4. AI Vehicle Lifecycle, Pooling & Distance LOD

### 4.1 Vehicle Types & Low-Poly Visual Variants
- **AI Commuter Motorcycle (`scenes/traffic/ai_motorcycle.tscn`):** Unbranded boxy commuter frame + fuel tank + rider silhouette (`2–3` shared material color variants: commuter red, navy blue, slate gray), `~2.0 m × 0.7 m`.
- **AI Small Hatchback (`scenes/traffic/ai_car.tscn`):** Unbranded Indian compact hatchback silhouette (`2–3` shared material color variants: white, silver, warm yellow/teal), `~3.6 m × 1.65 m`, spinning simple cylinder wheels, zero interior geometry.

### 4.2 Strict Density Caps & Distance Tiers
| Preset | Max Active AI Vehicles | Spawn Stagger | Near Tier (`<= 35 m`) | Medium Tier (`35–85 m`) | Despawn (`> 110 m` or port) |
|---|---:|---:|---|---|---|
| `LOW` | **3** | `>= 2.0 s` | Full `10 Hz` AI + smooth motion | `4 Hz` AI, simplified lookahead | Return to pool |
| `MEDIUM` | **6** | `>= 1.5 s` | Full `10 Hz` AI + smooth motion | `4 Hz` AI, simplified lookahead | Return to pool |
| `HIGH` | **10** | `>= 1.0 s` | Full `10 Hz` AI + smooth motion | `4 Hz` AI, simplified lookahead | Return to pool |

- **Zero per-frame `NavigationServer3D` queries** for vehicles — pure polyline waypoint following.
- **Zero per-frame raycasts** for vehicles — fast 2D XZ forward-cone / distance checks against:
  1. Active traffic vehicles ahead (same/overlapping lane heading)
  2. Active pedestrians & crossing zones ahead
  3. Player & player motorcycle (stops/slows politely; optional brief horn cue on long block, never deletes/launches player!)
  4. Active junction stop-line reservation / signal color
- **Pool hygiene:** `deactivate_to_pool()` resets speed, route, junction reservation, visibility, collision layer, and audio claim; `TrafficManager` resets/despawns active traffic on `MAIN_MENU`, `LOADING`, and `save_loaded` so zero duplicates ever occur.

---

## 5. Pedestrian Traffic Awareness (Non-Breaking Extension)
- Keep existing `NpcController` FSM (`IDLE`, `WALK`, `TALK`, `REACT`, `SCHEDULE_WAIT`) intact.
- Add 4 compatible crossing states: `APPROACHING_CROSSING`, `WAITING_FOR_TRAFFIC`, `CROSSING`, `RESUMING_WALK`.
- Create pure helper `scripts/npcs/npc_traffic_awareness.gd` (zero autoloads, unit-testable headless):
  - Checks if a walking NPC's next segment intersects a road corridor/crossing zone.
  - Queries nearest approaching traffic vehicle distance & closing speed (staggered `0.25–0.45 s` per NPC).
  - If gap is unsafe → `WAITING_FOR_TRAFFIC` (max wait cap `7.0 s` + road priority check prevents permanent stuck state).
  - Once safe → `CROSSING` (slightly brisker `walk_speed * 1.15`, signals vehicles to yield).
  - After clearing road half-width + margin → `RESUMING_WALK` back to existing patrol target.
- When `NpcController` enters `TALK`, `deactivate_to_pool()`, or chunk unload, any crossing state resets cleanly.

---

## 6. Player Interaction, Audio & Lightweight Traffic Activities
- **Player coexistence:** AI vehicles stop `>= 3.0 m` ahead of the player on foot or player motorcycle, yield smoothly, and play a short rate-limited horn cue after waiting `>= 2.5 s` (cooldown `>= 8 s`). Player can walk beside traffic, cross roads at zebra stripes, and ride the starter motorcycle through junctions without collision deletion.
- **Audio pooling (`scripts/traffic/traffic_audio_pool.gd`):**
  - Uses at most **2–3 shared `AudioStreamPlayer3D` nodes** on `AudioManager.BUS_SFX` (plus optional subtle `ambient_traffic` blended under `BUS_AMBIENT`), dynamically reassigned to the closest moving AI vehicle(s) within `28 m`.
  - Respects `master_volume`, `sfx_volume`, `ambient_volume`, `audio_muted`, and Android suspend/resume automatically.
  - Adds tiny procedural WAV clips in `ProceduralSfx`: `car_engine_idle`, `horn_short` (total bank still tiny, well under budget).
- **Minimal Traffic Activity Hooks (no oversized mission framework):**
  - Lightweight `scripts/traffic/traffic_activity_tracker.gd` listening to existing `EventBus` signals + `WorldStateStore` flags (persisted automatically in existing `SaveSchema` v2 `world.flags`!):
    1. *Safe Crossing:* Cross `cross_bazaar_west` on foot during green/clear gap.
    2. *Junction Stop Observe:* Reach `junc_bazaar_central` and observe a full signal cycle.
    3. *Road Ride:* Ride the player motorcycle from Bazaar `(0,0)` to Gokul Baba Temple `(1,0)` road gate while traffic is active.
    4. Toast feedback via existing `EventBus.toast_message` (no new HUD bloat).

---

## 7. Exact Planned File List (Stages 2–9)

### New Files
- `data/locations/road_network.json` — Expandable road segments, lanes, junctions, crossings, spawn/despawn ports
- `scripts/traffic/road_network.gd` — Pure `RefCounted` parser, validator, lane/turn/junction query helper (zero autoloads)
- `scripts/traffic/traffic_decision_math.gd` — Pure kinematics, following distance, safe crossing gap, anti-deadlock math (zero autoloads)
- `scripts/traffic/intersection_controller.gd` — Deterministic offline signal & priority/stop junction controller
- `scripts/traffic/ai_traffic_vehicle.gd` — Lightweight pooled AI vehicle controller (motorcycles + hatchbacks)
- `scripts/traffic/traffic_audio_pool.gd` — Pooled `2–3` emitter distance-attenuated traffic SFX manager
- `scripts/traffic/traffic_manager.gd` — Central spawner, pool, density cap, chunk-seam lifecycle, distance LOD
- `scripts/traffic/traffic_activity_tracker.gd` — Minimal reusable hooks for 3–4 traffic activities (`world.flags` backed)
- `scripts/npcs/npc_traffic_awareness.gd` — Pure pedestrian crossing & vehicle-yield helper (zero autoloads)
- `scenes/traffic/ai_motorcycle.tscn` — Low-poly unbranded commuter motorcycle variant
- `scenes/traffic/ai_car.tscn` — Low-poly unbranded small hatchback variant
- `scenes/traffic/traffic_signal.tscn` — Low-poly 3-aspect Red/Yellow/Green signal pole (no dynamic lights)
- `tests/test_phase7_traffic.gd` — Focused headless regression tests (preserving all 105 prior checks)
- `docs/TRAFFIC_SYSTEM.md`, `docs/ROAD_NETWORK.md`, `docs/PHASE_7_REPORT.md`, `docs/PHASE_7_FINAL_AUDIT.md`

### Planned Minimal Modifications
- `scripts/managers/data_registry.gd` — Load & expose `road_network.json` via `RoadNetwork`
- `scripts/managers/event_bus.gd` — Optional minimal signals (`traffic_vehicle_spawned`, `traffic_vehicle_despawned`, `junction_signal_changed`)
- `scripts/managers/settings_manager.gd` + `scripts/utils/mobile_control_math.gd` — Add `traffic_density` (`"low"|"medium"|"high"`) and tier cap mapping (`3 / 6 / 10`)
- `scripts/ui/settings_panel_builder.gd` — Add Traffic Density toggle/cycle button in existing Graphics tab (`>= 48 dp`)
- `scripts/audio/procedural_sfx.gd` — Add tiny procedural `car_engine_idle` & `horn_short` clips
- `scripts/npcs/npc_controller.gd` + `scripts/npcs/npc_spawner.gd` — Add 4 non-breaking crossing states & pass read-only traffic provider reference
- `scenes/world/chunks/chunk_0_0.tscn` + `chunk_0_1.tscn` — Minimal white zebra-crossing flat decal meshes + signal pole anchor (no redesign of existing buildings/shops!)
- `scenes/boot/main_world.tscn` — Add persistent `TrafficManager` (+ `ActivePool`) and `TrafficActivityTracker`
- `tests/run_tests.gd`, `docs/ARCHITECTURE.md`, `docs/CHANGELOG.md`

*(No changes to `SaveSchema` version, `SaveStorage`, `ThirdPersonCamera`, `TouchCameraZone`, `VirtualJoystick`, `ShopService`, `DialogueRunner`, `export_presets.cfg`, or `project.godot` engine/renderer settings.)*

---

## 8. Performance Risks & Mitigations
| Risk | Mitigation |
|---|---|
| Runaway spawning or chunk-seam duplication | Single persistent `TrafficManager` pool; hard `active_count < density_cap` check before every spawn; unique vehicle IDs; full clear on menu/load |
| Intersection gridlock / permanent deadlocks | Deterministic signal phases + priority FIFO box reservation + max wait timeout (`6.0 s`) |
| Frame spikes on ~4 GB RAM Android | Staggered spawn (`1–2 s`), staggered AI (`10 Hz` near / `4 Hz` med), zero raycasts/navqueries per vehicle, no `RigidBody3D`, shared materials |
| Audio voice exhaustion / clipping | Max `2–3` pooled `AudioStreamPlayer3D` emitters on existing `SFX` bus, distance cutoff `28 m`, horn cooldown `>= 8 s` |
| NPCs frozen waiting for traffic forever | `7.0 s` max crossing wait + crossing-priority signal forcing approaching traffic to yield |
| Player motorcycle collision glitches | AI vehicles yield `>= 3.0 m` away; player motorcycle ownership/persistence/physics never mutated by AI |

---

## 9. Testing Strategy
- **Preserve all 105 existing checks** (Phases 2–6.5) untouched.
- Add zero-autoload `tests/test_phase7_traffic.gd` covering:
  - Road network JSON schema, segment connectivity, left-hand lane offset math, invalid route rejection, chunk-boundary continuity.
  - AI speed limits, following distance, stop/resume hysteresis, hazard reaction, density cap enforcement (`3 / 6 / 10`), pooling reset.
  - Intersection signal timing cycle (`EW_GREEN -> EW_YELLOW -> ALL_RED -> NS_GREEN -> ...`), priority yield, blocked-box check, anti-deadlock timeout.
  - Pedestrian crossing gap evaluation, wait timeout fallback, clean FSM state reset on deactivate/talk.
  - Audio pooling cap, distance attenuation, and settings density fallback.
- Separate test reporting strictly into: `PASS — EXECUTED`, `FAIL — EXECUTED`, `BLOCKED`, `STATICALLY VERIFIED`, `NOT TESTED` (remembering Godot 4.3-stable CLI is absent in this container).

---

## 10. Staged Implementation Sequence
- **Stage 1 (Current — Complete):** Architecture inspection & `docs/PHASE_7_STAGE_1_PLAN.md` (**STRICT STOP**).
- **Stage 2:** `road_network.json`, `RoadNetwork`, `DataRegistry` integration, road validation tests.
- **Stage 3:** `TrafficDecisionMath`, `AiTrafficVehicle`, `ai_motorcycle.tscn`, `ai_car.tscn`, route following & pooling tests.
- **Stage 4:** `TrafficManager`, staggered spawning/despawning, density caps, chunk-seam lifecycle & duplication guard.
- **Stage 5:** `IntersectionController`, `traffic_signal.tscn`, zebra markings on `chunk_0_0`/`chunk_0_1`, anti-deadlock tests.
- **Stage 6:** `NpcTrafficAwareness` + non-breaking crossing states in `NpcController` / `NpcSpawner`.
- **Stage 7:** Player coexistence, `TrafficAudioPool` + `ProceduralSfx` clips, `TrafficActivityTracker` (`world.flags` hooks).
- **Stage 8:** `SettingsManager` / `SettingsPanelBuilder` live `traffic_density` integration + low-end tuning pass.
- **Stage 9:** Full regression suite (105 prior + Phase 7 checks), final static audit, `docs/TRAFFIC_SYSTEM.md`, `docs/ROAD_NETWORK.md`, `docs/PHASE_7_REPORT.md`, `docs/PHASE_7_FINAL_AUDIT.md`, `ARCHITECTURE.md`, `CHANGELOG.md`.

**Waiting for your explicit approval of Stage 1 before beginning Stage 2.**

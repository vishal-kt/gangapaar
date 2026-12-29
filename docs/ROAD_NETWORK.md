# Road Network — Shuklaganj Streets (`Phase 7 Stage 2`)
**Data Source:** `res://data/locations/road_network.json`  
**Parser / Validator:** `res://scripts/traffic/road_network.gd` (`RoadNetwork`, pure `RefCounted`, zero autoload deps)  
**Access Point:** `DataRegistry.get_road_network()` (loaded once after `world_chunks.json`)  
**Scope Status:** Stage 2 foundation ONLY — no AI vehicles, `TrafficManager`, traffic lights, spawning, or pedestrian crossing runtime logic yet.

---

## 1. Driving Rule & Coordinate Convention
- **Driving Side:** **Indian Left-Hand Traffic (`"left"`)**
- **Horizontal Lane Offset Math** (`RoadNetwork.compute_left_hand_lane_offset(direction, lane_offset_m)`):
  - **Eastbound (`"eb"`, `+X`):** `(0, -offset)` (negative Z / north side)
  - **Westbound (`"wb"`, `-X`):** `(0, +offset)` (positive Z / south side)
  - **Southbound (`"sb"`, `+Z`):** `(+offset, 0)` (positive X / east side)
  - **Northbound (`"nb"`, `-Z`):** `(-offset, 0)` (negative X / west side)
- **Surface vs Ground Collision Separation:**
  - `surface_y` stores the visual road slab top (`0.08` or `0.082 m` matching existing `.tscn` meshes).
  - `ground_collision_y` stores the `Terrain` `StaticBody3D` collision plane (`0.0 m`).
  - Future AI vehicles must **not** assume waypoint `Y` alone guarantees wheel/ground contact.

---

## 2. Road Groups, Widths & Vehicle Clearances
Reference clearances in `road_network.json`:
- **Motorcycle:** `width_m = 0.70`, `length_m = 2.00`, `min_edge_margin_m = 0.35`
- **Small Hatchback Car:** `width_m = 1.65`, `length_m = 3.60`, `min_edge_margin_m = 0.45`

| Road Group | Chunks | Actual Width | Lane Width | Lane Offset | Speed Limit | Allowed Vehicles | Restriction Rationale |
|---|---|---:|---:|---:|---:|---|---|
| `main_road_ew` | `(-1,0)`, `(0,0)`, `(1,0)` | `8.0 m` | `3.6 m` | `±1.90 m` | `9.5 m/s` (`7.0` Bazaar) | `motorcycle`, `car` | `1.275 m` car edge margin & `2.15 m` opposing gap |
| `market_lane_ns` (south) | `(0,0)` south of `(0,0)` | `6.0 m` | `2.6 m` | `±1.45 m` | `5.5 m/s` | `motorcycle`, `car` | `0.725 m` car edge margin & `1.25 m` opposing gap |
| `market_lane_ns` (north) | `(0,0)` north of `(0,0)` | `6.0 m` | `2.6 m` | `±1.45 m` | `5.5 m/s` | `motorcycle` only | Connects directly into `5.0 m` `dirt_track_ns` — avoids car dead-ends |
| `mohalla_lane_ns` | `(0,1)` | `6.0 m` | `2.6 m` | `±1.45 m` | `5.5 m/s` | `motorcycle`, `car` | Connects south cleanly to world edge `(0, 144)` |
| `dirt_track_ns` | `(0,-1)` | `5.0 m` | `2.2 m` | `±1.15 m` | `5.5 m/s` | `motorcycle` only | Narrow `5.0 m` village track unsafe for two-way cars |
| `mohalla_cross_ew` | `(0,1)` | `5.0 m` | `2.2 m` | `±1.15 m` | `5.5 m/s` | `motorcycle` only | Narrow `5.0 m` residential cross lane |
| `lane_ew` | `(-1,1)` | `5.0 m` | `2.2 m` | `±1.15 m` | `5.5 m/s` | `motorcycle` only | Narrow `5.0 m` SW residential lane |
| `field_track_ew` | `(1,1)` | `5.0 m` | `2.2 m` | `±1.15 m` | `5.5 m/s` | `motorcycle` only | Narrow `5.0 m` SE dirt field track |

*(Roadless chunks `(-1, -1)` and `(1, -1)` have zero segments.)*

---

## 3. Segments (26 Directed Lanes), Ports & Continuity
- **Total Directed Segments:** `26` (all multi-point polylines to support future curved roads).
- **MainRoadEW (8 segments):** `seg_main_school_eb`, `seg_main_bazaar_w_eb`, `seg_main_bazaar_e_eb`, `seg_main_temple_eb`, `seg_main_temple_wb`, `seg_main_bazaar_e_wb`, `seg_main_bazaar_w_wb`, `seg_main_school_wb`.
- **North/Market/Mohalla Spine (10 segments):** `seg_dirt_n_sb`, `seg_market_n_sb`, `seg_market_n_nb`, `seg_dirt_n_nb`, `seg_market_s_sb`, `seg_mohalla_n_sb`, `seg_mohalla_s_sb`, `seg_mohalla_s_nb`, `seg_mohalla_n_nb`, `seg_market_s_nb`.
- **South Residential/Field Cross (8 segments):** `seg_lane_sw_eb`, `seg_mohalla_w_eb`, `seg_mohalla_e_eb`, `seg_field_se_eb`, `seg_field_se_wb`, `seg_mohalla_e_wb`, `seg_mohalla_w_wb`, `seg_lane_sw_wb`.
- **Spawn Ports (6):** `seg_main_school_eb`, `seg_main_temple_wb`, `seg_dirt_n_sb`, `seg_mohalla_s_nb`, `seg_lane_sw_eb`, `seg_field_se_wb`.
- **Despawn Ports (6):** `seg_main_temple_eb`, `seg_main_school_wb`, `seg_dirt_n_nb`, `seg_mohalla_s_sb`, `seg_field_se_eb`, `seg_lane_sw_wb`.

---

## 4. Junctions & Crossing Metadata (No Runtime Control Yet)
| Junction ID | Center `(X, Y, Z)` | Chunk | Box Half-Size | Planned Control Type |
|---|---|---|---|---|
| `junc_bazaar_central` | `(0.0, 0.08, 0.0)` | `(0, 0)` | `4.0 × 5.0 m` | `signal` (Stage 5) |
| `junc_mohalla_cross` | `(0.0, 0.08, 96.0)` | `(0, 1)` | `4.0 × 4.0 m` | `priority` (`ns`, Stage 5) |

**Pedestrian Crossings (4 metadata entries, no runtime NPC logic yet):**
- `cross_bazaar_west` `(-6.5, 0.08, 0.0)`
- `cross_bazaar_east` `(6.5, 0.08, 0.0)`
- `cross_bazaar_south` `(0.0, 0.08, 6.5)`
- `cross_mohalla_north` `(0.0, 0.08, 90.0)`

---

## 5. Strict Validation Rules (`RoadNetwork.load_and_validate`)
- `driving_side` must be `"left"`.
- Unique non-empty IDs for segments, junctions, and crossings.
- Valid directions (`eb`, `wb`, `sb`, `nb`), `>= 2` finite 3D waypoints, length `>= 0.5 m`, and waypoint heading aligned with declared direction (`dot >= 0.5`).
- Positive road/lane/speed dimensions; `lane_offset_m + lane_width_m * 0.5 <= road_width_m * 0.5`.
- Two-way `car` traffic rejected on roads narrower than `5.6 m` (`MIN_TWO_WAY_CAR_ROAD_WIDTH_M`).
- Valid chunk coordinates against `DataRegistry` chunk manifest.
- Valid `from_junction`, `to_junction`, `incoming_segments`, `outgoing_segments`, and `next_segments` cross-references; no direct self-loops; no non-despawn dead ends.
- Route chain validation (`is_route_chain_valid`) filters continuations by `allowed_types` and rejects invalid/disconnected transitions.

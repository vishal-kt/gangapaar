# Traffic Vehicles Foundation — Shuklaganj Streets

**Phase:** 7 — Stage 3 (AI Traffic Vehicle Foundation)  
**Engine:** Godot 4.3-stable (`Mobile` renderer, strictly typed GDScript 2.0)  
**Scope:** Reusable, decoupled AI commuter motorcycle and compact hatchback vehicle foundations only. No `TrafficManager`, spawning, pooling manager, traffic lights, pedestrian crossing logic, or per-vehicle audio.

---

## 1. Architecture & Files

| File | Class / Root | Responsibility |
|---|---|---|
| `scripts/traffic/vehicles/traffic_vehicle_data.gd` | `TrafficVehicleData` (`Resource`) | Typed vehicle dimensions, speed/accel/decel, turning, lean, stop slowdown, and ground offset defaults. |
| `scripts/traffic/vehicles/traffic_vehicle_math.gd` | `TrafficVehicleMath` (`RefCounted`) | Pure deterministic kinematics: yaw (`-Z` forward), angle wrap/clamp, stop-distance speed cap, acceleration/deceleration, anti-overshoot waypoint stepping, motorcycle lean, wheel spin. |
| `scripts/traffic/vehicles/traffic_vehicle_base.gd` | `TrafficVehicleBase` (`CharacterBody3D`) | Segment assignment & validation against `RoadNetwork`, active/stop flags, deterministic `step_movement(delta)`, reset, signals (`waypoint_reached`, `segment_completed`), conservative collision defaults. |
| `scripts/traffic/vehicles/traffic_motorcycle.gd` | `TrafficMotorcycle` | Commuter motorcycle specialization with visual-only turn lean (`VisualPivot.rotation.z`) and 2-wheel spin. |
| `scripts/traffic/vehicles/traffic_car.gd` | `TrafficCar` | Compact hatchback specialization with level body, conservative turn rate, and 4-wheel spin. |
| `scenes/traffic/vehicles/traffic_motorcycle.tscn` | `TrafficMotorcycle` | Unbranded low-poly commuter motorcycle + rider silhouette (no `RigidBody3D`, no `AudioStreamPlayer`, no `Interactable`). |
| `scenes/traffic/vehicles/traffic_car.tscn` | `TrafficCar` | Unbranded low-poly silver-white compact hatchback with 4 wheels and tinted glass band (no interior geometry, no `RigidBody3D`, no `AudioStreamPlayer`). |

---

## 2. Coordinate, Heading & Elevation Conventions

- **Forward axis:** Local **`-Z`**, matching Godot 3D and Phase 6 `scenes/vehicles/motorcycle.tscn`.
  - Eastbound (`+X`, `"eb"`): `yaw = -PI / 2`
  - Westbound (`-X`, `"wb"`): `yaw = +PI / 2`
  - Southbound (`+Z`, `"sb"`): `yaw = PI`
  - Northbound (`-Z`, `"nb"`): `yaw = 0.0`
- **Indian left-hand traffic:** Preserved from `RoadNetwork` (`eb: -Z`, `wb: +Z`, `sb: +X`, `nb: -X`). Vehicle classes never recalculate or flip lane offsets.
- **Road elevation rule:** Waypoints in `road_network.json` store visual slab height (`surface_y = 0.08` / `0.082`), while terrain collision sits at `ground_collision_y = 0.0`. `TrafficVehicleBase` tracks waypoints horizontally on XZ and grounds the vehicle at `ground_collision_y + vehicle_data.ground_offset_y` without `RigidBody3D` or per-frame raycasts. Wheel centers sit at `wheel_radius_m` (`0.30 m` bike / `0.32 m` car) so tire bottoms meet `y = 0.0` cleanly.

---

## 3. Dimensions & Road-Network Compatibility

Values match `data/locations/road_network.json` `vehicle_clearances`:

| Vehicle Category | Width (`X`) | Height (`Y`) | Length (`Z`) | Wheel Radius | Max Speed | Max Turn Rate |
|---|---:|---:|---:|---:|---:|---:|
| `motorcycle` | `0.70 m` | `1.35 m` | `2.00 m` | `0.30 m` | `7.5 m/s` | `1.95 rad/s` |
| `car` | `1.65 m` | `1.48 m` | `3.60 m` | `0.32 m` | `6.94 m/s` | `1.25 rad/s` |

`assign_road_segment(road_net, segment_id)` checks `road_net.has_segment()` and `road_net.is_vehicle_type_allowed(segment_id, category)`. Narrow `5.0 m` motorcycle-only segments (such as `seg_dirt_n_sb`) reject `TrafficCar` cleanly and accept `TrafficMotorcycle`.

---

## 4. Collision Isolation (Intentional Stage 3 Limitation)

| Actor | `collision_layer` | `collision_mask` | Notes |
|---|---:|---:|---|
| Player `Motorcycle` (`scenes/vehicles/motorcycle.tscn`) | `8` (layer 4: `vehicle`) | `21` (`1 \| 4 \| 16`) | **Unchanged** in Stage 3. |
| AI `TrafficMotorcycle` | `8` (layer 4: `vehicle`) | `1` (`world_static` only) | Prevents physics pushing/clashing before Stage 5–7 yielding. |
| AI `TrafficCar` | `8` (layer 4: `vehicle`) | `1` (`world_static` only) | Same conservative Stage 3 isolation. |

**Movement note:** `step_movement(delta)` applies deterministic kinematic `position` updates and synchronizes `velocity` so vehicles follow road-network polylines without snagging on terrain seams and stay 100% testable headless. Soft spacing, yielding, and player/NPC interaction belong to later Phase 7 stages.

---

## 5. Audio Plan (Deferred to Stage 7)

No `AudioStreamPlayer` or `AudioStreamPlayer3D` nodes are attached to individual AI traffic vehicle scenes in Stage 3. Stage 7 will introduce a shared pooled traffic audio layer (`TrafficAudioPool`) reusing `AudioManager.BUS_SFX` and `ProceduralSfx` so low-end ~4 GB RAM Android devices do not pay per-vehicle voice overhead.

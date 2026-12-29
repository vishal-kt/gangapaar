# Living Town & Traffic Ecosystem — Shuklaganj Streets

**Phase:** 7 Complete (Stages 1–9)  
**Engine:** Godot 4.3-stable (`Mobile` renderer, strictly typed GDScript 2.0, 100% offline, zero new autoloads)

## 1. Architecture Diagram

```text
DataRegistry (res://data/locations/road_network.json)
        │
        ▼
RoadNetwork (26 segs, 2 juncs, 4 crossings, 6 spawn / 6 despawn ports, Indian LHT)
        │
        ▼
MainWorld/TrafficManager (Node3D — persistent, outside chunk ownership)
  ├── ActivePool (Node3D) ◄── TrafficPool (reusable motorcycle & car pools)
  │                              ├── TrafficMotorcycle (CharacterBody3D, layer=8, mask=1)
  │                              └── TrafficCar        (CharacterBody3D, layer=8, mask=1)
  ├── TrafficSpawnPolicy        (port, clearance, front-cone, chunk & cap rules)
  ├── JunctionController        (junc_bazaar_central signal, junc_mohalla_cross priority)
  ├── BazaarSignalEW / NS       (TrafficSignalVisual, unshaded lightweight poles)
  ├── PedestrianCrossingAdvisor (4 crossings, snapshot safety, 6 s deadlock guard)
  ├── TrafficPlayerAwareness    (player/parked bike/lead vehicle separation + game-state gate)
  ├── TrafficLodScheduler       (NEAR 1x / MED 0.5x / FAR 0.25x staggered dt + shadow tiering)
  └── TrafficAudioPool          (max 2 AudioStreamPlayer3D voices on AudioManager.BUS_SFX)
        ▲
        │ optional nullable reference (zero circular deps)
MainWorld/NpcSpawner ──► NpcController (staggered 0.25–0.40 s crossing check + pool reset)
```

## 2. Settings-Driven Caps & Budget
Single source of truth in `MobileControlMath.get_tier_profile()` / `SettingsManager.get_traffic_active_cap()`:
- **LOW:** max **3** active vehicles, traffic shadows OFF.
- **MEDIUM:** max **6** active vehicles, traffic shadows OFF.
- **HIGH:** max **10** active vehicles, traffic shadows ON.

## 3. Core Safety Invariants
- **Player Motorcycle Untouched:** `scenes/vehicles/motorcycle.tscn` keeps `collision_layer = 8`, `collision_mask = 21`; AI vehicles use `collision_mask = 1` (`world_static` only) plus conservative spatial separation (`5.8 m` stop / `12.0 m` slow).
- **Save Compatibility:** `SaveSchema.SAVE_VERSION` remains `2` with no live AI traffic bloat in saves.
- **Indian Left-Hand Traffic:** `eb: -Z`, `wb: +Z`, `sb: +X`, `nb: -X`; cars strictly blocked from narrow `5.0 m` / motorcycle-only segments.
- **No Heavy Physics:** Zero `RigidBody3D`, zero `VehicleBody3D`, zero per-frame raycasts across `scripts/traffic/`.

# Traffic Optimization & Settings Integration — Shuklaganj Streets

**Phase:** 7 — Stage 8  
**Sources:** `scripts/traffic/traffic_lod_scheduler.gd`, `scripts/traffic/traffic_manager.gd`, `scripts/utils/mobile_control_math.gd`, `scripts/managers/settings_manager.gd`

## Settings-Driven Caps (Single Source of Truth)
| Tier | Max Active Vehicles | Shadows on Traffic |
|---|---:|---|
| `low` | `3` | `OFF` |
| `medium` | `6` | `OFF` |
| `high` | `10` | `ON` |

## Distance-Based Staggered Simulation
- **NEAR (`<= 45 m`):** Updated every physics tick.
- **MEDIUM (`45–95 m`):** Updated 1 in 2 ticks with accumulated `dt`.
- **FAR (`> 95 m`, `12 m` hysteresis):** Updated 1 in 4 ticks with accumulated `dt`; recycled past `175 m`.

## Device Profiling Status
On-device Android profiling (FPS, PSS RAM, draw calls) is **BLOCKED / NOT TESTED** in this container because Godot 4.3-stable CLI and Android hardware are unavailable. Use `TrafficManager.get_perf_snapshot()` on-device to capture tier, active/inactive pool counts, LOD buckets, junction reservations, and active audio voices.

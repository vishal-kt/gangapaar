# Traffic Rules & Intersections — Shuklaganj Streets

**Phase:** 7 — Stage 5  
**Source:** `scripts/traffic/junction_controller.gd`, `scripts/traffic/traffic_signal_visual.gd`

## Controlled Junctions (Exact Stage 2 Metadata)
1. **`junc_bazaar_central`** (`signal`):
   - Phases: EW `GREEN` (10.0 s) → `AMBER` (2.5 s) → `ALL_RED` (1.5 s) → NS `GREEN` (10.0 s) → `AMBER` (2.5 s) → `ALL_RED` (1.5 s).
   - Approaching vehicles stop before the `5.5 m` stop-line zone on `RED` or distant `AMBER`.
   - Committed vehicles (`< 1.2 m` at `> 2.5 m/s` on `AMBER`) or vehicles already holding a reservation keep clearing safely even after the signal turns `RED`.
2. **`junc_mohalla_cross`** (`priority`):
   - Priority axis: `ns` (matches `road_network.json`).
   - Non-priority EW vehicles yield briefly (`0.8 s`) at the stop line and proceed once clear, with FIFO ordering and `4.5 s` deadlock promotion.

## Anti-Deadlock & Conflict Rules
- Reservation table tracks `{ junction_id, axis, entered_at }` with automatic `8.0 s` stale-reservation expiry.
- Zero per-frame raycasts.
- Indian left-hand traffic and motorcycle-only restrictions (`seg_market_n_nb`, `seg_dirt_n_sb`, Mohalla EW lanes) remain strictly enforced.

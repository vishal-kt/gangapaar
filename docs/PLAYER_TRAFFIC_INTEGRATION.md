# Player Traffic Interaction & Pooled Audio — Shuklaganj Streets

**Phase:** 7 — Stage 7  
**Sources:** `scripts/traffic/traffic_player_awareness.gd`, `scripts/traffic/traffic_audio_pool.gd`

## Safety & Gameplay Guarantees
- **Player Motorcycle Protection:** Player `scenes/vehicles/motorcycle.tscn` keeps `collision_layer = 8`, `collision_mask = 21` untouched. AI vehicles use conservative forward corridor separation (`5.8 m` stop / `12.0 m` slow) so parked and moving player motorcycles are never pushed, damaged, deleted, or displaced.
- **Player & Lead-Vehicle Yielding:** AI yields smoothly to players on foot (`5.0 m` stop / `11.0 m` slow) and leading AI vehicles (`5.5 m` stop / `11.5 m` slow) without aggressive overtaking or ignoring Indian LHT lane offsets.
- **Game State Awareness:** Pauses cleanly in `BOOT`, `MAIN_MENU`, `LOADING`, and `PAUSED`; reduces traffic pace cautiously in `DIALOGUE` and `SHOP` overlays.
- **Shared Pooled Audio:** `TrafficAudioPool` caps active traffic audio at **2 reusable `AudioStreamPlayer3D` voices** on `AudioManager.BUS_SFX`, reusing `ProceduralSfx`'s `engine_idle` loop with inverse-distance attenuation (`28.0 m` max range). Stops cleanly on pause, mute, or deactivation.

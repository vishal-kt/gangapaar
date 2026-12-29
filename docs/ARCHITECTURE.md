# Shuklaganj Streets — Technical Architecture Document

> **Engine & Tooling Truthfulness Note:** This project is architected exclusively for **Godot 4.x (GDScript 2.0, Mobile renderer)** with **Blender (glTF 2.0)** assets and **Godot Android export** (APK/AAB). Google AI Studio's native Kotlin/Gradle Android container does **not** compile or export Godot projects; we use this workspace to design, generate, review, and version the Godot `res://` files (`project.godot`, `scenes/`, `scripts/`, `data/`, `docs/`), which you open, run, profile, and export in Godot 4.x.

- **Document Version:** 0.7.9 (Phases 1–6.5 + Phase 7 Complete Stages 1–9 Living Town & Traffic Ecosystem; static audit passed 0 errors, runtime-testing-pending)
- **Pinned Engine Version:** **Godot 4.3-stable** (`config_version=5`, `Mobile` renderer — do not silently upgrade)
- **Target Setting:** Fictionalized small-town Uttar Pradesh inspired by Shuklaganj & Maswasi (editable layout; nine initial landmarks treated as starter content categories, not a complete representation of the real town)
- **World Footprint Policy:** Initial **3 × 3** grid (`96 m × 96 m` chunks = `288 m × 288 m`) is strictly an **expandable starting area**, never a hard-coded limit — new chunks can be added in any `(cx, cz)` direction via `world_chunks.json` without rewriting `WorldManager`.
- **Platform:** Android 8.0+ (API 26+), Landscape locked (`sensor_landscape`), ARM64-v8a primary
- **Offline Guarantee:** 100% offline runtime — zero network permissions, zero login/auth, zero cloud APIs, zero runtime AI APIs.

---

## 1. Technical Architecture Overview

### 1.1 Design Principles & Verification Gates
1. **Data-Driven Core:** Missions, NPC profiles, schedules, dialogues, shops, and chunk manifests live in versioned JSON under `res://data/`. GDScript systems interpret data; content changes never require rewriting gameplay logic.
2. **Event-Decoupled Systems:** Subsystems communicate downward via direct typed references from orchestrators and upward/sideways via a lightweight `EventBus` autoload of typed signals.
3. **Mobile-First Performance:** Every decision (chunk size, draw-call ceiling, physics tick rate, simplified collisions, ASTC/ETC2 textures, object pooling, distance-culled shadows) is derived from the mid-range/low-end Android frame budget.
4. **Recoverable Offline Persistence:** Atomic temp-file writes, SHA-256 integrity checks, automatic `.bak` fallback, and forward schema migrations protect player progress across force-kills and low-battery shutdowns.
5. **Greybox & Verification Before Complexity:** Every mechanic and chunk validates with primitives before Blender glTF art. Before scaling complex systems, we explicitly verify: (a) `NavigationRegion3D` stitching across adjacent chunks, (b) threaded chunk load/unload stability, and (c) save recovery & world-state persistence.

### 1.2 Engine & Rendering Configuration
| Setting | Choice | Rationale |
|---|---|---|
| Engine | **Godot 4.3-stable** (pinned) | Mature Mobile renderer, `ResourceLoader` threading, reliable Android export templates, `NavigationServer3D` improvements |
| Language | GDScript 2.0 (strict static typing enforced) | Fast iteration, zero C# Android export overhead, small APK size |
| Renderer | **Mobile** (Vulkan Mobile); **Compatibility** (GLES3) fallback preset if testing reveals older GPU driver bugs | Balances shadows/materials with predictable mid-range Android perf |
| Physics Engine | Godot Physics 3D (60 Hz default, drop to **30 Hz** on Low preset if CPU-bound) | Built-in, deterministic enough for town exploration & arcade motorcycle physics |
| Physics Layers | Named bitmasks (see §1.3) | Zero unnecessary collision pair checks |
| Texture Compression | VRAM Compressed: **ASTC 6x6 / 8x8** (primary), **ETC2** fallback | Cuts GPU memory 4–6× versus uncompressed RGBA |
| Anti-Aliasing | Disabled on Low; FXAA on Medium (avoid MSAA on tile-based mobile GPUs unless benchmarked) | Preserves fill-rate on Adreno/Mali GPUs |
| Shadows | 1 DirectionalLight3D (sun) with 2 cascades max, 1024 px shadow atlas (Low: baked/contact blob shadows or 512 px 1-cascade) | Shadows are the #1 mobile GPU cost |

### 1.3 Physics Layer Allocation
| Layer # | Name | Used By |
|---|---|---|
| 1 | `world_static` | Terrain, road slabs, buildings, compound walls |
| 2 | `player` | Player `CharacterBody3D` |
| 3 | `npc` | NPC `CharacterBody3D` |
| 4 | `vehicle` | Motorcycle (`VehicleBody3D` / custom arcade rigid body) |
| 5 | `props_dynamic` | Crates, handcarts, cones (pooled, sleeping by default) |
| 6 | `interactable` | `Area3D` triggers on NPCs, shops, temples, pickups, vehicles |
| 7 | `camera_blocker` | Walls/buildings/roofs queried by camera `SpringArm3D` (excludes small poles & foliage) |
| 8 | `mission_zone` | `Area3D` checkpoints, delivery drop-offs, landmark discovery volumes |

### 1.4 High-Level Layer Architecture
```text
┌─────────────────────────────────────────────────────────────────────────┐
│                           PRESENTATION LAYER                            │
│  MainMenu · HUD (Joystick, Actions, Prompts, Tracker) · Map · Dialogue  │
│  Pause · Settings · Shop Panel · Vehicle Controls                       │
└───────────────────────────────┬─────────────────────────────────────────┘
                                │ signals / read-only snapshots
┌───────────────────────────────▼─────────────────────────────────────────┐
│                         ORCHESTRATION LAYER                             │
│  GameManager (lifecycle/state) · EventBus (signals) · InputManager      │
│  AudioManager · SettingsManager · SaveManager                           │
└──────┬────────────┬─────────────┬──────────────┬──────────────┬─────────┘
       │            │             │              │              │
┌──────▼──────┐ ┌───▼─────┐ ┌─────▼──────┐ ┌─────▼──────┐ ┌─────▼──────┐
│ World       │ │ Player  │ │ NPC &      │ │ Mission &  │ │ Vehicle &  │
│ ChunkLoader │ │ & Camera│ │ Dialogue   │ │ Progression│ │ Inventory  │
│ + Landmark  │ │ + Inter-│ │ + Schedule │ │ + Economy  │ │ + Shops    │
│   Registry  │ │   action│ │ + Spawner  │ │ + Unlocks  │ │            │
└──────┬──────┘ └───┬─────┘ └─────┬──────┘ └─────┬──────┘ └─────┬──────┘
       │            │             │              │              │
┌──────▼────────────▼─────────────▼──────────────▼──────────────▼─────────┐
│                         DATA & PERSISTENCE LAYER                        │
│  res://data/*.json (read-only definitions)                              │
│  user://saves/*.json (versioned save, .bak, atomic write)               │
│  user://settings.cfg (ConfigFile)                                       │
└─────────────────────────────────────────────────────────────────────────┘
```

### 1.5 Initial Fictionalized Landmark Registry (Phase 1–5 Map Seed)
All positions live in `res://data/locations/landmarks.json` so the map can be edited manually without touching code. Coordinate origin `(0, 0, 0)` sits at the **Main Bazaar Crossroad** (Chunk `(0, 0)`).

| ID | Landmark Name | Chunk `(cx, cz)` | Role / Gameplay Hooks |
|---|---|---|---|
| `loc_bazaar_market` | Local Market (Central Bazaar) | `(0, 0)` | Hub crossroad, pedestrians, roadside stalls, starting area |
| `loc_ganga_raam_dhaba` | Ganga Raam Dhaba | `(0, 0)` | Main mission giver, food/stamina recovery, delivery pickup |
| `loc_kirana_store` | Kirana Store | `(0, 0)` | Buy/sell everyday goods, parcel pickup, shopkeeper NPC |
| `loc_bholenath_sweets` | Bholenath Sweets | `(0, 0)` | Sweet box deliveries, dialogue hub, shopkeeper NPC |
| `loc_main_road` | Main Road Corridor | `(-1,0),(0,0),(1,0)` | Primary paved road for motorcycle riding & navigation |
| `loc_gokul_baba_temple` | Gokul Baba Temple | `(1, 0)` | Quiet courtyard, priest/resident NPCs, exploration & bell interaction |
| `loc_local_school` | Local School | `(-1, 0)` | Teacher & student NPCs, daytime schedule, study/delivery quests |
| `loc_residential_houses` | Residential Mohalla | `(0, 1)` | Narrow lanes, boundary walls, residents, home spawn point |
| `loc_countryside_fields` | Countryside & Fields | `(1, 1)`, `(0, -1)` | Dirt tracks, mustard/wheat low-poly clumps, open riding area |

*(Initial playable footprint: **3 × 3 chunks = 9 chunks**, each **96 m × 96 m**, covering **288 m × 288 m** — dense enough to feel alive on foot and by motorcycle, small enough to finish Phase 1–6 cleanly before expanding outward.)*

---

## 2. Detailed Project Folder Structure

```text
res://
├── project.godot                     # Autoloads, input map, physics layers, Mobile renderer, Android presets
├── export_presets.cfg                # Local Android APK/AAB export preset (never commit keystores)
├── scenes/
│   ├── boot/
│   │   ├── bootstrap.tscn            # Entry scene: loads settings, data registries, routes to MainMenu
│   │   └── main_world.tscn           # Active gameplay root (WorldRoot, Player, Camera, Pools, UI CanvasLayer)
│   ├── player/
│   │   ├── player.tscn               # CharacterBody3D + CapsuleShape3D + MeshRoot + AnimationTree + InteractionDetector
│   │   └── camera_rig.tscn           # Pivot Node3D + SpringArm3D + Camera3D
│   ├── vehicles/
│   │   └── motorcycle.tscn           # Arcade motorcycle controller + seat marker + mount Area3D + audio emitters
│   ├── world/
│   │   ├── chunk_base.tscn           # Template inherited by all town chunks
│   │   ├── chunks/
│   │   │   ├── chunk_0_0.tscn        # Bazaar, Ganga Raam Dhaba, Kirana Store, Bholenath Sweets
│   │   │   ├── chunk_1_0.tscn        # Gokul Baba Temple & eastern main road
│   │   │   ├── chunk_-1_0.tscn       # Local School & western main road
│   │   │   ├── chunk_0_1.tscn        # Residential mohalla
│   │   │   ├── chunk_0_-1.tscn       # Northern dirt road & fields
│   │   │   └── ...                   # Remaining outer ring chunks (3×3 initial grid)
│   │   ├── buildings/                # Reusable modular Indian small-town building scenes
│   │   │   ├── dhaba_ganga_raam.tscn
│   │   │   ├── shop_kirana.tscn
│   │   │   ├── shop_bholenath_sweets.tscn
│   │   │   ├── temple_gokul_baba.tscn
│   │   │   ├── school_building.tscn
│   │   │   ├── house_single_a.tscn
│   │   │   └── house_double_b.tscn
│   │   └── sky_lighting.tscn         # DirectionalLight3D, WorldEnvironment (mobile-tuned procedural sky)
│   ├── npcs/
│   │   ├── npc_base.tscn             # Reusable CharacterBody3D + NavigationAgent3D + Interactable + AnimationPlayer
│   │   └── npc_visuals/              # Swappable low-poly outfit/mesh presets by role
│   ├── missions/
│   │   ├── mission_marker.tscn       # Floating/ground chevron beacon (pooled, distance-faded)
│   │   └── pickup_item.tscn          # World collectible with Interactable component
│   ├── ui/
│   │   ├── main_menu.tscn            # New Game / Continue / Settings / Quit
│   │   ├── game_hud.tscn             # Touch joystick, action buttons, prompt, mission tracker, money/XP
│   │   ├── pause_menu.tscn           # Resume / Save / Settings / Main Menu
│   │   ├── settings_menu.tscn        # Graphics tier, sensitivity, audio, control layout
│   │   ├── dialogue_panel.tscn       # Speaker portrait placeholder, text, branching choice buttons
│   │   ├── map_overlay.tscn          # 2D stylized town map with landmarks, player dot, mission pin
│   │   ├── shop_panel.tscn           # Offline item buy/sell list using JSON shop definitions
│   │   ├── vehicle_hud.tscn          # Throttle, brake/reverse, left/right steer, exit button
│   │   └── components/
│   │       ├── virtual_joystick.tscn
│   │       └── toast_notification.tscn
│   └── props/                        # Low-poly reusable props with simple collision
│       ├── handcart_thela.tscn
│       ├── tea_bench.tscn
│       ├── electric_pole.tscn
│       ├── water_tank.tscn
│       ├── tree_neem.tscn
│       └── shop_awning.tscn
├── scripts/
│   ├── managers/
│   │   ├── event_bus.gd              # Autoload: typed signal hub
│   │   ├── game_manager.gd           # Autoload: game state enum, scene transitions, pause, clock
│   │   ├── data_registry.gd          # Autoload: parses & caches res://data/*.json + schema validation
│   │   ├── save_manager.gd           # Autoload: atomic save/load, backup recovery, migration
│   │   ├── settings_manager.gd       # Autoload: user://settings.cfg + graphics tier applier
│   │   ├── audio_manager.gd          # Autoload: pooled SFX, ambient town bed, volume buses
│   │   ├── progression_manager.gd    # Autoload: XP, level curve, money, inventory, unlocks, achievements
│   │   └── input_manager.gd          # Autoload: unifies touch joystick/buttons & desktop debug keys
│   ├── player/
│   │   ├── player_controller.gd      # CharacterBody3D movement, sprint, jump, slope handling, state machine
│   │   ├── player_animator.gd        # Maps movement state -> AnimationTree parameters
│   │   ├── interaction_detector.gd   # Selects best nearby Interactable by distance + facing dot product
│   │   └── interactable.gd           # Reusable Area3D component attached to NPCs, shops, doors, items, bike
│   ├── camera/
│   │   └── third_person_camera.gd    # Touch-drag yaw/pitch, smoothing, SpringArm3D collision, vehicle transition
│   ├── world/
│   │   ├── world_manager.gd          # Orchestrates chunk grid, active radius, player chunk tracking
│   │   ├── chunk_loader.gd           # Background threaded loader/unloader queue + memory cap
│   │   ├── chunk_data.gd             # Script attached to chunk root (ID, bounds, spawn markers, nav region)
│   │   ├── time_of_day.gd            # Lightweight integer-minute town clock (drives NPC schedules & sun angle)
│   │   └── world_state_store.gd      # Tracks runtime deltas (collected pickups, unlocked gates) for save/unload
│   ├── npcs/
│   │   ├── npc_controller.gd         # Offline FSM: IDLE, WALK, TALK, REACT, SCHEDULE_WAIT
│   │   ├── npc_spawner.gd            # Global cap & pooled spawning using active chunk spawn points
│   │   ├── npc_schedule.gd           # Evaluates routine waypoints by town hour
│   │   └── dialogue_runner.gd        # Walks offline JSON dialogue trees, triggers conditions/rewards
│   ├── missions/
│   │   ├── mission_manager.gd        # Active/available/completed state machine & objective evaluation
│   │   ├── mission_objective.gd      # Pure evaluators (reach_zone, talk_npc, collect, deliver, discover)
│   │   └── mission_marker_pool.gd    # Reuses 3D beacons for active objectives
│   ├── vehicles/
│   │   ├── vehicle_base.gd           # Abstract mount/dismount, occupant ref, damage/reset safety
│   │   ├── motorcycle_controller.gd  # Arcade suspension rays, lean, throttle/brake/steer tuned for touch
│   │   └── vehicle_manager.gd        # Tracks active vehicle state & mounting transition lock
│   ├── save/
│   │   ├── save_schema.gd            # Schema version constant, default dictionary factory, validator
│   │   └── save_migrator.gd          # Pure functions: migrate_v1_to_v2(...), etc.
│   ├── ui/
│   │   ├── hud_controller.gd
│   │   ├── virtual_joystick.gd       # Multi-touch safe (tracks finger index separately from camera drag)
│   │   ├── dialogue_ui.gd
│   │   ├── map_overlay_ui.gd
│   │   ├── shop_ui.gd
│   │   ├── main_menu_ui.gd
│   │   ├── pause_menu_ui.gd
│   │   ├── settings_ui.gd
│   │   └── vehicle_hud_ui.gd
│   └── utils/
│       ├── json_loader.gd            # Safe JSON parsing with error logging
│       └── math_utils.gd             # Chunk coordinate helpers, angle wrap, damping
├── data/
│   ├── missions/
│   │   ├── main_missions.json
│   │   └── side_missions.json
│   ├── dialogue/
│   │   ├── dhaba_owner.json
│   │   ├── kirana_shopkeeper.json
│   │   ├── sweets_shopkeeper.json
│   │   ├── temple_priest.json
│   │   ├── school_teacher.json
│   │   └── residents_generic.json
│   ├── locations/
│   │   ├── landmarks.json
│   │   ├── world_chunks.json         # Manifest mapping (cx, cz) -> scene path, biome, neighbors
│   │   └── shops.json                # Shop inventories & prices
│   ├── npc_profiles/
│   │   └── npcs.json                 # IDs, names, roles, schedules, dialogue file refs, visual preset
│   ├── items/
│   │   └── items.json                # Item definitions (food, parcels, sweets, collectibles)
│   └── progression/
│       └── progression_config.json   # XP curve, achievements, unlock tables
├── assets/
│   ├── models/                       # Blender glTF 2.0 (.glb) exports organized by buildings/props/characters/vehicles
│   ├── textures/                     # Shared texture atlases (trim sheets for walls/shutters/signs)
│   ├── audio/                        # Compressed OGG (ambient/music) & WAV/OGG SFX (footsteps, horn, bell, UI)
│   └── animations/                   # Shared humanoid animation library (.res)
├── tests/
│   ├── run_tests.gd                  # Headless SceneTree test runner (`godot --headless -s tests/run_tests.gd`)
│   ├── test_json_schemas.gd          # Validates all data/*.json cross-references (IDs, dialogue links, chunks)
│   ├── test_mission_engine.gd        # Pure logic tests for objective progression, rewards, failure/restart
│   ├── test_save_system.gd           # Tests atomic write, corruption recovery from .bak, version migration
│   └── test_chunk_math.gd            # Tests world_pos <-> chunk_coord and ring-diff load/unload sets
└── docs/
    ├── ARCHITECTURE.md               # This document
    ├── CHANGELOG.md                  # Phase-by-phase changelog
    ├── ASSET_PIPELINE.md             # (Phase 5+) Blender scale, pivot, glTF & collider naming rules
    └── TEST_CHECKLIST.md             # (Phase 1+) Per-phase Android device QA checklist
```

---

## 3. Scene Hierarchy

### 3.1 Autoload Singletons (always resident, registered in `project.godot`)
Order matters — no upward dependencies during `_ready()`:
1. `EventBus` (`scripts/managers/event_bus.gd`) — pure signal definitions
2. `SettingsManager` (`scripts/managers/settings_manager.gd`) — loads `user://settings.cfg`
3. `DataRegistry` (`scripts/managers/data_registry.gd`) — loads & validates `res://data/*.json`
4. `ProgressionManager` (`scripts/managers/progression_manager.gd`) — level, XP, money, inventory, unlocks
5. `SaveManager` (`scripts/managers/save_manager.gd`) — save/load/migrate/backup
6. `AudioManager` (`scripts/managers/audio_manager.gd`) — audio buses & pooled SFX players
7. `InputManager` (`scripts/managers/input_manager.gd`) — unified virtual touch + desktop debug input
8. `GameManager` (`scripts/managers/game_manager.gd`) — top-level FSM (`BOOT`, `MAIN_MENU`, `PLAYING`, `DIALOGUE`, `SHOP`, `PAUSED`, `LOADING`)

### 3.2 Active Gameplay Scene Tree (`scenes/boot/main_world.tscn`)
```text
MainWorld (Node3D)
├── SkyLighting (sky_lighting.tscn)
│   ├── SunLight (DirectionalLight3D)
│   └── WorldEnvironment (WorldEnvironment)
├── WorldManager (Node3D, script: world_manager.gd)
│   ├── ChunkLoader (Node, script: chunk_loader.gd)
│   ├── WorldStateStore (Node, script: world_state_store.gd)
│   ├── TimeOfDay (Node, script: time_of_day.gd)
│   ├── LoadedChunks (Node3D)              # Dynamically parented chunk scenes
│   └── MissionMarkerPool (Node3D)         # Pooled 3D beacons
├── Actors (Node3D)
│   ├── Player (player.tscn)
│   │   ├── CollisionShape3D (CapsuleShape3D: r=0.35, h=1.75)
│   │   ├── VisualRoot (Node3D)            # Mesh + Skeleton3D + AnimationTree
│   │   ├── InteractionDetector (Area3D)   # Radius 2.8 m, mask: interactable
│   │   └── AudioFeet (AudioStreamPlayer3D)
│   ├── CameraRig (camera_rig.tscn)
│   │   └── YawPivot (Node3D)
│   │       └── PitchPivot (Node3D)
│   │           └── SpringArm3D (mask: camera_blocker)
│   │               └── Camera3D (near=0.2, far=260m Low / 380m Med)
│   ├── NPCs (Node3D)
│   │   └── NpcSpawner (Node, script: npc_spawner.gd)
│   │       └── ActivePool (Node3D)        # Pre-instanced NPC scenes recycled across chunks
│   └── Vehicles (Node3D)
│       └── VehicleManager (Node, script: vehicle_manager.gd)
│           └── Motorcycle (motorcycle.tscn)
├── GameplaySystems (Node)
│   ├── MissionManager (Node, script: mission_manager.gd)
│   └── DialogueRunner (Node, script: dialogue_runner.gd)
└── UILayer (CanvasLayer, layer=10)
    ├── GameHUD (game_hud.tscn)
    ├── VehicleHUD (vehicle_hud.tscn)
    ├── DialoguePanel (dialogue_panel.tscn)
    ├── ShopPanel (shop_panel.tscn)
    ├── MapOverlay (map_overlay.tscn)
    ├── PauseMenu (pause_menu.tscn)
    ├── SettingsMenu (settings_menu.tscn)
    └── ToastLayer (Control)
```

### 3.3 Standardized Chunk Scene Template (`scenes/world/chunk_base.tscn`)
```text
ChunkBase (Node3D, script: chunk_data.gd)
├── NavigationRegion3D                     # Pre-baked chunk NavigationMesh (aligned to 96×96 m border)
│   ├── Terrain (StaticBody3D)             # Flat/gentle ground mesh + simple box/heightfield collider
│   ├── Roads (Node3D)                     # Low-poly road slabs + curbs
│   └── Buildings (Node3D)                 # Modular building instances (simple box colliders)
├── Props (Node3D)                         # MultiMeshInstance3D batches + static props
├── Foliage (Node3D)                       # Instanced neem trees, crop patches (no collision or tiny trunk cylinder)
├── Interactables (Node3D)                 # Temple bell, shop doors, notice boards, mission pickups
├── MissionZones (Node3D)                  # Area3D checkpoints / landmark discovery triggers
└── SpawnPoints (Node3D)
    ├── NPCSpawns (Node3D)                 # Marker3D nodes tagged with role & schedule group
    └── VehicleSpawns (Node3D)             # Marker3D parking spots
```

---

## 4. Core System Dependencies

Dependency graph is strictly **acyclic** (no circular `preload` or direct bi-directional node lookups):

```text
EventBus  ────────────────────────────────────────────────────── (zero deps)
SettingsManager ──────────────────────────────────────────────── EventBus
DataRegistry ─────────────────────────────────────────────────── JsonLoader
ProgressionManager ───────────────────────────────────────────── DataRegistry, EventBus
AudioManager ─────────────────────────────────────────────────── SettingsManager, EventBus
InputManager ─────────────────────────────────────────────────── SettingsManager
SaveManager ──────────────────────────────────────────────────── SaveSchema, SaveMigrator, DataRegistry, ProgressionManager, EventBus
GameManager ──────────────────────────────────────────────────── SaveManager, SettingsManager, InputManager, EventBus

WorldStateStore ──────────────────────────────────────────────── EventBus
TimeOfDay ────────────────────────────────────────────────────── EventBus
ChunkLoader ──────────────────────────────────────────────────── DataRegistry, EventBus
WorldManager ─────────────────────────────────────────────────── ChunkLoader, WorldStateStore, TimeOfDay, DataRegistry, EventBus

InteractionDetector / Interactable ───────────────────────────── EventBus
PlayerController ─────────────────────────────────────────────── InputManager, InteractionDetector, EventBus
ThirdPersonCamera ────────────────────────────────────────────── InputManager, SettingsManager, EventBus

DialogueRunner ───────────────────────────────────────────────── DataRegistry, ProgressionManager, EventBus
NpcController / NpcSpawner ───────────────────────────────────── DataRegistry, TimeOfDay, WorldManager (read-only spawn points), EventBus

MissionManager ───────────────────────────────────────────────── DataRegistry, ProgressionManager, WorldStateStore, EventBus
VehicleManager / MotorcycleController ────────────────────────── InputManager, PlayerController (seat anchor), EventBus

UI Controllers (HUD, Map, Dialogue, Shop, Pause, Settings) ───── Read snapshots / call GameManager|InputManager|DialogueRunner|MissionManager; listen to EventBus
```

**Strict Rule:** Gameplay scripts never reach into `UI` nodes. `UI` never mutates world chunks, NPC internals, or save files directly — it emits intent (e.g. `MissionManager.start_mission(id)`, `DialogueRunner.choose_option(index)`, `SaveManager.save_game()`).

---

## 5. World Chunk-Loading Design

### 5.1 Coordinate System & Grid Math
- **Chunk Size:** `CHUNK_SIZE = 96.0` meters (`X` and `Z`).
- **World-to-Chunk:** `Vector2i(floori(pos.x / CHUNK_SIZE), floori(pos.z / CHUNK_SIZE))`
- **Chunk Center:** `Vector3((cx + 0.5) * CHUNK_SIZE, 0.0, (cz + 0.5) * CHUNK_SIZE)`
- Initial playable region: `cx ∈ [-1, 1]`, `cz ∈ [-1, 1]` (9 chunks total, expandable indefinitely to 5×5 or 7×7 via `world_chunks.json`).

### 5.2 Loading Radius Policy (by Graphics Tier)
| Ring | Distance (Chebyshev) | Low (4 GB RAM) | Medium (6–8 GB RAM) |
|---|---|---|---|
| **Active (Full)** | `≤ 1` | Current + up to 4 nearest neighbors (or 3×3 with culled props) | Full **3 × 3** ring (9 chunks max) |
| **Warm Buffer** | `= 2` (when map expands) | Unloaded (distance fog hides border) | Optional low-detail outer shell / skybox hills |
| **Unload Hysteresis** | `> active_radius` **and** player ≥ 12 m past border | Freed with `queue_free()` | Freed with `queue_free()` |

> **Hysteresis prevents thrashing:** If the player walks back and forth across a chunk seam, the chunk does not reload every second.

### 5.3 Threaded Load/Unload Lifecycle
1. Player enters a new chunk → `WorldManager` computes `desired_set - loaded_set` (load queue, sorted nearest-first) and `loaded_set - desired_set` (unload candidates passing hysteresis).
2. `ChunkLoader` calls `ResourceLoader.load_threaded_request(chunk_path, "PackedScene")`.
3. Max **1 chunk instantiates per frame** (or time-sliced sub-step) on the main thread when status returns `THREAD_LOAD_LOADED`, preventing frame-hitched spikes while driving the motorcycle.
4. When a chunk finishes attaching:
   - `WorldStateStore` applies saved deltas (e.g., disables already-collected pickups, opens unlocked gates).
   - Emits `EventBus.chunk_loaded(chunk_coord, chunk_data)`.
   - `NpcSpawner` registers its spawn markers; `MissionManager` activates any markers/zones inside it.
5. Before unloading a chunk:
   - Emits `EventBus.chunk_unloading(chunk_coord)`.
   - `NpcSpawner` returns NPCs rooted in that chunk to the inactive pool (never destroys active mission-critical NPCs — those temporarily park or stay flagged persistent).
   - `WorldStateStore` snapshots any runtime mutations inside the chunk.
   - Calls `queue_free()` on the chunk root and releases references cleanly.

### 5.4 Navigation Stitching
- Each chunk contains a pre-baked `NavigationRegion3D` covering its `96×96 m` interior with edge margins aligned to road widths (4–6 m main roads, 2.5–3.5 m mohalla lanes).
- Godot's `NavigationServer3D` merges adjacent `NavigationRegion3D` edges automatically when `edge_connection_margin` (set to `0.5 m`) matches across boundaries.
- NPC long-range schedules use coarse waypoint hops across chunk centers when the destination chunk is unloaded; when the target chunk loads, `NavigationAgent3D` takes over locally.

### 5.5 Map Expansion & Manual Editing
- Town layout is defined in `res://data/locations/world_chunks.json` and `landmarks.json`.
- Developers/designers edit individual `.tscn` chunk files independently in the Godot editor without merge conflicts across the whole map.
- Outer-boundary visual dressing uses low-poly countryside mounds, distant tree lines, and subtle distance fog so the world never drops into a void.

---

## 6. Player & NPC Architecture

### 6.1 Player Controller (`scripts/player/player_controller.gd`)
- Node: `CharacterBody3D` (`floor_max_angle = 45°`, `floor_snap_length = 0.25`).
- Configurable `@export` tuning resource (`PlayerConfig`):
  - `walk_speed = 3.2 m/s`, `run_speed = 5.8 m/s`, `acceleration = 14.0`, `deceleration = 16.0`
  - `jump_velocity = 5.8 m/s`, `gravity = 16.0 m/s²` (snappier arcade feel than 9.8)
  - `turn_speed = 11.0 rad/s` (smoothly faces camera-relative movement vector)
- **Finite State Machine:** `IDLE`, `WALK`, `RUN`, `JUMP_ASCEND`, `FALL`, `INTERACTING`, `MOUNTED` (locks capsule & delegates input to `MotorcycleController`).
- **Camera-Relative Movement:** Projects `Camera3D` forward/right onto the XZ plane so joystick up always pushes away from the viewer.

### 6.2 Third-Person Camera (`scripts/camera/third_person_camera.gd`)
- Hierarchy: `YawPivot` → `PitchPivot` → `SpringArm3D` → `Camera3D`.
- **Touch Controls:** Dedicated right-side touch-drag zone (ignores finger index owned by the left virtual joystick so players can run and rotate camera simultaneously).
- **Collision Avoidance:** `SpringArm3D` uses `camera_blocker` layer (walls/buildings/ground) with a small `SphereShape3D` margin (`0.25 m`) so the camera never clips into buildings.
- **Pitch Clamp:** `-25°` (look down) to `+60°` (look up), adjustable touch sensitivity in `SettingsManager`.
- **Vehicle Mode:** Smoothly lerps spring length (`4.8 m` on foot → `6.4 m` on motorcycle), height offset, and slight FOV boost (`60°` → `68°`) with gentle auto-follow yaw behind moving bike (user drag overrides immediately).
- **Aspect Ratios:** `keep_aspect = KEEP_HEIGHT` with anchored/safe-area UI margins for notched/pill-cutout Android screens (`DisplayServer.get_display_safe_area()`).

### 6.3 Unified Interaction System
- Every interactive object attaches `Interactable` (`Area3D`, layer `interactable`) exporting:
  - `interaction_id: String`
  - `interaction_type: enum { TALK, SHOP, TEMPLE, PICKUP, MISSION, VEHICLE, DOOR }`
  - `prompt_label: String` (e.g., `"Talk to Ganga Raam"`, `"Ride Motorcycle"`, `"Ring Temple Bell"`)
  - `priority: int` (vehicles/mission NPCs outrank ambient flavor)
- `InteractionDetector` on the player evaluates overlapping interactables at **10 Hz** (not every physics frame) scoring by `(distance, facing alignment, priority)` and emitting `EventBus.focused_interactable_changed(interactable)`.
- Pressing the single context-sensitive **Interact** mobile button executes `interactable.interact(player)`.

### 6.4 Offline NPC Architecture
- **Roles:** `resident`, `shopkeeper`, `teacher`, `student`, `pedestrian`, `driver` (driver activated in Phase 8 traffic pass).
- **Global Simulation Caps:**
  - Low tier: max **12** simultaneously active NPCs (max **6** walking/navigating; others stationary shopkeepers/idle).
  - Medium tier: max **24** simultaneously active NPCs (max **14** navigating).
- **Pooled Spawning (`NpcSpawner`):** Recycles `npc_base.tscn` instances from `ActivePool` as chunks load/unload; swaps visual mesh preset and applies profile from `res://data/npc_profiles/npcs.json`.
- **Offline FSM:** `IDLE`, `WALK`, `TALK`, `REACT` (quick turn/pause/step-aside if player sprints close or honks nearby), `SCHEDULE_WAIT`.
- **Navigation Throttling:** `NavigationAgent3D` repath checks run staggered (`0.25–0.5 s` timer randomized per NPC) to eliminate CPU spikes. Distant NPCs (> 45 m) skip animation updates or halve tick rate.
- **Offline Schedule Evaluation:** Driven by integer town clock (`TimeOfDay`, e.g., 06:00–22:00 loop):
  - `shopkeeper`: stands at dhaba/kirana/sweets stall during open hours, sits near entrance late evening.
  - `teacher` / `student`: at Local School courtyard during school hours, walks home along residential lanes afterward.
  - `resident` / `pedestrian`: strolls bazaar/temple waypoints, rests at benches/temple steps.
- **Offline Dialogue Runner:** Walks JSON node graphs with `conditions` (has item, mission stage, money, level) and `actions` (start mission, advance objective, give item, deduct money, open shop, play sound). Zero internet or LLM calls.

### 6.5 Motorcycle Vehicle System (Phase 6)
- Custom lightweight **arcade raycast motorcycle** (inherits `RigidBody3D` or tuned `CharacterBody3D` with 2-wheel suspension raycasts) — preferred over raw Godot `VehicleBody3D` because two-wheeled vehicles tip over frustratingly on mobile touch controls unless heavily stabilized.
- Features: upright gyro stabilization, visual bank/lean into turns, throttle/brake/reverse, horn SFX, mount/dismount safety check (checks left/right raycast so player never exits inside a wall), and auto-unstuck recovery button on pause menu if ever wedged.

---

## 7. Mission Data Schema (JSON)

Stored in `res://data/missions/main_missions.json` and `side_missions.json`. Separate from `mission_manager.gd`.

### 7.1 Schema Structure
```json
{
  "schema_version": 1,
  "missions": [
    {
      "id": "m_main_001_dhaba_delivery",
      "category": "main",
      "mission_type": "delivery",
      "title": "Morning Tea & Jalebi Run",
      "description": "Pick up fresh jalebis from Bholenath Sweets and deliver them to Ganga Raam Dhaba before the morning rush.",
      "giver_npc_id": "npc_ganga_raam",
      "start_location_id": "loc_ganga_raam_dhaba",
      "unlock_requirements": {
        "min_level": 1,
        "completed_missions": [],
        "unlocked_locations": ["loc_ganga_raam_dhaba"]
      },
      "failure_rules": {
        "time_limit_sec": 0,
        "allow_restart": true,
        "fail_on_vehicle_wreck": false,
        "restart_from": "start"
      },
      "objectives": [
        {
          "id": "obj_01_talk_sweets",
          "type": "interact_npc",
          "label": "Talk to Halwai Ji at Bholenath Sweets",
          "target_npc_id": "npc_bholenath_owner",
          "location_id": "loc_bholenath_sweets",
          "show_marker": true
        },
        {
          "id": "obj_02_collect_jalebi",
          "type": "collect_item",
          "label": "Pick up the warm jalebi box",
          "item_id": "item_jalebi_box",
          "quantity": 1,
          "location_id": "loc_bholenath_sweets",
          "show_marker": true
        },
        {
          "id": "obj_03_deliver_dhaba",
          "type": "deliver_item",
          "label": "Deliver the jalebi box to Ganga Raam Dhaba",
          "target_npc_id": "npc_ganga_raam",
          "item_id": "item_jalebi_box",
          "quantity": 1,
          "location_id": "loc_ganga_raam_dhaba",
          "show_marker": true
        }
      ],
      "rewards": {
        "money": 150,
        "xp": 120,
        "items": [
          { "item_id": "item_masala_chai", "quantity": 1 }
        ],
        "unlock_locations": ["loc_gokul_baba_temple"],
        "unlock_missions": ["m_main_002_temple_bell"],
        "achievements": ["ach_first_delivery"]
      }
    }
  ]
}
```

### 7.2 Supported Objective Types
| `type` | Trigger Source | Required Fields |
|---|---|---|
| `reach_zone` | `Area3D` (`mission_zone`) | `location_id`, `zone_id` |
| `discover_location` | First visit to landmark `Area3D` | `location_id` |
| `interact_npc` | `DialogueRunner` / `Interactable` | `target_npc_id` |
| `collect_item` | `Interactable` pickup / shop purchase | `item_id`, `quantity` |
| `deliver_item` | Turn-in action in `DialogueRunner` | `target_npc_id`, `item_id`, `quantity` |
| `interact_object` | Named world prop (e.g. temple bell) | `object_id`, `location_id` |

### 7.3 Supported Mission Categories
- `main`: Storyline progression across Shuklaganj/Maswasi landmarks.
- `side`: Optional neighborhood favors (Kirana parcel, school notebook drop, temple marigold offering).
- `delivery`, `exploration`, `interaction`: Behavior tags under `mission_type` enabling UI icons & filtering.

---

## 8. Offline Save-Data Schema (JSON)

Save directory: `user://saves/`
- Primary slot: `slot_0.json`
- Atomic staging file: `slot_0.tmp`
- Last-known-good backup: `slot_0.bak`
- Settings (separate, survives new game): `user://settings.cfg`

### 8.1 Save File Schema (`SAVE_VERSION = 1`)
```json
{
  "save_version": 1,
  "checksum_sha256": "hex-string-computed-over-payload",
  "meta": {
    "slot_id": 0,
    "saved_at_unix": 1798196400,
    "playtime_seconds": 1842,
    "active_landmark_label": "Ganga Raam Dhaba"
  },
  "world": {
    "time_of_day_minutes": 540,
    "day_count": 2,
    "collected_world_pickups": ["pickup_coin_bazaar_01"],
    "unlocked_world_states": ["gate_temple_courtyard_open"],
    "vehicle_state": {
      "motorcycle_01": {
        "position": [14.2, 0.4, -6.5],
        "yaw_deg": 90.0,
        "chunk": [0, 0]
      }
    }
  },
  "player": {
    "position": [2.5, 0.1, 4.0],
    "yaw_deg": 180.0,
    "current_chunk": [0, 0],
    "health": 100,
    "max_health": 100,
    "is_mounted": false,
    "mounted_vehicle_id": ""
  },
  "progression": {
    "level": 2,
    "xp": 340,
    "money": 450,
    "inventory": [
      { "item_id": "item_masala_chai", "quantity": 2 }
    ],
    "unlocked_locations": [
      "loc_bazaar_market",
      "loc_ganga_raam_dhaba",
      "loc_kirana_store",
      "loc_bholenath_sweets",
      "loc_gokul_baba_temple"
    ],
    "achievements": ["ach_first_delivery"]
  },
  "missions": {
    "active_mission_id": "m_main_002_temple_bell",
    "active_objective_index": 0,
    "objective_progress": {},
    "completed_mission_ids": ["m_main_001_dhaba_delivery"],
    "failed_mission_ids": [],
    "mission_flags": {
      "spoke_to_ganga_raam_intro": true
    }
  },
  "settings_snapshot": {
    "graphics_tier": "low",
    "camera_sensitivity": 1.0,
    "master_volume": 0.8
  }
}
```

### 8.2 Atomic Write, Integrity & Recovery Flow
1. **Save:** Serialize `payload` → compute `SHA-256` checksum → write to `slot_0.tmp` → `flush()` & close → verify `tmp` parses cleanly → copy existing `slot_0.json` to `slot_0.bak` → rename `slot_0.tmp` over `slot_0.json`.
2. **Load:** Try `slot_0.json` → validate JSON syntax & checksum & `save_version`.
   - If missing or invalid → automatically fall back to `slot_0.bak` and notify player softly (`"Recovered backup save"`).
   - If both corrupted or unreadable → quarantine corrupt files (`slot_0.corrupt.<ts>`), offer fresh New Game start without crashing.
   - If `save_version < CURRENT_VERSION` → run pure sequential migrations (`v1 -> v2 -> ...`) in `save_migrator.gd`.

---

## 9. Android Performance Budget

> **Honest Engineering Note:** These are initial **engineering budgets**, not verified measurements. Every phase ends with on-device testing using Godot's Android profiler + Remote Debug / Monitor stats on real 4 GB and 6–8 GB devices.

### 9.1 Frame-Time Budget
| Target Tier | Frame Rate | Total Frame Budget | CPU Game/Logic | CPU Physics | CPU Render Submit | GPU Raster/Fragment |
|---|---|---|---|---|---|---|
| Low-End (4 GB RAM) | ~30 FPS | **33.3 ms** | ≤ 6 ms | ≤ 4 ms | ≤ 7 ms | ≤ 14 ms (2.3 ms headroom) |
| Mid-Range (6–8 GB RAM) | 30–45 FPS | **22.2–33.3 ms** | ≤ 5 ms | ≤ 3 ms | ≤ 5 ms | ≤ 10 ms |

### 9.2 Rendering, Geometry & Memory Budgets
| Metric | Low Preset (4 GB RAM) | Medium Preset (6–8 GB RAM) |
|---|---|---|
| Resolution Scale (3D viewport) | **0.75×** (UI stays native 1.0×) | **0.9–1.0×** |
| Max Draw Calls / frame | **≤ 120** | **≤ 220** |
| Visible Triangles / frame | **≤ 90k** | **≤ 180k** |
| Texture Memory (VRAM) | **≤ 180 MB** | **≤ 320 MB** |
| Total App RAM (PSS) | **≤ 650 MB** | **≤ 1.0 GB** |
| APK Base Size Target | **≤ 80 MB** (initial playable town) | **≤ 120 MB** (with art & audio) |
| Texture Resolution Caps | Props 512px, Buildings/Atlases 1024px, UI 512–1024px | Props 512–1024px, Atlases 1024–2048px |
| Compression Format | ASTC 6x6 / 8x8 (ETC2 fallback) | ASTC 4x4 / 6x6 |
| Shadow Settings | 1 directional light, 512px atlas, 1 cascade, 35 m dist (or blob shadows) | 1 directional light, 1024px atlas, 2 cascades, 65 m dist |
| Camera Far Clip / Fog | 190 m clip, linear fog starts 110 m | 280 m clip, linear fog starts 170 m |
| Physics Tick Rate | 30 Hz (if needed) / 60 Hz test first | 60 Hz |
| Active NPCs (total / navigating) | 12 / 6 | 24 / 14 |
| Active Vehicles | 1 (player motorcycle) | 1 (later: +4–6 traffic in Phase 8) |

### 9.3 Structural Optimization Tactics
- **Trim Sheets & Shared Materials:** 2–3 shared PBR/albedo-roughness materials per architectural set (brick/plaster, corrugated tin/shutters, painted signs) to keep shader switches & draw calls minimal.
- **Static Mesh Batching / `MultiMeshInstance3D`:** Electric poles, crop rows, neem leaves, wooden stools, and market crates instanced per chunk.
- **Simple Colliders Only:** Never generate trimesh collision from visual building meshes; author box/capsule primitive colliders in chunk/building scenes.
- **Visibility Ranges (`visibility_range_end`):** Small props vanish past 45–60 m; medium props past 90–120 m; buildings stay visible until chunk unload + fog.
- **Texture-Free Prototyping:** Phases 1–4 use simple triplanar or vertex-colored materials so gameplay hits 60 FPS easily before art assets arrive.

---

## 10. Phased Implementation Roadmap

Every phase produces a runnable, testable build with documented test cases, known limitations, and changelog entries. **We do not advance until the current phase passes its exit check.**

| Phase | Goal | Key Deliverables | Exit / Test Criteria |
|---|---|---|---|
| **Phase 0** *(Now — Approval Gate)* | Architecture & Baseline Approval | `ARCHITECTURE.md`, `CHANGELOG.md`, user review & approval | User approves architecture & map footprint |
| **Phase 1** | Core Project & Greybox Player Sandbox | `project.godot`, autoloads (`EventBus`, `GameManager`, `SettingsManager`, `InputManager`), `player.tscn`, `camera_rig.tscn`, `virtual_joystick.tscn`, single test ground chunk (`chunk_0_0` greybox) | Walk/run/jump, multi-touch joystick + camera drag simultaneously, camera doesn't clip through test walls |
| **Phase 2** | Chunk World & Shuklaganj/Maswasi Blockout | `WorldManager`, `ChunkLoader` (threaded), `WorldStateStore`, `TimeOfDay`, `landmarks.json`, `world_chunks.json`, all 9 initial greybox landmarks across 3×3 chunks | Smooth walking across chunk boundaries, no frame freeze during chunk load, correct memory release on unload |
| **Phase 3** | Interaction, Offline NPCs & Dialogue | `Interactable`, `InteractionDetector`, `NpcController`, `NpcSpawner` (pooled), `NavigationRegion3D` bakes, `DialogueRunner`, `dialogue_panel.tscn`, initial Shuklaganj NPC JSONs | Talk to dhaba/kirana/sweets/temple/school NPCs offline, NPCs follow schedules & navigate roads without stacking |
| **Phase 4** | Mission Engine, Progression & Offline Save | `MissionManager`, `mission_marker_pool.tscn`, `ProgressionManager`, `ShopPanel`, `SaveManager` + `SaveMigrator` + automated `tests/` suite, 3 playable missions (main delivery, exploration, side quest) | Complete missions end-to-end, earn money/XP, level up, close & relaunch app → exact state restored; corrupt file test recovers `.bak` |
| **Phase 5** | Full Mobile UI & Town Map | `main_menu.tscn`, `pause_menu.tscn`, `settings_menu.tscn`, `map_overlay.tscn`, toast alerts, safe-area inset handling, Low/Medium graphics toggles | Full New Game / Continue / Save / Pause / Settings / Map loop usable comfortably with thumbs on Android |
| **Phase 6** | Motorcycle System | `motorcycle.tscn`, `motorcycle_controller.gd`, `VehicleManager`, `vehicle_hud.tscn`, mount/dismount safety checks, camera transition | Ride across all 9 chunks, steer/brake smoothly on touch, safely exit near walls, save/load parked bike position |
| **Phase 7** | Blender 3D Asset & Audio Pass | Replace greybox landmarks with optimized `.glb` assets (Dhaba, Kirana, Sweets, Temple, School, Houses, Neem trees, Thelas), shared trim sheets, offline OGG ambient/SFX | Aesthetic identity feels unmistakably like a UP small town while holding draw-call & VRAM budgets |
| **Phase 8** *(Expansion)* | Living Traffic, More Quests & World Expansion | Optional auto-rickshaw/bike traffic, additional side quests, expand grid from 3×3 → 5×5 chunks | Sustained target FPS on target devices with traffic enabled |
| **Phase 9** | Android Profiling, QA & Release Prep | ASTC/ETC2 export audit, real-device FPS/RAM profiling, bug fixes, signed release APK/AAB export guide | Meets 30–45 FPS mid-range / ~30 FPS low-end targets, zero crashes in 30-min offline soak test |

---

## 11. How Every Component Connects (End-to-End Flow Example)

Tracing a real gameplay moment — **"Delivering Jalebis from Bholenath Sweets to Ganga Raam Dhaba"**:

1. **Boot (`GameManager` + `DataRegistry` + `SaveManager`):** Loads `settings.cfg`, parses JSONs (`missions`, `npcs`, `dialogue`, `landmarks`, `items`, `shops`), validates IDs, checks `user://saves/slot_0.json` → routes to `MainMenu`.
2. **Continue (`SaveManager` → `WorldManager` → `Player`):** Restores player coords/chunk, money, XP, inventory, and active mission. `WorldManager` requests `chunk_0_0` and neighbors via `ChunkLoader`. `NpcSpawner` fills spawn points inside loaded chunks.
3. **Approach NPC (`InteractionDetector` → `EventBus` → `GameHUD`):** Player walks up to `npc_bholenath_owner`. `InteractionDetector` detects highest-priority `Interactable`, emits `focused_interactable_changed`, `GameHUD` shows contextual `"Talk to Halwai Ji"` button.
4. **Dialogue & Objective (`DialogueRunner` → `ProgressionManager` → `MissionManager`):** Player taps Interact → `GameManager` enters `DIALOGUE` (pauses player movement, shows `DialoguePanel`). Choosing *"Pick up Ganga Raam's order"* triggers JSON action `give_item(item_jalebi_box)` and emits `dialogue_action_triggered`. `MissionManager` advances `obj_01` → `obj_02` → `obj_03` and moves the pooled 3D beacon to Ganga Raam Dhaba.
5. **Ride Back (`VehicleManager` → `MotorcycleController` → `ThirdPersonCamera` → `VehicleHUD`):** Player interacts with parked motorcycle → player enters `MOUNTED`, HUD swaps to `VehicleHUD`, camera smoothly pulls back. Riding across chunk seams triggers `WorldManager` hysteresis checks seamlessly.
6. **Turn-In & Reward (`MissionManager` → `ProgressionManager` → `SaveManager`):** Talking to `npc_ganga_raam` consumes `item_jalebi_box`, grants ₹150 + 120 XP, unlocks `loc_gokul_baba_temple` + `m_main_002_temple_bell`, displays toast, and triggers an atomic autosave to `slot_0.json`.

---

## 12. Decisions Needed Before Phase 1 Starts

Please confirm or adjust before we write any Phase 1 Godot code:
1. **Approve this architecture & 3×3 (`96 m × 96 m` chunks) initial town footprint?**
2. **Godot version on your machine** (e.g., Godot 4.3, 4.4, or 4.5)? (Ensures our `project.godot` config format version matches cleanly.)
3. **Preferred control layout** (left floating/fixed virtual joystick + right drag camera + stacked Interact/Jump/Sprint buttons)?
4. **Target Android orientation** (Landscape locked — standard for 3D open-world games)?

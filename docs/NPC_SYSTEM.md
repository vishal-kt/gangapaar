# NPC, Interaction & Dialogue System Documentation — Shuklaganj Streets

- **Offline Guarantee:** 100% offline JSON data (`res://data/npc_profiles/npcs.json`, `res://data/dialogue/*.json`, `res://data/locations/shops.json`, `res://data/items/items.json`). Zero live AI or internet calls.

---

## 1. Architecture Components

| Component | Script | Responsibility |
|---|---|---|
| `Interactable` | `scripts/player/interactable.gd` | Reusable `Area3D` (layer 6 = `32`) exporting `interaction_id`, `interaction_type`, `prompt_label`, `priority`, and `interacted` signal. |
| `InteractionDetector` | `scripts/player/interaction_detector.gd` | Child of `Player`; scans overlapping `Interactable`s at **10 Hz**, scores by `(priority × 4 − distance)`, updates `EventBus.interact_prompt_changed`, and fires `interact()`. |
| `NpcSchedule` | `scripts/npcs/npc_schedule.gd` | Pure static evaluator matching `TimeOfDay` hour (`0..23`, supporting overnight wrap like `21..7`) to `idle`, `patrol`, or `wait`. |
| `NpcController` | `scripts/npcs/npc_controller.gd` | Reusable `CharacterBody3D` FSM (`IDLE`, `WALK`, `TALK`, `REACT`, `SCHEDULE_WAIT`), staggered `NavigationAgent3D` repathing (`0.32–0.52 s`), proximity pause/turn reaction, limb walk swing, static hex material tint cache. |
| `NpcSpawner` | `scripts/npcs/npc_spawner.gd` | Pooled manager reacting to `chunk_loaded` / `chunk_unloading` / `world_time_changed`. Enforces `SettingsManager` caps (`12` Low / `24` Medium) and recycles deactivated NPCs without `queue_free()`. |
| `DialogueRunner` | `scripts/npcs/dialogue_runner.gd` | Walks offline JSON branching dialogue graphs; handles `open_shop` actions and returns cleanly to `PLAYING` state. |
| `ShopService` | `scripts/economy/shop_service.gd` | Lightweight offline wallet (`₹250` start) + inventory tracker powering the working Kirana/Dhaba/Sweets shops until Phase 4 folds it into `ProgressionManager`. |

---

## 2. Initial Archetypes (Demonstrated in `chunk_0_0`)

All 5 required Indian small-town archetypes reuse a single low-poly `scenes/npcs/npc_base.tscn` rig with swappable clothing tints and primitive accessories:

| NPC ID | Name | Archetype | Accessory | Shop Link | Schedule |
|---|---|---|---|---|---|
| `npc_ganga_raam` | Ganga Raam | `shopkeeper` | Apron | `shop_dhaba_01` | Idle 06–22 / Wait 22–06 |
| `npc_kirana_owner` | Ramesh Gupta | `shopkeeper` | Glasses | `shop_kirana_01` | Idle 07–21 / Wait 21–07 |
| `npc_sweets_owner` | Halwai Ji | `shopkeeper` | Cap | `shop_sweets_01` | Idle 07–21 / Wait 21–07 |
| `npc_teacher_sharma` | Sharma Ji | `teacher` | Glasses | — | Patrol / Idle / Patrol |
| `npc_student_arjun` | Arjun | `student` | Backpack | — | Patrol / Patrol / Idle |
| `npc_resident_kamla` | Kamla Devi | `resident` | Dupatta | — | Patrol / Idle / Patrol |
| `npc_pedestrian_raju` | Raju | `pedestrian` | Cap | — | Continuous patrol |

---

## 3. Adding a New NPC or Dialogue
1. Add a `Marker3D` under `SpawnPoints/NPCSpawns` inside the target chunk `.tscn`.
2. Add an entry to `res://data/npc_profiles/npcs.json` referencing the chunk coordinate, marker name, archetype, appearance colors/accessory, schedule, and dialogue JSON path.
3. Add a branching dialogue JSON under `res://data/dialogue/`.
4. Run `godot --headless -s res://tests/run_tests.gd` to validate all cross-references.

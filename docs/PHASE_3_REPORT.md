# Phase 3 Completion Report — Shuklaganj Streets

- **Pinned Engine Version:** **Godot 4.3-stable** (`Mobile` renderer, unchanged)
- **Phase 1 Status:** Implementation-complete, **runtime-testing-pending**
- **Phase 2 Status:** Implementation-complete, static-audited, **runtime-testing-pending**
- **Phase 3 Status:** Implementation-complete, static-audited, **runtime-testing-pending**

> **Honesty Statement:** Godot 4.3-stable and Android hardware are **not** available in this cloud workspace. Zero runtime tests, editor launches, shader compilations on real GPU drivers, or physical device benchmarks have been executed here.

---

## 1. Implemented Features (Phase 3)

### Primary Deliverables — Interaction, NPCs, Dialogue & Functioning Shop
- **Interaction Framework:** `Interactable` (`Area3D`, layer 6) and `InteractionDetector` (10 Hz scoring on `Player`, updates `INTERACT` button prompt via `EventBus`).
- **Offline NPCs (All 5 Archetypes, 7 Named Characters in `chunk_0_0`):**
  - `shopkeeper` (Ganga Raam, Ramesh Gupta / Kirana Store, Halwai Ji / Bholenath Sweets)
  - `teacher` (Sharma Ji)
  - `student` (Arjun)
  - `resident` (Kamla Devi)
  - `pedestrian` (Raju)
- **Pooled NPC Spawning & Schedules:** `NpcSpawner` recycles `npc_base.tscn` instances across `chunk_loaded` / `chunk_unloading` under `SettingsManager` caps (`12` Low / `24` Medium). `NpcSchedule` drives routines from the existing `TimeOfDay` clock.
- **Offline Dialogue & Working Shops:** `DialogueRunner` + `dialogue_panel.tscn` (7 JSON branching files) + `ShopService` (`₹250` starting balance) + `shop_panel.tscn` powering Kirana Store, Ganga Raam Dhaba, and Bholenath Sweets.

### Graphics & Visual Foundation (Godot 4.3 Mobile Renderer)
- **Procedural Material Library (`MaterialLibrary` + `SurfaceMaterialApplier`):** 4 lightweight world-space GLSL shaders (`road_surface.gdshader`, `brick_wall.gdshader`, `weathered_plaster.gdshader`, `shop_shutter.gdshader`) + cached PBR `StandardMaterial3D` entries (shared `128×128` `FastNoiseLite` albedo/normal/roughness/AO maps + `register_pbr_textures()` hook for Phase 7 ASTC/ETC2 textures).
- **EnvironmentManager:** Integrated **exclusively** with `TimeOfDay` via `EventBus.world_time_changed` (no second clock). Blends morning/afternoon/evening/dusk sun, fog, sky horizon, and color grading.
- **Lightweight Environmental Effects:** `scenes/effects/dust_motes.tscn` (`CPUParticles3D` + `DustEffectController`, disabled on Low / 28 specks on Medium).
- **Graphics Preset Extension (`SettingsManager`):** Persists `dust_particles`, `detail_maps`, and `ao_enabled` alongside existing keys (`user://settings.cfg`) without breaking compatibility.
- **Integrated Demonstration Neighbourhood (`scenes/world/chunks/chunk_0_0.tscn`):** Applies shared materials across concrete main road, dusty side road, weathered painted dhaba/kirana/sweets buildings, rolling metal shop shutters, brick compound wall, soil/mud ground, grass verge, wooden tea bench, dust motes, and all 7 NPC spawn points. Other 8 chunks preserved untouched.

---

## 2. Simulated, Deferred & Unsupported Effects

- **Simulated / Approximated:** Analytical mortar AO & damp wall base darkening in shaders; procedural micro-normal derivatives; `CPUParticles3D` dust specks.
- **Deferred:** Baked ASTC/ETC2 trim sheets & Blender `.glb` assets (Phase 7), tree wind sway, dusk street lamps, puddle reflections, obstacle-carved per-chunk baked `NavigationMesh`.
- **Unsupported / Avoided on Godot 4.3 Mobile Renderer:** Volumetric fog/lighting, SSR, SSIL, SDFGI, and SSS.

---

## 3. Scene & Resource Inventory (Phase 3 Additions/Updates)

- **Shaders (4):** `assets/shaders/road_surface.gdshader`, `brick_wall.gdshader`, `weathered_plaster.gdshader`, `shop_shutter.gdshader`
- **Scripts (12 new):** `scripts/graphics/material_library.gd`, `environment_manager.gd`, `dust_effect_controller.gd`, `surface_material_applier.gd`, `scripts/player/interactable.gd`, `interaction_detector.gd`, `scripts/npcs/npc_schedule.gd`, `npc_controller.gd`, `npc_spawner.gd`, `dialogue_runner.gd`, `scripts/economy/shop_service.gd`, `scripts/ui/dialogue_ui.gd`, `shop_ui.gd` *(13 total new `.gd`)*
- **Scenes (4 new, 3 updated):** New `scenes/npcs/npc_base.tscn`, `scenes/effects/dust_motes.tscn`, `scenes/ui/dialogue_panel.tscn`, `scenes/ui/shop_panel.tscn`. Updated `scenes/player/player.tscn`, `scenes/world/chunks/chunk_0_0.tscn`, `scenes/boot/main_world.tscn`.
- **Offline Data (10 new JSON):** `data/items/items.json`, `data/locations/shops.json`, `data/npc_profiles/npcs.json`, and 7 files under `data/dialogue/`.
- **Tests:** `tests/test_phase3_systems.gd` + updated `tests/run_tests.gd` (now 12 headless test cases across Phase 2 + Phase 3).
- **Docs:** `docs/GRAPHICS_AND_MATERIALS.md`, `docs/NPC_SYSTEM.md`, `docs/PHASE_3_REPORT.md`, updated `ARCHITECTURE.md` & `CHANGELOG.md`.

---

## 4. Static Verification Results

Ran automated Python static audit across **35 `.gd`, 4 `.gdshader`, 22 `.tscn`, 12 `.json`, `project.godot`, and `export_presets.cfg`**:
- **Errors:** `0`
- **Warnings:** `0` (after matching exact `load_steps` counts in `npc_base.tscn` and `chunk_0_0.tscn`)
- Verified: Godot `4.3` + `Mobile` lock, acyclic autoload DAG, zero network permissions/APIs, zero duplicate day/night clock, balanced shader braces & zero heavy screen-texture features, all `SurfaceMaterialApplier` node paths & material keys valid, all 7 NPC spawn markers exist inside `chunk_0_0.tscn`, all 5 required archetypes present, all dialogue `start_node`/`next`/`shop_id` refs valid, all shop `item_id` refs valid, all `NodePath`/`ExtResource`/`SubResource` refs valid.

---

## 5. Runtime Verification Status

- **Runtime-tested features:** **None** (Godot 4.3-stable and Android devices are unavailable in this workspace).
- **Local Automated Test Command:**
  ```bash
  godot --headless -s res://tests/run_tests.gd
  ```
  Expected: `Result: 12 passed, 0 failed (Phase 2: 5/5, Phase 3: 7/7)`.

---

## 6. Known Limitations & Physical Android Testing Checklist

1. **Flat Fallback `NavigationMesh`:** Walking NPCs currently use the flat `96 × 96 m` navmesh; bake obstacle-carved navmeshes around buildings in Godot 4.3 so patrol paths never graze shop walls.
2. **Low-Poly Primitive NPCs:** Articulated box-limb residents with clothing colors & accessories — ready to swap with rigged Blender meshes later.
3. **Only `chunk_0_0` Dressed:** Per Phase 3 scope, the other 8 chunks retain clean Phase 2 greybox blocks while remaining fully streamable.
4. **Shop Wallet Not Yet Persisted to Disk:** `ShopService` has `to_dict()` / `from_dict()` ready for Phase 4's atomic `SaveManager` + `ProgressionManager`.
5. **Requires Physical Android Testing:**
   - [ ] Shader compilation success & visual appearance on Adreno/Mali Mobile Vulkan drivers.
   - [ ] FPS/draw-call/thermal comparison toggling `GFX: LOW` vs `GFX: MEDIUM` inside `chunk_0_0` with 7 active NPCs and dust motes.
   - [ ] Graphics preset persistence across force-close & relaunch.
   - [ ] Talking to all 5 NPC archetypes, opening Kirana Store, buying items, verifying HUD hides cleanly during dialogue/shop and resumes cleanly on close.
   - [ ] Walking away past chunk unload hysteresis (`chunk_0_0` unloads) and returning (`NpcSpawner` cleanly re-activates pooled NPCs with zero duplicate spawns).

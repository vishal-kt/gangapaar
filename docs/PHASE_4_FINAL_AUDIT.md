# Phase 4 Final Static Audit — Shuklaganj Streets

- **Date:** 2026-12-28
- **Pinned Engine:** Godot 4.3-stable (`config_version=5`, `Mobile` renderer)
- **Audit Scope:** Full repository static check across `42 .gd`, `23 .tscn`, `4 .gdshader`, `13 .json`, `project.godot`, and `export_presets.cfg`.
- **Result:** **0 ERRORS, 0 WARNINGS** (static only — runtime execution pending).

---

## 1. Issues Discovered & Fixed During Phase 4 Final Review
1. **Read-only slot browsing side effect (`SaveStorage.get_slot_summary`)** — Previously called `load_slot_with_recovery(slot)` which could write `.corrupt` files when merely viewing the Save/Load menu. **Fixed:** Added `preserve_corrupt: bool = true` parameter and passed `false` from `get_slot_summary()`.
2. **Initial HUD visibility on `MAIN_MENU` boot (`HudController._ready`)** — Game now boots into `GameState.MAIN_MENU`, so `GameHUD` would remain visible until the first `game_state_changed` emission. **Fixed:** Synced `visible = (GameManager.current_state == GameManager.GameState.PLAYING)` in `_ready()`.
3. **Chunk fallback notification (`SaveCoordinator`)** — When chunk loading failed or timed out and fell back to Bazaar spawn, `_pending_used_fallback` was not flipped to `true`, omitting the toast notice. **Fixed:** Set `_pending_used_fallback = true` on both missing-chunk and timeout/failure fallback paths.
4. **Autosave logic testability (`SaveAutosaveScheduler`)** — `SaveManager` references `EventBus`, preventing direct preload in autoload-free `godot --headless -s` mode. **Fixed:** Extracted pure `RefCounted` `scripts/save/save_autosave_scheduler.gd` used by `SaveManager` and tested directly by `tests/test_phase4_save.gd` (#28–32).
5. **Unguarded dictionary casts (`NpcSpawner`, `SaveManager`, `SaveCoordinator`, `SaveStorage`)** — Replaced `.get(...) as Dictionary` patterns in production scripts with `is Dictionary` type guards (`_get_saved_state()` and `_has_meaningful_state()` helpers in `NpcSpawner`).

---

## 2. Automated Static Verification Checks Passed
| Check | Result |
|---|---|
| `project.godot` engine & renderer pin (`4.3`, `Mobile`, `config/version="0.4.0"`) | PASS |
| `export_presets.cfg` offline permissions (`internet=false`, `access_network_state=false`, `arm64-v8a=true`) | PASS |
| JSON syntax validation (13 `.json` files) | PASS |
| Autoload DAG acyclicity (comment-stripped) | PASS (`EventBus:[]`, `SettingsManager:['EventBus']`, `DataRegistry:[]`, `InputManager:['EventBus','SettingsManager']`, `GameManager:['EventBus','InputManager']`, `SaveManager:['EventBus']`) |
| `preload()` target existence & acyclicity (42 `.gd` files) | PASS |
| Pure headless tests reference zero autoload singletons | PASS |
| No writes to `res://` (`FileAccess.WRITE`) | PASS |
| Zero forbidden network/cloud/AI APIs (`HTTPRequest`, `Firebase`, `Gemini`, `OpenAI`, etc.) | PASS |
| `EventBus` signal existence, callback arg counts & `_exit_tree()` disconnects | PASS (0 unpaired) |
| Production scripts free of unguarded `.get() as Dictionary/Array` casts | PASS (0 warnings) |
| Scene `load_steps`, `ExtResource`, `SubResource`, and 2-pass `NodePath` (with sub-scene expansion) across 23 `.tscn` files | PASS (0 unresolved) |
| `ScrollContainer` present in `scenes/ui/save_menu.tscn` | PASS |
| `PauseButton` excluded from `TouchCameraZone.excluded_control_paths` | PASS |
| Shaders free of raw `NORMAL + vec3(...)` bugs (4 `.gdshader` files) | PASS |
| Headless test coverage count | PASS (5 Phase 2 + 12 Phase 3 + 32 Phase 4 = **49 total**) |

---

## 3. Remaining Items / Runtime-Testing-Pending
- **Godot 4.3-stable CLI / Editor execution:** Pending local run (`godot --headless -s res://tests/run_tests.gd`).
- **Physical Android testing:** Pending (safe-area cutout insets, touch targets, scrollable menu, atomic save/recovery under force-close, lifecycle pause save latency, and chunk-gated load visual smoothness).
- **Save slot delete confirmation UX:** No modal confirm yet before deleting a slot.

## 4. Phase 5 Readiness Assessment
Architecture, persistence contracts, offline storage safety, and test coverage are statically clean and ready for local runtime QA. **Do not begin Phase 5 until Phase 4 runtime QA is performed and Phase 5 is explicitly authorized.**

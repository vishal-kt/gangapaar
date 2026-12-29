# Static Validation Report — Shuklaganj Streets

- **Inventory:** `78 .gd`, `27 .tscn`, `4 .gdshader`, `14 .json` (`13` in `data/`)
- **Errors:** `0`
- **Warnings:** `0`

| Check | Status | Details |
|---|---|---|
| project.godot (Godot 4.3 + Mobile + landscape) | **PASS** | version=0.7.5 |
| Autoloads & acyclic DAG | **PASS** | 7 autoloads |
| export_presets.cfg (ARM64 + offline + no secrets) | **PASS** | preset=Android |
| SaveSchema v2 & collision masks | **PASS** | Player 2/29, Moto 8/21, AI 8/1 |
| JSON syntax validity | **PASS** | 14 project JSON (13 in data/) |
| res:// resource paths | **PASS** | 106 files scanned |
| Scene (.tscn) integrity & NodePaths | **PASS** | 27 scenes |
| GDScript hygiene & static cross-refs | **PASS** | 78 scripts |
| Test runner & zero-autoload isolation | **PASS** | 14 suites, 215 test funcs |
| EventBus signals, offline & traffic rules | **PASS** | 4 shaders, 30 signals |
| Road network cross-references | **PASS** | 26 segs, 2 juncs |

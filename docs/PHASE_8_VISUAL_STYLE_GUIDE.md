# Shuklaganj Streets — Phase 8 Visual Style Guide (Stage 8.0)

**Target Aesthetic:** Grounded, readable, stylised realism for a lived-in small town in Uttar Pradesh (Shuklaganj / Maswasi).  
**Renderer Target:** Godot `4.3-stable` `Mobile` renderer (Android ARM64, 4 GB–8 GB RAM).

---

## 1. Colour Palette

### 1.1 Ground & Roads
- **Asphalt / Paved Main Road:** Charcoal-slate `#3D3E42` (`Color(0.24, 0.24, 0.26)`) with dusty shoulder blend `#6B5E4C`.
- **Village / Mohalla Lane:** Compacted concrete-grey `#524F4A` with warm dust edges.
- **Unpaved Dirt Track:** Warm ochre-brown `#756248` (`Color(0.46, 0.38, 0.28)`).
- **Open Soil / Verge:** Earthy loamy brown `#70593D`.
- **Grass & Farmland:** Muted sun-baked green `#598540`, wheat/mustard `#C7B038` (never neon).
- **Pond Water:** Muted teal-green `#3D757D`, roughness `0.22–0.30`.

### 1.2 Architecture & Town Identity
- **Ganga Raam Dhaba:** Terracotta-ochre plaster `#CC6942`, weathered base `#804F38`, blue/terracotta tin/tarp awning.
- **Kirana Store:** Warm mustard-yellow plaster `#E0C775`, corrugated teal-slate shutter `#4F6E7D`.
- **Bholenath Sweets:** Soft rose-peach plaster `#E68F8F`, warm cream trim `#EFE6D5`, metal shutter.
- **Gokul Baba Temple:** Lime-cream stone `#F0E3C7`, saffron-vermilion shikhara `#EB7F33`, brass/gold kalash accent `#D9A838`.
- **Local School:** Civic sky-blue/cream `#ADC7E0` & `#EAE4D3`, dark slate trim.
- **Residential Houses:** Coordinated warm cream `#DBCFBA`, pale ochre `#D6B89E`, sage-wash `#C2D1B8`, terracotta brick `#94402B` compound walls.

### 1.3 Props, Vehicles & Characters
- **Wood / Teak Benches & Carts:** `#6B472B` (roughness `0.85`).
- **Utility Poles / Steel:** Galvanised grey `#7D8287` (roughness `0.55`, metallic `0.35`).
- **Road Markings:** Faded chalk-white `#DCDAD2` & weathered yellow `#D6B349` (roughness `0.88`).

---

## 2. Material & Shader Rules

1. **Reuse `MaterialLibrary` first:** Every surface in all 9 chunks must reference `MaterialLibrary.get_material(key, detail_enabled, ao_enabled)` via `SurfaceMaterialApplier` (or shared `.tres` materials) to minimize shader switches and draw calls.
2. **World-Space Consistency:** Ground, road, plaster, and brick shaders use world-space XZ/XY projection so chunk seams at `±48 m` align seamlessly with zero UV stretching.
3. **No Expensive Mobile Effects:** No SSR, SSIL, SDFGI, volumetric fog, or heavy multi-pass transparency. Keep `ROUGHNESS >= 0.45` on most matte surfaces; reserve low roughness (`0.18–0.30`) for glass, water, and small metal trim.
4. **Tier Scaling:**
   - `LOW`: `detail_maps = false`, `ao_enabled = false`, `512 px` orthogonal shadow, `0.72×` 3D scale.
   - `MEDIUM`: `detail_maps = true`, `ao_enabled = true`, `1024 px` 2-split shadow, `0.88×` 3D scale.
   - `HIGH`: `detail_maps = true`, `ao_enabled = true`, `2048 px` 2-split shadow, `1.0×` 3D scale.

---

## 3. Scale & Proportion Rules

- **Player / NPC Height:** `1.72–1.75 m` (eye level `~1.5 m`).
- **Single-Storey Shop / House Height:** `3.8–4.6 m` (with `0.3–0.4 m` plinth and `0.5–0.7 m` roof parapet).
- **Doorways:** `1.1–1.3 m` wide × `2.2 m` tall; **Shutters:** `2.6–3.2 m` wide × `2.5–2.8 m` tall.
- **Main Road Width:** `8.0 m` (`surface_y = 0.08 m`); **Mohalla / Dirt Lanes:** `5.0–6.0 m` (`surface_y = 0.08 m`).
- **Trees:** `4.5–7.5 m` tall (neem/peepal) with clear trunk clearance (`>= 2.2 m`) so camera and pedestrians are not blocked.

---

## 4. Asset & Collision Rules

1. **Modular Scene Reuse:** Build shared low-poly props/components (doors, windows, signboards, awnings, trees, utility poles, benches, bollards) in `scenes/props/` or `scenes/world/components/` and instance them across chunks instead of duplicating unique meshes.
2. **Collision Discipline:** Only add `StaticBody3D` / `CollisionShape3D` to gameplay-relevant obstacles (buildings, walls, large tree trunks, utility poles on sidewalks). Never add physics colliders to grass tufts, road markings, kerbs flush with roads, wall trim, signboards above head height, or foliage canopies.
3. **Chunk Seam Alignment:** All chunk-spanning roads and terrain slabs must terminate cleanly at `±48.0 m` local X/Z with identical `y` (`0.0` terrain top, `0.08` road top) and matching `MaterialLibrary` keys.

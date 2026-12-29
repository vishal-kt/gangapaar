#!/usr/bin/env python3
"""Static validator for Shuklaganj Streets (Godot 4.3-stable, Mobile, offline).

Runs purely with Python 3 stdlib — zero external dependencies.
Validates project.godot, export_presets.cfg, JSON, scenes (.tscn), GDScript
hygiene, cross-file static calls, zero-autoload test isolation, autoload DAG,
collision masks, SaveSchema v2, and offline/traffic physics invariants.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import sys
from typing import Dict, List, Set, Tuple

AUTOLOAD_NAMES: Set[str] = {
    "EventBus",
    "SettingsManager",
    "DataRegistry",
    "InputManager",
    "GameManager",
    "SaveManager",
    "AudioManager",
}

EXPECTED_AUTOLOADS: List[str] = [
    "EventBus",
    "SettingsManager",
    "DataRegistry",
    "InputManager",
    "GameManager",
    "SaveManager",
    "AudioManager",
]

EXCLUDED_DIRS: Tuple[str, ...] = ("build/", ".gradle/", ".godot/", ".git/", ".build-outputs/")


def is_project_file(path: str) -> bool:
    norm = path.replace("\\", "/")
    return not any(norm.startswith(prefix) or f"/{prefix}" in norm for prefix in EXCLUDED_DIRS)


def strip_comments_and_strings_lines(text: str) -> List[str]:
    out: List[str] = []
    for line in text.splitlines():
        s = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
        s = re.sub(r"'(?:\\.|[^'\\])*'", "''", s)
        out.append(s.split("#", 1)[0])
    return out


def strip_comments_and_strings_full(code: str) -> str:
    out: List[str] = []
    i = 0
    n = len(code)
    while i < n:
        c = code[i]
        if c == "#":
            while i < n and code[i] != "\n":
                i += 1
        elif c in ('"', "'"):
            if code[i : i + 3] == c * 3:
                q = c * 3
                i += 3
                while i < n and code[i : i + 3] != q:
                    if code[i] == "\\":
                        i += 2
                    else:
                        if code[i] == "\n":
                            out.append("\n")
                        i += 1
                i += 3
            else:
                q = c
                i += 1
                while i < n and code[i] != q:
                    if code[i] == "\\":
                        i += 2
                    else:
                        if code[i] == "\n":
                            out.append("\n")
                        i += 1
                i += 1
            out.append('""')
        else:
            out.append(c)
            i += 1
    return "".join(out)


def parse_tscn(path: str) -> Tuple[Dict[str, str], Set[str], List[Tuple[str, str | None, Dict[str, str]]], List[str]]:
    errs: List[str] = []
    text = open(path, "r", encoding="utf-8").read()
    m_hdr = re.match(r"^\[gd_scene\s+load_steps=(\d+)\s+format=(\d+)\s*\]", text)
    if m_hdr:
        declared_steps: int | None = int(m_hdr.group(1))
    else:
        m_hdr2 = re.match(r"^\[gd_scene\s+format=(\d+)\s*\]", text)
        declared_steps = 1 if m_hdr2 else None
        if declared_steps is None:
            errs.append(f"Invalid gd_scene header in {path}")

    ext_ids: Dict[str, str] = {}
    sub_ids: Set[str] = set()
    nodes: List[Tuple[str, str | None, Dict[str, str]]] = []
    cur_node: Tuple[str, str | None] | None = None
    cur_props: Dict[str, str] = {}

    def flush() -> None:
        if cur_node is not None:
            nodes.append((cur_node[0], cur_node[1], cur_props.copy()))

    for line in text.splitlines():
        if line.startswith("[ext_resource "):
            flush()
            cur_node = None
            id_m = re.search(r'id="([^"]+)"', line)
            p_m = re.search(r'path="([^"]+)"', line)
            if id_m and p_m:
                ext_ids[id_m.group(1)] = p_m.group(1)
        elif line.startswith("[sub_resource "):
            flush()
            cur_node = None
            id_m = re.search(r'id="([^"]+)"', line)
            if id_m:
                sub_ids.add(id_m.group(1))
        elif line.startswith("[node "):
            flush()
            nm = re.search(r'name="([^"]+)"', line)
            pm = re.search(r'parent="([^"]+)"', line)
            im = re.search(r'instance=ExtResource\("([^"]+)"\)', line)
            name = nm.group(1) if nm else ""
            if pm is None:
                fp = "."
            elif pm.group(1) == ".":
                fp = name
            else:
                fp = pm.group(1) + "/" + name
            cur_node = (fp, im.group(1) if im else None)
            cur_props = {}
        elif line.startswith("["):
            flush()
            cur_node = None
        elif cur_node is not None and "=" in line:
            k, v = line.split("=", 1)
            cur_props[k.strip()] = v.strip()
    flush()

    expected_steps = len(ext_ids) + len(sub_ids) + 1
    if declared_steps is not None and declared_steps != expected_steps:
        errs.append(f"load_steps mismatch in {path}: declared={declared_steps}, expected={expected_steps}")
    for m in re.finditer(r'ExtResource\("([^"]+)"\)', text):
        if m.group(1) not in ext_ids:
            errs.append(f"Undefined ExtResource({m.group(1)}) in {path}")
    for m in re.finditer(r'SubResource\("([^"]+)"\)', text):
        if m.group(1) not in sub_ids:
            errs.append(f"Undefined SubResource({m.group(1)}) in {path}")
    return ext_ids, sub_ids, nodes, errs


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate Shuklaganj Streets Godot 4.3 project.")
    parser.add_argument("--report", default="", help="Optional path to write Markdown report.")
    args = parser.parse_args()

    errors: List[str] = []
    warnings: List[str] = []
    checks: List[Tuple[str, str, str]] = []

    gd_files = sorted(f for f in glob.glob("**/*.gd", recursive=True) if is_project_file(f))
    tscn_files = sorted(f for f in glob.glob("**/*.tscn", recursive=True) if is_project_file(f))
    shader_files = sorted(f for f in glob.glob("**/*.gdshader", recursive=True) if is_project_file(f))
    json_files = sorted(f for f in glob.glob("**/*.json", recursive=True) if is_project_file(f))
    data_json = [f for f in json_files if f.startswith("data/")]

    def record(name: str, before_err: int, detail: str) -> None:
        status = "PASS" if len(errors) == before_err else "FAIL"
        checks.append((name, status, detail))

    # 1. project.godot invariants
    be = len(errors)
    if not os.path.exists("project.godot"):
        errors.append("Missing project.godot")
        pg = ""
    else:
        pg = open("project.godot", "r", encoding="utf-8").read()
        for req in [
            "config_version=5",
            'config/features=PackedStringArray("4.3", "Mobile")',
            'renderer/rendering_method="mobile"',
            'renderer/rendering_method.mobile="mobile"',
            "window/handheld/orientation=4",
        ]:
            if req not in pg:
                errors.append(f"project.godot missing required setting: {req}")
        m_main = re.search(r'run/main_scene="res://([^"]+)"', pg)
        if not m_main or not os.path.exists(m_main.group(1)):
            errors.append("project.godot run/main_scene missing or does not exist")
        m_ver = re.search(r'config/version="([^"]+)"', pg)
        proj_ver = m_ver.group(1) if m_ver else ""
        if not proj_ver:
            errors.append("project.godot missing config/version")
    record("project.godot (Godot 4.3 + Mobile + landscape)", be, f"version={proj_ver if pg else 'missing'}")

    # 2. Autoload inventory & DAG
    be = len(errors)
    autoloads: Dict[str, str] = {}
    in_al = False
    for line in pg.splitlines():
        s = line.strip()
        if s == "[autoload]":
            in_al = True
            continue
        if in_al and s.startswith("["):
            break
        if in_al and "=" in s:
            k, v = s.split("=", 1)
            p = v.strip().strip('"').lstrip("*")
            if p.startswith("res://"):
                autoloads[k.strip()] = p[6:]
    if list(autoloads.keys()) != EXPECTED_AUTOLOADS:
        errors.append(f"Autoload mismatch: got {list(autoloads.keys())}, expected {EXPECTED_AUTOLOADS}")
    al_deps: Dict[str, List[str]] = {}
    for name, path in autoloads.items():
        if not os.path.exists(path):
            errors.append(f"Autoload script missing: {name} -> {path}")
            continue
        clean = strip_comments_and_strings_full(open(path, "r", encoding="utf-8").read())
        al_deps[name] = [o for o in autoloads if o != name and re.search(rf"\b{re.escape(o)}\b", clean)]

    def has_cycle(node: str, visiting: Set[str], visited: Set[str]) -> bool:
        visiting.add(node)
        for dep in al_deps.get(node, []):
            if dep in visiting:
                return True
            if dep not in visited and has_cycle(dep, visiting, visited):
                return True
        visiting.remove(node)
        visited.add(node)
        return False

    visited_al: Set[str] = set()
    for name in autoloads:
        if name not in visited_al and has_cycle(name, set(), visited_al):
            errors.append(f"Autoload dependency cycle detected involving {name}")
    record("Autoloads & acyclic DAG", be, f"{len(autoloads)} autoloads")

    # 3. export_presets.cfg invariants
    be = len(errors)
    if not os.path.exists("export_presets.cfg"):
        errors.append("Missing export_presets.cfg")
    else:
        ep = open("export_presets.cfg", "r", encoding="utf-8").read()
        for req in [
            'name="Android"',
            'platform="Android"',
            "architectures/arm64-v8a=true",
            "permissions/internet=false",
            "permissions/access_network_state=false",
        ]:
            if req not in ep:
                errors.append(f"export_presets.cfg missing required setting: {req}")
        if pg:
            m_ver = re.search(r'config/version="([^"]+)"', pg)
            if m_ver and f'version/name="{m_ver.group(1)}' not in ep:
                errors.append(f"export_presets.cfg version/name must start with {m_ver.group(1)}")
        for bad_secret in ("keystore/release_password=\"", "keystore/release_user=\""):
            m_sec = re.search(re.escape(bad_secret) + r'([^"]+)"', ep)
            if m_sec and m_sec.group(1).strip():
                errors.append("export_presets.cfg contains non-empty hardcoded release keystore credential")
    record("export_presets.cfg (ARM64 + offline + no secrets)", be, "preset=Android")

    # 4. SaveSchema v2 & collision masks
    be = len(errors)
    ss_path = "scripts/save/save_schema.gd"
    if not os.path.exists(ss_path) or "const SAVE_VERSION: int = 2" not in open(ss_path, "r", encoding="utf-8").read():
        errors.append("SaveSchema.SAVE_VERSION != 2")
    expected_masks = {
        "scenes/player/player.tscn": ("2", "29"),
        "scenes/vehicles/motorcycle.tscn": ("8", "21"),
        "scenes/traffic/vehicles/traffic_motorcycle.tscn": ("8", "1"),
        "scenes/traffic/vehicles/traffic_car.tscn": ("8", "1"),
    }
    for sp, (el, em) in expected_masks.items():
        if not os.path.exists(sp):
            errors.append(f"Missing scene for collision check: {sp}")
            continue
        txt = open(sp, "r", encoding="utf-8").read()
        cl = re.findall(r"^collision_layer\s*=\s*(\d+)", txt, re.M)
        cm = re.findall(r"^collision_mask\s*=\s*(\d+)", txt, re.M)
        if el not in cl or em not in cm:
            errors.append(f"Collision mismatch in {sp}: layer={cl} (exp {el}), mask={cm} (exp {em})")
    record("SaveSchema v2 & collision masks", be, "Player 2/29, Moto 8/21, AI 8/1")

    # 5. JSON syntax validation
    be = len(errors)
    for jf in json_files:
        try:
            json.load(open(jf, "r", encoding="utf-8"))
        except Exception as exc:
            errors.append(f"Invalid JSON in {jf}: {exc}")
    record("JSON syntax validity", be, f"{len(json_files)} project JSON ({len(data_json)} in data/)")

    # 6. res:// paths exist
    be = len(errors)
    res_pat = re.compile(r'"(res://[^"]+)"')
    for f in gd_files + tscn_files + (["project.godot"] if os.path.exists("project.godot") else []):
        for idx, line in enumerate(open(f, "r", encoding="utf-8"), 1):
            if line.lstrip().startswith("#"):
                continue
            for m in res_pat.finditer(line):
                p = m.group(1)
                if "%" in p or "*" in p:
                    continue
                if not os.path.exists(p[6:]):
                    errors.append(f"Missing res:// path in {f}:{idx}: {p}")
    record("res:// resource paths", be, f"{len(gd_files) + len(tscn_files) + 1} files scanned")

    # 7. .tscn integrity (load_steps, ExtResource, SubResource, NodePath)
    be = len(errors)
    tscn_cache = {}
    for tf in tscn_files:
        ext_ids, sub_ids, nodes, terrs = parse_tscn(tf)
        errors.extend(terrs)
        tscn_cache[tf] = (ext_ids, sub_ids, nodes)

    def expand_nodes(tf: str, seen: Set[str] | None = None) -> Set[str]:
        if seen is None:
            seen = set()
        if tf in seen or tf not in tscn_cache:
            return set()
        seen.add(tf)
        ext_ids, _, nodes = tscn_cache[tf]
        out: Set[str] = set()
        for fp, inst_id, _ in nodes:
            out.add(fp)
            if inst_id and inst_id in ext_ids:
                sub = ext_ids[inst_id]
                if sub.startswith("res://") and sub.endswith(".tscn"):
                    for sn in expand_nodes(sub[6:], seen.copy()):
                        if sn == ".":
                            out.add(fp)
                        elif fp == ".":
                            out.add(sn)
                        else:
                            out.add(f"{fp}/{sn}")
        return out

    for tf in tscn_files:
        all_nodes = expand_nodes(tf)
        _, _, nodes = tscn_cache[tf]
        for fp, _, props in nodes:
            base_dir = [] if fp == "." else fp.split("/")
            for k, v in props.items():
                for m in re.finditer(r'NodePath\("([^"]+)"\)', v):
                    np = m.group(1)
                    if not np or np.startswith("%"):
                        continue
                    parts = list(base_dir)
                    for seg in np.split("/"):
                        if seg in ("", "."):
                            continue
                        if seg == "..":
                            if parts:
                                parts.pop()
                        else:
                            parts.append(seg)
                    resolved = "/".join(parts) if parts else "."
                    if resolved not in all_nodes:
                        errors.append(f"Unresolved NodePath in {tf} [{fp}].{k}: {np} -> {resolved}")
    record("Scene (.tscn) integrity & NodePaths", be, f"{len(tscn_files)} scenes")

    # 8. GDScript syntax hygiene, class_name uniqueness, cross-file static checks
    be = len(errors)
    class_info: Dict[str, dict] = {}
    pairs = {")": "(", "]": "[", "}": "{"}
    for gf in gd_files:
        raw = open(gf, "r", encoding="utf-8").read()
        clean_full = strip_comments_and_strings_full(raw)
        stack: List[Tuple[str, int]] = []
        ln = 1
        for ch in clean_full:
            if ch == "\n":
                ln += 1
            elif ch in "([{":
                stack.append((ch, ln))
            elif ch in ")]}":
                if not stack or stack[-1][0] != pairs[ch]:
                    errors.append(f"Bracket mismatch in {gf}:{ln} for {ch}")
                    break
                stack.pop()
        if stack:
            errors.append(f"Unclosed bracket in {gf}:{stack[-1][1]}: {stack[-1][0]}")

        # Class metadata
        m_cn = re.search(r"^class_name\s+(\w+)", raw, re.M)
        if m_cn:
            cn = m_cn.group(1)
            if cn in class_info:
                errors.append(f"Duplicate class_name {cn}: {class_info[cn]['file']} and {gf}")
            m_ext = re.search(r"^extends\s+(\w+)", raw, re.M)
            methods: Dict[str, Tuple[bool, int, int]] = {}
            lines = raw.splitlines()
            i = 0
            while i < len(lines):
                m = re.match(r"^(static\s+)?func\s+(\w+)\s*\((.*)$", lines[i])
                if m:
                    is_stat, fn, sig = bool(m.group(1)), m.group(2), m.group(3)
                    while ")" not in sig and i + 1 < len(lines):
                        i += 1
                        sig += " " + lines[i].strip()
                    params = sig.split(")", 1)[0].strip()
                    if not params:
                        min_a = max_a = 0
                    else:
                        parts: List[str] = []
                        depth = 0
                        cur = ""
                        for ch in params:
                            if ch in "([{":
                                depth += 1
                            elif ch in ")]}":
                                depth -= 1
                            if ch == "," and depth == 0:
                                if cur.strip():
                                    parts.append(cur.strip())
                                cur = ""
                            else:
                                cur += ch
                        if cur.strip():
                            parts.append(cur.strip())
                        max_a = len(parts)
                        min_a = sum(1 for p in parts if "=" not in p)
                    methods[fn] = (is_stat, min_a, max_a)
                i += 1
            class_info[cn] = {
                "file": gf,
                "extends": m_ext.group(1) if m_ext else "",
                "methods": methods,
                "consts": set(re.findall(r"^const\s+(\w+)", raw, re.M)),
                "enums": set(re.findall(r"^enum\s+(\w+)", raw, re.M)),
            }

        # Duplicate top-level declarations & local vars
        top_funcs: Dict[str, int] = {}
        top_vars: Dict[str, int] = {}
        top_consts: Dict[str, int] = {}
        top_signals: Dict[str, int] = {}
        cur_func: str | None = None
        local_vars: Dict[str, int] = {}
        for idx, line in enumerate(raw.splitlines(), 1):
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            indent = len(line) - len(line.lstrip("\t "))
            if indent == 0:
                cur_func = None
                local_vars = {}
                if s.startswith(("func ", "static func ")):
                    m = re.match(r"(?:static\s+)?func\s+(\w+)\s*\(", s)
                    if m:
                        fn = m.group(1)
                        if fn in top_funcs:
                            errors.append(f"Duplicate func {fn} in {gf}:{idx}")
                        top_funcs[fn] = idx
                        cur_func = fn
                elif re.match(r"^var\s+(\w+)", s):
                    vn = re.match(r"^var\s+(\w+)", s).group(1)  # type: ignore[union-attr]
                    if vn in top_vars:
                        errors.append(f"Duplicate var {vn} in {gf}:{idx}")
                    top_vars[vn] = idx
                elif re.match(r"^const\s+(\w+)", s):
                    cn_t = re.match(r"^const\s+(\w+)", s).group(1)  # type: ignore[union-attr]
                    if cn_t in top_consts:
                        errors.append(f"Duplicate const {cn_t} in {gf}:{idx}")
                    top_consts[cn_t] = idx
                elif re.match(r"^signal\s+(\w+)", s):
                    sn = re.match(r"^signal\s+(\w+)", s).group(1)  # type: ignore[union-attr]
                    if sn in top_signals:
                        errors.append(f"Duplicate signal {sn} in {gf}:{idx}")
                    top_signals[sn] = idx
            elif cur_func is not None:
                m = re.match(r"^\tvar\s+(\w+)", line)
                if m:
                    vn = m.group(1)
                    if vn in local_vars:
                        errors.append(f"Duplicate local var {vn} in {gf}:{idx} ({cur_func})")
                    local_vars[vn] = idx

    def lookup_method(cn: str, fn: str) -> Tuple[bool, int, int] | None:
        cur = cn
        seen: Set[str] = set()
        while cur in class_info and cur not in seen:
            seen.add(cur)
            if fn in class_info[cur]["methods"]:
                return class_info[cur]["methods"][fn]
            cur = class_info[cur]["extends"]
        return None

    def lookup_member(cn: str, mem: str) -> bool:
        cur = cn
        seen: Set[str] = set()
        while cur in class_info and cur not in seen:
            seen.add(cur)
            info = class_info[cur]
            if mem in info["consts"] or mem in info["enums"] or mem in info["methods"]:
                return True
            cur = info["extends"]
        return False

    call_pat = re.compile(r"\b([A-Z]\w+)\.(\w+)\s*(\()?")
    for gf in gd_files:
        for idx, line in enumerate(strip_comments_and_strings_lines(open(gf, "r", encoding="utf-8").read()), 1):
            for m in call_pat.finditer(line):
                cn, mem, is_call = m.group(1), m.group(2), bool(m.group(3))
                if cn not in class_info or mem == "new":
                    continue
                if is_call:
                    info = lookup_method(cn, mem)
                    if info is None:
                        errors.append(f"Missing static method in {gf}:{idx}: {cn}.{mem}()")
                    else:
                        is_stat, min_a, max_a = info
                        if not is_stat:
                            errors.append(f"Non-static call on class in {gf}:{idx}: {cn}.{mem}()")
                        after = line[m.end() :]
                        depth, args_str = 1, ""
                        for ch in after:
                            if ch == "(":
                                depth += 1
                            elif ch == ")":
                                depth -= 1
                                if depth == 0:
                                    break
                            if depth >= 1:
                                args_str += ch
                        if depth == 0:
                            if not args_str.strip():
                                argc = 0
                            else:
                                argc, d2 = 1, 0
                                for ch in args_str:
                                    if ch in "([{":
                                        d2 += 1
                                    elif ch in ")]}":
                                        d2 -= 1
                                    elif ch == "," and d2 == 0:
                                        argc += 1
                            if argc < min_a or argc > max_a:
                                errors.append(f"Arity mismatch in {gf}:{idx}: {cn}.{mem}() got {argc}, expected {min_a}..{max_a}")
                elif not lookup_member(cn, mem):
                    errors.append(f"Missing class member in {gf}:{idx}: {cn}.{mem}")
    record("GDScript hygiene & static cross-refs", be, f"{len(gd_files)} scripts")

    # 9. Zero-autoload test isolation, native property collisions, local arity & runner registration
    be = len(errors)
    native_props = {
        "Node": {"name", "owner", "parent", "multiplayer", "process_mode", "process_priority", "process_physics_priority", "process_thread_group", "process_thread_group_order", "process_thread_messages", "physics_interpolation_mode", "auto_translate_mode", "editor_description", "unique_name_in_owner", "scene_file_path"},
        "Node3D": {"transform", "global_transform", "position", "global_position", "rotation", "global_rotation", "rotation_degrees", "global_rotation_degrees", "quaternion", "global_quaternion", "basis", "global_basis", "scale", "rotation_edit_mode", "rotation_order", "top_level", "visible", "visibility_parent"},
        "CollisionObject3D": {"disable_mode", "collision_layer", "collision_mask", "collision_priority", "input_ray_pickable", "input_capture_on_drag", "axis_lock_linear_x", "axis_lock_linear_y", "axis_lock_linear_z", "axis_lock_angular_x", "axis_lock_angular_y", "axis_lock_angular_z"},
        "Area3D": {"monitoring", "monitorable", "priority", "gravity_space_override", "gravity_point", "gravity_point_unit_distance", "gravity_point_center", "gravity_direction", "gravity", "linear_damp_space_override", "linear_damp", "angular_damp_space_override", "angular_damp", "wind_force_magnitude", "wind_attenuation_factor", "wind_source_path", "audio_bus_override", "audio_bus_name", "reverb_bus_enabled", "reverb_bus_name", "reverb_bus_amount", "reverb_bus_uniformity"},
        "CharacterBody3D": {"motion_mode", "up_direction", "velocity", "slide_on_ceiling", "max_slides", "wall_min_slide_angle", "floor_stop_on_slope", "floor_constant_speed", "floor_block_on_wall", "floor_max_angle", "floor_snap_length", "platform_on_leave", "platform_floor_layers", "platform_wall_layers", "safe_margin"},
        "Resource": {"resource_local_to_scene", "resource_path", "resource_name", "resource_scene_unique_id"},
    }
    inherit_chain = {
        "Area3D": ["Node", "Node3D", "CollisionObject3D", "Area3D"],
        "CharacterBody3D": ["Node", "Node3D", "CollisionObject3D", "CharacterBody3D"],
        "StaticBody3D": ["Node", "Node3D", "CollisionObject3D"],
        "RigidBody3D": ["Node", "Node3D", "CollisionObject3D"],
        "Node3D": ["Node", "Node3D"],
        "Node": ["Node"],
        "Control": ["Node"],
        "CanvasLayer": ["Node"],
        "Resource": ["Resource"],
    }
    for gf in gd_files:
        g_lines = open(gf, "r", encoding="utf-8").read().splitlines()
        ext = None
        for gl in g_lines:
            me = re.match(r"^extends\s+(\w+)", gl.strip())
            if me:
                ext = me.group(1)
                break
        if ext and ext in inherit_chain:
            blocked: Set[str] = set()
            for base_cls in inherit_chain[ext]:
                blocked |= native_props.get(base_cls, set())
            for idx, gl in enumerate(g_lines, 1):
                mv = re.match(r"^(?:@export(?:\([^)]*\))?\s+)?(?:static\s+)?var\s+(\w+)", gl.strip())
                if mv and mv.group(1) in blocked:
                    errors.append(f"Native property redefinition in {gf}:{idx}: {ext}.{mv.group(1)}")

    for tf in sorted(glob.glob("tests/*.gd")):
        t_raw = open(tf, "r", encoding="utf-8").read()
        t_clean_lines = strip_comments_and_strings_lines(t_raw)
        for idx, line in enumerate(t_clean_lines, 1):
            for al in AUTOLOAD_NAMES:
                if re.search(rf"\b{al}\b", line):
                    errors.append(f"Direct autoload ref in headless test {tf}:{idx}: {al}")
        local_defs = {}
        for dm in re.finditer(r"static\s+func\s+(\w+)\s*\(([^)]*)\)", t_raw, re.S):
            fname = dm.group(1)
            p_str = dm.group(2).strip()
            if not p_str:
                local_defs[fname] = (0, 0)
            else:
                params = [p.strip() for p in p_str.split(",") if p.strip()]
                req = sum(1 for p in params if "=" not in p)
                local_defs[fname] = (req, len(params))
        for idx, line in enumerate(t_clean_lines, 1):
            st = line.strip()
            if not st or st.startswith("static func") or st.startswith("func"):
                continue
            for fname, (min_a, max_a) in local_defs.items():
                for cm in re.finditer(rf"(?<![.\w]){re.escape(fname)}\s*\(", st):
                    pos = cm.end()
                    depth = 1
                    commas = 0
                    has_arg = False
                    while pos < len(st) and depth > 0:
                        ch = st[pos]
                        if ch in "([{":
                            depth += 1
                        elif ch in ")]}":
                            depth -= 1
                        elif ch == "," and depth == 1:
                            commas += 1
                        elif depth == 1 and not ch.isspace():
                            has_arg = True
                        pos += 1
                    if depth == 0:
                        argc = (commas + 1) if has_arg else 0
                        if argc < min_a or argc > max_a:
                            errors.append(f"Test arity mismatch in {tf}:{idx}: {fname}() got {argc}, expected {min_a}..{max_a}")

    for req_runner in ["tests/run_tests.gd", "tests/run_tests.tscn", "tests/run_tests_scene.gd", "tests/test_suite_runner.gd", "tests/verify_scripts.tscn", "tests/verify_scripts.gd"]:
        if not os.path.exists(req_runner):
            errors.append(f"Missing test runner file: {req_runner}")

    reg_path = "tests/test_suite_runner.gd" if os.path.exists("tests/test_suite_runner.gd") else "tests/run_tests.gd"
    suite_files: List[str] = []
    total_tests = 0
    if os.path.exists(reg_path):
        rt_txt = open(reg_path, "r", encoding="utf-8").read()
        suite_files = re.findall(r'"(res://tests/test_[^"]+\.gd)"', rt_txt)
        for sf in suite_files:
            dp = sf[6:]
            if os.path.exists(dp):
                total_tests += len(re.findall(r"^(?:static\s+)?func\s+(_?test_\w+)\s*\(", open(dp, "r", encoding="utf-8").read(), re.M))
        for tf in sorted(glob.glob("tests/test_*.gd")):
            if tf == "tests/test_suite_runner.gd":
                continue
            if f"res://{tf.replace(os.sep, '/')}" not in suite_files:
                warnings.append(f"Unregistered test file: {tf}")
    record("Test runner & zero-autoload isolation", be, f"{len(suite_files)} suites, {total_tests} test funcs")

    # 10. EventBus signals & offline/traffic constraints
    be = len(errors)
    eb_signals: Set[str] = set()
    eb_path = "scripts/managers/event_bus.gd"
    if os.path.exists(eb_path):
        for line in open(eb_path, "r", encoding="utf-8"):
            m = re.match(r"^signal\s+(\w+)", line)
            if m:
                eb_signals.add(m.group(1))
    eb_use = re.compile(r"EventBus\.(\w+)\.(connect|disconnect|emit)\b")
    forbidden_net = re.compile(r"\b(HTTPRequest|HTTPClient|WebSocketPeer|StreamPeerTCP|PacketPeerUDP|ENetMultiplayerPeer|MultiplayerAPI)\b")
    forbidden_traffic = re.compile(r"\b(RigidBody3D|VehicleBody3D|RayCast3D|ShapeCast3D|intersect_ray)\b")
    for gf in gd_files:
        lines = strip_comments_and_strings_lines(open(gf, "r", encoding="utf-8").read())
        conn: Set[str] = set()
        disc: Set[str] = set()
        for idx, line in enumerate(lines, 1):
            if gf != eb_path:
                for m in eb_use.finditer(line):
                    sig, op = m.group(1), m.group(2)
                    if sig not in eb_signals:
                        errors.append(f"Unknown EventBus signal {sig} in {gf}:{idx}")
                    if op == "connect":
                        conn.add(sig)
                    elif op == "disconnect":
                        disc.add(sig)
            mn = forbidden_net.search(line)
            if mn:
                errors.append(f"Forbidden network API {mn.group(1)} in {gf}:{idx}")
            if gf.startswith("scripts/traffic/"):
                mt = forbidden_traffic.search(line)
                if mt:
                    errors.append(f"Forbidden traffic node/API {mt.group(1)} in {gf}:{idx}")
        missing = conn - disc
        if missing:
            warnings.append(f"EventBus connect without disconnect in {gf}: {sorted(missing)}")
    record("EventBus signals, offline & traffic rules", be, f"{len(shader_files)} shaders, {len(eb_signals)} signals")

    # 11. Road network cross-references
    be = len(errors)
    rn_path = "data/locations/road_network.json"
    if os.path.exists(rn_path):
        rn = json.load(open(rn_path, "r", encoding="utf-8"))
        seg_ids = {s["id"] for s in rn.get("segments", [])}
        junc_ids = {j["id"] for j in rn.get("junctions", [])}
        for s in rn.get("segments", []):
            for ns in s.get("next_segments", []):
                if ns not in seg_ids:
                    errors.append(f"road_network.json segment {s['id']} bad next_segment {ns}")
            for jf in ("from_junction", "to_junction"):
                jv = s.get(jf, "")
                if jv and jv not in junc_ids:
                    errors.append(f"road_network.json segment {s['id']} bad {jf} {jv}")
        record("Road network cross-references", be, f"{len(seg_ids)} segs, {len(junc_ids)} juncs")

    # Build report
    report_lines = [
        "# Static Validation Report — Shuklaganj Streets",
        "",
        f"- **Inventory:** `{len(gd_files)} .gd`, `{len(tscn_files)} .tscn`, `{len(shader_files)} .gdshader`, `{len(json_files)} .json` (`{len(data_json)}` in `data/`)",
        f"- **Errors:** `{len(errors)}`",
        f"- **Warnings:** `{len(warnings)}`",
        "",
        "| Check | Status | Details |",
        "|---|---|---|",
    ]
    for name, status, detail in checks:
        report_lines.append(f"| {name} | **{status}** | {detail} |")
    if errors:
        report_lines.extend(["", "## Errors", ""])
        report_lines.extend(f"- {e}" for e in errors)
    if warnings:
        report_lines.extend(["", "## Warnings", ""])
        report_lines.extend(f"- {w}" for w in warnings)
    report_text = "\n".join(report_lines) + "\n"

    if args.report:
        os.makedirs(os.path.dirname(args.report) or ".", exist_ok=True)
        with open(args.report, "w", encoding="utf-8") as out_fh:
            out_fh.write(report_text)

    print(report_text)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())

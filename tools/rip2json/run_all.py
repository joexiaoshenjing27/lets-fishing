"""Orchestrate rip2json conversion and generate rip/INVENTORY.md & rip/SETTINGS.md."""

from __future__ import annotations
import os
import sys
import json
import time
import collections

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import coords
import unity_yaml
import decode_mesh
import export_materials
import export_anims
import export_scenes
import export_ui

REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
UNITY_ROOT = os.path.join(REPO_ROOT, "rip", "unity", "ExportedProject")
OUT_DIR = os.path.join(REPO_ROOT, "rip", "json")


def export_project_settings(unity_root: str, out_dir: str) -> dict:
    ps_dir = os.path.join(unity_root, "ProjectSettings")
    out = {}
    for name in ("TimeManager.asset", "DynamicsManager.asset", "TagManager.asset", "GraphicsSettings.asset", "QualitySettings.asset", "AudioManager.asset"):
        p = os.path.join(ps_dir, name)
        if not os.path.isfile(p):
            continue
        docs = unity_yaml.parse_unity_yaml(p)
        if docs:
            out[name] = docs[0].data

    # Compute fixed timestep cleanly
    tm = out.get("TimeManager.asset", {})
    ft = tm.get("Fixed Timestep", 0.02)
    if isinstance(ft, dict):
        rate = ft.get("m_Rate", {})
        num = float(rate.get("m_Numerator", 1))
        den = float(rate.get("m_Denominator", 1))
        cnt = float(ft.get("m_Count", 1))
        fixed_dt = cnt / (num / den) if num else 0.02
    else:
        fixed_dt = float(ft)

    dm = out.get("DynamicsManager.asset", {})
    grav = dm.get("m_Gravity", {"x": 0, "y": -9.81, "z": 0})
    layers = (out.get("TagManager.asset", {}) or {}).get("layers", [])
    tags = (out.get("TagManager.asset", {}) or {}).get("tags", [])

    # Parse collision matrix hex (32 x uint32 little-endian)
    mat_hex = str(dm.get("m_LayerCollisionMatrix", ""))
    coll_matrix = []
    if len(mat_hex) >= 256:
        raw = bytes.fromhex(mat_hex[:256])
        for i in range(32):
            v = int.from_bytes(raw[i * 4:(i + 1) * 4], "little")
            coll_matrix.append(v)

    summary = {
        "fixedTimestep": fixed_dt,
        "physicsTicksPerSecond": round(1.0 / fixed_dt) if fixed_dt > 0 else 50,
        "gravity": coords.pos(grav),
        "layers": [l if l else "" for l in layers],
        "tags": list(tags),
        "collisionMatrix": coll_matrix,
        "defaultSolverIterations": int(dm.get("m_DefaultSolverIterations", 6)),
        "bounceThreshold": float(dm.get("m_BounceThreshold", 2.0)),
    }
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "project_settings.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, ensure_ascii=False, indent=2)
    return summary


def write_inventory_and_settings(unity_root: str, out_dir: str, ps: dict, reports: dict) -> None:
    counts = collections.Counter()
    cs_game = 0
    for dp, _dn, fns in os.walk(os.path.join(unity_root, "Assets")):
        for fn in fns:
            if fn.endswith(".meta"):
                continue
            ext = os.path.splitext(fn)[1].lower()
            counts[ext] += 1
            if ext == ".cs" and "Assembly-CSharp" in dp and "firstpass" not in dp:
                cs_game += 1

    inv_lines = [
        "# AssetRipper 解包清单 (INVENTORY.md)",
        "",
        f"- 导出路径：`{unity_root}`",
        f"- Assembly-CSharp 脚本数：`{cs_game}`",
        "",
        "## 按扩展名统计",
        "",
        "| 扩展名 | 数量 |",
        "| :--- | ---: |",
    ]
    for ext, cnt in counts.most_common():
        inv_lines.append(f"| `{ext or '(none)'}` | {cnt} |")
    inv_lines += [
        "",
        "## rip2json 转换统计",
        "",
        f"```json\n{json.dumps(reports, ensure_ascii=False, indent=2)}\n```",
    ]
    with open(os.path.join(REPO_ROOT, "rip", "INVENTORY.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(inv_lines) + "\n")

    # SETTINGS.md with ProjectSettings + every scene's RenderSettings/LightmapSettings/Lights
    st_lines = [
        "# 引擎与场景渲染设置 (SETTINGS.md)",
        "",
        "## ProjectSettings",
        f"- 固定时间步长 (Fixed Timestep): `{ps['fixedTimestep']:.6f}s` → Godot `physics_ticks_per_second = {ps['physicsTicksPerSecond']}`",
        f"- 重力: `{ps['gravity']}`",
        f"- 求解迭代次数: `{ps['defaultSolverIterations']}`, 弹跳阈值: `{ps['bounceThreshold']}`",
        f"- Tags ({len(ps['tags'])}): `{ps['tags']}`",
        "",
        "### 物理层 (Layers → Godot 1-based)",
        "",
        "| Unity Index | Godot Layer | 名称 |",
        "| ---: | ---: | :--- |",
    ]
    for idx, lname in enumerate(ps["layers"]):
        if lname:
            st_lines.append(f"| {idx} | {idx + 1} | `{lname}` |")

    st_lines += ["", "## 场景 RenderSettings / LightmapSettings / Lights", ""]
    sc_dir = os.path.join(out_dir, "scenes")
    for fn in sorted(os.listdir(sc_dir)):
        if not fn.endswith(".json") or fn.startswith("_"):
            continue
        with open(os.path.join(sc_dir, fn), "r", encoding="utf-8") as f:
            sc = json.load(f)
        rs = sc.get("renderSettings", {})
        ls = sc.get("lightmapSettings", {})
        st_lines.append(f"### `{sc['name']}` ({sc['nodeCount']} 节点, {len(sc.get('lightmaps', []))} 组光照贴图)")
        st_lines.append(
            f"- Fog: `{rs.get('fog')}` mode=`{rs.get('fogMode')}` color=`{rs.get('fogColor')}` density=`{rs.get('fogDensity')}` start=`{rs.get('linearFogStart')}` end=`{rs.get('linearFogEnd')}`"
        )
        st_lines.append(
            f"- Ambient: mode=`{rs.get('ambientMode')}` sky=`{rs.get('ambientSkyColor')}` eq=`{rs.get('ambientEquatorColor')}` ground=`{rs.get('ambientGroundColor')}` intensity=`{rs.get('ambientIntensity')}`"
        )
        sb = rs.get("skyboxMaterial") or {}
        st_lines.append(f"- Skybox: `{sb.get('path') or sb.get('guid')}`")
        st_lines.append(
            f"- Lightmap: baked=`{ls.get('enableBakedLightmaps')}` bakeMode=`{ls.get('lightmapsBakeMode')}` mixedMode=`{ls.get('mixedBakeMode')}` indirectScale=`{ls.get('indirectOutputScale')}`"
        )
        lights = []
        for nd in sc.get("nodes", {}).values():
            for c in nd.get("components", []):
                if c.get("classID") == 108:
                    lights.append((nd["name"], nd["active"], c))
        if lights:
            st_lines.append("- Lights:")
            for lname, act, lc in lights:
                lm_mode = {1: "Mixed", 2: "Baked", 4: "Realtime"}.get(lc.get("lightmapping"), str(lc.get("lightmapping")))
                lt = {0: "Spot", 1: "Directional", 2: "Point", 3: "Area"}.get(lc.get("lightType"), str(lc.get("lightType")))
                st_lines.append(f"  - `{lname}` (active={act}): `{lt}` `{lm_mode}` color=`{lc.get('color')}` intensity=`{lc.get('intensity')}` range=`{lc.get('range')}` shadow=`{lc.get('shadowType')}`")
        st_lines.append("")

    with open(os.path.join(REPO_ROOT, "rip", "SETTINGS.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(st_lines) + "\n")


def main() -> None:
    t0 = time.time()
    coords.self_test()
    if not os.path.isdir(UNITY_ROOT):
        raise SystemExit(f"Unity export not found at: {UNITY_ROOT}")
    os.makedirs(OUT_DIR, exist_ok=True)

    print("1/6 Building GUID index...", flush=True)
    guid_index = unity_yaml.build_guid_index(UNITY_ROOT)
    unity_yaml.save_guid_index(guid_index, os.path.join(OUT_DIR, "guid_index.json"))
    print(f"    Indexed {len(guid_index)} GUIDs", flush=True)

    print("2/6 Exporting ProjectSettings...", flush=True)
    ps = export_project_settings(UNITY_ROOT, OUT_DIR)
    print(f"    Fixed dt={ps['fixedTimestep']:.6f}s ({ps['physicsTicksPerSecond']} Hz), gravity={ps['gravity']}", flush=True)

    print("3/6 Decoding Meshes...", flush=True)
    r_mesh = decode_mesh.export_all_meshes(UNITY_ROOT, guid_index, OUT_DIR)
    print(f"    Meshes: {r_mesh['exported']} exported, {r_mesh['skipped']} skipped, {len(r_mesh['errors'])} errors", flush=True)

    print("4/6 Exporting Materials...", flush=True)
    r_mat = export_materials.export_all_materials(UNITY_ROOT, guid_index, OUT_DIR)
    print(f"    Materials: {r_mat['exported']} exported, {r_mat['shaderCount']} shaders, {len(r_mat['errors'])} errors", flush=True)

    print("5/6 Exporting Scenes & Prefabs...", flush=True)
    r_sc = export_scenes.export_all_scenes_and_prefabs(UNITY_ROOT, guid_index, OUT_DIR)
    print(f"    Scenes: {r_sc['scenes']}, Prefabs: {r_sc['prefabs']}, {len(r_sc['errors'])} errors", flush=True)

    print("6/6 Exporting Animations, Controllers & UI...", flush=True)
    r_anim = export_anims.export_all_anims(UNITY_ROOT, guid_index, OUT_DIR)
    r_sp = export_ui.export_sprites(UNITY_ROOT, guid_index, OUT_DIR)
    r_cv = export_ui.extract_ui_canvases(OUT_DIR)
    print(f"    Anims: {r_anim['anims']}, Controllers: {r_anim['controllers']}, Sprites: {r_sp['sprites']}, Canvases: {r_cv['canvases']}", flush=True)

    reports = {
        "meshes": {"exported": r_mesh["exported"], "skipped": r_mesh["skipped"], "errorCount": len(r_mesh["errors"]), "errorsSample": r_mesh["errors"][:10]},
        "materials": {"exported": r_mat["exported"], "shaderCount": r_mat["shaderCount"], "errorCount": len(r_mat["errors"]), "errorsSample": r_mat["errors"][:10]},
        "scenes": {"scenes": r_sc["scenes"], "prefabs": r_sc["prefabs"], "errorCount": len(r_sc["errors"]), "errorsSample": r_sc["errors"][:10]},
        "anims": {"anims": r_anim["anims"], "controllers": r_anim["controllers"], "errorCount": len(r_anim["errors"])},
        "ui": {"sprites": r_sp["sprites"], "canvases": r_cv["canvases"], "errorCount": len(r_sp["errors"])},
    }
    write_inventory_and_settings(UNITY_ROOT, OUT_DIR, ps, reports)
    print(f"DONE in {time.time() - t0:.1f}s!", flush=True)


if __name__ == "__main__":
    main()

"""Export Unity .mat files into JSON with shader GUID/name, TexEnvs, Floats, Colors, keywords."""

from __future__ import annotations
import os
import json
import unity_yaml


def _build_shader_name_map(unity_root: str, guid_index: dict[str, str]) -> dict[str, str]:
    """Map shader GUID -> Unity shader name (e.g., 'Shader Graphs/DefaultShader')."""
    import re
    out: dict[str, str] = {}
    name_re = re.compile(r'^\s*Shader\s+"([^"]+)"', re.M)
    yaml_name_re = re.compile(r'm_Name:\s*(.+)$', re.M)
    for guid, rel in guid_index.items():
        if not (rel.endswith(".shader") or rel.endswith(".asset")):
            continue
        full = os.path.join(unity_root, rel.replace("/", os.sep))
        if not os.path.isfile(full):
            continue
        if rel.endswith(".shader"):
            try:
                with open(full, "r", encoding="utf-8", errors="ignore") as f:
                    head = f.read(4096)
                m = name_re.search(head)
                if m:
                    out[guid] = m.group(1).strip()
            except OSError:
                pass
    return out


def export_all_materials(unity_root: str, guid_index: dict[str, str], out_dir: str) -> dict:
    path_to_guid = {v: k for k, v in guid_index.items()}
    shader_names = _build_shader_name_map(unity_root, guid_index)
    mat_out = os.path.join(out_dir, "materials")
    os.makedirs(mat_out, exist_ok=True)
    exported = 0
    errors: list[str] = []
    index: dict[str, dict] = {}

    assets_dir = os.path.join(unity_root, "Assets")
    for dp, _dn, fns in os.walk(assets_dir):
        for fn in fns:
            if not fn.endswith(".mat"):
                continue
            full = os.path.join(dp, fn)
            rel = os.path.relpath(full, unity_root).replace("\\", "/")
            guid = path_to_guid.get(rel, "noguid_" + str(abs(hash(rel))))
            try:
                docs = unity_yaml.parse_unity_yaml(full)
                for doc in docs:
                    if doc.class_id != 21:
                        continue
                    d = doc.data
                    sh_ref = unity_yaml.ref_to_dict(d.get("m_Shader"), guid_index)
                    sh_guid = sh_ref.get("guid") if sh_ref else None
                    sh_name = shader_names.get(sh_guid, "") if sh_guid else ""
                    if not sh_name and sh_ref and sh_ref.get("path"):
                        sh_name = os.path.splitext(os.path.basename(sh_ref["path"]))[0]
                    def _iter_kv(obj):
                        if isinstance(obj, dict):
                            for k, v in obj.items():
                                yield k, v
                        elif isinstance(obj, list):
                            for item in obj:
                                if isinstance(item, dict):
                                    for k, v in item.items():
                                        yield k, v

                    props = d.get("m_SavedProperties", {}) or {}
                    tex_envs = {}
                    for k, v in _iter_kv(props.get("m_TexEnvs")):
                        if isinstance(v, dict):
                            tex_envs[k] = {
                                "texture": unity_yaml.ref_to_dict(v.get("m_Texture"), guid_index),
                                "scale": [float((v.get("m_Scale") or {}).get("x", 1.0)), float((v.get("m_Scale") or {}).get("y", 1.0))],
                                "offset": [float((v.get("m_Offset") or {}).get("x", 0.0)), float((v.get("m_Offset") or {}).get("y", 0.0))],
                            }
                    floats = {}
                    for k, v in _iter_kv(props.get("m_Floats")):
                        try:
                            floats[k] = float(v)
                        except (TypeError, ValueError):
                            pass
                    ints = {}
                    for k, v in _iter_kv(props.get("m_Ints")):
                        try:
                            ints[k] = int(v)
                        except (TypeError, ValueError):
                            pass
                    colors = {}
                    for k, v in _iter_kv(props.get("m_Colors")):
                        if isinstance(v, dict):
                            colors[k] = [float(v.get("r", 0)), float(v.get("g", 0)), float(v.get("b", 0)), float(v.get("a", 1))]

                    kws = d.get("m_ValidKeywords") or d.get("m_ShaderKeywords") or []
                    if isinstance(kws, str):
                        kws = [x for x in kws.split() if x]

                    mat_json = {
                        "name": str(d.get("m_Name", os.path.splitext(fn)[0])),
                        "guid": guid,
                        "fileID": doc.file_id,
                        "source": rel,
                        "shader": sh_ref,
                        "shaderName": sh_name,
                        "renderQueue": int(d.get("m_CustomRenderQueue", -1)),
                        "keywords": kws,
                        "enableInstancing": bool(d.get("m_EnableInstancingVariants", False)),
                        "doubleSidedGI": bool(d.get("m_DoubleSidedGI", False)),
                        "texEnvs": tex_envs,
                        "floats": floats,
                        "ints": ints,
                        "colors": colors,
                    }
                    out_path = os.path.join(mat_out, f"{guid}.json")
                    with open(out_path, "w", encoding="utf-8") as f:
                        json.dump(mat_json, f, ensure_ascii=False, indent=2)
                    index[guid] = {"name": mat_json["name"], "shaderName": sh_name, "source": rel}
                    exported += 1
            except Exception as ex:
                errors.append(f"{rel}: {ex}")

    with open(os.path.join(mat_out, "_index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2, sort_keys=True)
    with open(os.path.join(mat_out, "_shaders.json"), "w", encoding="utf-8") as f:
        json.dump(shader_names, f, ensure_ascii=False, indent=2, sort_keys=True)
    return {"exported": exported, "shaderCount": len(shader_names), "errors": errors}

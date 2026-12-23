"""Export Unity Sprite assets (rect/border/pivot/texture) and summarize uGUI Canvases
from exported scenes/prefabs into rip/json/ui/.
"""

from __future__ import annotations
import os
import json
import unity_yaml


def export_sprites(unity_root: str, guid_index: dict[str, str], out_dir: str) -> dict:
    path_to_guid = {v: k for k, v in guid_index.items()}
    ui_out = os.path.join(out_dir, "ui")
    os.makedirs(ui_out, exist_ok=True)
    sprites: dict[str, dict] = {}
    errors: list[str] = []

    assets_dir = os.path.join(unity_root, "Assets")
    for dp, _dn, fns in os.walk(assets_dir):
        for fn in fns:
            if not fn.endswith(".asset"):
                continue
            full = os.path.join(dp, fn)
            try:
                with open(full, "r", encoding="utf-8", errors="ignore") as f:
                    head = f.read(256)
            except OSError:
                continue
            if "!u!213" not in head:
                continue
            rel = os.path.relpath(full, unity_root).replace("\\", "/")
            guid = path_to_guid.get(rel, "noguid_" + str(abs(hash(rel))))
            try:
                docs = unity_yaml.parse_unity_yaml(full)
                for doc in docs:
                    if doc.class_id != 213:
                        continue
                    d = doc.data
                    rect = d.get("m_Rect", {}) or {}
                    border = d.get("m_Border", {}) or {}
                    pivot = d.get("m_Pivot", {}) or {}
                    rd = d.get("m_RD", {}) or {}
                    tex_ref = unity_yaml.ref_to_dict(rd.get("texture"), guid_index)
                    tr = rd.get("textureRect", {}) or {}
                    key = f"{guid}_{doc.file_id}"
                    sprites[key] = {
                        "name": str(d.get("m_Name", os.path.splitext(fn)[0])),
                        "guid": guid,
                        "fileID": doc.file_id,
                        "source": rel,
                        "rect": [float(rect.get("x", 0)), float(rect.get("y", 0)), float(rect.get("width", 0)), float(rect.get("height", 0))],
                        "textureRect": [float(tr.get("x", 0)), float(tr.get("y", 0)), float(tr.get("width", 0)), float(tr.get("height", 0))],
                        "border": [float(border.get("x", 0)), float(border.get("y", 0)), float(border.get("z", 0)), float(border.get("w", 0))],
                        "pivot": [float(pivot.get("x", 0.5)), float(pivot.get("y", 0.5))],
                        "pixelsToUnits": float(d.get("m_PixelsToUnits", 100.0)),
                        "texture": tex_ref,
                    }
            except Exception as ex:
                errors.append(f"{rel}: {ex}")

    with open(os.path.join(ui_out, "sprites.json"), "w", encoding="utf-8") as f:
        json.dump(sprites, f, ensure_ascii=False, indent=2, sort_keys=True)
    return {"sprites": len(sprites), "errors": errors}


def extract_ui_canvases(out_dir: str) -> dict:
    """Extract every Canvas subtree from scenes/*.json and prefabs/*.json into ui/canvases/*.json."""
    ui_canvases = os.path.join(out_dir, "ui", "canvases")
    os.makedirs(ui_canvases, exist_ok=True)
    count = 0
    index = {}
    for sub in ("scenes", "prefabs"):
        src_dir = os.path.join(out_dir, sub)
        if not os.path.isdir(src_dir):
            continue
        for fn in sorted(os.listdir(src_dir)):
            if not fn.endswith(".json") or fn.startswith("_"):
                continue
            with open(os.path.join(src_dir, fn), "r", encoding="utf-8") as f:
                data = json.load(f)
            nodes = data.get("nodes", {})
            for tf_id, node in nodes.items():
                has_canvas = any(c.get("classID") == 223 for c in node.get("components", []))
                if not has_canvas:
                    continue
                # Collect subtree
                sub_nodes = {}
                stack = [str(tf_id)]
                while stack:
                    cur = stack.pop()
                    nd = nodes.get(cur)
                    if not nd:
                        continue
                    sub_nodes[cur] = nd
                    for ch in nd.get("childrenIDs", []):
                        stack.append(str(ch))
                safe_name = f"{sub}__{os.path.splitext(fn)[0]}__{node['name'].replace(' ', '_')}_{tf_id}"
                with open(os.path.join(ui_canvases, f"{safe_name}.json"), "w", encoding="utf-8") as f:
                    json.dump({"rootID": int(tf_id), "source": data.get("source"), "nodes": sub_nodes}, f, ensure_ascii=False)
                index[safe_name] = {"source": data.get("source"), "name": node["name"], "nodes": len(sub_nodes)}
                count += 1

    with open(os.path.join(ui_canvases, "_index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2, sort_keys=True)
    return {"canvases": count}

"""Copy ripped raw assets (textures, audio, fonts, lightmaps) into game/ripped/
and write rip/json/asset_paths.json mapping Unity GUID and relative path -> Godot res:// path.
"""

from __future__ import annotations
import os
import json
import shutil

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
UNITY_ROOT = os.path.join(REPO_ROOT, "rip", "unity", "ExportedProject")
JSON_DIR = os.path.join(REPO_ROOT, "rip", "json")
GAME_RIPPED = os.path.join(REPO_ROOT, "game", "ripped")


def stage() -> None:
    guid_index = json.load(open(os.path.join(JSON_DIR, "guid_index.json"), encoding="utf-8"))
    path_to_guid = {v: k for k, v in guid_index.items()}

    guid_to_res: dict[str, str] = {}
    rel_to_res: dict[str, str] = {}
    counts = {"textures": 0, "audio": 0, "fonts": 0, "lightmaps": 0}

    assets_root = os.path.join(UNITY_ROOT, "Assets")
    for dp, _dn, fns in os.walk(assets_root):
        for fn in fns:
            if fn.endswith(".meta"):
                continue
            ext = os.path.splitext(fn)[1].lower()
            full = os.path.join(dp, fn)
            rel_assets = os.path.relpath(full, assets_root).replace("\\", "/")
            rel_unity = "Assets/" + rel_assets

            cat = None
            if ext == ".exr" and "Lightmap-" in fn:
                cat = "lightmaps"
            elif ext in (".png", ".jpg", ".jpeg", ".tga", ".exr"):
                cat = "textures"
            elif ext in (".ogg", ".wav", ".mp3"):
                cat = "audio"
            elif ext in (".ttf", ".otf"):
                cat = "fonts"
            else:
                continue

            dst = os.path.join(GAME_RIPPED, cat, rel_assets.replace("/", os.sep))
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            if not os.path.isfile(dst) or os.path.getsize(dst) != os.path.getsize(full):
                shutil.copy2(full, dst)

            res_path = f"res://ripped/{cat}/{rel_assets}"
            rel_to_res[rel_unity] = res_path
            guid = path_to_guid.get(rel_unity)
            if guid:
                guid_to_res[guid] = res_path
            counts[cat] += 1

    out = {"byGuid": guid_to_res, "byRel": rel_to_res, "counts": counts}
    with open(os.path.join(JSON_DIR, "asset_paths.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2, sort_keys=True)
    print("Staged assets:", counts)


if __name__ == "__main__":
    stage()

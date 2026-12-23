"""Extract exact baked lightmap index and tiling/offset for every MeshRenderer
from compiled Unity level0..level11 binaries using UnityPy.
"""

from __future__ import annotations
import os
import json
import UnityPy

GAME_DATA = r"D:\SteamLibrary\steamapps\common\How to Fish\How to Fish\How to Fish_Data"
OUT_PATH = r"c:\Users\xiaos\Documents\※Game\lets-fishing\rip\json\lightmap_overrides.json"

SCENE_ORDER = [
    "Game", "Island1", "Island2", "Island3", "Island4", "Island5",
    "DevIsland", "Mini1", "Mini2", "Mini3", "Mini4", "Mini5",
]


def extract() -> None:
    out: dict[str, dict[str, dict]] = {}
    for idx, sname in enumerate(SCENE_ORDER):
        lvl_path = os.path.join(GAME_DATA, f"level{idx}")
        if not os.path.isfile(lvl_path):
            continue
        env = UnityPy.load(lvl_path)
        go_names: dict[int, str] = {}
        for o in env.objects:
            if o.type.name == "GameObject":
                try:
                    go_names[o.path_id] = o.read().m_Name
                except Exception:
                    pass
        scene_map: dict[str, dict] = {}
        for o in env.objects:
            if o.type.name == "MeshRenderer":
                try:
                    t = o.read_typetree()
                except Exception:
                    continue
                lmi = int(t.get("m_LightmapIndex", 65535))
                if 0 <= lmi < 65534:
                    go_pid = (t.get("m_GameObject") or {}).get("m_PathID", 0)
                    nm = go_names.get(go_pid, "")
                    st = t.get("m_LightmapTilingOffset") or {}
                    if nm:
                        scene_map[nm] = {
                            "index": lmi,
                            "st": [float(st.get("x", 1)), float(st.get("y", 1)), float(st.get("z", 0)), float(st.get("w", 0))],
                        }
        out[sname] = scene_map
        print(f"  level{idx} ({sname}): {len(scene_map)} lightmapped renderers")

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
    print("Wrote:", OUT_PATH)


if __name__ == "__main__":
    extract()

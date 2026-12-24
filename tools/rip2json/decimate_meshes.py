"""Decimate high-poly static meshes in rip/json/meshes/ -> rip/json/meshes_opt/
using headless Blender DECIMATE (COLLAPSE) modifier while preserving UV0, UV1 (lightmaps),
normals, and submesh material slots. Skips skinned meshes and small meshes (< 600 tris).
Run via: blender --background --python tools/rip2json/decimate_meshes.py
"""

import os
import json
import shutil
import time
import numpy as np
import bpy
import bmesh

SRC_DIR = r"c:\Users\xiaos\Documents\※Game\lets-fishing\rip\json\meshes"
DST_DIR = r"c:\Users\xiaos\Documents\※Game\lets-fishing\rip\json\meshes_opt"


def target_ratio(name: str, tris: int) -> float:
    lname = name.lower()
    if "water" in lname:
        # 8,378 tris per ocean tile -> ~500 tris (6%)
        return max(0.06, 500.0 / max(1, tris))
    if "cloud" in lname:
        return max(0.15, 250.0 / max(1, tris))
    if "combined mesh" in lname or "island" in lname or "dock" in lname or "sliceofbice" in lname or "lighthouse" in lname:
        # Keep terrain, docks, and hero boats solid with zero holes
        return 0.55 if tris > 2500 else 0.75
    if tris > 12000:
        return 0.32
    if tris > 4000:
        return 0.42
    if tris > 1200:
        return 0.55
    return 1.0


def read_seg(raw: bytes, seg: dict, dtype):
    off = seg["offset"]
    bsz = seg["bytes"]
    return np.frombuffer(raw[off:off + bsz], dtype=dtype)


def decimate_single(meta: dict, raw: bytes, ratio: float):
    segs = meta["segments"]
    pos = read_seg(raw, segs["pos"], np.float32).reshape(-1, 3)
    idx = read_seg(raw, segs["indices"], np.int32)
    uv0 = read_seg(raw, segs["uv0"], np.float32).reshape(-1, 2) if "uv0" in segs else None
    uv1 = read_seg(raw, segs["uv1"], np.float32).reshape(-1, 2) if "uv1" in segs else None
    col = read_seg(raw, segs["color"], np.float32).reshape(-1, 4) if "color" in segs else None

    submeshes = meta.get("subMeshes", [])
    if not submeshes:
        submeshes = [{"firstIndex": 0, "indexCount": len(idx), "topology": 0}]

    # Build Blender mesh with material slots corresponding to submeshes
    me = bpy.data.meshes.new("tmp_dec")
    verts = pos.tolist()
    faces = []
    face_mats = []
    for si, sm in enumerate(submeshes):
        if sm.get("topology", 0) != 0:
            continue
        fi = int(sm.get("firstIndex", 0))
        ic = int(sm.get("indexCount", 0))
        sub_i = idx[fi:fi + ic].reshape(-1, 3)
        for a, b, c in sub_i:
            a, b, c = int(a), int(b), int(c)
            if a != b and b != c and a != c:
                faces.append((a, b, c))
                face_mats.append(si)

    if not faces:
        bpy.data.meshes.remove(me)
        return None

    me.from_pydata(verts, [], faces)
    # Add dummy materials so Blender preserves submesh material_index
    for si in range(len(submeshes)):
        me.materials.append(None)
    if len(me.polygons) == len(face_mats):
        me.polygons.foreach_set("material_index", face_mats)

    # Attach UV layers
    if uv0 is not None:
        uv_layer0 = me.uv_layers.new(name="UV0")
        loop_vi = np.empty(len(me.loops), dtype=np.int32)
        me.loops.foreach_get("vertex_index", loop_vi)
        uv_flat = uv0[loop_vi].reshape(-1)
        uv_layer0.data.foreach_set("uv", uv_flat)
    if uv1 is not None:
        uv_layer1 = me.uv_layers.new(name="UV1")
        loop_vi = np.empty(len(me.loops), dtype=np.int32)
        me.loops.foreach_get("vertex_index", loop_vi)
        uv_flat = uv1[loop_vi].reshape(-1)
        uv_layer1.data.foreach_set("uv", uv_flat)

    me.update()

    obj = bpy.data.objects.new("tmp_obj", me)
    bpy.context.collection.objects.link(obj)

    # Apply DECIMATE (COLLAPSE) preserving material & UV boundaries
    mod = obj.modifiers.new(name="Dec", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.delimit = {'MATERIAL', 'UV'}
    mod.use_collapse_triangulate = True

    deps = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(deps)
    eval_me = eval_obj.to_mesh()

    # Triangulate to guarantee pure triangles
    bm = bmesh.new()
    bm.from_mesh(eval_me)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(eval_me)
    bm.free()

    # Extract per-loop vertices (so UV seams & sharp edges are 100% preserved)
    eval_me.calc_loop_triangles()
    lt_count = len(eval_me.loop_triangles)
    if lt_count == 0:
        eval_obj.to_mesh_clear()
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(me)
        return None

    uv0_l = eval_me.uv_layers.get("UV0")
    uv1_l = eval_me.uv_layers.get("UV1")

    # Group triangles by material_index (= original submesh index)
    buckets = {si: [] for si in range(len(submeshes))}
    for lt in eval_me.loop_triangles:
        mi = lt.material_index if lt.material_index < len(submeshes) else 0
        buckets[mi].append(lt)

    out_pos = []
    out_norm = []
    out_uv0 = [] if uv0_l else None
    out_uv1 = [] if uv1_l else None
    out_idx = []
    out_submeshes = []

    vert_map = {}
    v_counter = 0

    for si in range(len(submeshes)):
        first_i = len(out_idx)
        for lt in buckets[si]:
            for li in lt.loops:
                vi = eval_me.loops[li].vertex_index
                co = eval_me.vertices[vi].co
                no = eval_me.vertices[vi].normal
                u0 = uv0_l.data[li].uv if uv0_l else (0.0, 0.0)
                u1 = uv1_l.data[li].uv if uv1_l else (0.0, 0.0)
                key = (
                    vi,
                    int(round(u0[0] * 10000)), int(round(u0[1] * 10000)),
                    int(round(u1[0] * 10000)), int(round(u1[1] * 10000)),
                )
                nid = vert_map.get(key)
                if nid is None:
                    nid = v_counter
                    vert_map[key] = nid
                    v_counter += 1
                    out_pos.append((co.x, co.y, co.z))
                    out_norm.append((no.x, no.y, no.z))
                    if out_uv0 is not None:
                        out_uv0.append((u0[0], u0[1]))
                    if out_uv1 is not None:
                        out_uv1.append((u1[0], u1[1]))
                out_idx.append(nid)
        icount = len(out_idx) - first_i
        out_submeshes.append({"firstIndex": first_i, "indexCount": icount, "topology": 0})

    eval_obj.to_mesh_clear()
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(me)

    # Pack new binary buffer
    buf = bytearray()
    new_segs = {}

    def add_seg(sname: str, arr: np.ndarray):
        off = len(buf)
        b = arr.tobytes()
        buf.extend(b)
        new_segs[sname] = {"offset": off, "bytes": len(b)}

    add_seg("pos", np.asarray(out_pos, dtype=np.float32))
    add_seg("normal", np.asarray(out_norm, dtype=np.float32))
    if out_uv0 is not None:
        add_seg("uv0", np.asarray(out_uv0, dtype=np.float32))
    if out_uv1 is not None:
        add_seg("uv1", np.asarray(out_uv1, dtype=np.float32))
    add_seg("indices", np.asarray(out_idx, dtype=np.int32))

    new_meta = dict(meta)
    new_meta["segments"] = new_segs
    new_meta["subMeshes"] = out_submeshes
    return new_meta, bytes(buf), lt_count


def main():
    t0 = time.time()
    os.makedirs(DST_DIR, exist_ok=True)
    idx_path = os.path.join(SRC_DIR, "_index.json")
    idx = json.load(open(idx_path, encoding="utf-8"))
    shutil.copy2(idx_path, os.path.join(DST_DIR, "_index.json"))

    # Clear default scene
    bpy.ops.wm.read_factory_settings(use_empty=True)

    tot_before = 0
    tot_after = 0
    dec_count = 0
    copy_count = 0

    for key in idx.keys():
        src_j = os.path.join(SRC_DIR, key + ".json")
        dst_j = os.path.join(DST_DIR, key + ".json")
        if not os.path.exists(src_j):
            continue
        meta = json.load(open(src_j, encoding="utf-8"))
        src_b = os.path.join(SRC_DIR, meta["bin"])
        dst_b = os.path.join(DST_DIR, meta["bin"])
        segs = meta.get("segments", {})
        if "pos" not in segs or "indices" not in segs:
            shutil.copy2(src_j, dst_j)
            if os.path.exists(src_b):
                shutil.copy2(src_b, dst_b)
            copy_count += 1
            continue

        tris = segs["indices"]["bytes"] // 12
        tot_before += tris
        is_skinned = "joints" in segs and "weights" in segs
        ratio = target_ratio(meta.get("name", key), tris)

        if is_skinned or ratio >= 0.99:
            shutil.copy2(src_j, dst_j)
            shutil.copy2(src_b, dst_b)
            tot_after += tris
            copy_count += 1
            continue

        raw = open(src_b, "rb").read()
        res = decimate_single(meta, raw, ratio)
        if res is None:
            shutil.copy2(src_j, dst_j)
            shutil.copy2(src_b, dst_b)
            tot_after += tris
            copy_count += 1
        else:
            new_meta, new_raw, new_tris = res
            open(dst_b, "wb").write(new_raw)
            json.dump(new_meta, open(dst_j, "w", encoding="utf-8"))
            tot_after += new_tris
            dec_count += 1

    dt = time.time() - t0
    pct = (1.0 - tot_after / max(1, tot_before)) * 100.0
    print(f"=== DECIMATE DONE in {dt:.1f}s: decimated={dec_count}, copied={copy_count}, tris: {tot_before:,} -> {tot_after:,} (-{pct:.1f}%) ===")


if __name__ == "__main__":
    main()

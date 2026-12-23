"""Decode Unity YAML Mesh .asset files into compact binary + JSON metadata
with coordinates converted from Unity LHS to Godot RHS via coords.py.
"""

from __future__ import annotations
import os
import re
import json
import struct
import numpy as np
import coords
import unity_yaml

_HEX_FIELD_RE = {
    "m_IndexBuffer": re.compile(r"^\s*m_IndexBuffer:\s*([0-9a-fA-F]+)\s*$", re.M),
    "_typelessdata": re.compile(r"^\s*_typelessdata:\s*([0-9a-fA-F]+)\s*$", re.M),
    "m_BoneNameHashes": re.compile(r"^\s*m_BoneNameHashes:\s*([0-9a-fA-F]+)\s*$", re.M),
}

FMT_INFO = {
    0: (np.float32, 4, "float"),
    1: (np.float16, 2, "float"),
    2: (np.uint8, 1, "unorm"),
    3: (np.int8, 1, "snorm"),
    4: (np.uint16, 2, "unorm"),
    5: (np.int16, 2, "snorm"),
    6: (np.uint8, 1, "uint"),
    7: (np.int8, 1, "sint"),
    8: (np.uint16, 2, "uint"),
    9: (np.int16, 2, "sint"),
    10: (np.uint32, 4, "uint"),
    11: (np.int32, 4, "sint"),
}

CHANNEL_NAMES = {
    0: "pos",
    1: "normal",
    2: "tangent",
    3: "color",
    4: "uv0",
    5: "uv1",
    6: "uv2",
    7: "uv3",
    8: "uv4",
    9: "uv5",
    10: "uv6",
    11: "uv7",
    12: "weights",
    13: "joints",
}


def _hex_to_bytes(h) -> bytes:
    if isinstance(h, (bytes, bytearray)):
        return bytes(h)
    if not h:
        return b""
    s = str(h).strip()
    if not s:
        return b""
    return bytes.fromhex(s)


def _decode_channel(raw: bytes, stream_base: int, stride: int, vcount: int, offset: int, fmt: int, dim: int) -> np.ndarray:
    dtype, bsz, kind = FMT_INFO[fmt]
    arr = np.frombuffer(raw, dtype=np.uint8, count=stride * vcount, offset=stream_base)
    arr = arr.reshape(vcount, stride)
    ch_bytes = arr[:, offset:offset + dim * bsz].copy().reshape(vcount, dim * bsz)
    vals = ch_bytes.view(dtype).reshape(vcount, dim)
    if kind == "float":
        return vals.astype(np.float32)
    elif kind == "unorm":
        maxv = 255.0 if bsz == 1 else 65535.0
        return vals.astype(np.float32) / maxv
    elif kind == "snorm":
        maxv = 127.0 if bsz == 1 else 32767.0
        return np.clip(vals.astype(np.float32) / maxv, -1.0, 1.0)
    elif kind == "uint":
        return vals.astype(np.int32)
    else:
        return vals.astype(np.int32)


def _compute_stream_layout(channels: list[dict], vcount: int, raw_len: int) -> tuple[dict[int, int], dict[int, int]]:
    strides: dict[int, int] = {}
    for ch in channels:
        dim = int(ch.get("dimension", 0)) & 0x0F
        if dim == 0:
            continue
        st = int(ch.get("stream", 0))
        off = int(ch.get("offset", 0))
        fmt = int(ch.get("format", 0))
        _, bsz, _ = FMT_INFO[fmt]
        end = off + dim * bsz
        if end > strides.get(st, 0):
            strides[st] = end
    # Try Unity alignment rules: 16-byte aligned between streams, then 4-byte, then unaligned
    sorted_streams = sorted(strides.keys())
    for align in (16, 4, 1):
        bases: dict[int, int] = {}
        cur = 0
        for st in sorted_streams:
            if align > 1 and cur % align != 0:
                cur += align - (cur % align)
            bases[st] = cur
            cur += strides[st] * vcount
        if cur == raw_len or (align == 16 and abs(cur - raw_len) <= 16):
            return bases, strides
    # Fallback: 16-byte aligned if fits
    bases = {}
    cur = 0
    for st in sorted_streams:
        if cur % 16 != 0:
            cur += 16 - (cur % 16)
        bases[st] = cur
        cur += strides[st] * vcount
    return bases, strides


def _has_compressed_data(cm: dict | None) -> bool:
    if not isinstance(cm, dict):
        return False
    for k, v in cm.items():
        if isinstance(v, dict):
            if int(v.get("m_NumItems", 0)) > 0:
                return True
    return False


def decode_mesh_doc(doc: unity_yaml.UnityDoc, out_bin_path: str, out_json_path: str, guid: str, rel_path: str, raw_section: str = "") -> dict | None:
    d = doc.data
    name = str(d.get("m_Name", ""))
    cm = d.get("m_CompressedMesh")
    if _has_compressed_data(cm):
        raise ValueError(f"Mesh {rel_path} ({name}) has non-empty m_CompressedMesh!")

    vd = d.get("m_VertexData", {}) or {}
    vcount = int(vd.get("m_VertexCount", 0))
    channels = vd.get("m_Channels", []) or []
    m_td = _HEX_FIELD_RE["_typelessdata"].search(raw_section) if raw_section else None
    raw_v = _hex_to_bytes(m_td.group(1) if m_td else vd.get("_typelessdata", ""))
    if vcount == 0 or not raw_v:
        return None

    bases, strides = _compute_stream_layout(channels, vcount, len(raw_v))
    attrs: dict[str, np.ndarray] = {}
    for ch_idx, ch in enumerate(channels):
        dim = int(ch.get("dimension", 0))
        if dim == 0:
            continue
        cname = CHANNEL_NAMES.get(ch_idx)
        if not cname:
            continue
        st = int(ch.get("stream", 0))
        off = int(ch.get("offset", 0))
        fmt = int(ch.get("format", 0))
        # In Unity, dimension for attribute can have high bits? Usually low 4 bits = count
        dim = dim & 0x0F
        if dim == 0:
            continue
        if bases[st] + strides[st] * vcount > len(raw_v):
            raise ValueError(f"Mesh {rel_path} ({name}) channel {cname} exceeds buffer len {len(raw_v)}")
        attrs[cname] = _decode_channel(raw_v, bases[st], strides[st], vcount, off, fmt, dim)

    # Coordinate conversion (LHS -> RHS Z-mirror)
    if "pos" in attrs:
        p = attrs["pos"].astype(np.float32)
        if p.shape[1] > 3:
            p = p[:, :3]
        attrs["pos"] = coords.flip_normals_and_positions(p)
    if "normal" in attrs:
        n = attrs["normal"].astype(np.float32)
        if n.shape[1] > 3:
            n = n[:, :3]
        attrs["normal"] = coords.flip_normals_and_positions(n)
    if "tangent" in attrs:
        t = attrs["tangent"].astype(np.float32)
        if t.shape[1] == 4:
            attrs["tangent"] = coords.flip_tangents_nx4(t)
    if "uv0" in attrs:
        uv = attrs["uv0"].astype(np.float32)[:, :2].copy()
        uv[:, 1] = 1.0 - uv[:, 1]  # Unity UV origin bottom-left -> Godot top-left
        attrs["uv0"] = uv
    if "uv1" in attrs:
        uv = attrs["uv1"].astype(np.float32)[:, :2].copy()
        uv[:, 1] = 1.0 - uv[:, 1]  # Flip V for lightmap UV; lightmap_st will also be adapted in Godot shader
        attrs["uv1"] = uv
    # Keep uv1_unity_raw as well? Wait: if we flip V on uv1, lightmap sampling needs matching flip OR keep uv1 unflipped!
    # Wait: let's store uv1 flipped and flip texture sampling in shader OR keep exact Unity UV convention for textures!
    # Actually, Godot loads PNG/EXR textures with V=0 at top. Unity's Texture2D has V=0 at bottom!
    # So flipping V -> 1 - V on uv0 AND uv1 makes standard Godot texture sampling match Unity!
    # And for lightmap_st (scale_x, scale_y, off_x, off_y): unity_uv = uv * scale + offset
    # => godot_uv = 1 - ((1 - g_uv) * sy + oy) -> easier to compute in shader on unflipped or handle in import!
    # Let's check: flipping V on uv0/uv1 is standard in glTF/Godot; we will apply the exact ST transform in shader.
    if "color" in attrs:
        c = attrs["color"].astype(np.float32)
        if c.shape[1] == 3:
            c = np.concatenate([c, np.ones((vcount, 1), dtype=np.float32)], axis=1)
        attrs["color"] = c[:, :4]
    if "weights" in attrs:
        w = attrs["weights"].astype(np.float32)
        if w.shape[1] < 4:
            pad = np.zeros((vcount, 4 - w.shape[1]), dtype=np.float32)
            w = np.concatenate([w, pad], axis=1)
        attrs["weights"] = w[:, :4]
    if "joints" in attrs:
        j = attrs["joints"].astype(np.int32)
        if j.shape[1] < 4:
            pad = np.zeros((vcount, 4 - j.shape[1]), dtype=np.int32)
            j = np.concatenate([j, pad], axis=1)
        attrs["joints"] = j[:, :4]

    # Index buffer
    m_ib = _HEX_FIELD_RE["m_IndexBuffer"].search(raw_section) if raw_section else None
    raw_i = _hex_to_bytes(m_ib.group(1) if m_ib else d.get("m_IndexBuffer", ""))
    idx_fmt = int(d.get("m_IndexFormat", 0))
    if idx_fmt == 0:
        indices = np.frombuffer(raw_i, dtype=np.uint16).astype(np.uint32)
    else:
        indices = np.frombuffer(raw_i, dtype=np.uint32).copy()

    submeshes_raw = d.get("m_SubMeshes", []) or []
    submeshes = []
    ib_stride = 2 if idx_fmt == 0 else 4
    for sm in submeshes_raw:
        first_byte = int(sm.get("firstByte", 0))
        icount = int(sm.get("indexCount", 0))
        topo = int(sm.get("topology", 0))
        base_v = int(sm.get("baseVertex", 0))
        start_idx = first_byte // ib_stride
        sm_idx = indices[start_idx:start_idx + icount].copy()
        if base_v != 0:
            sm_idx = sm_idx + base_v
        if topo == 0 and len(sm_idx) % 3 == 0:
            sm_idx = coords.flip_triangles_u32(sm_idx)
        submeshes.append({
            "firstIndex": int(start_idx),
            "indexCount": int(icount),
            "topology": topo,
            "baseVertex": base_v,
        })
        indices[start_idx:start_idx + icount] = sm_idx

    # Write binary blob (4-byte aligned segments)
    os.makedirs(os.path.dirname(out_bin_path), exist_ok=True)
    os.makedirs(os.path.dirname(out_json_path), exist_ok=True)
    segments: dict[str, dict] = {}
    chunks: list[bytes] = []
    cursor = 0

    def push(key: str, arr: np.ndarray, fmt_name: str):
        nonlocal cursor
        b = np.ascontiguousarray(arr).tobytes()
        segments[key] = {
            "offset": cursor,
            "bytes": len(b),
            "count": int(arr.shape[0]),
            "dim": int(arr.shape[1]) if arr.ndim > 1 else 1,
            "dtype": fmt_name,
        }
        chunks.append(b)
        cursor += len(b)
        pad = (4 - (cursor % 4)) % 4
        if pad:
            chunks.append(b"\x00" * pad)
            cursor += pad

    for k in ("pos", "normal", "tangent", "color", "uv0", "uv1", "uv2", "weights", "joints"):
        if k in attrs:
            dtype_str = "i32" if k == "joints" else "f32"
            push(k, attrs[k], dtype_str)
    push("indices", indices.astype(np.uint32), "u32")

    with open(out_bin_path, "wb") as f:
        for ch in chunks:
            f.write(ch)

    # Bindposes
    bind_poses = []
    for bp in (d.get("m_BindPose", []) or []):
        m = coords.mat4_mirror(coords.mat4_from_unity_dict(bp))
        bind_poses.append([float(x) for x in m.reshape(-1)])

    m_bh = _HEX_FIELD_RE["m_BoneNameHashes"].search(raw_section) if raw_section else None
    raw_bh = m_bh.group(1) if m_bh else d.get("m_BoneNameHashes", [])
    if isinstance(raw_bh, str):
        bh_bytes = _hex_to_bytes(raw_bh)
        bone_hashes = [int(x) for x in np.frombuffer(bh_bytes, dtype=np.uint32)] if len(bh_bytes) % 4 == 0 else []
    elif isinstance(raw_bh, list):
        bone_hashes = [int(h) for h in raw_bh]
    else:
        bone_hashes = []

    # Skin from m_Skin if older format (usually absent in Unity 6, present in channels)
    skin_raw = d.get("m_Skin", []) or []
    if skin_raw and "weights" not in attrs:
        w = np.zeros((vcount, 4), dtype=np.float32)
        j = np.zeros((vcount, 4), dtype=np.int32)
        for vi, bw in enumerate(skin_raw[:vcount]):
            w[vi] = [bw.get("weight[0]", 0), bw.get("weight[1]", 0), bw.get("weight[2]", 0), bw.get("weight[3]", 0)]
            j[vi] = [bw.get("boneIndex[0]", 0), bw.get("boneIndex[1]", 0), bw.get("boneIndex[2]", 0), bw.get("boneIndex[3]", 0)]
        push("weights", w, "f32")
        push("joints", j, "i32")
        with open(out_bin_path, "wb") as f:
            for ch in chunks:
                f.write(ch)

    aabb = d.get("m_LocalAABB", {}) or {}
    meta = {
        "name": name,
        "guid": guid,
        "fileID": doc.file_id,
        "source": rel_path,
        "vertexCount": vcount,
        "indexCount": int(len(indices)),
        "subMeshes": submeshes,
        "segments": segments,
        "bin": os.path.basename(out_bin_path),
        "bindPoses": bind_poses,
        "boneNameHashes": bone_hashes,
        "aabbCenter": coords.pos(aabb.get("m_Center", {})),
        "aabbExtent": coords.scale(aabb.get("m_Extent", {})),
    }
    with open(out_json_path, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False)
    return meta


def export_all_meshes(unity_root: str, guid_index: dict[str, str], out_dir: str) -> dict:
    path_to_guid = {v: k for k, v in guid_index.items()}
    mesh_out = os.path.join(out_dir, "meshes")
    os.makedirs(mesh_out, exist_ok=True)
    exported = 0
    skipped = 0
    errors: list[str] = []
    index: dict[str, str] = {}

    assets_dir = os.path.join(unity_root, "Assets")
    for dp, _dn, fns in os.walk(assets_dir):
        for fn in fns:
            if not fn.endswith(".asset"):
                continue
            full = os.path.join(dp, fn)
            rel = os.path.relpath(full, unity_root).replace("\\", "/")
            # Quick peek: only parse files containing !u!43 (Mesh)
            try:
                with open(full, "r", encoding="utf-8", errors="ignore") as f:
                    head = f.read(256)
            except OSError:
                continue
            if "!u!43" not in head:
                continue
            guid = path_to_guid.get(rel, "noguid_" + str(abs(hash(rel))))
            docs = unity_yaml.parse_unity_yaml(full)
            raw_secs = {fid: body for _cid, fid, _st, body in unity_yaml.parse_unity_yaml_raw_sections(full)}
            for doc in docs:
                if doc.class_id != 43:
                    continue
                key = f"{guid}_{doc.file_id}"
                try:
                    meta = decode_mesh_doc(
                        doc,
                        os.path.join(mesh_out, f"{key}.bin"),
                        os.path.join(mesh_out, f"{key}.json"),
                        guid,
                        rel,
                        raw_section=raw_secs.get(doc.file_id, ""),
                    )
                    if meta:
                        index[key] = meta["name"]
                        exported += 1
                    else:
                        skipped += 1
                except Exception as ex:
                    errors.append(f"{rel}#{doc.file_id}: {ex}")

    with open(os.path.join(mesh_out, "_index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2, sort_keys=True)
    return {"exported": exported, "skipped": skipped, "errors": errors}

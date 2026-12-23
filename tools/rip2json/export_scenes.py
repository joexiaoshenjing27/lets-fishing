"""Export Unity .unity scenes and .prefab prefabs into structured JSON
with coordinates converted via coords.py, MonoBehaviour script names resolved,
lightmap indices/scaleOffsets preserved, and uGUI fields captured.
"""

from __future__ import annotations
import os
import json
from typing import Any
import coords
import unity_yaml


def _color(c) -> list[float]:
    if isinstance(c, dict):
        return [float(c.get("r", 0)), float(c.get("g", 0)), float(c.get("b", 0)), float(c.get("a", 1))]
    return [1.0, 1.0, 1.0, 1.0]


def _vec4(v) -> list[float]:
    if isinstance(v, dict):
        return [float(v.get("x", 0)), float(v.get("y", 0)), float(v.get("z", 0)), float(v.get("w", 0))]
    return [0.0, 0.0, 0.0, 0.0]


def _vec2(v) -> list[float]:
    if isinstance(v, dict):
        return [float(v.get("x", 0)), float(v.get("y", 0))]
    return [0.0, 0.0]


def _build_script_name_map(guid_index: dict[str, str]) -> dict[str, str]:
    out = {}
    for g, rel in guid_index.items():
        if rel.endswith(".cs"):
            out[g] = os.path.splitext(os.path.basename(rel))[0]
    return out


def _sanitize_value(v: Any, guid_index: dict[str, str], depth: int = 0) -> Any:
    if depth > 8:
        return None
    if isinstance(v, (int, float, bool, str)) or v is None:
        return v
    if isinstance(v, list):
        if len(v) > 256:
            return [_sanitize_value(x, guid_index, depth + 1) for x in v[:256]]
        return [_sanitize_value(x, guid_index, depth + 1) for x in v]
    if isinstance(v, dict):
        if "fileID" in v and set(v.keys()).issubset({"fileID", "guid", "type"}):
            return unity_yaml.ref_to_dict(v, guid_index)
        return {str(k): _sanitize_value(val, guid_index, depth + 1) for k, val in v.items()}
    return str(v)


def _convert_component(doc: unity_yaml.UnityDoc, guid_index: dict[str, str], script_names: dict[str, str], go_by_id: dict[int, int]) -> dict[str, Any] | None:
    cid = doc.class_id
    d = doc.data
    base = {"classID": cid, "type": unity_yaml.CLASS_NAMES.get(cid, doc.root_type or str(cid)), "fileID": doc.file_id}

    if cid == 33:  # MeshFilter
        base["mesh"] = unity_yaml.ref_to_dict(d.get("m_Mesh"), guid_index)
        return base
    if cid == 23:  # MeshRenderer
        lm_so = d.get("m_LightmapScaleOffset", {}) or {}
        sbi = d.get("m_StaticBatchInfo", {}) or {}
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "castShadows": int(d.get("m_CastShadows", 1)),
            "receiveShadows": bool(d.get("m_ReceiveShadows", 1)),
            "materials": [unity_yaml.ref_to_dict(m, guid_index) for m in (d.get("m_Materials") or [])],
            "lightmapIndex": int(d.get("m_LightmapIndex", -1)),
            "lightmapIndexDynamic": int(d.get("m_LightmapIndexDynamic", -1)),
            "lightmapST": [float(lm_so.get("x", 1)), float(lm_so.get("y", 1)), float(lm_so.get("z", 0)), float(lm_so.get("w", 0))],
            "scaleInLightmap": float(d.get("m_ScaleInLightmap", 1.0)),
            "lightProbeUsage": int(d.get("m_LightProbeUsage", 1)),
            "reflectionProbeUsage": int(d.get("m_ReflectionProbeUsage", 1)),
            "staticBatchInfo": {
                "firstSubMesh": int(sbi.get("firstSubMesh", 0)),
                "subMeshCount": int(sbi.get("subMeshCount", 0)),
            },
        })
        return base
    if cid == 137:  # SkinnedMeshRenderer
        lm_so = d.get("m_LightmapScaleOffset", {}) or {}
        aabb = d.get("m_AABB", {}) or {}
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "castShadows": int(d.get("m_CastShadows", 1)),
            "receiveShadows": bool(d.get("m_ReceiveShadows", 1)),
            "mesh": unity_yaml.ref_to_dict(d.get("m_Mesh"), guid_index),
            "materials": [unity_yaml.ref_to_dict(m, guid_index) for m in (d.get("m_Materials") or [])],
            "bones": [unity_yaml.ref_to_dict(b, guid_index) for b in (d.get("m_Bones") or [])],
            "rootBone": unity_yaml.ref_to_dict(d.get("m_RootBone"), guid_index),
            "lightmapIndex": int(d.get("m_LightmapIndex", -1)),
            "lightmapST": [float(lm_so.get("x", 1)), float(lm_so.get("y", 1)), float(lm_so.get("z", 0)), float(lm_so.get("w", 0))],
            "aabbCenter": coords.pos(aabb.get("m_Center", {})),
            "aabbExtent": coords.scale(aabb.get("m_Extent", {})),
        })
        return base
    if cid == 65:  # BoxCollider
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "isTrigger": bool(d.get("m_IsTrigger", 0)),
            "center": coords.pos(d.get("m_Center", {})),
            "size": coords.scale(d.get("m_Size", {"x": 1, "y": 1, "z": 1})),
        })
        return base
    if cid == 135:  # SphereCollider
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "isTrigger": bool(d.get("m_IsTrigger", 0)),
            "center": coords.pos(d.get("m_Center", {})),
            "radius": float(d.get("m_Radius", 0.5)),
        })
        return base
    if cid == 136:  # CapsuleCollider
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "isTrigger": bool(d.get("m_IsTrigger", 0)),
            "center": coords.pos(d.get("m_Center", {})),
            "radius": float(d.get("m_Radius", 0.5)),
            "height": float(d.get("m_Height", 2.0)),
            "direction": int(d.get("m_Direction", 1)),
        })
        return base
    if cid == 64:  # MeshCollider
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "isTrigger": bool(d.get("m_IsTrigger", 0)),
            "convex": bool(d.get("m_Convex", 0)),
            "mesh": unity_yaml.ref_to_dict(d.get("m_Mesh"), guid_index),
        })
        return base
    if cid == 54:  # Rigidbody
        base.update({
            "mass": float(d.get("m_Mass", 1.0)),
            "drag": float(d.get("m_Drag", d.get("m_LinearDamping", 0.0))),
            "angularDrag": float(d.get("m_AngularDrag", d.get("m_AngularDamping", 0.05))),
            "useGravity": bool(d.get("m_UseGravity", 1)),
            "isKinematic": bool(d.get("m_IsKinematic", 0)),
            "constraints": int(d.get("m_Constraints", 0)),
            "collisionDetection": int(d.get("m_CollisionDetection", 0)),
        })
        return base
    if cid in (59, 144):  # HingeJoint / CharacterJoint
        base.update({
            "connectedBody": unity_yaml.ref_to_dict(d.get("m_ConnectedBody"), guid_index),
            "anchor": coords.pos(d.get("m_Anchor", {})),
            "connectedAnchor": coords.pos(d.get("m_ConnectedAnchor", {})),
            "axis": coords.vec3_dir(d.get("m_Axis", {"x": 1, "y": 0, "z": 0})),
            "useLimits": bool(d.get("m_UseLimits", 0)),
            "limits": _sanitize_value(d.get("m_Limits"), guid_index),
            "autoConfigureConnectedAnchor": bool(d.get("m_AutoConfigureConnectedAnchor", 1)),
        })
        return base
    if cid == 108:  # Light
        shadows = d.get("m_Shadows", {}) or {}
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "lightType": int(d.get("m_Type", 2)),
            "color": _color(d.get("m_Color")),
            "intensity": float(d.get("m_Intensity", 1.0)),
            "range": float(d.get("m_Range", 10.0)),
            "spotAngle": float(d.get("m_SpotAngle", 30.0)),
            "innerSpotAngle": float(d.get("m_InnerSpotAngle", 21.8)),
            "lightmapping": int(d.get("m_Lightmapping", 4)),
            "shadowType": int(shadows.get("m_Type", 0)),
            "shadowStrength": float(shadows.get("m_Strength", 1.0)),
            "shadowBias": float(shadows.get("m_Bias", 0.05)),
            "shadowNormalBias": float(shadows.get("m_NormalBias", 0.4)),
        })
        return base
    if cid == 20:  # Camera
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "fov": float(d.get("field of view", 60.0)),
            "near": float(d.get("near clip plane", 0.3)),
            "far": float(d.get("far clip plane", 1000.0)),
            "orthographic": bool(d.get("orthographic", 0)),
            "orthographicSize": float(d.get("orthographic size", 5.0)),
            "clearFlags": int(d.get("m_ClearFlags", 1)),
            "backgroundColor": _color(d.get("m_BackGroundColor")),
            "depth": float(d.get("m_Depth", 0.0)),
            "cullingMask": int((d.get("m_CullingMask") or {}).get("m_Bits", 0xFFFFFFFF)),
        })
        return base
    if cid == 82:  # AudioSource
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "clip": unity_yaml.ref_to_dict(d.get("m_audioClip"), guid_index),
            "playOnAwake": bool(d.get("m_PlayOnAwake", 1)),
            "loop": bool(d.get("Loop", 0)),
            "volume": float(d.get("m_Volume", 1.0)),
            "pitch": float(d.get("m_Pitch", 1.0)),
            "spatialBlend": float(d.get("spatialBlend", 0.0)),
            "minDistance": float(d.get("MinDistance", 1.0)),
            "maxDistance": float(d.get("MaxDistance", 500.0)),
        })
        return base
    if cid == 95:  # Animator
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "controller": unity_yaml.ref_to_dict(d.get("m_Controller"), guid_index),
            "avatar": unity_yaml.ref_to_dict(d.get("m_Avatar"), guid_index),
            "applyRootMotion": bool(d.get("m_ApplyRootMotion", 0)),
        })
        return base
    if cid == 111:  # Animation
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "defaultClip": unity_yaml.ref_to_dict(d.get("m_Animation"), guid_index),
            "clips": [unity_yaml.ref_to_dict(c, guid_index) for c in (d.get("m_Animations") or [])],
            "playAutomatically": bool(d.get("m_PlayAutomatically", 1)),
        })
        return base
    if cid == 120:  # LineRenderer
        params = d.get("m_Parameters", {}) or {}
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "materials": [unity_yaml.ref_to_dict(m, guid_index) for m in (d.get("m_Materials") or [])],
            "positions": [coords.pos(p) for p in (d.get("m_Positions") or [])],
            "useWorldSpace": bool(d.get("m_UseWorldSpace", 1)),
            "widthMultiplier": float(params.get("widthMultiplier", 1.0)),
            "loop": bool(d.get("m_Loop", 0)),
        })
        return base
    if cid == 198:  # ParticleSystem (store compact raw summary)
        init = d.get("InitialModule", {}) or {}
        em = d.get("EmissionModule", {}) or {}
        base.update({
            "looping": bool(d.get("looping", 1)),
            "playOnAwake": bool(d.get("playOnAwake", 1)),
            "lengthInSec": float(d.get("lengthInSec", 5.0)),
            "startLifetime": _sanitize_value(init.get("startLifetime"), guid_index),
            "startSpeed": _sanitize_value(init.get("startSpeed"), guid_index),
            "startSize": _sanitize_value(init.get("startSize"), guid_index),
            "startColor": _sanitize_value(init.get("startColor"), guid_index),
            "gravityModifier": _sanitize_value(init.get("gravityModifier"), guid_index),
            "maxNumParticles": int(init.get("maxNumParticles", 1000)),
            "emission": _sanitize_value(em, guid_index),
        })
        return base
    if cid == 223:  # Canvas
        base.update({
            "enabled": bool(d.get("m_Enabled", 1)),
            "renderMode": int(d.get("m_RenderMode", 0)),
            "sortingOrder": int(d.get("m_SortingOrder", 0)),
            "pixelPerfect": bool(d.get("m_PixelPerfect", 0)),
        })
        return base
    if cid == 225:  # CanvasGroup
        base.update({
            "alpha": float(d.get("m_Alpha", 1.0)),
            "interactable": bool(d.get("m_Interactable", 1)),
            "blocksRaycasts": bool(d.get("m_BlocksRaycasts", 1)),
        })
        return base
    if cid == 114:  # MonoBehaviour
        sc_ref = unity_yaml.ref_to_dict(d.get("m_Script"), guid_index)
        sc_name = ""
        if sc_ref and sc_ref.get("guid"):
            sc_name = script_names.get(sc_ref["guid"], "")
            if not sc_name and sc_ref.get("path"):
                sc_name = os.path.splitext(os.path.basename(sc_ref["path"]))[0]
        fields = {}
        for k, v in d.items():
            if k in ("m_ObjectHideFlags", "m_CorrespondingSourceObject", "m_PrefabInstance", "m_PrefabAsset", "m_GameObject", "m_Script"):
                continue
            fields[k] = _sanitize_value(v, guid_index)
        base["scriptName"] = sc_name
        base["script"] = sc_ref
        base["fields"] = fields
        return base
    return None


def _convert_render_settings(doc: unity_yaml.UnityDoc, guid_index: dict[str, str]) -> dict:
    d = doc.data
    return {
        "fog": bool(d.get("m_Fog", 0)),
        "fogColor": _color(d.get("m_FogColor")),
        "fogMode": int(d.get("m_FogMode", 3)),
        "fogDensity": float(d.get("m_FogDensity", 0.01)),
        "linearFogStart": float(d.get("m_LinearFogStart", 0.0)),
        "linearFogEnd": float(d.get("m_LinearFogEnd", 300.0)),
        "ambientMode": int(d.get("m_AmbientMode", 0)),
        "ambientSkyColor": _color(d.get("m_AmbientSkyColor")),
        "ambientEquatorColor": _color(d.get("m_AmbientEquatorColor")),
        "ambientGroundColor": _color(d.get("m_AmbientGroundColor")),
        "ambientIntensity": float(d.get("m_AmbientIntensity", 1.0)),
        "subtractiveShadowColor": _color(d.get("m_SubtractiveShadowColor")),
        "skyboxMaterial": unity_yaml.ref_to_dict(d.get("m_SkyboxMaterial"), guid_index),
        "sun": unity_yaml.ref_to_dict(d.get("m_Sun"), guid_index),
        "reflectionIntensity": float(d.get("m_ReflectionIntensity", 1.0)),
    }


def _convert_lightmap_settings(doc: unity_yaml.UnityDoc) -> dict:
    d = doc.data
    gi = d.get("m_GISettings", {}) or {}
    ed = d.get("m_LightmapEditorSettings", {}) or {}
    return {
        "enableBakedLightmaps": bool(gi.get("m_EnableBakedLightmaps", 0)),
        "enableRealtimeLightmaps": bool(gi.get("m_EnableRealtimeLightmaps", 0)),
        "bounceScale": float(gi.get("m_BounceScale", 1.0)),
        "indirectOutputScale": float(gi.get("m_IndirectOutputScale", 1.0)),
        "albedoBoost": float(gi.get("m_AlbedoBoost", 1.0)),
        "lightmapsBakeMode": int(ed.get("m_LightmapsBakeMode", 1)),
        "mixedBakeMode": int(ed.get("m_MixedBakeMode", 2)),
    }


def _parse_file(full_path: str, rel_path: str, guid: str, guid_index: dict[str, str], script_names: dict[str, str], is_scene: bool, unity_root: str) -> dict:
    docs = unity_yaml.parse_unity_yaml(full_path)
    by_id: dict[int, unity_yaml.UnityDoc] = {d.file_id: d for d in docs}
    gos: dict[int, dict] = {}
    transforms: dict[int, dict] = {}
    go_to_tf: dict[int, int] = {}
    render_settings = {}
    lightmap_settings = {}
    prefab_instances = []

    for doc in docs:
        if doc.class_id == 104:
            render_settings = _convert_render_settings(doc, guid_index)
        elif doc.class_id == 157:
            lightmap_settings = _convert_lightmap_settings(doc)
        elif doc.class_id == 1001:
            prefab_instances.append(_sanitize_value(doc.data, guid_index))
        elif doc.class_id == 1:
            d = doc.data
            comp_ids = [int((c.get("component") or {}).get("fileID", 0)) for c in (d.get("m_Component") or [])]
            gos[doc.file_id] = {
                "fileID": doc.file_id,
                "name": str(d.get("m_Name", "")),
                "active": bool(d.get("m_IsActive", 1)),
                "layer": int(d.get("m_Layer", 0)),
                "tag": str(d.get("m_TagString", "Untagged")),
                "staticEditorFlags": int(d.get("m_StaticEditorFlags", 0)),
                "compIDs": comp_ids,
            }
        elif doc.class_id in (4, 224):
            d = doc.data
            go_id = int((d.get("m_GameObject") or {}).get("fileID", 0))
            go_to_tf[go_id] = doc.file_id
            tf_data = {
                "fileID": doc.file_id,
                "gameObjectID": go_id,
                "isRect": doc.class_id == 224,
                "localPosition": coords.pos(d.get("m_LocalPosition", {})),
                "localRotation": coords.quat(d.get("m_LocalRotation", {})),
                "localScale": coords.scale(d.get("m_LocalScale", {"x": 1, "y": 1, "z": 1})),
                "fatherID": int((d.get("m_Father") or {}).get("fileID", 0)),
                "childrenIDs": [int((c or {}).get("fileID", 0)) for c in (d.get("m_Children") or [])],
            }
            if doc.class_id == 224:
                tf_data["rect"] = {
                    "anchorMin": _vec2(d.get("m_AnchorMin")),
                    "anchorMax": _vec2(d.get("m_AnchorMax")),
                    "anchoredPosition": _vec2(d.get("m_AnchoredPosition")),
                    "sizeDelta": _vec2(d.get("m_SizeDelta")),
                    "pivot": _vec2(d.get("m_Pivot")),
                }
            transforms[doc.file_id] = tf_data

    # Assemble nodes flat by transform fileID + parent link
    go_by_id = {gid: gid for gid in gos}
    nodes: dict[str, dict] = {}
    roots: list[int] = []
    for tf_id, tf in transforms.items():
        go = gos.get(tf["gameObjectID"])
        if not go:
            continue
        comps = []
        for cid in go["compIDs"]:
            cdoc = by_id.get(cid)
            if not cdoc or cdoc.class_id in (4, 224):
                continue
            conv = _convert_component(cdoc, guid_index, script_names, go_by_id)
            if conv is not None:
                comps.append(conv)
        nodes[str(tf_id)] = {
            "tfID": tf_id,
            "goID": go["fileID"],
            "name": go["name"],
            "active": go["active"],
            "layer": go["layer"],
            "tag": go["tag"],
            "staticFlags": go["staticEditorFlags"],
            "isRect": tf["isRect"],
            "localPosition": tf["localPosition"],
            "localRotation": tf["localRotation"],
            "localScale": tf["localScale"],
            "rect": tf.get("rect"),
            "fatherID": tf["fatherID"],
            "childrenIDs": tf["childrenIDs"],
            "components": comps,
        }
        if tf["fatherID"] == 0 or tf["fatherID"] not in transforms:
            roots.append(tf_id)

    # Also detect lightmap textures residing in scene subfolder (AssetRipper puts them in Assets/Scenes/Islands/<Name>/Lightmap-*)
    lightmaps = []
    if is_scene:
        scene_folder = os.path.splitext(full_path)[0]
        if os.path.isdir(scene_folder):
            pairs: dict[int, dict] = {}
            for fn in sorted(os.listdir(scene_folder)):
                if fn.startswith("Lightmap-") and (fn.endswith(".exr") or fn.endswith(".png")):
                    try:
                        idx_str = fn.split("-")[1].split("_")[0]
                        idx = int(idx_str)
                    except (IndexError, ValueError):
                        continue
                    slot = pairs.setdefault(idx, {"index": idx})
                    rel_lm = os.path.relpath(os.path.join(scene_folder, fn), unity_root).replace("\\", "/")
                    if "_comp_light" in fn:
                        slot["light"] = rel_lm
                    elif "_comp_dir" in fn:
                        slot["dir"] = rel_lm
            lightmaps = [pairs[k] for k in sorted(pairs.keys())]

    return {
        "name": os.path.splitext(os.path.basename(rel_path))[0],
        "guid": guid,
        "source": rel_path,
        "isScene": is_scene,
        "nodeCount": len(nodes),
        "roots": roots,
        "nodes": nodes,
        "renderSettings": render_settings,
        "lightmapSettings": lightmap_settings,
        "lightmaps": lightmaps,
        "prefabInstances": prefab_instances,
    }


def export_all_scenes_and_prefabs(unity_root: str, guid_index: dict[str, str], out_dir: str) -> dict:
    path_to_guid = {v: k for k, v in guid_index.items()}
    script_names = _build_script_name_map(guid_index)
    sc_out = os.path.join(out_dir, "scenes")
    pf_out = os.path.join(out_dir, "prefabs")
    os.makedirs(sc_out, exist_ok=True)
    os.makedirs(pf_out, exist_ok=True)

    stats = {"scenes": 0, "prefabs": 0, "errors": []}
    sc_index = {}
    pf_index = {}
    assets_dir = os.path.join(unity_root, "Assets")

    for dp, _dn, fns in os.walk(assets_dir):
        for fn in fns:
            full = os.path.join(dp, fn)
            rel = os.path.relpath(full, unity_root).replace("\\", "/")
            guid = path_to_guid.get(rel, "noguid_" + str(abs(hash(rel))))
            try:
                if fn.endswith(".unity"):
                    data = _parse_file(full, rel, guid, guid_index, script_names, is_scene=True, unity_root=unity_root)
                    out_p = os.path.join(sc_out, f"{data['name']}.json")
                    with open(out_p, "w", encoding="utf-8") as f:
                        json.dump(data, f, ensure_ascii=False)
                    sc_index[data["name"]] = {"source": rel, "nodes": data["nodeCount"], "lightmaps": len(data["lightmaps"])}
                    stats["scenes"] += 1
                elif fn.endswith(".prefab"):
                    data = _parse_file(full, rel, guid, guid_index, script_names, is_scene=False, unity_root=unity_root)
                    safe_rel = os.path.splitext(rel.replace("Assets/", "", 1))[0].replace("/", "__")
                    out_p = os.path.join(pf_out, f"{safe_rel}.json")
                    with open(out_p, "w", encoding="utf-8") as f:
                        json.dump(data, f, ensure_ascii=False)
                    pf_index[guid] = {"name": data["name"], "file": f"{safe_rel}.json", "source": rel, "nodes": data["nodeCount"]}
                    stats["prefabs"] += 1
            except Exception as ex:
                stats["errors"].append(f"{rel}: {ex}")

    with open(os.path.join(sc_out, "_index.json"), "w", encoding="utf-8") as f:
        json.dump(sc_index, f, ensure_ascii=False, indent=2, sort_keys=True)
    with open(os.path.join(pf_out, "_index.json"), "w", encoding="utf-8") as f:
        json.dump(pf_index, f, ensure_ascii=False, indent=2, sort_keys=True)
    return stats

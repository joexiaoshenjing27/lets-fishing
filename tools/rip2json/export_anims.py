"""Export Unity .anim (AnimationClip) and .controller (AnimatorController) files to JSON
with coordinates converted via coords.py.
"""

from __future__ import annotations
import os
import math
import json
import coords
import unity_yaml


def _finite(x):
    if isinstance(x, list):
        return [_finite(v) for v in x]
    if isinstance(x, (int, float)):
        return 0.0 if (math.isnan(x) or math.isinf(x)) else float(x)
    return x


def _curve_keys(keys_raw: list[dict] | None, scalar_fn=None) -> list[dict]:
    out = []
    for k in (keys_raw or []):
        if not isinstance(k, dict):
            continue
        t = _finite(float(k.get("time", 0.0)))
        v = k.get("value", 0.0)
        ins = k.get("inSlope", 0.0)
        outs = k.get("outSlope", 0.0)
        if scalar_fn:
            v = scalar_fn(v)
            ins = scalar_fn(ins)
            outs = scalar_fn(outs)
        out.append({
            "time": t,
            "value": _finite(v),
            "inSlope": _finite(ins),
            "outSlope": _finite(outs),
            "weightedMode": int(k.get("weightedMode", 0)),
        })
    return out


def _convert_anim_clip(doc: unity_yaml.UnityDoc, guid: str, rel: str) -> dict:
    d = doc.data
    name = str(d.get("m_Name", os.path.splitext(os.path.basename(rel))[0]))
    sample_rate = float(d.get("m_SampleRate", 60.0))
    legacy = bool(d.get("m_Legacy", False))
    settings = d.get("m_AnimationClipSettings", {}) or {}
    loop_time = bool(settings.get("m_LoopTime", False))

    rot_curves = []
    for c in (d.get("m_RotationCurves", []) or []):
        path = str(c.get("path", ""))
        keys = _curve_keys((c.get("curve") or {}).get("m_Curve"), coords.quat)
        rot_curves.append({"path": path, "keys": keys})

    # Convert euler curves -> quaternion curves via coords.euler_to_godot_quat
    for c in (d.get("m_EulerCurves", []) or []):
        path = str(c.get("path", ""))
        raw_keys = (c.get("curve") or {}).get("m_Curve") or []
        keys = []
        for k in raw_keys:
            v = k.get("value", {})
            gq = coords.euler_to_godot_quat(float(v.get("x", 0)), float(v.get("y", 0)), float(v.get("z", 0)))
            keys.append({"time": float(k.get("time", 0.0)), "value": gq, "inSlope": [0, 0, 0, 0], "outSlope": [0, 0, 0, 0], "fromEuler": True})
        rot_curves.append({"path": path, "keys": keys})

    pos_curves = []
    for c in (d.get("m_PositionCurves", []) or []):
        path = str(c.get("path", ""))
        keys = _curve_keys((c.get("curve") or {}).get("m_Curve"), coords.pos)
        pos_curves.append({"path": path, "keys": keys})

    scale_curves = []
    for c in (d.get("m_ScaleCurves", []) or []):
        path = str(c.get("path", ""))
        keys = _curve_keys((c.get("curve") or {}).get("m_Curve"), coords.scale)
        scale_curves.append({"path": path, "keys": keys})

    float_curves = []
    for c in (d.get("m_FloatCurves", []) or []):
        float_curves.append({
            "path": str(c.get("path", "")),
            "attribute": str(c.get("attribute", "")),
            "classID": int(c.get("classID", 0)),
            "keys": _curve_keys((c.get("curve") or {}).get("m_Curve"), float),
        })

    events = []
    for ev in (d.get("m_Events", []) or []):
        if isinstance(ev, dict):
            events.append({
                "time": float(ev.get("time", 0.0)),
                "functionName": str(ev.get("functionName", "")),
                "intParameter": int(ev.get("intParameter", 0)),
                "floatParameter": float(ev.get("floatParameter", 0.0)),
                "data": str(ev.get("data", "")),
            })

    stop_time = float(settings.get("m_StopTime", 0.0))
    if stop_time <= 0.0:
        for lst in (rot_curves, pos_curves, scale_curves, float_curves):
            for c in lst:
                if c["keys"]:
                    stop_time = max(stop_time, c["keys"][-1]["time"])

    return {
        "name": name,
        "guid": guid,
        "source": rel,
        "sampleRate": sample_rate,
        "legacy": legacy,
        "loop": loop_time,
        "length": stop_time,
        "positions": pos_curves,
        "rotations": rot_curves,
        "scales": scale_curves,
        "floats": float_curves,
        "events": events,
    }


def _convert_controller(docs: list[unity_yaml.UnityDoc], guid: str, rel: str, guid_index: dict[str, str]) -> dict:
    by_id = {d.file_id: d for d in docs}
    ctrl = next((d for d in docs if d.class_id == 91), None)
    if not ctrl:
        return {}
    cd = ctrl.data
    params = []
    for p in (cd.get("m_AnimatorParameters", []) or []):
        params.append({
            "name": str(p.get("m_Name", "")),
            "type": int(p.get("m_Type", 0)),
            "defaultFloat": float(p.get("m_DefaultFloat", 0.0)),
            "defaultInt": int(p.get("m_DefaultInt", 0)),
            "defaultBool": bool(p.get("m_DefaultBool", False)),
        })

    layers = []
    for lyr in (cd.get("m_AnimatorLayers", []) or []):
        sm_ref = lyr.get("m_StateMachine") or {}
        sm_doc = by_id.get(int(sm_ref.get("fileID", 0)))
        states = []
        default_state_name = ""
        if sm_doc:
            sd = sm_doc.data
            def_ref = (sd.get("m_DefaultState") or {}).get("fileID", 0)
            for cs in (sd.get("m_ChildStates", []) or []):
                st_ref = (cs.get("state") or {}).get("fileID", 0)
                st_doc = by_id.get(int(st_ref))
                if not st_doc:
                    continue
                std = st_doc.data
                sname = str(std.get("m_Name", ""))
                if int(st_ref) == int(def_ref):
                    default_state_name = sname
                transitions = []
                for tr_ref in (std.get("m_Transitions", []) or []):
                    tr_doc = by_id.get(int((tr_ref or {}).get("fileID", 0)))
                    if not tr_doc:
                        continue
                    trd = tr_doc.data
                    dst_doc = by_id.get(int((trd.get("m_DstState") or {}).get("fileID", 0)))
                    transitions.append({
                        "dstState": str(dst_doc.data.get("m_Name", "")) if dst_doc else "",
                        "hasExitTime": bool(trd.get("m_HasExitTime", False)),
                        "exitTime": float(trd.get("m_ExitTime", 1.0)),
                        "transitionDuration": float(trd.get("m_TransitionDuration", 0.1)),
                        "conditions": [
                            {
                                "mode": int(c.get("m_ConditionMode", 0)),
                                "param": str(c.get("m_ConditionEvent", "")),
                                "threshold": float(c.get("m_EventTreshold", 0.0)),
                            }
                            for c in (trd.get("m_Conditions", []) or [])
                        ],
                    })
                states.append({
                    "name": sname,
                    "speed": float(std.get("m_Speed", 1.0)),
                    "motion": unity_yaml.ref_to_dict(std.get("m_Motion"), guid_index),
                    "transitions": transitions,
                })
        layers.append({
            "name": str(lyr.get("m_Name", "")),
            "defaultState": default_state_name,
            "states": states,
        })

    return {
        "name": str(cd.get("m_Name", os.path.splitext(os.path.basename(rel))[0])),
        "guid": guid,
        "source": rel,
        "parameters": params,
        "layers": layers,
    }


def export_all_anims(unity_root: str, guid_index: dict[str, str], out_dir: str) -> dict:
    path_to_guid = {v: k for k, v in guid_index.items()}
    anim_out = os.path.join(out_dir, "anims")
    ctrl_out = os.path.join(out_dir, "controllers")
    os.makedirs(anim_out, exist_ok=True)
    os.makedirs(ctrl_out, exist_ok=True)
    n_anim = 0
    n_ctrl = 0
    errors: list[str] = []
    index: dict[str, dict] = {}

    assets_dir = os.path.join(unity_root, "Assets")
    for dp, _dn, fns in os.walk(assets_dir):
        for fn in fns:
            full = os.path.join(dp, fn)
            rel = os.path.relpath(full, unity_root).replace("\\", "/")
            guid = path_to_guid.get(rel, "noguid_" + str(abs(hash(rel))))
            try:
                if fn.endswith(".anim"):
                    docs = unity_yaml.parse_unity_yaml(full)
                    for doc in docs:
                        if doc.class_id == 74:
                            data = _convert_anim_clip(doc, guid, rel)
                            with open(os.path.join(anim_out, f"{guid}.json"), "w", encoding="utf-8") as f:
                                json.dump(data, f, ensure_ascii=False)
                            index[guid] = {"name": data["name"], "source": rel, "length": data["length"], "loop": data["loop"]}
                            n_anim += 1
                elif fn.endswith(".controller"):
                    docs = unity_yaml.parse_unity_yaml(full)
                    data = _convert_controller(docs, guid, rel, guid_index)
                    if data:
                        with open(os.path.join(ctrl_out, f"{guid}.json"), "w", encoding="utf-8") as f:
                            json.dump(data, f, ensure_ascii=False, indent=2)
                        n_ctrl += 1
            except Exception as ex:
                errors.append(f"{rel}: {ex}")

    with open(os.path.join(anim_out, "_index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2, sort_keys=True)
    return {"anims": n_anim, "controllers": n_ctrl, "errors": errors}

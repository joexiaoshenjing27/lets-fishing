"""Fast Unity YAML reader & .meta GUID indexer."""

from __future__ import annotations
import os
import re
import json
from dataclasses import dataclass
from typing import Any
import yaml

try:
    _LOADER = yaml.CSafeLoader
except AttributeError:
    _LOADER = yaml.SafeLoader

DOC_HEADER_RE = re.compile(r"^--- !u!(\d+) &(-?\d+)(?: (stripped))?\s*$", re.M)
GUID_RE = re.compile(r"^guid:\s*([0-9a-fA-F]{32})\s*$", re.M)


@dataclass
class UnityDoc:
    class_id: int
    file_id: int
    stripped: bool
    root_type: str
    data: dict[str, Any]


def parse_unity_yaml(path: str) -> list[UnityDoc]:
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        text = f.read()
    # Strip %YAML / %TAG preamble
    matches = list(DOC_HEADER_RE.finditer(text))
    docs: list[UnityDoc] = []
    for i, m in enumerate(matches):
        class_id = int(m.group(1))
        file_id = int(m.group(2))
        stripped = bool(m.group(3))
        start = m.end()
        end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
        body = text[start:end].strip()
        if not body:
            docs.append(UnityDoc(class_id, file_id, stripped, "", {}))
            continue
        try:
            parsed = yaml.load(body, Loader=_LOADER)
        except Exception:
            # Fallback: strip problematic inline hex/binary or non-standard tokens
            try:
                parsed = yaml.load(body.replace("\t", " "), Loader=_LOADER)
            except Exception as ex:
                docs.append(UnityDoc(class_id, file_id, stripped, "__PARSE_ERROR__", {"_error": str(ex)}))
                continue
        if isinstance(parsed, dict) and len(parsed) == 1:
            root_type = next(iter(parsed.keys()))
            val = parsed[root_type]
            docs.append(UnityDoc(class_id, file_id, stripped, root_type, val if isinstance(val, dict) else {"_value": val}))
        elif isinstance(parsed, dict):
            docs.append(UnityDoc(class_id, file_id, stripped, "", parsed))
        else:
            docs.append(UnityDoc(class_id, file_id, stripped, "", {"_value": parsed}))
    return docs


def parse_unity_yaml_raw_sections(path: str) -> list[tuple[int, int, bool, str]]:
    """For huge Mesh .asset files, split raw YAML text without parsing huge hex strings unnecessarily."""
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        text = f.read()
    matches = list(DOC_HEADER_RE.finditer(text))
    out: list[tuple[int, int, bool, str]] = []
    for i, m in enumerate(matches):
        start = m.end()
        end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
        out.append((int(m.group(1)), int(m.group(2)), bool(m.group(3)), text[start:end]))
    return out


def build_guid_index(unity_root: str) -> dict[str, str]:
    """Scan all .meta files under Assets/ and Packages/ and map guid -> relative path (POSIX slashes)."""
    index: dict[str, str] = {}
    for sub in ("Assets", "Packages"):
        base = os.path.join(unity_root, sub)
        if not os.path.isdir(base):
            continue
        for dirpath, _dirnames, filenames in os.walk(base):
            for fn in filenames:
                if not fn.endswith(".meta"):
                    continue
                meta_path = os.path.join(dirpath, fn)
                try:
                    with open(meta_path, "r", encoding="utf-8", errors="replace") as f:
                        head = f.read(512)
                except OSError:
                    continue
                m = GUID_RE.search(head)
                if m:
                    asset_path = meta_path[:-5]
                    rel = os.path.relpath(asset_path, unity_root).replace("\\", "/")
                    index[m.group(1).lower()] = rel
    return index


def save_guid_index(index: dict[str, str], out_path: str) -> None:
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=2, sort_keys=True)


def ref_to_dict(ref: Any, guid_index: dict[str, str] | None = None) -> dict[str, Any] | None:
    if not isinstance(ref, dict) or "fileID" not in ref:
        return None
    fid = int(ref.get("fileID", 0))
    guid = ref.get("guid")
    if fid == 0 and not guid:
        return None
    out: dict[str, Any] = {"fileID": fid}
    if guid:
        g = str(guid).lower()
        out["guid"] = g
        if guid_index and g in guid_index:
            out["path"] = guid_index[g]
    if "type" in ref:
        out["type"] = ref["type"]
    return out


# Unity ClassID lookup for common components
CLASS_NAMES = {
    1: "GameObject",
    4: "Transform",
    20: "Camera",
    21: "Material",
    23: "MeshRenderer",
    28: "Texture2D",
    33: "MeshFilter",
    43: "Mesh",
    48: "Shader",
    54: "Rigidbody",
    59: "HingeJoint",
    64: "MeshCollider",
    65: "BoxCollider",
    74: "AnimationClip",
    81: "AudioListener",
    82: "AudioSource",
    83: "AudioClip",
    91: "AnimatorController",
    95: "Animator",
    104: "RenderSettings",
    108: "Light",
    111: "Animation",
    114: "MonoBehaviour",
    115: "MonoScript",
    120: "LineRenderer",
    128: "Font",
    135: "SphereCollider",
    136: "CapsuleCollider",
    137: "SkinnedMeshRenderer",
    144: "CharacterJoint",
    157: "LightmapSettings",
    198: "ParticleSystem",
    199: "ParticleSystemRenderer",
    213: "Sprite",
    215: "ReflectionProbe",
    222: "CanvasRenderer",
    223: "Canvas",
    224: "RectTransform",
    225: "CanvasGroup",
    1001: "PrefabInstance",
}

"""Single source of truth for Unity (left-handed, Y-up, +Z forward)
to Godot (right-handed, Y-up, -Z forward) coordinate conversion.

Convention: Z-axis mirror S = diag(1, 1, -1).
- Position:   (x, y, z)      -> (x, y, -z)
- Direction:  (x, y, z)      -> (x, y, -z)
- Quaternion: (x, y, z, w)   -> (-x, -y, z, w)
- Scale:      (x, y, z)      -> (x, y, z)
- Tangent:    (x, y, z, w)   -> (x, y, -z, -w)
- Triangles:  (i0, i1, i2)   -> (i0, i2, i1)   (flip winding)
- Matrix 4x4: M' = S @ M @ S (negate entries where row==2 xor col==2)
- Euler (Unity ZXY degrees) -> Quaternion -> mirror -> Godot quat
"""

from __future__ import annotations
import math
import numpy as np

S_MAT = np.diag([1.0, 1.0, -1.0, 1.0])


def pos(v) -> list[float]:
    if isinstance(v, dict):
        return [float(v.get("x", 0.0)), float(v.get("y", 0.0)), -float(v.get("z", 0.0))]
    return [float(v[0]), float(v[1]), -float(v[2])]


def vec3_dir(v) -> list[float]:
    return pos(v)


def scale(v) -> list[float]:
    if isinstance(v, dict):
        return [float(v.get("x", 1.0)), float(v.get("y", 1.0)), float(v.get("z", 1.0))]
    return [float(v[0]), float(v[1]), float(v[2])]


def quat(q) -> list[float]:
    if isinstance(q, dict):
        return [-float(q.get("x", 0.0)), -float(q.get("y", 0.0)), float(q.get("z", 0.0)), float(q.get("w", 1.0))]
    return [-float(q[0]), -float(q[1]), float(q[2]), float(q[3])]


def tangent(t) -> list[float]:
    if isinstance(t, dict):
        return [float(t.get("x", 0.0)), float(t.get("y", 0.0)), -float(t.get("z", 0.0)), -float(t.get("w", 1.0))]
    return [float(t[0]), float(t[1]), -float(t[2]), -float(t[3])]


def unity_euler_to_quat(rx_deg: float, ry_deg: float, rz_deg: float) -> list[float]:
    """Unity applies Euler rotations in order: Z, then X, then Y (extrinsic ZXY -> intrinsic YXZ)."""
    hx = math.radians(rx_deg) * 0.5
    hy = math.radians(ry_deg) * 0.5
    hz = math.radians(rz_deg) * 0.5
    cx, sx = math.cos(hx), math.sin(hx)
    cy, sy = math.cos(hy), math.sin(hy)
    cz, sz = math.cos(hz), math.sin(hz)
    # q = qy * qx * qz
    w = cy * cx * cz + sy * sx * sz
    x = cy * sx * cz + sy * cx * sz
    y = sy * cx * cz - cy * sx * sz
    z = cy * cx * sz - sy * sx * cz
    return [x, y, z, w]


def euler_to_godot_quat(rx_deg: float, ry_deg: float, rz_deg: float) -> list[float]:
    return quat(unity_euler_to_quat(rx_deg, ry_deg, rz_deg))


def mat4_from_unity_dict(m: dict) -> np.ndarray:
    """Unity Matrix4x4 serialized as e00..e33 (row, col)."""
    out = np.zeros((4, 4), dtype=np.float64)
    for r in range(4):
        for c in range(4):
            out[r, c] = float(m.get(f"e{r}{c}", 1.0 if r == c else 0.0))
    return out


def mat4_mirror(m: np.ndarray) -> np.ndarray:
    return S_MAT @ m @ S_MAT


def trs_matrix(p, q_xyzw, s) -> np.ndarray:
    x, y, z, w = q_xyzw
    n = x * x + y * y + z * z + w * w
    if n > 0:
        inv = 1.0 / math.sqrt(n)
        x, y, z, w = x * inv, y * inv, z * inv, w * inv
    m = np.eye(4, dtype=np.float64)
    m[0, 0] = (1.0 - 2.0 * (y * y + z * z)) * s[0]
    m[0, 1] = (2.0 * (x * y - z * w)) * s[1]
    m[0, 2] = (2.0 * (x * z + y * w)) * s[2]
    m[1, 0] = (2.0 * (x * y + z * w)) * s[0]
    m[1, 1] = (1.0 - 2.0 * (x * x + z * z)) * s[1]
    m[1, 2] = (2.0 * (y * z - x * w)) * s[2]
    m[2, 0] = (2.0 * (x * z - y * w)) * s[0]
    m[2, 1] = (2.0 * (y * z + x * w)) * s[1]
    m[2, 2] = (1.0 - 2.0 * (x * x + y * y)) * s[2]
    m[0, 3], m[1, 3], m[2, 3] = p[0], p[1], p[2]
    return m


def flip_triangles_u32(indices: np.ndarray) -> np.ndarray:
    idx = indices.reshape(-1, 3).copy()
    idx[:, [1, 2]] = idx[:, [2, 1]]
    return idx.reshape(-1)


def flip_normals_and_positions(arr_nx3: np.ndarray) -> np.ndarray:
    out = arr_nx3.copy()
    out[:, 2] = -out[:, 2]
    return out


def flip_tangents_nx4(arr_nx4: np.ndarray) -> np.ndarray:
    out = arr_nx4.copy()
    out[:, 2] = -out[:, 2]
    out[:, 3] = -out[:, 3]
    return out


def self_test() -> None:
    # Verify M'(TRS(u)) == S @ M(TRS(u)) @ S and parent * child consistency
    pu = (1.5, -2.25, 3.75)
    qu = unity_euler_to_quat(23.0, -47.0, 15.0)
    su = (1.2, 0.8, 2.1)
    mu = trs_matrix(pu, qu, su)
    mg = trs_matrix(pos(pu), quat(qu), scale(su))
    expected = mat4_mirror(mu)
    err = float(np.max(np.abs(mg - expected)))
    assert err < 1e-10, f"TRS mirror mismatch: {err}"

    # Parent * child world matrix consistency
    pc = (-0.5, 4.0, 1.2)
    qc = unity_euler_to_quat(-12.0, 88.0, 33.0)
    sc = (0.7, 1.5, 0.9)
    m_world_u = mu @ trs_matrix(pc, qc, sc)
    m_world_g = mg @ trs_matrix(pos(pc), quat(qc), scale(sc))
    err2 = float(np.max(np.abs(m_world_g - mat4_mirror(m_world_u))))
    assert err2 < 1e-10, f"World matrix mirror mismatch: {err2}"

    # Point transform consistency: (x, y, z)
    pt_u = np.array([2.0, -1.0, 5.0, 1.0])
    w_u = m_world_u @ pt_u
    pt_g = np.array([pt_u[0], pt_u[1], -pt_u[2], 1.0])
    w_g = m_world_g @ pt_g
    err3 = float(np.max(np.abs(w_g - np.array([w_u[0], w_u[1], -w_u[2], 1.0]))))
    assert err3 < 1e-10, f"Point transform mismatch: {err3}"
    print(f"coords.py self_test PASSED (max err={max(err, err2, err3):.2e})")


if __name__ == "__main__":
    self_test()

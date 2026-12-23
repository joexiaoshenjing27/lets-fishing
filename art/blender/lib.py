"""
Beveled Low-Poly Faceted Cartoon Modeling Library (Blender 5.3.1)
Matches the exact stylized Landfall / How to Fish / Shark's Paradise aesthetic:
clean bevels, crisp flat shading, calibrated sRGB-to-linear vibrant materials.
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Euler


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")


def hex_to_rgba(hex_str: str, alpha: float = 1.0):
    h = hex_str.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    def s2l(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (s2l(r), s2l(g), s2l(b), alpha)


def mat(name: str, hex_color: str, rough: float = 0.78, metal: float = 0.0,
        emit: str = None, emit_strength: float = 1.8):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name=name)
    bsdf = m.node_tree.nodes.get("Principled BSDF") if m.node_tree else None
    if bsdf:
        bsdf.inputs["Base Color"].default_value = hex_to_rgba(hex_color)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.32
        if emit is not None:
            bsdf.inputs["Emission Color"].default_value = hex_to_rgba(emit)
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    return m


def _link(obj, parent=None):
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def _set_flat(mesh, flat: bool = True):
    vals = [not flat] * len(mesh.polygons)
    mesh.polygons.foreach_set("use_smooth", vals)


def rounded_box(name: str, size, loc=(0, 0, 0), rot=(0, 0, 0),
                bevel_ratio: float = 0.08, segments: int = 2,
                material=None, flat: bool = True, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    b_width = min(size[0], size[1], size[2]) * bevel_ratio
    if b_width > 1e-4:
        bmesh.ops.bevel(
            bm, geom=list(bm.edges), offset=b_width, offset_type='OFFSET',
            segments=segments, profile=0.5, affect='EDGES', clamp_overlap=True,
        )
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    _set_flat(mesh, flat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, 'XYZ')
    if material:
        obj.data.materials.append(material)
    return _link(obj, parent)


def cylinder(name: str, r1: float, depth: float, r2: float = None, verts: int = 12,
             loc=(0, 0, 0), rot=(0, 0, 0), bevel: float = 0.0,
             material=None, flat: bool = True, parent=None):
    if r2 is None:
        r2 = r1
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=verts,
        radius1=r1, radius2=r2, depth=depth
    )
    if bevel > 1e-4:
        bmesh.ops.bevel(
            bm, geom=list(bm.edges), offset=bevel, offset_type='OFFSET',
            segments=2, profile=0.5, affect='EDGES', clamp_overlap=True,
        )
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    _set_flat(mesh, flat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, 'XYZ')
    if material:
        obj.data.materials.append(material)
    return _link(obj, parent)


def capsule(name: str, radius: float, length: float, loc=(0, 0, 0), rot=(0, 0, 0),
            scale=(1, 1, 1), segs: int = 10, rings: int = 4,
            material=None, flat: bool = True, parent=None):
    bm = bmesh.new()
    half_len = max(0.0, length * 0.5)
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings * 2 + 2, radius=radius)
    for v in bm.verts:
        if v.co.z > 0:
            v.co.z += half_len
        elif v.co.z < 0:
            v.co.z -= half_len
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    _set_flat(mesh, flat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot, 'XYZ')
    if material:
        obj.data.materials.append(material)
    return _link(obj, parent)


def sphere(name: str, radius: float, loc=(0, 0, 0), scale=(1, 1, 1),
           subdiv: int = 2, material=None, flat: bool = True, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    _set_flat(mesh, flat)
    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector(loc)
    if material:
        obj.data.materials.append(material)
    return _link(obj, parent)


def export_glb(out_dir: str, rel_path: str):
    full = os.path.join(out_dir, rel_path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=full,
        export_format='GLB',
        export_apply=True,
        export_yup=True,
        export_materials='EXPORT',
    )
    print(f"[GLB] {rel_path}")

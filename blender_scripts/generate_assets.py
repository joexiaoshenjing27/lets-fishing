"""
Blender 5.3.1 Procedural 3D Asset Pipeline for How to Fish (Web Edition)
Generates stylized low-poly Landfall-inspired GLB assets matching How to Fish's aesthetic.
Run via:
  "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender_scripts/generate_assets.py
"""
import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler

OUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "client", "public", "models"))
os.makedirs(OUT_DIR, exist_ok=True)
for sub in ["weapons", "creatures", "props"]:
    os.makedirs(os.path.join(OUT_DIR, sub), exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, rgba, roughness=0.72, metallic=0.0, emission=None):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if emission is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = 1.6
    return mat


def set_flat_shading(obj):
    if obj.type != "MESH":
        return
    for p in obj.data.polygons:
        p.use_smooth = False


def add_box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), mat=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (size[0], size[1], size[2])
    bpy.ops.object.transform_apply(scale=True)
    if mat:
        obj.data.materials.append(mat)
    set_flat_shading(obj)
    return obj


def add_cyl(name, r1, r2, depth, verts=8, loc=(0, 0, 0), rot=(0, 0, 0), mat=None):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    set_flat_shading(obj)
    return obj


def add_ico(name, radius, subdiv=1, loc=(0, 0, 0), scale=(1, 1, 1), mat=None):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    if mat:
        obj.data.materials.append(mat)
    set_flat_shading(obj)
    return obj


def export_glb(rel_path):
    full_path = os.path.join(OUT_DIR, rel_path)
    os.makedirs(os.path.dirname(full_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=full_path,
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
    )
    print(f"[EXPORTED] {rel_path}")


# ---------------- 1. PLAYER BEAN ----------------
def build_player_bean():
    reset_scene()
    m_skin = make_mat("Skin", (0.96, 0.86, 0.72, 1.0), 0.75)
    m_outfit = make_mat("Outfit", (0.18, 0.45, 0.82, 1.0), 0.8)
    m_hat = make_mat("Hat", (0.95, 0.75, 0.14, 1.0), 0.7)
    m_eye = make_mat("Eye", (0.05, 0.05, 0.06, 1.0), 0.3)
    m_white = make_mat("EyeWhite", (0.98, 0.98, 0.98, 1.0), 0.4)
    m_boot = make_mat("Boot", (0.22, 0.16, 0.12, 1.0), 0.85)

    # Torso (bean)
    add_cyl("Torso", 0.32, 0.30, 0.75, 10, (0, 0, 0.95), mat=m_outfit)
    # Head
    add_ico("Head", 0.28, 2, (0, 0, 1.52), (1, 1, 1.05), mat=m_skin)
    # Eyes (facing -Y in Blender -> +Z or -Z in glTF, we face -Y forward so +Z is up)
    add_ico("EyeL_W", 0.065, 1, (-0.11, -0.24, 1.56), mat=m_white)
    add_ico("EyeR_W", 0.065, 1, (0.11, -0.24, 1.56), mat=m_white)
    add_ico("EyeL_P", 0.035, 1, (-0.11, -0.29, 1.56), mat=m_eye)
    add_ico("EyeR_P", 0.035, 1, (0.11, -0.29, 1.56), mat=m_eye)
    # Fisherman Bucket Hat
    add_cyl("HatBrim", 0.42, 0.34, 0.07, 12, (0, 0, 1.74), mat=m_hat)
    add_cyl("HatTop", 0.27, 0.22, 0.20, 10, (0, 0, 1.85), mat=m_hat)
    # Legs
    add_cyl("LegL", 0.10, 0.11, 0.50, 8, (-0.14, 0, 0.32), mat=m_outfit)
    add_cyl("LegR", 0.10, 0.11, 0.50, 8, (0.14, 0, 0.32), mat=m_outfit)
    add_box("BootL", (0.15, 0.24, 0.12), (-0.14, -0.04, 0.06), mat=m_boot)
    add_box("BootR", (0.15, 0.24, 0.12), (0.14, -0.04, 0.06), mat=m_boot)
    # Arms
    add_cyl("ArmL", 0.08, 0.09, 0.52, 8, (-0.42, 0, 1.02), (0, 0.25, 0), mat=m_skin)
    add_cyl("ArmR", 0.08, 0.09, 0.52, 8, (0.42, 0, 1.02), (0, -0.25, 0), mat=m_skin)
    export_glb("player_bean.glb")


# ---------------- 2. NPC FISHERMAN ----------------
def build_npc_fisherman():
    reset_scene()
    m_skin = make_mat("Skin", (0.92, 0.74, 0.58, 1.0), 0.78)
    m_coat = make_mat("Coat", (0.94, 0.68, 0.08, 1.0), 0.65)
    m_beard = make_mat("Beard", (0.85, 0.85, 0.88, 1.0), 0.9)
    m_boot = make_mat("Boot", (0.12, 0.14, 0.18, 1.0), 0.6)
    m_eye = make_mat("Eye", (0.04, 0.04, 0.05, 1.0), 0.3)

    add_cyl("Body", 0.40, 0.34, 0.85, 10, (0, 0, 0.95), mat=m_coat)
    add_ico("Head", 0.30, 2, (0, 0, 1.56), mat=m_skin)
    add_ico("Beard", 0.24, 1, (0, -0.22, 1.40), (1.05, 0.75, 1.1), mat=m_beard)
    add_ico("EyeL", 0.04, 1, (-0.11, -0.27, 1.62), mat=m_eye)
    add_ico("EyeR", 0.04, 1, (0.11, -0.27, 1.62), mat=m_eye)
    # Rain Hat
    add_cyl("HatBrim", 0.48, 0.36, 0.08, 12, (0, 0.04, 1.78), (0.1, 0, 0), mat=m_coat)
    add_cyl("HatCrown", 0.28, 0.22, 0.22, 10, (0, 0.02, 1.90), mat=m_coat)
    # Boots
    add_cyl("LegL", 0.12, 0.13, 0.52, 8, (-0.16, 0, 0.28), mat=m_boot)
    add_cyl("LegR", 0.12, 0.13, 0.52, 8, (0.16, 0, 0.28), mat=m_boot)
    add_cyl("ArmL", 0.10, 0.10, 0.56, 8, (-0.46, 0, 1.05), (0, 0.3, 0), mat=m_coat)
    add_cyl("ArmR", 0.10, 0.10, 0.56, 8, (0.46, 0, 1.05), (0, -0.3, 0), mat=m_coat)
    export_glb("npc_fisherman.glb")


# ---------------- 3. FISHING RODS ----------------
def build_fishing_rod(is_crab=False):
    reset_scene()
    m_cork = make_mat("Cork", (0.68, 0.48, 0.26, 1.0), 0.9)
    m_rod = make_mat("Rod", (0.76, 0.22, 0.18, 1.0) if not is_crab else (0.58, 0.42, 0.24, 1.0), 0.45, 0.1)
    m_metal = make_mat("Metal", (0.75, 0.78, 0.82, 1.0), 0.3, 0.85)

    # Rod extends along -Y (forward in FPS view)
    add_cyl("Handle", 0.026, 0.024, 0.38, 8, (0, -0.10, 0), (math.pi / 2, 0, 0), mat=m_cork)
    length = 1.4 if is_crab else 2.4
    add_cyl("Shaft1", 0.018, 0.012, length * 0.5, 8, (0, -0.29 - length * 0.25, 0), (math.pi / 2, 0, 0), mat=m_rod)
    add_cyl("Shaft2", 0.012, 0.005, length * 0.5, 8, (0, -0.29 - length * 0.75, 0), (math.pi / 2, 0, 0), mat=m_rod)
    # Reel
    add_cyl("ReelBody", 0.055, 0.055, 0.07, 10, (0, -0.30, -0.06), (0, math.pi / 2, 0), mat=m_metal)
    add_box("ReelCrank", (0.06, 0.015, 0.05), (0.06, -0.30, -0.06), mat=m_metal)
    # Guide rings
    for frac in [0.35, 0.65, 0.96]:
        add_cyl(f"Ring_{frac}", 0.022, 0.022, 0.012, 8, (0, -0.29 - length * frac, -0.022), (math.pi / 2, 0, 0), mat=m_metal)
    export_glb("crab_rod.glb" if is_crab else "fishing_rod.glb")


# ---------------- 4. BOAT ----------------
def build_boat():
    reset_scene()
    m_hull = make_mat("Hull", (0.94, 0.94, 0.90, 1.0), 0.55)
    m_stripe = make_mat("Stripe", (0.86, 0.22, 0.18, 1.0), 0.5)
    m_deck = make_mat("Deck", (0.64, 0.44, 0.24, 1.0), 0.8)
    m_metal = make_mat("Metal", (0.28, 0.30, 0.34, 1.0), 0.35, 0.8)
    m_wheel = make_mat("Wheel", (0.12, 0.12, 0.14, 1.0), 0.5)

    # Hull base (forward = -Y)
    add_box("HullMain", (2.4, 4.4, 0.75), (0, 0.2, 0.25), mat=m_hull)
    # Bow wedge
    add_cyl("Bow", 1.35, 0.1, 1.8, 4, (0, -2.6, 0.30), (math.pi / 2, 0, math.pi / 4), mat=m_hull)
    # Side gunwales
    add_box("SideL", (0.22, 4.6, 0.42), (-1.15, 0.1, 0.72), mat=m_stripe)
    add_box("SideR", (0.22, 4.6, 0.42), (1.15, 0.1, 0.72), mat=m_stripe)
    add_box("Transom", (2.4, 0.22, 0.55), (0, 2.35, 0.72), mat=m_stripe)
    # Deck floor
    add_box("Deck", (2.1, 4.2, 0.12), (0, 0.1, 0.58), mat=m_deck)
    # Console + Steering Wheel
    add_box("Console", (0.95, 0.55, 0.85), (0, -0.55, 1.02), mat=m_hull)
    add_cyl("Wheel", 0.24, 0.24, 0.05, 10, (0, -0.24, 1.25), (1.2, 0, 0), mat=m_wheel)
    # Bench
    add_box("Seat", (1.9, 0.52, 0.14), (0, 0.65, 0.95), mat=m_deck)
    # Outboard Motor
    add_box("MotorHead", (0.45, 0.55, 0.48), (0, 2.65, 1.08), mat=m_metal)
    add_box("MotorShaft", (0.16, 0.22, 0.95), (0, 2.68, 0.48), mat=m_metal)
    add_cyl("Propeller", 0.24, 0.08, 0.18, 6, (0, 2.86, 0.08), (math.pi / 2, 0, 0), mat=m_stripe)
    export_glb("boat.glb")


# ---------------- 5. WEAPONS ----------------
def build_weapons():
    # Pistol
    reset_scene()
    m_dark = make_mat("GunMetal", (0.18, 0.20, 0.23, 1.0), 0.35, 0.85)
    m_grip = make_mat("Grip", (0.28, 0.18, 0.12, 1.0), 0.85)
    add_box("Slide", (0.055, 0.28, 0.065), (0, -0.10, 0.06), mat=m_dark)
    add_box("Grip", (0.048, 0.075, 0.14), (0, 0.0, -0.02), (0.22, 0, 0), mat=m_grip)
    export_glb("weapons/pistol.glb")

    # Shotgun
    reset_scene()
    m_dark = make_mat("GunMetal", (0.16, 0.18, 0.20, 1.0), 0.35, 0.85)
    m_wood = make_mat("Wood", (0.50, 0.28, 0.14, 1.0), 0.78)
    add_box("Receiver", (0.07, 0.32, 0.09), (0, -0.10, 0.04), mat=m_dark)
    add_cyl("Barrel", 0.022, 0.022, 0.68, 8, (0, -0.52, 0.065), (math.pi / 2, 0, 0), mat=m_dark)
    add_box("Pump", (0.065, 0.22, 0.06), (0, -0.46, 0.015), mat=m_wood)
    add_box("Stock", (0.055, 0.34, 0.11), (0, 0.20, -0.01), (0.15, 0, 0), mat=m_wood)
    export_glb("weapons/shotgun.glb")

    # SMG
    reset_scene()
    m_dark = make_mat("GunMetal", (0.14, 0.16, 0.18, 1.0), 0.35, 0.85)
    m_acc = make_mat("Accent", (0.25, 0.27, 0.30, 1.0), 0.5, 0.6)
    add_box("Body", (0.07, 0.36, 0.11), (0, -0.14, 0.05), mat=m_dark)
    add_cyl("Barrel", 0.018, 0.018, 0.22, 8, (0, -0.40, 0.055), (math.pi / 2, 0, 0), mat=m_acc)
    add_box("Mag", (0.042, 0.06, 0.24), (0, -0.22, -0.10), (-0.15, 0, 0), mat=m_acc)
    add_box("Grip", (0.05, 0.07, 0.14), (0, 0.0, -0.04), (0.2, 0, 0), mat=m_acc)
    export_glb("weapons/smg.glb")

    # Assault Rifle
    reset_scene()
    m_dark = make_mat("GunMetal", (0.15, 0.17, 0.19, 1.0), 0.38, 0.85)
    m_tan = make_mat("Tan", (0.48, 0.42, 0.30, 1.0), 0.72)
    add_box("Body", (0.075, 0.44, 0.11), (0, -0.16, 0.05), mat=m_dark)
    add_box("Handguard", (0.068, 0.32, 0.085), (0, -0.50, 0.055), mat=m_tan)
    add_cyl("Barrel", 0.016, 0.016, 0.32, 8, (0, -0.78, 0.055), (math.pi / 2, 0, 0), mat=m_dark)
    add_box("Mag", (0.045, 0.075, 0.22), (0, -0.28, -0.10), (-0.22, 0, 0), mat=m_tan)
    add_box("Stock", (0.06, 0.28, 0.12), (0, 0.18, 0.02), mat=m_tan)
    export_glb("weapons/assault_rifle.glb")

    # Sniper Rifle
    reset_scene()
    m_dark = make_mat("GunMetal", (0.12, 0.14, 0.16, 1.0), 0.32, 0.88)
    m_od = make_mat("OliveDrab", (0.24, 0.34, 0.22, 1.0), 0.72)
    add_box("Chassis", (0.075, 0.56, 0.10), (0, -0.18, 0.04), mat=m_od)
    add_cyl("Barrel", 0.017, 0.015, 0.72, 8, (0, -0.78, 0.06), (math.pi / 2, 0, 0), mat=m_dark)
    add_cyl("Scope", 0.032, 0.038, 0.34, 10, (0, -0.22, 0.14), (math.pi / 2, 0, 0), mat=m_dark)
    add_box("Stock", (0.065, 0.34, 0.13), (0, 0.24, 0.01), mat=m_od)
    export_glb("weapons/sniper_rifle.glb")

    # Knife
    reset_scene()
    m_blade = make_mat("Blade", (0.82, 0.85, 0.89, 1.0), 0.2, 0.92)
    m_handle = make_mat("Handle", (0.20, 0.14, 0.10, 1.0), 0.85)
    add_cyl("Handle", 0.024, 0.024, 0.16, 8, (0, 0.0, 0), (math.pi / 2, 0, 0), mat=m_handle)
    add_box("Guard", (0.08, 0.015, 0.025), (0, -0.085, 0), mat=m_blade)
    add_box("Blade", (0.012, 0.26, 0.045), (0, -0.22, 0.005), mat=m_blade)
    export_glb("weapons/knife.glb")

    # Brass Knuckles
    reset_scene()
    m_brass = make_mat("Brass", (0.86, 0.68, 0.22, 1.0), 0.28, 0.9)
    add_box("Palm", (0.14, 0.03, 0.04), (0, 0, -0.04), mat=m_brass)
    for i, x in enumerate([-0.055, -0.018, 0.018, 0.055]):
        add_cyl(f"Ring_{i}", 0.022, 0.022, 0.025, 8, (x, 0, 0.01), (math.pi / 2, 0, 0), mat=m_brass)
    export_glb("weapons/brass_knuckles.glb")

    # Bow
    reset_scene()
    m_wood = make_mat("Wood", (0.56, 0.34, 0.16, 1.0), 0.78)
    m_str = make_mat("String", (0.90, 0.90, 0.86, 1.0), 0.9)
    add_box("Grip", (0.04, 0.05, 0.22), (0, -0.15, 0), mat=m_wood)
    add_box("LimbU", (0.03, 0.04, 0.55), (0, -0.06, 0.34), (-0.35, 0, 0), mat=m_wood)
    add_box("LimbD", (0.03, 0.04, 0.55), (0, -0.06, -0.34), (0.35, 0, 0), mat=m_wood)
    add_cyl("String", 0.004, 0.004, 1.15, 6, (0, 0.04, 0), mat=m_str)
    export_glb("weapons/bow.glb")

    # Dynamite
    reset_scene()
    m_red = make_mat("Red", (0.86, 0.14, 0.12, 1.0), 0.6)
    m_tape = make_mat("Tape", (0.12, 0.12, 0.14, 1.0), 0.8)
    m_fuse = make_mat("Fuse", (0.88, 0.78, 0.50, 1.0), 0.9)
    for ox, oz in [(-0.028, 0), (0.028, 0), (0, 0.032)]:
        add_cyl(f"Stick_{ox}_{oz}", 0.026, 0.026, 0.28, 8, (ox, 0, oz), (math.pi / 2, 0, 0), mat=m_red)
    add_cyl("Band", 0.062, 0.062, 0.045, 10, (0, 0, 0.01), (math.pi / 2, 0, 0), mat=m_tape)
    add_cyl("Fuse", 0.007, 0.007, 0.12, 6, (0, -0.19, 0.015), (math.pi / 2, 0, 0), mat=m_fuse)
    export_glb("weapons/dynamite.glb")


# ---------------- 6. CREATURES & BOSSES ----------------
def build_creatures():
    # Generic stylized fish (scaled & tinted per species)
    reset_scene()
    m_body = make_mat("FishBody", (0.88, 0.88, 0.92, 1.0), 0.45, 0.15)
    m_fin = make_mat("FishFin", (0.76, 0.80, 0.86, 1.0), 0.6)
    m_eye = make_mat("Eye", (0.04, 0.04, 0.05, 1.0), 0.2)
    m_w = make_mat("EyeW", (0.98, 0.98, 0.98, 1.0), 0.3)

    add_ico("Body", 0.22, 2, (0, 0, 0), (0.65, 1.65, 0.92), mat=m_body)
    add_cyl("Tail", 0.16, 0.02, 0.24, 4, (0, 0.40, 0), (math.pi / 2, 0, math.pi / 4), mat=m_fin)
    add_box("Dorsal", (0.03, 0.24, 0.14), (0, 0.02, 0.22), (0.35, 0, 0), mat=m_fin)
    add_box("FinL", (0.14, 0.12, 0.03), (-0.16, -0.08, -0.03), (0, 0.35, -0.3), mat=m_fin)
    add_box("FinR", (0.14, 0.12, 0.03), (0.16, -0.08, -0.03), (0, -0.35, 0.3), mat=m_fin)
    add_ico("EyeLW", 0.045, 1, (-0.11, -0.22, 0.06), mat=m_w)
    add_ico("EyeRW", 0.045, 1, (0.11, -0.22, 0.06), mat=m_w)
    add_ico("EyeLP", 0.024, 1, (-0.14, -0.23, 0.06), mat=m_eye)
    add_ico("EyeRP", 0.024, 1, (0.14, -0.23, 0.06), mat=m_eye)
    export_glb("creatures/fish_generic.glb")

    # Crab (Brown Crab / Rock Crab / Lobster base)
    reset_scene()
    m_shell = make_mat("CrabShell", (0.82, 0.32, 0.18, 1.0), 0.55)
    m_eye = make_mat("Eye", (0.04, 0.04, 0.05, 1.0), 0.2)
    add_ico("Carapace", 0.22, 1, (0, 0, 0.10), (1.3, 1.0, 0.55), mat=m_shell)
    add_ico("EyeL", 0.035, 1, (-0.10, -0.20, 0.20), mat=m_eye)
    add_ico("EyeR", 0.035, 1, (0.10, -0.20, 0.20), mat=m_eye)
    for side in [-1, 1]:
        add_box(f"Claw_{side}", (0.14, 0.22, 0.10), (side * 0.26, -0.22, 0.12), (0, 0, side * 0.4), mat=m_shell)
        for i, y in enumerate([-0.08, 0.02, 0.12]):
            add_box(f"Leg_{side}_{i}", (0.24, 0.045, 0.045), (side * 0.30, y, 0.06), (0, side * 0.35, 0), mat=m_shell)
    export_glb("creatures/crab.glb")

    # Clam
    reset_scene()
    m_shell = make_mat("ClamShell", (0.84, 0.78, 0.68, 1.0), 0.75)
    m_meat = make_mat("ClamMeat", (0.94, 0.55, 0.58, 1.0), 0.45)
    add_ico("TopShell", 0.18, 1, (0, 0, 0.08), (1.2, 1.0, 0.38), mat=m_shell)
    add_ico("BotShell", 0.18, 1, (0, 0, 0.02), (1.2, 1.0, 0.35), mat=m_shell)
    add_ico("Meat", 0.11, 1, (0, -0.05, 0.05), (1.0, 0.8, 0.4), mat=m_meat)
    export_glb("creatures/clam.glb")

    # Shark (Blue Shark / Goblin Shark)
    reset_scene()
    m_shark = make_mat("Shark", (0.28, 0.46, 0.68, 1.0), 0.45)
    m_belly = make_mat("Belly", (0.90, 0.92, 0.95, 1.0), 0.55)
    m_eye = make_mat("Eye", (0.04, 0.04, 0.05, 1.0), 0.2)
    add_ico("Body", 0.36, 2, (0, 0, 0), (0.75, 2.6, 0.82), mat=m_shark)
    add_ico("Belly", 0.30, 1, (0, -0.05, -0.10), (0.68, 2.2, 0.55), mat=m_belly)
    add_box("Dorsal", (0.06, 0.38, 0.44), (0, 0.05, 0.42), (0.45, 0, 0), mat=m_shark)
    add_cyl("Tail", 0.36, 0.04, 0.55, 4, (0, 1.05, 0.05), (math.pi / 2, 0, math.pi / 4), mat=m_shark)
    add_box("PecL", (0.50, 0.22, 0.05), (-0.38, -0.22, -0.10), (0, 0.2, -0.35), mat=m_shark)
    add_box("PecR", (0.50, 0.22, 0.05), (0.38, -0.22, -0.10), (0, -0.2, 0.35), mat=m_shark)
    add_ico("EyeL", 0.05, 1, (-0.21, -0.62, 0.06), mat=m_eye)
    add_ico("EyeR", 0.05, 1, (0.21, -0.62, 0.06), mat=m_eye)
    export_glb("creatures/shark.glb")

    # Boss 1: Spider Crab
    reset_scene()
    m_sc = make_mat("SpiderCrab", (0.86, 0.24, 0.14, 1.0), 0.55)
    m_eye = make_mat("BossEye", (1.0, 0.92, 0.2, 1.0), 0.2, emission=(1.0, 0.85, 0.1, 1.0))
    add_ico("Body", 0.72, 2, (0, 0, 1.35), (1.15, 1.0, 0.75), mat=m_sc)
    add_ico("EyeL", 0.14, 1, (-0.28, -0.64, 1.55), mat=m_eye)
    add_ico("EyeR", 0.14, 1, (0.28, -0.64, 1.55), mat=m_eye)
    for side in [-1, 1]:
        add_box(f"Arm_{side}", (0.22, 1.15, 0.22), (side * 0.75, -0.85, 1.15), (0.3, 0, side * 0.35), mat=m_sc)
        for i, ang in enumerate([-0.45, -0.15, 0.15, 0.45]):
            add_box(f"UpperLeg_{side}_{i}", (1.1, 0.13, 0.13), (side * 1.05, ang * 0.9, 1.45), (0, -side * 0.35, ang), mat=m_sc)
            add_box(f"LowerLeg_{side}_{i}", (0.14, 0.14, 1.65), (side * 1.55, ang * 1.2, 0.82), (0, side * 0.15, 0), mat=m_sc)
    export_glb("creatures/spider_crab.glb")

    # Boss 2: Giant Piranha
    reset_scene()
    m_pir = make_mat("Piranha", (0.22, 0.56, 0.38, 1.0), 0.45)
    m_red = make_mat("BellyRed", (0.88, 0.18, 0.16, 1.0), 0.5)
    m_tooth = make_mat("Tooth", (0.98, 0.98, 0.94, 1.0), 0.3)
    m_eye = make_mat("Eye", (1.0, 0.2, 0.1, 1.0), 0.2, emission=(1.0, 0.15, 0.1, 1.0))
    add_ico("Body", 0.85, 2, (0, 0, 0.85), (0.72, 1.25, 1.05), mat=m_pir)
    add_ico("Belly", 0.68, 1, (0, -0.12, 0.48), (0.65, 1.05, 0.55), mat=m_red)
    add_cyl("Tail", 0.52, 0.05, 0.65, 4, (0, 1.22, 0.85), (math.pi / 2, 0, math.pi / 4), mat=m_pir)
    add_ico("EyeL", 0.14, 1, (-0.48, -0.62, 1.12), mat=m_eye)
    add_ico("EyeR", 0.14, 1, (0.48, -0.62, 1.12), mat=m_eye)
    for tx in [-0.28, -0.10, 0.10, 0.28]:
        add_cyl(f"Tooth_{tx}", 0.07, 0.01, 0.22, 5, (tx, -0.96, 0.72), (math.pi, 0, 0), mat=m_tooth)
    export_glb("creatures/giant_piranha.glb")

    # Boss 3: Pufferfish
    reset_scene()
    m_puf = make_mat("Puffer", (0.94, 0.78, 0.28, 1.0), 0.55)
    m_spk = make_mat("Spike", (0.85, 0.62, 0.18, 1.0), 0.5)
    m_eye = make_mat("Eye", (0.06, 0.06, 0.08, 1.0), 0.2)
    m_w = make_mat("EyeW", (0.98, 0.98, 0.98, 1.0), 0.3)
    add_ico("Sphere", 1.15, 2, (0, 0, 1.15), mat=m_puf)
    for lat in [-0.6, 0.0, 0.6]:
        for i in range(8):
            ang = i * (2 * math.pi / 8)
            r = 1.12 * math.cos(lat)
            x, y, z = r * math.cos(ang), r * math.sin(ang), 1.15 + 1.12 * math.sin(lat)
            v = Vector((x, y, z - 1.15)).normalized()
            rot = v.to_track_quat("Z", "Y").to_euler()
            add_cyl(f"Spike_{lat}_{i}", 0.12, 0.01, 0.42, 5, (x, y, z), rot, mat=m_spk)
    add_ico("EyeLW", 0.22, 1, (-0.42, -0.98, 1.45), mat=m_w)
    add_ico("EyeRW", 0.22, 1, (0.42, -0.98, 1.45), mat=m_w)
    add_ico("EyeLP", 0.11, 1, (-0.44, -1.16, 1.45), mat=m_eye)
    add_ico("EyeRP", 0.11, 1, (0.44, -1.16, 1.45), mat=m_eye)
    export_glb("creatures/pufferfish.glb")

    # Boss 4: Albatross
    reset_scene()
    m_white = make_mat("Feather", (0.95, 0.95, 0.96, 1.0), 0.8)
    m_wing = make_mat("WingTip", (0.18, 0.20, 0.24, 1.0), 0.75)
    m_beak = make_mat("Beak", (0.95, 0.65, 0.15, 1.0), 0.5)
    add_ico("Body", 0.55, 2, (0, 0, 0.6), (0.85, 1.8, 0.75), mat=m_white)
    add_ico("Head", 0.34, 1, (0, -1.05, 0.85), mat=m_white)
    add_cyl("Beak", 0.14, 0.02, 0.55, 6, (0, -1.48, 0.80), (math.pi / 2, 0, 0), mat=m_beak)
    add_box("WingL1", (1.6, 0.55, 0.10), (-1.1, 0, 0.72), (0, 0.12, 0.1), mat=m_white)
    add_box("WingL2", (1.3, 0.42, 0.08), (-2.4, 0.12, 0.82), (0, -0.15, 0.18), mat=m_wing)
    add_box("WingR1", (1.6, 0.55, 0.10), (1.1, 0, 0.72), (0, -0.12, -0.1), mat=m_white)
    add_box("WingR2", (1.3, 0.42, 0.08), (2.4, 0.12, 0.82), (0, 0.15, -0.18), mat=m_wing)
    export_glb("creatures/albatross.glb")

    # Boss 5: Bowhead Whale
    reset_scene()
    m_whale = make_mat("Whale", (0.16, 0.20, 0.28, 1.0), 0.45)
    m_chin = make_mat("Chin", (0.92, 0.92, 0.94, 1.0), 0.6)
    m_eye = make_mat("Eye", (0.98, 0.25, 0.15, 1.0), 0.2, emission=(0.98, 0.25, 0.15, 1.0))
    add_ico("Body", 1.85, 2, (0, 0, 1.6), (0.95, 2.35, 0.88), mat=m_whale)
    add_ico("Chin", 1.30, 1, (0, -1.5, 0.95), (0.85, 1.25, 0.55), mat=m_chin)
    add_box("FlukeL", (1.9, 0.85, 0.18), (-1.0, 4.2, 1.6), (0, 0, -0.35), mat=m_whale)
    add_box("FlukeR", (1.9, 0.85, 0.18), (1.0, 4.2, 1.6), (0, 0, 0.35), mat=m_whale)
    add_box("FinL", (1.6, 0.72, 0.16), (-1.8, -0.7, 1.0), (0, 0.25, -0.3), mat=m_whale)
    add_box("FinR", (1.6, 0.72, 0.16), (1.8, -0.7, 1.0), (0, -0.25, 0.3), mat=m_whale)
    add_ico("EyeL", 0.22, 1, (-1.42, -2.15, 1.75), mat=m_eye)
    add_ico("EyeR", 0.22, 1, (1.42, -2.15, 1.75), mat=m_eye)
    export_glb("creatures/bowhead_whale.glb")


# ---------------- 7. PROPS & STATIONS ----------------
def build_props():
    # Lighthouse (Island 1)
    reset_scene()
    m_w = make_mat("White", (0.95, 0.95, 0.94, 1.0), 0.8)
    m_r = make_mat("Red", (0.85, 0.18, 0.16, 1.0), 0.7)
    m_dark = make_mat("Dark", (0.16, 0.18, 0.22, 1.0), 0.5)
    m_glow = make_mat("Glow", (1.0, 0.95, 0.65, 1.0), 0.2, emission=(1.0, 0.92, 0.55, 1.0))
    for i in range(5):
        r1 = 2.2 - i * 0.22
        r2 = 2.2 - (i + 1) * 0.22
        add_cyl(f"Seg_{i}", r1, r2, 2.4, 10, (0, 0, 1.2 + i * 2.4), mat=m_w if i % 2 == 0 else m_r)
    add_cyl("Deck", 1.55, 1.55, 0.35, 10, (0, 0, 12.15), mat=m_dark)
    add_cyl("Lantern", 1.0, 1.0, 1.6, 10, (0, 0, 13.1), mat=m_glow)
    add_cyl("Roof", 1.35, 0.05, 1.3, 10, (0, 0, 14.55), mat=m_r)
    export_glb("props/lighthouse.glb")

    # Pine Tree (Island 2)
    reset_scene()
    m_trunk = make_mat("Trunk", (0.42, 0.26, 0.14, 1.0), 0.9)
    m_leaf = make_mat("Pine", (0.14, 0.44, 0.20, 1.0), 0.85)
    add_cyl("Trunk", 0.32, 0.22, 2.2, 7, (0, 0, 1.1), mat=m_trunk)
    add_cyl("Leaf1", 1.65, 0.2, 2.4, 7, (0, 0, 2.8), mat=m_leaf)
    add_cyl("Leaf2", 1.25, 0.15, 2.1, 7, (0, 0, 4.3), mat=m_leaf)
    add_cyl("Leaf3", 0.85, 0.05, 1.7, 7, (0, 0, 5.5), mat=m_leaf)
    export_glb("props/pine_tree.glb")

    # Palm Tree (Island 3)
    reset_scene()
    m_trunk = make_mat("Trunk", (0.56, 0.40, 0.24, 1.0), 0.9)
    m_leaf = make_mat("Palm", (0.24, 0.62, 0.24, 1.0), 0.8)
    for i in range(5):
        add_cyl(f"T_{i}", 0.28 - i * 0.03, 0.25 - i * 0.03, 1.1, 7, (i * 0.18, 0, 0.55 + i * 1.0), (0, 0.15, 0), mat=m_trunk)
    for i in range(6):
        ang = i * (2 * math.pi / 6)
        add_box(f"Frond_{i}", (1.9, 0.42, 0.08), (0.85 + math.cos(ang) * 0.9, math.sin(ang) * 0.9, 5.4), (0, 0.35, ang), mat=m_leaf)
    export_glb("props/palm_tree.glb")

    # Sell Box
    reset_scene()
    m_wood = make_mat("Crate", (0.68, 0.46, 0.24, 1.0), 0.85)
    m_gold = make_mat("Gold", (0.98, 0.80, 0.18, 1.0), 0.35, 0.7)
    add_box("Base", (1.6, 1.2, 0.85), (0, 0, 0.425), mat=m_wood)
    add_box("Rim", (1.72, 1.32, 0.12), (0, 0, 0.88), mat=m_gold)
    export_glb("props/sell_box.glb")

    # Grill Box
    reset_scene()
    m_iron = make_mat("Iron", (0.16, 0.16, 0.18, 1.0), 0.5, 0.8)
    m_coal = make_mat("Coal", (0.95, 0.30, 0.08, 1.0), 0.8, emission=(1.0, 0.28, 0.05, 1.0))
    add_cyl("Bowl", 0.55, 0.65, 0.45, 10, (0, 0, 0.85), mat=m_iron)
    add_cyl("Coals", 0.56, 0.56, 0.08, 10, (0, 0, 1.04), mat=m_coal)
    for x, y in [(-0.35, -0.35), (0.35, -0.35), (0, 0.42)]:
        add_cyl(f"Leg_{x}_{y}", 0.05, 0.05, 0.85, 6, (x, y, 0.425), mat=m_iron)
    export_glb("props/grill_box.glb")

    # Slot Machine (Reel of Fortune)
    reset_scene()
    m_cab = make_mat("Cab", (0.82, 0.14, 0.18, 1.0), 0.4)
    m_gold = make_mat("Gold", (0.98, 0.78, 0.16, 1.0), 0.3, 0.85)
    m_scr = make_mat("Screen", (0.96, 0.95, 0.88, 1.0), 0.3, emission=(0.9, 0.9, 0.8, 1.0))
    add_box("Body", (1.1, 0.85, 1.95), (0, 0, 0.975), mat=m_cab)
    add_box("Top", (1.16, 0.90, 0.26), (0, 0, 2.05), mat=m_gold)
    add_box("Screen", (0.86, 0.06, 0.52), (0, -0.43, 1.38), mat=m_scr)
    add_cyl("LeverArm", 0.04, 0.04, 0.55, 8, (0.64, -0.1, 1.25), (0.4, 0, 0), mat=m_gold)
    add_ico("LeverKnob", 0.10, 1, (0.64, -0.22, 1.50), mat=m_cab)
    export_glb("props/slot_machine.glb")

    # Shop Stall
    reset_scene()
    m_wood = make_mat("Wood", (0.58, 0.38, 0.20, 1.0), 0.85)
    m_awning = make_mat("Awning", (0.16, 0.52, 0.86, 1.0), 0.7)
    add_box("Counter", (3.2, 1.1, 1.05), (0, 0, 0.525), mat=m_wood)
    for x in [-1.45, 1.45]:
        add_box(f"Post_{x}", (0.16, 0.16, 2.5), (x, -0.4, 1.25), mat=m_wood)
    add_box("Roof", (3.5, 1.6, 0.16), (0, -0.1, 2.55), (0.18, 0, 0), mat=m_awning)
    export_glb("props/shop_stall.glb")


def main():
    build_player_bean()
    build_npc_fisherman()
    build_fishing_rod(is_crab=False)
    build_fishing_rod(is_crab=True)
    build_boat()
    build_weapons()
    build_creatures()
    build_props()
    print("=== ALL BLENDER ASSETS GENERATED SUCCESSFULLY ===")


if __name__ == "__main__":
    main()

"""
High-Detail Beveled Low-Poly Cartoon Blender 5.3.1 Asset Suite for How to Fish (Godot 4.8)
Matches exact 1:1 proportions measured from local Steam 'How to Fish' + Shark's Paradise beveled style.
"""
import math
import os
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import reset_scene, mat, rounded_box, cylinder, capsule, sphere, export_glb

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "models"))
os.makedirs(OUT, exist_ok=True)


def build_player_bean():
    reset_scene()
    m_skin = mat("Skin", "#F5D0A9", 0.78)
    m_outfit = mat("Outfit", "#2E73D1", 0.80)
    m_hat = mat("Hat", "#F2BF24", 0.72)
    m_boot = mat("Boot", "#3B281E", 0.85)
    m_w = mat("EyeWhite", "#FFFFFF", 0.35)
    m_e = mat("EyePupil", "#111318", 0.25)

    # Rounded bean torso + overalls
    capsule("Torso", 0.33, 0.56, (0, 0, 0.92), segs=12, rings=4, material=m_outfit)
    # Expressive rounded head
    sphere("Head", 0.30, (0, 0, 1.56), (1.0, 0.96, 1.06), subdiv=2, material=m_skin)
    # Googly cartoon eyes facing -Y
    for sx in [-0.11, 0.11]:
        sphere(f"EyeW_{sx}", 0.072, (sx, -0.25, 1.60), subdiv=2, material=m_w)
        sphere(f"EyeP_{sx}", 0.038, (sx, -0.30, 1.60), subdiv=1, material=m_e)
    # Beveled Fisherman Bucket Hat
    cylinder("HatBrim", 0.44, 0.07, 0.36, 14, (0, 0.01, 1.80), bevel=0.015, material=m_hat)
    cylinder("HatCrown", 0.30, 0.24, 0.23, 12, (0, 0.01, 1.94), bevel=0.02, material=m_hat)
    # Arms & Legs
    for side in [-1, 1]:
        capsule(f"Arm_{side}", 0.085, 0.44, (side * 0.42, 0, 1.02), (0, side * -0.22, 0), segs=10, material=m_skin)
        capsule(f"Leg_{side}", 0.105, 0.40, (side * 0.15, 0, 0.34), segs=10, material=m_outfit)
        rounded_box(f"Boot_{side}", (0.16, 0.26, 0.13), (side * 0.15, -0.04, 0.07), bevel_ratio=0.22, material=m_boot)
    export_glb(OUT, "player_bean.glb")


def build_npc_fisherman():
    reset_scene()
    m_skin = mat("Skin", "#EBBA94", 0.78)
    m_coat = mat("Coat", "#F5B81A", 0.65)
    m_beard = mat("Beard", "#E2E4E9", 0.88)
    m_boot = mat("Boot", "#1F242D", 0.60)
    m_e = mat("Eye", "#111318", 0.25)

    capsule("CoatBody", 0.40, 0.62, (0, 0, 0.96), segs=12, material=m_coat)
    sphere("Head", 0.31, (0, 0, 1.62), subdiv=2, material=m_skin)
    sphere("Beard", 0.26, (0, -0.22, 1.44), (1.08, 0.78, 1.15), subdiv=2, material=m_beard)
    for sx in [-0.11, 0.11]:
        sphere(f"Eye_{sx}", 0.045, (sx, -0.28, 1.68), subdiv=1, material=m_e)
    # Sou'wester yellow rain hat
    cylinder("RainBrim", 0.50, 0.08, 0.38, 14, (0, 0.05, 1.84), (0.12, 0, 0), bevel=0.015, material=m_coat)
    cylinder("RainTop", 0.30, 0.24, 0.22, 12, (0, 0.02, 1.98), bevel=0.02, material=m_coat)
    for side in [-1, 1]:
        capsule(f"Arm_{side}", 0.10, 0.48, (side * 0.48, 0, 1.06), (0, side * -0.28, 0), segs=10, material=m_coat)
        capsule(f"Leg_{side}", 0.12, 0.44, (side * 0.17, 0, 0.30), segs=10, material=m_boot)
    export_glb(OUT, "npc_fisherman.glb")


def build_rods():
    for is_crab in [True, False]:
        reset_scene()
        m_cork = mat("Cork", "#B58148", 0.88)
        m_rod = mat("Rod", "#966A3E" if is_crab else "#CC352B", 0.42, 0.15)
        m_metal = mat("Metal", "#C6CCD6", 0.28, 0.85)
        m_dark = mat("Dark", "#252930", 0.45, 0.5)

        length = 1.6 if is_crab else 3.1
        cylinder("Handle", 0.028, 0.42, 0.025, 10, (0, -0.10, 0), (math.pi / 2, 0, 0), bevel=0.005, material=m_cork)
        cylinder("Shaft1", 0.020, length * 0.45, 0.013, 10, (0, -0.31 - length * 0.225, 0), (math.pi / 2, 0, 0), material=m_rod)
        cylinder("Shaft2", 0.013, length * 0.55, 0.005, 10, (0, -0.31 - length * 0.725, 0), (math.pi / 2, 0, 0), material=m_rod)
        # Spinning Reel
        cylinder("ReelDrum", 0.062, 0.085, 0.062, 12, (0, -0.32, -0.07), (0, math.pi / 2, 0), bevel=0.008, material=m_metal)
        rounded_box("ReelStem", (0.025, 0.04, 0.07), (0, -0.32, -0.03), bevel_ratio=0.15, material=m_dark)
        rounded_box("Crank", (0.075, 0.018, 0.055), (0.068, -0.32, -0.07), bevel_ratio=0.2, material=m_metal)
        for frac in [0.28, 0.52, 0.76, 0.97]:
            cylinder(f"Guide_{frac}", 0.024, 0.014, 0.024, 10, (0, -0.31 - length * frac, -0.026), (math.pi / 2, 0, 0), material=m_metal)
        export_glb(OUT, "crab_rod.glb" if is_crab else "fishing_rod.glb")


def build_boat():
    # Exact 1:1 Boat2 proportions (~8.15m x 3.17m x 1.22m walk-around fishing boat!)
    reset_scene()
    m_hull = mat("Hull", "#F4F2EA", 0.48)
    m_stripe = mat("Stripe", "#D93226", 0.45)
    m_deck = mat("Deck", "#A8743E", 0.80)
    m_metal = mat("Metal", "#3B4048", 0.32, 0.82)
    m_dark = mat("Dark", "#1C2026", 0.55)
    m_radar = mat("RadarGreen", "#2ED573", 0.3, emit="#2ED573", emit_strength=1.5)

    # Wide walk-around hull
    rounded_box("HullBase", (3.0, 5.8, 0.88), (0, 0.4, 0.32), bevel_ratio=0.14, material=m_hull)
    cylinder("Bow", 1.72, 2.35, 0.18, 4, (0, -3.45, 0.42), (math.pi / 2, 0, math.pi / 4), bevel=0.08, material=m_hull)
    # Gunwales & Transom
    rounded_box("SideL", (0.28, 6.0, 0.54), (-1.42, 0.3, 0.88), bevel_ratio=0.16, material=m_stripe)
    rounded_box("SideR", (0.28, 6.0, 0.54), (1.42, 0.3, 0.88), bevel_ratio=0.16, material=m_stripe)
    rounded_box("Transom", (3.0, 0.30, 0.65), (0, 3.25, 0.90), bevel_ratio=0.14, material=m_stripe)
    # Wooden plank deck
    rounded_box("Deck", (2.65, 5.6, 0.14), (0, 0.3, 0.72), bevel_ratio=0.12, material=m_deck)
    # Center Steering Console + Windshield + Radar screen
    rounded_box("Console", (1.15, 0.75, 1.05), (0, -0.7, 1.24), bevel_ratio=0.12, material=m_hull)
    rounded_box("RadarUnit", (0.34, 0.16, 0.26), (0.35, -0.68, 1.88), bevel_ratio=0.14, material=m_dark)
    rounded_box("RadarScreen", (0.26, 0.04, 0.18), (0.35, -0.59, 1.88), bevel_ratio=0.05, material=m_radar)
    cylinder("Wheel", 0.28, 0.06, 0.28, 12, (0, -0.28, 1.48), (1.15, 0, 0), bevel=0.01, material=m_dark)
    rounded_box("Throttle", (0.08, 0.08, 0.28), (-0.42, -0.45, 1.80), (0.3, 0, 0), bevel_ratio=0.2, material=m_stripe)
    # Captain Bench
    rounded_box("Bench", (2.2, 0.62, 0.16), (0, 0.85, 1.12), bevel_ratio=0.18, material=m_deck)
    # Outboard Motor
    rounded_box("MotorCowling", (0.58, 0.72, 0.58), (0, 3.65, 1.25), bevel_ratio=0.2, material=m_metal)
    rounded_box("MotorShaft", (0.22, 0.28, 1.10), (0, 3.68, 0.52), bevel_ratio=0.15, material=m_metal)
    cylinder("Prop", 0.30, 0.20, 0.10, 6, (0, 3.92, 0.08), (math.pi / 2, 0, 0), material=m_stripe)
    export_glb(OUT, "boat.glb")


def build_weapons():
    # Pistol
    reset_scene()
    m_gun = mat("Gun", "#2D323B", 0.32, 0.85)
    m_grip = mat("Grip", "#4A3222", 0.82)
    rounded_box("Slide", (0.06, 0.30, 0.072), (0, -0.10, 0.065), bevel_ratio=0.18, material=m_gun)
    rounded_box("Grip", (0.052, 0.08, 0.15), (0, 0.0, -0.025), (0.22, 0, 0), bevel_ratio=0.2, material=m_grip)
    rounded_box("Sight", (0.018, 0.025, 0.022), (0, -0.22, 0.108), bevel_ratio=0.15, material=m_gun)
    export_glb(OUT, "weapons/pistol.glb")

    # Shotgun
    reset_scene()
    m_gun = mat("Gun", "#282C33", 0.32, 0.85)
    m_wood = mat("Wood", "#8A4D24", 0.76)
    rounded_box("Receiver", (0.075, 0.34, 0.095), (0, -0.10, 0.04), bevel_ratio=0.16, material=m_gun)
    cylinder("Barrel", 0.024, 0.72, 0.024, 10, (0, -0.54, 0.068), (math.pi / 2, 0, 0), material=m_gun)
    cylinder("MagTube", 0.020, 0.58, 0.020, 10, (0, -0.47, 0.022), (math.pi / 2, 0, 0), material=m_gun)
    rounded_box("Pump", (0.07, 0.24, 0.065), (0, -0.46, 0.015), bevel_ratio=0.2, material=m_wood)
    rounded_box("Stock", (0.06, 0.36, 0.12), (0, 0.22, -0.015), (0.14, 0, 0), bevel_ratio=0.18, material=m_wood)
    export_glb(OUT, "weapons/shotgun.glb")

    # SMG
    reset_scene()
    m_gun = mat("Gun", "#22262C", 0.34, 0.85)
    m_acc = mat("Acc", "#414752", 0.45, 0.65)
    rounded_box("Body", (0.075, 0.38, 0.115), (0, -0.14, 0.05), bevel_ratio=0.16, material=m_gun)
    cylinder("Barrel", 0.020, 0.24, 0.020, 10, (0, -0.42, 0.058), (math.pi / 2, 0, 0), material=m_acc)
    rounded_box("Mag", (0.044, 0.065, 0.26), (0, -0.22, -0.11), (-0.15, 0, 0), bevel_ratio=0.15, material=m_acc)
    rounded_box("Grip", (0.052, 0.075, 0.15), (0, 0.0, -0.045), (0.2, 0, 0), bevel_ratio=0.18, material=m_acc)
    export_glb(OUT, "weapons/smg.glb")

    # Assault Rifle
    reset_scene()
    m_gun = mat("Gun", "#252930", 0.34, 0.85)
    m_tan = mat("Tan", "#8C7853", 0.72)
    rounded_box("Body", (0.078, 0.46, 0.115), (0, -0.16, 0.05), bevel_ratio=0.14, material=m_gun)
    rounded_box("Handguard", (0.072, 0.34, 0.09), (0, -0.52, 0.058), bevel_ratio=0.16, material=m_tan)
    cylinder("Barrel", 0.018, 0.36, 0.018, 10, (0, -0.80, 0.058), (math.pi / 2, 0, 0), material=m_gun)
    rounded_box("Mag", (0.048, 0.08, 0.24), (0, -0.28, -0.11), (-0.22, 0, 0), bevel_ratio=0.14, material=m_tan)
    rounded_box("Stock", (0.065, 0.30, 0.13), (0, 0.19, 0.02), bevel_ratio=0.16, material=m_tan)
    export_glb(OUT, "weapons/assault_rifle.glb")

    # Sniper Rifle
    reset_scene()
    m_gun = mat("Gun", "#1E2228", 0.30, 0.88)
    m_od = mat("OD", "#425C3C", 0.72)
    rounded_box("Chassis", (0.08, 0.58, 0.11), (0, -0.18, 0.04), bevel_ratio=0.14, material=m_od)
    cylinder("Barrel", 0.018, 0.78, 0.016, 10, (0, -0.80, 0.062), (math.pi / 2, 0, 0), material=m_gun)
    cylinder("Scope", 0.036, 0.38, 0.042, 12, (0, -0.22, 0.15), (math.pi / 2, 0, 0), bevel=0.005, material=m_gun)
    rounded_box("Stock", (0.068, 0.36, 0.14), (0, 0.25, 0.01), bevel_ratio=0.16, material=m_od)
    export_glb(OUT, "weapons/sniper_rifle.glb")

    # Knife
    reset_scene()
    m_blade = mat("Blade", "#D4DCE6", 0.20, 0.92)
    m_h = mat("Handle", "#3B281E", 0.84)
    cylinder("Handle", 0.025, 0.17, 0.025, 10, (0, 0, 0), (math.pi / 2, 0, 0), bevel=0.005, material=m_h)
    rounded_box("Guard", (0.09, 0.018, 0.03), (0, -0.09, 0), bevel_ratio=0.2, material=m_blade)
    rounded_box("Blade", (0.014, 0.28, 0.048), (0, -0.23, 0.005), bevel_ratio=0.25, material=m_blade)
    export_glb(OUT, "weapons/knife.glb")

    # Brass Knuckles
    reset_scene()
    m_b = mat("Brass", "#E6B83A", 0.26, 0.90)
    rounded_box("Palm", (0.15, 0.034, 0.045), (0, 0, -0.04), bevel_ratio=0.25, material=m_b)
    for i, x in enumerate([-0.056, -0.019, 0.019, 0.056]):
        cylinder(f"Ring_{i}", 0.023, 0.028, 0.023, 10, (x, 0, 0.012), (math.pi / 2, 0, 0), bevel=0.004, material=m_b)
    export_glb(OUT, "weapons/brass_knuckles.glb")

    # Bow
    reset_scene()
    m_w = mat("Wood", "#995C2B", 0.78)
    m_s = mat("Str", "#EAEAE0", 0.9)
    rounded_box("Grip", (0.044, 0.055, 0.24), (0, -0.16, 0), bevel_ratio=0.22, material=m_w)
    rounded_box("LimbU", (0.034, 0.044, 0.62), (0, -0.06, 0.38), (-0.34, 0, 0), bevel_ratio=0.22, material=m_w)
    rounded_box("LimbD", (0.034, 0.044, 0.62), (0, -0.06, -0.38), (0.34, 0, 0), bevel_ratio=0.22, material=m_w)
    cylinder("String", 0.005, 1.26, 0.005, 6, (0, 0.05, 0), material=m_s)
    export_glb(OUT, "weapons/bow.glb")

    # Dynamite
    reset_scene()
    m_r = mat("Red", "#DE241E", 0.58)
    m_t = mat("Tape", "#1F2226", 0.8)
    m_f = mat("Fuse", "#E8CF82", 0.9)
    for ox, oz in [(-0.03, 0), (0.03, 0), (0, 0.034)]:
        cylinder(f"Stick_{ox}_{oz}", 0.028, 0.30, 0.028, 10, (ox, 0, oz), (math.pi / 2, 0, 0), bevel=0.004, material=m_r)
    cylinder("Band", 0.066, 0.05, 0.066, 12, (0, 0, 0.01), (math.pi / 2, 0, 0), material=m_t)
    cylinder("Fuse", 0.008, 0.14, 0.008, 6, (0, -0.21, 0.015), (math.pi / 2, 0, 0), material=m_f)
    export_glb(OUT, "weapons/dynamite.glb")


def build_creatures():
    # Stylized Fish (0.77m base like Cod)
    reset_scene()
    m_body = mat("FishBody", "#E2E6EC", 0.42, 0.14)
    m_fin = mat("FishFin", "#BCC6D4", 0.58)
    m_w = mat("EyeW", "#FFFFFF", 0.3)
    m_e = mat("Eye", "#111318", 0.2)
    sphere("Body", 0.24, (0, 0, 0), (0.64, 1.65, 0.94), subdiv=2, material=m_body)
    cylinder("Tail", 0.18, 0.26, 0.03, 4, (0, 0.44, 0), (math.pi / 2, 0, math.pi / 4), material=m_fin)
    rounded_box("Dorsal", (0.035, 0.26, 0.16), (0, 0.02, 0.24), (0.35, 0, 0), bevel_ratio=0.25, material=m_fin)
    for side in [-1, 1]:
        rounded_box(f"Fin_{side}", (0.16, 0.14, 0.032), (side * 0.18, -0.08, -0.03), (0, side * -0.35, side * 0.3), bevel_ratio=0.25, material=m_fin)
        sphere(f"EyeW_{side}", 0.052, (side * 0.12, -0.24, 0.07), subdiv=2, material=m_w)
        sphere(f"EyeP_{side}", 0.028, (side * 0.16, -0.25, 0.07), subdiv=1, material=m_e)
    export_glb(OUT, "creatures/fish.glb")

    # Crab
    reset_scene()
    m_sh = mat("CrabShell", "#D1522E", 0.52)
    m_e = mat("Eye", "#111318", 0.2)
    sphere("Carapace", 0.22, (0, 0, 0.11), (1.32, 1.0, 0.55), subdiv=2, material=m_sh)
    for side in [-1, 1]:
        sphere(f"Eye_{side}", 0.038, (side * 0.10, -0.20, 0.22), subdiv=1, material=m_e)
        rounded_box(f"Claw_{side}", (0.15, 0.24, 0.11), (side * 0.27, -0.24, 0.13), (0, 0, side * 0.4), bevel_ratio=0.25, material=m_sh)
        for i, y in enumerate([-0.08, 0.02, 0.12]):
            rounded_box(f"Leg_{side}_{i}", (0.26, 0.05, 0.05), (side * 0.32, y, 0.06), (0, side * 0.35, 0), bevel_ratio=0.25, material=m_sh)
    export_glb(OUT, "creatures/crab.glb")

    # Clam
    reset_scene()
    m_sh = mat("ClamShell", "#DECBB0", 0.72)
    m_mt = mat("ClamMeat", "#F28B94", 0.45)
    sphere("Top", 0.18, (0, 0, 0.09), (1.2, 1.0, 0.40), subdiv=2, material=m_sh)
    sphere("Bot", 0.18, (0, 0, 0.02), (1.2, 1.0, 0.35), subdiv=2, material=m_sh)
    sphere("Meat", 0.11, (0, -0.05, 0.055), (1.0, 0.8, 0.4), subdiv=1, material=m_mt)
    export_glb(OUT, "creatures/clam.glb")

    # Shark (2.4m base like BlueShark)
    reset_scene()
    m_s = mat("SharkBody", "#4478B5", 0.42)
    m_b = mat("Belly", "#EBEFF5", 0.55)
    m_e = mat("Eye", "#111318", 0.2)
    sphere("Body", 0.42, (0, 0, 0), (0.76, 2.7, 0.82), subdiv=2, material=m_s)
    sphere("Belly", 0.35, (0, -0.05, -0.12), (0.68, 2.3, 0.55), subdiv=2, material=m_b)
    rounded_box("Dorsal", (0.07, 0.42, 0.48), (0, 0.06, 0.48), (0.45, 0, 0), bevel_ratio=0.25, material=m_s)
    cylinder("Tail", 0.42, 0.62, 0.04, 4, (0, 1.20, 0.05), (math.pi / 2, 0, math.pi / 4), material=m_s)
    for side in [-1, 1]:
        rounded_box(f"Pec_{side}", (0.56, 0.24, 0.06), (side * 0.44, -0.24, -0.10), (0, side * -0.2, side * 0.35), bevel_ratio=0.25, material=m_s)
        sphere(f"Eye_{side}", 0.058, (side * 0.24, -0.72, 0.07), subdiv=1, material=m_e)
    export_glb(OUT, "creatures/shark.glb")

    # Boss 1: Spider Crab
    reset_scene()
    m_sc = mat("SpiderCrab", "#DE3B24", 0.52)
    m_eye = mat("BossEye", "#FFEA33", 0.2, emit="#FFDA1A", emit_strength=2.2)
    sphere("Body", 0.78, (0, 0, 1.48), (1.15, 1.0, 0.78), subdiv=2, material=m_sc)
    for side in [-1, 1]:
        sphere(f"Eye_{side}", 0.15, (side * 0.30, -0.68, 1.68), subdiv=2, material=m_eye)
        rounded_box(f"Claw_{side}", (0.26, 1.25, 0.26), (side * 0.80, -0.92, 1.22), (0.3, 0, side * 0.35), bevel_ratio=0.22, material=m_sc)
        for i, ang in enumerate([-0.45, -0.15, 0.15, 0.45]):
            rounded_box(f"ULeg_{side}_{i}", (1.18, 0.15, 0.15), (side * 1.12, ang * 0.95, 1.56), (0, -side * 0.35, ang), bevel_ratio=0.22, material=m_sc)
            rounded_box(f"LLeg_{side}_{i}", (0.16, 0.16, 1.75), (side * 1.65, ang * 1.28, 0.88), (0, side * 0.15, 0), bevel_ratio=0.22, material=m_sc)
    export_glb(OUT, "creatures/spider_crab.glb")

    # Boss 2: Giant Piranha
    reset_scene()
    m_p = mat("Piranha", "#388E60", 0.42)
    m_r = mat("Belly", "#E02E29", 0.48)
    m_t = mat("Tooth", "#FAF9F0", 0.3)
    m_e = mat("Eye", "#FF331A", 0.2, emit="#FF261A", emit_strength=2.2)
    sphere("Body", 0.88, (0, 0, 0.90), (0.72, 1.28, 1.05), subdiv=2, material=m_p)
    sphere("Belly", 0.70, (0, -0.12, 0.50), (0.65, 1.05, 0.55), subdiv=2, material=m_r)
    cylinder("Tail", 0.55, 0.68, 0.06, 4, (0, 1.28, 0.90), (math.pi / 2, 0, math.pi / 4), material=m_p)
    for side in [-1, 1]:
        sphere(f"Eye_{side}", 0.15, (side * 0.50, -0.64, 1.18), subdiv=2, material=m_e)
    for tx in [-0.30, -0.10, 0.10, 0.30]:
        cylinder(f"Tooth_{tx}", 0.075, 0.24, 0.01, 5, (tx, -1.0, 0.74), (math.pi, 0, 0), material=m_t)
    export_glb(OUT, "creatures/giant_piranha.glb")

    # Boss 3: Pufferfish
    reset_scene()
    m_p = mat("Puffer", "#F2C744", 0.52)
    m_s = mat("Spike", "#D99F2B", 0.48)
    m_w = mat("EyeW", "#FFFFFF", 0.3)
    m_e = mat("Eye", "#111318", 0.2)
    sphere("Sphere", 1.20, (0, 0, 1.20), subdiv=2, material=m_p)
    for lat in [-0.6, 0.0, 0.6]:
        for i in range(8):
            ang = i * (2 * math.pi / 8)
            r = 1.16 * math.cos(lat)
            x, y, z = r * math.cos(ang), r * math.sin(ang), 1.20 + 1.16 * math.sin(lat)
            rot = Vector((x, y, z - 1.20)).normalized().to_track_quat('Z', 'Y').to_euler()
            cylinder(f"Spike_{lat}_{i}", 0.13, 0.44, 0.015, 6, (x, y, z), rot, material=m_s)
    for side in [-1, 1]:
        sphere(f"EyeW_{side}", 0.24, (side * 0.44, -1.02, 1.50), subdiv=2, material=m_w)
        sphere(f"EyeP_{side}", 0.12, (side * 0.46, -1.22, 1.50), subdiv=1, material=m_e)
    export_glb(OUT, "creatures/pufferfish.glb")

    # Boss 4: Albatross (4.04m wingspan!)
    reset_scene()
    m_w = mat("Feather", "#F5F5F8", 0.78)
    m_tip = mat("WingTip", "#2B3038", 0.75)
    m_bk = mat("Beak", "#F2A324", 0.48)
    sphere("Body", 0.55, (0, 0, 0.65), (0.85, 1.85, 0.76), subdiv=2, material=m_w)
    sphere("Head", 0.35, (0, -1.08, 0.90), subdiv=2, material=m_w)
    cylinder("Beak", 0.14, 0.58, 0.02, 8, (0, -1.52, 0.85), (math.pi / 2, 0, 0), material=m_bk)
    for side in [-1, 1]:
        rounded_box(f"W1_{side}", (1.55, 0.58, 0.12), (side * 1.05, 0, 0.76), (0, side * -0.12, side * -0.08), bevel_ratio=0.25, material=m_w)
        rounded_box(f"W2_{side}", (1.25, 0.44, 0.10), (side * 2.30, 0.12, 0.86), (0, side * 0.15, side * -0.16), bevel_ratio=0.25, material=m_tip)
    export_glb(OUT, "creatures/albatross.glb")

    # Boss 5: Mutated Bowhead Whale (massive ~11m scale)
    reset_scene()
    m_wh = mat("Whale", "#273247", 0.42)
    m_ch = mat("Chin", "#ECEEF2", 0.58)
    m_e = mat("Eye", "#FF3D24", 0.2, emit="#FF331A", emit_strength=2.4)
    sphere("Body", 2.0, (0, 0, 1.8), (0.95, 2.45, 0.88), subdiv=2, material=m_wh)
    sphere("Chin", 1.42, (0, -1.6, 1.08), (0.85, 1.28, 0.56), subdiv=2, material=m_ch)
    for side in [-1, 1]:
        rounded_box(f"Fluke_{side}", (2.1, 0.92, 0.22), (side * 1.05, 4.5, 1.8), (0, 0, side * 0.35), bevel_ratio=0.25, material=m_wh)
        rounded_box(f"Fin_{side}", (1.8, 0.78, 0.18), (side * 1.95, -0.75, 1.15), (0, side * -0.25, side * 0.3), bevel_ratio=0.25, material=m_wh)
        sphere(f"Eye_{side}", 0.24, (side * 1.55, -2.35, 1.95), subdiv=2, material=m_e)
    export_glb(OUT, "creatures/bowhead_whale.glb")


def build_props():
    # Lighthouse
    reset_scene()
    m_w = mat("White", "#F4F4F0", 0.78)
    m_r = mat("Red", "#D92E26", 0.68)
    m_d = mat("Dark", "#262B33", 0.5)
    m_g = mat("Glow", "#FFF2A6", 0.2, emit="#FFE875", emit_strength=2.5)
    for i in range(5):
        cylinder(f"Seg_{i}", 2.3 - i * 0.22, 2.5, 2.3 - (i + 1) * 0.22, 12, (0, 0, 1.25 + i * 2.5), material=m_w if i % 2 == 0 else m_r)
    cylinder("Deck", 1.65, 0.38, 1.65, 12, (0, 0, 12.65), bevel=0.04, material=m_d)
    cylinder("Lantern", 1.08, 1.65, 1.08, 12, (0, 0, 13.65), material=m_g)
    cylinder("Roof", 1.45, 1.35, 0.08, 12, (0, 0, 15.15), material=m_r)
    export_glb(OUT, "props/lighthouse.glb")

    # Pine Tree
    reset_scene()
    m_tr = mat("Trunk", "#6E4424", 0.88)
    m_lf = mat("Pine", "#247034", 0.82)
    cylinder("Trunk", 0.34, 2.4, 0.24, 8, (0, 0, 1.2), material=m_tr)
    cylinder("L1", 1.75, 2.5, 0.22, 8, (0, 0, 2.9), material=m_lf)
    cylinder("L2", 1.35, 2.2, 0.16, 8, (0, 0, 4.5), material=m_lf)
    cylinder("L3", 0.90, 1.8, 0.06, 8, (0, 0, 5.8), material=m_lf)
    export_glb(OUT, "props/pine_tree.glb")

    # Palm Tree
    reset_scene()
    m_tr = mat("Trunk", "#8F663D", 0.88)
    m_lf = mat("Palm", "#3D9E3D", 0.78)
    for i in range(5):
        cylinder(f"T_{i}", 0.29 - i * 0.03, 1.15, 0.26 - i * 0.03, 8, (i * 0.18, 0, 0.58 + i * 1.05), (0, 0.14, 0), material=m_tr)
    for i in range(6):
        ang = i * (2 * math.pi / 6)
        rounded_box(f"F_{i}", (2.0, 0.46, 0.10), (0.88 + math.cos(ang) * 0.95, math.sin(ang) * 0.95, 5.65), (0, 0.35, ang), bevel_ratio=0.25, material=m_lf)
    export_glb(OUT, "props/palm_tree.glb")

    # Sell Box
    reset_scene()
    m_wd = mat("Crate", "#AD763D", 0.84)
    m_gd = mat("Gold", "#FAD02C", 0.32, 0.75)
    rounded_box("Base", (1.8, 1.35, 0.92), (0, 0, 0.46), bevel_ratio=0.10, material=m_wd)
    rounded_box("Rim", (1.94, 1.48, 0.14), (0, 0, 0.95), bevel_ratio=0.20, material=m_gd)
    export_glb(OUT, "props/sell_box.glb")

    # Grill Box
    reset_scene()
    m_ir = mat("Iron", "#262930", 0.45, 0.82)
    m_cl = mat("Coal", "#F24C14", 0.8, emit="#FF440A", emit_strength=2.2)
    cylinder("Bowl", 0.58, 0.48, 0.68, 12, (0, 0, 0.88), bevel=0.03, material=m_ir)
    cylinder("Coals", 0.58, 0.08, 0.58, 12, (0, 0, 1.08), material=m_cl)
    for x, y in [(-0.36, -0.36), (0.36, -0.36), (0, 0.44)]:
        cylinder(f"Leg_{x}_{y}", 0.055, 0.88, 0.055, 8, (x, y, 0.44), material=m_ir)
    export_glb(OUT, "props/grill_box.glb")

    # Slot Machine (Reel of Fortune)
    reset_scene()
    m_cab = mat("Cab", "#D1242E", 0.38)
    m_gd = mat("Gold", "#FAC728", 0.28, 0.85)
    m_sc = mat("Screen", "#F5F3E1", 0.3, emit="#EBE8CF", emit_strength=1.4)
    rounded_box("Body", (1.18, 0.92, 2.02), (0, 0, 1.01), bevel_ratio=0.10, material=m_cab)
    rounded_box("Crown", (1.24, 0.98, 0.28), (0, 0, 2.14), bevel_ratio=0.18, material=m_gd)
    rounded_box("Screen", (0.92, 0.08, 0.56), (0, -0.46, 1.42), bevel_ratio=0.12, material=m_sc)
    cylinder("Lever", 0.042, 0.58, 0.042, 8, (0.68, -0.1, 1.28), (0.4, 0, 0), material=m_gd)
    sphere("Knob", 0.11, (0.68, -0.24, 1.54), subdiv=2, material=m_cab)
    export_glb(OUT, "props/slot_machine.glb")

    # Shop Stall
    reset_scene()
    m_wd = mat("Wood", "#946133", 0.84)
    m_aw = mat("Awning", "#2985DB", 0.68)
    rounded_box("Counter", (3.4, 1.2, 1.08), (0, 0, 0.54), bevel_ratio=0.08, material=m_wd)
    for x in [-1.52, 1.52]:
        rounded_box(f"Post_{x}", (0.18, 0.18, 2.6), (x, -0.42, 1.3), bevel_ratio=0.14, material=m_wd)
    rounded_box("Roof", (3.7, 1.75, 0.18), (0, -0.1, 2.65), (0.18, 0, 0), bevel_ratio=0.14, material=m_aw)
    export_glb(OUT, "props/shop_stall.glb")


def main():
    build_player_bean()
    build_npc_fisherman()
    build_rods()
    build_boat()
    build_weapons()
    build_creatures()
    build_props()
    print("=== ALL GODOT 4.8 BLENDER 5.3.1 ASSETS READY ===")


if __name__ == "__main__":
    main()

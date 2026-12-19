"""
W-Group: Animal-Crossing-Inspired Specialty Furniture Series (同类四色 · 24 GLBs)
6 beloved specialty cozy furniture archetypes x 4 coordinated colorways (natural/ivory/walnut/sky):
  1. ac_brick_fireplace_<color>.glb    (decor)   Brick/stone fireplace w/ glowing Lantern hearth & mantel decor
  2. ac_rattan_armchair_<color>.glb    (sofa)    Woven rocking armchair + ottoman yarn basket + Lantern floor lamp
  3. ac_kitchen_island_<color>.glb     (fridge)  Butcher-block island w/ sink, faucet, stew pot, baguette & basket
  4. ac_bookcase_nook_<color>.glb      (decor)   4-tier arched cottage bookshelf packed w/ books, globe & step-ladder
  5. ac_clawfoot_tub_<color>.glb       (feature) Sculpted clawfoot tub w/ WellWater, bubbles, bath caddy & rubber duck
  6. ac_garden_swing_bench_<color>.glb (feature) Chunky A-frame timber garden swing bench w/ quilt pad & pillows

Outputs:
  模型交付/W/ac_<piece>_<color>.glb
"""

import math
import os
import sys
import bpy

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
COMMON_DIR = os.path.join(PROJECT_ROOT, "模型交付", "common")
V_SRC_DIR = os.path.join(PROJECT_ROOT, "模型交付", "V", "source")
OUT_DIR = os.path.join(PROJECT_ROOT, "模型交付", "W")
os.makedirs(OUT_DIR, exist_ok=True)
sys.path.insert(0, COMMON_DIR)
sys.path.insert(0, V_SRC_DIR)

import valley_kit as vk
from build_v_acnh_series import COLORWAYS, CozyBuilder


def export_glb(out_dir, filename, obj):
    out_path = os.path.join(out_dir, filename)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_animations=False,
        export_materials="EXPORT",
        export_attributes=True,
    )
    bpy.context.view_layer.update()
    xs = [(obj.matrix_world @ v.co).x for v in obj.data.vertices]
    ys = [(obj.matrix_world @ v.co).y for v in obj.data.vertices]
    zs = [(obj.matrix_world @ v.co).z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    mats = sorted(m.name for m in obj.data.materials)
    return (max(xs) - min(xs), max(zs) - min(zs), max(ys) - min(ys), min(zs), tris, mats)


# Brick / stone accent per colorway so each fireplace feels bespoke like ACNH's 4 Fireplace variants!
FIREPLACE_BRICK = {
    "natural": ("C86446", "B05238", "DED4C2"),  # Red terracotta brick + warm mortar
    "ivory":   ("EFEAE0", "DCD4C6", "FAF6EE"),  # Whitewashed cottage brick
    "walnut":  ("8E4A36", "6B3729", "A69884"),  # Dark brown antique brick
    "sky":     ("B8B3A8", "969188", "DCD8CE"),  # Coastal grey-beige stone brick
}


# =============================================================================
# 1. ac_brick_fireplace_<color>.glb (decor <= 1.30 x 1.75 x 0.60m)
# =============================================================================
def build_brick_fireplace(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_BrickFireplace_{color_key}", theme)
    brick_a, brick_b, hearth_stone = FIREPLACE_BRICK[color_key]

    # Stepped stone hearth base (1.26 x 0.11 x 0.54m)
    b.add_box((0.0, 0.055, 0.02), (1.26, 0.11, 0.54), hearth_stone, bevel=0.018, segs=2)

    # Rear & side surround walls framing the firebox opening (width 0.66m, height 0.62m)
    b.add_box((0.0, 0.52, -0.17), (1.14, 0.84, 0.14), "bark", bevel=0.010, segs=1, shade=0.72)  # dark soot back
    for sx in (-0.43, 0.43):
        b.add_box((sx, 0.52, -0.02), (0.28, 0.84, 0.42), brick_a, bevel=0.016, segs=2)
    b.add_box((0.0, 0.82, -0.02), (1.14, 0.24, 0.42), brick_a, bevel=0.016, segs=2)

    # Individual raised chamfered brick relief courses on front & sides!
    for row in range(6):
        ry = 0.16 + row * 0.118
        if row < 5:
            # Left & right pillars
            for sx in (-0.44, 0.44):
                col = brick_b if (row % 2 == 0) else brick_a
                b.add_box((sx + (0.02 if row % 2 else -0.02), ry, 0.195), (0.21, 0.088, 0.026), col, bevel=0.008, segs=1)
        else:
            # Header lintel bricks spanning across top of firebox
            for k in range(5):
                bx = -0.44 + k * 0.22
                col = brick_b if (k % 2 == 0) else brick_a
                b.add_box((bx, ry, 0.195), (0.19, 0.095, 0.028), col, bevel=0.008, segs=1)

    # Firebox contents: iron grate, crossed charred logs, warm glowing Lantern embers & 3 sculpted flames!
    b.add_box((0.0, 0.135, 0.02), (0.48, 0.032, 0.26), "WroughtIron", bevel=0.006, segs=1)
    for lx, lz, ry in [(-0.04, 0.01, 0.22), (0.05, 0.03, -0.28), (0.0, -0.03, 0.05)]:
        b.add_cyl((lx, 0.20, lz), 0.048, 0.044, 0.42, "bark", segs=10, rot=(0.08, ry, math.pi * 0.5))
    # Glowing ember bed + warm sculpted flame core (carrot_orange/pumpkin_orange) + glowing Lantern inner glow!
    b.add_sphere((0.0, 0.20, 0.02), (0.19, 0.058, 0.11), "pumpkin_orange", u=12, v=8)
    for fx, fy, fz, rh, rw, fcol in [
        (-0.085, 0.33, 0.01, 0.13, 0.056, "carrot_orange"),
        (0.01,   0.39, 0.02, 0.17, 0.072, "pumpkin_orange"),
        (0.095,  0.31, 0.03, 0.11, 0.048, "carrot_orange"),
        (0.005,  0.34, 0.045, 0.10, 0.044, "Lantern"),
        (-0.06,  0.29, 0.042, 0.07, 0.032, "Lantern"),
    ]:
        b.add_sphere((fx, fy, fz), (rw, rh, rw * 0.72), fcol, u=10, v=8)
    # Protective wrought-iron spark screen bars across front of opening
    b.add_box((0.0, 0.135, 0.19), (0.56, 0.024, 0.022), "WroughtIron", bevel=0.004, segs=1)
    for sx in (-0.25, 0.25):
        b.add_cyl((sx, 0.21, 0.19), 0.012, 0.012, 0.15, "WroughtIron", segs=8)
        b.add_sphere((sx, 0.295, 0.19), (0.022, 0.022, 0.022), "metal", u=8, v=6)

    # Chunky wooden mantel shelf (Y = 0.96m) with corbel brackets
    for sx in (-0.46, 0.46):
        b.add_box((sx, 0.88, 0.22), (0.09, 0.13, 0.09), "wood_trim", bevel=0.012, segs=2)
    b.add_box((0.0, 0.965, 0.02), (1.28, 0.082, 0.50), "wood_main", bevel=0.020, segs=3)
    b.add_box((0.0, 1.008, 0.02), (1.22, 0.024, 0.44), "wood_light", bevel=0.008, segs=2)

    # Mantelpiece storytelling decor (Y = 1.020m):
    # 1) Framed miniature cottage landscape painting centered
    b.add_box((0.0, 1.18, -0.06), (0.42, 0.31, 0.036), "wood_trim", rot=(-0.10, 0, 0), bevel=0.010, segs=2)
    b.add_box((0.0, 1.18, -0.042), (0.34, 0.23, 0.014), "fabric_alt", rot=(-0.10, 0, 0), bevel=0.003, segs=1)
    b.add_sphere((-0.07, 1.22, -0.032), (0.042, 0.042, 0.010), "wheat_gold", u=10, v=6)
    b.add_sphere((0.06, 1.13, -0.032), (0.11, 0.055, 0.012), "leaf", u=10, v=6)
    # 2) Pair of brass candlesticks w/ glowing Lantern candle tips on left
    for cx, ch in [(-0.44, 0.14), (-0.32, 0.10)]:
        b.add_cyl((cx, 1.032, 0.06), 0.044, 0.032, 0.024, "metal", segs=12)
        b.add_cyl((cx, 1.044 + ch * 0.5, 0.06), 0.024, 0.024, ch, "ivory", segs=12)
        b.add_sphere((cx, 1.052 + ch, 0.06), (0.014, 0.026, 0.014), "Lantern", u=8, v=6)
    # 3) Mini potted trailing plant + tiny ceramic vase on right
    b.add_potted_plant((0.44, 1.020, 0.04), pot_role="ceramic_a", scale=0.88, flower=True)
    for k in range(4):
        b.add_sphere((0.52 + k * 0.02, 1.08 - k * 0.06, 0.15 + k * 0.02), (0.028, 0.022, 0.026), "leaf", u=8, v=6)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_brick_fireplace_{color_key}.glb", obj)


# =============================================================================
# 2. ac_rattan_armchair_<color>.glb (sofa/feature <= 1.95 x 1.65 x 1.05m)
# =============================================================================
def build_rattan_armchair(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_RattanArmchair_{color_key}", theme)

    # Rocking armchair centered at X=-0.22, cozy round side ottoman + tall Lantern floor lamp at X=+0.52!
    cx = -0.22
    # Curved wooden rocking runners left & right
    for sx in (-0.34, 0.34):
        pts = [
            (cx + sx, 0.075, -0.42),
            (cx + sx, 0.032, -0.20),
            (cx + sx, 0.022, 0.02),
            (cx + sx, 0.038, 0.24),
            (cx + sx, 0.088, 0.44),
        ]
        b.add_tube(pts, 0.024, "wood_trim", segs=10)
        # Front & back vertical posts connecting runner to seat & curved armrest
        b.add_cyl((cx + sx, 0.34, 0.24), 0.024, 0.024, 0.56, "wood_main", segs=10)
        b.add_cyl((cx + sx, 0.36, -0.24), 0.024, 0.024, 0.62, "wood_main", segs=10)
        # Sculpted curved armrest
        arm_pts = [
            (cx + sx, 0.60, 0.30),
            (cx + sx, 0.62, 0.12),
            (cx + sx, 0.61, -0.10),
            (cx + sx, 0.63, -0.26),
        ]
        b.add_tube(arm_pts, 0.034, "wood_light", segs=10)

    # Woven rattan seat & tall rounded backrest frame
    b.add_box((cx, 0.32, 0.0), (0.68, 0.09, 0.62), "wicker", bevel=0.024, segs=3)
    b.add_box((cx, 0.64, -0.28), (0.68, 0.62, 0.09), "wicker", rot=(-0.14, 0, 0), bevel=0.026, segs=3)
    b.add_arch_crown((cx, 0.88, -0.32), 0.66, 0.14, 0.085, "wood_main", rot=(-0.14, 0, 0), segs=14)
    # Plump tufted seat cushion (Y top ~0.43m) & cozy back cushion + lumbar pillow
    b.add_cushion((cx, 0.395, 0.03), (0.61, 0.13, 0.56), "fabric_main", puff=0.044, segs=3)
    b.add_cushion((cx, 0.66, -0.19), (0.58, 0.42, 0.15), "fabric_main", rot=(-0.14, 0, 0), puff=0.048, segs=3)
    b.add_sphere((cx, 0.68, -0.115), (0.022, 0.022, 0.012), "fabric_accent", u=10, v=6)
    b.add_cushion((cx - 0.12, 0.53, -0.05), (0.28, 0.24, 0.11), "fabric_alt", rot=(-0.22, 0.25, 0.14), puff=0.038, segs=3)

    # Round woven side table / stool at X=+0.50, Z=+0.12 holding a knitting yarn basket!
    tx, tz = 0.50, 0.12
    for i in range(3):
        ang = i * 2.0 * math.pi / 3.0 + 0.3
        b.add_turned_leg(tx + math.cos(ang) * 0.16, tz + math.sin(ang) * 0.16, 0.44, 0.018, 0.024, "wood_trim", ferrule=True)
    b.add_cyl((tx, 0.455, tz), 0.23, 0.24, 0.046, "wood_light", segs=18)
    # Cozy yarn basket with 3 pastel yarn balls & knitting needles!
    b.add_cyl((tx, 0.545, tz), 0.13, 0.16, 0.135, "wicker", segs=14)
    for yx, yz, ycol in [(-0.045, 0.03, "fabric_accent"), (0.05, 0.02, "fabric_alt"), (0.0, -0.045, "blossom")]:
        b.add_sphere((tx + yx, 0.615, tz + yz), (0.055, 0.052, 0.055), ycol, u=12, v=8)
    for rot_n in [(0.35, 0.2, 0.55), (0.28, -0.3, -0.48)]:
        b.add_cyl((tx + 0.02, 0.67, tz), 0.007, 0.006, 0.28, "wood_trim", segs=6, rot=rot_n)

    # Tall warm cozy Lantern floor lamp standing behind right side (X=+0.54, Z=-0.28, H=1.42m)
    lx, lz = 0.54, -0.26
    b.add_cyl((lx, 0.022, lz), 0.17, 0.15, 0.044, "wood_trim", segs=16)
    b.add_cyl((lx, 0.60, lz), 0.024, 0.018, 1.12, "wood_main", segs=12)
    b.add_sphere((lx, 0.64, lz), (0.038, 0.038, 0.038), "metal", u=10, v=8)
    b.add_cyl((lx, 1.24, lz), 0.21, 0.135, 0.26, "Lantern", segs=16)
    b.add_cyl((lx, 1.375, lz), 0.138, 0.138, 0.018, "metal", segs=16)
    b.add_sphere((lx, 1.40, lz), (0.022, 0.022, 0.022), "metal", u=10, v=6)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_rattan_armchair_{color_key}.glb", obj)


# =============================================================================
# 3. ac_kitchen_island_<color>.glb (fridge/feature <= 1.72 x 1.75 x 1.25m)
# =============================================================================
def build_kitchen_island(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_KitchenIsland_{color_key}", theme)

    # Sturdy timber island carcass (1.56 x 0.78 x 0.78m) with lower slatted shelf + 3 front drawers
    for sx in (-0.70, 0.70):
        for sz in (-0.31, 0.31):
            b.add_box((sx, 0.38, sz), (0.085, 0.76, 0.085), "wood_trim", bevel=0.014, segs=2)

    # Lower slatted storage shelf (Y=0.18m)
    for k in range(5):
        sz = -0.24 + k * 0.12
        b.add_box((0.0, 0.175, sz), (1.36, 0.032, 0.095), "wood_main", bevel=0.008, segs=1)
    # Upper cabinet box & 3 beveled front drawers with brass cup pulls
    b.add_box((0.0, 0.56, 0.0), (1.42, 0.36, 0.66), "wood_main", bevel=0.016, segs=2)
    for sx in (-0.44, 0.0, 0.44):
        b.add_box((sx, 0.62, 0.332), (0.40, 0.17, 0.028), "wood_light", bevel=0.009, segs=2)
        b.add_box((sx, 0.62, 0.354), (0.11, 0.032, 0.024), "metal", bevel=0.008, segs=2)
    # Towel bar on right side with draped dish towel!
    b.add_cyl((0.77, 0.64, 0.0), 0.012, 0.012, 0.42, "metal", segs=10, rot=(math.pi * 0.5, 0, 0))
    b.add_cushion((0.775, 0.50, 0.0), (0.040, 0.28, 0.28), "fabric_alt", puff=0.014, segs=2)
    b.add_box((0.785, 0.40, 0.0), (0.032, 0.036, 0.27), "fabric_accent", bevel=0.006, segs=1)

    # Thick overhanging butcher-block countertop (Y = 0.78m)
    b.add_box((0.0, 0.775, 0.0), (1.60, 0.068, 0.80), "wood_light", bevel=0.020, segs=3)

    # Lower shelf props (Y = 0.192m): wicker produce basket w/ fruit + cast-iron pot + ceramic bowls
    b.add_wicker_basket((-0.38, 0.192, 0.0), size=(0.44, 0.17, 0.34))
    for fx, fz, fc in [(-0.44, 0.04, "fabric_accent"), (-0.34, -0.02, "wheat_gold"), (-0.30, 0.06, "leaf")]:
        b.add_sphere((fx, 0.37, fz), (0.052, 0.048, 0.052), fc, u=10, v=8)
    b.add_cyl((0.36, 0.26, 0.0), 0.13, 0.14, 0.13, "WroughtIron", segs=16)
    b.add_cyl((0.36, 0.33, 0.0), 0.145, 0.135, 0.026, "WroughtIron", segs=16)
    b.add_sphere((0.36, 0.358, 0.0), (0.022, 0.022, 0.022), "metal", u=8, v=6)

    # Countertop kitchen life (Y = 0.809m):
    # 1) Recessed sink & curved gooseneck brass faucet on left (X=-0.46)
    b.add_box((-0.46, 0.812, -0.04), (0.44, 0.024, 0.38), "ceramic_b", bevel=0.010, segs=2)
    b.add_box((-0.46, 0.818, -0.04), (0.36, 0.020, 0.30), "WellWater", bevel=0.006, segs=1)
    faucet = [(-0.46, 0.82, -0.25), (-0.46, 0.99, -0.25), (-0.46, 1.07, -0.20), (-0.46, 1.06, -0.12), (-0.46, 0.99, -0.09)]
    b.add_tube(faucet, 0.015, "metal", segs=10)
    # 2) Twin induction stove plate & enameled simmering stew pot on right (X=+0.44)
    b.add_box((0.44, 0.814, -0.04), (0.48, 0.018, 0.44), "WroughtIron", bevel=0.006, segs=1)
    for ox, oz in [(-0.10, -0.06), (0.11, 0.08)]:
        b.add_torus_ring((0.44 + ox, 0.825, -0.04 + oz), 0.085, 0.008, "fabric_accent", segs_u=18, segs_v=6)
    b.add_cyl((0.36, 0.895, -0.08), 0.115, 0.120, 0.145, "ceramic_a", segs=16)
    b.add_cyl((0.36, 0.975, -0.08), 0.124, 0.108, 0.028, "ceramic_a", segs=16)
    b.add_sphere((0.36, 1.005, -0.08), (0.022, 0.022, 0.022), "metal", u=10, v=8)
    # 3) Wooden cutting board + golden French baguette + spice jars in center (X=0.0)
    b.add_box((0.0, 0.822, 0.10), (0.34, 0.026, 0.24), "wood_trim", bevel=0.008, segs=2)
    b.add_sphere((-0.02, 0.862, 0.10), (0.135, 0.038, 0.048), "wicker", u=14, v=8, rot=(0, 0.22, 0))
    for jx, jc in [(-0.10, "ceramic_a"), (0.0, "fabric_accent"), (0.10, "ceramic_b")]:
        b.add_cyl((jx, 0.865, -0.22), 0.036, 0.036, 0.11, jc, segs=12)
        b.add_cyl((jx, 0.928, -0.22), 0.032, 0.032, 0.022, "wood_trim", segs=10)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_kitchen_island_{color_key}.glb", obj)


# =============================================================================
# 4. ac_bookcase_nook_<color>.glb (decor <= 1.30 x 1.75 x 0.60m)
# =============================================================================
def build_bookcase_nook(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_BookcaseNook_{color_key}", theme)

    # Tall arched 4-tier cottage bookcase (W=1.08m, H=1.68m, D=0.38m) + mini leaning wooden ladder on right!
    bx = -0.06
    b.add_box((bx, 0.06, 0.0), (1.06, 0.12, 0.38), "wood_trim", bevel=0.014, segs=2)
    b.add_box((bx, 0.82, -0.17), (1.04, 1.44, 0.036), "wood_trim", bevel=0.006, segs=1, shade=0.90)
    for sx in (-0.50, 0.50):
        b.add_box((bx + sx, 0.82, 0.0), (0.056, 1.44, 0.36), "wood_main", bevel=0.012, segs=2)
    # 5 horizontal shelves
    shelf_ys = [0.14, 0.48, 0.82, 1.16, 1.52]
    for sy in shelf_ys:
        b.add_box((bx, sy, 0.01), (1.02, 0.038, 0.35), "wood_light", bevel=0.009, segs=2)
    # Top overhanging crown + arched crest
    b.add_box((bx, 1.555, 0.01), (1.12, 0.056, 0.42), "wood_main", bevel=0.016, segs=2)
    b.add_arch_crown((bx, 1.57, 0.0), 0.78, 0.11, 0.065, "wood_main", segs=14)

    # Pack all 4 shelves with colorful varied-height books, bookends, globe & miniature decor!
    book_palette = ["book_a", "book_b", "fabric_accent", "fabric_alt", "ceramic_a", "blossom"]
    # Shelf 1 (bottom, Y=0.16): 2 wicker storage bins + tall art folios
    b.add_wicker_basket((bx - 0.28, 0.16, 0.02), size=(0.36, 0.22, 0.28))
    for k in range(7):
        col = book_palette[k % len(book_palette)]
        bh = 0.21 + (k % 3) * 0.032
        b.add_book((bx + 0.06 + k * 0.056, 0.16 + bh * 0.5, 0.02), (0.044, bh, 0.23), col)
    # Shelf 2 (Y=0.50): full row of leaning hardcovers + cute ceramic owl/bird figurine
    for k in range(11):
        col = book_palette[(k + 2) % len(book_palette)]
        bh = 0.19 + ((k * 7) % 4) * 0.025
        lean = -0.16 if k == 10 else 0.0
        b.add_book((bx - 0.42 + k * 0.058, 0.50 + bh * 0.5, 0.02), (0.044, bh, 0.22), col, rot=(0, 0, lean))
    b.add_sphere((bx + 0.34, 0.59, 0.04), (0.068, 0.088, 0.064), "ceramic_b", u=12, v=8)
    b.add_sphere((bx + 0.34, 0.67, 0.04), (0.052, 0.048, 0.050), "ceramic_b", u=10, v=8)
    b.add_sphere((bx + 0.34, 0.66, 0.092), (0.016, 0.012, 0.016), "wheat_gold", u=8, v=6)
    # Shelf 3 (Y=0.84): miniature brass globe + horizontal stacked books + upright row
    b.add_cyl((bx - 0.32, 0.855, 0.03), 0.064, 0.050, 0.028, "metal", segs=12)
    b.add_cyl((bx - 0.32, 0.90, 0.03), 0.012, 0.012, 0.08, "metal", segs=8)
    b.add_sphere((bx - 0.32, 0.99, 0.03), (0.092, 0.092, 0.092), "ceramic_a", u=14, v=10)
    b.add_torus_ring((bx - 0.32, 0.99, 0.03), 0.105, 0.009, "metal", segs_u=18, segs_v=6, rot=(0.35, 0, 1.57))
    b.add_book((bx - 0.04, 0.86, 0.02), (0.22, 0.042, 0.20), "book_a")
    b.add_book((bx - 0.03, 0.905, 0.02), (0.19, 0.038, 0.19), "book_b", rot=(0, 0.14, 0))
    for k in range(5):
        col = book_palette[(k + 4) % len(book_palette)]
        bh = 0.20 + (k % 3) * 0.028
        b.add_book((bx + 0.16 + k * 0.058, 0.84 + bh * 0.5, 0.02), (0.044, bh, 0.22), col)
    # Shelf 4 (top interior, Y=1.18): potted trailing pothos + cozy books + ceramic mug
    for k in range(8):
        col = book_palette[(k + 1) % len(book_palette)]
        bh = 0.20 + (k % 3) * 0.025
        b.add_book((bx - 0.42 + k * 0.056, 1.18 + bh * 0.5, 0.02), (0.044, bh, 0.21), col)
    b.add_potted_plant((bx + 0.28, 1.18, 0.03), pot_role="ceramic_a", scale=0.82, flower=True)

    # Cute miniature wooden step-ladder leaning on right side of bookcase (total W ~1.24m, D ~0.46m!)
    lx = 0.53
    for lz_off in (-0.11, 0.11):
        b.add_tube([(lx + 0.06, 0.02, 0.14 + lz_off * 0.4), (lx - 0.04, 1.12, -0.02 + lz_off * 0.4)], 0.018, "wood_main", segs=8)
    for step in range(4):
        t = (step + 0.8) / 4.2
        sy = 0.02 + t * 1.06
        sx = lx + 0.06 - t * 0.10
        sz = 0.14 - t * 0.16
        b.add_box((sx, sy, sz), (0.042, 0.024, 0.24), "wood_light", bevel=0.006, segs=1)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_bookcase_nook_{color_key}.glb", obj)


# =============================================================================
# 5. ac_clawfoot_tub_<color>.glb (feature <= 1.95 x 1.65 x 1.20m)
# =============================================================================
def build_clawfoot_tub(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ClawfootTub_{color_key}", theme)

    # Cozy woven bath mat on floor in front of tub (Z=+0.38)
    b.add_cushion((0.0, 0.016, 0.40), (0.76, 0.028, 0.38), "fabric_alt", puff=0.012, segs=2)
    b.add_box((0.0, 0.026, 0.40), (0.64, 0.014, 0.26), "fabric_main", bevel=0.005, segs=1)

    # 4 curved brass claw/ball feet seated solidly into the rounded tub underside (tz=-0.06)
    tz = -0.06
    for sx in (-0.50, 0.50):
        for sz in (-0.21, 0.21):
            b.add_sphere((sx, 0.048, tz + sz), (0.048, 0.046, 0.048), "metal", u=12, v=8)
            b.add_cyl((sx, 0.165, tz + sz), 0.030, 0.048, 0.21, "metal", segs=12)

    # Sculpted flat-topped oval soaking tub hull (layered tapered oval rings stopping cleanly at Y=0.55!)
    # Bottom rounded tub belly (Y=0.14..0.44, never poking above water!) + straight oval side wall ring
    b.add_sphere((0.0, 0.34, tz), (0.74, 0.20, 0.37), "ceramic_a", u=28, v=12)
    b.add_torus_ring((0.0, 0.44, tz), 0.50, 0.115, "ceramic_a", segs_u=32, segs_v=12, scale_xz=(1.42, 0.72))
    b.add_torus_ring((0.0, 0.53, tz), 0.52, 0.082, "ceramic_a", segs_u=32, segs_v=10, scale_xz=(1.41, 0.72))
    # Rolled smooth ivory top lip ring (Y=0.61)
    b.add_torus_ring((0.0, 0.61, tz), 0.54, 0.056, "ceramic_b", segs_u=32, segs_v=12, scale_xz=(1.40, 0.72))
    # Clear sparkling WellWater pool sitting cleanly ABOVE the hull floor (Y=0.568..0.595) with zero clipping!
    b.add_sphere((0.0, 0.578, tz), (0.71, 0.022, 0.35), "WellWater", u=24, v=8)
    # Cute glossy bath foam bubble clusters floating on water surface!
    for bx, bz, br in [(-0.42, -0.06, 0.072), (-0.34, 0.08, 0.060), (-0.48, 0.06, 0.052),
                       (0.38, -0.08, 0.068), (0.45, 0.05, 0.058), (0.28, 0.10, 0.050),
                       (-0.18, -0.14, 0.055), (0.16, 0.14, 0.048)]:
        b.add_sphere((bx, 0.608, tz + bz), (br, br * 0.72, br), "ivory", u=12, v=8)

    # Tall brass standpipe faucet & curved vintage shower head at right end (X=+0.74)
    b.add_cyl((0.76, 0.44, tz), 0.022, 0.018, 0.84, "metal", segs=12)
    b.add_cyl((0.76, 0.025, tz), 0.075, 0.060, 0.05, "metal", segs=12)
    spout = [(0.76, 0.76, tz), (0.72, 0.84, tz), (0.62, 0.84, tz), (0.58, 0.78, tz)]
    b.add_tube(spout, 0.018, "metal", segs=10)
    b.add_cyl((0.58, 0.755, tz), 0.044, 0.020, 0.04, "metal", segs=12)
    # Hot & cold cross knobs
    for kz in (-0.08, 0.08):
        b.add_cyl((0.74, 0.72, tz + kz), 0.014, 0.014, 0.045, "metal", segs=8, rot=(0, 0, math.pi * 0.5))
        b.add_sphere((0.72, 0.72, tz + kz), (0.022, 0.022, 0.022), "ceramic_b", u=8, v=6)

    # Wooden bath tray caddy bridging across center of tub (Y=0.66m) holding rubber duck, candle & soap!
    b.add_box((0.0, 0.665, tz), (0.28, 0.028, 0.84), "wood_light", bevel=0.008, segs=2)
    # 1) Adorable miniature yellow rubber ducky!
    b.add_sphere((0.0, 0.712, tz - 0.12), (0.052, 0.040, 0.062), "wheat_gold", u=12, v=8)
    b.add_sphere((0.0, 0.758, tz - 0.08), (0.036, 0.034, 0.036), "wheat_gold", u=10, v=8)
    b.add_sphere((0.0, 0.755, tz - 0.042), (0.016, 0.010, 0.018), "carrot_orange", u=8, v=6)
    # 2) Glowing aromatherapy candle (Lantern) + pastel soap bar + sea sponge
    b.add_cyl((-0.02, 0.725, tz + 0.14), 0.038, 0.038, 0.095, "blossom", segs=12)
    b.add_sphere((-0.02, 0.785, tz + 0.14), (0.015, 0.026, 0.015), "Lantern", u=8, v=6)
    b.add_box((0.04, 0.695, tz + 0.02), (0.085, 0.032, 0.058), "fabric_accent", bevel=0.010, segs=2)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_clawfoot_tub_{color_key}.glb", obj)


# =============================================================================
# 6. ac_garden_swing_bench_<color>.glb (feature/yard <= 1.95 x 1.65 x 1.20m)
# =============================================================================
def build_garden_swing_bench(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_GardenSwingBench_{color_key}", theme)

    # Sturdy chunky timber A-frame stand (W=1.82m, H=1.58m, D=0.98m)
    for sx in (-0.80, 0.80):
        # Front & back angled A-legs meeting at Y=1.48m
        b.add_tube([(sx, 0.02, -0.44), (sx, 1.48, 0.0)], [0.048, 0.044], "wood_main", segs=10)
        b.add_tube([(sx, 0.02, 0.44), (sx, 1.48, 0.0)], [0.048, 0.044], "wood_main", segs=10)
        # Side horizontal tie brace + foot pads
        b.add_box((sx, 0.34, 0.0), (0.065, 0.068, 0.72), "wood_trim", bevel=0.012, segs=2)
        for sz in (-0.44, 0.44):
            b.add_cyl((sx, 0.025, sz), 0.068, 0.056, 0.05, "wood_trim", segs=10)
        # Diagonal knee bracket up to crossbeam
        inward = 0.22 if sx < 0 else -0.22
        b.add_tube([(sx, 1.18, 0.0), (sx + inward, 1.46, 0.0)], 0.028, "wood_trim", segs=8)

    # Top thick overhanging timber crossbeam with decorative brass finial caps
    b.add_box((0.0, 1.50, 0.0), (1.84, 0.11, 0.12), "wood_main", bevel=0.022, segs=3)
    for sx in (-0.92, 0.92):
        b.add_sphere((sx, 1.50, 0.0), (0.052, 0.064, 0.064), "metal", u=12, v=8)
    # Cute mini scalloped wooden canopy trim along top crossbeam
    b.add_box((0.0, 1.57, 0.0), (1.62, 0.042, 0.24), "wood_light", bevel=0.014, segs=2)

    # Heavy brass hanging rings & twin V-chains suspending the 2-seater bench!
    for sx in (-0.56, 0.56):
        b.add_torus_ring((sx, 1.43, 0.0), 0.036, 0.012, "metal", segs_u=14, segs_v=6, rot=(0, 0, math.pi * 0.5))
        # Upper chain down to split point, then V-chains to front & back armrests
        b.add_tube([(sx, 1.42, 0.0), (sx, 0.86, 0.0)], 0.014, "metal", segs=8)
        b.add_tube([(sx, 0.86, 0.0), (sx, 0.54, 0.20)], 0.012, "metal", segs=8)
        b.add_tube([(sx, 0.86, 0.0), (sx, 0.56, -0.20)], 0.012, "metal", segs=8)

    # Suspended slatted wooden 2-seater bench (seat Y ~0.42m, width 1.18m)
    b.add_box((0.0, 0.37, 0.02), (1.16, 0.075, 0.50), "wood_light", bevel=0.018, segs=2)
    b.add_box((0.0, 0.66, -0.22), (1.16, 0.44, 0.065), "wood_light", rot=(-0.14, 0, 0), bevel=0.016, segs=2)
    for sx in (-0.56, 0.56):
        b.add_box((sx, 0.52, 0.0), (0.075, 0.068, 0.48), "wood_main", bevel=0.016, segs=2)
        b.add_cyl((sx, 0.44, 0.18), 0.022, 0.022, 0.16, "wood_trim", segs=8)
    # Quilted bench pad + 2 cozy throw pillows
    b.add_cushion((0.0, 0.435, 0.03), (1.06, 0.088, 0.45), "fabric_alt", puff=0.032, segs=3)
    b.add_cushion((-0.34, 0.57, -0.07), (0.28, 0.24, 0.11), "fabric_main", rot=(-0.22, 0.24, 0.12), puff=0.038, segs=3)
    b.add_cushion((0.34, 0.56, -0.06), (0.26, 0.23, 0.11), "fabric_accent", rot=(-0.20, -0.26, -0.10), puff=0.036, segs=3)

    # Charming little wildflower tufts tucked around the outer foot bases!
    for fx, fz, fc in [(-0.84, 0.46, "blossom"), (0.84, 0.46, "fabric_accent")]:
        b.add_sphere((fx, 0.055, fz), (0.095, 0.065, 0.095), "leaf", u=10, v=8)
        b.add_flower((fx, 0.118, fz + 0.02), fc, scale=0.88)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_garden_swing_bench_{color_key}.glb", obj)


W_BUILDERS = [
    ("ac_brick_fireplace", "暖砖壁炉与壁炉台", "decor", build_brick_fireplace),
    ("ac_rattan_armchair", "藤编摇椅与落地灯角", "sofa", build_rattan_armchair),
    ("ac_kitchen_island", "手作料理中岛台", "fridge", build_kitchen_island),
    ("ac_bookcase_nook", "满载拱顶书墙与梯子", "decor", build_bookcase_nook),
    ("ac_clawfoot_tub", "复古猫脚浴缸与泡澡篮", "feature", build_clawfoot_tub),
    ("ac_garden_swing_bench", "庭院双人秋千长椅架", "feature", build_garden_swing_bench),
]


def main():
    print("=== Building W-Group ACNH Specialty Furniture (6 x 4 = 24 GLBs) ===")
    total = 0
    for base, cn, zone, fn in W_BUILDERS:
        for ckey, theme in COLORWAYS.items():
            w, h, d, miny, tris, mats = fn(ckey, theme)
            total += 1
            if ckey == "natural":
                print(f"[Built W] {base:24s} (x4) | zone={zone:7s} | XYZ=({w:.3f}x{h:.3f}x{d:.3f})m | tris={tris:4d} | mats={','.join(mats)}")
    print(f"=== Done W-Group: {total} GLBs ===")


if __name__ == "__main__":
    main()

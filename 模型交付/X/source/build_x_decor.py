"""
X-Group: Animal-Crossing-Inspired Indoor & Garden Decorations Series (同类四色 · 32 GLBs)
8 beloved ACNH-style tabletop, floor & garden ornaments x 4 colorways (natural/ivory/walnut/sky):
  1. ac_decor_gramophone_<color>.glb      Antique phonograph w/ sculpted brass horn, vinyl & sleeve
  2. ac_decor_terrarium_<color>.glb       Faceted brass-and-glass succulent terrarium w/ toadstool
  3. ac_decor_potted_monstera_<color>.glb Broadleaf floor monstera in ribbed planter on wood stand
  4. ac_decor_birdbath_<color>.glb        Carved pedestal birdbath w/ WellWater, petals & perched bird
  5. ac_decor_garden_wagon_<color>.glb    Spoked-wheel wooden garden wagon brimming w/ 3D flowers
  6. ac_decor_picnic_basket_<color>.glb   Dual-lid wicker picnic hamper on gingham mat w/ baguette & fruit
  7. ac_decor_star_clock_<color>.glb      Cottage house mantel pendulum clock w/ ivory dial & brass hands
  8. ac_decor_paper_lantern_<color>.glb   Wooden lattice paper floor lantern w/ glowing Lantern core

Outputs:
  模型交付/X/ac_decor_<piece>_<color>.glb
"""

import math
import os
import sys
import bpy

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
COMMON_DIR = os.path.join(PROJECT_ROOT, "模型交付", "common")
V_SRC_DIR = os.path.join(PROJECT_ROOT, "模型交付", "V", "source")
W_SRC_DIR = os.path.join(PROJECT_ROOT, "模型交付", "W", "source")
OUT_DIR = os.path.join(PROJECT_ROOT, "模型交付", "X")
os.makedirs(OUT_DIR, exist_ok=True)
sys.path.insert(0, COMMON_DIR)
sys.path.insert(0, V_SRC_DIR)
sys.path.insert(0, W_SRC_DIR)

import valley_kit as vk
from build_v_acnh_series import COLORWAYS, CozyBuilder
from build_w_furniture import export_glb


# =============================================================================
# 1. ac_decor_gramophone_<color>.glb (~0.56 x 0.72 x 0.44m)
# =============================================================================
def build_decor_gramophone(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_DecorGramophone_{color_key}", theme)

    # Stepped beveled wooden gramophone cabinet box (W=0.38, H=0.22, D=0.38m)
    b.add_box((0.0, 0.025, 0.0), (0.40, 0.050, 0.40), "wood_trim", bevel=0.012, segs=2)
    b.add_box((0.0, 0.13, 0.0), (0.35, 0.18, 0.35), "wood_main", bevel=0.014, segs=2)
    b.add_box((0.0, 0.225, 0.0), (0.39, 0.036, 0.39), "wood_light", bevel=0.010, segs=2)
    # Decorative front wooden trim plaque + brass emblem
    b.add_box((0.0, 0.13, 0.178), (0.24, 0.10, 0.016), "wood_light", bevel=0.006, segs=1)
    b.add_knob((0.0, 0.13, 0.192), r=0.016)
    # Hand crank on right side
    b.add_tube([(0.175, 0.13, 0.0), (0.23, 0.13, 0.0), (0.24, 0.18, 0.03), (0.28, 0.18, 0.03)], 0.009, "metal", segs=8)
    b.add_cyl((0.285, 0.18, 0.03), 0.014, 0.014, 0.042, "wood_trim", segs=10, rot=(0, 0, math.pi * 0.5))

    # Vinyl record platter + colorful center label + tonearm
    b.add_cyl((0.0, 0.252, 0.0), 0.155, 0.155, 0.018, "WroughtIron", segs=24)
    b.add_cyl((0.0, 0.264, 0.0), 0.054, 0.054, 0.008, "fabric_accent", segs=16)
    b.add_cyl((0.0, 0.275, 0.0), 0.010, 0.008, 0.024, "metal", segs=10)
    # Tonearm & soundbox resting on vinyl
    b.add_tube([(0.0, 0.25, -0.15), (0.11, 0.32, -0.10), (0.10, 0.29, 0.04)], 0.011, "metal", segs=8)
    b.add_cyl((0.10, 0.282, 0.05), 0.024, 0.024, 0.016, "metal", segs=12, rot=(math.pi * 0.5, 0, 0.3))

    # Graceful S-curved solid double-walled acoustic horn rising from rear-center and flaring proudly toward +Z!
    neck_pts = [
        (0.0, 0.25, -0.15),
        (0.0, 0.38, -0.18),
        (0.0, 0.50, -0.11),
        (0.0, 0.535, -0.03),
    ]
    b.add_tube(neck_pts, [0.022, 0.030, 0.048, 0.064], "metal", segs=16, cap=True)
    # Solid closed bell funnel (outer cone + slightly inset inner concave brass throat, zero backface-culling holes!)
    b.add_cyl((0.0, 0.555, 0.055), 0.056, 0.188, 0.185, "metal", segs=20, rot=(math.pi * 0.45, 0, 0))
    # Subtle darker acoustic throat center disc recessed inside the bell mouth
    b.add_cyl((0.0, 0.548, 0.085), 0.058, 0.058, 0.016, "wood_trim", segs=16, rot=(math.pi * 0.45, 0, 0))
    # Rolled brass rim lip around horn opening
    b.add_torus_ring((0.0, 0.568, 0.142), 0.188, 0.018, "metal", segs_u=24, segs_v=8, rot=(math.pi * 0.45, 0, 0))

    # Leaning vinyl record sleeve resting beside left of cabinet!
    b.add_box((-0.25, 0.14, 0.02), (0.024, 0.27, 0.27), "ceramic_a", rot=(0, 0.08, -0.14), bevel=0.005, segs=1)
    b.add_sphere((-0.238, 0.14, 0.02), (0.010, 0.085, 0.085), "fabric_accent", u=10, v=8)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_decor_gramophone_{color_key}.glb", obj)


# =============================================================================
# 2. ac_decor_terrarium_<color>.glb (~0.40 x 0.46 x 0.40m)
# =============================================================================
def build_decor_terrarium(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_DecorTerrarium_{color_key}", theme)

    # Chunky turned wooden round display coaster (R=0.20m)
    b.add_cyl((0.0, 0.024, 0.0), 0.20, 0.19, 0.048, "wood_main", segs=20)
    b.add_cyl((0.0, 0.050, 0.0), 0.175, 0.175, 0.012, "wood_light", segs=20)

    # Layered soil, pebbles & moss floor inside terrarium (Y=0.06..0.14m)
    b.add_cyl((0.0, 0.075, 0.0), 0.158, 0.165, 0.042, "stone_mid", segs=6)
    b.add_cyl((0.0, 0.112, 0.0), 0.162, 0.156, 0.036, "soil_dry_dark", segs=6)
    # Lush moss mounds & smooth river pebbles
    for mx, mz, mr in [(-0.06, 0.03, 0.065), (0.05, -0.04, 0.072), (0.02, 0.06, 0.055)]:
        b.add_sphere((mx, 0.132, mz), (mr, 0.032, mr), "leaf", u=10, v=8)
    for px, pz, pr in [(-0.08, -0.05, 0.028), (0.08, 0.05, 0.024), (-0.01, -0.08, 0.022)]:
        b.add_sphere((px, 0.135, pz), (pr * 1.2, pr * 0.7, pr), "stone", u=8, v=6)

    # Plump succulent rosettes & cute red/accent toadstool mushroom inside!
    # Main succulent center-left
    sx, sy, sz = -0.04, 0.155, 0.01
    for ring_k, (r_off, y_off, ps) in enumerate([(0.052, 0.0, 0.038), (0.030, 0.024, 0.030)]):
        cnt = 6 if ring_k == 0 else 5
        for i in range(cnt):
            ang = 2.0 * math.pi * i / cnt + ring_k * 0.4
            b.add_sphere((sx + math.cos(ang) * r_off, sy + y_off, sz + math.sin(ang) * r_off), (ps, ps * 0.55, ps), "ceramic_a", u=8, v=6)
    b.add_sphere((sx, sy + 0.042, sz), (0.022, 0.022, 0.022), "blossom", u=8, v=6)
    # Mini toadstool mushroom on right
    b.add_cyl((0.07, 0.175, -0.01), 0.018, 0.014, 0.068, "ivory", segs=10)
    b.add_sphere((0.07, 0.215, -0.01), (0.048, 0.032, 0.048), "fabric_accent", u=12, v=8)
    for d_ang in (0.4, 2.2, 4.1):
        b.add_sphere((0.07 + math.cos(d_ang) * 0.028, 0.232, -0.01 + math.sin(d_ang) * 0.028), (0.010, 0.008, 0.010), "ivory", u=6, v=6)
    # Tiny flowering sprig at back
    b.add_tube([(0.01, 0.13, -0.06), (0.02, 0.26, -0.05)], 0.008, "leaf", segs=6)
    b.add_flower((0.02, 0.27, -0.05), "blossom", scale=0.85)

    # Hexagonal faceted geometric glass shell (GreenhousePane) + crisp brass wire struts + top hanging ring!
    b.add_cyl((0.0, 0.18, 0.0), 0.175, 0.195, 0.22, "GreenhousePane", segs=6, smooth=False)
    b.add_cyl((0.0, 0.35, 0.0), 0.195, 0.032, 0.12, "GreenhousePane", segs=6, smooth=False)
    # Brass geometric edges (bottom hex, mid hex, vertical ribs, pyramid ribs)
    r_bot, r_mid, r_top = 0.178, 0.198, 0.035
    y_bot, y_mid, y_top = 0.068, 0.292, 0.412
    bot_pts = [(math.cos(i * math.pi / 3.0) * r_bot, y_bot, math.sin(i * math.pi / 3.0) * r_bot) for i in range(6)]
    mid_pts = [(math.cos(i * math.pi / 3.0) * r_mid, y_mid, math.sin(i * math.pi / 3.0) * r_mid) for i in range(6)]
    top_pt = (0.0, y_top, 0.0)
    for i in range(6):
        ni = (i + 1) % 6
        b.add_tube([bot_pts[i], bot_pts[ni]], 0.008, "metal", segs=6)
        b.add_tube([mid_pts[i], mid_pts[ni]], 0.008, "metal", segs=6)
        b.add_tube([bot_pts[i], mid_pts[i]], 0.008, "metal", segs=6)
        b.add_tube([mid_pts[i], top_pt], 0.008, "metal", segs=6)
    b.add_torus_ring((0.0, 0.442, 0.0), 0.028, 0.008, "metal", segs_u=14, segs_v=6, rot=(math.pi * 0.5, 0, 0))

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_decor_terrarium_{color_key}.glb", obj)


# =============================================================================
# 3. ac_decor_potted_monstera_<color>.glb (~0.66 x 1.08 x 0.66m)
# =============================================================================
def build_decor_potted_monstera(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_DecorMonstera_{color_key}", theme)

    # Mid-century crossed wooden 4-leg plant stand (H=0.36m)
    for i in range(4):
        ang = i * math.pi * 0.5 + math.pi * 0.25
        lx, lz = math.cos(ang) * 0.20, math.sin(ang) * 0.20
        b.add_turned_leg(lx, lz, 0.36, 0.018, 0.022, "wood_main", ferrule=True)
    b.add_box((0.0, 0.14, 0.0), (0.40, 0.034, 0.038), "wood_trim", rot=(0, math.pi * 0.25, 0), bevel=0.008, segs=1)
    b.add_box((0.0, 0.14, 0.0), (0.40, 0.034, 0.038), "wood_trim", rot=(0, -math.pi * 0.25, 0), bevel=0.008, segs=1)

    # Chunky ceramic ribbed floor planter pot resting on stand (Y=0.16..0.52m)
    b.add_cyl((0.0, 0.33, 0.0), 0.145, 0.190, 0.34, "ceramic_a", segs=18)
    b.add_torus_ring((0.0, 0.50, 0.0), 0.192, 0.024, "ceramic_b", segs_u=20, segs_v=8)
    b.add_torus_ring((0.0, 0.36, 0.0), 0.174, 0.016, "ceramic_b", segs_u=20, segs_v=6)
    b.add_cyl((0.0, 0.49, 0.0), 0.168, 0.168, 0.032, "soil_dry_dark", segs=16)

    # 7 arching lush broadleaf tropical monstera stems & sculpted heart-fan leaves!
    leaf_specs = [
        (0.0,   0.98, 0.18, 0.22, 0.16, 0.42, 0.0),
        (1.05,  0.94, 0.22, 0.24, 0.15, 0.48, 0.0),
        (2.10,  1.02, 0.20, 0.21, 0.16, 0.36, 0.0),
        (3.15,  0.90, 0.24, 0.25, 0.15, 0.52, 0.0),
        (4.20,  0.96, 0.21, 0.22, 0.16, 0.44, 0.0),
        (5.25,  0.86, 0.25, 0.24, 0.14, 0.56, 0.0),
        (0.55,  0.76, 0.24, 0.20, 0.12, 0.62, 0.0),
    ]
    for yaw, top_y, reach, lw, ld, tilt, _ in leaf_specs:
        ca, sa = math.cos(yaw), math.sin(yaw)
        p0 = (ca * 0.03, 0.49, sa * 0.03)
        p1 = (ca * (reach * 0.55), 0.49 + (top_y - 0.49) * 0.68, sa * (reach * 0.55))
        p2 = (ca * reach, top_y, sa * reach)
        b.add_tube([p0, p1, p2], [0.015, 0.012, 0.009], "leaf", segs=8, shade=0.86)
        # Sculpted heart-shaped layered leaf lobes at tip
        tip_x, tip_y, tip_z = ca * (reach + 0.07), top_y - 0.02, sa * (reach + 0.07)
        b.add_sphere((tip_x, tip_y, tip_z), (lw * 0.68, 0.022, ld * 0.78), "leaf", u=12, v=6, rot=(tilt, yaw, 0))
        # Flanking side lobes creating iconic split-leaf monstera silhouette!
        side_x, side_z = -sa, ca
        for s in (-1, 1):
            b.add_sphere(
                (tip_x + side_x * lw * 0.38 * s - ca * 0.03, tip_y + 0.01, tip_z + side_z * lw * 0.38 * s - sa * 0.03),
                (lw * 0.42, 0.019, ld * 0.55), "leaf", u=10, v=6, rot=(tilt * 0.85, yaw + s * 0.45, 0), shade=1.05,
            )

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_decor_potted_monstera_{color_key}.glb", obj)


# =============================================================================
# 4. ac_decor_birdbath_<color>.glb (~0.62 x 0.84 x 0.62m)
# =============================================================================
def build_decor_birdbath(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_DecorBirdbath_{color_key}", theme)

    # Stone/terracotta tint harmonized to each colorway
    stone_col = {"natural": "stone", "ivory": "wood_light", "walnut": "stone_mid", "sky": "ceramic_b"}[color_key]
    trim_col = {"natural": "stone_mid", "ivory": "wood_trim", "walnut": "stone_dark", "sky": "wood_main"}[color_key]

    # Stepped octagonal pedestal base + fluted baluster column + capital ring
    b.add_cyl((0.0, 0.04, 0.0), 0.24, 0.22, 0.08, trim_col, segs=12)
    b.add_cyl((0.0, 0.11, 0.0), 0.18, 0.14, 0.07, stone_col, segs=12)
    b.add_cyl((0.0, 0.38, 0.0), 0.095, 0.082, 0.48, stone_col, segs=14)
    b.add_sphere((0.0, 0.30, 0.0), (0.122, 0.068, 0.122), trim_col, u=14, v=8)
    b.add_torus_ring((0.0, 0.60, 0.0), 0.115, 0.022, trim_col, segs_u=16, segs_v=8)

    # Wide scalloped birdbath bowl (R=0.31m, Y=0.64..0.75m)
    b.add_cyl((0.0, 0.665, 0.0), 0.14, 0.30, 0.11, stone_col, segs=20)
    b.add_torus_ring((0.0, 0.72, 0.0), 0.285, 0.034, stone_col, segs_u=24, segs_v=10)
    # Sparkling WellWater pool & floating pastel flower petals
    b.add_cyl((0.0, 0.715, 0.0), 0.26, 0.26, 0.022, "WellWater", segs=20)
    b.add_flower((-0.09, 0.732, 0.05), "blossom", scale=0.72)
    b.add_flower((0.08, 0.732, -0.07), "fabric_main", scale=0.62)

    # Adorable chubby songbird perched cheerfully on the right rim (facing inward to drink!)
    bx, by, bz = 0.27, 0.79, 0.04
    b.add_sphere((bx, by, bz), (0.056, 0.048, 0.064), "fabric_accent", u=12, v=8, rot=(0, -1.35, 0.12))
    b.add_sphere((bx - 0.032, by + 0.048, bz - 0.012), (0.040, 0.038, 0.040), "fabric_accent", u=12, v=8)
    # Cute belly patch, wings, tiny tail & golden beak!
    b.add_sphere((bx - 0.018, by - 0.010, bz), (0.044, 0.035, 0.046), "ivory", u=10, v=6)
    b.add_cyl((bx - 0.072, by + 0.046, bz - 0.015), 0.014, 0.002, 0.034, "wheat_gold", segs=8, rot=(0, 0, math.pi * 0.5))
    b.add_box((bx + 0.058, by + 0.015, bz + 0.015), (0.068, 0.018, 0.034), "fabric_alt", rot=(0, -0.2, 0.35), bevel=0.005, segs=1)
    for ey in (-0.018, 0.018):
        b.add_sphere((bx - 0.058, by + 0.056, bz - 0.012 + ey), (0.008, 0.008, 0.008), "WroughtIron", u=6, v=6)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_decor_birdbath_{color_key}.glb", obj)


# =============================================================================
# 5. ac_decor_garden_wagon_<color>.glb (~1.06 x 0.68 x 0.66m)
# =============================================================================
def build_decor_garden_wagon(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_DecorGardenWagon_{color_key}", theme)

    # 4 spoked wooden/iron wheels (R=0.145m)
    for wx in (-0.28, 0.28):
        b.add_cyl((wx, 0.145, 0.0), 0.018, 0.018, 0.60, "WroughtIron", segs=10, rot=(math.pi * 0.5, 0, 0))
        for wz in (-0.285, 0.285):
            b.add_torus_ring((wx, 0.145, wz), 0.130, 0.022, "wood_trim", segs_u=18, segs_v=8, rot=(math.pi * 0.5, 0, 0))
            b.add_cyl((wx, 0.145, wz), 0.032, 0.032, 0.044, "metal", segs=10, rot=(math.pi * 0.5, 0, 0))
            for sp in range(4):
                ang = sp * math.pi * 0.25
                b.add_cyl((wx, 0.145, wz), 0.009, 0.009, 0.25, "wood_main", segs=6, rot=(0, 0, ang))

    # Slatted wooden wagon bed & flared side rails (W=0.78, H=0.24, D=0.48m)
    b.add_box((0.0, 0.22, 0.0), (0.78, 0.048, 0.48), "wood_main", bevel=0.012, segs=2)
    for sz in (-0.24, 0.24):
        b.add_box((0.0, 0.34, sz), (0.80, 0.068, 0.036), "wood_light", bevel=0.010, segs=2)
        b.add_box((0.0, 0.43, sz), (0.82, 0.062, 0.036), "wood_main", bevel=0.010, segs=2)
    for sx in (-0.39, 0.39):
        b.add_box((sx, 0.35, 0.0), (0.040, 0.24, 0.48), "wood_light", bevel=0.010, segs=2)
        for sz in (-0.23, 0.23):
            b.add_cyl((sx, 0.34, sz), 0.022, 0.022, 0.26, "wood_trim", segs=8)

    # Curved wooden pull handle projecting to right (+X)
    b.add_tube([(0.39, 0.26, -0.09), (0.58, 0.34, -0.05), (0.68, 0.46, 0.0)], 0.014, "wood_trim", segs=8)
    b.add_tube([(0.39, 0.26, 0.09), (0.58, 0.34, 0.05), (0.68, 0.46, 0.0)], 0.014, "wood_trim", segs=8)
    b.add_cyl((0.68, 0.46, 0.0), 0.018, 0.018, 0.22, "wood_main", segs=10, rot=(math.pi * 0.5, 0, 0))

    # Soil bed brimming with lush 3-tier flower clusters (hydrangeas, daisies, tulip bulbs & greenery)!
    b.add_box((0.0, 0.37, 0.0), (0.72, 0.14, 0.40), "soil_dry_dark", bevel=0.020, segs=2)
    # Lush foliage base puffs
    for fx, fz, fr in [(-0.24, 0.06, 0.14), (-0.08, -0.08, 0.15), (0.08, 0.07, 0.15), (0.24, -0.05, 0.14), (0.0, 0.0, 0.16)]:
        b.add_sphere((fx, 0.47, fz), (fr, fr * 0.72, fr * 0.85), "leaf", u=10, v=8)
    # Vibrant flower domes & 5-petal blooms!
    bloom_spots = [
        (-0.24, 0.56, 0.08, "blossom", 1.25),
        (-0.20, 0.59, -0.07, "fabric_accent", 1.15),
        (-0.04, 0.62, 0.02, "ceramic_a", 1.35),
        (0.06, 0.58, 0.12, "fabric_main", 1.10),
        (0.14, 0.61, -0.06, "blossom", 1.25),
        (0.25, 0.55, 0.05, "fabric_accent", 1.15),
        (0.02, 0.56, -0.12, "wheat_gold", 1.05),
    ]
    for fx, fy, fz, fcol, fsc in bloom_spots:
        b.add_flower((fx, fy, fz), fcol, scale=fsc)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_decor_garden_wagon_{color_key}.glb", obj)


# =============================================================================
# 6. ac_decor_picnic_basket_<color>.glb (~0.78 x 0.40 x 0.62m)
# =============================================================================
def build_decor_picnic_basket(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_DecorPicnicBasket_{color_key}", theme)

    # Folded layered gingham-style picnic blanket mat beneath basket
    b.add_cushion((0.0, 0.015, 0.0), (0.76, 0.024, 0.60), "fabric_main", puff=0.010, segs=2)
    # Crossed stripe bands on blanket (raised slightly by 0.004m to avoid Z-fighting)
    for sx in (-0.22, 0.0, 0.22):
        b.add_box((sx, 0.026, 0.0), (0.075, 0.008, 0.56), "fabric_alt", bevel=0.002, segs=1)
    for sz in (-0.16, 0.16):
        b.add_box((0.0, 0.028, sz), (0.72, 0.008, 0.065), "fabric_accent", bevel=0.002, segs=1)

    # Classic dual-lid rounded wicker picnic hamper (centered slightly left-back)
    bx, bz = -0.08, -0.04
    b.add_box((bx, 0.145, bz), (0.44, 0.23, 0.30), "wicker", bevel=0.036, segs=3)
    b.add_box((bx, 0.245, bz), (0.46, 0.036, 0.32), "wicker", bevel=0.012, segs=2, shade=0.90)
    # Leather/fabric straps & brass buckles across front
    for sx in (-0.13, 0.13):
        b.add_box((bx + sx, 0.15, bz), (0.038, 0.24, 0.315), "wood_trim", bevel=0.006, segs=1)
        b.add_box((bx + sx, 0.19, bz + 0.16), (0.046, 0.042, 0.016), "metal", bevel=0.004, segs=1)
    # Left lid closed + right lid slightly propped open revealing picnic treats!
    b.add_box((bx - 0.105, 0.275, bz), (0.21, 0.034, 0.30), "wicker", bevel=0.012, segs=2)
    b.add_box((bx + 0.12, 0.31, bz - 0.04), (0.20, 0.034, 0.29), "wicker", rot=(0.0, 0.0, -0.34), bevel=0.012, segs=2)
    # Curved arched wicker carrying handle spanning over top
    handle = [(bx, 0.24, bz - 0.155), (bx, 0.36, bz - 0.12), (bx, 0.41, bz), (bx, 0.36, bz + 0.12), (bx, 0.24, bz + 0.155)]
    b.add_tube(handle, 0.018, "wood_main", segs=10)

    # Tasty treats peeking out of open right half + mugs & apple on blanket!
    b.add_sphere((bx + 0.10, 0.31, bz + 0.02), (0.042, 0.038, 0.145), "wood_light", u=12, v=8, rot=(0.45, 0.25, -0.3))
    b.add_sphere((bx + 0.04, 0.26, bz + 0.06), (0.042, 0.040, 0.042), "tomato_red", u=10, v=8)
    # On blanket front-right: jar of jam + 2 enamel mugs + berry apple
    b.add_cyl((0.24, 0.085, 0.02), 0.044, 0.044, 0.11, "fabric_accent", segs=12)
    b.add_cyl((0.24, 0.145, 0.02), 0.040, 0.040, 0.022, "fabric_main", segs=12)
    b.add_mug((0.22, 0.030, 0.16), role="ceramic_a", scale=0.92, yaw=0.4)
    b.add_mug((0.10, 0.030, 0.20), role="ceramic_b", scale=0.92, yaw=-0.8)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_decor_picnic_basket_{color_key}.glb", obj)


# =============================================================================
# 7. ac_decor_star_clock_<color>.glb (~0.42 x 0.56 x 0.26m)
# =============================================================================
def build_decor_star_clock(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_DecorStarClock_{color_key}", theme)

    # Cottage house-shaped wooden tabletop pendulum clock!
    b.add_box((0.0, 0.028, 0.0), (0.36, 0.056, 0.24), "wood_trim", bevel=0.012, segs=2)
    b.add_box((0.0, 0.22, 0.0), (0.30, 0.34, 0.20), "wood_main", bevel=0.016, segs=2)
    # Recessed lower pendulum bay with golden swinging bob
    b.add_box((0.0, 0.12, 0.095), (0.14, 0.12, 0.024), "wood_trim", bevel=0.006, segs=1, shade=0.75)
    b.add_cyl((0.015, 0.14, 0.105), 0.007, 0.007, 0.08, "metal", segs=8, rot=(0, 0, 0.22))
    b.add_sphere((0.025, 0.10, 0.108), (0.026, 0.026, 0.014), "metal", u=12, v=8)

    # Crisp circular ivory clock dial with brass bezel, 12 hour pips & hands (centered Y=0.295)
    b.add_cyl((0.0, 0.295, 0.102), 0.102, 0.102, 0.022, "metal", segs=24, rot=(math.pi * 0.5, 0, 0))
    b.add_cyl((0.0, 0.295, 0.108), 0.088, 0.088, 0.016, "ivory", segs=24, rot=(math.pi * 0.5, 0, 0))
    for h_idx in range(12):
        ang = h_idx * math.pi / 6.0
        r_pip = 0.010 if h_idx % 3 == 0 else 0.006
        b.add_sphere((math.sin(ang) * 0.072, 0.295 + math.cos(ang) * 0.072, 0.118), (r_pip, r_pip, 0.005), "wood_trim", u=6, v=6)
    # Hour & minute hands pointing to cheerful 10:10!
    b.add_box((-0.024, 0.312, 0.121), (0.048, 0.012, 0.008), "WroughtIron", rot=(0, 0, -0.55), bevel=0.002, segs=1)
    b.add_box((0.028, 0.318, 0.123), (0.064, 0.009, 0.008), "fabric_accent", rot=(0, 0, 0.55), bevel=0.002, segs=1)
    b.add_sphere((0.0, 0.295, 0.125), (0.012, 0.012, 0.008), "metal", u=8, v=6)

    # Pitched cottage roof eaves + rooftop finial crest
    b.add_box((-0.105, 0.435, 0.0), (0.24, 0.038, 0.24), "fabric_alt", rot=(0, 0, 0.52), bevel=0.010, segs=2)
    b.add_box((0.105, 0.435, 0.0), (0.24, 0.038, 0.24), "fabric_alt", rot=(0, 0, -0.52), bevel=0.010, segs=2)
    b.add_cyl((0.0, 0.495, 0.0), 0.022, 0.022, 0.25, "wood_trim", segs=10, rot=(math.pi * 0.5, 0, 0))
    b.add_sphere((0.0, 0.535, 0.0), (0.032, 0.032, 0.032), "metal", u=12, v=8)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_decor_star_clock_{color_key}.glb", obj)


# =============================================================================
# 8. ac_decor_paper_lantern_<color>.glb (~0.44 x 0.84 x 0.44m)
# =============================================================================
def build_decor_paper_lantern(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_DecorPaperLantern_{color_key}", theme)

    # 4 short curved cottage legs + square lower frame
    for sx in (-0.15, 0.15):
        for sz in (-0.15, 0.15):
            b.add_turned_leg(sx, sz, 0.12, 0.020, 0.026, "wood_trim", ferrule=True)
    b.add_box((0.0, 0.14, 0.0), (0.36, 0.052, 0.36), "wood_main", bevel=0.012, segs=2)

    # Glowing warm translucent Lantern shoji paper core (Y=0.17..0.72m)
    b.add_box((0.0, 0.445, 0.0), (0.28, 0.54, 0.28), "Lantern", bevel=0.016, segs=2)

    # Wooden corner stiles & delicate Japanese-cottage shoji lattice slats on all 4 sides!
    for sx in (-0.155, 0.155):
        for sz in (-0.155, 0.155):
            b.add_box((sx, 0.445, sz), (0.034, 0.58, 0.034), "wood_main", bevel=0.008, segs=1)
    for ly in (0.32, 0.56):
        b.add_box((0.0, ly, 0.152), (0.31, 0.022, 0.020), "wood_light", bevel=0.004, segs=1)
        b.add_box((0.0, ly, -0.152), (0.31, 0.022, 0.020), "wood_light", bevel=0.004, segs=1)
        b.add_box((0.152, ly, 0.0), (0.020, 0.022, 0.31), "wood_light", bevel=0.004, segs=1)
        b.add_box((-0.152, ly, 0.0), (0.020, 0.022, 0.31), "wood_light", bevel=0.004, segs=1)
    # Center vertical lattice muntins on each face
    for sx, sz in [(0.0, 0.152), (0.0, -0.152), (0.152, 0.0), (-0.152, 0.0)]:
        b.add_box((sx, 0.445, sz), (0.018, 0.54, 0.018), "wood_light", bevel=0.004, segs=1)

    # Stepped overhanging wooden pagoda/cottage roof cap + brass finial + corner silk tassels!
    b.add_box((0.0, 0.745, 0.0), (0.40, 0.044, 0.40), "wood_main", bevel=0.014, segs=2)
    b.add_cyl((0.0, 0.79, 0.0), 0.24, 0.04, 0.065, "wood_trim", segs=4, rot=(0, math.pi * 0.25, 0))
    b.add_sphere((0.0, 0.835, 0.0), (0.028, 0.028, 0.028), "metal", u=12, v=8)
    for sx in (-0.185, 0.185):
        for sz in (-0.185, 0.185):
            b.add_cyl((sx, 0.69, sz), 0.014, 0.008, 0.075, "fabric_accent", segs=8)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_decor_paper_lantern_{color_key}.glb", obj)


X_BUILDERS = [
    ("ac_decor_gramophone", "复古留声机与黑胶架", build_decor_gramophone),
    ("ac_decor_terrarium", "多面体玻璃微景观瓶", build_decor_terrarium),
    ("ac_decor_potted_monstera", "阔叶龟背竹落地盆栽", build_decor_potted_monstera),
    ("ac_decor_birdbath", "雕花石制小鸟水盆", build_decor_birdbath),
    ("ac_decor_garden_wagon", "鲜花木轮庭院花车", build_decor_garden_wagon),
    ("ac_decor_picnic_basket", "双盖藤编野餐篮与桌布", build_decor_picnic_basket),
    ("ac_decor_star_clock", "星芒木雕摆钟", build_decor_star_clock),
    ("ac_decor_paper_lantern", "木格纸灯笼落地灯", build_decor_paper_lantern),
]


def main():
    print("=== Building X-Group ACNH Decorations & Ornaments (8 x 4 = 32 GLBs) ===")
    total = 0
    for base, cn, fn in X_BUILDERS:
        for ckey, theme in COLORWAYS.items():
            w, h, d, miny, tris, mats = fn(ckey, theme)
            total += 1
            if ckey == "natural":
                print(f"[Built X] {base:26s} (x4) | XYZ=({w:.3f}x{h:.3f}x{d:.3f})m | tris={tris:4d} | mats={','.join(mats)}")
    print(f"=== Done X-Group: {total} GLBs ===")


if __name__ == "__main__":
    main()

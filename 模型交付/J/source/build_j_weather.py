"""Group J Batch 1 — Weather 6 Icons:
ui_sunny, ui_cloudy, ui_rainy, ui_sakura, ui_wind, ui_snow.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/J/source/build_j_weather.py"
"""

import math
import os
import sys

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/J/source")
import j_kit as jk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/J"


def build_ui_sunny():
    """ui_sunny: 金色太阳短粗圆芒."""
    jk.clear_scene()
    # Plump honey-gold sun orb + subtle brass front bezel collar
    jk.add_sphere((0.26, 0.26, 0.16), (0, 0, 0), "honey", seg=24, rings=14)
    jk.add_torus(0.21, 0.025, (0, 0, 0.06), "BrassMetal", major_seg=24, minor_seg=10, rot_g=(math.pi * 0.5, 0, 0))
    jk.add_sphere((0.15, 0.15, 0.06), (0, 0, 0.12), "FFF2A6", seg=18, rings=10)

    # 8 short chunky rounded 3D sunbeams
    for i in range(8):
        ang = i * (2.0 * math.pi / 8.0)
        rx = math.cos(ang) * 0.375
        ry = math.sin(ang) * 0.375
        col = "honey" if i % 2 == 0 else "BrassMetal"
        jk.add_cyl(0.056, 0.038, 0.145, (rx, ry, 0), col, seg=14, rot_g=(0, 0, ang - math.pi * 0.5), bevel_caps=0.024)
        jk.add_sphere((0.038, 0.038, 0.038), (math.cos(ang) * 0.435, math.sin(ang) * 0.435, 0), col, seg=12, rings=8)

    jk.finalize_ui_icon("ui_sunny", OUT_DIR, target_span=0.92)


def build_ui_cloudy():
    """ui_cloudy: 明蓝白双色云团."""
    jk.clear_scene()
    # Back bright sky-blue / periwinkle cloud cluster (upper-right)
    back_puffs = [
        (0.14, 0.22, -0.07, 0.19),
        (0.28, 0.15, -0.07, 0.14),
        (-0.02, 0.16, -0.07, 0.15),
        (0.14, 0.09, -0.07, 0.15),
    ]
    for x, y, z, r in back_puffs:
        jk.add_sphere((r, r * 0.92, r * 0.72), (x, y, z), "sky", seg=18, rings=12)
    jk.add_box((0.38, 0.16, 0.16), (0.14, 0.09, -0.07), "periwinkle", bevel=0.06, bevel_seg=2)

    # Front plump ivory-white cloud cluster
    front_puffs = [
        (-0.18, 0.06, 0.05, 0.16),
        (-0.02, 0.14, 0.05, 0.21),
        (0.17, 0.07, 0.05, 0.165),
        (0.01, -0.01, 0.05, 0.17),
    ]
    for x, y, z, r in front_puffs:
        jk.add_sphere((r, r * 0.94, r * 0.76), (x, y, z), "ivory", seg=20, rings=12)
    jk.add_box((0.46, 0.18, 0.20), (-0.01, 0.00, 0.05), "ivory", bevel=0.075, bevel_seg=3)

    jk.finalize_ui_icon("ui_cloudy", OUT_DIR, target_span=0.92)


def build_ui_rainy():
    """ui_rainy: 灰蓝云团和三滴大雨."""
    jk.clear_scene()
    # Chunky slate-blue cloud cluster sitting high
    puffs = [
        (-0.20, 0.34, 0.0, 0.155),
        (-0.02, 0.42, 0.02, 0.205),
        (0.18, 0.35, 0.0, 0.165),
        (0.0, 0.27, 0.01, 0.175),
    ]
    for x, y, z, r in puffs:
        jk.add_sphere((r, r * 0.92, r * 0.76), (x, y, z), "slate_blue", seg=18, rings=12)
    jk.add_box((0.32, 0.14, 0.17), (-0.01, 0.28, 0.01), "slate_light", bevel=0.065, bevel_seg=2)

    # 3 bold glossy cyan-blue / ice-crystal raindrops beneath cloud
    drops = [
        (-0.18, 0.02, 0.03),
        (0.00, -0.07, 0.05),
        (0.18, 0.02, 0.03),
    ]
    drop_prof = [(0.0, 0.004), (0.04, 0.048), (0.085, 0.062), (0.125, 0.044), (0.175, 0.004)]
    for dx, dy, dz in drops:
        # Teardrop points UP toward cloud -> profile starts at wide bottom and tapers to top!
        tear_prof = [(0.0, 0.012), (0.035, 0.060), (0.075, 0.058), (0.125, 0.032), (0.170, 0.004)]
        jk.add_lathe(tear_prof, (dx, dy, dz), "lake_blue", seg=14, rot_g=(0, 0, math.radians(-12)))
        jk.add_sphere((0.022, 0.026, 0.018), (dx - 0.016, dy + 0.065, dz + 0.042), "IceCrystal", seg=10, rings=6)

    jk.finalize_ui_icon("ui_rainy", OUT_DIR, target_span=0.92)


def build_ui_sakura():
    """ui_sakura: 饱满粉樱花与嫩芽."""
    jk.clear_scene()
    # 5 plump rounded notched sakura petals tilted slightly toward camera
    tilt = (math.radians(-14), math.radians(-8), 0.0)
    cx, cy, cz = -0.04, 0.36, 0.0
    for i in range(5):
        ang = math.pi * 0.5 + i * (2.0 * math.pi / 5.0)
        # Build plump heart-notched petal from two overlapping smooth lobes + inner cushion
        for lobe in (-1, 1):
            la = ang + lobe * 0.19
            px = cx + math.cos(la) * 0.215
            py = cy + math.sin(la) * 0.215
            jk.add_sphere((0.125, 0.145, 0.065), (px, py, cz), "sakura", seg=14, rings=10, rot_g=(tilt[0], tilt[1], la - math.pi * 0.5))
        # Inner pale blush petal bed
        ix = cx + math.cos(ang) * 0.13
        iy = cy + math.sin(ang) * 0.13
        jk.add_sphere((0.115, 0.125, 0.062), (ix, iy, cz + 0.018), "sakura_light", seg=12, rings=8, rot_g=(tilt[0], tilt[1], ang - math.pi * 0.5))

    # Honey-gold stamen cushion + 5 tiny stamen tips
    jk.add_sphere((0.088, 0.088, 0.058), (cx, cy, cz + 0.050), "honey", seg=14, rings=8)
    for k in range(5):
        sa = k * (2.0 * math.pi / 5.0) + 0.3
        jk.add_sphere((0.022, 0.022, 0.022), (cx + math.cos(sa) * 0.095, cy + math.sin(sa) * 0.095, cz + 0.062), "BrassMetal", seg=8, rings=6)

    # Fresh green 2-leaf sprout tucked at lower-right (+X, -Y)
    jk.add_tube_path([(0.16, 0.02, 0.04), (0.20, 0.14, 0.07), (0.22, 0.23, 0.08)], [0.022, 0.020, 0.016], "leaf", seg=8)
    jk.add_leaf_3d((0.21, 0.20, 0.08), -0.35, 0.50, 0.22, 0.12, 0.032, 0.14, "sprout", seg_len=4)
    jk.add_leaf_3d((0.20, 0.16, 0.07), -2.40, 0.60, 0.17, 0.095, 0.028, 0.12, "leaf", seg_len=4)

    jk.finalize_ui_icon("ui_sakura", OUT_DIR, target_span=0.92)


def _interp_ribbon(ctrl, n_out=20):
    pts = []
    for k in range(n_out):
        u = k / max(1, n_out - 1)
        f = u * (len(ctrl) - 1)
        i = min(len(ctrl) - 2, int(f))
        t = f - i
        p0 = ctrl[max(0, i - 1)]
        p1 = ctrl[i]
        p2 = ctrl[i + 1]
        p3 = ctrl[min(len(ctrl) - 1, i + 2)]
        # Catmull-Rom smooth interpolation
        t2, t3 = t * t, t * t * t
        pt = []
        for c in range(3):
            v = 0.5 * (
                (2 * p1[c])
                + (-p0[c] + p2[c]) * t
                + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t2
                + (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t3
            )
            pt.append(v)
        pts.append(tuple(pt))
    return pts


def build_ui_wind():
    """ui_wind: 青绿叶片和两条弯曲风带."""
    jk.clear_scene()
    # Curved sea-teal / mint 3D hero leaf swept upward-right + small companion leaf
    jk.add_leaf_3d((-0.24, 0.16, 0.04), 0.15, 0.72, 0.48, 0.24, 0.048, 0.22, "sea_teal", seg_len=10)
    jk.add_tube_path([(-0.27, 0.13, 0.04), (-0.21, 0.18, 0.045), (-0.02, 0.34, 0.05)], [0.018, 0.015, 0.010], "mint", seg=10)
    jk.add_leaf_3d((-0.31, 0.33, 0.02), 0.35, 0.45, 0.22, 0.11, 0.032, 0.16, "mint", seg_len=8)

    # Upper sweeping ivory wind ribbon ending in a smooth upward swirl
    ctrl_top = [
        (-0.34, 0.54, -0.02),
        (-0.10, 0.60, 0.02),
        (0.14, 0.55, 0.05),
        (0.32, 0.61, 0.04),
        (0.36, 0.71, 0.02),
        (0.27, 0.75, 0.02),
        (0.22, 0.68, 0.03),
    ]
    pts_top = _interp_ribbon(ctrl_top, 22)
    r_top = [0.022 + 0.014 * math.sin(math.pi * k / 21.0) for k in range(22)]
    jk.add_tube_path(pts_top, r_top, "ivory", seg=14)
    jk.add_sphere((0.022, 0.022, 0.022), pts_top[0], "ivory", seg=12, rings=8)
    jk.add_sphere((0.022, 0.022, 0.022), pts_top[-1], "ivory", seg=12, rings=8)

    # Lower sweeping sky-aqua wind ribbon ending in a smooth downward swirl
    ctrl_bot = [
        (-0.28, 0.12, 0.08),
        (-0.04, 0.10, 0.10),
        (0.18, 0.18, 0.08),
        (0.35, 0.12, 0.05),
        (0.37, 0.02, 0.04),
        (0.27, -0.02, 0.05),
        (0.22, 0.04, 0.06),
    ]
    pts_bot = _interp_ribbon(ctrl_bot, 22)
    r_bot = [0.022 + 0.014 * math.sin(math.pi * k / 21.0) for k in range(22)]
    jk.add_tube_path(pts_bot, r_bot, "sky", seg=14)
    jk.add_sphere((0.022, 0.022, 0.022), pts_bot[0], "sky", seg=12, rings=8)
    jk.add_sphere((0.022, 0.022, 0.022), pts_bot[-1], "sky", seg=12, rings=8)

    jk.finalize_ui_icon("ui_wind", OUT_DIR, target_span=0.92)


def build_ui_snow():
    """ui_snow: 冰蓝雪花带一点水晶高光."""
    jk.clear_scene()
    tilt = (math.radians(-10), math.radians(8), 0.0)
    # 6 chunky beveled ice-blue snowflake arms + V-chevrons + crystal tips
    for i in range(6):
        ang = i * (2.0 * math.pi / 6.0)
        ux, uy = math.cos(ang), math.sin(ang)
        # Main hexagonal arm shaft
        jk.add_box((0.082, 0.38, 0.072), (ux * 0.21, uy * 0.21, 0), "ice_blue", rot_g=(0, 0, ang - math.pi * 0.5), bevel=0.018, bevel_seg=2)
        # Side chevron branches
        for s in (-1, 1):
            ba = ang + s * math.radians(52)
            bx = ux * 0.24 + math.cos(ba) * 0.075
            by = uy * 0.24 + math.sin(ba) * 0.075
            jk.add_box((0.062, 0.155, 0.062), (bx, by, 0), "ice_blue", rot_g=(0, 0, ba - math.pi * 0.5), bevel=0.014, bevel_seg=2)
        # Faceted IceCrystal diamond tip at each arm end
        jk.add_star_3d((ux * 0.41, uy * 0.41, 0.012), 0.072, 0.042, 0.085, 4, "IceCrystal", rot_g=(0, 0, ang))

    # Central faceted IceCrystal core & sky ring
    jk.add_cyl(0.14, 0.14, 0.082, (0, 0, 0), "sky", seg=6, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.016)
    jk.add_star_3d((0, 0, 0.032), 0.13, 0.065, 0.09, 6, "IceCrystal")

    jk.finalize_ui_icon("ui_snow", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_sunny()
    build_ui_cloudy()
    build_ui_rainy()
    build_ui_sakura()
    build_ui_wind()
    build_ui_snow()

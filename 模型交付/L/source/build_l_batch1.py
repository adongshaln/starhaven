"""Build Group L Batch 1 (5 materials): ui_wood, ui_stone, ui_stalk, ui_humus, ui_water."""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import l_kit as K

OUT_DIR = os.path.dirname(HERE)


def _catmull(pts, samples_per_seg=4):
    if len(pts) < 2:
        return pts
    ext = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for s in range(samples_per_seg):
            t = s / samples_per_seg
            t2, t3 = t * t, t * t * t
            x = 0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            y = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            z = 0.5 * ((2 * p1[2]) + (-p0[2] + p2[2]) * t + (2 * p0[2] - 5 * p1[2] + 4 * p2[2] - p3[2]) * t2 + (-p0[2] + 3 * p1[2] - 3 * p2[2] + p3[2]) * t3)
            out.append((x, y, z))
    out.append(pts[-1])
    return out


def _single_log(cx, cy, cz, r, length, rot_g):
    # Main bark cylinder aligned along local Z (after rx=pi/2) -> rot_g=(rx, ry, rz)
    # Build log oriented horizontally along Z when rot_g=(pi/2, 0, 0), tilted nicely for (0,0.3,1) view
    rx, ry, rz = rot_g
    # Rotate axis offset direction along local Y-before-rx (axis direction in Godot after rot_g)
    from mathutils import Vector
    rm = K.g2b_rot(rot_g).to_matrix()
    axis_b = rm @ Vector((0, 0, 1))
    # Convert back to Godot offset
    axis_g = Vector((axis_b.x, axis_b.z, -axis_b.y))

    K.add_cyl(r, r * 0.96, length, (cx, cy, cz), "bark", seg=14, rot_g=rot_g, bevel_caps=0.008)
    # Subtle bark ribs for rich silhouette & tactile toy look
    for bi in range(4):
        ang = 0.4 + bi * 1.45
        perp_b = rm @ Vector((math.cos(ang) * r * 0.94, math.sin(ang) * r * 0.94, 0))
        pg = Vector((perp_b.x, perp_b.z, -perp_b.y))
        K.add_cyl(r * 0.14, r * 0.12, length * 0.86, (cx + pg.x, cy + pg.y, cz + pg.z), "bark_dark", seg=6, rot_g=rot_g, bevel_caps=0.0)

    # Clear cross-sections at BOTH ends with layered concentric growth rings
    for sign, r_end in ((1.0, r * 0.96), (-1.0, r)):
        half_len = length * 0.5
        for layer_r, col, d_off in (
            (r_end * 0.86, "sapwood", 0.005),
            (r_end * 0.58, "heartwood", 0.010),
            (r_end * 0.30, "pith", 0.014),
            (r_end * 0.12, "bark_dark", 0.017),
        ):
            pos = Vector((cx, cy, cz)) + axis_g * (sign * (half_len + d_off))
            K.add_cyl(layer_r, layer_r * 0.97, 0.014, (pos.x, pos.y, pos.z), col, seg=12, rot_g=rot_g, bevel_caps=0.0)


def build_ui_wood():
    K.clear_scene()
    # Angled so both front cross-sections with clear growth rings AND side bark/rope read crisply
    rot = (math.radians(82), math.radians(-26), math.radians(4))
    # 3 bundled logs: 2 bottom, 1 cradled on top
    _single_log(-0.145, 0.15, 0.02, 0.145, 0.72, rot)
    _single_log(0.145, 0.15, -0.02, 0.145, 0.72, rot)
    _single_log(0.0, 0.385, 0.0, 0.148, 0.75, rot)

    # Bright honey-ivory binding rope wrapping around waist of the 3-log bundle
    from mathutils import Vector
    rm = K.g2b_rot(rot).to_matrix()
    rope_pts = []
    # Triangle-rounded loop embracing the 3 logs in local XY plane (at z=0 along length)
    loop_2d = [
        (-0.27, 0.02), (-0.28, -0.14), (0.0, -0.17), (0.28, -0.14),
        (0.27, 0.02), (0.16, 0.28), (0.0, 0.39), (-0.16, 0.28),
    ]
    for z_off in (-0.025, 0.025):
        pts3 = []
        for lx, ly in loop_2d:
            pb = rm @ Vector((lx, ly, z_off))
            pts3.append((pb.x, pb.z + 0.195, -pb.y))
        pts3.append(pts3[0])
        K.add_tube_path(_catmull(pts3, 2), 0.022, "honey", seg=8, cap_ends=False)
    # Top rope knot
    K.add_sphere((0.052, 0.042, 0.048), (0.0, 0.535, 0.0), "ivory", seg=12, rings=8)
    K.add_box((0.09, 0.028, 0.030), (-0.045, 0.545, 0.03), "honey", rot_g=(0.2, 0.4, -0.3), bevel=0.008)
    K.add_box((0.09, 0.028, 0.030), (0.045, 0.545, 0.02), "honey", rot_g=(0.2, -0.4, 0.3), bevel=0.008)

    K.finalize_ui_icon("ui_wood", OUT_DIR, target_span=0.92)


def _granite_block(size_g, center_g, color, rot_g, seed):
    K.add_box(size_g, center_g, color, rot_g=rot_g, bevel=0.024, bevel_seg=2, smooth=True)
    # Small embedded granite mineral flecks (dark slate & bright ivory speckles)
    w, h, d = size_g
    offsets = [
        (-w * 0.28, h * 0.14, d * 0.49, "slate_dark", 0.022),
        (w * 0.22, -h * 0.10, d * 0.49, "ivory", 0.018),
        (w * 0.04, h * 0.49, d * 0.18, "slate_dark", 0.020),
        (-w * 0.24, h * 0.49, -d * 0.12, "white", 0.016),
    ]
    rm = K.g2b_rot(rot_g).to_matrix()
    from mathutils import Vector
    for lx, ly, lz, col, rad in offsets:
        pb = rm @ Vector((lx, -lz, ly))
        K.add_sphere((rad, rad * 0.65, rad * 0.8), (center_g[0] + pb.x, center_g[1] + pb.z, center_g[2] - pb.y), col, seg=8, rings=5, rot_g=rot_g)


def build_ui_stone():
    K.clear_scene()
    # Lower two pale-grey granite blocks slightly offset for strong layered silhouette
    _granite_block((0.40, 0.24, 0.34), (-0.17, 0.12, 0.04), "granite_mid", (0.0, 0.20, 0.0), seed=11)
    _granite_block((0.38, 0.22, 0.33), (0.19, 0.11, -0.05), "granite_light", (0.0, -0.22, 0.0), seed=12)
    # Small wedge granite chip tucked front-right for rich rhythm
    _granite_block((0.20, 0.14, 0.20), (0.24, 0.07, 0.17), "granite_dark", (0.08, -0.45, -0.06), seed=13)
    # Upper bridged hero granite ashlar block with crisp chisel chamfer seam
    _granite_block((0.46, 0.27, 0.36), (-0.01, 0.35, 0.01), "granite_light", (-0.04, 0.12, 0.03), seed=14)
    # Recessed mortar/chisel groove accent across upper block
    K.add_box((0.47, 0.025, 0.37), (-0.01, 0.225, 0.01), "slate", rot_g=(-0.04, 0.12, 0.03), bevel=0.006, bevel_seg=1)

    K.finalize_ui_icon("ui_stone", OUT_DIR, target_span=0.92)


def build_ui_stalk():
    K.clear_scene()
    # Plump hourglass golden straw sheaf cinched at middle with coral-red cord & bow
    # Base core cone halves (hidden interior bulk so sheaf reads full at 48px)
    K.add_cyl(0.24, 0.11, 0.36, (0.0, 0.18, 0.0), "straw_warm", seg=16, rot_g=(0, 0, -0.04), bevel_caps=0.010)
    K.add_cyl(0.11, 0.23, 0.38, (0.01, 0.52, 0.0), "straw", seg=16, rot_g=(0, 0, -0.04), bevel_caps=0.010)

    # Ring of 14 curved outer golden stalks arching inward at the waist
    n_stalks = 14
    for i in range(n_stalks):
        ang = 2.0 * math.pi * i / n_stalks
        ca, sa = math.cos(ang), math.sin(ang)
        r_end = 0.25 if i % 2 == 0 else 0.21
        r_mid = 0.115
        pts = [
            (ca * r_end * 1.04, 0.01, sa * r_end * 1.04),
            (ca * (r_mid + 0.04), 0.19, sa * (r_mid + 0.04)),
            (ca * r_mid, 0.36, sa * r_mid),
            (ca * (r_mid + 0.04), 0.54, sa * (r_mid + 0.04)),
            (ca * r_end * 1.06, 0.75 + (i % 3) * 0.03, sa * r_end * 1.06),
        ]
        col = ("straw_light", "straw", "straw_warm")[i % 3]
        K.add_tube_path(_catmull(pts, 2), 0.030, col, seg=6, cap_ends=True)
        # Small wheat/straw ear tuft at top of alternate stalks
        if i % 2 == 0:
            K.add_sphere((0.032, 0.056, 0.032), (pts[-1][0], pts[-1][1] + 0.03, pts[-1][2]), "honey", seg=8, rings=5)

    # Coral-red cinched binding cord + crisp front bow (horizontal torus rot_g=(0,0,0))
    K.add_torus(0.132, 0.024, (0.0, 0.34, 0.0), "coral_deep", major_seg=22, minor_seg=10, rot_g=(0, 0, 0))
    K.add_torus(0.134, 0.022, (0.0, 0.38, 0.0), "coral", major_seg=22, minor_seg=10, rot_g=(0, 0, 0))
    K.add_sphere((0.042, 0.038, 0.035), (0.0, 0.36, 0.145), "coral_deep", seg=10, rings=7)
    # Bow loops + hanging ribbons
    K.add_torus(0.052, 0.017, (-0.062, 0.38, 0.155), "coral", major_seg=16, minor_seg=8, rot_g=(0.15, 0.3, 0.25), scale_xyz=(1.2, 0.85, 0.7))
    K.add_torus(0.052, 0.017, (0.062, 0.38, 0.155), "coral", major_seg=16, minor_seg=8, rot_g=(0.15, -0.3, -0.25), scale_xyz=(1.2, 0.85, 0.7))
    K.add_box((0.026, 0.12, 0.018), (-0.042, 0.27, 0.165), "coral_deep", rot_g=(-0.15, 0, -0.30), bevel=0.005)
    K.add_box((0.026, 0.13, 0.018), (0.044, 0.26, 0.165), "coral_deep", rot_g=(-0.15, 0, 0.32), bevel=0.005)

    K.finalize_ui_icon("ui_stalk", OUT_DIR, target_span=0.92)


def build_ui_humus():
    K.clear_scene()
    # Warm honey-wood slatted compost crate, slightly angled for 3/4 front readability
    # Corner posts
    for px in (-0.26, 0.26):
        for pz in (-0.20, 0.20):
            K.add_box((0.075, 0.44, 0.075), (px, 0.22, pz), "bark", bevel=0.012, bevel_seg=2)
    # Floor plank
    K.add_box((0.54, 0.055, 0.42), (0.0, 0.045, 0.0), "bark_dark", bevel=0.010, bevel_seg=1)
    # Two horizontal slat tiers on all 4 sides
    for y_slat, col_f in ((0.145, "warm_wood"), (0.315, "wood_pale")):
        K.add_box((0.58, 0.125, 0.045), (0.0, y_slat, 0.215), col_f, bevel=0.012, bevel_seg=2)
        K.add_box((0.58, 0.125, 0.045), (0.0, y_slat, -0.215), col_f, bevel=0.012, bevel_seg=2)
        K.add_box((0.045, 0.125, 0.44), (-0.275, y_slat, 0.0), "warm_wood", bevel=0.012, bevel_seg=2)
        K.add_box((0.045, 0.125, 0.44), (0.275, y_slat, 0.0), "warm_wood", bevel=0.012, bevel_seg=2)

    # Dark fluffy mounded humus/compost inside & peaking cheerfully above rim
    K.add_sphere((0.235, 0.16, 0.185), (0.0, 0.36, 0.0), "humus_dark", seg=16, rings=10)
    clods = [
        (-0.12, 0.43, 0.06, 0.085, "humus_mid"),
        (0.11, 0.44, -0.04, 0.088, "humus_dark"),
        (0.0, 0.47, 0.02, 0.095, "humus_mid"),
        (-0.04, 0.42, -0.09, 0.075, "humus_dark"),
        (0.13, 0.41, 0.08, 0.070, "humus_mid"),
    ]
    for cx, cy, cz, cr, col in clods:
        K.add_sphere((cr, cr * 0.78, cr * 0.9), (cx, cy, cz), col, seg=12, rings=8)

    # Cute sprout emerging from top of compost
    K.add_cyl(0.016, 0.011, 0.10, (0.0, 0.56, 0.02), "sprout", seg=10)
    K.add_leaf_3d((-0.005, 0.60, 0.02), 2.75, 0.35, 0.16, 0.095, 0.022, 0.18, "leaf", seg_len=4)
    K.add_leaf_3d((0.005, 0.61, 0.02), 0.35, 0.42, 0.14, 0.085, 0.020, 0.16, "sprout", seg_len=4)

    # Crisp raised green-leaf emblem on ivory medallion mounted on front plank
    K.add_cyl(0.125, 0.125, 0.032, (0.0, 0.23, 0.242), "ivory", seg=20, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.008)
    K.add_torus(0.122, 0.013, (0.0, 0.23, 0.244), "leaf", major_seg=22, minor_seg=8, rot_g=(-math.pi * 0.5, 0, 0))
    K.add_leaf_3d((-0.010, 0.175, 0.264), 2.18, 0.85, 0.145, 0.092, 0.024, 0.04, "leaf", seg_len=3)
    K.add_leaf_3d((0.012, 0.185, 0.264), 0.88, 0.95, 0.125, 0.080, 0.022, 0.04, "sprout", seg_len=3)

    K.finalize_ui_icon("ui_humus", OUT_DIR, target_span=0.92)


def build_ui_water():
    K.clear_scene()
    # Left: Lake-blue rounded bucket with navy/brass hoops and upward arched handle
    bx, bz = -0.11, 0.02
    profile = [
        (0.0, 0.175),
        (0.03, 0.195),
        (0.24, 0.245),
        (0.42, 0.275),
        (0.46, 0.295),
        (0.49, 0.285),
    ]
    K.add_lathe(profile, (bx, 0.0, bz), "lake_blue", seg=22)
    # Two horizontal hoops (brass top + deep-navy lower band) hugging bucket circumference
    K.add_torus(0.265, 0.018, (bx, 0.35, bz), "BrassMetal", major_seg=24, minor_seg=8, rot_g=(0, 0, 0))
    K.add_torus(0.222, 0.016, (bx, 0.14, bz), "deep_navy", major_seg=24, minor_seg=8, rot_g=(0, 0, 0))
    # Water surface inside bucket + bright ripple ring
    K.add_cyl(0.250, 0.250, 0.035, (bx, 0.435, bz), "sky_cyan", seg=20, bevel_caps=0.005)
    K.add_torus(0.145, 0.014, (bx, 0.455, bz), "ice_white", major_seg=20, minor_seg=7, rot_g=(0, 0, 0))
    # Side ear lugs + UPWARD arched handle (rot_g=(-pi/2, 0, 0) curves +Y!)
    for sx in (-1.0, 1.0):
        K.add_sphere((0.032, 0.042, 0.032), (bx + sx * 0.29, 0.455, bz), "BrassMetal", seg=10, rings=7)
    K.add_torus(0.295, 0.018, (bx, 0.455, bz), "BrassMetal", major_seg=20, minor_seg=9, rot_g=(-math.pi * 0.5, 0, 0), arc_rad=math.pi)
    K.add_cyl(0.030, 0.030, 0.15, (bx, 0.745, bz), "ivory", seg=14, rot_g=(0, 0, math.pi * 0.5), bevel_caps=0.008)

    # Right-front: Sculpted bold 3D translucent water droplet + inner bright core
    dx, dz = 0.27, 0.10
    drop_outer = [
        (0.00, 0.015),
        (0.02, 0.105),
        (0.09, 0.165),
        (0.18, 0.158),
        (0.28, 0.108),
        (0.37, 0.048),
        (0.45, 0.006),
    ]
    K.add_lathe(drop_outer, (dx, 0.03, dz), "WaterGloss", seg=20)
    # Inner vivid cyan core so 48px droplet silhouette stays rich & saturated
    drop_inner = [(y * 0.85 + 0.04, r * 0.65) for (y, r) in drop_outer]
    K.add_lathe(drop_inner, (dx, 0.03, dz), "sky_cyan", seg=14)
    # Crisp white toy highlight bead on front-left shoulder of water droplet
    K.add_sphere((0.032, 0.052, 0.026), (dx - 0.055, 0.19, dz + 0.095), "white", seg=10, rings=6, rot_g=(-0.25, -0.35, 0.25))

    K.finalize_ui_icon("ui_water", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_wood()
    build_ui_stone()
    build_ui_stalk()
    build_ui_humus()
    build_ui_water()
    print("[BATCH 1 COMPLETE]")

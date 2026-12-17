"""Group J Batch 4 — Hero Emblem & Map Pin Icons:
ui_emblem.glb, ui_pin.glb.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/J/source/build_j_hero.py"
"""

import math
import os
import sys

import bmesh
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/J/source")
import j_kit as jk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/J"


def _compose_rot_g(rot_outer_g, rot_local_g):
    """Compose two Godot XYZ Euler rotations cleanly into Godot XYZ Euler."""
    m = jk.g2b_rot(rot_outer_g).to_matrix() @ jk.g2b_rot(rot_local_g).to_matrix()
    e = m.to_euler("XYZ")
    return (e.x, e.z, -e.y)


def _catmull_rom(ctrl, n_out=20):
    """Interpolate a 3D Catmull-Rom spline through control points."""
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
        t2, t3 = t * t, t * t * t
        pt = []
        for c in range(3):
            v = 0.5 * (
                (2.0 * p1[c])
                + (-p0[c] + p2[c]) * t
                + (2.0 * p0[c] - 5.0 * p1[c] + 4.0 * p2[c] - p3[c]) * t2
                + (-p0[c] + 3.0 * p1[c] - 3.0 * p2[c] + p3[c]) * t3
            )
            pt.append(v)
        pts.append(tuple(pt))
    return pts


def _add_plump_star(center_g, outer_r, inner_r, depth, points, color_or_mat, rot_g=(0, 0, 0), smooth=True):
    """Create a manifold beveled 3D star without concave n-gon artifacts."""
    bm = bmesh.new()
    hd = depth * 0.5
    tot = points * 2

    def make_ring(scale_r, z_g):
        verts = []
        for i in range(tot):
            ang = math.pi * 0.5 + 2.0 * math.pi * i / tot
            r = (outer_r if i % 2 == 0 else inner_r) * scale_r
            verts.append(bm.verts.new((r * math.cos(ang), -z_g, r * math.sin(ang))))
        return verts

    r_front_in = make_ring(0.76, hd * 0.74)
    r_front_mid = make_ring(0.95, hd * 0.34)
    r_back_mid = make_ring(0.95, -hd * 0.34)
    r_back_in = make_ring(0.76, -hd * 0.74)

    fa = bm.verts.new((0.0, -hd, 0.0))
    ba = bm.verts.new((0.0, hd, 0.0))

    for i in range(tot):
        ni = (i + 1) % tot
        bm.faces.new((fa, r_front_in[i], r_front_in[ni]))
        bm.faces.new((r_front_in[i], r_front_mid[i], r_front_mid[ni], r_front_in[ni]))
        bm.faces.new((r_front_mid[i], r_back_mid[i], r_back_mid[ni], r_front_mid[ni]))
        bm.faces.new((r_back_mid[i], r_back_in[i], r_back_in[ni], r_back_mid[ni]))
        bm.faces.new((ba, r_back_in[ni], r_back_in[i]))

    return jk._commit_bmesh("JPlumpStar", bm, center_g, rot_g, color_or_mat, smooth=smooth)


def _add_ribbon_band(points_g, widths, thicknesses, color_or_mat, swallowtail=True, smooth=True):
    """Sweep a rounded-bevel ribbon band facing +Z along a 3D Godot path."""
    pts = [jk.g2b(*p) for p in points_g]
    n_pts = len(pts)
    w_list = [float(widths)] * n_pts if isinstance(widths, (int, float)) else [float(w) for w in widths]
    t_list = [float(thicknesses)] * n_pts if isinstance(thicknesses, (int, float)) else [float(t) for t in thicknesses]

    bm = bmesh.new()
    front_b = Vector((0.0, -1.0, 0.0))
    rings = []

    prof = [
        (1.0, 0.45),
        (0.70, 1.0),
        (-0.70, 1.0),
        (-1.0, 0.45),
        (-1.0, -0.45),
        (-0.70, -1.0),
        (0.70, -1.0),
        (1.0, -0.45),
    ]

    last_tang = Vector((1.0, 0.0, 0.0))
    for idx, p in enumerate(pts):
        if idx == 0:
            tang = (pts[1] - pts[0]).normalized()
        elif idx == n_pts - 1:
            tang = (pts[-1] - pts[-2]).normalized()
        else:
            tang = (pts[idx + 1] - pts[idx - 1]).normalized()
        if tang.length < 1e-6:
            tang = last_tang
        last_tang = tang

        across = tang.cross(front_b)
        if across.length < 1e-4:
            across = tang.cross(Vector((0.0, 0.0, 1.0)))
        across.normalize()
        norm = across.cross(tang).normalized()

        hw = w_list[idx] * 0.5
        ht = t_list[idx] * 0.5
        ring = []
        for pu, pv in prof:
            offset = across * (pu * hw) + norm * (pv * ht)
            if swallowtail and idx == n_pts - 1:
                notch = (1.0 - abs(pu)) * hw * 0.92
                offset -= tang * notch
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    n_seg = len(prof)
    for ri in range(1, len(rings)):
        r0, r1 = rings[ri - 1], rings[ri]
        for s in range(n_seg):
            ns = (s + 1) % n_seg
            bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))

    c0 = bm.verts.new(pts[0])
    r0 = rings[0]
    for s in range(n_seg):
        ns = (s + 1) % n_seg
        bm.faces.new((c0, r0[ns], r0[s]))

    end_shift = -last_tang * (w_list[-1] * 0.46) if swallowtail else Vector((0.0, 0.0, 0.0))
    c1 = bm.verts.new(pts[-1] + end_shift)
    r1 = rings[-1]
    for s in range(n_seg):
        ns = (s + 1) % n_seg
        bm.faces.new((c1, r1[s], r1[ns]))

    return jk._commit_bmesh("JRibbon", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=smooth)


def _add_wheat_ear(side):
    """Build one symmetrical curved plump wheat sheaf on left (side=-1) or right (side=+1)."""
    stem_ctrl = [
        (side * 0.04, 0.13, 0.02),
        (side * 0.22, 0.18, 0.00),
        (side * 0.36, 0.34, -0.02),
        (side * 0.37, 0.54, -0.02),
        (side * 0.28, 0.71, 0.00),
    ]
    stem_pts = _catmull_rom(stem_ctrl, 13)
    stem_radii = [0.017 - 0.008 * (k / 12.0) for k in range(13)]
    jk.add_tube_path(stem_pts, stem_radii, "BrassMetal", seg=7)

    kernel_prof = [
        (0.000, 0.004),
        (0.020, 0.030),
        (0.052, 0.038),
        (0.082, 0.027),
        (0.105, 0.004),
    ]

    # 7 overlapping pairs of plump golden wheat kernels along the arched stem
    for step in range(7):
        u = 0.23 + 0.71 * (step / 6.0)
        idx = min(11, int(u * 12))
        p0 = Vector(stem_pts[idx])
        p1 = Vector(stem_pts[idx + 1])
        tang = (p1 - p0).normalized()
        stem_ang = math.atan2(tang.y, tang.x)

        scale_k = 1.06 - 0.28 * (step / 6.0)
        prof_s = [(y * scale_k, r * scale_k) for y, r in kernel_prof]

        for row in (-1, 1):
            splay = side * row * math.radians(-30)
            k_ang = stem_ang + splay
            rot_z = k_ang - math.pi * 0.5
            z_off = 0.014 if row == 1 else -0.006
            pos = (
                p0.x + math.cos(k_ang) * 0.008,
                p0.y + math.sin(k_ang) * 0.008,
                p0.z + z_off,
            )
            col = "honey" if (row == 1 or step % 2 == 0) else "BrassMetal"
            jk.add_lathe(
                prof_s,
                pos,
                col,
                seg=8,
                scale_xz=(1.08, 0.86),
                rot_g=(math.radians(8 * row), 0.0, rot_z),
            )

    # Terminal tip kernel at top of wheat sheaf
    tip = Vector(stem_pts[-1])
    tip_tang = (Vector(stem_pts[-1]) - Vector(stem_pts[-2])).normalized()
    tip_ang = math.atan2(tip_tang.y, tip_tang.x) - math.pi * 0.5
    tip_prof = [(y * 0.80, r * 0.76) for y, r in kernel_prof]
    jk.add_lathe(tip_prof, (tip.x, tip.y, tip.z + 0.004), "honey", seg=8, scale_xz=(1.0, 0.88), rot_g=(0, 0, tip_ang))

    # Fresh "leaf" and "ivory" accent leaves framing the base of each wheat sheaf
    yaw_outer = 0.16 if side == 1 else math.pi - 0.16
    jk.add_leaf_3d(
        (side * 0.12, 0.140, 0.032),
        dir_yaw=yaw_outer,
        pitch=0.60,
        length=0.22,
        width=0.105,
        thickness=0.026,
        curl=0.16,
        color_or_mat="leaf",
        seg_len=5,
    )
    yaw_inner = 0.68 if side == 1 else math.pi - 0.68
    jk.add_leaf_3d(
        (side * 0.16, 0.185, -0.020),
        dir_yaw=yaw_inner,
        pitch=0.98,
        length=0.155,
        width=0.088,
        thickness=0.022,
        curl=0.12,
        color_or_mat="ivory",
        seg_len=4,
    )


def build_ui_emblem():
    """ui_emblem: 星穗镇主标题大号精致立体徽标 (shooting star + wheat wreath + twin ribbons & coral knot)."""
    jk.clear_scene()

    # 1. Centerpiece: Plump golden 5-point shooting star + curved sweeping comet arc trail
    star_pos = (0.06, 0.45, 0.050)
    star_rot = (math.radians(-6), math.radians(4), math.radians(-12))

    # Graceful arched comet tail curving up-and-over from upper-left into the star
    trail_main_ctrl = [
        (-0.23, 0.61, -0.045),
        (-0.17, 0.66, -0.022),
        (-0.07, 0.61, 0.005),
        (0.05, 0.47, 0.022),
    ]
    trail_main = _catmull_rom(trail_main_ctrl, 13)
    r_main = [0.008 + 0.044 * (k / 12.0) ** 1.1 for k in range(13)]
    jk.add_tube_path(trail_main, r_main, "honey", seg=10)
    jk.add_sphere((0.010, 0.010, 0.010), trail_main[0], "honey", seg=8, rings=5)

    # Bright ivory comet ribbon curving smoothly right above the honey arc
    trail_ivory_ctrl = [
        (-0.21, 0.68, -0.040),
        (-0.12, 0.69, -0.015),
        (-0.02, 0.61, 0.008),
        (0.06, 0.49, 0.020),
    ]
    trail_ivory = _catmull_rom(trail_ivory_ctrl, 12)
    r_ivory = [0.006 + 0.028 * (k / 11.0) ** 1.05 for k in range(12)]
    jk.add_tube_path(trail_ivory, r_ivory, "ivory", seg=8)
    jk.add_sphere((0.008, 0.008, 0.008), trail_ivory[0], "ivory", seg=8, rings=5)

    # Lower warm ivory speed arc hugging the curve
    trail_low_ctrl = [
        (-0.19, 0.54, -0.048),
        (-0.10, 0.55, -0.022),
        (-0.01, 0.50, 0.002),
        (0.05, 0.45, 0.012),
    ]
    trail_low = _catmull_rom(trail_low_ctrl, 11)
    r_low = [0.005 + 0.020 * (k / 10.0) for k in range(11)]
    jk.add_tube_path(trail_low, r_low, "ivory", seg=8)
    jk.add_sphere((0.006, 0.006, 0.006), trail_low[0], "ivory", seg=8, rings=5)

    # Sparkle starlets flanking the shooting star arc for crisp silhouette balance
    jk.add_star_3d((-0.20, 0.46, 0.02), 0.042, 0.018, 0.036, 4, "BrassMetal", rot_g=(0, 0, 0.15))
    jk.add_star_3d((0.20, 0.67, 0.02), 0.038, 0.016, 0.034, 4, "honey", rot_g=(0, 0, -0.15))

    # Plump golden honey 5-point shooting star + BrassMetal core star + ivory/brass center stud
    _add_plump_star(star_pos, 0.215, 0.108, 0.115, 5, "honey", rot_g=star_rot, smooth=True)
    jk.add_star_3d((star_pos[0], star_pos[1], star_pos[2] + 0.036), 0.128, 0.060, 0.082, 5, "BrassMetal", rot_g=star_rot, smooth=False)
    jk.add_sphere((0.028, 0.028, 0.020), (star_pos[0], star_pos[1], star_pos[2] + 0.062), "ivory", seg=10, rings=6)

    # 2. Symmetrical Plump Golden Wheat Wreath + Base Leaves
    _add_wheat_ear(-1)
    _add_wheat_ear(1)

    # 3. Symmetrical Twin Ribbons ("periwinkle" + "sea_teal") & Center "coral" Ribbon Knot
    for side in (-1, 1):
        peri_ctrl = [
            (side * 0.01, 0.125, 0.074),
            (side * 0.14, 0.080, 0.088),
            (side * 0.28, 0.095, 0.056),
            (side * 0.41, 0.155, 0.015),
        ]
        peri_pts = _catmull_rom(peri_ctrl, 11)
        peri_w = [0.064 + 0.024 * (k / 10.0) for k in range(11)]
        peri_t = [0.032 - 0.006 * (k / 10.0) for k in range(11)]
        _add_ribbon_band(peri_pts, peri_w, peri_t, "periwinkle", swallowtail=True, smooth=True)

        teal_ctrl = [
            (side * 0.01, 0.095, 0.048),
            (side * 0.13, 0.030, 0.064),
            (side * 0.26, 0.015, 0.038),
            (side * 0.36, 0.055, -0.005),
        ]
        teal_pts = _catmull_rom(teal_ctrl, 11)
        teal_w = [0.056 + 0.022 * (k / 10.0) for k in range(11)]
        teal_t = [0.028 - 0.006 * (k / 10.0) for k in range(11)]
        _add_ribbon_band(teal_pts, teal_w, teal_t, "sea_teal", swallowtail=True, smooth=True)

    # Plump rounded coral center ribbon knot + sculpted side knot folds
    jk.add_sphere((0.068, 0.058, 0.048), (0.0, 0.115, 0.092), "coral", seg=14, rings=8)
    jk.add_torus(0.042, 0.018, (0.0, 0.115, 0.088), "coral", major_seg=14, minor_seg=8, rot_g=(0.0, 0.0, math.pi * 0.5), scale_xyz=(0.82, 1.12, 1.18))
    jk.add_sphere((0.030, 0.046, 0.038), (-0.052, 0.112, 0.082), "coral", seg=10, rings=6, rot_g=(0, 0, 0.2))
    jk.add_sphere((0.030, 0.046, 0.038), (0.052, 0.112, 0.082), "coral", seg=10, rings=6, rot_g=(0, 0, -0.2))

    jk.finalize_ui_icon("ui_emblem", OUT_DIR, target_span=0.95)


def build_ui_pin():
    """ui_pin: 旅行地图用黄铜珊瑚红图钉，中心天蓝小星星造型."""
    jk.clear_scene()

    # Align pushpin head face cleanly toward camera (0, 0.30, 1) -> ~15 deg upward pitch
    head_center = (0.0, 0.65, 0.00)
    head_rot = (math.radians(-15), 0.0, 0.0)
    head_tilt_m = jk.g2b_rot(head_rot).to_matrix()
    face_rot = _compose_rot_g(head_rot, (math.pi * 0.5, 0.0, 0.0))

    def in_head(lx, ly, lz):
        vb = head_tilt_m @ jk.g2b(lx, ly, lz)
        return (
            head_center[0] + vb.x,
            head_center[1] + vb.z,
            head_center[2] - vb.y,
        )

    # 1. Tapered gleaming BrassMetal pin spike grounded cleanly at Y = 0.0, centered at X = 0.0
    spike_prof = [
        (0.000, 0.005),
        (0.025, 0.015),
        (0.165, 0.027),
        (0.315, 0.039),
        (0.348, 0.048),
        (0.362, 0.084),
        (0.398, 0.088),
        (0.420, 0.062),
    ]
    jk.add_lathe(spike_prof, (0.0, 0.0, -0.02), "BrassMetal", seg=22)
    jk.add_sphere((0.008, 0.008, 0.008), (0.0, 0.006, -0.02), "BrassMetal", seg=10, rings=6)
    jk.add_torus(0.078, 0.018, (0.0, 0.378, -0.02), "BrassMetal", major_seg=22, minor_seg=10)

    # 2. Plump Coral / Tomato Enamel Circular Pushpin Head
    # Back rounded tomato-red dome & waist (max local Z = -0.055 + 0.080 = +0.025)
    jk.add_sphere((0.292, 0.292, 0.080), in_head(0.0, 0.0, -0.055), "tomato", seg=32, rings=14, rot_g=head_rot)
    # Plump coral enamel collar body (local Z from -0.035 to +0.033)
    jk.add_cyl(
        0.294,
        0.284,
        0.068,
        in_head(0.0, 0.0, -0.001),
        "coral",
        seg=32,
        rot_g=face_rot,
        bevel_caps=0.020,
    )

    # 3. Recessed Ivory Circular Inner Well (local Z from +0.031 to +0.049 — cleanly in front of coral!)
    jk.add_cyl(
        0.205,
        0.205,
        0.018,
        in_head(0.0, 0.0, 0.040),
        "ivory",
        seg=28,
        rot_g=face_rot,
        bevel_caps=0.004,
    )

    # 4. Chunky Beveled BrassMetal Bezel Ring framing the recessed ivory well (local Z centered at +0.048)
    jk.add_torus(
        0.222,
        0.032,
        in_head(0.0, 0.0, 0.048),
        "BrassMetal",
        major_seg=34,
        minor_seg=14,
        rot_g=face_rot,
        scale_xyz=(1.0, 1.0, 0.90),
    )

    # 5. Bright Raised Sky-Blue (#74B9F2) 5-Point 3D Star in the center of the ivory well
    _add_plump_star(in_head(0.0, 0.0, 0.060), 0.155, 0.076, 0.054, 5, "sky", rot_g=head_rot, smooth=True)
    jk.add_star_3d(in_head(0.0, 0.0, 0.076), 0.114, 0.052, 0.046, 5, "sky", rot_g=head_rot, smooth=False)

    jk.finalize_ui_icon("ui_pin", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_emblem()
    build_ui_pin()

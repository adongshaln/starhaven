"""Group J Batch 2 — Tools 6 Icons:
ui_can, ui_sickle, ui_soil, ui_plot, ui_basket, ui_altar.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/J/source/build_j_tools.py"
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/J/source")
import j_kit as jk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/J"


def _catmull_rom(ctrl, n_out=20):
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
                (2 * p1[c])
                + (-p0[c] + p2[c]) * t
                + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t2
                + (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t3
            )
            pt.append(v)
        pts.append(tuple(pt))
    return pts


def _interp_vals(vals, n_out):
    if not isinstance(vals, (list, tuple)):
        return [float(vals)] * n_out
    if len(vals) == n_out:
        return [float(v) for v in vals]
    out = []
    for k in range(n_out):
        u = k / max(1, n_out - 1)
        f = u * (len(vals) - 1)
        i = min(len(vals) - 2, int(f))
        t = f - i
        out.append(float(vals[i]) * (1.0 - t) + float(vals[i + 1]) * t)
    return out


def _add_ribbon_strip(pts_g, half_w, thickness, color_or_mat, up_hint_g=(0, 0, 1)):
    """Build a solid 3D ribbon strip along pts_g with width along binormal and thickness along normal."""
    pts = [jk.g2b(*p) for p in pts_g]
    up_h = jk.g2b(*up_hint_g).normalized()
    n_pts = len(pts)
    hw_list = _interp_vals(half_w, n_pts)
    th_list = _interp_vals(thickness, n_pts)
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == n_pts - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = ((pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized())
            t = t.normalized() if t.length > 1e-6 else (pts[i] - pts[i - 1]).normalized()
        side = up_h - t * up_h.dot(t)
        if side.length < 1e-4:
            side = Vector((0, 1, 0)).cross(t)
        side.normalize()
        norm = t.cross(side).normalized()
        hw = hw_list[i]
        ht = th_list[i] * 0.5
        v0 = bm.verts.new(p - side * hw - norm * ht)
        v1 = bm.verts.new(p + side * hw - norm * ht)
        v2 = bm.verts.new(p + side * hw + norm * ht)
        v3 = bm.verts.new(p - side * hw + norm * ht)
        rings.append((v0, v1, v2, v3))

    for i in range(n_pts - 1):
        a0, a1, a2, a3 = rings[i]
        b0, b1, b2, b3 = rings[i + 1]
        bm.faces.new((a0, a1, b1, b0))
        bm.faces.new((a1, a2, b2, b1))
        bm.faces.new((a2, a3, b3, b2))
        bm.faces.new((a3, a0, b0, b3))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return jk._commit_bmesh("JRibbon", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=True)


# ---------------------------------------------------------------------------
# 1. ui_can.glb (湖蓝长嘴水壶)
# ---------------------------------------------------------------------------
def build_ui_can():
    """ui_can: Plump lake-blue watering can with ivory collar/hood, arched handle, +X spout & brass rose."""
    jk.clear_scene()
    cx = -0.10

    # Tapered plump lake-blue body
    body_prof = [
        (0.00, 0.185),
        (0.025, 0.215),
        (0.09, 0.228),
        (0.24, 0.205),
        (0.36, 0.172),
        (0.39, 0.165),
    ]
    jk.add_lathe(body_prof, (cx, 0.0, 0.0), "lake_blue", seg=24)

    # Subtle sea-teal base band & mid decorative rib
    jk.add_torus(0.205, 0.018, (cx, 0.022, 0.0), "sea_teal", major_seg=24, minor_seg=8)
    jk.add_torus(0.222, 0.012, (cx, 0.135, 0.0), "sea_teal", major_seg=24, minor_seg=8)

    # Dark interior water-well disc inside top opening
    jk.add_cyl(0.152, 0.152, 0.02, (cx, 0.365, 0.0), "deep_navy", seg=20, bevel_caps=0.002)

    # Ivory rolled collar rim
    jk.add_torus(0.172, 0.024, (cx, 0.395, 0.0), "ivory", major_seg=24, minor_seg=10)

    # Ivory splash hood covering front (+X) half of the top opening
    bm_hood = bmesh.new()
    n_u, n_v = 14, 7
    grid = []
    for iv in range(n_v):
        fv = iv / (n_v - 1)
        phi = fv * math.pi * 0.48
        r_ring = 0.172 * math.cos(phi)
        y_ring = 0.395 + 0.068 * math.sin(phi)
        row = []
        for iu in range(n_u):
            ang = -math.pi * 0.52 + (iu / (n_u - 1)) * math.pi * 1.04
            x = cx + r_ring * math.cos(ang)
            z = r_ring * math.sin(ang)
            row.append(bm_hood.verts.new(jk.g2b(x, y_ring, z)))
        grid.append(row)
    for iv in range(n_v - 1):
        for iu in range(n_u - 1):
            bm_hood.faces.new((grid[iv][iu], grid[iv][iu + 1], grid[iv + 1][iu + 1], grid[iv + 1][iu]))
    # Solidify hood slightly downward for crisp rim thickness
    bmesh.ops.solidify(bm_hood, geom=list(bm_hood.faces), thickness=0.022)
    jk._commit_bmesh("CanHood", bm_hood, (0, 0, 0), (0, 0, 0), "ivory", smooth=True)

    # Chunky arched top + rear handle
    handle_ctrl = [
        (cx + 0.06, 0.43, 0.0),
        (cx - 0.02, 0.56, 0.0),
        (cx - 0.21, 0.54, 0.0),
        (cx - 0.30, 0.37, 0.0),
        (cx - 0.29, 0.19, 0.0),
        (cx - 0.19, 0.10, 0.0),
    ]
    handle_pts = _catmull_rom(handle_ctrl, 20)
    handle_rad = [0.032 + 0.006 * math.sin(math.pi * k / 19.0) for k in range(20)]
    jk.add_tube_path(handle_pts, handle_rad, "sea_teal", seg=12)
    # Ivory grip sleeve on top arch + BrassMetal mount collars
    grip_pts = handle_pts[3:10]
    jk.add_tube_path(grip_pts, 0.041, "ivory", seg=12)
    jk.add_sphere((0.040, 0.040, 0.040), handle_pts[0], "BrassMetal", seg=10, rings=6)
    jk.add_sphere((0.040, 0.040, 0.040), handle_pts[-1], "BrassMetal", seg=10, rings=6)

    # Long upward-angled conical spout pointing +X
    spout_ctrl = [
        (cx + 0.14, 0.10, 0.0),
        (cx + 0.25, 0.18, 0.0),
        (cx + 0.36, 0.29, 0.0),
        (cx + 0.47, 0.41, 0.0),
    ]
    spout_pts = _catmull_rom(spout_ctrl, 16)
    spout_rad = [0.066 - 0.034 * (k / 15.0) for k in range(16)]
    jk.add_tube_path(spout_pts, spout_rad, "lake_blue", seg=16)
    # Base flange collar where spout meets can body
    jk.add_sphere((0.078, 0.082, 0.078), (cx + 0.165, 0.125, 0.0), "sea_teal", seg=14, rings=8)

    # Small reinforcing stay strut between upper body & mid-spout
    jk.add_tube_path(
        [(cx + 0.14, 0.35, 0.0), (cx + 0.23, 0.30, 0.0), (cx + 0.31, 0.26, 0.0)],
        [0.018, 0.015, 0.018],
        "BrassMetal",
        seg=10,
    )

    # Flared gleaming BrassMetal sprinkler rose head
    rose_pos = (cx + 0.505, 0.445, 0.0)
    rose_rot = (0.0, 0.0, -math.radians(46))
    rose_prof = [
        (-0.045, 0.034),
        (-0.015, 0.056),
        (0.022, 0.095),
        (0.036, 0.098),
        (0.050, 0.078),
        (0.060, 0.038),
        (0.064, 0.004),
    ]
    jk.add_lathe(rose_prof, rose_pos, "BrassMetal", seg=20, rot_g=rose_rot)
    # Brass neck ring just before rose
    jk.add_cyl(0.042, 0.042, 0.022, (cx + 0.465, 0.405, 0.0), "BrassMetal", seg=16, rot_g=rose_rot, bevel_caps=0.005)

    # Perforated nozzle dots on the rose dome (oriented along rose normal)
    rm = jk.g2b_rot(rose_rot).to_matrix()
    dot_offsets = [(0.0, 0.0)]
    for i in range(6):
        a = i * math.pi / 3.0
        dot_offsets.append((0.048 * math.cos(a), 0.048 * math.sin(a)))
    for dx, dz in dot_offsets:
        r2 = dx * dx + dz * dz
        dy_local = 0.060 - r2 * 2.2
        local_b = Vector((dx, -dz, dy_local))
        world_b = jk.g2b(*rose_pos) + rm @ local_b
        world_g = (world_b.x, world_b.z, -world_b.y)
        jk.add_sphere((0.010, 0.010, 0.010), world_g, "deep_navy", seg=8, rings=5)

    jk.finalize_ui_icon("ui_can", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 2. ui_sickle.glb (金麦穗与小弧形农具)
# ---------------------------------------------------------------------------
def build_ui_sickle():
    """ui_sickle: Plump sheaf of 3 golden wheat ears cinched in coral, crossed by a curved harvesting sickle."""
    jk.clear_scene()

    # Wheat sheaf leaned along ~+26 deg (bottom-left to top-right)
    sheaf_tilt = -math.radians(24)
    sheaf_rm = Matrix.Rotation(sheaf_tilt, 3, "Y")  # Godot Z-rot -> Blender -Y rot

    def sheaf_pt(x, y, z):
        v = sheaf_rm @ jk.g2b(x, y, z)
        return (v.x, v.z, -v.y)

    # 3 golden honey stalks + sculpted wheat heads (fanned cleanly for 48px clarity)
    stalk_specs = [
        (-0.105, -0.025, 0.015),  # left ear
        (0.000, 0.045, -0.020),   # center tall ear
        (0.105, -0.020, 0.015),   # right ear
    ]
    for sx, sy_off, sz in stalk_specs:
        ctrl = [
            sheaf_pt(sx * 0.55, -0.34, sz),
            sheaf_pt(sx * 0.25, -0.10, sz * 0.6),
            sheaf_pt(sx * 0.50, 0.10, sz * 0.6),
            sheaf_pt(sx * 1.18, 0.34 + sy_off, sz),
        ]
        pts = _catmull_rom(ctrl, 12)
        jk.add_tube_path(pts, _interp_vals([0.022, 0.020, 0.018, 0.014], len(pts)), "honey", seg=8)

        # Head direction vector near top of stalk
        p_base = Vector(sheaf_pt(sx * 0.82, 0.14 + sy_off * 0.5, sz))
        p_tip = Vector(sheaf_pt(sx * 1.28, 0.42 + sy_off, sz))
        head_dir = (p_tip - p_base).normalized()
        tilt_ang = math.atan2(-head_dir.x, head_dir.y)

        # 5 alternating pairs of plump golden wheat kernels + top terminal kernel
        n_tiers = 5
        for ti in range(n_tiers):
            u = ti / (n_tiers - 1)
            center_k = p_base.lerp(p_tip, 0.12 + 0.72 * u)
            k_scale = 1.0 - 0.24 * u
            for side in (-1, 1):
                ang_k = tilt_ang + side * math.radians(34)
                off_x = side * 0.032 * k_scale
                kp = (center_k.x + off_x, center_k.y + u * 0.01, center_k.z + side * 0.008)
                jk.add_sphere(
                    (0.030 * k_scale, 0.054 * k_scale, 0.030 * k_scale),
                    kp,
                    "honey" if (ti + (1 if side > 0 else 0)) % 2 == 0 else "BrassMetal",
                    seg=8,
                    rings=5,
                    rot_g=(0.0, 0.0, ang_k),
                )
        # Terminal top kernel + sturdy short golden awn spike
        jk.add_sphere((0.026, 0.050, 0.026), tuple(p_tip), "honey", seg=8, rings=5, rot_g=(0, 0, tilt_ang))
        awn_top = p_tip + head_dir * 0.075
        jk.add_tube_path([tuple(p_tip), tuple(awn_top)], [0.012, 0.004], "honey", seg=6)

    # Coral cinch band around the sheaf waist
    waist_pos = sheaf_pt(0.0, -0.09, 0.0)
    jk.add_torus(0.072, 0.028, waist_pos, "coral", major_seg=18, minor_seg=8, rot_g=(0, 0, sheaf_tilt))
    jk.add_sphere((0.035, 0.030, 0.030), sheaf_pt(0.03, -0.09, 0.068), "coral", seg=10, rings=6)
    # Two short coral ribbon tails
    jk.add_tube_path([sheaf_pt(0.03, -0.09, 0.068), sheaf_pt(0.11, -0.17, 0.075)], [0.020, 0.012], "coral", seg=8)
    jk.add_tube_path([sheaf_pt(0.03, -0.09, 0.068), sheaf_pt(0.05, -0.20, 0.070)], [0.020, 0.012], "coral", seg=8)

    # Lush green leaves framing lower sheaf
    jk.add_leaf_3d(sheaf_pt(-0.04, -0.12, 0.03), -2.4, 0.55, 0.25, 0.11, 0.026, 0.14, "leaf", seg_len=5)
    jk.add_leaf_3d(sheaf_pt(0.04, -0.13, 0.03), -0.45, 0.45, 0.24, 0.105, 0.026, 0.14, "sprout", seg_len=5)

    # --- Cute Curved Harvesting Sickle crossing boldly in front (+Z) ---
    # Turned warm_wood handle at bottom-right (+X, -Y)
    handle_pos = (0.21, -0.21, 0.11)
    handle_rot = (math.radians(6), 0.0, math.radians(28))
    handle_prof = [
        (-0.14, 0.038),
        (-0.11, 0.050),
        (-0.06, 0.036),
        (0.02, 0.046),
        (0.09, 0.038),
        (0.11, 0.034),
    ]
    jk.add_lathe(handle_prof, handle_pos, "warm_wood", seg=16, rot_g=handle_rot)

    # BrassMetal ferrule collar at top of handle (tang emerges cleanly along handle axis!)
    h_rm = jk.g2b_rot(handle_rot).to_matrix()
    ferrule_b = jk.g2b(*handle_pos) + h_rm @ Vector((0, 0, 0.125))
    ferrule_g = (ferrule_b.x, ferrule_b.z, -ferrule_b.y)
    jk.add_cyl(0.038, 0.032, 0.056, ferrule_g, "BrassMetal", seg=16, rot_g=handle_rot, bevel_caps=0.008)

    tang_end_b = jk.g2b(*handle_pos) + h_rm @ Vector((0, 0, 0.185))
    tang_end_g = (tang_end_b.x, tang_end_b.z, -tang_end_b.y)
    jk.add_tube_path([ferrule_g, tang_end_g], [0.022, 0.022], "steel", seg=10)

    # Curved glossy crescent sickle blade anchored directly to tang_end_g, sweeping up-left!
    bm_blade = bmesh.new()
    n_arc = 22
    arc_cx, arc_cy, arc_cz = -0.05, 0.035, tang_end_g[2]
    # Compute start angle so r_outer at start hits tang_end_g seamlessly
    dx_t = tang_end_g[0] - arc_cx
    dy_t = tang_end_g[1] - arc_cy
    ang_start = math.degrees(math.atan2(dy_t, dx_t))
    r_base = math.hypot(dx_t, dy_t)
    sections = []
    inner_edge_pts = []
    for i in range(n_arc):
        u = i / (n_arc - 1)
        ang = math.radians(ang_start + 178 * u)
        if u < 0.14:
            w = 0.030 + 0.068 * (u / 0.14)
        else:
            w = 0.098 * math.sin(min(1.0, (1.0 - (u - 0.14) / 0.86) * 0.88 + 0.12) * math.pi * 0.5)
        w = max(0.003, w)
        r_outer = r_base + 0.024 * math.sin(u * math.pi)
        r_inner = r_outer - w
        thick = 0.024 * (1.0 - 0.72 * (u ** 1.4))

        ux, uy = math.cos(ang), math.sin(ang)
        p_out = jk.g2b(arc_cx + r_outer * ux, arc_cy + r_outer * uy, arc_cz)
        p_mid = jk.g2b(arc_cx + (r_outer - w * 0.35) * ux, arc_cy + (r_outer - w * 0.35) * uy, arc_cz)
        p_in = jk.g2b(arc_cx + r_inner * ux, arc_cy + r_inner * uy, arc_cz)
        if i >= 1:
            inner_edge_pts.append((arc_cx + r_inner * ux, arc_cy + r_inner * uy, arc_cz))

        dz = Vector((0, -1, 0))
        v_of = bm_blade.verts.new(p_out + dz * (thick * 0.5))
        v_ob = bm_blade.verts.new(p_out - dz * (thick * 0.5))
        v_mf = bm_blade.verts.new(p_mid + dz * (thick * 0.75))
        v_mb = bm_blade.verts.new(p_mid - dz * (thick * 0.75))
        v_in = bm_blade.verts.new(p_in)
        sections.append((v_of, v_mf, v_in, v_mb, v_ob))

    for i in range(n_arc - 1):
        s0, s1 = sections[i], sections[i + 1]
        for j in range(5):
            nj = (j + 1) % 5
            bm_blade.faces.new((s0[j], s0[nj], s1[nj], s1[j]))
    bm_blade.faces.new(list(reversed(sections[0])))
    bm_blade.faces.new(sections[-1])
    jk._commit_bmesh("SickleBlade", bm_blade, (0, 0, 0), (0, 0, 0), "slate_light", smooth=True)

    # Bright ivory honed inner cutting edge + steel spine trim
    jk.add_tube_path(
        inner_edge_pts,
        [0.010 * (1.0 - 0.65 * k / max(1, len(inner_edge_pts) - 1)) for k in range(len(inner_edge_pts))],
        "ivory",
        seg=8,
    )

    jk.finalize_ui_icon("ui_sickle", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 3. ui_soil.glb (堆肥袋里探出新芽)
# ---------------------------------------------------------------------------
def build_ui_soil():
    """ui_soil: Plump kraft compost sack with folded cuff, navy seam, leaf badge, dark soil & bold 2-leaf sprout."""
    jk.clear_scene()

    # Sculpted plump pillowy kraft sack body (y = 0.0 .. 0.44)
    bm_bag = bmesh.new()
    n_seg = 24
    # Profile: (y, rx, rz, pinch)
    prof = [
        (0.00, 0.20, 0.12, 0.14),
        (0.05, 0.26, 0.17, 0.10),
        (0.16, 0.28, 0.19, 0.06),
        (0.28, 0.25, 0.165, 0.04),
        (0.38, 0.21, 0.14, 0.02),
        (0.43, 0.22, 0.145, 0.00),
    ]
    rings = []
    for y_val, rx, rz, sq in prof:
        ring = []
        for i in range(n_seg):
            ang = 2.0 * math.pi * i / n_seg
            ca, sa = math.cos(ang), math.sin(ang)
            # Subtle boxy pillow corners near bottom
            corner = 1.0 + sq * (abs(math.sin(2.0 * ang)) ** 1.4)
            x = rx * ca * corner
            z = rz * sa * corner
            ring.append(bm_bag.verts.new(jk.g2b(x, y_val, z)))
        rings.append(ring)
    bm_bag.faces.new(list(reversed(rings[0])))
    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for i in range(n_seg):
            ni = (i + 1) % n_seg
            bm_bag.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    bm_bag.faces.new(rings[-1])
    jk._commit_bmesh("SoilBag", bm_bag, (0, 0, 0), (0, 0, 0), "kraft", smooth=True)

    # Folded wavy cuff rim around open top (y ~ 0.43)
    cuff_pts = []
    n_cuff = 26
    for i in range(n_cuff):
        ang = 2.0 * math.pi * i / n_cuff
        wave = 0.012 * math.sin(4.0 * ang)
        cuff_pts.append((0.222 * math.cos(ang), 0.430 + wave, 0.148 * math.sin(ang)))
    cuff_pts.append(cuff_pts[0])
    jk.add_tube_path(cuff_pts, 0.032, "warm_wood", seg=10, cap_ends=False)

    # Deep navy stitched accent seams tucked neatly on front-left/right seam lines
    for side in (-1, 1):
        for k in range(5):
            yy = 0.08 + k * 0.068
            rx_s = (0.268 - 0.042 * (k / 4.0)) * 0.96
            jk.add_box((0.016, 0.028, 0.018), (side * rx_s, yy, 0.038), "deep_navy", rot_g=(0, 0, side * 0.12), bevel=0.005, bevel_seg=1)

    # Stitched cuff dashes across front below rim
    for k in range(-3, 4):
        sx = 0.222 * math.sin(k * 0.22)
        sz = 0.150 * math.cos(k * 0.22)
        jk.add_box((0.026, 0.014, 0.016), (sx, 0.375, sz), "deep_navy", rot_g=(0, -k * 0.22, 0), bevel=0.004, bevel_seg=1)

    # Subtle ivory medallion patch + clear flat-facing leaf emblem on front belly (NO text)
    jk.add_cyl(0.118, 0.118, 0.024, (0.0, 0.20, 0.182), "ivory", seg=20, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.008)
    jk.add_torus(0.114, 0.010, (0.0, 0.20, 0.192), "deep_navy", major_seg=20, minor_seg=6, rot_g=(math.pi * 0.5, 0, 0))
    # Sculpted front-facing 3D leaf badge (tilted flat toward +Z camera)
    jk.add_sphere((0.048, 0.072, 0.016), (-0.012, 0.205, 0.202), "leaf", seg=10, rings=6, rot_g=(0.0, 0.0, 0.35))
    jk.add_sphere((0.034, 0.052, 0.016), (0.028, 0.185, 0.204), "sprout", seg=10, rings=6, rot_g=(0.0, 0.0, -0.55))
    jk.add_tube_path([(-0.01, 0.145, 0.208), (0.0, 0.215, 0.210)], [0.008, 0.006], "leaf", seg=6)

    # Rich dark compost mound peeking out the open top
    compost_clods = [
        (0.00, 0.46, 0.00, 0.145, 0.085, 0.115, "compost"),
        (-0.10, 0.44, 0.03, 0.082, 0.062, 0.072, "compost"),
        (0.10, 0.44, 0.02, 0.085, 0.065, 0.072, "bark"),
        (-0.04, 0.48, 0.06, 0.068, 0.055, 0.060, "bark"),
        (0.05, 0.47, -0.05, 0.070, 0.055, 0.060, "compost"),
    ]
    for x, y, z, rx, ry, rz, col in compost_clods:
        jk.add_sphere((rx, ry, rz), (x, y, z), col, seg=12, rings=8)

    # Bright lush 2-leaf green seedling emerging boldly from the top
    stem_pts = _catmull_rom([(0.0, 0.47, 0.01), (0.015, 0.56, 0.02), (0.00, 0.65, 0.03)], 10)
    jk.add_tube_path(stem_pts, _interp_vals([0.028, 0.024, 0.020], len(stem_pts)), "sprout", seg=10)
    # Right lush bright sprout leaf
    jk.add_leaf_3d((0.00, 0.63, 0.03), -0.22, 0.42, 0.28, 0.16, 0.042, 0.18, "sprout", seg_len=6)
    # Left lush leaf
    jk.add_leaf_3d((0.00, 0.64, 0.03), -2.85, 0.52, 0.26, 0.15, 0.040, 0.18, "leaf", seg_len=6)
    # Tiny central shoot bud
    jk.add_sphere((0.024, 0.036, 0.024), (0.0, 0.675, 0.035), "sprout", seg=10, rings=6)

    jk.finalize_ui_icon("ui_soil", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 4. ui_plot.glb (黄黑卷尺量地配木桩)
# ---------------------------------------------------------------------------
def build_ui_plot():
    """ui_plot: Chunky honey & navy tape measure housing pulling out a ticked tape ribbon to a coral-tied wooden stake."""
    jk.clear_scene()

    # Left: Chunky rounded rubberized tape measure housing
    hx, hy, hz = -0.24, 0.20, 0.02
    # Main honey body
    jk.add_box((0.29, 0.27, 0.16), (hx, hy, hz), "honey", bevel=0.055, bevel_seg=3)
    # Deep navy rubberized armor shell wrapping top, rear (-X), and bottom
    jk.add_box((0.22, 0.30, 0.175), (hx - 0.055, hy, hz), "deep_navy", bevel=0.058, bevel_seg=3)
    jk.add_box((0.24, 0.08, 0.175), (hx + 0.02, hy + 0.11, hz), "deep_navy", bevel=0.032, bevel_seg=2)
    # Center navy hub dial + steel thumb-lock switch + mouth slot
    jk.add_cyl(0.072, 0.072, 0.182, (hx - 0.01, hy - 0.005, hz), "deep_navy", seg=18, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.012)
    jk.add_cyl(0.038, 0.038, 0.195, (hx - 0.01, hy - 0.005, hz), "BrassMetal", seg=14, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.008)
    jk.add_box((0.065, 0.042, 0.065), (hx + 0.105, hy + 0.105, hz), "steel", rot_g=(0, 0, -0.45), bevel=0.012, bevel_seg=2)
    jk.add_box((0.032, 0.055, 0.10), (hx + 0.145, hy - 0.085, hz), "deep_navy", bevel=0.008, bevel_seg=1)

    # Right: Tilted pointed warm_wood survey stake (x ~ +0.25) — all parts strictly coaxial along stake_rm!
    stake_tilt = -math.radians(13)
    stake_center = (0.25, 0.32, -0.02)
    stake_rm = jk.g2b_rot((0, 0, stake_tilt)).to_matrix()

    def stake_pt(local_y):
        wb = jk.g2b(*stake_center) + stake_rm @ Vector((0.0, 0.0, local_y))
        return (wb.x, wb.z, -wb.y)

    # Main post shaft, coaxial dark bark top cap, and coaxial pointed pyramid tip
    jk.add_box((0.105, 0.42, 0.105), stake_center, "warm_wood", rot_g=(0, 0, stake_tilt), bevel=0.014, bevel_seg=2)
    jk.add_box((0.114, 0.038, 0.114), stake_pt(0.205), "bark", rot_g=(0, 0, stake_tilt), bevel=0.010, bevel_seg=2)
    jk.add_cyl(0.008, 0.058, 0.16, stake_pt(-0.285), "warm_wood", seg=4, rot_g=(0, math.pi * 0.25, stake_tilt), bevel_caps=0.002)

    # Bright coral ribbon tied coaxially around upper stake + fluttering ribbon tails
    tie_g = stake_pt(0.13)
    jk.add_torus(0.068, 0.024, tie_g, "coral", major_seg=16, minor_seg=8, rot_g=(0, 0, stake_tilt), scale_xyz=(1.05, 1.0, 1.05))
    knot_g = (tie_g[0] + 0.050, tie_g[1], tie_g[2] + 0.048)
    jk.add_sphere((0.028, 0.028, 0.028), knot_g, "coral", seg=10, rings=6)
    tail1 = _catmull_rom([
        knot_g,
        (knot_g[0] + 0.070, knot_g[1] + 0.035, knot_g[2] + 0.010),
        (knot_g[0] + 0.130, knot_g[1] - 0.020, knot_g[2] + 0.000),
    ], 10)
    tail2 = _catmull_rom([
        knot_g,
        (knot_g[0] + 0.060, knot_g[1] - 0.055, knot_g[2] + 0.005),
        (knot_g[0] + 0.110, knot_g[1] - 0.120, knot_g[2] - 0.010),
    ], 10)
    _add_ribbon_strip(tail1, [0.018, 0.022, 0.014], 0.010, "coral", up_hint_g=(0, 1, 0))
    _add_ribbon_strip(tail2, [0.016, 0.020, 0.012], 0.010, "coral", up_hint_g=(0, 1, 0))

    # Curved honey tape ribbon pulling out from housing across to stake (zero digits!)
    hook_anchor = stake_pt(-0.15)
    tape_ctrl = [
        (hx + 0.14, hy - 0.085, hz + 0.01),
        (-0.02, 0.085, 0.06),
        (0.10, 0.095, 0.055),
        (hook_anchor[0] - 0.045, hook_anchor[1], 0.040),
    ]
    tape_pts = _catmull_rom(tape_ctrl, 18)
    _add_ribbon_strip(tape_pts, 0.046, 0.015, "honey", up_hint_g=(0, 1, 0))

    # Crisp deep_navy tick marks along upper front of tape ribbon (no digits!)
    for idx in range(2, len(tape_pts) - 1):
        p_prev = Vector(tape_pts[idx - 1])
        p_cur = Vector(tape_pts[idx])
        p_next = Vector(tape_pts[idx + 1])
        tang = (p_next - p_prev).normalized()
        ang_z = math.atan2(tang.y, tang.x)
        tall = (idx % 3 == 0)
        tick_h = 0.036 if tall else 0.022
        tick_w = 0.013 if tall else 0.010
        jk.add_box(
            (tick_w, tick_h, 0.018),
            (p_cur.x, p_cur.y + 0.022 - tick_h * 0.25, p_cur.z + 0.013),
            "deep_navy",
            rot_g=(0, 0, ang_z),
            bevel=0.002,
            bevel_seg=1,
        )

    # Steel hook tab at end of tape meeting the wooden stake
    end_p = tape_pts[-1]
    jk.add_box((0.026, 0.096, 0.028), (end_p[0] + 0.010, end_p[1], end_p[2]), "steel", rot_g=(0, 0, stake_tilt), bevel=0.006, bevel_seg=1)

    jk.finalize_ui_icon("ui_plot", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 5. ui_basket.glb (丰收竹篮装几种蔬果)
# ---------------------------------------------------------------------------
def _add_ribbed_pumpkin(center_g, radius=0.145, color="coral"):
    bm = bmesh.new()
    u_seg, v_seg = 24, 10
    rings = []
    for iv in range(1, v_seg):
        phi = math.pi * iv / v_seg
        sp, cp = math.sin(phi), math.cos(phi)
        ring = []
        for iu in range(u_seg):
            theta = 2.0 * math.pi * iu / u_seg
            lobe = 1.0 + 0.125 * abs(math.cos(4.0 * theta))
            r = radius * sp * lobe
            y = -radius * 0.78 * cp
            ring.append(bm.verts.new(jk.g2b(r * math.cos(theta), y, r * math.sin(theta))))
        rings.append(ring)
    bot_v = bm.verts.new(jk.g2b(0, -radius * 0.72, 0))
    top_v = bm.verts.new(jk.g2b(0, radius * 0.68, 0))
    for iu in range(u_seg):
        ni = (iu + 1) % u_seg
        bm.faces.new((bot_v, rings[0][ni], rings[0][iu]))
        bm.faces.new((top_v, rings[-1][iu], rings[-1][ni]))
    for iv in range(len(rings) - 1):
        r0, r1 = rings[iv], rings[iv + 1]
        for iu in range(u_seg):
            ni = (iu + 1) % u_seg
            bm.faces.new((r0[iu], r0[ni], r1[ni], r1[iu]))
    jk._commit_bmesh("Pumpkin", bm, center_g, (0.18, 0.10, 0.15), color, smooth=True)
    # Curved pumpkin stem
    jk.add_tube_path(
        [
            (center_g[0] - 0.01, center_g[1] + radius * 0.60, center_g[2] + 0.01),
            (center_g[0] - 0.03, center_g[1] + radius * 0.90, center_g[2] + 0.02),
            (center_g[0] - 0.06, center_g[1] + radius * 1.04, center_g[2] + 0.01),
        ],
        [0.024, 0.018, 0.014],
        "bark",
        seg=7,
    )


def build_ui_basket():
    """ui_basket: Woven wicker bamboo basket overflowing with pumpkin, tomato, carrot, corn & leaves (<= 7000 tris)."""
    jk.clear_scene()

    # Tapered woven basket belly (y = 0.0 .. 0.34) with built-in horizontal weave ridges
    basket_prof = [
        (0.00, 0.21),
        (0.03, 0.24),
        (0.08, 0.265),
        (0.11, 0.282),
        (0.14, 0.278),
        (0.18, 0.305),
        (0.21, 0.300),
        (0.25, 0.328),
        (0.28, 0.322),
        (0.33, 0.342),
    ]
    jk.add_lathe(basket_prof, (0.0, 0.0, 0.0), "wicker", seg=22, scale_xz=(1.08, 0.92))

    # 10 vertical warm_wood weave ribs around outer basket wall
    for i in range(10):
        ang = 2.0 * math.pi * i / 10.0
        pts = []
        for k in range(5):
            u = k / 4.0
            y = 0.03 + 0.29 * u
            r = 0.24 + 0.105 * u
            pts.append((r * 1.08 * math.cos(ang), y, r * 0.92 * math.sin(ang)))
        jk.add_tube_path(pts, 0.013, "warm_wood", seg=6)

    # Dark compost/shadow bed inside basket rim so produce sits snugly
    jk.add_cyl(0.31, 0.31, 0.04, (0.0, 0.29, 0.0), "bark", seg=18, scale_xz=(1.06, 0.90), bevel_caps=0.004)

    # Braided collar rim (20 alternating rounded braid links)
    for i in range(20):
        ang = 2.0 * math.pi * i / 20.0
        bx = 0.345 * 1.08 * math.cos(ang)
        bz = 0.345 * 0.92 * math.sin(ang)
        col = "wicker" if i % 2 == 0 else "warm_wood"
        jk.add_sphere((0.036, 0.032, 0.048), (bx, 0.345, bz), col, seg=8, rings=6, rot_g=(0.0, -ang + 0.45, 0.35))

    # Arched bamboo basket handle rising high (y = 0.34 -> 0.72)
    h_ctrl = [
        (-0.36, 0.33, 0.0),
        (-0.34, 0.54, 0.0),
        (-0.18, 0.70, 0.0),
        (0.00, 0.74, 0.0),
        (0.18, 0.70, 0.0),
        (0.34, 0.54, 0.0),
        (0.36, 0.33, 0.0),
    ]
    h_pts = _catmull_rom(h_ctrl, 16)
    jk.add_tube_path(h_pts, 0.028, "warm_wood", seg=8)
    # Decorative wicker wrap at handle crown
    jk.add_tube_path(h_pts[6:10], 0.033, "wicker", seg=8)

    # --- Overflowing 3D Produce ---
    # 1. Ribbed coral pumpkin (left-front)
    _add_ribbed_pumpkin((-0.14, 0.39, 0.08), radius=0.142, color="coral")

    # 2. Glossy tomato fruit (right-front) + green star calyx
    tom_pos = (0.13, 0.38, 0.12)
    jk.add_sphere((0.105, 0.088, 0.105), tom_pos, "tomato", seg=16, rings=10, rot_g=(0.25, 0.0, -0.15))
    jk.add_star_3d((tom_pos[0], tom_pos[1] + 0.086, tom_pos[2] + 0.018), 0.055, 0.022, 0.018, 5, "leaf", rot_g=(math.pi * 0.42, 0.0, 0.0))
    jk.add_cyl(0.012, 0.008, 0.032, (tom_pos[0], tom_pos[1] + 0.102, tom_pos[2] + 0.022), "leaf", seg=6, rot_g=(0.25, 0, -0.15), bevel_caps=0.002)

    # 3. Bright orange carrot sticking diagonally upper-right (+X, +Y) with leafy green frond
    car_pos = (0.20, 0.46, -0.02)
    car_rot = (0.18, 0.0, -math.radians(46))
    car_prof = [
        (-0.14, 0.005),
        (-0.08, 0.028),
        (0.00, 0.052),
        (0.08, 0.064),
        (0.11, 0.052),
        (0.12, 0.012),
    ]
    jk.add_lathe(car_prof, car_pos, "amber", seg=14, rot_g=car_rot)
    # Carrot top fronds
    jk.add_leaf_3d((0.27, 0.53, -0.01), 0.25, 0.72, 0.16, 0.065, 0.018, 0.14, "sprout", seg_len=4)
    jk.add_leaf_3d((0.28, 0.52, 0.01), -0.35, 0.45, 0.15, 0.060, 0.018, 0.14, "leaf", seg_len=4)
    jk.add_leaf_3d((0.25, 0.54, -0.03), 0.85, 0.90, 0.13, 0.055, 0.016, 0.12, "sprout", seg_len=4)

    # 4. Golden honey corn cob peeking upper-left/center with stepped kernel rings & green husks
    corn_pos = (-0.04, 0.49, -0.09)
    corn_rot = (-0.12, 0.0, math.radians(20))
    corn_prof = [
        (-0.12, 0.036),
        (-0.10, 0.046),
        (-0.08, 0.041),
        (-0.06, 0.056),
        (-0.04, 0.049),
        (-0.02, 0.060),
        (0.00, 0.052),
        (0.02, 0.059),
        (0.04, 0.050),
        (0.06, 0.055),
        (0.08, 0.045),
        (0.10, 0.046),
        (0.12, 0.032),
        (0.135, 0.012),
    ]
    jk.add_lathe(corn_prof, corn_pos, "honey", seg=12, rot_g=corn_rot)
    # Corn husk leaves hugging cob
    jk.add_leaf_3d((-0.09, 0.40, -0.05), -2.4, 0.85, 0.18, 0.085, 0.020, 0.14, "leaf", seg_len=4)
    jk.add_leaf_3d((0.02, 0.40, -0.06), -0.7, 0.80, 0.18, 0.085, 0.020, 0.14, "sprout", seg_len=4)

    # 5. Extra crisp green rim leaves framing the produce
    jk.add_leaf_3d((-0.24, 0.36, 0.08), -2.75, 0.35, 0.16, 0.09, 0.022, 0.16, "leaf", seg_len=4)
    jk.add_leaf_3d((0.04, 0.37, 0.19), -0.95, 0.28, 0.14, 0.08, 0.020, 0.15, "sprout", seg_len=4)

    jk.finalize_ui_icon("ui_basket", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 6. ui_altar.glb (奶白金色阶梯圆坛托蓝绿色发光水晶)
# ---------------------------------------------------------------------------
def _add_faceted_crystal(center_g, radius, body_h, tip_h, seg=6, rot_g=(0, 0, 0)):
    """Build a crisp flat-shaded double-terminated faceted crystal prism."""
    bm = bmesh.new()
    hh = body_h * 0.5
    bot_tip = bm.verts.new(jk.g2b(0, -hh - tip_h, 0))
    top_tip = bm.verts.new(jk.g2b(0, hh + tip_h, 0))
    bot_ring, top_ring = [], []
    for i in range(seg):
        ang = 2.0 * math.pi * i / seg
        r_b = radius * (1.0 if i % 2 == 0 else 0.90)
        r_t = radius * 0.92 * (1.0 if i % 2 == 0 else 0.90)
        bot_ring.append(bm.verts.new(jk.g2b(r_b * math.cos(ang), -hh, r_b * math.sin(ang))))
        top_ring.append(bm.verts.new(jk.g2b(r_t * math.cos(ang + 0.08), hh, r_t * math.sin(ang + 0.08))))
    for i in range(seg):
        ni = (i + 1) % seg
        bm.faces.new((bot_tip, bot_ring[ni], bot_ring[i]))
        bm.faces.new((bot_ring[i], bot_ring[ni], top_ring[ni], top_ring[i]))
        bm.faces.new((top_tip, top_ring[i], top_ring[ni]))
    return jk._commit_bmesh("JCrystal", bm, center_g, rot_g, "CrystalGlow", smooth=False)


def build_ui_altar():
    """ui_altar: 3-tier chamfered ivory stepped dais with BrassMetal trim, cradling glowing cyan crystal + halo ring (<= 7000 tris)."""
    jk.clear_scene()

    # Three-tier chamfered ivory circular stepped dais + BrassMetal trim collars
    tiers = [
        (0.00, 0.095, 0.41, 0.39, 0.395, 0.015),
        (0.092, 0.090, 0.31, 0.295, 0.300, 0.014),
        (0.180, 0.085, 0.22, 0.205, 0.210, 0.013),
    ]
    for y_bot, h, r_b, r_t, r_ring, r_min in tiers:
        jk.add_cyl(r_b, r_t, h, (0.0, y_bot + h * 0.5, 0.0), "ivory", seg=26, bevel_caps=0.014)
        jk.add_torus(r_ring, r_min, (0.0, y_bot + h - 0.006, 0.0), "BrassMetal", major_seg=26, minor_seg=8)

    # 6 small BrassMetal architectural stud accents around Tier 1
    for i in range(6):
        ang = i * math.pi / 3.0 + math.pi / 6.0
        jk.add_box((0.036, 0.068, 0.036), (0.39 * math.cos(ang), 0.048, 0.39 * math.sin(ang)), "BrassMetal", rot_g=(0, -ang, 0), bevel=0.008, bevel_seg=1)

    # Miniature BrassMetal pedestal cup on top tier (y = 0.265 .. 0.42)
    cup_prof = [
        (0.265, 0.135),
        (0.285, 0.105),
        (0.305, 0.058),
        (0.340, 0.052),
        (0.365, 0.092),
        (0.405, 0.132),
        (0.418, 0.118),
        (0.385, 0.085),
    ]
    jk.add_lathe(cup_prof, (0.0, 0.0, 0.0), "BrassMetal", seg=22)

    # 4 delicate BrassMetal cradle prongs rising slightly around crystal base
    for i in range(4):
        ang = math.pi * 0.25 + i * math.pi * 0.5
        ca, sa = math.cos(ang), math.sin(ang)
        jk.add_tube_path(
            [(0.115 * ca, 0.405, 0.115 * sa), (0.132 * ca, 0.465, 0.132 * sa), (0.105 * ca, 0.515, 0.105 * sa)],
            [0.015, 0.013, 0.009],
            "BrassMetal",
            seg=8,
        )

    # Faceted glowing cyan-teal hero crystal + 2 smaller base shards
    _add_faceted_crystal((0.0, 0.625, 0.0), radius=0.125, body_h=0.22, tip_h=0.125, seg=6, rot_g=(0.04, 0.25, 0.0))
    _add_faceted_crystal((-0.095, 0.495, 0.055), radius=0.046, body_h=0.085, tip_h=0.045, seg=5, rot_g=(0.18, 0.1, 0.42))
    _add_faceted_crystal((0.095, 0.490, -0.040), radius=0.042, body_h=0.080, tip_h=0.042, seg=5, rot_g=(-0.15, 0.4, -0.38))

    # Delicate tilted BrassMetal halo ring encircling the crystal
    halo_center = (0.0, 0.635, 0.0)
    halo_rot = (math.radians(22), math.radians(10), math.radians(-18))
    jk.add_torus(0.245, 0.015, halo_center, "BrassMetal", major_seg=32, minor_seg=8, rot_g=halo_rot)

    # Two bright star pips on opposite sides of the halo ring facing the camera
    h_rm = jk.g2b_rot(halo_rot).to_matrix()
    for sx in (-0.245, 0.245):
        wb = jk.g2b(*halo_center) + h_rm @ Vector((sx, 0.0, 0.0))
        wg = (wb.x, wb.z, -wb.y)
        jk.add_star_3d(wg, 0.048, 0.020, 0.028, 4, "BrassMetal", rot_g=(0, 0, math.radians(12)))

    jk.finalize_ui_icon("ui_altar", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_can()
    build_ui_sickle()
    build_ui_soil()
    build_ui_plot()
    build_ui_basket()
    build_ui_altar()

"""Group J Batch 3 — Navigation 6 Icons:
ui_students, ui_lessons, ui_journal, ui_music, ui_album, ui_boat.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/J/source/build_j_nav.py"
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/J/source")
import j_kit as jk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/J"


# ---------------------------------------------------------------------------
# Reusable Helpers for Custom Sculpted Enamel Geometry
# ---------------------------------------------------------------------------
def _apply_group_tilt(objs, rot_g, pivot_g=(0.0, 0.0, 0.0), offset_g=(0.0, 0.0, 0.0)):
    """Rotate and translate a list of objects together around a Godot-space pivot."""
    bpy.context.view_layer.update()
    piv_b = jk.g2b(*pivot_g)
    off_b = jk.g2b(*offset_g)
    rot_m = jk.g2b_rot(rot_g).to_matrix().to_4x4()
    mat = Matrix.Translation(piv_b + off_b) @ rot_m @ Matrix.Translation(-piv_b)
    for obj in objs:
        obj.matrix_world = mat @ obj.matrix_world


def _shield_outline(w, h):
    """Return a smooth, plump rounded-shield 2D contour in Godot (X, Y) centered at (0, 0)."""
    hw = w * 0.5
    hh = h * 0.5
    r_top = hw * 0.28
    top_y = hh * 0.92
    pts = []

    # Upper-left rounded corner
    for i in range(5):
        ang = math.pi - (i / 4.0) * (math.pi * 0.5)
        pts.append((-hw + r_top + math.cos(ang) * r_top, top_y - r_top + math.sin(ang) * r_top))
    # Gentle arched top center
    pts.append((0.0, hh))
    # Upper-right rounded corner
    for i in range(5):
        ang = math.pi * 0.5 - (i / 4.0) * (math.pi * 0.5)
        pts.append((hw - r_top + math.cos(ang) * r_top, top_y - r_top + math.sin(ang) * r_top))
    # Smooth convex right belly tapering down to rounded bottom arc
    for i in range(1, 7):
        t = i / 7.0
        ang = t * (math.pi * 0.42)
        x = hw * math.cos(ang)
        y = (top_y - r_top) * (1.0 - t) + (-hh * 0.90) * (t ** 1.15)
        pts.append((x, y))
    # Rounded bottom tip arc
    r_bot = hw * 0.22
    for i in range(5):
        ang = -0.35 + (i / 4.0) * (-math.pi + 0.70)
        pts.append((math.cos(ang) * r_bot, -hh + r_bot + math.sin(ang) * r_bot))
    # Smooth convex left belly going back up
    for i in range(6, 0, -1):
        t = i / 7.0
        ang = t * (math.pi * 0.42)
        x = -hw * math.cos(ang)
        y = (top_y - r_top) * (1.0 - t) + (-hh * 0.90) * (t ** 1.15)
        pts.append((x, y))
    return pts


def _add_extruded_ring_or_plate(pts_xy, depth_z, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.010, hole_scale=None, smooth=True):
    """Build a solid extruded plate or hollow shield-ring from a 2D contour (convex-fan safe)."""
    bm = bmesh.new()
    hd = depth_z * 0.5
    n = len(pts_xy)
    cx = sum(p[0] for p in pts_xy) / n
    cy = sum(p[1] for p in pts_xy) / n

    if hole_scale is None:
        fc = bm.verts.new((cx, -hd, cy))
        bc = bm.verts.new((cx, hd, cy))
        f_ring = [bm.verts.new((x, -hd, y)) for x, y in pts_xy]
        b_ring = [bm.verts.new((x, hd, y)) for x, y in pts_xy]
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((fc, f_ring[ni], f_ring[i]))
            bm.faces.new((bc, b_ring[i], b_ring[ni]))
            bm.faces.new((f_ring[i], f_ring[ni], b_ring[ni], b_ring[i]))
        rim_set = set()
        for i in range(n):
            ni = (i + 1) % n
            for v in (f_ring[i], b_ring[i]):
                for e in v.link_edges:
                    o = e.other_vert(v)
                    if o in (f_ring[ni], b_ring[ni], f_ring[(i - 1) % n], b_ring[(i - 1) % n]):
                        rim_set.add(e)
        rim_edges = list(rim_set)
    else:
        sx, sy = hole_scale
        fo = [bm.verts.new((x, -hd, y)) for x, y in pts_xy]
        bo = [bm.verts.new((x, hd, y)) for x, y in pts_xy]
        fi = [bm.verts.new((cx + (x - cx) * sx, -hd, cy + (y - cy) * sy)) for x, y in pts_xy]
        bi = [bm.verts.new((cx + (x - cx) * sx, hd, cy + (y - cy) * sy)) for x, y in pts_xy]
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((fo[i], fi[i], fi[ni], fo[ni]))
            bm.faces.new((bo[ni], bi[ni], bi[i], bo[i]))
            bm.faces.new((fo[i], fo[ni], bo[ni], bo[i]))
            bm.faces.new((fi[ni], fi[i], bi[i], bi[ni]))
        rim_edges = [e for e in bm.edges if abs(e.verts[0].co.y - e.verts[1].co.y) < 1e-4]

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0.0 and rim_edges:
        bmesh.ops.bevel(bm, geom=rim_edges, offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
    return jk._commit_bmesh("JPlate", bm, center_g, rot_g, color_or_mat, smooth=smooth)


def _add_curved_sail(p_corners, thickness, billow, color_or_mat, nu=10, nv=10, stripe_v=None, stripe_color=None):
    """Build a solid thick gently billowed 3D sail (plus optional raised 3D accent stripe)."""
    p00, p10, p11, p01 = [Vector(p) for p in p_corners]

    def eval_surf(u, v, extra_b=0.0):
        bot = p00.lerp(p10, u)
        top = p01.lerp(p11, u)
        base = bot.lerp(top, v)
        puff = math.sin(math.pi * u) * math.sin(math.pi * (0.12 + 0.84 * v))
        du = (p10 - p00).lerp(p11 - p01, v)
        dv = (p01 - p00).lerp(p11 - p10, u)
        nrm = dv.cross(du)
        if nrm.length < 1e-6:
            nrm = Vector((0, 0, 1))
        else:
            nrm.normalize()
        if nrm.z < 0:
            nrm = -nrm
        return base + nrm * (billow * puff + extra_b), nrm

    def build_slab(v_min, v_max, th, extra_off, mat_name, nu_s, nv_s):
        bm = bmesh.new()
        f_grid, b_grid = [], []
        ht = th * 0.5
        for iv in range(nv_s + 1):
            v = v_min + (v_max - v_min) * (iv / nv_s)
            frow, brow = [], []
            for iu in range(nu_s + 1):
                u = iu / nu_s
                pt, nrm = eval_surf(u, v, extra_off)
                pf = jk.g2b(*(pt + nrm * ht))
                pb = jk.g2b(*(pt - nrm * ht))
                frow.append(bm.verts.new(pf))
                brow.append(bm.verts.new(pb))
            f_grid.append(frow)
            b_grid.append(brow)

        for iv in range(nv_s):
            for iu in range(nu_s):
                bm.faces.new((f_grid[iv][iu], f_grid[iv][iu + 1], f_grid[iv + 1][iu + 1], f_grid[iv + 1][iu]))
                bm.faces.new((b_grid[iv][iu], b_grid[iv + 1][iu], b_grid[iv + 1][iu + 1], b_grid[iv][iu + 1]))

        for iu in range(nu_s):
            bm.faces.new((b_grid[0][iu], b_grid[0][iu + 1], f_grid[0][iu + 1], f_grid[0][iu]))
            bm.faces.new((f_grid[nv_s][iu], f_grid[nv_s][iu + 1], b_grid[nv_s][iu + 1], b_grid[nv_s][iu]))
        for iv in range(nv_s):
            bm.faces.new((f_grid[iv][0], f_grid[iv + 1][0], b_grid[iv + 1][0], b_grid[iv][0]))
            bm.faces.new((b_grid[iv][nu_s], b_grid[iv + 1][nu_s], f_grid[iv + 1][nu_s], f_grid[iv][nu_s]))

        return jk._commit_bmesh("JSail", bm, (0, 0, 0), (0, 0, 0), mat_name, smooth=True)

    objs = [build_slab(0.0, 1.0, thickness, 0.0, color_or_mat, nu, nv)]
    if stripe_v is not None and stripe_color is not None:
        v0, v1 = stripe_v
        objs.append(build_slab(v0, v1, thickness + 0.009, 0.0, stripe_color, nu, 3))
    return objs


# ---------------------------------------------------------------------------
# 1. ui_students.glb — 两个叠放的珊瑚色蓝色学园徽章
# ---------------------------------------------------------------------------
def build_ui_students():
    """ui_students: Two overlapping chunky rounded-shield & circular academy enamel badges."""
    jk.clear_scene()

    # Back-left chunky rounded-shield badge (deep_navy backing + periwinkle field + ivory inner shield ring)
    shield_outer = _shield_outline(0.56, 0.65)
    shield_inner = _shield_outline(0.45, 0.53)
    b1 = []
    b1.append(_add_extruded_ring_or_plate(shield_outer, 0.088, (0, 0, 0.0), "deep_navy", bevel=0.012))
    b1.append(_add_extruded_ring_or_plate(shield_inner, 0.044, (0, 0.005, 0.036), "periwinkle", bevel=0.008))
    b1.append(_add_extruded_ring_or_plate(shield_inner, 0.032, (0, 0.005, 0.048), "ivory", bevel=0.005, hole_scale=(0.74, 0.74)))
    b1.append(jk.add_sphere((0.044, 0.044, 0.030), (-0.075, 0.125, 0.064), "BrassMetal", seg=12, rings=8))
    _apply_group_tilt(
        b1,
        rot_g=(math.radians(-12), math.radians(14), math.radians(12)),
        offset_g=(-0.155, 0.085, -0.075),
    )

    # Front-right circular enamel badge (BrassMetal rim + coral band + ivory center + raised honey/BrassMetal 4-point star)
    b2 = []
    b2.append(jk.add_cyl(0.285, 0.285, 0.088, (0, 0, 0.0), "BrassMetal", seg=26, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.014))
    b2.append(jk.add_torus(0.268, 0.026, (0, 0, 0.038), "BrassMetal", major_seg=26, minor_seg=8, rot_g=(math.pi * 0.5, 0, 0)))
    b2.append(jk.add_cyl(0.252, 0.252, 0.038, (0, 0, 0.042), "coral", seg=26, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.008))
    b2.append(jk.add_torus(0.184, 0.014, (0, 0, 0.062), "BrassMetal", major_seg=24, minor_seg=8, rot_g=(math.pi * 0.5, 0, 0)))
    b2.append(jk.add_cyl(0.176, 0.176, 0.030, (0, 0, 0.056), "ivory", seg=24, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.006))
    b2.append(jk.add_star_3d((0, 0, 0.072), 0.150, 0.062, 0.044, 4, "BrassMetal", smooth=False))
    b2.append(jk.add_star_3d((0, 0, 0.086), 0.124, 0.050, 0.046, 4, "honey", smooth=False))
    b2.append(jk.add_sphere((0.032, 0.032, 0.024), (0, 0, 0.106), "BrassMetal", seg=12, rings=8))

    _apply_group_tilt(
        b2,
        rot_g=(math.radians(-16), math.radians(-10), math.radians(-6)),
        offset_g=(0.145, -0.095, 0.075),
    )

    jk.finalize_ui_icon("ui_students", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 2. ui_lessons.glb — 蓝色学士帽吊金穗
# ---------------------------------------------------------------------------
def build_ui_lessons():
    """ui_lessons: Jauntily tilted blue academic mortarboard cap with brass button and honey tassel."""
    jk.clear_scene()
    cap_objs = []

    # Rounded skullcap crown sitting beneath the mortarboard
    cap_objs.append(jk.add_cyl(0.248, 0.232, 0.200, (0, 0.105, 0), "deep_navy", seg=24, bevel_caps=0.022))
    cap_objs.append(jk.add_sphere((0.238, 0.110, 0.238), (0, 0.175, 0), "deep_navy", seg=22, rings=10))
    cap_objs.append(jk.add_torus(0.248, 0.019, (0, 0.018, 0), "ivory", major_seg=24, minor_seg=8))
    cap_objs.append(jk.add_torus(0.235, 0.015, (0, 0.195, 0), "BrassMetal", major_seg=24, minor_seg=8))

    # Thick beveled square mortarboard (diamond orientation: rotated 45 deg around Y)
    board_rot = (0.0, math.radians(45), 0.0)
    cap_objs.append(jk.add_box((0.62, 0.058, 0.62), (0, 0.240, 0), "periwinkle", rot_g=board_rot, bevel=0.020, bevel_seg=3))
    cap_objs.append(jk.add_box((0.57, 0.022, 0.57), (0, 0.212, 0), "deep_navy", rot_g=board_rot, bevel=0.010, bevel_seg=2))
    # Ivory piping trim hugging the exact perimeter of the 45-deg rotated square mortarboard
    corner_r = 0.304 * math.sqrt(2.0)
    trim_pts = []
    for k in range(4):
        ang0 = math.radians(90 * k)
        ang1 = math.radians(90 * (k + 1))
        c0 = Vector((math.cos(ang0) * corner_r, 0.240, math.sin(ang0) * corner_r))
        c1 = Vector((math.cos(ang1) * corner_r, 0.240, math.sin(ang1) * corner_r))
        for s in range(5):
            pt = c0.lerp(c1, s / 5.0)
            trim_pts.append((pt.x, pt.y, pt.z))
    trim_pts.append(trim_pts[0])
    cap_objs.append(jk.add_tube_path(trim_pts, 0.013, "ivory", seg=8, cap_ends=False))

    # Top BrassMetal center button
    cap_objs.append(jk.add_cyl(0.054, 0.050, 0.028, (0, 0.278, 0), "BrassMetal", seg=18, bevel_caps=0.008))
    cap_objs.append(jk.add_sphere((0.048, 0.022, 0.048), (0, 0.292, 0), "BrassMetal", seg=14, rings=8))

    # Plump honey/BrassMetal tassel cord draping cleanly over the front-right edge
    cord_pts = [
        (0.00, 0.282, 0.00),
        (0.08, 0.282, 0.06),
        (0.17, 0.282, 0.14),
        (0.242, 0.272, 0.212),
        (0.282, 0.232, 0.248),
        (0.295, 0.155, 0.256),
        (0.295, 0.070, 0.256),
    ]
    cap_objs.append(jk.add_tube_path(cord_pts, [0.016, 0.017, 0.017, 0.018, 0.018, 0.017, 0.016], "honey", seg=10))
    cap_objs.append(jk.add_cyl(0.032, 0.025, 0.046, (0.295, 0.055, 0.256), "BrassMetal", seg=14, bevel_caps=0.008))
    tassel_prof = [
        (-0.145, 0.015),
        (-0.130, 0.058),
        (-0.070, 0.066),
        (-0.015, 0.046),
        (0.030, 0.028),
    ]
    cap_objs.append(jk.add_lathe(tassel_prof, (0.295, 0.005, 0.256), "honey", seg=16))
    for k in range(6):
        ang = k * (math.pi / 3.0)
        fx = 0.295 + math.cos(ang) * 0.045
        fz = 0.256 + math.sin(ang) * 0.045
        cap_objs.append(jk.add_cyl(0.022, 0.012, 0.140, (fx, -0.065, fz), "BrassMetal" if k % 2 == 0 else "honey", seg=8, bevel_caps=0.006))

    # Jaunty tilt toward camera (0, 0.30, 1) showing both diamond board and rounded skullcap
    _apply_group_tilt(
        cap_objs,
        rot_g=(math.radians(15), math.radians(-12), math.radians(-10)),
        pivot_g=(0.0, 0.12, 0.0),
    )

    jk.finalize_ui_icon("ui_lessons", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 3. ui_journal.glb — 绿色旅行手账夹书签
# ---------------------------------------------------------------------------
def build_ui_journal():
    """ui_journal: Plump sea-teal/leaf travel journal with layered ivory pages, snap strap, star boss & coral bookmark."""
    jk.clear_scene()
    objs = []

    bw, bh, bt = 0.56, 0.70, 0.215
    cover_t = 0.036

    # Thick layered ivory page block
    objs.append(jk.add_box((bw - 0.025, bh - 0.056, bt - 0.045), (0.026, 0.0, 0.0), "ivory", bevel=0.012, bevel_seg=2))
    for k, z_off in enumerate((-0.046, 0.0, 0.046)):
        objs.append(jk.add_box((bw - 0.012, bh - 0.066, 0.026), (0.030, 0.0, z_off), "cream_shadow" if k == 1 else "ivory", bevel=0.006, bevel_seg=1))

    # Front cover (sea_teal) + Back cover (leaf) + Plump rounded spine (leaf)
    objs.append(jk.add_box((bw, bh, cover_t), (0.0, 0.0, bt * 0.5 - cover_t * 0.4), "sea_teal", bevel=0.014, bevel_seg=2))
    objs.append(jk.add_box((bw, bh, cover_t), (0.0, 0.0, -bt * 0.5 + cover_t * 0.4), "leaf", bevel=0.014, bevel_seg=2))
    objs.append(jk.add_cyl(bt * 0.52, bt * 0.52, bh - 0.01, (-bw * 0.5 + 0.01, 0.0, 0.0), "leaf", seg=20, bevel_caps=0.016))
    for sy in (-0.21, 0.21):
        objs.append(jk.add_cyl(bt * 0.55, bt * 0.55, 0.036, (-bw * 0.5 + 0.01, sy, 0.0), "sea_teal", seg=18, bevel_caps=0.008))

    # Warm wood leather snap strap wrapping around the right fore-edge onto the front cover
    strap_z = bt * 0.5 + 0.012
    objs.append(jk.add_box((0.20, 0.130, 0.034), (bw * 0.5 - 0.06, -0.02, strap_z), "warm_wood", bevel=0.014, bevel_seg=2))
    objs.append(jk.add_cyl(0.065, 0.065, 0.034, (bw * 0.5 - 0.155, -0.02, strap_z), "warm_wood", seg=18, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.012))
    objs.append(jk.add_box((0.042, 0.130, bt + 0.030), (bw * 0.5 + 0.020, -0.02, 0.0), "warm_wood", bevel=0.014, bevel_seg=2))
    objs.append(jk.add_box((0.14, 0.130, 0.034), (bw * 0.5 - 0.04, -0.02, -strap_z), "warm_wood", bevel=0.012, bevel_seg=2))
    objs.append(jk.add_cyl(0.040, 0.040, 0.026, (bw * 0.5 - 0.150, -0.02, strap_z + 0.016), "BrassMetal", seg=18, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.008))
    objs.append(jk.add_sphere((0.024, 0.024, 0.016), (bw * 0.5 - 0.150, -0.02, strap_z + 0.026), "BrassMetal", seg=12, rings=8))

    # Tiny raised honey 4-point star cover boss (NO text)
    objs.append(jk.add_star_3d((-0.05, 0.11, bt * 0.5 + 0.018), 0.105, 0.044, 0.036, 4, "honey", smooth=False))
    objs.append(jk.add_sphere((0.024, 0.024, 0.018), (-0.05, 0.11, bt * 0.5 + 0.034), "BrassMetal", seg=10, rings=6))

    # Bold coral notched swallowtail bookmark ribbon peeking clearly out the bottom
    ribbon_pts = [
        (-0.078, 0.15),
        (0.078, 0.15),
        (0.078, -0.18),
        (0.0, -0.095),
        (-0.078, -0.18),
    ]
    objs.append(_add_extruded_ring_or_plate(ribbon_pts, 0.030, (0.04, -0.370, 0.014), "coral", rot_g=(math.radians(8), 0, 0), bevel=0.005))

    _apply_group_tilt(
        objs,
        rot_g=(math.radians(-18), math.radians(-30), math.radians(6)),
        pivot_g=(0.0, 0.0, 0.0),
    )

    jk.finalize_ui_icon("ui_journal", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 4. ui_music.glb — 薄荷绿唱机配黑胶唱片
# ---------------------------------------------------------------------------
def build_ui_music():
    """ui_music: Retro mint/sea_teal rounded portable turntable tilted forward (~38°) toward camera."""
    jk.clear_scene()
    objs = []

    objs.append(jk.add_box((0.78, 0.155, 0.64), (0, 0.0, 0), "mint", bevel=0.055, bevel_seg=3))
    objs.append(jk.add_box((0.75, 0.065, 0.61), (0, -0.048, 0), "sea_teal", bevel=0.032, bevel_seg=2))
    objs.append(jk.add_box((0.67, 0.036, 0.53), (0, 0.072, 0), "ivory", bevel=0.022, bevel_seg=2))

    # Platter rim + glossy dark vinyl record disc centered slightly left
    px, py, pz = -0.085, 0.095, -0.015
    objs.append(jk.add_cyl(0.242, 0.242, 0.026, (px, py, pz), "BrassMetal", seg=28, bevel_caps=0.006))
    objs.append(jk.add_cyl(0.232, 0.232, 0.024, (px, py + 0.016, pz), "vinyl", seg=32, bevel_caps=0.005))

    for gr in (0.195, 0.155, 0.118):
        objs.append(jk.add_torus(gr, 0.0045, (px, py + 0.028, pz), "354059", major_seg=28, minor_seg=6))

    # Coral center label + ivory ring + BrassMetal spindle
    objs.append(jk.add_cyl(0.086, 0.086, 0.012, (px, py + 0.027, pz), "coral", seg=22, bevel_caps=0.003))
    objs.append(jk.add_torus(0.064, 0.004, (px, py + 0.033, pz), "ivory", major_seg=18, minor_seg=6))
    objs.append(jk.add_cyl(0.015, 0.013, 0.040, (px, py + 0.044, pz), "BrassMetal", seg=12, bevel_caps=0.004))

    # Gleaming BrassMetal S-curved tonearm
    bx, bz = 0.255, -0.175
    objs.append(jk.add_cyl(0.056, 0.052, 0.044, (bx, py + 0.012, bz), "BrassMetal", seg=18, bevel_caps=0.008))
    objs.append(jk.add_cyl(0.032, 0.028, 0.036, (bx, py + 0.044, bz), "deep_navy", seg=16, bevel_caps=0.006))

    arm_pts = [
        (bx, py + 0.056, bz),
        (bx - 0.010, py + 0.058, bz + 0.085),
        (bx - 0.055, py + 0.058, bz + 0.170),
        (bx - 0.125, py + 0.056, bz + 0.235),
        (bx - 0.155, py + 0.050, bz + 0.305),
    ]
    objs.append(jk.add_tube_path(arm_pts, 0.014, "BrassMetal", seg=10))
    objs.append(jk.add_box((0.040, 0.028, 0.062), (bx - 0.158, py + 0.046, bz + 0.320), "deep_navy", rot_g=(0, math.radians(-16), 0), bevel=0.007))
    objs.append(jk.add_box((0.028, 0.016, 0.026), (bx - 0.160, py + 0.058, bz + 0.318), "BrassMetal", rot_g=(0, math.radians(-16), 0), bevel=0.004))

    # Honey + BrassMetal rotary control knob at front-right
    kx, kz = 0.255, 0.175
    objs.append(jk.add_cyl(0.054, 0.050, 0.036, (kx, py + 0.012, kz), "BrassMetal", seg=18, bevel_caps=0.007))
    objs.append(jk.add_cyl(0.044, 0.040, 0.034, (kx, py + 0.036, kz), "honey", seg=18, bevel_caps=0.008))
    objs.append(jk.add_box((0.012, 0.016, 0.028), (kx, py + 0.050, kz - 0.014), "BrassMetal", bevel=0.003))

    # Small front-left coral & ivory control buttons
    objs.append(jk.add_cyl(0.024, 0.024, 0.024, (-0.25, -0.005, 0.315), "coral", seg=14, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.005))
    objs.append(jk.add_cyl(0.018, 0.018, 0.022, (-0.17, -0.005, 0.315), "ivory", seg=14, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.004))

    _apply_group_tilt(
        objs,
        rot_g=(math.radians(38), math.radians(-14), 0.0),
        pivot_g=(0.0, 0.0, 0.0),
    )

    jk.finalize_ui_icon("ui_music", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 5. ui_album.glb — 叠放的几张白边拍立得相纸有立体山海色块
# ---------------------------------------------------------------------------
def _make_polaroid_frame(width, height, thickness, window_w, window_h, win_y_off, bg_color, back_color="ivory"):
    """Create a chunky ivory Polaroid print frame with a recessed colored photo window."""
    objs = []
    side_w = (width - window_w) * 0.5
    top_h = height * 0.5 - (win_y_off + window_h * 0.5)
    bot_h = (win_y_off - window_h * 0.5) + height * 0.5

    objs.append(jk.add_box((width, height, thickness * 0.55), (0, 0, -thickness * 0.22), back_color, bevel=0.010, bevel_seg=2))
    objs.append(jk.add_box((window_w + 0.02, window_h + 0.02, thickness * 0.35), (0, win_y_off, thickness * 0.06), bg_color, bevel=0.005, bevel_seg=1))

    front_z = thickness * 0.25
    bar_d = thickness * 0.50
    objs.append(jk.add_box((width, top_h, bar_d), (0, height * 0.5 - top_h * 0.5, front_z), "ivory", bevel=0.008, bevel_seg=2))
    objs.append(jk.add_box((width, bot_h, bar_d), (0, -height * 0.5 + bot_h * 0.5, front_z), "ivory", bevel=0.008, bevel_seg=2))
    objs.append(jk.add_box((side_w, window_h + 0.02, bar_d), (-width * 0.5 + side_w * 0.5, win_y_off, front_z), "ivory", bevel=0.008, bevel_seg=2))
    objs.append(jk.add_box((side_w, window_h + 0.02, bar_d), (width * 0.5 - side_w * 0.5, win_y_off, front_z), "ivory", bevel=0.008, bevel_seg=2))
    return objs


def _make_wave_block(w, base_h, amp, z_depth, center_g, color, n_seg=18):
    """Build a sculpted 3D ocean wave block with scalloped wave crests along the top edge."""
    bm = bmesh.new()
    hd = z_depth * 0.5
    hw = w * 0.5
    f_top, f_bot, b_top, b_bot = [], [], [], []
    for i in range(n_seg + 1):
        u = i / n_seg
        x = -hw + w * u
        crest = abs(math.sin(u * math.pi * 2.5)) * amp
        y_top = base_h * 0.5 + crest
        y_bot = -base_h * 0.5
        f_top.append(bm.verts.new((x, -hd, y_top)))
        f_bot.append(bm.verts.new((x, -hd, y_bot)))
        b_top.append(bm.verts.new((x, hd, y_top)))
        b_bot.append(bm.verts.new((x, hd, y_bot)))

    for i in range(n_seg):
        bm.faces.new((f_bot[i], f_bot[i + 1], f_top[i + 1], f_top[i]))
        bm.faces.new((b_top[i], b_top[i + 1], b_bot[i + 1], b_bot[i]))
        bm.faces.new((f_top[i], f_top[i + 1], b_top[i + 1], b_top[i]))
        bm.faces.new((b_bot[i], b_bot[i + 1], f_bot[i + 1], f_bot[i]))
    bm.faces.new((b_bot[0], f_bot[0], f_top[0], b_top[0]))
    bm.faces.new((f_bot[n_seg], b_bot[n_seg], b_top[n_seg], f_top[n_seg]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.004, segments=1, affect="EDGES", clamp_overlap=True)
    return jk._commit_bmesh("JWave", bm, center_g, (0, 0, 0), color, smooth=True)


def _make_peak_3d(w, h, depth, center_g, color):
    """Build a chunky sculpted 3D mountain peak sitting inside the Polaroid."""
    pts = [
        (-w * 0.5, 0.0),
        (-w * 0.08, h * 0.92),
        (0.0, h),
        (w * 0.08, h * 0.92),
        (w * 0.5, 0.0),
    ]
    return _add_extruded_ring_or_plate(pts, depth, center_g, color, bevel=0.006, smooth=False)


def build_ui_album():
    """ui_album: Fanned stack of 3 thick ivory Polaroids; front card shows 3D sky, twin peaks, sun & ocean waves."""
    jk.clear_scene()
    all_objs = []

    pw, ph, pt = 0.54, 0.64, 0.044
    ww, wh, wy = 0.43, 0.41, 0.055

    # Back-left Polaroid peeking out with coral photo window
    c_back1 = _make_polaroid_frame(pw, ph, pt, ww, wh, wy, "coral", back_color="cream_shadow")
    _apply_group_tilt(c_back1, rot_g=(0, 0, math.radians(19)), offset_g=(-0.185, 0.055, -0.105))
    all_objs.extend(c_back1)

    # Back-right Polaroid peeking out with honey photo window
    c_back2 = _make_polaroid_frame(pw, ph, pt, ww, wh, wy, "honey", back_color="cream_shadow")
    _apply_group_tilt(c_back2, rot_g=(0, 0, math.radians(-17)), offset_g=(0.185, 0.035, -0.052))
    all_objs.extend(c_back2)

    # Front hero Polaroid with recessed sky + sculpted 3D mountains, sun & layered ocean waves
    hero = _make_polaroid_frame(pw, ph, pt + 0.006, ww, wh, wy, "sky", back_color="cream_shadow")
    hero.append(jk.add_sphere((0.056, 0.056, 0.032), (0.125, 0.175, 0.028), "honey", seg=16, rings=10))
    hero.append(_make_peak_3d(0.25, 0.21, 0.046, (-0.080, 0.005, 0.026), "sea_teal"))
    hero.append(_make_peak_3d(0.23, 0.17, 0.052, (0.068, -0.005, 0.034), "leaf"))
    hero.append(_make_wave_block(ww - 0.01, 0.095, 0.034, 0.042, (0.0, -0.068, 0.042), "lake_blue", n_seg=16))
    hero.append(_make_wave_block(ww - 0.01, 0.068, 0.028, 0.042, (0.0, -0.105, 0.056), "mint", n_seg=18))

    _apply_group_tilt(hero, rot_g=(0, 0, math.radians(-2)), offset_g=(0.0, -0.030, 0.036))
    all_objs.extend(hero)

    _apply_group_tilt(all_objs, rot_g=(math.radians(-16), math.radians(-8), 0.0), pivot_g=(0, 0, 0))

    jk.finalize_ui_icon("ui_album", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 6. ui_boat.glb — 布帆小船
# ---------------------------------------------------------------------------
def _build_lofted_hull(stations, y_bot, y_top, color_or_mat, n_profile=7):
    """Loft a smooth curved boat hull between longitudinal stations."""
    bm = bmesh.new()
    rings = []
    for x, hw, ky, sy in stations:
        ring = []
        y0 = ky + (sy - ky) * y_bot
        y1 = ky + (sy - ky) * y_top
        for j in range(n_profile):
            v = j / (n_profile - 1)
            yv = y0 + (y1 - y0) * v
            t_full = y_bot + (y_top - y_bot) * v
            w = hw * (0.20 + 0.80 * math.sin(min(1.0, t_full) * math.pi * 0.56))
            ring.append(bm.verts.new(jk.g2b(x, yv, w)))
        for j in range(n_profile - 1, -1, -1):
            v = j / (n_profile - 1)
            yv = y0 + (y1 - y0) * v
            t_full = y_bot + (y_top - y_bot) * v
            w = hw * (0.20 + 0.80 * math.sin(min(1.0, t_full) * math.pi * 0.56))
            ring.append(bm.verts.new(jk.g2b(x, yv, -w)))
        rings.append(ring)

    m = len(rings[0])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(m):
            nj = (j + 1) % m
            bm.faces.new((r0[j], r1[j], r1[nj], r0[nj]))

    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return jk._commit_bmesh("JHull", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=True)


def build_ui_boat():
    """ui_boat: Charming 3/4-angled wooden & ivory canvas sailboat (NO water base or pedestal)."""
    jk.clear_scene()
    objs = []

    stations = [
        (-0.34, 0.115, 0.035, 0.185),
        (-0.20, 0.165, 0.015, 0.175),
        (-0.02, 0.185, 0.005, 0.172),
        (0.16, 0.155, 0.012, 0.182),
        (0.30, 0.092, 0.035, 0.205),
        (0.41, 0.018, 0.090, 0.238),
    ]

    objs.append(_build_lofted_hull(stations, 0.00, 0.56, "coral", n_profile=5))
    objs.append(_build_lofted_hull(stations, 0.52, 1.00, "ivory", n_profile=5))

    deck_stations = [
        (-0.32, 0.102, 0.135, 0.165),
        (-0.18, 0.152, 0.128, 0.158),
        (0.00, 0.168, 0.125, 0.155),
        (0.16, 0.138, 0.132, 0.164),
        (0.28, 0.078, 0.148, 0.180),
        (0.37, 0.018, 0.175, 0.205),
    ]
    objs.append(_build_lofted_hull(deck_stations, 0.0, 1.0, "warm_wood", n_profile=3))
    objs.append(jk.add_box((0.08, 0.028, 0.26), (-0.10, 0.168, 0.0), "warm_wood", bevel=0.008))

    rail_r = 0.019
    starboard_pts = []
    port_pts = []
    for x, hw, ky, sy in stations:
        w = hw * (0.20 + 0.80 * math.sin(math.pi * 0.56))
        starboard_pts.append((x, sy + 0.006, w))
        port_pts.insert(0, (x, sy + 0.006, -w))
    gunwale_loop = starboard_pts + port_pts + [starboard_pts[0]]
    objs.append(jk.add_tube_path(gunwale_loop, rail_r, "deep_navy", seg=10, cap_ends=False))

    mast_x = 0.03
    objs.append(jk.add_cyl(0.024, 0.017, 0.67, (mast_x, 0.46, 0.0), "warm_wood", seg=14, bevel_caps=0.005))
    objs.append(jk.add_cyl(0.032, 0.028, 0.042, (mast_x, 0.19, 0.0), "BrassMetal", seg=14, bevel_caps=0.006))

    boom_yaw = math.radians(-10)
    boom_end_x = mast_x - math.cos(boom_yaw) * 0.34
    boom_end_z = math.sin(boom_yaw) * 0.34
    objs.append(
        jk.add_tube_path(
            [(mast_x, 0.255, 0.0), (boom_end_x, 0.265, boom_end_z)],
            [0.017, 0.013],
            "warm_wood",
            seg=10,
        )
    )

    objs.extend(
        _add_curved_sail(
            p_corners=[
                (mast_x - 0.01, 0.275, 0.0),
                (boom_end_x + 0.01, 0.285, boom_end_z),
                (mast_x - 0.035, 0.725, 0.015),
                (mast_x - 0.01, 0.755, 0.0),
            ],
            thickness=0.024,
            billow=0.085,
            color_or_mat="ivory",
            nu=10,
            nv=10,
            stripe_v=(0.24, 0.38),
            stripe_color="sea_teal",
        )
    )

    objs.extend(
        _add_curved_sail(
            p_corners=[
                (mast_x + 0.015, 0.270, 0.0),
                (0.385, 0.245, 0.0),
                (0.085, 0.650, 0.008),
                (mast_x + 0.015, 0.695, 0.0),
            ],
            thickness=0.020,
            billow=0.062,
            color_or_mat="ivory",
            nu=8,
            nv=9,
            stripe_v=(0.22, 0.35),
            stripe_color="sea_teal",
        )
    )

    objs.append(jk.add_sphere((0.024, 0.024, 0.024), (mast_x, 0.805, 0.0), "BrassMetal", seg=12, rings=8))
    objs.extend(
        _add_curved_sail(
            p_corners=[
                (mast_x - 0.005, 0.775, 0.0),
                (mast_x - 0.165, 0.785, 0.035),
                (mast_x - 0.165, 0.805, 0.035),
                (mast_x - 0.005, 0.822, 0.0),
            ],
            thickness=0.014,
            billow=0.028,
            color_or_mat="coral",
            nu=8,
            nv=3,
        )
    )

    _apply_group_tilt(
        objs,
        rot_g=(math.radians(10), math.radians(-28), math.radians(-4)),
        pivot_g=(0.0, 0.20, 0.0),
    )

    jk.finalize_ui_icon("ui_boat", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_students()
    build_ui_lessons()
    build_ui_journal()
    build_ui_music()
    build_ui_album()
    build_ui_boat()

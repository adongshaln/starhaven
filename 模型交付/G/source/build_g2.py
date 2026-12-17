"""Build script for Stargrain Valley Group G2 (4 public lesson diorama models):
  1. lesson_build.glb  (Architecture / 营造)
  2. lesson_food.glb   (Culinary / 料理)
  3. lesson_sail.glb   (Seamanship / 航务)
  4. lesson_trade.glb  (Commerce / 商贸)

Run:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/G/source/build_g2.py"
"""

import math
import os
import random
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/common")
sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/G/source")

import valley_kit as vk
import g_common as gc

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/G"
SRC_DIR = os.path.join(OUT_DIR, "source")


# ---------------------------------------------------------------------------
# Local BMesh Helpers (Godot coordinates: +X right, +Y up, +Z front)
# ---------------------------------------------------------------------------

def add_rect_beam(p0_g, p1_g, width, thickness, color_or_mat, bevel=0.0018, bevel_seg=1, smooth=True):
    """Creates a beveled rectangular timber/metal beam from p0_g to p1_g in Godot space."""
    a = vk.g2b(*p0_g)
    b = vk.g2b(*p1_g)
    axis = b - a
    length = axis.length
    if length < 1e-5:
        return None
    fwd = axis.normalized()
    up_ref = Vector((0.0, 0.0, 1.0)) if abs(fwd.z) < 0.92 else Vector((0.0, -1.0, 0.0))
    side = fwd.cross(up_ref).normalized()
    up = side.cross(fwd).normalized()

    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        lx = v.co.x * length
        ly = v.co.y * width
        lz = v.co.z * thickness
        v.co = (a + b) * 0.5 + fwd * lx + side * ly + up * lz
    if bevel > 0.0:
        bw = min(bevel, min(width, thickness) * 0.36)
        if bw > 1e-4:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bw, segments=bevel_seg, affect="EDGES", clamp_overlap=True)
    return vk._new_obj("Beam", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=smooth)


def add_extruded_grid_patch(grid_pts_g, normal_hint_g, thickness, color_or_mat, smooth=True):
    """Builds a closed watertight 3D curved sheet from a (nu x nv) grid of Godot 3D points."""
    nu = len(grid_pts_g)
    nv = len(grid_pts_g[0])
    pts_b = [[vk.g2b(*p) for p in row] for row in grid_pts_g]
    hint_b = vk.g2b(*normal_hint_g).normalized()
    half_t = thickness * 0.5

    bm = bmesh.new()
    front = [[None] * nv for _ in range(nu)]
    back = [[None] * nv for _ in range(nu)]

    for i in range(nu):
        for j in range(nv):
            p = pts_b[i][j]
            i0, i1 = max(0, i - 1), min(nu - 1, i + 1)
            j0, j1 = max(0, j - 1), min(nv - 1, j + 1)
            tu = pts_b[i1][j] - pts_b[i0][j]
            tv = pts_b[i][j1] - pts_b[i][j0]
            n = tu.cross(tv)
            if n.length < 1e-6:
                n = hint_b
            else:
                n.normalize()
                if n.dot(hint_b) < 0:
                    n = -n
            front[i][j] = bm.verts.new(p + n * half_t)
            back[i][j] = bm.verts.new(p - n * half_t)

    for i in range(nu - 1):
        for j in range(nv - 1):
            bm.faces.new((front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1]))
            bm.faces.new((back[i][j], back[i][j + 1], back[i + 1][j + 1], back[i + 1][j]))

    # Perimeter stitching
    for i in range(nu - 1):
        bm.faces.new((front[i][0], back[i][0], back[i + 1][0], front[i + 1][0]))
        bm.faces.new((front[i + 1][nv - 1], back[i + 1][nv - 1], back[i][nv - 1], front[i][nv - 1]))
    for j in range(nv - 1):
        bm.faces.new((front[0][j + 1], back[0][j + 1], back[0][j], front[0][j]))
        bm.faces.new((front[nu - 1][j], back[nu - 1][j], back[nu - 1][j + 1], front[nu - 1][j + 1]))

    return vk._new_obj("Patch3D", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=smooth)


def add_angled_prism_gable(center_g, span_z, height_y, thick_x, color_or_mat):
    """Triangular prism gable with ridge along X, base centered at center_g (y at bottom), thickness along X."""
    cx, cy, cz = center_g
    hx = thick_x * 0.5
    hz = span_z * 0.5
    bm = bmesh.new()
    pts = [
        (-hx, 0.0, -hz),
        (-hx, 0.0, hz),
        (-hx, height_y, 0.0),
        (hx, 0.0, -hz),
        (hx, 0.0, hz),
        (hx, height_y, 0.0),
    ]
    vs = [bm.verts.new(vk.g2b(cx + dx, cy + dy, cz + dz)) for dx, dy, dz in pts]
    bm.faces.new((vs[0], vs[1], vs[2]))
    bm.faces.new((vs[3], vs[5], vs[4]))
    bm.faces.new((vs[0], vs[3], vs[4], vs[1]))
    bm.faces.new((vs[0], vs[2], vs[5], vs[3]))
    bm.faces.new((vs[1], vs[4], vs[5], vs[2]))
    return vk._new_obj("GableX", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=False)


# ---------------------------------------------------------------------------
# 1. lesson_build.glb (营造 / Architecture)
# ---------------------------------------------------------------------------

def build_lesson_build():
    vk.clear_scene()
    top_y = gc.add_lesson_plinth()

    # Cottage centered slightly left-back to leave front-right deck space for L-square
    cx, cz = -0.02, -0.02
    cot_w = 0.48
    cot_d = 0.30
    x_left = cx - cot_w * 0.5    # -0.26
    x_mid = cx                   # -0.02 (cutaway plane)
    x_right = cx + cot_w * 0.5   # +0.22
    z_back = cz - cot_d * 0.5    # -0.17
    z_front = cz + cot_d * 0.5   # +0.13

    sill_h = 0.040
    y_sill_top = top_y + sill_h  # 0.108
    wall_h = 0.175
    y_eave = y_sill_top + wall_h # 0.283
    ridge_h = 0.135
    y_ridge = y_eave + ridge_h   # 0.418

    # 1) Dressed stone foundation sill (Y = top_y .. y_sill_top)
    vk.add_box((cot_w - 0.014, sill_h * 0.88, cot_d - 0.014), (cx, top_y + sill_h * 0.44, cz), "stone_dark", bevel=0.002, bevel_seg=1)
    stone_cols = ["stone", "stone_mid", "stone"]
    # Front and back stone ashlar courses (2 courses high)
    n_x_stones = 6
    stone_len_x = cot_w / n_x_stones
    for row in range(2):
        sy = top_y + 0.010 + row * 0.020
        for sz in (z_front - 0.011, z_back + 0.011):
            for i in range(n_x_stones):
                off = (0.014 if (row == 1 and i % 2 == 0) else 0.0)
                sx = x_left + stone_len_x * (i + 0.5) + (off if 0 < i < n_x_stones - 1 else 0.0)
                w_st = stone_len_x * 0.92
                vk.add_box((w_st, 0.0185, 0.026), (sx, sy, sz), stone_cols[(i + row) % 3], bevel=0.0025, bevel_seg=1)
    # Left & right end ashlar stones
    n_z_stones = 4
    stone_len_z = (cot_d - 0.044) / n_z_stones
    for row in range(2):
        sy = top_y + 0.010 + row * 0.020
        for sx in (x_left + 0.011, x_right - 0.011):
            for i in range(n_z_stones):
                sz = (z_back + 0.022) + stone_len_z * (i + 0.5)
                vk.add_box((0.026, 0.0185, stone_len_z * 0.90), (sx, sy, sz), stone_cols[(i + row + 1) % 3], bevel=0.0025, bevel_seg=1)

    # 2) Left half (-X: x_left .. x_mid): Finished cottage
    left_w = x_mid - x_left  # 0.24
    left_cx = (x_left + x_mid) * 0.5
    wall_t = 0.024

    # Finished interior oak floor on left half
    vk.add_box((left_w - 0.01, 0.010, cot_d - 0.02), (left_cx, y_sill_top + 0.003, cz), "oak", bevel=0.001, bevel_seg=1)

    # Left (-X) solid wall + front (+Z) & back (-Z) walls on left half
    vk.add_box((wall_t, wall_h, cot_d), (x_left + wall_t * 0.5, y_sill_top + wall_h * 0.5, cz), "cream", bevel=0.002, bevel_seg=1)
    vk.add_box((left_w, wall_h, wall_t), (left_cx, y_sill_top + wall_h * 0.5, z_front - wall_t * 0.5), "cream", bevel=0.002, bevel_seg=1)
    vk.add_box((left_w, wall_h, wall_t), (left_cx, y_sill_top + wall_h * 0.5, z_back + wall_t * 0.5), "cream", bevel=0.002, bevel_seg=1)

    # Baseboard & corner trim on left half
    vk.add_box((0.028, wall_h + 0.004, 0.028), (x_left + 0.012, y_sill_top + wall_h * 0.5, z_front - 0.012), "cedar", bevel=0.002, bevel_seg=1)
    vk.add_box((0.028, wall_h + 0.004, 0.028), (x_left + 0.012, y_sill_top + wall_h * 0.5, z_back + 0.012), "cedar", bevel=0.002, bevel_seg=1)
    # Cutaway edge timber framing trim at x_mid
    for sz in (z_front - 0.012, z_back + 0.012):
        vk.add_box((0.022, wall_h + 0.004, 0.026), (x_mid, y_sill_top + wall_h * 0.5, sz), "oak", bevel=0.002, bevel_seg=1)

    # Left gable plaster infill triangle (x = x_left .. x_left + wall_t)
    add_angled_prism_gable((x_left + wall_t * 0.5, y_eave - 0.002, cz), cot_d - 0.01, ridge_h, wall_t, "cream")

    # Recessed mullioned TownGlass window + tiny flowerbox on front wall (+Z) of left half
    win_x = left_cx + 0.005
    win_y = y_sill_top + 0.095
    win_z = z_front + 0.002
    win_w, win_h = 0.096, 0.082
    # Outer ivory frame
    vk.add_box((win_w + 0.018, win_h + 0.018, 0.012), (win_x, win_y, win_z), "ivory", bevel=0.002, bevel_seg=1)
    # TownGlass pane proud of frame
    vk.add_box((win_w, win_h, 0.008), (win_x, win_y, win_z + 0.006), "TownGlass", bevel=0.001, bevel_seg=1)
    # Mullions (cross)
    vk.add_box((0.007, win_h, 0.006), (win_x, win_y, win_z + 0.010), "ivory", bevel=0.001, bevel_seg=1)
    vk.add_box((win_w, 0.007, 0.006), (win_x, win_y, win_z + 0.010), "ivory", bevel=0.001, bevel_seg=1)
    # Sill & lintel
    vk.add_box((win_w + 0.028, 0.012, 0.024), (win_x, win_y - win_h * 0.5 - 0.009, win_z + 0.006), "stone", bevel=0.002, bevel_seg=1)
    vk.add_box((win_w + 0.022, 0.010, 0.018), (win_x, win_y + win_h * 0.5 + 0.009, win_z + 0.004), "ivory", bevel=0.002, bevel_seg=1)
    # Tiny flowerbox
    fb_w = win_w + 0.012
    fb_y = win_y - win_h * 0.5 - 0.004
    fb_z = win_z + 0.022
    vk.add_box((fb_w, 0.022, 0.026), (win_x, fb_y, fb_z), "oak", bevel=0.002, bevel_seg=1)
    vk.add_box((fb_w * 0.88, 0.006, 0.020), (win_x, fb_y + 0.010, fb_z), "soil_dry_dark", bevel=0.001, bevel_seg=1)
    flower_cols = ["F27664", "FFDA73", "FA8CA8"]
    for fi in range(3):
        fx = win_x + (fi - 1) * 0.028
        vk.add_sphere((0.014, 0.012, 0.013), (fx, fb_y + 0.018, fb_z), "sage", seg=8, rings=4, noise=0.1, seed=10 + fi)
        vk.add_sphere((0.0065, 0.0065, 0.0065), (fx, fb_y + 0.028, fb_z + 0.003), flower_cols[fi], seg=6, rings=4)

    # Small side window on -X wall for 3/4 view charm
    vk.add_box((0.012, 0.072, 0.076), (x_left - 0.002, win_y, cz), "ivory", bevel=0.002, bevel_seg=1)
    vk.add_box((0.008, 0.056, 0.060), (x_left - 0.006, win_y, cz), "TownGlass", bevel=0.001, bevel_seg=1)
    vk.add_box((0.006, 0.056, 0.006), (x_left - 0.010, win_y, cz), "ivory", bevel=0.001, bevel_seg=1)
    vk.add_box((0.018, 0.010, 0.082), (x_left - 0.005, win_y - 0.035, cz), "stone", bevel=0.002, bevel_seg=1)

    # Left half overhanging terracotta shingled gable roof (ridge along X from x_left-0.028 to x_mid)
    roof_ovh_x = 0.028
    roof_ovh_z = 0.032
    roof_x0 = x_left - roof_ovh_x
    roof_x1 = x_mid + 0.004
    roof_len_x = roof_x1 - roof_x0
    roof_cx = (roof_x0 + roof_x1) * 0.5
    half_span_z = cot_d * 0.5 + roof_ovh_z  # 0.182
    slope_len = math.hypot(half_span_z, ridge_h)
    slope_ang = math.atan2(ridge_h, half_span_z)

    rng = random.Random(201)
    shingle_cols = ["terracotta", "terracotta_light", "terracotta_dark"]
    for side_z in (-1, 1):
        # Main thick roof slab (rotated around X by side_z * slope_ang)
        mid_z = cz + side_z * half_span_z * 0.5
        mid_y = y_eave + ridge_h * 0.5
        pitch_x = side_z * slope_ang
        vk.add_box((roof_len_x, 0.016, slope_len + 0.012), (roof_cx, mid_y, mid_z), "terracotta", rot_g=(pitch_x, 0.0, 0.0), bevel=0.002, bevel_seg=1)
        # Bargeboard trim on left gable overhang (-X)
        vk.add_box((0.014, 0.020, slope_len + 0.018), (roof_x0 + 0.006, mid_y + 0.002, mid_z), "ivory", rot_g=(pitch_x, 0.0, 0.0), bevel=0.002, bevel_seg=1)
        # Sculpted 3D overlapping shingle courses
        n_rows = 4
        n_cols = 5
        dx_sh = (roof_len_x - 0.012) / n_cols
        for r in range(n_rows):
            u = (r + 0.48) / n_rows
            sz = cz + side_z * half_span_z * (1.0 - u)
            sy = y_eave + ridge_h * u + 0.010
            step_z = slope_len / n_rows * 1.12
            for c in range(n_cols):
                if (r + c) % 2 == 0 or r == 0:
                    sx = roof_x0 + 0.006 + dx_sh * (c + 0.5)
                    col = shingle_cols[(r * 3 + c) % 3]
                    vk.add_box(
                        (dx_sh * 0.92, 0.009, step_z),
                        (sx, sy, sz),
                        col,
                        rot_g=(pitch_x + side_z * 0.04, 0.0, 0.0),
                        bevel=0.0015,
                        bevel_seg=1,
                        jitter=0.05,
                        rng=rng,
                    )

    # Terracotta ridge cap on left half + small stone chimney on back-left slope
    vk.add_cyl(0.013, 0.013, roof_len_x + 0.006, (roof_cx, y_ridge + 0.012, cz), "terracotta_dark", seg=8, rot_g=(0, 0, math.pi * 0.5), bevel_caps=0.002)
    # Stone chimney stack
    chim_x, chim_z = x_left + 0.075, cz - 0.055
    vk.add_box((0.042, 0.095, 0.042), (chim_x, y_ridge - 0.005, chim_z), "stone_mid", bevel=0.003, bevel_seg=1)
    vk.add_box((0.050, 0.014, 0.050), (chim_x, y_ridge + 0.045, chim_z), "stone", bevel=0.002, bevel_seg=1)

    # 3) Right half (+X: x_mid .. x_right): Exposed honey-oak & cedar timber post-and-beam framing
    # Sill plates along Z & X resting on stone foundation
    post_t = 0.018
    z_f_beam = z_front - 0.012
    z_b_beam = z_back + 0.012
    x_posts = [x_mid + 0.012, (x_mid + x_right) * 0.5, x_right - 0.012]

    # Exposed floor joists spanning Z across the right half
    for i in range(5):
        jx = x_mid + 0.025 + i * ((x_right - x_mid - 0.037) / 4.0)
        vk.add_box((0.010, 0.014, cot_d - 0.028), (jx, y_sill_top - 0.004, cz), "honey_wood", bevel=0.0015, bevel_seg=1)

    # Sill plates
    vk.add_box((x_right - x_mid + 0.006, 0.014, 0.018), ((x_mid + x_right) * 0.5, y_sill_top + 0.007, z_f_beam), "cedar", bevel=0.0015, bevel_seg=1)
    vk.add_box((x_right - x_mid + 0.006, 0.014, 0.018), ((x_mid + x_right) * 0.5, y_sill_top + 0.007, z_b_beam), "cedar", bevel=0.0015, bevel_seg=1)
    vk.add_box((0.018, 0.014, cot_d - 0.016), (x_right - 0.012, y_sill_top + 0.007, cz), "cedar", bevel=0.0015, bevel_seg=1)

    # Vertical posts & top wall plates
    for px in x_posts[1:]:
        for pz in (z_f_beam, z_b_beam):
            vk.add_box((post_t, wall_h, post_t), (px, y_sill_top + wall_h * 0.5, pz), "oak", bevel=0.0018, bevel_seg=1)

    # Mid-girt horizontal rail on +X gable end & rear/front bays
    vk.add_box((0.014, 0.014, cot_d - 0.024), (x_right - 0.012, y_sill_top + wall_h * 0.48, cz), "honey_wood", bevel=0.0015, bevel_seg=1)
    # Top wall plates along X (front & back) + tie beams across Z
    for pz in (z_f_beam, z_b_beam):
        vk.add_box((x_right - x_mid + 0.012, 0.018, 0.020), ((x_mid + x_right) * 0.5, y_eave - 0.005, pz), "oak", bevel=0.0018, bevel_seg=1)
    for px in x_posts:
        vk.add_box((0.016, 0.016, cot_d - 0.010), (px, y_eave - 0.004, cz), "honey_wood", bevel=0.0015, bevel_seg=1)

    # Diagonal knee braces (front/back bays + right gable end)
    brace_d = 0.048
    for px in x_posts[1:]:
        for pz in (z_f_beam, z_b_beam):
            # Knee brace toward -X
            add_rect_beam((px, y_eave - 0.055, pz), (px - brace_d, y_eave - 0.006, pz), 0.011, 0.011, "cedar")
        # Knee brace inward along Z on right end posts
        for side_z in (-1, 1):
            pz = cz + side_z * (cot_d * 0.5 - 0.012)
            add_rect_beam((px, y_eave - 0.055, pz), (px, y_eave - 0.006, pz - side_z * brace_d), 0.011, 0.011, "cedar")

    # Continuous exposed cedar ridge beam + purlins spanning right half
    ridge_x1 = x_right + 0.020
    vk.add_box((ridge_x1 - x_mid, 0.018, 0.018), ((x_mid + ridge_x1) * 0.5, y_ridge, cz), "cedar", bevel=0.0018, bevel_seg=1)
    for side_z in (-1, 1):
        # Mid-slope purlin
        pz_pur = cz + side_z * half_span_z * 0.48
        py_pur = y_eave + ridge_h * 0.52
        vk.add_box((ridge_x1 - x_mid, 0.012, 0.012), ((x_mid + ridge_x1) * 0.5, py_pur, pz_pur), "oak", rot_g=(side_z * slope_ang, 0, 0), bevel=0.0015, bevel_seg=1)

    # Exposed sloping roof rafters + king posts on right half
    for px in (x_mid + 0.032, (x_mid + x_right) * 0.5, x_right - 0.012):
        # King post from tie beam up to ridge
        vk.add_box((0.014, ridge_h - 0.008, 0.014), (px, y_eave + ridge_h * 0.5 - 0.002, cz), "cedar", bevel=0.0015, bevel_seg=1)
        # Diagonal king-post struts
        for side_z in (-1, 1):
            add_rect_beam((px, y_eave + 0.006, cz), (px, y_eave + ridge_h * 0.50, cz + side_z * half_span_z * 0.46), 0.010, 0.010, "honey_wood")
            # Main sloping rafter extending out to eave overhang
            eave_z = cz + side_z * half_span_z
            eave_y = y_eave - 0.004
            add_rect_beam((px, y_ridge + 0.004, cz), (px, eave_y, eave_z), 0.013, 0.013, "honey_wood")

    # 4) Miniature StarBrass carpenter's L-square resting on front-right plinth deck
    sq_x, sq_y, sq_z = 0.168, top_y + 0.0035, 0.168
    sq_yaw = -0.52
    rot_sq = Matrix.Rotation(sq_yaw, 3, "Y")

    def sq_pt(lx, lz):
        v = rot_sq @ Vector((lx, 0.0, lz))
        return (sq_x + v.x, sq_y, sq_z + v.z)

    # Long arm along local +X, short tongue along local -Z
    vk.add_box((0.108, 0.007, 0.016), sq_pt(0.045, 0.0), "StarBrass", rot_g=(0, sq_yaw, 0), bevel=0.0012, bevel_seg=1)
    vk.add_box((0.016, 0.007, 0.072), sq_pt(0.0, -0.028), "StarBrass", rot_g=(0, sq_yaw, 0), bevel=0.0012, bevel_seg=1)
    vk.add_cyl(0.0035, 0.0035, 0.008, (sq_pt(0.0, 0.0)[0], sq_y + 0.0015, sq_pt(0.0, 0.0)[2]), "AgedCopper", seg=8, bevel_caps=0.001)

    vk.finalize_and_export(
        "lesson_build",
        os.path.join(OUT_DIR, "lesson_build.glb"),
        os.path.join(SRC_DIR, "lesson_build.blend"),
    )


# ---------------------------------------------------------------------------
# 2. lesson_food.glb (料理 / Culinary)
# ---------------------------------------------------------------------------

def build_lesson_food():
    vk.clear_scene()
    top_y = gc.add_lesson_plinth()

    # 1) Warm beechwood pastry/prep board seated on plinth
    board_h = 0.020
    board_y = top_y + board_h * 0.5
    top_board = top_y + board_h  # 0.088
    BEECH = "E2AE6D"
    BEECH_EDGE = "C98E4B"
    vk.add_box((0.520, board_h, 0.350), (0.0, board_y, 0.0), BEECH, bevel=0.006, bevel_seg=2)
    # Recessed juice/crumb groove border trim & short side handle tab on +X
    vk.add_box((0.045, board_h * 0.85, 0.082), (0.270, board_y - 0.001, 0.02), BEECH_EDGE, bevel=0.005, bevel_seg=1)

    # 2) Left-back: Plump EnamelCream & terracotta-banded flour jar + oak lid + ear handles
    jx, jz = -0.155, -0.055
    jar_profile = [
        (0.000, 0.056),
        (0.015, 0.068),
        (0.065, 0.086),
        (0.118, 0.082),
        (0.148, 0.060),
        (0.165, 0.056),
        (0.175, 0.064),
        (0.180, 0.058),
    ]
    vk.add_lathe(jar_profile, (jx, top_board, jz), "EnamelCream", seg=18, smooth=True)
    # Two terracotta decorative bands around belly
    vk.add_cyl(0.0875, 0.088, 0.012, (jx, top_board + 0.068, jz), "terracotta", seg=18, bevel_caps=0.002)
    vk.add_cyl(0.077, 0.072, 0.008, (jx, top_board + 0.128, jz), "terracotta", seg=18, bevel_caps=0.002)
    # Turned oak lid with knob
    lid_prof = [
        (0.000, 0.054),
        (0.008, 0.067),
        (0.018, 0.063),
        (0.024, 0.028),
        (0.028, 0.011),
        (0.036, 0.018),
        (0.044, 0.015),
        (0.048, 0.004),
    ]
    vk.add_lathe(lid_prof, (jx, top_board + 0.176, jz), "oak", seg=16, smooth=True)
    # Side ear handles (smooth curved C-loops)
    for sx in (-1, 1):
        vk.add_tube_path(
            [
                (jx + sx * 0.070, top_board + 0.130, jz),
                (jx + sx * 0.096, top_board + 0.132, jz),
                (jx + sx * 0.110, top_board + 0.114, jz),
                (jx + sx * 0.108, top_board + 0.092, jz),
                (jx + sx * 0.094, top_board + 0.080, jz),
                (jx + sx * 0.082, top_board + 0.078, jz),
            ],
            [0.007, 0.0085, 0.009, 0.0085, 0.008, 0.007],
            "terracotta",
            seg=8,
        )

    # Small mound of pale flour + tiny wooden scoop beside jar front-right
    fx, fz = -0.055, 0.018
    vk.add_sphere((0.046, 0.022, 0.042), (fx, top_board + 0.005, fz), "ivory", seg=12, rings=6, noise=0.14, seed=31)
    vk.add_sphere((0.025, 0.012, 0.024), (fx + 0.026, top_board + 0.003, fz + 0.018), "ivory", seg=10, rings=5, noise=0.12, seed=32)
    # Wooden scoop resting clearly against flour mound
    sc_x, sc_y, sc_z = fx + 0.032, top_board + 0.018, fz + 0.008
    vk.add_cyl(0.014, 0.016, 0.036, (sc_x, sc_y, sc_z), "honey_wood", seg=12, rot_g=(0.35, 0.45, 1.18), bevel_caps=0.002)
    vk.add_cyl(0.010, 0.010, 0.005, (sc_x - 0.014, sc_y - 0.004, sc_z - 0.007), "cedar", seg=10, rot_g=(0.35, 0.45, 1.18), bevel_caps=0.001)
    vk.add_cyl(0.0045, 0.006, 0.040, (sc_x + 0.026, sc_y + 0.013, sc_z + 0.013), "oak", seg=8, rot_g=(0.35, 0.45, 1.18), bevel_caps=0.001)

    # 3) Right-back: WroughtIron & AgedCopper-handled baking tray holding 2 scored loaves + 1 boule
    tx, tz = 0.120, -0.048
    tray_w, tray_d, tray_h = 0.230, 0.165, 0.018
    # Pan base + raised beveled side walls
    vk.add_box((tray_w, 0.007, tray_d), (tx, top_board + 0.0035, tz), "WroughtIron", bevel=0.002, bevel_seg=1)
    vk.add_box((tray_w, tray_h, 0.010), (tx, top_board + tray_h * 0.5, tz - tray_d * 0.5 + 0.005), "WroughtIron", bevel=0.002, bevel_seg=1)
    vk.add_box((tray_w, tray_h, 0.010), (tx, top_board + tray_h * 0.5, tz + tray_d * 0.5 - 0.005), "WroughtIron", bevel=0.002, bevel_seg=1)
    vk.add_box((0.010, tray_h, tray_d - 0.016), (tx - tray_w * 0.5 + 0.005, top_board + tray_h * 0.5, tz), "WroughtIron", bevel=0.002, bevel_seg=1)
    vk.add_box((0.010, tray_h, tray_d - 0.016), (tx + tray_w * 0.5 - 0.005, top_board + tray_h * 0.5, tz), "WroughtIron", bevel=0.002, bevel_seg=1)
    # AgedCopper loop handles on -X and +X ends
    for sx in (-1, 1):
        hx = tx + sx * (tray_w * 0.5 - 0.002)
        vk.add_tube_path(
            [
                (hx, top_board + 0.012, tz - 0.032),
                (hx + sx * 0.022, top_board + 0.016, tz - 0.028),
                (hx + sx * 0.022, top_board + 0.016, tz + 0.028),
                (hx, top_board + 0.012, tz + 0.032),
            ],
            0.0055,
            "AgedCopper",
            seg=7,
        )

    # Two golden scored oval bread loaves + 1 round crusty boule inside tray
    pan_floor = top_board + 0.007
    CRUST = "D88632"
    CRUMB = "F6DFAC"
    # Loaf 1 (back-left on tray)
    l1x, l1z = tx - 0.048, tz - 0.032
    vk.add_sphere((0.052, 0.028, 0.028), (l1x, pan_floor + 0.018, l1z), CRUST, seg=12, rings=6, rot_g=(0, 0.12, 0), noise=0.04, seed=41)
    for k in (-1, 0, 1):
        vk.add_box((0.012, 0.006, 0.030), (l1x + k * 0.022, pan_floor + 0.042, l1z), CRUMB, rot_g=(0, 0.45, 0), bevel=0.002, bevel_seg=1)
    # Loaf 2 (front-left on tray)
    l2x, l2z = tx - 0.045, tz + 0.034
    vk.add_sphere((0.050, 0.027, 0.027), (l2x, pan_floor + 0.018, l2z), "wheat_warm", seg=12, rings=6, rot_g=(0, -0.10, 0), noise=0.04, seed=42)
    for k in (-1, 0, 1):
        vk.add_box((0.012, 0.006, 0.028), (l2x + k * 0.021, pan_floor + 0.041, l2z), CRUMB, rot_g=(0, -0.40, 0), bevel=0.002, bevel_seg=1)
    # Round crusty boule (right side of tray)
    bx, bz = tx + 0.052, tz + 0.002
    vk.add_sphere((0.044, 0.032, 0.044), (bx, pan_floor + 0.022, bz), CRUST, seg=14, rings=7, noise=0.05, seed=43)
    vk.add_box((0.048, 0.007, 0.010), (bx, pan_floor + 0.050, bz), CRUMB, rot_g=(0, 0.3, 0), bevel=0.002, bevel_seg=1)
    vk.add_box((0.010, 0.007, 0.048), (bx, pan_floor + 0.050, bz), CRUMB, rot_g=(0, 0.3, 0), bevel=0.002, bevel_seg=1)

    # 4) Front: Flattened dough round + turned honey-oak wooden rolling pin
    dx, dz = -0.025, 0.095
    dough_prof = [
        (0.000, 0.068),
        (0.005, 0.076),
        (0.011, 0.072),
        (0.014, 0.042),
        (0.015, 0.008),
    ]
    vk.add_lathe(dough_prof, (dx, top_board, dz), "ivory", seg=18, scale_xz=(1.12, 0.92), jitter=0.04, rng=random.Random(55), smooth=True)

    # Turned honey-oak rolling pin resting beside/at front edge of dough
    rx, ry, rz = 0.065, top_board + 0.020, 0.115
    ryaw = -0.22
    # Main barrel cylinder
    vk.add_cyl(0.019, 0.019, 0.155, (rx, ry, rz), "honey_wood", seg=14, rot_g=(0.0, ryaw, math.pi * 0.5), bevel_caps=0.004)
    # Turned side handles along local X
    rot_rp = Matrix.Rotation(ryaw, 3, "Y")
    for sx in (-1, 1):
        # Tapered handle spindle + round end knob
        v_sp = rot_rp @ Vector((sx * 0.098, 0.0, 0.0))
        v_kn = rot_rp @ Vector((sx * 0.118, 0.0, 0.0))
        vk.add_cyl(0.008, 0.011, 0.044, (rx + v_sp.x, ry, rz + v_sp.z), "oak", seg=10, rot_g=(0.0, ryaw, sx * math.pi * 0.5), bevel_caps=0.002)
        vk.add_sphere((0.011, 0.010, 0.010), (rx + v_kn.x, ry, rz + v_kn.z), "oak", seg=8, rings=5)

    vk.finalize_and_export(
        "lesson_food",
        os.path.join(OUT_DIR, "lesson_food.glb"),
        os.path.join(SRC_DIR, "lesson_food.blend"),
    )


# ---------------------------------------------------------------------------
# 3. lesson_sail.glb (航务 / Seamanship)
# ---------------------------------------------------------------------------

def _add_wave_crest(pts_g, heights_g, widths_z, color_or_mat, base_y):
    """Creates a sculpted 3D closed wave swell ridge along pts_g down to base_y."""
    n = len(pts_g)
    bm = bmesh.new()
    rings = []
    for i in range(n):
        gx, _, gz = pts_g[i]
        h = heights_g[i]
        w = widths_z[i]
        # Direction tangent in XZ
        i0, i1 = max(0, i - 1), min(n - 1, i + 1)
        tx = pts_g[i1][0] - pts_g[i0][0]
        tz = pts_g[i1][2] - pts_g[i0][2]
        L = math.hypot(tx, tz) or 1.0
        nx, nz = -tz / L, tx / L  # perpendicular in XZ
        # 5-point closed cross-section: back base -> back slope -> curling crest -> front lip -> front base
        sec = [
            (gx - nx * w * 0.60, base_y, gz - nz * w * 0.60),
            (gx - nx * w * 0.35, base_y + h * 0.62, gz - nz * w * 0.35),
            (gx + nx * w * 0.12, base_y + h, gz + nz * w * 0.12),
            (gx + nx * w * 0.42, base_y + h * 0.70, gz + nz * w * 0.42),
            (gx + nx * w * 0.50, base_y, gz + nz * w * 0.50),
        ]
        rings.append([bm.verts.new(vk.g2b(*p)) for p in sec])

    for i in range(n - 1):
        r0, r1 = rings[i], rings[i + 1]
        m = len(r0)
        for j in range(m):
            nj = (j + 1) % m
            bm.faces.new((r0[j], r0[nj], r1[nj], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return vk._new_obj("WaveCrest", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=True)


def _add_sailboat(center_g, rot_g=(0.0, 0.0, 0.0)):
    """Builds a sculpted miniature wooden sailboat with hull, cabin coaming, mast, boom, bowsprit & 2 thick billowed sails."""
    rot_e = vk.g2b_rot(rot_g)
    rot_m = rot_e.to_matrix()
    base_b = vk.g2b(*center_g)

    def xform_g(lg):
        """Transforms local Godot point (x, y, z) by boat rot & center into world Godot tuple."""
        wb = base_b + rot_m @ vk.g2b(*lg)
        return (wb.x, wb.z, -wb.y)

    # 1) Lofted watertight hull (local Z: bow +0.165 to stern -0.145)
    # Stations: (z, half_beam, keel_y, sheer_y)
    stations = [
        (0.165, 0.002, 0.018, 0.056),   # sharp bow stem
        (0.110, 0.032, -0.008, 0.052),
        (0.030, 0.062, -0.016, 0.046),  # midship widest
        (-0.060, 0.060, -0.014, 0.046),
        (-0.125, 0.044, -0.004, 0.050), # transom stern
    ]

    def build_hull_band(y_low_fn, y_high_fn, col, inset=0.0):
        bm = bmesh.new()
        rings = []
        for z, hb, ky, sy in stations:
            w = max(0.0018, hb - inset)
            yl = y_low_fn(ky, sy)
            yh = y_high_fn(ky, sy)
            sec_g = [
                (0.0, yl, z),
                (-w * 0.72, yl + (yh - yl) * 0.35, z),
                (-w, yh, z),
                (w, yh, z),
                (w * 0.72, yl + (yh - yl) * 0.35, z),
            ]
            rings.append([bm.verts.new(vk.g2b(*xform_g(p))) for p in sec_g])
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for j in range(5):
                nj = (j + 1) % 5
                bm.faces.new((r0[j], r0[nj], r1[nj], r1[j]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        vk._new_obj("HullPart", bm, (0, 0, 0), (0, 0, 0), col, smooth=True)

    # Lower cedar hull + upper ivory sheer strake + oak deck inset
    build_hull_band(lambda ky, sy: ky, lambda ky, sy: ky + (sy - ky) * 0.64, "cedar", inset=0.0)
    build_hull_band(lambda ky, sy: ky + (sy - ky) * 0.60, lambda ky, sy: sy, "ivory", inset=0.001)
    build_hull_band(lambda ky, sy: sy - 0.012, lambda ky, sy: sy - 0.003, "oak", inset=0.006)

    # Cabin coaming (raised cedar cuddy cabin + TownGlass portholes)
    vk.add_box((0.056, 0.022, 0.092), xform_g((0.0, 0.054, -0.020)), "cedar", rot_g=rot_g, bevel=0.004, bevel_seg=1)
    vk.add_box((0.048, 0.008, 0.084), xform_g((0.0, 0.066, -0.020)), "ivory", rot_g=rot_g, bevel=0.003, bevel_seg=1)
    for pz in (-0.040, 0.000):
        for sx in (-1, 1):
            vk.add_cyl(0.0055, 0.0055, 0.005, xform_g((sx * 0.028, 0.054, pz)), "StarBrass", seg=8, rot_g=(rot_g[0], rot_g[1], rot_g[2] + math.pi * 0.5), bevel_caps=0.001)

    # Spars: mast, boom, bowsprit
    mast_base = (0.0, 0.052, 0.028)
    mast_top = (0.0, 0.345, 0.018)
    vk.add_tube_path([xform_g(mast_base), xform_g(mast_top)], [0.0075, 0.0045], "oak", seg=8)
    vk.add_cyl(0.0095, 0.0095, 0.008, xform_g((0.0, 0.098, 0.026)), "StarBrass", seg=8, rot_g=rot_g, bevel_caps=0.001)

    boom_p0 = (0.0, 0.100, 0.026)
    boom_p1 = (0.016, 0.108, -0.140)
    vk.add_tube_path([xform_g(boom_p0), xform_g(boom_p1)], [0.0055, 0.0042], "oak", seg=7)

    sprit_p0 = (0.0, 0.048, 0.125)
    sprit_p1 = (0.0, 0.068, 0.225)
    vk.add_tube_path([xform_g(sprit_p0), xform_g(sprit_p1)], [0.0052, 0.0032], "oak", seg=7)

    # Helper to build a billowed thick 3D triangular sail + terracotta horizontal stripe
    def add_billow_sail(p_tack, p_clew, p_head, bulge_x, v_stripe=(0.24, 0.36)):
        nu, nv = 6, 7
        grid = []
        for i in range(nu):
            u = i / (nu - 1)  # 0 at tack-head luff, 1 toward clew
            row = []
            for j in range(nv):
                v = j / (nv - 1)  # 0 at foot (tack-clew), 1 at head
                # Barycentric blend inside triangle (tack, clew, head)
                w_head = v
                w_clew = u * (1.0 - v)
                w_tack = (1.0 - u) * (1.0 - v)
                lx = p_tack[0] * w_tack + p_clew[0] * w_clew + p_head[0] * w_head
                ly = p_tack[1] * w_tack + p_clew[1] * w_clew + p_head[1] * w_head
                lz = p_tack[2] * w_tack + p_clew[2] * w_clew + p_head[2] * w_head
                # Smooth wind billow (zero on luff/foot/head corners, max in belly)
                belly = math.sin(u * math.pi) * math.sin(v * math.pi)
                lx += bulge_x * (belly ** 0.75)
                row.append(xform_g((lx, ly, lz)))
            grid.append(row)
        add_extruded_grid_patch(grid, xform_g((1.0, 0.0, 0.0)), 0.0055, "ivory", smooth=True)

        # Terracotta stripe trim patch across v_stripe
        j0, j1 = 1, 3
        stripe_grid = [row[j0 : j1 + 1] for row in grid]
        add_extruded_grid_patch(stripe_grid, xform_g((1.0, 0.0, 0.0)), 0.0075, "terracotta", smooth=True)

    # Mainsail (mast to boom)
    add_billow_sail(
        p_tack=(0.004, 0.106, 0.024),
        p_clew=(0.016, 0.114, -0.132),
        p_head=(0.004, 0.332, 0.016),
        bulge_x=0.036,
    )
    # Jib / foresail (bowsprit to masthead)
    add_billow_sail(
        p_tack=(0.002, 0.072, 0.212),
        p_clew=(0.008, 0.092, 0.044),
        p_head=(0.002, 0.326, 0.024),
        bulge_x=0.026,
    )
    # Tiny terracotta pennant at masthead
    vk.add_box((0.004, 0.014, 0.032), xform_g((0.0, 0.342, 0.002)), "terracotta", rot_g=rot_g, bevel=0.001, bevel_seg=1)


def build_lesson_sail():
    vk.clear_scene()
    top_y = gc.add_lesson_plinth()

    # 1) Sculpted layered 3D blue-green surging wave base covering plinth deck
    TURQ = "25C7BB"
    TEAL = "286373"
    AQUA = "42D4C8"

    # Base ocean bed on plinth
    vk.add_box((0.576, 0.022, 0.396), (0.0, top_y + 0.011, 0.0), "WellWater", bevel=0.006, bevel_seg=1)
    # Calmer wave shelf on front-right for compass
    vk.add_box((0.230, 0.018, 0.195), (0.165, top_y + 0.025, 0.095), TEAL, bevel=0.006, bevel_seg=1)

    wave_base_y = top_y + 0.016
    # Back surging teal swell sweeping behind sailboat (smooth 9-pt curve)
    _add_wave_crest(
        [
            (-0.27, 0, -0.05), (-0.21, 0, -0.09), (-0.14, 0, -0.12),
            (-0.07, 0, -0.13), (0.00, 0, -0.13), (0.07, 0, -0.12),
            (0.14, 0, -0.10), (0.20, 0, -0.07), (0.25, 0, -0.04),
        ],
        [0.028, 0.042, 0.055, 0.064, 0.066, 0.058, 0.046, 0.034, 0.022],
        [0.05, 0.075, 0.09, 0.10, 0.105, 0.095, 0.08, 0.065, 0.045],
        TEAL,
        wave_base_y,
    )
    # Main turquoise wave crest lifting the sailboat on left-center
    _add_wave_crest(
        [
            (-0.27, 0, 0.09), (-0.21, 0, 0.05), (-0.14, 0, 0.02),
            (-0.07, 0, 0.00), (0.00, 0, -0.01), (0.07, 0, -0.02),
            (0.13, 0, -0.02), (0.19, 0, -0.01), (0.24, 0, 0.00),
        ],
        [0.024, 0.038, 0.050, 0.058, 0.058, 0.048, 0.038, 0.028, 0.018],
        [0.06, 0.085, 0.105, 0.12, 0.12, 0.105, 0.085, 0.065, 0.05],
        TURQ,
        wave_base_y,
    )
    # Front-left rolling aqua wave swell
    _add_wave_crest(
        [
            (-0.26, 0, 0.15), (-0.20, 0, 0.13), (-0.14, 0, 0.115),
            (-0.08, 0, 0.11), (-0.02, 0, 0.115), (0.04, 0, 0.13),
        ],
        [0.018, 0.028, 0.035, 0.037, 0.030, 0.016],
        [0.045, 0.06, 0.072, 0.075, 0.062, 0.04],
        AQUA,
        wave_base_y,
    )
    # Curled ivory foam crests along wave lips
    vk.add_tube_path(
        [
            (-0.24, wave_base_y + 0.022, 0.092), (-0.18, wave_base_y + 0.038, 0.052),
            (-0.11, wave_base_y + 0.050, 0.022), (-0.03, wave_base_y + 0.058, 0.002),
            (0.05, wave_base_y + 0.048, -0.008), (0.11, wave_base_y + 0.034, -0.012),
        ],
        [0.0035, 0.007, 0.0095, 0.010, 0.0075, 0.004],
        "ivory",
        seg=6,
    )
    vk.add_tube_path(
        [
            (-0.23, wave_base_y + 0.018, 0.152), (-0.16, wave_base_y + 0.032, 0.130),
            (-0.08, wave_base_y + 0.037, 0.120), (-0.02, wave_base_y + 0.030, 0.124),
            (0.03, wave_base_y + 0.018, 0.136),
        ],
        [0.003, 0.0065, 0.0075, 0.006, 0.003],
        "ivory",
        seg=6,
    )
    vk.add_tube_path(
        [
            (-0.20, wave_base_y + 0.042, -0.085), (-0.12, wave_base_y + 0.056, -0.112),
            (-0.03, wave_base_y + 0.065, -0.120), (0.06, wave_base_y + 0.056, -0.110),
            (0.14, wave_base_y + 0.040, -0.090),
        ],
        [0.0035, 0.007, 0.009, 0.007, 0.0035],
        "ivory",
        seg=6,
    )

    # 2) Miniature wooden sailboat riding the wave crest on left-center (broadside 3/4 angle so Front + 3/4 views show full hull & billowed sails)
    _add_sailboat((-0.075, top_y + 0.064, -0.010), rot_g=(-0.06, 0.95, 0.12))

    # 3) Front-right on calmer wave shelf: Heavy chamfered AgedCopper & StarBrass maritime compass
    cx, cy, cz = 0.172, top_y + 0.034, 0.098
    # Heavy chamfered AgedCopper housing
    vk.add_cyl(0.076, 0.072, 0.024, (cx, cy + 0.012, cz), "AgedCopper", seg=8, bevel_caps=0.004)
    # StarBrass bezel ring & 4 cardinal lugs
    vk.add_cyl(0.068, 0.064, 0.010, (cx, cy + 0.026, cz), "StarBrass", seg=16, bevel_caps=0.002)
    for k in range(4):
        ang = k * math.pi * 0.5
        vk.add_cyl(0.006, 0.006, 0.012, (cx + math.cos(ang) * 0.068, cy + 0.024, cz + math.sin(ang) * 0.068), "StarBrass", seg=6, bevel_caps=0.001)
    # Dark dial bed inside bezel
    vk.add_cyl(0.056, 0.056, 0.006, (cx, cy + 0.029, cz), "WroughtIron", seg=16, bevel_caps=0.001)
    # 3D compass star rose (flat horizontal StarBrass 8-point star)
    vk.add_star_3d((cx, cy + 0.0335, cz), 0.047, 0.017, 0.005, 8, "StarBrass", rot_g=(math.pi * 0.5, 0.0, 0.0))
    # Crimson-and-ivory magnetic needle + brass center pivot
    n_yaw = 0.52
    rot_n = Matrix.Rotation(n_yaw, 3, "Y")
    p_n = rot_n @ Vector((0.0, 0.0, 0.021))
    p_s = rot_n @ Vector((0.0, 0.0, -0.021))
    vk.add_box((0.011, 0.006, 0.041), (cx + p_n.x, cy + 0.0375, cz + p_n.z), "FF3322", rot_g=(0, n_yaw, 0), bevel=0.001, bevel_seg=1)
    vk.add_box((0.011, 0.006, 0.041), (cx + p_s.x, cy + 0.0375, cz + p_s.z), "ivory", rot_g=(0, n_yaw, 0), bevel=0.001, bevel_seg=1)
    vk.add_cyl(0.007, 0.005, 0.008, (cx, cy + 0.0385, cz), "StarBrass", seg=8, bevel_caps=0.001)
    # Transparent GreenhousePane glass bezel cover
    vk.add_cyl(0.055, 0.055, 0.002, (cx, cy + 0.042, cz), "GreenhousePane", seg=16, bevel_caps=0.0004)

    vk.finalize_and_export(
        "lesson_sail",
        os.path.join(OUT_DIR, "lesson_sail.glb"),
        os.path.join(SRC_DIR, "lesson_sail.blend"),
    )


# ---------------------------------------------------------------------------
# 4. lesson_trade.glb (商贸 / Commerce)
# ---------------------------------------------------------------------------

def _add_calib_weight(base_g, scale, mat_body="StarBrass", mat_knob="StarBrass"):
    """Stepped cylindrical knob-topped calibration weight grounded at base_g."""
    s = float(scale)
    prof = [
        (0.000, 0.018 * s),
        (0.004 * s, 0.020 * s),
        (0.024 * s, 0.018 * s),
        (0.027 * s, 0.014 * s),
        (0.031 * s, 0.006 * s),
        (0.036 * s, 0.009 * s),
        (0.041 * s, 0.006 * s),
    ]
    vk.add_lathe(prof, base_g, mat_body, seg=12, smooth=True)
    if mat_knob != mat_body:
        vk.add_sphere((0.0075 * s, 0.0075 * s, 0.0075 * s), (base_g[0], base_g[1] + 0.038 * s, base_g[2]), mat_knob, seg=8, rings=4)


def build_lesson_trade():
    vk.clear_scene()
    top_y = gc.add_lesson_plinth()

    # 1) Left-center hero turned StarBrass balance scale
    sx, sz = -0.070, -0.025
    # Stepped octagonal base
    vk.add_cyl(0.088, 0.082, 0.014, (sx, top_y + 0.007, sz), "StarBrass", seg=8, bevel_caps=0.002)
    vk.add_cyl(0.068, 0.062, 0.012, (sx, top_y + 0.020, sz), "AgedCopper", seg=8, bevel_caps=0.002)
    vk.add_cyl(0.052, 0.044, 0.012, (sx, top_y + 0.032, sz), "StarBrass", seg=8, bevel_caps=0.002)

    # Tall turned central pillar rising from Y = top_y + 0.036 up to pivot Y = top_y + 0.305
    pillar_y0 = top_y + 0.036
    pillar_prof = [
        (0.000, 0.026),
        (0.018, 0.020),
        (0.032, 0.028),
        (0.048, 0.016),
        (0.140, 0.012),
        (0.155, 0.018),
        (0.168, 0.011),
        (0.255, 0.010),
        (0.268, 0.015),
    ]
    vk.add_lathe(pillar_prof, (sx, pillar_y0, sz), "StarBrass", seg=12, smooth=True)

    pivot_y = pillar_y0 + 0.276  # ~0.380
    # Pivot yoke & finial needle housing
    vk.add_box((0.024, 0.028, 0.018), (sx, pivot_y, sz), "StarBrass", bevel=0.003, bevel_seg=1)
    vk.add_cyl(0.007, 0.002, 0.032, (sx, pivot_y + 0.030, sz), "StarBrass", seg=8, bevel_caps=0.001)

    # Gently tilted balance beam (left side heavier/lower: roll = +0.105 rad around Z -> left -X drops down!)
    # Check Godot roll: around +Z, (+1, 0, 0) rotates toward +Y (up), (-1, 0, 0) rotates toward -Y (down)!
    beam_roll = 0.105
    beam_half = 0.142
    vk.add_box((beam_half * 2.0 + 0.024, 0.013, 0.013), (sx, pivot_y, sz), "StarBrass", rot_g=(0, 0, beam_roll), bevel=0.0025, bevel_seg=1)
    # Central fulcrum pin + pointer needle attached to beam
    vk.add_cyl(0.006, 0.006, 0.026, (sx, pivot_y, sz), "AgedCopper", seg=8, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.001)
    vk.add_cyl(0.0035, 0.0015, 0.068, (sx + math.sin(beam_roll) * 0.032, pivot_y - math.cos(beam_roll) * 0.032, sz + 0.008), "WroughtIron", seg=6, rot_g=(0, 0, beam_roll + math.pi), bevel_caps=0.0)

    # Compute left & right beam tip positions
    cos_b, sin_b = math.cos(beam_roll), math.sin(beam_roll)
    left_tip = (sx - beam_half * cos_b, pivot_y - beam_half * sin_b, sz)
    right_tip = (sx + beam_half * cos_b, pivot_y + beam_half * sin_b, sz)

    # Two concave StarBrass weighing pans suspended by 3 fine brass rods each
    drop_h = 0.185
    pan_r = 0.068
    pan_prof = [
        (0.000, 0.018),
        (0.004, 0.048),
        (0.011, 0.066),
        (0.017, pan_r),
        (0.018, 0.063),
        (0.009, 0.046),
        (0.006, 0.004),
    ]
    for idx, tip in enumerate((left_tip, right_tip)):
        pan_y = tip[1] - drop_h
        pan_center = (tip[0], pan_y, tip[2])
        # Suspension ring at beam tip
        vk.add_cyl(0.008, 0.008, 0.006, tip, "StarBrass", seg=8, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.001)
        # Concave saucer pan
        vk.add_lathe(pan_prof, pan_center, "StarBrass", seg=16, smooth=True)
        # 3 fine brass suspension rods
        for k in range(3):
            ang = k * (2.0 * math.pi / 3.0) + (0.3 if idx == 0 else -0.3)
            rim_pt = (tip[0] + math.cos(ang) * (pan_r - 0.004), pan_y + 0.015, tip[2] + math.sin(ang) * (pan_r - 0.004))
            vk.add_tube_path([tip, rim_pt], 0.0022, "StarBrass", seg=5)

    # Left pan contents: 3 stepped cylindrical knob-topped calibration weights
    lpan_floor = left_tip[1] - drop_h + 0.007
    _add_calib_weight((left_tip[0] - 0.018, lpan_floor, left_tip[2] - 0.008), 1.05, "WroughtIron", "StarBrass")
    _add_calib_weight((left_tip[0] + 0.020, lpan_floor, left_tip[2] - 0.012), 0.78, "StarBrass", "StarBrass")
    _add_calib_weight((left_tip[0] + 0.005, lpan_floor, left_tip[2] + 0.022), 0.68, "StarBrass", "StarBrass")

    # Right pan contents: small wrapped parcel + plump tied grain pouch
    rpan_floor = right_tip[1] - drop_h + 0.007
    # Tied grain pouch
    px, pz = right_tip[0] - 0.014, right_tip[2] + 0.006
    pouch_prof = [
        (0.000, 0.018),
        (0.012, 0.028),
        (0.028, 0.026),
        (0.038, 0.012),
        (0.044, 0.010),
        (0.052, 0.018),
        (0.055, 0.004),
    ]
    vk.add_lathe(pouch_prof, (px, rpan_floor, pz), "cream", seg=12, jitter=0.05, rng=random.Random(61), smooth=True)
    vk.add_cyl(0.0125, 0.0125, 0.005, (px, rpan_floor + 0.041, pz), "terracotta", seg=10, bevel_caps=0.001)
    # Small twine-wrapped parcel beside pouch
    bx, bz = right_tip[0] + 0.022, right_tip[2] - 0.012
    vk.add_box((0.038, 0.024, 0.032), (bx, rpan_floor + 0.012, bz), "apricot", rot_g=(0, 0.35, 0), bevel=0.003, bevel_seg=1)
    vk.add_box((0.040, 0.026, 0.005), (bx, rpan_floor + 0.012, bz), "cedar", rot_g=(0, 0.35, 0), bevel=0.001, bevel_seg=1)
    vk.add_box((0.005, 0.026, 0.034), (bx, rpan_floor + 0.012, bz), "cedar", rot_g=(0, 0.35, 0), bevel=0.001, bevel_seg=1)

    # 2) Beside scale base: slotted wooden weight block with 2 spare weights + tiny stacked StarBrass coins
    wx, wz = -0.145, 0.135
    vk.add_box((0.115, 0.024, 0.058), (wx, top_y + 0.012, wz), "oak", rot_g=(0, 0.14, 0), bevel=0.003, bevel_seg=1)
    # Two dark recessed well collars + spare calibration weights
    rot_wb = Matrix.Rotation(0.14, 3, "Y")
    for k, sc in enumerate((0.82, 0.66)):
        v = rot_wb @ Vector(((k - 0.5) * 0.048, 0.0, 0.0))
        vk.add_cyl(0.019 * sc, 0.019 * sc, 0.004, (wx + v.x, top_y + 0.025, wz + v.z), "bark", seg=10, bevel_caps=0.001)
        _add_calib_weight((wx + v.x, top_y + 0.026, wz + v.z), sc, "StarBrass" if k == 0 else "WroughtIron", "StarBrass")

    # Tiny stacked StarBrass coins near front-center
    coin_stacks = [
        (0.045, 0.125, 5),
        (0.078, 0.138, 3),
        (0.062, 0.102, 2),
    ]
    for cx_c, cz_c, n_coins in coin_stacks:
        for ci in range(n_coins):
            jx = (0.0015 if ci % 2 else -0.001)
            vk.add_cyl(0.013, 0.013, 0.0035, (cx_c + jx, top_y + 0.0018 + ci * 0.0036, cz_c), "StarBrass", seg=10, bevel_caps=0.0008)

    # 3) Front-right: turned StarBrass spring-clip price stand holding clean blank beveled ivory tag card
    tx, tz = 0.188, 0.088
    stand_prof = [
        (0.000, 0.036),
        (0.006, 0.033),
        (0.012, 0.018),
        (0.018, 0.008),
        (0.085, 0.0065),
        (0.095, 0.011),
        (0.102, 0.007),
    ]
    vk.add_lathe(stand_prof, (tx, top_y, tz), "StarBrass", seg=14, smooth=True)
    # Spring-clip jaws & clean blank beveled ivory tag card (ZERO text)
    tyaw = -0.32
    tpitch = -0.20
    vk.add_box((0.022, 0.018, 0.014), (tx, top_y + 0.106, tz), "StarBrass", rot_g=(tpitch, tyaw, 0), bevel=0.002, bevel_seg=1)
    vk.add_box((0.092, 0.062, 0.007), (tx, top_y + 0.132, tz + 0.004), "ivory", rot_g=(tpitch, tyaw, 0), bevel=0.0025, bevel_seg=1)
    # Front spring-clip brass clasp gripping lower edge of blank ivory card
    vk.add_box((0.020, 0.018, 0.004), (tx - 0.002, top_y + 0.110, tz + 0.009), "StarBrass", rot_g=(tpitch, tyaw, 0), bevel=0.001, bevel_seg=1)

    vk.finalize_and_export(
        "lesson_trade",
        os.path.join(OUT_DIR, "lesson_trade.glb"),
        os.path.join(SRC_DIR, "lesson_trade.blend"),
    )


if __name__ == "__main__":
    build_lesson_build()
    build_lesson_food()
    build_lesson_sail()
    build_lesson_trade()
    print("[BUILD_G2 COMPLETE]")

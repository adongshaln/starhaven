"""Group D Modeler (Living Buildings: fire, kitchen, camp, hall) for Stargrain Valley (星穗镇).

Generates 4 P0 models in 模型交付/D/ (and .blend files in 模型交付/D/source/):
  1. fire.glb
  2. kitchen.glb
  3. camp.glb
  4. hall.glb

Execute with:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/D/source/build_group_d.py"
"""

import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

COMMON_DIR = "/Users/mac/Documents/all project/模拟/模型交付/common"
if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import valley_kit as vk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/D"
SRC_DIR = os.path.join(OUT_DIR, "source")


# ---------------------------------------------------------------------------
# Custom volumetric bmesh helpers (always closed solids with outward normals)
# ---------------------------------------------------------------------------
def add_thick_quad_panel(p0, p1, p2, p3, thickness, color_or_mat, smooth=False, shade_top=1.06, shade_bot=0.82):
    """Creates a closed volumetric slab extruded along the quad normal centered on (p0..p3)."""
    pts_b = [vk.g2b(*p) for p in (p0, p1, p2, p3)]
    v1 = pts_b[1] - pts_b[0]
    v2 = pts_b[2] - pts_b[0]
    n = v1.cross(v2)
    if n.length < 1e-6:
        n = Vector((0, 0, 1))
    else:
        n.normalize()
    half = n * (thickness * 0.5)

    bm = bmesh.new()
    top = [bm.verts.new(p + half) for p in pts_b]
    bot = [bm.verts.new(p - half) for p in pts_b]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    for i in range(4):
        ni = (i + 1) % 4
        bm.faces.new((bot[i], bot[ni], top[ni], top[i]))
    return vk._new_obj("QuadSlab", bm, (0, 0, 0), (0, 0, 0), color_or_mat, shade_top, shade_bot, 0.0, None, smooth)


def add_thick_tri_panel(p0, p1, p2, thickness, color_or_mat, smooth=False, shade_top=1.06, shade_bot=0.82):
    """Creates a closed volumetric triangular prism centered on (p0, p1, p2)."""
    pts_b = [vk.g2b(*p) for p in (p0, p1, p2)]
    n = (pts_b[1] - pts_b[0]).cross(pts_b[2] - pts_b[0])
    if n.length < 1e-6:
        n = Vector((0, 0, 1))
    else:
        n.normalize()
    half = n * (thickness * 0.5)

    bm = bmesh.new()
    top = [bm.verts.new(p + half) for p in pts_b]
    bot = [bm.verts.new(p - half) for p in pts_b]
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    for i in range(3):
        ni = (i + 1) % 3
        bm.faces.new((bot[i], bot[ni], top[ni], top[i]))
    return vk._new_obj("TriSlab", bm, (0, 0, 0), (0, 0, 0), color_or_mat, shade_top, shade_bot, 0.0, None, smooth)


def add_beam_between(p0, p1, radius, color_or_mat, seg=8, cap_ends=True):
    """Sweeps a straight cylindrical beam/rod between two Godot coordinates."""
    return vk.add_tube_path([p0, p1], radius, color_or_mat, seg=seg, cap_ends=cap_ends)


def add_ring_torus(center_g, major_r, minor_r, color_or_mat, major_seg=20, minor_seg=8, rot_g=(0, 0, 0)):
    """Creates a closed torus ring lying in Godot XZ plane around center_g (or rotated by rot_g)."""
    bm = bmesh.new()
    rings = []
    for i in range(major_seg):
        theta = 2.0 * math.pi * i / major_seg
        cx = math.cos(theta) * major_r
        cy = -math.sin(theta) * major_r
        rad_dir = Vector((math.cos(theta), -math.sin(theta), 0.0))
        up_dir = Vector((0.0, 0.0, 1.0))
        ring = []
        for j in range(minor_seg):
            phi = 2.0 * math.pi * j / minor_seg
            p = Vector((cx, cy, 0.0)) + (rad_dir * math.cos(phi) + up_dir * math.sin(phi)) * minor_r
            ring.append(bm.verts.new(p))
        rings.append(ring)

    for i in range(major_seg):
        ni = (i + 1) % major_seg
        for j in range(minor_seg):
            nj = (j + 1) % minor_seg
            bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))
    return vk._new_obj("Torus", bm, center_g, rot_g, color_or_mat, 1.08, 0.80, 0.0, None, True)


def add_flame_tongue(base_g, height, base_r, lean_x, lean_z, color_or_mat, seg=8):
    """Sculpted curved volumetric flame tongue."""
    bx, by, bz = base_g
    pts = []
    radii = []
    steps = 5
    for i in range(steps):
        t = i / (steps - 1)
        px = bx + lean_x * (t ** 1.4) + math.sin(t * math.pi) * (lean_x * 0.25)
        py = by + height * t
        pz = bz + lean_z * (t ** 1.4)
        pts.append((px, py, pz))
        r = base_r * math.sin(max(0.05, min(0.95, (1.0 - t * 0.88) * 0.72 + 0.12)) * math.pi)
        if i == steps - 1:
            r = 0.005
        radii.append(max(0.005, r))
    return vk.add_tube_path(pts, radii, color_or_mat, seg=seg, cap_ends=True, smooth=True, shade_top=1.15, shade_bot=0.90)


def add_split_log(center_g, length, radius, rot_g, bark_hex="bark", core_hex="honey_wood", charred_tip=False):
    """Builds a split firewood log with bark shell and light split wood face."""
    cx, cy, cz = center_g
    # Main cylindrical log body slightly squashed
    vk.add_cyl(radius, radius * 0.92, length, (cx, cy, cz), bark_hex, seg=8, rot_g=rot_g, bevel_caps=0.005, scale_xz=(1.0, 0.72))
    # Lighter wood end caps (proud slightly for end-grain read)
    rot_m = vk.g2b_rot(rot_g).to_matrix()
    for end_sign in (-1, 1):
        local_end = Vector((0.0, 0.0, end_sign * (length * 0.5 + 0.002)))
        w_off = rot_m @ local_end
        # Convert Blender offset back to Godot: gx=bx, gy=bz, gz=-by
        gx, gy, gz = cx + w_off.x, cy + w_off.z, cz - w_off.y
        col = "iron" if (charred_tip and end_sign > 0) else core_hex
        vk.add_cyl(radius * 0.82, radius * 0.82, 0.012, (gx, gy, gz), col, seg=8, rot_g=rot_g, bevel_caps=0.002, scale_xz=(0.95, 0.68))


def add_wooden_bowl(center_g, radius, height, outer_hex, inner_hex, seg=14):
    """Volumetric lathe wooden/ceramic bowl with recessed hollow interior."""
    cx, cy, cz = center_g
    profile = [
        (0.0, radius * 0.48),
        (height * 0.18, radius * 0.56),
        (height * 0.62, radius * 0.92),
        (height * 0.96, radius),
        (height, radius * 0.96),
        (height * 0.86, radius * 0.84),
        (height * 0.25, radius * 0.44),
    ]
    vk.add_lathe(profile, (cx, cy, cz), outer_hex, seg=seg, smooth=True)
    # Soup / inner fill disc optional handled separately; add inner bottom cap tint
    vk.add_cyl(radius * 0.44, radius * 0.44, 0.012, (cx, cy + height * 0.24, cz), inner_hex, seg=seg, bevel_caps=0.002)


def add_scallop_valance(x0, x1, y_top, z, count, radius, thickness, col_a, col_b, rot_x=0.0):
    """Row of volumetric scalloped awning valance tabs along X."""
    span = x1 - x0
    step = span / count
    for i in range(count):
        cx = x0 + step * (i + 0.5)
        col = col_a if i % 2 == 0 else col_b
        vk.add_box((step * 0.96, radius * 0.72, thickness), (cx, y_top - radius * 0.36, z), col, rot_g=(rot_x, 0, 0), bevel=0.0, smooth=False)
        vk.add_cyl(step * 0.48, step * 0.48, thickness, (cx, y_top - radius * 0.72, z), col, seg=8, rot_g=(math.pi * 0.5 + rot_x, 0, 0), bevel_caps=0.0)


def add_tent_body(center_g, width, height, depth, fly_hex, trim_hex="ivory", yaw=0.0, mat_colors=("sage", "wheat_gold"), seed=0):
    """Constructs a complete double-layered A-frame canvas tent with folded flaps, ridge pole, sleeping mats & guy-ropes."""
    cx, cy, cz = center_g
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def wp(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    hw = width * 0.5
    hd = depth * 0.5
    wall_t = 0.042
    slope_len = math.hypot(hw, height)
    slope_ang = math.atan2(height, hw)

    # Inner cream/canvas lining slightly inside the outer flysheet (flat-shaded to avoid diagonal box-bevel artifacts)
    in_hw = hw * 0.88
    in_h = height * 0.90
    in_d = depth * 0.90
    in_slope = math.hypot(in_hw, in_h)
    in_ang = math.atan2(in_h, in_hw)
    for side in (-1, 1):
        # Inner tent wall
        vk.add_box(
            (in_slope, 0.032, in_d),
            wp(side * in_hw * 0.5, in_h * 0.5 + 0.01, -0.02),
            "cream",
            rot_g=(0, yaw, -side * in_ang),
            bevel=0.004,
            bevel_seg=1,
            smooth=False,
        )
        # Outer colored flysheet slab
        vk.add_box(
            (slope_len + 0.08, wall_t, depth),
            wp(side * hw * 0.5, height * 0.5 + 0.02, 0.0),
            fly_hex,
            rot_g=(0, yaw, -side * slope_ang),
            bevel=0.008,
            bevel_seg=1,
            smooth=False,
        )
        # Ivory front & back trim edges on outer flysheet
        for z_end in (-hd + 0.035, hd - 0.035):
            vk.add_box(
                (slope_len + 0.11, wall_t + 0.018, 0.075),
                wp(side * hw * 0.5, height * 0.5 + 0.024, z_end),
                trim_hex,
                rot_g=(0, yaw, -side * slope_ang),
                bevel=0.005,
                bevel_seg=1,
                smooth=False,
            )
        # Rolled lower eave hem along outer sides
        add_beam_between(wp(side * (hw + 0.02), 0.03, -hd), wp(side * (hw + 0.02), 0.03, hd), 0.026, trim_hex, seg=6)

    # Rear solid canvas gable end + shadowed interior dark recess
    add_thick_tri_panel(
        wp(-in_hw, 0.02, -in_d * 0.5),
        wp(in_hw, 0.02, -in_d * 0.5),
        wp(0.0, in_h, -in_d * 0.5),
        0.045,
        fly_hex,
    )
    # Dark interior floor & shadowed back wall
    vk.add_box((in_hw * 1.85, 0.03, in_d * 0.92), wp(0.0, 0.015, -0.02), "493C46", rot_g=(0, yaw, 0), bevel=0.004, bevel_seg=1, smooth=False)
    add_thick_tri_panel(
        wp(-in_hw * 0.85, 0.03, -in_d * 0.42),
        wp(in_hw * 0.85, 0.03, -in_d * 0.42),
        wp(0.0, in_h * 0.85, -in_d * 0.42),
        0.04,
        "3D313B",
    )

    # Front upper gable valance + folded-back entrance flaps
    front_z = in_d * 0.5 - 0.02
    add_thick_tri_panel(
        wp(-in_hw * 0.34, in_h * 0.66, front_z),
        wp(in_hw * 0.34, in_h * 0.66, front_z),
        wp(0.0, in_h, front_z),
        0.038,
        fly_hex,
    )
    for side in (-1, 1):
        # Folded-back draped entrance wing
        add_thick_tri_panel(
            wp(side * in_hw * 0.96, 0.03, front_z),
            wp(side * in_hw * 0.56, 0.05, front_z + 0.14),
            wp(side * in_hw * 0.32, in_h * 0.72, front_z + 0.04),
            0.036,
            fly_hex,
        )
        # Rope tie-back ring around folded flap
        vk.add_box((0.08, 0.04, 0.06), wp(side * in_hw * 0.62, in_h * 0.36, front_z + 0.08), trim_hex, rot_g=(0, yaw, side * 0.35), bevel=0.005, bevel_seg=1)

    # Cedar ridge pole & A-frame front/rear framing poles (angled along doorway sides so doorway stays open!)
    ridge_y = height + 0.045
    add_beam_between(wp(0.0, ridge_y, -hd - 0.12), wp(0.0, ridge_y, hd + 0.12), 0.040, "cedar", seg=8)
    # Rear vertical ridge pole
    add_beam_between(wp(0.0, -0.02, -hd - 0.05), wp(0.0, ridge_y + 0.05, -hd - 0.05), 0.032, "cedar", seg=8)
    vk.add_sphere((0.044, 0.044, 0.044), wp(0.0, ridge_y + 0.07, -hd - 0.05), "wheat_gold", seg=8, rings=5)
    # Front A-frame shear poles flanking the entrance opening
    for side in (-1, 1):
        add_beam_between(wp(side * (hw * 0.92), -0.02, hd + 0.05), wp(0.0, ridge_y + 0.05, hd + 0.05), 0.030, "cedar", seg=7)
    vk.add_sphere((0.044, 0.044, 0.044), wp(0.0, ridge_y + 0.07, hd + 0.05), "wheat_gold", seg=8, rings=5)

    # Rolled sleeping mats inside tent entrance (clearly visible)
    n_mats = 2 if width > 1.7 else 1
    for mi in range(n_mats):
        mx = (-0.28 + mi * 0.56) if n_mats == 2 else 0.0
        mcol = mat_colors[mi % len(mat_colors)]
        mz = -0.10 + mi * 0.08
        # Unrolled flat sleeping pad + rolled bolster pillow
        vk.add_box((0.44, 0.05, 1.12), wp(mx, 0.06, mz), mcol, rot_g=(0, yaw, 0), bevel=0.010, bevel_seg=1)
        vk.add_cyl(0.105, 0.105, 0.42, wp(mx, 0.135, mz + 0.44), mcol, seg=10, rot_g=(0, yaw, math.pi * 0.5), bevel_caps=0.01)
        # Strap around rolled pillow
        vk.add_cyl(0.112, 0.112, 0.034, wp(mx, 0.135, mz + 0.44), "cedar", seg=10, rot_g=(0, yaw, math.pi * 0.5), bevel_caps=0.004)

    # Wooden corner pegs & taut guy-ropes
    for side in (-1, 1):
        for kz in (-hd * 0.78, 0.0, hd * 0.78):
            grommet = wp(side * (hw + 0.02), 0.06, kz)
            peg_top = wp(side * (hw + 0.16), 0.10, kz + (0.08 if kz > 0 else (-0.08 if kz < 0 else 0.0)))
            peg_bot = wp(side * (hw + 0.12), -0.04, kz + (0.07 if kz > 0 else (-0.07 if kz < 0 else 0.0)))
            add_beam_between(peg_bot, peg_top, 0.020, "oak", seg=6)
            add_beam_between(grommet, peg_top, 0.009, "F2DF99", seg=5)


def add_pigment_barrel(base_g, scale=1.0, hoop_hex="iron"):
    """Stave oak barrel using strictly Pigment material for camp.glb."""
    bx, by, bz = base_g
    s = float(scale)
    vk.add_lathe(
        [(0.0, 0.26 * s), (0.18 * s, 0.31 * s), (0.38 * s, 0.33 * s), (0.58 * s, 0.31 * s), (0.72 * s, 0.27 * s)],
        (bx, by, bz),
        "oak",
        seg=14,
        smooth=True,
    )
    for hk in (0.12, 0.36, 0.60):
        r_h = 0.298 * s if hk != 0.36 else 0.336 * s
        vk.add_cyl(r_h, r_h, 0.042 * s, (bx, by + hk * s, bz), hoop_hex, seg=14, bevel_caps=0.004)
    vk.add_cyl(0.255 * s, 0.255 * s, 0.03 * s, (bx, by + 0.715 * s, bz), "cedar", seg=14, bevel_caps=0.005)


def add_camp_crate(center_g, size=(0.56, 0.42, 0.46), yaw=0.18):
    """Wooden ration crate with frame rails, slats, and camp provisions."""
    cx, cy, cz = center_g
    w, h, d = size
    # Inner box
    vk.add_box((w * 0.90, h * 0.88, d * 0.90), (cx, cy + h * 0.5, cz), "honey_wood", rot_g=(0, yaw, 0), bevel=0.008, bevel_seg=1)
    # Corner posts & top/bottom rails
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def wp(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    for sx in (-1, 1):
        for sz in (-1, 1):
            vk.add_box((0.06, h, 0.06), wp(sx * (w * 0.45), h * 0.5, sz * (d * 0.45)), "oak", rot_g=(0, yaw, 0), bevel=0.006, bevel_seg=1)
    for ry in (0.04, h - 0.04):
        for sz in (-1, 1):
            vk.add_box((w, 0.065, 0.045), wp(0, ry, sz * (d * 0.47)), "oak", rot_g=(0, yaw, 0), bevel=0.005, bevel_seg=1)
        for sx in (-1, 1):
            vk.add_box((0.045, 0.065, d), wp(sx * (w * 0.47), ry, 0), "oak", rot_g=(0, yaw, 0), bevel=0.005, bevel_seg=1)
    # Top planks
    for k in range(3):
        lz = (k - 1) * (d * 0.28)
        vk.add_box((w * 0.96, 0.035, d * 0.24), wp(0, h + 0.01, lz), "honey_wood", rot_g=(0, yaw, 0), bevel=0.005, bevel_seg=1)
    # Provisions on top: round cheese/bread + tin mug + apple
    vk.add_cyl(0.11, 0.10, 0.07, wp(-0.08, h + 0.06, 0.02), "wheat_warm", seg=10, bevel_caps=0.01)
    vk.add_cyl(0.055, 0.055, 0.10, wp(0.12, h + 0.075, -0.05), "sea_teal", seg=10, bevel_caps=0.006)
    vk.add_sphere((0.045, 0.042, 0.045), wp(0.11, h + 0.065, 0.09), "tomato_red", seg=8, rings=6)


# ---------------------------------------------------------------------------
# 1. fire.glb (~2.71 x 1.58 x 1.78 m | 5,000-11,000 tris | Pigment, Lantern)
# ---------------------------------------------------------------------------
def build_fire():
    vk.clear_scene()
    rng = random.Random(401)

    # Dark ash/charcoal bed in the pit
    vk.add_cyl(0.64, 0.60, 0.045, (0.0, 0.015, 0.0), "soil_dry_dark", seg=18, bevel_caps=0.008)
    vk.add_cyl(0.46, 0.42, 0.040, (0.0, 0.032, 0.0), "332B29", seg=14, bevel_caps=0.006)

    # Glowing ember bed coals
    for i in range(11):
        ang = i * 2.0 * math.pi / 11.0 + rng.uniform(-0.18, 0.18)
        rad = rng.uniform(0.06, 0.34)
        col = "Lantern" if i % 2 == 0 else "tomato_red"
        vk.add_sphere(
            (rng.uniform(0.045, 0.075), rng.uniform(0.03, 0.05), rng.uniform(0.04, 0.07)),
            (math.cos(ang) * rad, 0.055, math.sin(ang) * rad),
            col,
            seg=7,
            rings=5,
            noise=0.18,
            seed=i + 12,
            smooth=False,
        )

    # Circle of 12 sculpted mossy/charred fieldstones
    stone_cols = ["stone", "stone_mid", "stone_dark"]
    for i in range(12):
        ang = i * 2.0 * math.pi / 12.0 + rng.uniform(-0.06, 0.06)
        r_ring = 0.72 + rng.uniform(-0.025, 0.025)
        sx = math.cos(ang) * r_ring
        sz = math.sin(ang) * r_ring
        rx = rng.uniform(0.15, 0.19)
        ry = rng.uniform(0.11, 0.145)
        rz = rng.uniform(0.14, 0.175)
        vk.add_sphere(
            (rx, ry, rz),
            (sx, ry * 0.65, sz),
            stone_cols[i % 3],
            seg=10,
            rings=6,
            rot_g=(0, ang, 0),
            noise=0.16,
            seed=100 + i,
            smooth=True,
        )
        # Subtle mossy patches on outer flanks of alternating stones
        if i % 3 == 0:
            vk.add_sphere(
                (rx * 0.55, ry * 0.45, rz * 0.55),
                (sx + math.cos(ang) * 0.07, ry * 0.75, sz + math.sin(ang) * 0.07),
                "sage",
                seg=7,
                rings=4,
                noise=0.14,
                seed=200 + i,
            )

    # Criss-crossed split firewood logs over ash bed
    for i in range(6):
        ang = i * math.pi / 3.0 + 0.24
        lx = math.cos(ang) * 0.18
        lz = math.sin(ang) * 0.18
        add_split_log(
            (lx, 0.14 + (i % 2) * 0.035, lz),
            0.76,
            0.058,
            rot_g=(math.pi * 0.42, ang, 0.0),
            bark_hex="cedar" if i % 2 == 0 else "bark",
            core_hex="honey_wood",
            charred_tip=True,
        )

    # Layered volumetric glowing Lantern flames & outer orange tongues
    outer_flames = [
        ((0.0, 0.14, 0.0), 0.46, 0.085, 0.03, -0.02, "carrot_orange"),
        ((-0.11, 0.13, 0.07), 0.37, 0.065, -0.06, 0.05, "pumpkin_orange"),
        ((0.10, 0.13, -0.08), 0.39, 0.068, 0.05, -0.05, "carrot_orange"),
        ((0.07, 0.14, 0.10), 0.33, 0.058, 0.04, 0.06, "tomato_red"),
    ]
    for base_g, fh, fr, lx, lz, col in outer_flames:
        add_flame_tongue(base_g, fh, fr, lx, lz, col, seg=6)

    core_flames = [
        ((0.0, 0.16, 0.0), 0.43, 0.065, -0.02, 0.02),
        ((-0.06, 0.15, -0.04), 0.34, 0.050, -0.04, -0.03),
        ((0.05, 0.15, 0.05), 0.31, 0.046, 0.03, 0.04),
    ]
    for base_g, fh, fr, lx, lz in core_flames:
        add_flame_tongue(base_g, fh, fr, lx, lz, "Lantern", seg=6)

    # Rising ember sparks
    for i in range(6):
        ang = i * 1.15
        r_sp = 0.07 + (i % 3) * 0.05
        vk.add_sphere(
            (0.015, 0.022, 0.015),
            (math.cos(ang) * r_sp, 0.54 + i * 0.065, math.sin(ang) * r_sp),
            "Lantern" if i % 2 == 0 else "wheat_gold",
            seg=5,
            rings=4,
            smooth=False,
        )

    # Lashed twin cedar A-frame cooking poles & crossbar
    apex_y = 1.32
    for side in (-1, 1):
        px_base = side * 0.86
        px_top = side * 0.80
        for z_sign in (-1, 1):
            p_bot = (px_base, -0.04, z_sign * 0.50)
            p_top = (px_top, apex_y + 0.17, -z_sign * 0.08)
            add_beam_between(p_bot, p_top, 0.042, "cedar", seg=7)
        # Rope lashing wrap at A-frame crossing
        add_ring_torus((side * 0.81, apex_y, 0.0), 0.065, 0.022, "wheat_warm", major_seg=10, minor_seg=5, rot_g=(0, 0, math.pi * 0.5))

    # Horizontal crossbar
    add_beam_between((-0.98, apex_y, 0.0), (0.98, apex_y, 0.0), 0.045, "bark", seg=8)
    for side in (-1, 1):
        add_beam_between((side * 0.81, apex_y, -0.09), (side * 0.81, apex_y, 0.09), 0.025, "F2DF99", seg=5)

    # WroughtIron hanging chain & hook
    add_ring_torus((0.0, apex_y, 0.0), 0.056, 0.014, "WroughtIron", major_seg=10, minor_seg=5, rot_g=(0, 0, math.pi * 0.5))
    for k in range(5):
        cy_link = apex_y - 0.06 - k * 0.052
        rot_y_link = (k % 2) * (math.pi * 0.5)
        add_ring_torus((0.0, cy_link, 0.0), 0.028, 0.009, "WroughtIron", major_seg=8, minor_seg=5, rot_g=(math.pi * 0.5, rot_y_link, 0))
    # S-hook at bottom of chain
    vk.add_tube_path(
        [(0.0, 1.04, 0.0), (0.025, 1.00, 0.0), (-0.02, 0.96, 0.0), (0.0, 0.93, 0.0)],
        0.011,
        "WroughtIron",
        seg=5,
    )

    # Cast-iron cauldron hanging over flames
    caul_bot_y = 0.58
    caul_prof = [
        (0.0, 0.16),
        (0.06, 0.27),
        (0.16, 0.34),
        (0.27, 0.33),
        (0.32, 0.29),
        (0.35, 0.325),
        (0.37, 0.315),
        (0.34, 0.27),
    ]
    vk.add_lathe(caul_prof, (0.0, caul_bot_y, 0.0), "WroughtIron", seg=16, smooth=True)
    # Bail ears & arched bail handle
    for side in (-1, 1):
        vk.add_box((0.04, 0.05, 0.04), (side * 0.32, caul_bot_y + 0.34, 0.0), "WroughtIron", bevel=0.005, bevel_seg=1)
    bail_pts = []
    for k in range(9):
        t = k / 8.0
        ang = math.pi * t
        bail_pts.append((-0.32 * math.cos(ang), caul_bot_y + 0.34 + 0.14 * math.sin(ang), 0.0))
    vk.add_tube_path(bail_pts, 0.012, "WroughtIron", seg=5)

    # Simmering golden vegetable soup inside cauldron
    soup_y = caul_bot_y + 0.325
    vk.add_cyl(0.265, 0.265, 0.022, (0.0, soup_y, 0.0), "wheat_gold", seg=14, bevel_caps=0.003)
    # Chunky vegetables & herb leaves embedded neatly in soup
    for j in range(8):
        a = j * math.pi * 0.25 + 0.2
        vr = 0.10 + (j % 2) * 0.065
        vcol = ["carrot_orange", "sage", "cream", "tomato_red"][j % 4]
        vk.add_sphere((0.032, 0.014, 0.028), (math.cos(a) * vr, soup_y + 0.008, math.sin(a) * vr), vcol, seg=6, rings=4)

    # Two rustic split-log benches flanking left & right (W ~ 2.71m, D ~ 1.78m)
    for side in (-1, 1):
        bx = side * 1.15
        # Split-log seat plank (dark bark bottom + honey_wood planed top)
        vk.add_cyl(0.19, 0.19, 1.76, (bx, 0.28, 0.0), "bark", seg=10, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.01, scale_xz=(1.08, 0.58))
        vk.add_box((0.39, 0.075, 1.78), (bx, 0.345, 0.0), "honey_wood", bevel=0.012, bevel_seg=1)
        # End-grain rings on front & back of log seat
        for z_end in (-0.88, 0.88):
            vk.add_box((0.35, 0.055, 0.015), (bx, 0.345, z_end), "cream", bevel=0.004, bevel_seg=1)
        # Two notched log-stump legs
        for lz in (-0.60, 0.60):
            vk.add_cyl(0.125, 0.115, 0.36, (bx, 0.12, lz), "bark", seg=10, bevel_caps=0.01)
            vk.add_box((0.07, 0.04, 0.16), (bx, 0.29, lz), "cedar", bevel=0.006, bevel_seg=1)

    # Left bench props: stacked wooden bowls + soup ladle
    lbx = -1.15
    add_wooden_bowl((lbx, 0.382, -0.35), 0.12, 0.068, "oak", "honey_wood", seg=12)
    add_wooden_bowl((lbx + 0.015, 0.435, -0.34), 0.115, 0.065, "cedar", "oak", seg=12)
    add_wooden_bowl((lbx - 0.01, 0.486, -0.36), 0.11, 0.062, "oak", "honey_wood", seg=12)
    # Ladle resting on bench beside stacked bowls
    vk.add_cyl(0.052, 0.042, 0.032, (lbx + 0.02, 0.398, 0.18), "honey_wood", seg=8, bevel_caps=0.004)
    add_beam_between((lbx + 0.02, 0.405, 0.21), (lbx - 0.04, 0.435, 0.56), 0.014, "oak", seg=5)

    # Right bench props: ceramic bowl with stew + enameled mug + tidy kindling neatly inside bench span
    rbx = 1.15
    add_wooden_bowl((rbx, 0.382, 0.22), 0.115, 0.065, "cream", "wheat_gold", seg=12)
    vk.add_cyl(0.088, 0.088, 0.016, (rbx, 0.428, 0.22), "wheat_gold", seg=10, bevel_caps=0.002)
    vk.add_cyl(0.055, 0.050, 0.11, (rbx - 0.03, 0.438, -0.28), "sea_teal", seg=10, bevel_caps=0.005)
    # Tidy kindling tucked cleanly beside right bench inner edge (x=0.88, z=0.05)
    add_split_log((0.88, 0.042, 0.18), 0.42, 0.040, (math.pi * 0.5, 0.05, 0.0), "cedar", "honey_wood")
    add_split_log((0.83, 0.040, 0.22), 0.40, 0.036, (math.pi * 0.5, -0.06, 0.0), "bark", "cream")

    return vk.finalize_and_export(
        "fire",
        os.path.join(OUT_DIR, "fire.glb"),
        os.path.join(SRC_DIR, "fire.blend"),
    )


# ---------------------------------------------------------------------------
# 2. kitchen.glb (~3.93 x 2.67 x 3.32 m | 9,000-20,000 tris | Pigment, Lantern)
# ---------------------------------------------------------------------------
def build_kitchen():
    vk.clear_scene()
    rng = random.Random(402)

    # Honey-timber deck plinth (~3.90 x 0.14 x 2.85 m), centered at Z=-0.05 so stools sit cleanly on deck
    deck_cz = -0.05
    vk.add_box((3.90, 0.09, 2.85), (0.0, 0.045, deck_cz), "oak", bevel=0.014, bevel_seg=1)
    # Individual deck planks on top (Y=0.09..0.14)
    n_planks = 9
    pw = 3.84 / n_planks
    for i in range(n_planks):
        px = -1.92 + pw * (i + 0.5)
        col = "honey_wood" if i % 2 == 0 else "D19151"
        vk.add_box((pw * 0.94, 0.055, 2.79), (px, 0.114, deck_cz), col, bevel=0.008, bevel_seg=1, jitter=0.04, rng=rng)
    # Front stone step apron & rear hearth extension
    vk.add_box((3.40, 0.075, 0.34), (0.0, 0.038, 1.38), "stone_mid", bevel=0.012, bevel_seg=1)

    # 4 sturdy chamfered timber posts with stone bases & angled knee-braces
    post_xs = (-1.66, 1.66)
    post_zs = (-1.18, 0.34)
    beam_y = 1.98
    for sx in post_xs:
        for sz in post_zs:
            vk.add_box((0.22, 0.12, 0.22), (sx, 0.18, sz), "stone_dark", bevel=0.012, bevel_seg=1)
            vk.add_box((0.14, 1.84, 0.14), (sx, 1.08, sz), "oak", bevel=0.018, bevel_seg=1)
            # Chamfered cap collar
            vk.add_box((0.18, 0.06, 0.18), (sx, 1.94, sz), "cedar", bevel=0.010, bevel_seg=1)
        # Longitudinal top beam along Z + knee braces
        vk.add_box((0.13, 0.13, 1.88), (sx, beam_y, -0.42), "cedar", bevel=0.012, bevel_seg=1)
        for sz, dir_z in ((-1.18, 1.0), (0.34, -1.0)):
            add_beam_between((sx, 1.56, sz), (sx, 1.94, sz + dir_z * 0.36), 0.044, "cedar", seg=6)
        # Side wooden rail between posts
        vk.add_box((0.08, 0.09, 1.46), (sx, 0.86, -0.42), "honey_wood", bevel=0.008, bevel_seg=1)

    # Front & rear header beams along X + front knee braces
    for sz in post_zs:
        vk.add_box((3.64, 0.13, 0.13), (0.0, beam_y, sz), "cedar", bevel=0.012, bevel_seg=1)
        for sx in post_xs:
            dir_x = -1.0 if sx > 0 else 1.0
            add_beam_between((sx, 1.56, sz), (sx + dir_x * 0.36, 1.94, sz), 0.044, "cedar", seg=6)

    # Pitched terracotta-and-ivory striped fabric awning with scalloped valance
    ridge_z = -0.42
    ridge_y = 2.57
    eave_y = 2.04
    half_span_z = 1.20
    slope_len = math.hypot(half_span_z, ridge_y - eave_y)
    slope_ang = math.atan2(ridge_y - eave_y, half_span_z)

    n_stripes = 11
    aw_w = 3.84
    sw = aw_w / n_stripes
    for i in range(n_stripes):
        sx = -aw_w * 0.5 + sw * (i + 0.5)
        col = "terracotta" if i % 2 == 0 else "ivory"
        for z_sign in (-1, 1):
            mid_z = ridge_z + z_sign * half_span_z * 0.5
            mid_y = (ridge_y + eave_y) * 0.5
            vk.add_box(
                (sw * 0.99, 0.062, slope_len + 0.04),
                (sx, mid_y, mid_z),
                col,
                rot_g=(z_sign * slope_ang, 0, 0),
                bevel=0.006,
                bevel_seg=1,
                smooth=False,
            )
    # Ridge cap & awning end poles
    vk.add_box((aw_w + 0.06, 0.08, 0.13), (0.0, ridge_y + 0.03, ridge_z), "cedar", bevel=0.010, bevel_seg=1)
    vk.add_cyl(0.042, 0.042, aw_w + 0.08, (0.0, ridge_y + 0.055, ridge_z), "ivory", seg=8, rot_g=(0, 0, math.pi * 0.5), bevel_caps=0.004)
    # Scalloped valance along front (+Z) and back (-Z) eaves
    add_scallop_valance(-1.90, 1.90, eave_y + 0.01, ridge_z + half_span_z + 0.01, 11, 0.11, 0.040, "terracotta", "ivory")
    add_scallop_valance(-1.90, 1.90, eave_y + 0.01, ridge_z - half_span_z - 0.01, 11, 0.11, 0.040, "terracotta", "ivory")

    # Warm hanging Lantern fixtures under front eaves
    for lx in (-1.18, 1.18):
        vk.add_lantern_fixture((lx, 1.72, 0.34), scale=0.85, hanging=True)
    vk.add_lantern_fixture((0.0, 1.76, -0.78), scale=0.70, hanging=True)

    # Rear rustic brick/stone cooking hearth (Z ~ -0.72 to -1.68)
    hearth_z = -0.96
    # Stone hearth base plinth & side cheeks
    vk.add_box((1.72, 0.68, 0.86), (0.0, 0.48, hearth_z), "stone_mid", bevel=0.016, bevel_seg=1)
    # Dark fire-box niche inside front of hearth
    vk.add_box((0.76, 0.36, 0.32), (0.0, 0.36, hearth_z + 0.32), "332B29", bevel=0.006, bevel_seg=1)
    # Glowing coals & small logs inside hearth firebox
    for fi in range(4):
        vk.add_sphere((0.075, 0.045, 0.055), (-0.18 + fi * 0.12, 0.25, hearth_z + 0.36), "Lantern" if fi % 2 else "tomato_red", seg=5, rings=4)
    add_split_log((0.0, 0.26, hearth_z + 0.39), 0.44, 0.04, (0, 0.35, math.pi * 0.5), "bark", "honey_wood", True)
    # Stone countertop slab on hearth
    vk.add_box((1.84, 0.09, 0.96), (0.0, 0.85, hearth_z), "stone", bevel=0.014, bevel_seg=1)
    # Brick back wall & chimney hood rising behind stew pot
    vk.add_box((1.38, 0.96, 0.34), (0.0, 1.32, -1.24), "terracotta_dark", bevel=0.012, bevel_seg=1)
    # Textured brick courses on back wall (unbeveled crisp bricks)
    for br in range(4):
        for bc in range(4):
            bx = -0.45 + bc * 0.30 + (0.08 if br % 2 else -0.08)
            vk.add_box((0.24, 0.11, 0.06), (bx, 1.02 + br * 0.18, -1.06), "terracotta" if (br + bc) % 2 == 0 else "stone", bevel=0.0, smooth=False)
    # Chimney stack rising cleanly up to roof rear
    vk.add_box((0.68, 1.24, 0.58), (0.0, 1.98, -1.42), "stone_mid", bevel=0.014, bevel_seg=1)
    vk.add_box((0.80, 0.09, 0.70), (0.0, 2.57, -1.42), "terracotta", bevel=0.010, bevel_seg=1)
    vk.add_box((0.46, 0.05, 0.38), (0.0, 2.63, -1.42), "332B29", bevel=0.0, smooth=False)

    # Big steaming AgedCopper / WroughtIron stew pot on hearth (Z ~ -0.76)
    pot_z = -0.74
    # WroughtIron trivet ring
    add_ring_torus((0.0, 0.91, pot_z), 0.30, 0.018, "WroughtIron", major_seg=12, minor_seg=5)
    # Hammered AgedCopper stew pot
    pot_prof = [
        (0.0, 0.24),
        (0.14, 0.38),
        (0.32, 0.40),
        (0.43, 0.37),
        (0.47, 0.405),
        (0.49, 0.395),
        (0.45, 0.35),
    ]
    vk.add_lathe(pot_prof, (0.0, 0.90, pot_z), "AgedCopper", seg=16, smooth=True)
    # WroughtIron rim hoop & side loop handles
    add_ring_torus((0.0, 1.36, pot_z), 0.405, 0.014, "WroughtIron", major_seg=14, minor_seg=5)
    for side in (-1, 1):
        add_ring_torus((side * 0.41, 1.24, pot_z), 0.058, 0.014, "WroughtIron", major_seg=8, minor_seg=4, rot_g=(math.pi * 0.5, 0, 0))
    # Brimming colorful stew inside pot
    stew_y = 1.355
    vk.add_cyl(0.355, 0.355, 0.03, (0.0, stew_y, pot_z), "wheat_gold", seg=14, bevel_caps=0.003)
    for i in range(10):
        a = i * math.pi / 5.0
        rr = 0.12 + (i % 3) * 0.075
        scol = ["carrot_orange", "sage", "tomato_red", "cream"][i % 4]
        vk.add_sphere((0.042, 0.018, 0.038), (math.cos(a) * rr, stew_y + 0.010, pot_z + math.sin(a) * rr), scol, seg=5, rings=4)
    # Ladle resting in pot + slender rising steam wisps
    add_beam_between((0.12, stew_y - 0.02, pot_z + 0.05), (0.34, stew_y + 0.24, pot_z + 0.16), 0.015, "oak", seg=5)
    for s_off in (-0.10, 0.06):
        steam_pts = [
            (s_off, stew_y + 0.06, pot_z),
            (s_off + 0.03, stew_y + 0.18, pot_z + 0.02),
            (s_off - 0.02, stew_y + 0.30, pot_z - 0.02),
            (s_off + 0.02, stew_y + 0.40, pot_z),
        ]
        vk.add_tube_path(steam_pts, [0.018, 0.022, 0.016, 0.006], "ivory", seg=5, cap_ends=True)

    # Stacked firewood under/beside hearth + prep counters
    for side in (-1, 1):
        cx = side * 1.26
        vk.add_box((0.68, 0.07, 0.72), (cx, 0.78, -0.88), "honey_wood", bevel=0.01, bevel_seg=1)
        vk.add_box((0.62, 0.62, 0.64), (cx, 0.44, -0.90), "cedar", bevel=0.01, bevel_seg=1)
    # Stacked firewood logs at X = -1.26 lower shelf / ground
    for row in range(3):
        for col_i in range(3 - row):
            lx = -1.42 + col_i * 0.14 + row * 0.07
            ly = 0.21 + row * 0.105
            add_split_log((lx, ly, -0.36), 0.42, 0.052, (0, 0, math.pi * 0.5), "bark", "honey_wood")
    # Spice jars & cutting board on right prep counter (X = +1.26)
    for ji, jcol in enumerate(["EnamelTeal", "terracotta_light", "EnamelCream", "wheat_gold"]):
        vk.add_cyl(0.052, 0.048, 0.12, (1.08 + ji * 0.12, 0.875, -1.04), jcol, seg=8, bevel_caps=0.004)
        vk.add_cyl(0.036, 0.036, 0.025, (1.08 + ji * 0.12, 0.945, -1.04), "oak", seg=8, bevel_caps=0.003)
    # Cutting board + sliced carrots on left prep counter (X = -1.26)
    vk.add_box((0.36, 0.028, 0.24), (-1.22, 0.83, -0.78), "cream", bevel=0.005, bevel_seg=1)
    for ci in range(4):
        vk.add_cyl(0.026, 0.026, 0.018, (-1.30 + ci * 0.055, 0.852, -0.76), "carrot_orange", seg=7, bevel_caps=0.0)

    # Hanging ladle rack & utensils along rear crossbeam (Y=1.74, Z=-1.18)
    vk.add_cyl(0.016, 0.016, 1.50, (0.0, 1.72, -1.10), "WroughtIron", seg=6, rot_g=(0, 0, math.pi * 0.5))
    for ux in (-1.30, -1.06, 1.06, 1.30):
        add_beam_between((ux, 1.72, -1.10), (ux, 1.44, -1.10), 0.010, "WroughtIron", seg=5)
        if abs(ux) > 1.2:
            vk.add_cyl(0.075, 0.075, 0.024, (ux, 1.38, -1.10), "AgedCopper", seg=10, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.003)
        else:
            vk.add_sphere((0.045, 0.03, 0.045), (ux, 1.42, -1.10), "WroughtIron", seg=6, rings=4)

    # Front communal long honey-oak dining table (Z ~ +0.46)
    tab_z = 0.46
    vk.add_box((3.12, 0.09, 0.94), (0.0, 0.77, tab_z), "honey_wood", bevel=0.016, bevel_seg=1)
    vk.add_box((2.82, 0.08, 0.74), (0.0, 0.69, tab_z), "oak", bevel=0.01, bevel_seg=1)
    for lx in (-1.24, 1.24):
        vk.add_box((0.14, 0.56, 0.66), (lx, 0.42, tab_z), "cedar", bevel=0.014, bevel_seg=1)
        vk.add_box((0.18, 0.08, 0.82), (lx, 0.18, tab_z), "bark", bevel=0.010, bevel_seg=1)
    vk.add_box((2.76, 0.075, 0.095), (0.0, 0.30, tab_z), "cedar", bevel=0.010, bevel_seg=1)

    # 4 glazed ceramic place settings (plates, stew bowls, spoons) + bread & pitcher
    diner_xs = (-1.12, -0.38, 0.38, 1.12)
    for idx, dx in enumerate(diner_xs):
        vk.add_cyl(0.185, 0.155, 0.022, (dx, 0.826, tab_z + 0.14), "EnamelCream", seg=12, bevel_caps=0.003)
        bowl_col = "EnamelTeal" if idx % 2 == 0 else "EnamelCream"
        add_wooden_bowl((dx, 0.836, tab_z + 0.14), 0.125, 0.072, bowl_col, "wheat_gold", seg=10)
        vk.add_cyl(0.095, 0.095, 0.016, (dx, 0.888, tab_z + 0.14), "carrot_orange", seg=10, bevel_caps=0.0)
        vk.add_sphere((0.024, 0.015, 0.022), (dx + 0.02, 0.902, tab_z + 0.12), "sage", seg=5, rings=4)
        add_beam_between((dx + 0.20, 0.824, tab_z + 0.04), (dx + 0.20, 0.824, tab_z + 0.24), 0.009, "oak", seg=5)
        vk.add_sphere((0.026, 0.010, 0.036), (dx + 0.20, 0.824, tab_z + 0.02), "oak", seg=6, rings=4)

    # Crusty bread loaves on wooden boards + pitcher down center of table
    for bx in (-0.75, 0.75):
        vk.add_box((0.30, 0.024, 0.20), (bx, 0.825, tab_z - 0.16), "oak", bevel=0.005, bevel_seg=1)
        vk.add_sphere((0.115, 0.058, 0.072), (bx, 0.858, tab_z - 0.16), "apricot", seg=8, rings=5)
        for sc in (-0.04, 0.0, 0.04):
            vk.add_box((0.018, 0.012, 0.09), (bx + sc, 0.912, tab_z - 0.16), "cream", rot_g=(0, 0.3, 0), bevel=0.0, smooth=False)
    vk.add_lathe([(0.0, 0.065), (0.11, 0.085), (0.20, 0.055), (0.24, 0.068)], (0.0, 0.815, tab_z - 0.18), "EnamelTeal", seg=10)

    # 4 turned wooden stools tucked cleanly along the front (Z ~ +1.18m, seated on deck Y=0.14)
    for idx, sx in enumerate(diner_xs):
        sz = 1.18
        vk.add_cyl(0.195, 0.185, 0.052, (sx, 0.545, sz), "honey_wood", seg=12, bevel_caps=0.008)
        vk.add_cyl(0.135, 0.135, 0.035, (sx, 0.505, sz), "oak", seg=8, bevel_caps=0.003)
        for k in range(4):
            ang = k * math.pi * 0.5 + math.pi * 0.25
            top_p = (sx + math.cos(ang) * 0.10, 0.50, sz + math.sin(ang) * 0.10)
            bot_p = (sx + math.cos(ang) * 0.16, 0.135, sz + math.sin(ang) * 0.16)
            add_beam_between(bot_p, top_p, 0.026, "cedar", seg=6)
        add_ring_torus((sx, 0.27, sz), 0.125, 0.014, "oak", major_seg=10, minor_seg=4)

    return vk.finalize_and_export(
        "kitchen",
        os.path.join(OUT_DIR, "kitchen.glb"),
        os.path.join(SRC_DIR, "kitchen.blend"),
    )


# ---------------------------------------------------------------------------
# 3. camp.glb (~4.41 x 2.41 x 3.32 m | 6,000-13,000 tris | Pigment)
# ---------------------------------------------------------------------------
def build_camp():
    vk.clear_scene()

    # Larger warm-apricot A-frame canvas tent (-X)
    add_tent_body(
        center_g=(-1.02, 0.0, -0.22),
        width=2.06,
        height=1.86,
        depth=2.34,
        fly_hex="apricot",
        trim_hex="ivory",
        yaw=0.04,
        mat_colors=("sage", "wheat_gold"),
        seed=1,
    )

    # Cozy sage-teal A-frame canvas tent (+X)
    add_tent_body(
        center_g=(1.16, 0.0, -0.18),
        width=1.48,
        height=1.42,
        depth=1.84,
        fly_hex="7DB7B5",
        trim_hex="ivory",
        yaw=-0.10,
        mat_colors=("apricot", "ivory"),
        seed=2,
    )

    # Woven entrance rugs in front of both tents
    for rx, rz, rw, rd, cols in [
        (-1.00, 1.18, 1.06, 0.54, ("terracotta", "wheat_gold", "ivory")),
        (1.16, 0.94, 0.82, 0.44, ("sea_teal", "ivory", "apricot")),
    ]:
        vk.add_box((rw, 0.022, rd), (rx, 0.011, rz), cols[0], bevel=0.006, bevel_seg=1)
        vk.add_box((rw * 0.76, 0.026, rd * 0.68), (rx, 0.013, rz), cols[1], bevel=0.004, bevel_seg=1)
        vk.add_box((rw * 0.42, 0.030, rd * 0.36), (rx, 0.015, rz), cols[2], bevel=0.003, bevel_seg=1)
        # Fringe tassels on front & back edges
        for fz in (-rd * 0.52, rd * 0.52):
            for fi in range(6):
                fx = rx - rw * 0.40 + rw * 0.80 * (fi / 5.0)
                vk.add_box((0.035, 0.014, 0.06), (fx, 0.007, rz + fz), "ivory", bevel=0.002, bevel_seg=1)

    # Oak supply barrel & wooden ration crate (strictly Pigment)
    add_pigment_barrel((1.44, 0.0, 1.12), scale=0.82, hoop_hex="iron")
    add_camp_crate((-0.02, 0.0, 1.06), size=(0.56, 0.40, 0.44), yaw=0.16)
    # Small camp stool & coiled rope beside large tent
    vk.add_cyl(0.18, 0.17, 0.28, (-1.86, 0.14, 0.92), "oak", seg=10, bevel_caps=0.01)
    add_ring_torus((-1.86, 0.30, 0.92), 0.10, 0.022, "wheat_warm", major_seg=12, minor_seg=6)

    # Festive colorful 3D triangular bunting pennants strung overhead between cedar poles
    pole_l = (-2.04, 1.38)
    pole_r = (1.98, 1.30)
    pole_h = 2.28
    for px, pz in (pole_l, pole_r):
        add_beam_between((px, -0.04, pz), (px, pole_h, pz), 0.044, "cedar", seg=8)
        vk.add_sphere((0.072, 0.072, 0.072), (px, pole_h + 0.04, pz), "wheat_gold", seg=10, rings=6)
        # Ground collar
        vk.add_cyl(0.08, 0.09, 0.08, (px, 0.03, pz), "stone_mid", seg=8, bevel_caps=0.008)

    # Catenary string + 11 volumetric 3D triangular bunting pennants
    n_flags = 11
    flag_cols = ["tomato_red", "wheat_gold", "turquoise", "ivory", "apricot"]
    prev_p = None
    for i in range(n_flags + 1):
        t = i / n_flags
        px = pole_l[0] + (pole_r[0] - pole_l[0]) * t
        pz = pole_l[1] + (pole_r[1] - pole_l[1]) * t
        py = (pole_h - 0.06) - 0.46 * math.sin(math.pi * t)
        cur_p = (px, py, pz)
        if prev_p is not None:
            add_beam_between(prev_p, cur_p, 0.014, "bark", seg=6)
            # Place a 3D volumetric triangular pennant centered on this rope span
            mid_x = (prev_p[0] + cur_p[0]) * 0.5
            mid_y = (prev_p[1] + cur_p[1]) * 0.5
            mid_z = (prev_p[2] + cur_p[2]) * 0.5
            p_col = flag_cols[(i - 1) % len(flag_cols)]
            add_thick_tri_panel(
                (mid_x - 0.13, mid_y, mid_z),
                (mid_x + 0.13, mid_y, mid_z),
                (mid_x, mid_y - 0.30, mid_z + 0.03),
                0.024,
                p_col,
                smooth=False,
            )
        prev_p = cur_p

    return vk.finalize_and_export(
        "camp",
        os.path.join(OUT_DIR, "camp.glb"),
        os.path.join(SRC_DIR, "camp.blend"),
    )


# ---------------------------------------------------------------------------
# 4. hall.glb (~4.82 x 6.23 x 3.45 m | 16,000-28,000 tris | Pigment, TownGlass, Lantern)
# ---------------------------------------------------------------------------
def add_compact_shingled_roof(base_center_g, width, depth, ridge_h, overhang=0.22, eave_thick=0.10, roof_hex="2E6E6B", trim_hex="ivory", wall_hex="E6B87A", tile_rows=3, tile_cols=6, seed=0):
    """Lightweight overhanging gable roof with 3D shingles, bargeboards, exposed rafter tails & ridge cap."""
    cx, cy, cz = base_center_g
    rng = random.Random(seed)
    span_w = width + overhang * 2.0
    span_d = depth + overhang * 2.0
    half_w = span_w * 0.5
    slope_len = math.hypot(half_w, ridge_h)
    slope_ang = math.atan2(ridge_h, half_w)

    vk.add_gable_prism((cx, cy, cz), width * 0.96, depth * 0.96, ridge_h * 0.97, wall_hex)

    for side in (-1, 1):
        mid_x = cx + side * half_w * 0.5
        mid_y = cy + ridge_h * 0.5
        roll = -side * slope_ang
        vk.add_box((slope_len + 0.06, eave_thick, span_d), (mid_x, mid_y, cz), roof_hex, rot_g=(0, 0, roll), bevel=0.012, bevel_seg=1)
        for z_sign in (-1, 1):
            vk.add_box(
                (slope_len + 0.10, eave_thick * 1.12, 0.08),
                (mid_x, mid_y + 0.01, cz + z_sign * (span_d * 0.5 - 0.02)),
                trim_hex,
                rot_g=(0, 0, roll),
                bevel=0.008,
                bevel_seg=1,
            )
        # Exposed rafter tails
        n_raf = max(3, tile_cols // 2 + 1)
        for k in range(n_raf):
            rz = cz - depth * 0.44 + (depth * 0.88) * (k / max(1, n_raf - 1))
            vk.add_box(
                (0.22, 0.075, 0.07),
                (cx + side * (width * 0.5 + overhang * 0.52), cy + 0.02, rz),
                "cedar",
                rot_g=(0, 0, roll),
                bevel=0.006,
                bevel_seg=1,
            )
        # Sculpted 3D shingle courses (staggered)
        sh_d = (span_d - 0.12) / max(1, tile_cols)
        for r in range(tile_rows):
            u = (r + 0.48) / tile_rows
            sx = cx + side * half_w * (1.0 - u)
            sy = cy + ridge_h * u + eave_thick * 0.55
            step_len = slope_len / tile_rows * 1.12
            for c in range(tile_cols):
                sz = cz - (span_d - 0.12) * 0.5 + sh_d * (c + 0.5)
                vk.add_box(
                    (step_len, 0.036, sh_d * 0.90),
                    (sx, sy, sz),
                    roof_hex,
                    rot_g=(0, 0, roll - side * 0.045),
                    bevel=0.005,
                    bevel_seg=1,
                    jitter=0.06,
                    rng=rng,
                )

    vk.add_box((0.18, 0.11, span_d + 0.08), (cx, cy + ridge_h + 0.05, cz), trim_hex, bevel=0.012, bevel_seg=1)
    vk.add_cyl(0.052, 0.052, span_d + 0.12, (cx, cy + ridge_h + 0.10, cz), roof_hex, seg=10, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.006)


def add_tower_spire_roof(base_center_g, base_w, base_d, spire_h, overhang=0.22, roof_hex="245346", trim_hex="ivory"):
    """Steep 4-sided deep-teal shingled spire roof with overhanging eaves, shingle tiers & ivory hip ridges."""
    cx, cy, cz = base_center_g
    hw = base_w * 0.5 + overhang
    hd = base_d * 0.5 + overhang

    # Core solid 4-sided pyramid slab (volumetric with base plate)
    bm = bmesh.new()
    v_bl = bm.verts.new((-hw, -hd, 0.0))
    v_br = bm.verts.new((hw, -hd, 0.0))
    v_tr = bm.verts.new((hw, hd, 0.0))
    v_tl = bm.verts.new((-hw, hd, 0.0))
    apex = bm.verts.new((0.0, 0.0, spire_h))
    bm.faces.new((v_bl, v_tl, v_tr, v_br))
    bm.faces.new((v_bl, v_br, apex))
    bm.faces.new((v_br, v_tr, apex))
    bm.faces.new((v_tr, v_tl, apex))
    bm.faces.new((v_tl, v_bl, apex))
    vk._new_obj("SpireCore", bm, (cx, cy, cz), (0, 0, 0), roof_hex, 1.06, 0.80, 0.0, None, False)

    # Eave fascia collar (sits neatly below pyramid base)
    vk.add_box((hw * 2.04, 0.08, hd * 2.04), (cx, cy - 0.02, cz), trim_hex, bevel=0.010, bevel_seg=1)

    # 4 ivory hip ribs running cleanly up the exterior corners to apex
    for sx in (-1, 1):
        for sz in (-1, 1):
            add_beam_between((cx + sx * (hw + 0.01), cy + 0.01, cz + sz * (hd + 0.01)), (cx, cy + spire_h + 0.02, cz), 0.038, trim_hex, seg=6)

    # Sculpted shingle course collars inset cleanly between the 4 corner hip ribs
    rng = random.Random(77)
    n_tiers = 4
    for t in range(n_tiers):
        u = (t + 0.22) / (n_tiers + 0.35)
        tw = (hw * 2.0) * (1.0 - u)
        td = (hd * 2.0) * (1.0 - u)
        ty = cy + spire_h * u
        # Keep shingles inside 0.78 of face width so they never intersect corner hip ribs
        inner_w = tw * 0.78
        inner_d = td * 0.78
        n_sh = max(2, 5 - t)
        for s_i in range(n_sh):
            frac = -0.5 + (s_i + 0.5) / n_sh
            sh_w = (inner_w / n_sh) * 0.88
            sh_d = (inner_d / n_sh) * 0.88
            for z_sign in (-1, 1):
                vk.add_box(
                    (sh_w, 0.13, 0.036),
                    (cx + frac * inner_w, ty + 0.055, cz + z_sign * (td * 0.5 - 0.02)),
                    roof_hex,
                    rot_g=(-z_sign * 0.54, 0, 0),
                    bevel=0.004,
                    bevel_seg=1,
                    jitter=0.06,
                    rng=rng,
                    smooth=False,
                )
            for x_sign in (-1, 1):
                vk.add_box(
                    (0.036, 0.13, sh_d),
                    (cx + x_sign * (tw * 0.5 - 0.02), ty + 0.055, cz + frac * inner_d),
                    roof_hex,
                    rot_g=(0, 0, x_sign * 0.54),
                    bevel=0.004,
                    bevel_seg=1,
                    jitter=0.06,
                    rng=rng,
                    smooth=False,
                )


def add_clock_face_and_wheat_crest(center_g):
    """Recessed clock dial, chamfered StarBrass bezel, 12 raised ticks, hands & 3D golden wheat crest."""
    cx, cy, cz = center_g
    # Outer cream clock surround backing
    vk.add_cyl(0.50, 0.50, 0.06, (cx, cy, cz), "ivory", seg=24, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.008)
    # Recessed inner cream dial
    vk.add_cyl(0.41, 0.41, 0.03, (cx, cy, cz + 0.025), "cream", seg=24, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.004)
    # Chamfered StarBrass bezel ring
    add_ring_torus((cx, cy, cz + 0.042), 0.445, 0.042, "StarBrass", major_seg=24, minor_seg=8, rot_g=(math.pi * 0.5, 0, 0))

    # 12 raised StarBrass hour ticks
    for h in range(12):
        ang = math.pi * 0.5 - h * (2.0 * math.pi / 12.0)
        is_card = (h % 3 == 0)
        r_tick = 0.345
        tx = cx + math.cos(ang) * r_tick
        ty = cy + math.sin(ang) * r_tick
        vk.add_box(
            (0.028 if is_card else 0.018, 0.068 if is_card else 0.046, 0.025),
            (tx, ty, cz + 0.046),
            "StarBrass",
            rot_g=(0, 0, ang - math.pi * 0.5),
            bevel=0.004,
            bevel_seg=1,
        )

    # Crisp dark-bronze clock hands (10:10 pose) & center boss
    add_beam_between((cx, cy, cz + 0.056), (cx + 0.25, cy + 0.16, cz + 0.056), 0.020, "iron", seg=6)
    add_beam_between((cx, cy, cz + 0.060), (cx - 0.16, cy + 0.13, cz + 0.060), 0.025, "iron", seg=6)
    vk.add_sphere((0.044, 0.044, 0.032), (cx, cy, cz + 0.062), "StarBrass", seg=10, rings=6)

    # Sculpted 3D golden wheat-ear & star crest framing upper gable/clock (Y ~ cy + 0.58)
    crest_y = cy + 0.56
    vk.add_star_3d((cx, crest_y + 0.08, cz + 0.045), 0.135, 0.052, 0.048, 5, "StarBrass")
    for side in (-1, 1):
        # Curved wheat stem
        stem_pts = [
            (cx + side * 0.10, crest_y - 0.05, cz + 0.03),
            (cx + side * 0.30, crest_y - 0.04, cz + 0.03),
            (cx + side * 0.50, crest_y + 0.06, cz + 0.03),
        ]
        vk.add_tube_path(stem_pts, [0.016, 0.014, 0.010], "StarBrass", seg=6)
        # 5 plump golden wheat grains along each curved ear
        for k in range(5):
            u = k / 4.0
            gx = cx + side * (0.20 + u * 0.32)
            gy = crest_y - 0.03 + (u ** 1.3) * 0.12
            vk.add_sphere(
                (0.032, 0.052, 0.028),
                (gx, gy + 0.025, cz + 0.042),
                "StarBrass" if k % 2 == 0 else "wheat_gold",
                seg=7,
                rings=5,
                rot_g=(0, 0, -side * (0.45 - u * 0.25)),
            )


def add_belfry_and_bell(center_g):
    """Open timber-and-stone belfry (Y=3.85..4.85) with 4 arched openings, Lantern accent & StarBrass bell."""
    cx, base_y, cz = center_g  # base_y ~ 3.85
    bw = 1.56
    bd = 1.56
    col_h = 0.96

    # Stone sill platform & balustrade trim at base of belfry
    vk.add_box((1.90, 0.14, 2.38), (cx, base_y - 0.04, cz), "stone", bevel=0.018, bevel_seg=1)
    vk.add_box((1.98, 0.07, 2.46), (cx, base_y + 0.04, cz), "ivory", bevel=0.012, bevel_seg=1)

    # 4 corner stone-and-timber belfry piers
    px_off = bw * 0.5 - 0.12
    pz_off = bd * 0.5 - 0.12
    for sx in (-1, 1):
        for sz in (-1, 1):
            px, pz = cx + sx * px_off, cz + sz * pz_off
            vk.add_box((0.24, 0.18, 0.24), (px, base_y + 0.14, pz), "stone_mid", bevel=0.012, bevel_seg=1)
            vk.add_box((0.18, col_h - 0.20, 0.18), (px, base_y + 0.56, pz), "cedar", bevel=0.014, bevel_seg=1)
            vk.add_box((0.24, 0.12, 0.24), (px, base_y + col_h - 0.04, pz), "ivory", bevel=0.012, bevel_seg=1)

    # 4 arched openings (one on each face +Z, -Z, +X, -X)
    arch_r = 0.48
    arch_cy = base_y + 0.52
    for facing, yaw in (("+Z", 0.0), ("-Z", math.pi), ("+X", math.pi * 0.5), ("-X", -math.pi * 0.5)):
        rot_y = Matrix.Rotation(yaw, 3, "Y")

        def ap(lx, ly, lz):
            v = rot_y @ Vector((lx, ly, lz))
            return (cx + v.x, ly, cz + v.z)

        face_z = bd * 0.5 - 0.10
        # Low balustrade rail across opening bottom
        vk.add_box((bw - 0.36, 0.14, 0.12), ap(0, base_y + 0.12, face_z), "stone_mid", rot_g=(0, yaw, 0), bevel=0.01, bevel_seg=1)
        # Segmented arch voussoirs along semicircle
        n_seg = 7
        for i in range(n_seg):
            ang = math.pi * (i + 0.5) / n_seg
            ax = math.cos(ang) * arch_r
            ay = arch_cy + math.sin(ang) * (arch_r * 0.72)
            vk.add_box(
                (0.18, 0.14, 0.17),
                ap(ax, ay, face_z),
                "ivory" if i % 2 == 0 else "stone",
                rot_g=(0, yaw, ang - math.pi * 0.5),
                bevel=0.008,
                bevel_seg=1,
            )
        # Top entablature lintel over arch
        vk.add_box((bw - 0.10, 0.12, 0.18), ap(0, base_y + col_h - 0.02, face_z), "cream", rot_g=(0, yaw, 0), bevel=0.01, bevel_seg=1)

    # Subtle warm Lantern accent tucked under belfry ceiling
    vk.add_cyl(0.11, 0.09, 0.08, (cx, base_y + col_h - 0.12, cz), "Lantern", seg=10, bevel_caps=0.008)

    # Wooden yoke beam & genuinely sculpted 3D StarBrass Harvest Festival bell
    yoke_y = base_y + 0.76
    vk.add_box((bw - 0.24, 0.11, 0.13), (cx, yoke_y, cz), "cedar", bevel=0.012, bevel_seg=1)
    vk.add_box((0.26, 0.15, 0.16), (cx, yoke_y, cz), "WroughtIron", bevel=0.010, bevel_seg=1)

    bell_bot_y = base_y + 0.24
    bell_prof = [
        (0.00, 0.26),   # Flared sound bow outer lip
        (0.04, 0.275),  # Sound bow rim
        (0.08, 0.215),
        (0.22, 0.165),  # Waist
        (0.36, 0.145),  # Upper waist
        (0.44, 0.115),  # Shoulder
        (0.48, 0.055),  # Crown
        (0.51, 0.028),  # Yoke mount
    ]
    vk.add_lathe(bell_prof, (cx, bell_bot_y, cz), "StarBrass", seg=18, smooth=True)
    # Decorative raised brass band around bell shoulder & lower rim
    add_ring_torus((cx, bell_bot_y + 0.06, cz), 0.24, 0.015, "StarBrass", major_seg=18, minor_seg=6)
    add_ring_torus((cx, bell_bot_y + 0.36, cz), 0.15, 0.012, "StarBrass", major_seg=16, minor_seg=5)
    # Hanging clapper inside bottom of bell
    add_beam_between((cx, bell_bot_y + 0.18, cz), (cx, bell_bot_y - 0.03, cz), 0.015, "WroughtIron", seg=6)
    vk.add_sphere((0.045, 0.045, 0.045), (cx, bell_bot_y - 0.04, cz), "StarBrass", seg=10, rings=6)


def build_hall():
    vk.clear_scene()

    # Stepped dressed-stone plinth (4.78 x 0.24 x 3.30 m)
    vk.add_box((4.78, 0.12, 3.24), (0.0, 0.06, -0.06), "stone_mid", bevel=0.018, bevel_seg=1)
    vk.add_box((4.58, 0.12, 3.06), (0.0, 0.18, -0.06), "stone", bevel=0.016, bevel_seg=1)

    # Front stone stairs leading up to portico (Z ~ +1.34..+1.70)
    vk.add_box((1.76, 0.10, 0.46), (0.0, 0.05, 1.46), "stone_mid", bevel=0.014, bevel_seg=1)
    vk.add_box((1.56, 0.11, 0.30), (0.0, 0.15, 1.36), "stone", bevel=0.014, bevel_seg=1)
    for sx in (-0.90, 0.90):
        vk.add_box((0.18, 0.30, 0.44), (sx, 0.15, 1.44), "stone", bevel=0.014, bevel_seg=1)
        vk.add_sphere((0.08, 0.075, 0.08), (sx, 0.34, 1.60), "ivory", seg=10, rings=6)

    # Symmetrical warm honey-stucco side wings (X = -2.14..+2.14, Y = 0.24..2.52, Z = -1.36..+0.80)
    wing_wall_hex = "E8B676"
    vk.add_box((4.26, 2.28, 2.16), (0.0, 1.38, -0.28), wing_wall_hex, bevel=0.020, bevel_seg=1)
    # Stone wainscot base band around wings
    vk.add_box((4.34, 0.42, 2.24), (0.0, 0.45, -0.28), "stone_mid", bevel=0.016, bevel_seg=1)
    vk.add_box((4.38, 0.08, 2.28), (0.0, 0.67, -0.28), "ivory", bevel=0.010, bevel_seg=1)
    # Timber belt-course & corner pilasters
    vk.add_box((4.36, 0.10, 2.26), (0.0, 2.48, -0.28), "cedar", bevel=0.010, bevel_seg=1)
    for px in (-2.12, 2.12):
        for pz in (-1.34, 0.78):
            vk.add_box((0.15, 2.26, 0.15), (px, 1.37, pz), "cedar", bevel=0.014, bevel_seg=1)

    # Recessed mullioned TownGlass windows with shutters & 3D flowerboxes on side wings
    for sx in (-1.46, 1.46):
        vk.add_recessed_window(
            (sx, 1.48, 0.80),
            width=0.66,
            height=0.92,
            facing="+Z",
            frame_hex="ivory",
            sill_hex="stone",
            cols=2,
            rows=2,
            shutter_hex="sea_teal",
            flowerbox=True,
            seed=300 + int(sx * 10),
        )
        vk.add_recessed_window(
            (sx, 1.48, -1.36),
            width=0.62,
            height=0.88,
            facing="-Z",
            frame_hex="ivory",
            sill_hex="stone",
            cols=2,
            rows=2,
            shutter_hex="sea_teal",
            flowerbox=False,
            seed=400 + int(sx * 10),
        )
    for sx, facing in ((-2.14, "-X"), (2.14, "+X")):
        vk.add_recessed_window(
            (sx, 1.48, -0.28),
            width=0.66,
            height=0.90,
            facing=facing,
            frame_hex="ivory",
            sill_hex="stone",
            cols=2,
            rows=2,
            shutter_hex="sea_teal",
            flowerbox=True,
            seed=500 + int(sx * 10),
        )

    # Sage-teal shingled gable roofs on side wings (outer eaves at X ~ +-2.40m -> W ~ 4.80m)
    for sx in (-1.36, 1.36):
        add_compact_shingled_roof(
            (sx, 2.52, -0.28),
            width=1.60,
            depth=2.22,
            ridge_h=0.86,
            overhang=0.18,
            eave_thick=0.10,
            roof_hex="2E6E6B",
            trim_hex="ivory",
            wall_hex=wing_wall_hex,
            tile_rows=3,
            tile_cols=6,
            seed=10 + int(sx),
        )

    # Central cream-ivory clock & bell tower shaft (Y = 0.24..3.82, Z = -1.04..+1.16)
    tower_cz = 0.06
    vk.add_box((1.68, 3.58, 2.20), (0.0, 2.03, tower_cz), "cream", bevel=0.020, bevel_seg=1)
    # Stone wainscot & ivory stringcourses on tower
    vk.add_box((1.76, 0.44, 2.28), (0.0, 0.46, tower_cz), "stone_mid", bevel=0.016, bevel_seg=1)
    vk.add_box((1.82, 0.10, 2.34), (0.0, 2.34, tower_cz), "ivory", bevel=0.012, bevel_seg=1)
    # 4 corner cedar pilasters on tower
    for px in (-0.82, 0.82):
        for pz in (-1.02, 1.14):
            vk.add_box((0.15, 3.54, 0.15), (px, 2.02, pz), "cedar", bevel=0.014, bevel_seg=1)

    # Front covered wooden portico + carved double doors + Lantern sconces
    vk.add_door_entrance((0.0, 0.24, 1.16), width=0.98, height=1.46, facing="+Z", door_hex="sea_teal", frame_hex="ivory", add_lamps=True)
    vk.add_box((0.042, 1.40, 0.045), (0.0, 0.96, 1.22), "ivory", bevel=0.006, bevel_seg=1)
    vk.add_sphere((0.036, 0.036, 0.036), (-0.12, 0.86, 1.27), "StarBrass", seg=8, rings=5)

    # Portico columns & terracotta-tiled gable canopy (Z = +1.16..+1.54)
    for sx in (-0.68, 0.68):
        vk.add_box((0.20, 0.18, 0.20), (sx, 0.33, 1.50), "stone", bevel=0.012, bevel_seg=1)
        vk.add_cyl(0.066, 0.056, 1.56, (sx, 1.18, 1.50), "oak", seg=10, bevel_caps=0.008)
        vk.add_box((0.18, 0.08, 0.18), (sx, 1.97, 1.50), "ivory", bevel=0.010, bevel_seg=1)
    add_compact_shingled_roof(
        (0.0, 2.01, 1.36),
        width=1.44,
        depth=0.46,
        ridge_h=0.42,
        overhang=0.12,
        eave_thick=0.075,
        roof_hex="terracotta",
        trim_hex="ivory",
        wall_hex="cream",
        tile_rows=2,
        tile_cols=3,
        seed=55,
    )

    # Upper tower side & rear TownGlass windows (Y=3.02)
    vk.add_recessed_window((0.0, 3.02, -1.04), width=0.56, height=0.72, facing="-Z", frame_hex="ivory", sill_hex="stone", cols=2, rows=2)
    for sx, facing in ((-0.84, "-X"), (0.84, "+X")):
        vk.add_recessed_window((sx, 3.02, tower_cz), width=0.56, height=0.72, facing=facing, frame_hex="ivory", sill_hex="stone", cols=2, rows=2)

    # Detailed recessed clock face (Z ~ +1.20, Y ~ 3.00) + 3D golden wheat-ear & star crest
    add_clock_face_and_wheat_crest((0.0, 3.00, 1.20))

    # Open timber-and-stone belfry (Y = 3.85..4.85) with arched openings, Lantern & StarBrass bell
    add_belfry_and_bell((0.0, 3.85, tower_cz))

    # Steep deep-teal shingled spire roof (Y = 4.82..5.78)
    add_tower_spire_roof((0.0, 4.82, tower_cz), base_w=1.56, base_d=1.56, spire_h=0.96, overhang=0.25, roof_hex="245346", trim_hex="ivory")

    # StarBrass finial rod & sculpted 3D eight-point star emblem (Y = 5.78..6.23 m)
    vk.add_sphere((0.085, 0.075, 0.085), (0.0, 5.79, tower_cz), "StarBrass", seg=12, rings=7)
    vk.add_cyl(0.026, 0.018, 0.28, (0.0, 5.93, tower_cz), "StarBrass", seg=10, bevel_caps=0.004)
    vk.add_star_3d((0.0, 6.07, tower_cz), outer_r=0.16, inner_r=0.062, depth=0.065, points=8, color_or_mat="StarBrass")

    return vk.finalize_and_export(
        "hall",
        os.path.join(OUT_DIR, "hall.glb"),
        os.path.join(SRC_DIR, "hall.blend"),
    )


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(SRC_DIR, exist_ok=True)
    results = [
        ("fire", build_fire()),
        ("kitchen", build_kitchen()),
        ("camp", build_camp()),
        ("hall", build_hall()),
    ]
    print("\n=== Group D Summary ===")
    for name, (tris, mats) in results:
        print(f"  {name:10s}: tris={tris:6d} mats={mats}")

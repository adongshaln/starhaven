"""Builds Group G1 (4 public-lesson tabletop models) for Stargrain Valley (星穗镇):
  1. lesson_farm.glb   (农艺 / Agronomy)
  2. lesson_water.glb  (水利 / Hydraulics)
  3. lesson_motor.glb  (机械 / Mechanics)
  4. lesson_ore.glb    (矿务 / Mining)

Outputs:
  模型交付/G/lesson_*.glb
  模型交付/G/source/lesson_*.blend
"""

import math
import os
import random
import sys
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

COMMON_DIR = "/Users/mac/Documents/all project/模拟/模型交付/common"
G_SOURCE_DIR = "/Users/mac/Documents/all project/模拟/模型交付/G/source"
OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/G"

sys.path.insert(0, COMMON_DIR)
sys.path.insert(0, G_SOURCE_DIR)

import valley_kit as vk
import g_common as gc


# ---------------------------------------------------------------------------
# Local BMesh Helpers (all coordinates in Godot space: X right, Y up, Z front)
# ---------------------------------------------------------------------------
def add_torus_g(center_g, major_r, minor_r, color_or_mat, major_seg=20, minor_seg=8, rot_g=(0, 0, 0), scale_xyz=(1.0, 1.0, 1.0), smooth=True):
    """Builds a seamless closed torus lying in local XZ plane (normal along Godot +Y)."""
    bm = bmesh.new()
    rings = []
    sx, sy, sz = scale_xyz
    for i in range(major_seg):
        theta = 2.0 * math.pi * i / major_seg
        ct, st = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(minor_seg):
            phi = 2.0 * math.pi * j / minor_seg
            cp, sp = math.cos(phi), math.sin(phi)
            r = major_r + minor_r * cp
            gx = r * ct * sx
            gy = minor_r * sp * sy
            gz = r * st * sz
            # Convert to Blender local: (gx, -gz, gy)
            ring.append(bm.verts.new((gx, -gz, gy)))
        rings.append(ring)

    for i in range(major_seg):
        ni = (i + 1) % major_seg
        r0, r1 = rings[i], rings[ni]
        for j in range(minor_seg):
            nj = (j + 1) % minor_seg
            bm.faces.new((r0[j], r1[j], r1[nj], r0[nj]))

    return vk._new_obj("Torus", bm, center_g, rot_g, color_or_mat, 1.08, 0.78, 0.0, None, smooth)


def add_faceted_rock(center_g, radii_g, color_or_mat, subdiv=1, noise=0.26, seed=0, rot_g=(0, 0, 0), smooth=False):
    """Builds an angular faceted mineral matrix or pebble chunk."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    rng = random.Random(seed)
    rx, ry, rz = radii_g
    for v in bm.verts:
        k = 1.0 + rng.uniform(-noise, noise)
        v.co.x *= rx * k
        v.co.y *= rz * k  # Godot Z -> Blender Y
        v.co.z *= ry * k  # Godot Y -> Blender Z
    return vk._new_obj("Rock", bm, center_g, rot_g, color_or_mat, 1.12, 0.76, 0.0, None, smooth)


def add_crystal_spire(base_g, radius, height, tip_h, color_or_mat, sides=6, rot_g=(0, 0, 0), smooth=False):
    """Builds a flat-shaded hexagonal crystal prism ending in a pointed pyramid tip."""
    bm = bmesh.new()
    bot_ring = []
    top_ring = []
    for i in range(sides):
        ang = 2.0 * math.pi * i / sides
        x = radius * math.cos(ang)
        y = -radius * math.sin(ang)
        bot_ring.append(bm.verts.new((x, y, 0.0)))
        top_ring.append(bm.verts.new((x * 0.84, y * 0.84, height)))
    apex = bm.verts.new((0.0, 0.0, height + tip_h))

    bm.faces.new(list(reversed(bot_ring)))
    for i in range(sides):
        ni = (i + 1) % sides
        bm.faces.new((bot_ring[i], bot_ring[ni], top_ring[ni], top_ring[i]))
        bm.faces.new((top_ring[i], top_ring[ni], apex))

    return vk._new_obj("Crystal", bm, base_g, rot_g, color_or_mat, 1.14, 0.82, 0.0, None, smooth)


def add_spoked_gear(center_g, pitch_r, thickness, teeth, spokes, color_or_mat, hub_mat=None, rot_g=(0, 0, 0)):
    """Builds a sculpted spoked gear wheel with outer teeth, rim, spokes, and hub."""
    # Outer rim ring
    rim_r = pitch_r * 0.86
    add_torus_g(center_g, rim_r, pitch_r * 0.095, color_or_mat, major_seg=max(16, teeth * 2), minor_seg=6, rot_g=rot_g, scale_xyz=(1.0, thickness / (pitch_r * 0.19), 1.0), smooth=False)

    # Build the gear teeth and spokes in Blender space inside one bmesh and pass rot_g directly
    bm = bmesh.new()
    tooth_w = (2.0 * math.pi * pitch_r / teeth) * 0.42
    tooth_h = pitch_r * 0.16
    half_t = thickness * 0.5

    def add_local_box(cx, cy, cz, sx, sy, sz, ang_z=0.0):
        res = bmesh.ops.create_cube(bm, size=1.0)
        ca, sa = math.cos(ang_z), math.sin(ang_z)
        for v in res["verts"]:
            lx = v.co.x * sx
            ly = v.co.y * sy
            lz = v.co.z * sz
            rx = lx * ca - ly * sa
            ry = lx * sa + ly * ca
            v.co = Vector((cx + rx, cy + ry, cz + lz))

    # Teeth around local XY plane (Godot XZ plane since local Z = Godot Y)
    for t in range(teeth):
        ang = 2.0 * math.pi * t / teeth
        tr = pitch_r * 0.96
        add_local_box(tr * math.cos(ang), tr * math.sin(ang), 0.0, tooth_h, tooth_w, thickness * 0.88, ang)

    # Spokes
    for s in range(spokes):
        ang = 2.0 * math.pi * s / spokes
        sr = pitch_r * 0.45
        add_local_box(sr * math.cos(ang), sr * math.sin(ang), 0.0, pitch_r * 0.68, pitch_r * 0.12, thickness * 0.65, ang)

    vk._new_obj("GearBody", bm, center_g, rot_g, color_or_mat, 1.08, 0.78, 0.0, None, False)

    # Central hub cylinder
    vk.add_cyl(pitch_r * 0.24, pitch_r * 0.24, thickness * 1.35, center_g, hub_mat or color_or_mat, seg=12, rot_g=rot_g, bevel_caps=0.002)


def add_trowel_blade(center_g, length, width, rot_g=(0, 0, 0)):
    """Builds a sculpted dished steel hand-trowel blade pointing along local +X."""
    bm = bmesh.new()
    # Profile rows from neck (u=0) to pointed tip (u=1)
    rows = []
    specs = [
        (0.00, 0.14, 0.002),
        (0.18, 0.48, 0.006),
        (0.45, 0.50, 0.007),
        (0.75, 0.34, 0.005),
        (1.00, 0.04, 0.001),
    ]
    thick = 0.0035
    for u, wf, dish in specs:
        x = (u - 0.35) * length
        hw = width * wf
        # Blender coords: X=x, Y=width, Z=up
        tl = bm.verts.new((x, -hw, dish + thick * 0.5))
        tc = bm.verts.new((x, 0.0, thick * 0.5))
        tr = bm.verts.new((x, hw, dish + thick * 0.5))
        bl = bm.verts.new((x, -hw * 0.92, dish - thick * 0.5))
        bc = bm.verts.new((x, 0.0, -thick * 0.5))
        br = bm.verts.new((x, hw * 0.92, dish - thick * 0.5))
        rows.append((tl, tc, tr, bl, bc, br))

    for i in range(len(rows) - 1):
        tl0, tc0, tr0, bl0, bc0, br0 = rows[i]
        tl1, tc1, tr1, bl1, bc1, br1 = rows[i + 1]
        bm.faces.new((tl0, tc0, tc1, tl1))
        bm.faces.new((tc0, tr0, tr1, tc1))
        bm.faces.new((bc0, bl0, bl1, bc1))
        bm.faces.new((br0, bc0, bc1, br1))
        bm.faces.new((bl0, tl0, tl1, bl1))
        bm.faces.new((tr0, br0, br1, tr1))

    tl0, tc0, tr0, bl0, bc0, br0 = rows[0]
    bm.faces.new((bl0, bc0, tc0, tl0))
    bm.faces.new((bc0, br0, tr0, tc0))
    tl1, tc1, tr1, bl1, bc1, br1 = rows[-1]
    bm.faces.new((tl1, tc1, bc1, bl1))
    bm.faces.new((tc1, tr1, br1, bc1))

    return vk._new_obj("TrowelBlade", bm, center_g, rot_g, "WroughtIron", 1.12, 0.78, 0.0, None, True)


def add_wheat_ear(base_g, tilt_x, tilt_z, scale=1.0, seed=0):
    """Builds a plump multi-tiered golden wheat ear along a gentle arch."""
    bx, by, bz = base_g
    rng = random.Random(seed)
    ear_len = 0.088 * scale
    # Central rachis stem inside the ear
    dx = math.sin(tilt_z) * ear_len
    dz = math.sin(tilt_x) * ear_len
    dy = math.cos(tilt_x) * math.cos(tilt_z) * ear_len
    vk.add_tube_path(
        [(bx, by, bz), (bx + dx * 0.5, by + dy * 0.55, bz + dz * 0.5), (bx + dx, by + dy, bz + dz)],
        [0.0032 * scale, 0.0026 * scale, 0.0018 * scale],
        "wheat_warm",
        seg=5,
    )

    tiers = 6
    for t in range(tiers):
        u = (t + 0.35) / tiers
        px = bx + dx * u
        py = by + dy * u
        pz = bz + dz * u
        g_scale = scale * (0.78 + 0.32 * math.sin(u * math.pi))
        for side in (-1, 1):
            ang = t * 0.75 + (0.0 if side > 0 else math.pi)
            ox = math.cos(ang) * 0.0068 * scale
            oz = math.sin(ang) * 0.0068 * scale
            col = "wheat_gold" if (t + (0 if side > 0 else 1)) % 2 == 0 else "FFE082"
            vk.add_sphere(
                (0.0065 * g_scale, 0.0125 * g_scale, 0.0058 * g_scale),
                (px + ox, py + 0.003 * scale, pz + oz),
                col,
                seg=6,
                rings=4,
                rot_g=(tilt_x + 0.25 * math.sin(ang), 0.0, tilt_z - 0.35 * math.cos(ang)),
                noise=0.06,
                seed=seed + t * 5 + side,
            )
    # Slender awns (whiskers) at ear crown
    for w_i in range(3):
        wa = w_i * 2.1 + rng.uniform(-0.2, 0.2)
        wx = bx + dx + math.cos(wa) * 0.012 * scale
        wz = bz + dz + math.sin(wa) * 0.012 * scale
        wy = by + dy + 0.030 * scale
        vk.add_tube_path(
            [(bx + dx * 0.92, by + dy * 0.92, bz + dz * 0.92), (wx, wy, wz)],
            [0.0014 * scale, 0.0007 * scale],
            "F7DF94",
            seg=4,
        )


# ---------------------------------------------------------------------------
# 1. lesson_farm.glb (农艺 / Agronomy)
# ---------------------------------------------------------------------------
def build_lesson_farm():
    vk.clear_scene()
    top_y = gc.add_lesson_plinth()

    # Two-cell cutaway timber seedbed (~0.54 x 0.19 x 0.33 m) resting on plinth
    cx, cz = -0.018, -0.024
    bed_w, bed_h, bed_d = 0.530, 0.188, 0.330
    half_w, half_d = bed_w * 0.5, bed_d * 0.5
    wall_t = 0.022
    floor_h = 0.018

    # Base plank
    vk.add_box((bed_w, floor_h, bed_d), (cx, top_y + floor_h * 0.5, cz), "cedar", bevel=0.004, bevel_seg=1)

    # Back wall (-Z), Left wall (-X), Right wall (+X), Center divider (X = cx)
    vk.add_box((bed_w, bed_h, wall_t), (cx, top_y + bed_h * 0.5, cz - half_d + wall_t * 0.5), "oak", bevel=0.004, bevel_seg=1)
    for sx in (-1, 1):
        vk.add_box((wall_t, bed_h, bed_d), (cx + sx * (half_w - wall_t * 0.5), top_y + bed_h * 0.5, cz), "oak", bevel=0.004, bevel_seg=1)
    vk.add_box((0.020, bed_h * 0.96, bed_d - wall_t * 0.5), (cx, top_y + bed_h * 0.48, cz + wall_t * 0.2), "cedar", bevel=0.003, bevel_seg=1)

    # Corner & divider posts + top timber cap rails (back and sides; front open cutaway!)
    post_xs = (cx - half_w + 0.014, cx, cx + half_w - 0.014)
    for px in post_xs:
        for pz in (cz - half_d + 0.014, cz + half_d - 0.014):
            # Front posts are cutaway low brackets on left/center/right so strata are unobstructed
            is_front = pz > cz
            ph = 0.048 if is_front else bed_h + 0.014
            vk.add_box((0.026, ph, 0.026), (px, top_y + ph * 0.5, pz), "cedar", bevel=0.003, bevel_seg=1)

    # Low front cutaway timber sill & brass corner brackets
    vk.add_box((bed_w, 0.018, 0.016), (cx, top_y + 0.018, cz + half_d - 0.008), "honey_wood", bevel=0.003, bevel_seg=1)
    # Top rim rails along back and sides
    vk.add_box((bed_w + 0.014, 0.016, 0.028), (cx, top_y + bed_h + 0.004, cz - half_d + 0.014), "honey_wood", bevel=0.003, bevel_seg=1)
    for sx in (-1, 1):
        vk.add_box((0.028, 0.016, bed_d * 0.55), (cx + sx * (half_w - 0.012), top_y + bed_h + 0.004, cz - half_d * 0.22), "honey_wood", bevel=0.003, bevel_seg=1)

    # 3 Distinct Horizontal Soil Strata in both cells (left & right), open on +Z cutaway face
    soil_z_back = cz - half_d + wall_t
    soil_z_front = cz + half_d - 0.004
    soil_d = soil_z_front - soil_z_back
    soil_cz = (soil_z_back + soil_z_front) * 0.5
    cell_w = (bed_w - wall_t * 2.0 - 0.020) * 0.5

    y0 = top_y + floor_h
    h_pebble = 0.044
    h_dry = 0.054
    h_wet = 0.056

    rng = random.Random(101)
    for side in (-1, 1):
        cell_cx = cx + side * (cell_w * 0.5 + 0.010)
        # Stratum 1: stone_mid pebble drainage layer
        vk.add_box((cell_w, h_pebble, soil_d), (cell_cx, y0 + h_pebble * 0.5, soil_cz), "stone_mid", bevel=0.003, bevel_seg=1)
        # Sculpted 3D pebbles along the front cutaway profile
        for p_i in range(9):
            px = cell_cx - cell_w * 0.42 + (cell_w * 0.84) * (p_i / 8.0) + rng.uniform(-0.006, 0.006)
            py = y0 + rng.uniform(0.012, h_pebble - 0.010)
            pz = soil_z_front + rng.uniform(-0.002, 0.004)
            p_col = ["stone", "stone_mid", "stone_dark"][p_i % 3]
            add_faceted_rock((px, py, pz), (0.013, 0.009, 0.009), p_col, subdiv=1, noise=0.18, seed=200 + side * 20 + p_i, smooth=True)

        # Stratum 2: soil_dry warm sandy loam
        y1 = y0 + h_pebble
        vk.add_box((cell_w, h_dry, soil_d), (cell_cx, y1 + h_dry * 0.5, soil_cz), "soil_dry", bevel=0.003, bevel_seg=1)
        for c_i in range(4):
            sx_c = cell_cx - cell_w * 0.34 + (cell_w * 0.68) * (c_i / 3.0)
            vk.add_sphere((0.014, 0.008, 0.007), (sx_c, y1 + h_dry * 0.5 + rng.uniform(-0.008, 0.008), soil_z_front + 0.001), "soil_dry_dark", seg=6, rings=4, noise=0.15, seed=300 + c_i)

        # Stratum 3: WetLoam dark rich topsoil
        y2 = y1 + h_dry
        vk.add_box((cell_w, h_wet, soil_d), (cell_cx, y2 + h_wet * 0.5, soil_cz), "WetLoam", bevel=0.004, bevel_seg=1)

    soil_top_y = y0 + h_pebble + h_dry + h_wet
    left_x = cx - cell_w * 0.5 - 0.010
    right_x = cx + cell_w * 0.5 + 0.010

    # Pale root filaments poking into the +Z cut profile under both cells (organic branching curves)
    root_z = soil_z_front + 0.0022
    root_paths = [
        # Left seedling roots
        [(left_x - 0.004, soil_top_y - 0.012, root_z), (left_x - 0.010, y0 + h_pebble + 0.044, root_z + 0.001), (left_x - 0.024, y0 + h_pebble + 0.014, root_z + 0.001), (left_x - 0.036, y0 + 0.022, root_z)],
        [(left_x - 0.012, y0 + h_pebble + 0.030, root_z + 0.001), (left_x - 0.002, y0 + h_pebble + 0.004, root_z + 0.0015)],
        [(left_x + 0.006, soil_top_y - 0.016, root_z), (left_x + 0.016, y0 + h_pebble + 0.034, root_z + 0.001), (left_x + 0.028, y0 + 0.024, root_z)],
        # Right wheat fibrous roots
        [(right_x - 0.016, soil_top_y - 0.010, root_z), (right_x - 0.028, y0 + h_pebble + 0.038, root_z + 0.001), (right_x - 0.044, y0 + 0.020, root_z)],
        [(right_x - 0.002, soil_top_y - 0.012, root_z), (right_x + 0.008, y0 + h_pebble + 0.028, root_z + 0.002), (right_x - 0.004, y0 + 0.016, root_z)],
        [(right_x + 0.014, soil_top_y - 0.012, root_z), (right_x + 0.028, y0 + h_pebble + 0.032, root_z + 0.001), (right_x + 0.044, y0 + 0.024, root_z)],
        [(right_x + 0.022, y0 + h_pebble + 0.020, root_z + 0.001), (right_x + 0.018, y0 + 0.028, root_z + 0.0015)],
    ]
    for rp in root_paths:
        radii = [max(0.0009, 0.0022 - 0.00045 * i) for i in range(len(rp))]
        vk.add_tube_path(rp, radii, "F4E9C4", seg=5)

    # Left Cell: Fresh green young seedling (一株幼苗), Y <= 0.40 m
    lx, lz = left_x, soil_cz + 0.01
    vk.add_sphere((0.052, 0.020, 0.046), (lx, soil_top_y + 0.004, lz), "WetLoam", seg=10, rings=5, noise=0.14, seed=41)
    # Twin stems
    vk.add_tube_path([(lx - 0.008, soil_top_y + 0.012, lz), (lx - 0.018, soil_top_y + 0.078, lz + 0.008), (lx - 0.022, soil_top_y + 0.132, lz + 0.012)], [0.0065, 0.0052, 0.0036], "meadow", seg=6)
    vk.add_tube_path([(lx + 0.009, soil_top_y + 0.012, lz - 0.004), (lx + 0.018, soil_top_y + 0.068, lz - 0.006), (lx + 0.024, soil_top_y + 0.116, lz - 0.008)], [0.0060, 0.0046, 0.0034], "sage", seg=6)
    # Cotyledon leaves (lower plump oval leaves)
    vk.add_leaf_3d((lx - 0.016, soil_top_y + 0.062, lz + 0.006), 2.55, 0.25, 0.052, 0.032, 0.007, 0.16, "A4CC62", seg_len=4)
    vk.add_leaf_3d((lx + 0.015, soil_top_y + 0.056, lz - 0.004), 0.35, 0.22, 0.048, 0.030, 0.007, 0.16, "A4CC62", seg_len=4)
    # Cupped 3D true leaves (upper crown, reaching ~0.37 m <= 0.40 m)
    vk.add_leaf_3d((lx - 0.022, soil_top_y + 0.128, lz + 0.012), 2.15, 0.52, 0.088, 0.048, 0.007, 0.22, "7BA84F", seg_len=5)
    vk.add_leaf_3d((lx - 0.020, soil_top_y + 0.128, lz + 0.012), -0.95, 0.58, 0.082, 0.044, 0.007, 0.20, "5C9654", seg_len=5)
    vk.add_leaf_3d((lx + 0.023, soil_top_y + 0.112, lz - 0.008), 0.72, 0.48, 0.078, 0.042, 0.006, 0.22, "7BA84F", seg_len=5)
    vk.add_leaf_3d((lx + 0.022, soil_top_y + 0.112, lz - 0.008), -2.40, 0.44, 0.074, 0.040, 0.006, 0.18, "5C9654", seg_len=5)

    # Right Cell: Sculpted arching mature golden wheat cluster (一小穗成熟麦子), Y <= 0.55 m
    rx, rz = right_x, soil_cz + 0.005
    vk.add_sphere((0.062, 0.022, 0.052), (rx, soil_top_y + 0.004, rz), "WetLoam", seg=10, rings=5, noise=0.14, seed=55)
    stalk_specs = [
        # (dx_top, height, dz_top, tilt_x, tilt_z, scale) -- total Y <= 0.54 m
        (-0.026, 0.165, 0.018, 0.30, 0.25, 0.96),
        (0.016, 0.178, -0.014, -0.20, -0.28, 1.00),
        (0.042, 0.146, 0.024, 0.32, -0.36, 0.90),
        (-0.046, 0.138, -0.018, -0.22, 0.36, 0.88),
        (0.002, 0.186, 0.020, 0.24, -0.10, 1.02),
    ]
    for idx, (dx, h, dz, tx, tz, sc) in enumerate(stalk_specs):
        bx0 = rx + dx * 0.22
        bz0 = rz + dz * 0.22
        p0 = (bx0, soil_top_y + 0.008, bz0)
        p1 = (rx + dx * 0.65, soil_top_y + h * 0.55, rz + dz * 0.65)
        p2 = (rx + dx, soil_top_y + h, rz + dz)
        vk.add_tube_path([p0, p1, p2], [0.0046, 0.0038, 0.0030], "wheat_warm", seg=6)
        # Slender golden-amber ribbon leaf partway up the stalk
        leaf_yaw = math.atan2(-dz, dx) + 0.4 * (1 if idx % 2 == 0 else -1)
        vk.add_leaf_3d(p1, leaf_yaw, 0.35, 0.072, 0.015, 0.003, 0.42, "D89D58" if idx % 2 == 0 else "wheat_warm", seg_len=4)
        add_wheat_ear(p2, tx, tz, scale=sc, seed=600 + idx * 17)

    # Miniature steel-and-oak hand trowel resting on the front-right plinth deck
    tx, ty, tz = 0.175, top_y + 0.012, 0.174
    t_yaw = 0.36
    rot_m = Matrix.Rotation(t_yaw, 3, "Y")

    def t_place(lx_t, ly_t, lz_t):
        v = rot_m @ Vector((lx_t, ly_t, lz_t))
        return (tx + v.x, ty + v.y, tz + v.z)

    # Oak lathed handle (pointing toward -X/+Z in local space)
    vk.add_lathe(
        [(-0.048, 0.008), (-0.036, 0.013), (-0.012, 0.011), (0.015, 0.012), (0.032, 0.009)],
        t_place(-0.056, 0.002, 0.0),
        "oak",
        seg=10,
        rot_g=(0.0, t_yaw, -math.pi * 0.5),
    )
    # StarBrass ferrule collar
    vk.add_cyl(0.010, 0.009, 0.016, t_place(-0.018, 0.002, 0.0), "StarBrass", seg=10, rot_g=(0.0, t_yaw, -math.pi * 0.5), bevel_caps=0.001)
    # WroughtIron neck tang + dished steel blade
    vk.add_tube_path([t_place(-0.010, 0.002, 0.0), t_place(0.016, -0.004, 0.0), t_place(0.032, -0.006, 0.0)], 0.0038, "WroughtIron", seg=6)
    add_trowel_blade(t_place(0.062, -0.006, 0.0), 0.088, 0.050, rot_g=(0.0, t_yaw, 0.0))

    vk.finalize_and_export(
        "lesson_farm",
        os.path.join(OUT_DIR, "lesson_farm.glb"),
        os.path.join(G_SOURCE_DIR, "lesson_farm.blend"),
    )


# ---------------------------------------------------------------------------
# 2. lesson_water.glb (水利 / Hydraulics)
# ---------------------------------------------------------------------------
def build_lesson_water():
    vk.clear_scene()
    top_y = gc.add_lesson_plinth()

    # Left: timber saddle cradle holding a banded teal-wood cylindrical miniature water tank
    tank_cx, tank_cy, tank_cz = -0.155, top_y + 0.148, -0.025
    tank_r = 0.098
    tank_len = 0.215

    # Timber saddle cradle (two notched cedar bunks + longitudinal stretchers)
    for sx in (-0.072, 0.072):
        bx = tank_cx + sx
        # Foot sill
        vk.add_box((0.030, 0.022, 0.210), (bx, top_y + 0.011, tank_cz), "cedar", bevel=0.004, bevel_seg=1)
        # Left & right angled saddle cheeks embracing the cylinder
        for sz in (-1, 1):
            vk.add_box((0.026, 0.088, 0.044), (bx, top_y + 0.062, tank_cz + sz * 0.074), "oak", rot_g=(sz * 0.42, 0.0, 0.0), bevel=0.004, bevel_seg=1)
        # Center cradle block under tank belly
        vk.add_box((0.026, 0.038, 0.100), (bx, top_y + 0.038, tank_cz), "cedar", bevel=0.003, bevel_seg=1)
    # Tie beams linking the two saddle bunks
    for sz in (-0.078, 0.078):
        vk.add_box((0.180, 0.020, 0.022), (tank_cx, top_y + 0.026, tank_cz + sz), "oak", bevel=0.003, bevel_seg=1)

    # Horizontal teal-wood cylindrical tank (axis along Godot X)
    vk.add_cyl(tank_r, tank_r, tank_len, (tank_cx, tank_cy, tank_cz), "sea_teal", seg=20, rot_g=(0.0, 0.0, math.pi * 0.5), bevel_caps=0.006)
    # Cedar stave end caps recessed slightly inside the teal rim
    for sx in (-1, 1):
        vk.add_cyl(tank_r * 0.90, tank_r * 0.90, 0.016, (tank_cx + sx * (tank_len * 0.5 - 0.002), tank_cy, tank_cz), "cedar", seg=16, rot_g=(0.0, 0.0, math.pi * 0.5), bevel_caps=0.003)

    # 3 AgedCopper hoops wrapping the cylindrical tank
    for hx in (-0.078, 0.0, 0.078):
        vk.add_cyl(tank_r + 0.0045, tank_r + 0.0045, 0.015, (tank_cx + hx, tank_cy, tank_cz), "AgedCopper", seg=20, rot_g=(0.0, 0.0, math.pi * 0.5), bevel_caps=0.002)

    # StarBrass top hatch (on -X/+Y top of drum)
    hatch_x = tank_cx - 0.038
    hatch_y = tank_cy + tank_r + 0.008
    vk.add_cyl(0.038, 0.038, 0.018, (hatch_x, hatch_y, tank_cz), "StarBrass", seg=14, bevel_caps=0.003)
    vk.add_cyl(0.042, 0.040, 0.010, (hatch_x, hatch_y + 0.012, tank_cz), "AgedCopper", seg=14, bevel_caps=0.002)
    vk.add_box((0.028, 0.010, 0.010), (hatch_x, hatch_y + 0.021, tank_cz), "StarBrass", bevel=0.002, bevel_seg=1)

    # StarBrass pressure dial gauge (on +X/+Y top of drum)
    dial_x = tank_cx + 0.042
    dial_base_y = tank_cy + tank_r
    vk.add_cyl(0.009, 0.009, 0.034, (dial_x, dial_base_y + 0.016, tank_cz), "StarBrass", seg=10, bevel_caps=0.001)
    vk.add_cyl(0.028, 0.028, 0.016, (dial_x, dial_base_y + 0.052, tank_cz), "StarBrass", seg=14, rot_g=(math.pi * 0.5, 0.0, 0.0), bevel_caps=0.003)
    vk.add_cyl(0.022, 0.022, 0.004, (dial_x, dial_base_y + 0.052, tank_cz + 0.008), "EnamelCream", seg=14, rot_g=(math.pi * 0.5, 0.0, 0.0), bevel_caps=0.001)
    vk.add_box((0.003, 0.018, 0.003), (dial_x + 0.004, dial_base_y + 0.056, tank_cz + 0.011), "tomato_red", rot_g=(0.0, 0.0, -0.55), bevel=0.0005, bevel_seg=1)

    # Vertical TownGlass water-level sight tube on front (+Z) face of the tank
    sg_x = tank_cx - 0.012
    sg_z = tank_cz + tank_r + 0.022
    for sy in (tank_cy - 0.058, tank_cy + 0.058):
        vk.add_cyl(0.007, 0.007, 0.028, (sg_x, sy, tank_cz + tank_r + 0.008), "StarBrass", seg=8, rot_g=(math.pi * 0.5, 0.0, 0.0), bevel_caps=0.001)
        vk.add_cyl(0.011, 0.011, 0.012, (sg_x, sy, sg_z), "StarBrass", seg=10, bevel_caps=0.002)
    vk.add_cyl(0.0085, 0.0085, 0.106, (sg_x, tank_cy, sg_z), "TownGlass", seg=10, bevel_caps=0.001)
    # Bright WellWater level inside the lower 62% of the sight tube
    vk.add_cyl(0.006, 0.006, 0.066, (sg_x, tank_cy - 0.018, sg_z), "WellWater", seg=8, bevel_caps=0.001)

    # Curved short copper/brass delivery pipe with bolted flanges & red/brass shutoff handwheel valve
    pipe_pts = [
        (tank_cx + tank_len * 0.5 - 0.004, tank_cy - 0.010, tank_cz),
        (tank_cx + tank_len * 0.5 + 0.036, tank_cy - 0.010, tank_cz),
        (0.015, tank_cy - 0.010, tank_cz + 0.004),
        (0.056, tank_cy - 0.016, tank_cz + 0.012),
        (0.082, tank_cy - 0.044, tank_cz + 0.018),
    ]
    vk.add_tube_path(pipe_pts, 0.014, "AgedCopper", seg=12)

    # Bolted flange on tank outlet + nozzle collar at spout tip
    flange_x = tank_cx + tank_len * 0.5 + 0.008
    vk.add_cyl(0.028, 0.028, 0.012, (flange_x, tank_cy - 0.010, tank_cz), "StarBrass", seg=12, rot_g=(0.0, 0.0, math.pi * 0.5), bevel_caps=0.002)
    for b_ang in (0.4, 1.97, 3.54, 5.11):
        vk.add_cyl(0.0035, 0.0035, 0.016, (flange_x, tank_cy - 0.010 + math.sin(b_ang) * 0.021, tank_cz + math.cos(b_ang) * 0.021), "WroughtIron", seg=6, rot_g=(0.0, 0.0, math.pi * 0.5), bevel_caps=0.0005)
    # Spout flare collar
    vk.add_cyl(0.018, 0.018, 0.014, (0.082, tank_cy - 0.046, tank_cz + 0.018), "StarBrass", seg=12, rot_g=(0.0, 0.0, -0.55), bevel_caps=0.002)

    # Shutoff handwheel valve (StarBrass body + stem + tomato_red rimmed spoked handwheel)
    vx, vy, vz = 0.016, tank_cy - 0.010, tank_cz + 0.004
    vk.add_cyl(0.021, 0.021, 0.024, (vx, vy, vz), "StarBrass", seg=12, bevel_caps=0.002)
    vk.add_cyl(0.006, 0.006, 0.042, (vx, vy + 0.026, vz), "StarBrass", seg=8, bevel_caps=0.001)
    add_torus_g((vx, vy + 0.048, vz), 0.028, 0.0055, "tomato_red", major_seg=14, minor_seg=6, smooth=True)
    for sp in range(4):
        sa = sp * math.pi * 0.5
        vk.add_box((0.050, 0.005, 0.005), (vx, vy + 0.048, vz), "StarBrass", rot_g=(0.0, sa, 0.0), bevel=0.001, bevel_seg=1)
    vk.add_cyl(0.008, 0.008, 0.012, (vx, vy + 0.051, vz), "StarBrass", seg=8, bevel_caps=0.001)

    # Stepped stone-and-cedar outflow trough (出水槽) on the right (X in [0.05, 0.285])
    tr_cx = 0.168
    tr_cz = 0.010
    # Lower stepped stone masonry piers
    vk.add_box((0.120, 0.036, 0.230), (tr_cx - 0.052, top_y + 0.018, tr_cz - 0.015), "stone_mid", bevel=0.005, bevel_seg=1)
    vk.add_box((0.120, 0.022, 0.230), (tr_cx + 0.056, top_y + 0.011, tr_cz + 0.005), "stone", bevel=0.005, bevel_seg=1)

    # Upper trough basin (receives water stream) and lower stepped basin (after sluice weir gate)
    # Upper basin floor & cedar walls
    u_floor_y = top_y + 0.040
    vk.add_box((0.126, 0.016, 0.196), (tr_cx - 0.046, u_floor_y, tr_cz - 0.010), "cedar", bevel=0.003, bevel_seg=1)
    # Lower basin floor & cedar walls (stepped down by 0.014 m)
    l_floor_y = top_y + 0.026
    vk.add_box((0.118, 0.016, 0.196), (tr_cx + 0.062, l_floor_y, tr_cz + 0.010), "cedar", bevel=0.003, bevel_seg=1)

    # Side walls of the combined stepped trough
    for sz in (-1, 1):
        vk.add_box((0.232, 0.066, 0.020), (tr_cx + 0.008, top_y + 0.064, tr_cz + sz * 0.094), "cedar", bevel=0.004, bevel_seg=1)
    # Back end wall (-X) of upper basin & front lip (+X) of lower basin
    vk.add_box((0.020, 0.066, 0.208), (tr_cx - 0.102, top_y + 0.064, tr_cz - 0.010), "oak", bevel=0.004, bevel_seg=1)
    vk.add_box((0.018, 0.036, 0.204), (tr_cx + 0.116, top_y + 0.042, tr_cz + 0.010), "oak", bevel=0.003, bevel_seg=1)

    # Miniature wooden sluice weir gate between upper and lower basins
    gate_x = tr_cx + 0.012
    for sz in (-0.084, 0.084):
        vk.add_box((0.022, 0.118, 0.022), (gate_x, top_y + 0.092, tr_cz + sz), "oak", bevel=0.003, bevel_seg=1)
    vk.add_box((0.024, 0.018, 0.196), (gate_x, top_y + 0.146, tr_cz), "oak", bevel=0.003, bevel_seg=1)
    # Adjustable honey_wood sluice board slightly raised so water flows under & over
    vk.add_box((0.012, 0.056, 0.156), (gate_x, top_y + 0.082, tr_cz), "honey_wood", bevel=0.002, bevel_seg=1)
    # Brass lifting stem & ring on top of the sluice gate
    vk.add_cyl(0.0045, 0.0045, 0.048, (gate_x, top_y + 0.138, tr_cz), "StarBrass", seg=8, bevel_caps=0.001)
    add_torus_g((gate_x, top_y + 0.168, tr_cz), 0.012, 0.003, "StarBrass", major_seg=12, minor_seg=5, rot_g=(math.pi * 0.5, 0.0, 0.0))

    # WellWater pool in upper & lower troughs + sculpted water ripples
    vk.add_box((0.106, 0.024, 0.168), (tr_cx - 0.044, u_floor_y + 0.018, tr_cz - 0.006), "WellWater", bevel=0.003, bevel_seg=1)
    vk.add_box((0.102, 0.020, 0.168), (tr_cx + 0.060, l_floor_y + 0.015, tr_cz + 0.006), "WellWater", bevel=0.003, bevel_seg=1)
    # Spill tongue flowing under/past weir
    vk.add_box((0.036, 0.016, 0.140), (gate_x + 0.012, l_floor_y + 0.020, tr_cz), "WellWater", rot_g=(0.0, 0.0, -0.25), bevel=0.003, bevel_seg=1)

    # Curved WellWater stream pouring from spout into upper trough + splash ripples
    stream_pts = [
        (0.082, tank_cy - 0.046, tank_cz + 0.018),
        (0.104, tank_cy - 0.056, tank_cz + 0.012),
        (0.120, tank_cy - 0.080, tank_cz + 0.004),
        (0.126, u_floor_y + 0.026, tr_cz - 0.004),
    ]
    vk.add_tube_path(stream_pts, [0.010, 0.009, 0.0085, 0.012], "WellWater", seg=10)
    # Concentric sculpted water ripples around impact & downstream
    add_torus_g((0.126, u_floor_y + 0.031, tr_cz - 0.004), 0.022, 0.0045, "WellWater", major_seg=16, minor_seg=5, scale_xyz=(1.0, 0.55, 1.0))
    add_torus_g((0.126, u_floor_y + 0.030, tr_cz - 0.004), 0.038, 0.0035, "WellWater", major_seg=18, minor_seg=5, scale_xyz=(1.0, 0.45, 1.0))
    for r_i in range(3):
        rz = tr_cz - 0.045 + r_i * 0.045
        vk.add_tube_path(
            [(tr_cx + 0.035, l_floor_y + 0.026, rz - 0.012), (tr_cx + 0.062, l_floor_y + 0.028, rz), (tr_cx + 0.088, l_floor_y + 0.026, rz + 0.012)],
            [0.003, 0.0045, 0.003],
            "WellWater",
            seg=6,
        )

    vk.finalize_and_export(
        "lesson_water",
        os.path.join(OUT_DIR, "lesson_water.glb"),
        os.path.join(G_SOURCE_DIR, "lesson_water.blend"),
    )


# ---------------------------------------------------------------------------
# 3. lesson_motor.glb (机械 / Mechanics)
# ---------------------------------------------------------------------------
def build_lesson_motor():
    vk.clear_scene()
    top_y = gc.add_lesson_plinth()

    # Angled WroughtIron & oak demonstration rig base mounted on plinth
    vk.add_box((0.540, 0.024, 0.350), (0.0, top_y + 0.012, 0.0), "oak", bevel=0.005, bevel_seg=1)
    vk.add_box((0.500, 0.012, 0.310), (0.0, top_y + 0.028, 0.0), "cedar", bevel=0.004, bevel_seg=1)
    # Corner WroughtIron hold-down brackets with StarBrass bolts
    for sx in (-1, 1):
        for sz in (-1, 1):
            vk.add_box((0.038, 0.028, 0.038), (sx * 0.252, top_y + 0.015, sz * 0.156), "WroughtIron", bevel=0.004, bevel_seg=1)
            vk.add_cyl(0.0055, 0.0055, 0.010, (sx * 0.252, top_y + 0.032, sz * 0.156), "StarBrass", seg=6, bevel_caps=0.001)

    deck_y = top_y + 0.034

    # WroughtIron angled chassis frame spine linking left tire mount, center gears, and steering pedestal
    vk.add_box((0.420, 0.022, 0.068), (-0.01, deck_y + 0.011, -0.02), "WroughtIron", bevel=0.004, bevel_seg=1)

    # LEFT: Chunky treaded matte-charcoal miniature tire (小轮胎) angled slightly toward +Z so rim & treads both read
    tire_cx, tire_cy, tire_cz = -0.185, deck_y + 0.118, 0.005
    tire_yaw = 0.32  # turned slightly outward toward viewer
    # Fork/axle stanchion holding the tire
    vk.add_box((0.034, 0.125, 0.044), (tire_cx, deck_y + 0.062, tire_cz - 0.068), "WroughtIron", bevel=0.004, bevel_seg=1)
    vk.add_cyl(0.014, 0.014, 0.120, (tire_cx, tire_cy, tire_cz - 0.020), "WroughtIron", seg=10, rot_g=(math.pi * 0.5, tire_yaw, 0.0), bevel_caps=0.002)

    tire_rot = (math.pi * 0.5, tire_yaw, 0.0)
    # Tire rubber carcass (matte charcoal)
    add_torus_g((tire_cx, tire_cy, tire_cz), 0.076, 0.036, "2B3036", major_seg=22, minor_seg=10, rot_g=tire_rot, scale_xyz=(1.0, 1.25, 1.0), smooth=True)
    # Sculpted 3D tread blocks around tire circumference
    rot_tire_m = Matrix.Rotation(tire_yaw, 3, "Y")
    n_treads = 14
    for ti in range(n_treads):
        ang = 2.0 * math.pi * ti / n_treads
        r_tr = 0.111
        lx = r_tr * math.cos(ang)
        ly = r_tr * math.sin(ang)
        for z_off in (-0.016, 0.016):
            stagger = 0.12 if z_off > 0 else -0.12
            ang2 = ang + stagger
            v = rot_tire_m @ Vector((r_tr * math.cos(ang2), r_tr * math.sin(ang2), z_off))
            vk.add_box(
                (0.022, 0.016, 0.022),
                (tire_cx + v.x, tire_cy + v.y, tire_cz + v.z),
                "202429",
                rot_g=(0.0, tire_yaw, ang2 + math.pi * 0.5),
                bevel=0.003,
                bevel_seg=1,
            )

    # Terracotta & ivory wheel rim + StarBrass hub bolts
    vk.add_cyl(0.062, 0.062, 0.056, (tire_cx, tire_cy, tire_cz), "terracotta", seg=16, rot_g=tire_rot, bevel_caps=0.003)
    vk.add_cyl(0.044, 0.044, 0.062, (tire_cx, tire_cy, tire_cz), "ivory", seg=14, rot_g=tire_rot, bevel_caps=0.002)
    vk.add_cyl(0.020, 0.018, 0.072, (tire_cx, tire_cy, tire_cz), "StarBrass", seg=12, rot_g=tire_rot, bevel_caps=0.002)
    for bi in range(5):
        ba = 2.0 * math.pi * bi / 5.0
        bv = rot_tire_m @ Vector((0.030 * math.cos(ba), 0.030 * math.sin(ba), 0.032))
        vk.add_cyl(0.004, 0.004, 0.008, (tire_cx + bv.x, tire_cy + bv.y, tire_cz + bv.z), "StarBrass", seg=6, rot_g=tire_rot, bevel_caps=0.001)

    # CENTER: Meshed spoked StarBrass & AgedCopper transmission gear wheels on pillow-block bearings
    # Pillow-block bearings
    g1_cx, g1_cy, g1_cz = -0.022, deck_y + 0.118, -0.038
    g2_cx, g2_cy, g2_cz = 0.088, deck_y + 0.088, -0.026
    for gx, gy, gz, bh in ((g1_cx, g1_cy, g1_cz, 0.118), (g2_cx, g2_cy, g2_cz, 0.088)):
        vk.add_box((0.048, 0.024, 0.076), (gx, deck_y + 0.018, gz), "WroughtIron", bevel=0.003, bevel_seg=1)
        vk.add_box((0.030, bh - 0.012, 0.036), (gx, deck_y + (bh - 0.012) * 0.5 + 0.014, gz - 0.024), "WroughtIron", bevel=0.003, bevel_seg=1)
        vk.add_cyl(0.005, 0.005, 0.010, (gx, deck_y + bh + 0.008, gz - 0.024), "StarBrass", seg=6, bevel_caps=0.001)

    # Large spoked StarBrass gear (14 teeth) & meshed AgedCopper pinion (10 teeth)
    add_spoked_gear((g1_cx, g1_cy, g1_cz + 0.008), 0.072, 0.020, teeth=14, spokes=5, color_or_mat="StarBrass", hub_mat="AgedCopper", rot_g=(math.pi * 0.5, 0.0, 0.0))
    add_spoked_gear((g2_cx, g2_cy, g2_cz - 0.004), 0.048, 0.020, teeth=10, spokes=4, color_or_mat="AgedCopper", hub_mat="StarBrass", rot_g=(math.pi * 0.5, 0.0, 0.31))

    # Horizontal drive shaft & taut dark drive belt linking tire hub pulley to central gear shaft
    vk.add_cyl(0.010, 0.010, 0.090, (g1_cx, g1_cy, g1_cz - 0.025), "WroughtIron", seg=10, rot_g=(math.pi * 0.5, 0.0, 0.0), bevel_caps=0.001)
    vk.add_cyl(0.026, 0.026, 0.018, (g1_cx, g1_cy, g1_cz - 0.056), "WroughtIron", seg=12, rot_g=(math.pi * 0.5, 0.0, 0.0), bevel_caps=0.002)
    # Pulley behind the tire
    tv = rot_tire_m @ Vector((0.0, 0.0, -0.044))
    p_x, p_y, p_z = tire_cx + tv.x, tire_cy + tv.y, tire_cz + tv.z
    vk.add_cyl(0.032, 0.032, 0.018, (p_x, p_y, p_z), "WroughtIron", seg=12, rot_g=tire_rot, bevel_caps=0.002)
    # Taut dark drive belt loop (upper & lower runs)
    vk.add_tube_path([(p_x, p_y + 0.028, p_z), (g1_cx, g1_cy + 0.024, g1_cz - 0.056)], 0.0055, "25282E", seg=6)
    vk.add_tube_path([(p_x, p_y - 0.028, p_z), (g1_cx, g1_cy - 0.024, g1_cz - 0.056)], 0.0055, "25282E", seg=6)

    # FRONT-RIGHT: Tilted 3-spoke honey-oak & StarBrass steering wheel (方向盘) on angled column + gear lever
    sw_base = Vector((0.185, deck_y + 0.020, 0.095))
    # Pedestal bracket
    vk.add_box((0.058, 0.040, 0.058), (sw_base.x, sw_base.y, sw_base.z), "cedar", bevel=0.004, bevel_seg=1)
    vk.add_box((0.044, 0.048, 0.044), (sw_base.x, sw_base.y + 0.024, sw_base.z), "WroughtIron", rot_g=(0.35, -0.35, 0.0), bevel=0.004, bevel_seg=1)

    # Column direction pointing up, slightly forward (+Z) and slightly right (+X), so wheel faces viewer nicely
    col_dir = Vector((-0.028, 0.145, 0.068))
    sw_top = sw_base + Vector((0.0, 0.020, 0.0)) + col_dir
    vk.add_tube_path([(sw_base.x, sw_base.y + 0.020, sw_base.z), (sw_top.x, sw_top.y, sw_top.z)], [0.015, 0.012], "WroughtIron", seg=10)
    vk.add_cyl(0.018, 0.016, 0.024, (sw_top.x, sw_top.y, sw_top.z), "StarBrass", seg=10, rot_g=(0.45, -0.18, 0.0), bevel_caps=0.002)

    # Steering wheel orientation (tilted ~50 deg toward +Z/-X)
    sw_rot = (1.05, -0.22, 0.0)
    add_torus_g((sw_top.x, sw_top.y + 0.010, sw_top.z + 0.008), 0.078, 0.010, "honey_wood", major_seg=20, minor_seg=8, rot_g=sw_rot, smooth=True)
    # 3 StarBrass spokes (120 deg apart)
    sw_eul = Euler((sw_rot[0], -sw_rot[2], sw_rot[1]), "XYZ")  # Blender space check? Let's compute in Godot space using g2b_rot inverse or direct!
    # Easier: use Blender Euler via vk.g2b_rot and convert back to Godot offsets:
    b_rot_m = vk.g2b_rot(sw_rot).to_matrix()
    for sp_i in range(3):
        ang = math.pi * 0.5 + sp_i * (2.0 * math.pi / 3.0)
        # In local torus plane (Godot XZ -> Blender XY), spoke mid radius ~0.042
        local_b = b_rot_m @ Vector((0.042 * math.cos(ang), -0.042 * math.sin(ang), 0.0))
        local_g = Vector((local_b.x, local_b.z, -local_b.y))
        spoke_end_b = b_rot_m @ Vector((0.074 * math.cos(ang), -0.074 * math.sin(ang), 0.0))
        spoke_end_g = Vector((spoke_end_b.x, spoke_end_b.z, -spoke_end_b.y))
        c_pos = Vector((sw_top.x, sw_top.y + 0.010, sw_top.z + 0.008))
        vk.add_tube_path([(c_pos.x, c_pos.y, c_pos.z), (c_pos.x + spoke_end_g.x, c_pos.y + spoke_end_g.y, c_pos.z + spoke_end_g.z)], [0.007, 0.0055], "StarBrass", seg=6)
    # Center horn cap
    vk.add_cyl(0.022, 0.020, 0.016, (sw_top.x, sw_top.y + 0.014, sw_top.z + 0.012), "AgedCopper", seg=12, rot_g=sw_rot, bevel_caps=0.002)

    # Gear lever accent beside the steering column (clear of steering rim in Front & 3/4 views)
    gl_x, gl_y, gl_z = 0.068, deck_y + 0.016, 0.118
    vk.add_box((0.042, 0.020, 0.052), (gl_x, gl_y, gl_z), "WroughtIron", bevel=0.003, bevel_seg=1)
    vk.add_tube_path([(gl_x, gl_y + 0.008, gl_z), (gl_x + 0.008, gl_y + 0.082, gl_z + 0.014)], [0.0045, 0.004], "StarBrass", seg=6)
    vk.add_sphere((0.013, 0.013, 0.013), (gl_x + 0.010, gl_y + 0.088, gl_z + 0.016), "terracotta", seg=10, rings=6)

    vk.finalize_and_export(
        "lesson_motor",
        os.path.join(OUT_DIR, "lesson_motor.glb"),
        os.path.join(G_SOURCE_DIR, "lesson_motor.blend"),
    )


# ---------------------------------------------------------------------------
# 4. lesson_ore.glb (矿务 / Mining)
# ---------------------------------------------------------------------------
def build_lesson_ore():
    vk.clear_scene()
    top_y = gc.add_lesson_plinth()

    # Stepped 3-compartment angled wooden specimen tray (oak + cedar dividers)
    # Tilted forward (~10 deg around Godot X) on cedar rear risers so specimens display proudly
    tray_pivot = Vector((0.0, top_y + 0.042, -0.020))
    pitch = 0.18  # tilt forward toward +Z
    rot_x = Matrix.Rotation(pitch, 3, "X")

    def tr_place(lx, ly, lz):
        v = rot_x @ Vector((lx, ly, lz))
        return (tray_pivot.x + v.x, tray_pivot.y + v.y, tray_pivot.z + v.z)

    # Rear riser blocks supporting the tilted tray on the plinth
    for sx in (-0.21, 0.0, 0.21):
        vk.add_box((0.054, 0.048, 0.058), (sx, top_y + 0.024, -0.115), "cedar", bevel=0.004, bevel_seg=1)
    # Front low cradle strip under tray front edge
    vk.add_box((0.500, 0.018, 0.036), (0.0, top_y + 0.009, 0.105), "cedar", bevel=0.003, bevel_seg=1)

    tray_w, tray_d = 0.540, 0.310
    # Tray bottom deck & dark slate velvet backing
    vk.add_box((tray_w, 0.022, tray_d), tr_place(0.0, 0.0, 0.0), "oak", rot_g=(pitch, 0.0, 0.0), bevel=0.004, bevel_seg=1)
    vk.add_box((tray_w - 0.036, 0.008, tray_d - 0.036), tr_place(0.0, 0.013, 0.0), "stone_dark", rot_g=(pitch, 0.0, 0.0), bevel=0.002, bevel_seg=1)

    # Outer tray walls (oak) + front slightly lower for clear view
    vk.add_box((tray_w, 0.068, 0.022), tr_place(0.0, 0.032, -tray_d * 0.5 + 0.011), "oak", rot_g=(pitch, 0.0, 0.0), bevel=0.004, bevel_seg=1)
    vk.add_box((tray_w, 0.046, 0.022), tr_place(0.0, 0.022, tray_d * 0.5 - 0.011), "oak", rot_g=(pitch, 0.0, 0.0), bevel=0.004, bevel_seg=1)
    for sx in (-1, 1):
        vk.add_box((0.022, 0.058, tray_d), tr_place(sx * (tray_w * 0.5 - 0.011), 0.028, 0.0), "oak", rot_g=(pitch, 0.0, 0.0), bevel=0.004, bevel_seg=1)

    # 2 interior cedar compartment dividers splitting tray into Left (-0.168), Center (0.0), Right (+0.168)
    for dx in (-0.084, 0.084):
        vk.add_box((0.018, 0.052, tray_d - 0.024), tr_place(dx, 0.026, 0.0), "cedar", rot_g=(pitch, 0.0, 0.0), bevel=0.003, bevel_seg=1)

    # Blank StarBrass specimen tags on the front tray lip under each bay
    for bx in (-0.168, 0.0, 0.168):
        vk.add_box((0.072, 0.016, 0.008), tr_place(bx, 0.024, tray_d * 0.5 + 0.002), "StarBrass", rot_g=(pitch, 0.0, 0.0), bevel=0.002, bevel_seg=1)

    # 1. LEFT BAY (暖铜): raw stone matrix studded with bold faceted AgedCopper nuggets & warm copper veins
    lcx = -0.168
    add_faceted_rock(tr_place(lcx, 0.048, -0.010), (0.058, 0.042, 0.068), "stone_mid", subdiv=2, noise=0.22, seed=701, rot_g=(pitch, 0.2, 0.0), smooth=False)
    add_faceted_rock(tr_place(lcx - 0.020, 0.042, 0.042), (0.038, 0.030, 0.040), "stone_dark", subdiv=1, noise=0.20, seed=702, rot_g=(pitch, -0.3, 0.1), smooth=False)
    # Bold faceted metallic AgedCopper nuggets & cluster outcrops bursting out of matrix
    copper_nuggets = [
        (-0.018, 0.092, -0.012, 0.034, 0.036, 0.032, 0.4),
        (0.024, 0.082, 0.016, 0.036, 0.032, 0.034, -0.5),
        (-0.006, 0.072, 0.052, 0.030, 0.026, 0.030, 0.9),
        (0.030, 0.060, -0.046, 0.028, 0.026, 0.028, -0.2),
        (-0.038, 0.062, 0.014, 0.026, 0.028, 0.026, 1.1),
        (0.008, 0.104, -0.024, 0.024, 0.028, 0.022, 0.2),
    ]
    for idx, (nx, ny, nz, rx, ry, rz, ryaw) in enumerate(copper_nuggets):
        add_faceted_rock(tr_place(lcx + nx, ny, nz), (rx, ry, rz), "AgedCopper", subdiv=1, noise=0.24, seed=710 + idx, rot_g=(pitch + 0.2, ryaw, 0.1), smooth=False)
    # Warm copper vein bars wrapping over the front & crown of the stone matrix
    vk.add_box((0.084, 0.018, 0.020), tr_place(lcx + 0.004, 0.080, 0.008), "AgedCopper", rot_g=(pitch + 0.40, 0.42, -0.22), bevel=0.003, bevel_seg=1)
    vk.add_box((0.064, 0.016, 0.018), tr_place(lcx - 0.016, 0.064, 0.044), "AgedCopper", rot_g=(pitch + 0.30, -0.50, 0.18), bevel=0.003, bevel_seg=1)

    # 2. CENTER BAY (深铁): heavy faceted dark-metallic WroughtIron ore blocks with angular crystal cleavages
    ccx = 0.0
    add_faceted_rock(tr_place(ccx, 0.042, 0.0), (0.060, 0.030, 0.072), "stone_dark", subdiv=1, noise=0.18, seed=730, rot_g=(pitch, 0.0, 0.0), smooth=False)
    iron_blocks = [
        (0.0, 0.078, -0.014, (0.068, 0.086, 0.068), (pitch + 0.18, 0.35, -0.15)),
        (-0.030, 0.062, 0.034, (0.052, 0.060, 0.048), (pitch - 0.20, -0.45, 0.25)),
        (0.034, 0.058, 0.028, (0.048, 0.054, 0.052), (pitch + 0.28, 0.72, 0.12)),
        (-0.022, 0.054, -0.052, (0.046, 0.052, 0.044), (pitch - 0.12, 0.90, -0.28)),
        (0.026, 0.084, -0.028, (0.036, 0.044, 0.036), (pitch + 0.42, 0.18, 0.36)),
    ]
    for bx, by, bz, sz, brot in iron_blocks:
        vk.add_box(sz, tr_place(ccx + bx, by, bz), "WroughtIron", rot_g=brot, bevel=0.005, bevel_seg=1, smooth=False)

    # 3. RIGHT BAY (浅晶): clustered flat-shaded pale-aqua translucent-look crystal spires (#7CEAE6 / #B6F7F2)
    rcx = 0.168
    add_faceted_rock(tr_place(rcx, 0.038, 0.0), (0.062, 0.028, 0.074), "stone", subdiv=1, noise=0.20, seed=750, rot_g=(pitch, 0.1, 0.0), smooth=False)
    spires = [
        (0.000, 0.045, -0.014, 0.022, 0.098, 0.034, "7CEAE6", (pitch + 0.05, 0.10, -0.06)),
        (-0.026, 0.042, 0.010, 0.017, 0.078, 0.028, "B6F7F2", (pitch + 0.22, 0.40, 0.28)),
        (0.026, 0.042, 0.006, 0.018, 0.082, 0.030, "B6F7F2", (pitch + 0.14, -0.35, -0.30)),
        (-0.014, 0.040, 0.042, 0.014, 0.058, 0.022, "7CEAE6", (pitch + 0.44, 0.15, 0.14)),
        (0.018, 0.040, -0.042, 0.015, 0.064, 0.024, "7CEAE6", (pitch - 0.24, -0.20, -0.18)),
        (-0.032, 0.038, -0.032, 0.013, 0.050, 0.020, "B6F7F2", (pitch - 0.18, 0.65, 0.36)),
        (0.034, 0.038, 0.038, 0.013, 0.048, 0.018, "7CEAE6", (pitch + 0.36, -0.50, -0.34)),
    ]
    for sx, sy, sz, rad, h, th, col, srot in spires:
        add_crystal_spire(tr_place(rcx + sx, sy, sz), rad, h, th, col, sides=6, rot_g=srot, smooth=False)

    # RESTING ACROSS FRONT-RIGHT TRAY RIM: turned-oak & StarBrass magnifying glass with GreenhousePane convex lens
    # Positioned diagonally so bezel hovers right over the pale-aqua crystal front edge and handle rests toward front-right plinth deck
    mg_center = Vector((0.185, top_y + 0.095, 0.112))
    mg_rot = (0.58, -0.42, 0.18)
    mg_b_rot = vk.g2b_rot(mg_rot).to_matrix()

    def mg_offset_g(lx, ly, lz):
        vb = mg_b_rot @ Vector((lx, -lz, ly))
        return (mg_center.x + vb.x, mg_center.y + vb.y, mg_center.z + vb.z)

    # StarBrass lens bezel + GreenhousePane thin biconvex lens
    add_torus_g((mg_center.x, mg_center.y, mg_center.z), 0.054, 0.0065, "StarBrass", major_seg=20, minor_seg=8, rot_g=mg_rot, smooth=True)
    vk.add_sphere((0.050, 0.008, 0.050), (mg_center.x, mg_center.y, mg_center.z), "GreenhousePane", seg=16, rings=8, rot_g=mg_rot, smooth=True)
    # Handle collar + turned oak grip extending toward front-right (+X, +Z, downward)
    vk.add_cyl(0.007, 0.008, 0.022, mg_offset_g(0.068, 0.0, 0.0), "StarBrass", seg=10, rot_g=(mg_rot[0], mg_rot[1], mg_rot[2] - math.pi * 0.5), bevel_caps=0.001)
    vk.add_lathe(
        [(0.0, 0.008), (0.015, 0.011), (0.052, 0.0135), (0.088, 0.0115), (0.102, 0.007)],
        mg_offset_g(0.078, 0.0, 0.0),
        "oak",
        seg=12,
        rot_g=(mg_rot[0], mg_rot[1], mg_rot[2] - math.pi * 0.5),
    )

    vk.finalize_and_export(
        "lesson_ore",
        os.path.join(OUT_DIR, "lesson_ore.glb"),
        os.path.join(G_SOURCE_DIR, "lesson_ore.blend"),
    )


if __name__ == "__main__":
    build_lesson_farm()
    build_lesson_water()
    build_lesson_motor()
    build_lesson_ore()
    print("[G1 BUILD COMPLETE]")

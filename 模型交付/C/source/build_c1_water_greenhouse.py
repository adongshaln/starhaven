"""Group C1 Models for Stargrain Valley (星穗镇):
  1. spring.glb     - Natural stone-rimmed woodland spring
  2. well.glb       - Upgraded stone-and-timber irrigation well
  3. nursery.glb    - Two-row rustic wooden seedling propagation racks
  4. glasshouse.glb - Botanical glasshouse with transparent panes & tomato vines

Coordinate convention (via valley_kit):
  Godot (Y up, +Z front, +X right) <-> Blender (Z up, -Y front, +X right)
"""

import math
import os
import random
import sys

COMMON_DIR = "/Users/mac/Documents/all project/模拟/模型交付/common"
if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import bmesh
from mathutils import Euler, Matrix, Vector
import valley_kit as vk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/C"
SRC_DIR = os.path.join(OUT_DIR, "source")


# ---------------------------------------------------------------------------
# Shared Helpers
# ---------------------------------------------------------------------------

def add_single_quad(p0_g, p1_g, p2_g, p3_g, mat_name, prefix="Pane"):
    """Creates a clean double-sided single quad in Godot coordinates."""
    bm = bmesh.new()
    verts = [bm.verts.new(vk.g2b(*p)) for p in (p0_g, p1_g, p2_g, p3_g)]
    bm.faces.new(verts)
    return vk._new_obj(prefix, bm, (0, 0, 0), (0, 0, 0), mat_name, smooth=False)


def add_single_tri(p0_g, p1_g, p2_g, mat_name, prefix="TriPane"):
    """Creates a clean single triangle in Godot coordinates."""
    bm = bmesh.new()
    verts = [bm.verts.new(vk.g2b(*p)) for p in (p0_g, p1_g, p2_g)]
    bm.faces.new(verts)
    return vk._new_obj(prefix, bm, (0, 0, 0), (0, 0, 0), mat_name, smooth=False)


def add_torus_ring(center_g, major_r, minor_r, color_or_mat, maj_seg=16, min_seg=7, rot_g=(0, 0, 0)):
    """Creates a ring/hoop centered at center_g in the Godot XZ plane (horizontal)."""
    bm = bmesh.new()
    rings = []
    for i in range(maj_seg):
        theta = 2.0 * math.pi * i / maj_seg
        cx = math.cos(theta) * major_r
        cy = -math.sin(theta) * major_r  # Blender Y = -gz
        radial = Vector((math.cos(theta), -math.sin(theta), 0.0))
        up = Vector((0.0, 0.0, 1.0))
        ring = []
        for j in range(min_seg):
            phi = 2.0 * math.pi * j / min_seg
            off = radial * (math.cos(phi) * minor_r) + up * (math.sin(phi) * minor_r)
            ring.append(bm.verts.new(Vector((cx, cy, 0.0)) + off))
        rings.append(ring)

    for i in range(maj_seg):
        ni = (i + 1) % maj_seg
        for j in range(min_seg):
            nj = (j + 1) % min_seg
            bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))

    return vk._new_obj("Ring", bm, center_g, rot_g, color_or_mat, smooth=True)


def add_stave_bucket(base_g, scale=1.0, has_water=True, has_bail=True, tilt_g=(0, 0, 0)):
    """Stave oak water bucket with AgedCopper hoops, optional iron bail & WellWater."""
    bx, by, bz = base_g
    s = float(scale)
    rot_m = vk.g2b_rot(tilt_g).to_matrix()

    def xform(lx, ly, lz):
        v_b = rot_m @ vk.g2b(lx, ly, lz)
        # Convert back to Godot local offset
        return (bx + v_b.x, by + v_b.z, bz - v_b.y)

    # Oak bucket body via lathe
    h = 0.27 * s
    vk.add_lathe(
        [
            (0.0, 0.125 * s),
            (0.04 * s, 0.132 * s),
            (0.14 * s, 0.150 * s),
            (0.24 * s, 0.165 * s),
            (h, 0.168 * s),
            (h, 0.145 * s),
            (0.05 * s, 0.115 * s),
        ],
        base_g,
        "oak",
        seg=14,
        rot_g=tilt_g,
        smooth=True,
    )
    # Two AgedCopper hoops
    for hy, hr in ((0.065 * s, 0.139 * s), (0.215 * s, 0.164 * s)):
        add_torus_ring(xform(0, hy, 0), hr, 0.008 * s, "AgedCopper", maj_seg=14, min_seg=6, rot_g=tilt_g)

    if has_water:
        vk.add_cyl(0.148 * s, 0.148 * s, 0.018 * s, xform(0, 0.215 * s, 0), "WellWater", seg=12, rot_g=tilt_g, bevel_caps=0.002)

    if has_bail:
        pts = []
        for i in range(9):
            ang = math.pi * (i / 8.0)
            px = math.cos(ang) * 0.168 * s
            py = h + math.sin(ang) * 0.15 * s
            pts.append(xform(px, py, 0.0))
        vk.add_tube_path(pts, 0.007 * s, "WroughtIron", seg=6)
        # Side ear lugs
        for sx in (-1, 1):
            vk.add_box((0.022 * s, 0.032 * s, 0.024 * s), xform(sx * 0.168 * s, h - 0.01 * s, 0), "AgedCopper", rot_g=tilt_g, bevel=0.004)


def add_coiled_rope(base_g, turns=3.0, outer_r=0.18, rope_r=0.016, color="E0C178"):
    """Spiral coiled hemp rope resting horizontally on the ground/shelf."""
    bx, by, bz = base_g
    pts = []
    steps = int(turns * 14)
    for i in range(steps + 1):
        u = i / steps
        ang = u * turns * 2.0 * math.pi
        r = outer_r * (0.38 + 0.62 * u)
        y_off = rope_r + 0.006 * math.sin(u * math.pi * 2.0)
        pts.append((bx + math.cos(ang) * r, by + y_off, bz + math.sin(ang) * r))
    vk.add_tube_path(pts, rope_r, color, seg=6)


def add_terracotta_pot(base_g, scale=1.0, tone="terracotta", with_soil=True, tilted=False, rot_y=0.0):
    """Turned terracotta flower/seedling pot with rolled rim and optional WetLoam soil."""
    s = float(scale)
    rot_g = (0.0, rot_y, 1.38) if tilted else (0.0, rot_y, 0.0)
    h = 0.22 * s
    vk.add_lathe(
        [
            (0.0, 0.085 * s),
            (0.14 * s, 0.115 * s),
            (0.18 * s, 0.125 * s),
            (0.185 * s, 0.138 * s),
            (h, 0.138 * s),
            (h, 0.112 * s),
            (0.15 * s, 0.100 * s),
        ],
        base_g,
        tone,
        seg=10,
        rot_g=rot_g,
        smooth=True,
    )
    if with_soil:
        rot_m = vk.g2b_rot(rot_g).to_matrix()
        off_b = rot_m @ vk.g2b(0, 0.185 * s, 0)
        soil_pos = (base_g[0] + off_b.x, base_g[1] + off_b.z, base_g[2] - off_b.y)
        vk.add_cyl(0.114 * s, 0.114 * s, 0.024 * s, soil_pos, "WetLoam", seg=8, rot_g=rot_g, bevel_caps=0.003)


def add_sprout_cluster(base_g, scale=1.0, seed=0):
    """Lush pair/trio of 3D green seedling leaves."""
    bx, by, bz = base_g
    s = float(scale)
    rng = random.Random(seed)
    stem_h = 0.07 * s
    vk.add_tube_path([(bx, by, bz), (bx, by + stem_h, bz)], 0.009 * s, "sage", seg=4)
    n_leaves = 3 if (seed % 2 == 0) else 2
    base_yaw = rng.uniform(0, math.pi * 2.0)
    for k in range(n_leaves):
        ang = base_yaw + k * (2.0 * math.pi / n_leaves) + rng.uniform(-0.2, 0.2)
        col = ["5B973B", "7BA84F", "3A834B"][(seed + k) % 3]
        vk.add_leaf_3d(
            (bx, by + stem_h * 0.92, bz),
            ang,
            0.35 + rng.uniform(-0.08, 0.12),
            0.12 * s,
            0.068 * s,
            0.012 * s,
            0.18,
            col,
            seg_len=2,
        )


def add_tomato_plant(base_g, height=1.15, stake_h=1.22, tomatoes=7, seed=0, facing_dir=(0, 0, 1)):
    """Staked climbing 3D tomato vine with lush foliage and bright red 3D tomatoes."""
    bx, by, bz = base_g
    rng = random.Random(seed)
    # Wooden support stake
    vk.add_cyl(0.020, 0.016, stake_h, (bx - 0.03, by + stake_h * 0.5, bz - 0.02), "cedar", seg=6, bevel_caps=0.002)

    # Winding main vine stem
    vine_pts = []
    segs = 5
    for i in range(segs + 1):
        u = i / segs
        vy = by + u * height
        ang = u * math.pi * 2.4 + seed * 0.7
        vx = bx + math.cos(ang) * 0.045
        vz = bz + math.sin(ang) * 0.045
        vine_pts.append((vx, vy, vz))
    vk.add_tube_path(vine_pts, [0.018 * (1.0 - 0.35 * (i / segs)) for i in range(segs + 1)], "sage", seg=5)

    # Lush compound leaves radiating along the vine
    for i in range(7):
        u = 0.22 + 0.75 * (i / 6.0)
        ly = by + u * height
        ang = i * 2.1 + seed * 0.9
        col = ["3A834B", "5B973B", "5C9654"][i % 3]
        vk.add_leaf_3d(
            (bx, ly, bz),
            ang,
            0.18 + rng.uniform(-0.1, 0.15),
            0.22 - 0.05 * u,
            0.115,
            0.015,
            0.22,
            col,
            seg_len=3,
        )

    # Plump red 3D tomatoes biased toward visible facing_dir + sides
    fx, _, fz = facing_dir
    base_ang = math.atan2(-fz, fx)
    for t_i in range(tomatoes):
        u = 0.24 + 0.66 * (t_i / max(1, tomatoes - 1))
        ty = by + u * height + rng.uniform(-0.03, 0.03)
        ang = base_ang + (t_i - tomatoes * 0.4) * 0.85 + rng.uniform(-0.25, 0.25)
        dist = 0.095 + rng.uniform(0.0, 0.045)
        tx = bx + math.cos(ang) * dist
        tz = bz + math.sin(ang) * dist
        tr = rng.uniform(0.054, 0.070)
        # Short green pedicel
        vk.add_tube_path([(bx, ty + 0.05, bz), (tx, ty + tr * 0.7, tz)], 0.007, "sage", seg=4)
        # Red fruit
        vk.add_sphere((tr, tr * 0.92, tr), (tx, ty, tz), "tomato_red", seg=7, rings=5)
        # Tiny green calyx cap
        vk.add_cyl(0.022, 0.006, 0.014, (tx, ty + tr * 0.86, tz), "pine", seg=5, bevel_caps=0.0)


def add_fern_clump(base_g, scale=1.0, fronds=7, seed=0):
    """Woodland fern rosette with gracefully arching 3D fronds."""
    bx, by, bz = base_g
    s = float(scale)
    rng = random.Random(seed)
    for i in range(fronds):
        ang = i * (2.0 * math.pi / fronds) + rng.uniform(-0.18, 0.18)
        pitch = 0.25 + (i % 2) * 0.25
        col = ["366E56", "5C9654", "7BA84F"][i % 3]
        vk.add_leaf_3d(
            (bx, by + 0.02, bz),
            ang,
            pitch,
            0.30 * s,
            0.105 * s,
            0.014 * s,
            0.28,
            col,
            seg_len=4,
        )


# ---------------------------------------------------------------------------
# 1. spring.glb (~2.24 x 0.76 x 1.65 m)
# ---------------------------------------------------------------------------

def build_spring():
    vk.clear_scene()
    rng = random.Random(101)

    # Dark wet basin bed under the water
    vk.add_cyl(0.70, 0.68, 0.08, (0.0, -0.02, 0.06), "WetLoam", seg=16, scale_xz=(1.22, 0.88), bevel_caps=0.008)

    # Glistening WellWater spring pool (recessed oval)
    vk.add_cyl(0.66, 0.66, 0.04, (0.0, 0.055, 0.06), "WellWater", seg=18, scale_xz=(1.20, 0.86), bevel_caps=0.005)
    # Concentric sculpted water ripple rings
    for rr in (0.16, 0.31, 0.46):
        add_torus_ring((0.0, 0.075, 0.02), rr, 0.011, "WellWater", maj_seg=16, min_seg=5)

    # Irregular mossy granite/limestone boulders forming natural oval rim
    stone_cols = ["stone", "stone_mid", "stone_dark"]
    rim_count = 18
    for i in range(rim_count):
        ang = 2.0 * math.pi * i / rim_count + rng.uniform(-0.08, 0.08)
        rx = 0.86 * math.cos(ang)
        rz = 0.63 * math.sin(ang) + 0.06
        r_b = rng.uniform(0.16, 0.24)
        h_b = rng.uniform(0.14, 0.23)
        # Keep boulders under the front-right stepping plank low so plank rests cleanly on top
        if rx > -0.10 and rz > 0.28:
            h_b = 0.085
            r_b *= 0.88
        elif rz > 0.30:
            h_b *= 0.65
        col = stone_cols[i % 3]
        vk.add_sphere(
            (r_b * rng.uniform(0.9, 1.2), h_b, r_b * rng.uniform(0.85, 1.15)),
            (rx, h_b * 0.48 - 0.01, rz),
            col,
            seg=8,
            rings=6,
            rot_g=(0, rng.uniform(0, math.pi), 0),
            noise=0.17,
            seed=200 + i,
            smooth=False,
        )
        # Mossy pad on upper rim boulders
        if i % 3 != 1 and rz < 0.30:
            vk.add_sphere(
                (r_b * 0.70, 0.042, r_b * 0.62),
                (rx, h_b * 0.96, rz),
                ["sage", "meadow", "pine"][i % 3],
                seg=7,
                rings=4,
                noise=0.14,
                seed=300 + i,
            )

    # Tiered rock cascade backstop (-Z side, rising up to y ~ 0.65m)
    back_boulders = [
        # Lower/mid cascade shelf
        (-0.56, 0.16, -0.44, 0.28, 0.24, 0.25, "stone_mid"),
        (0.56, 0.17, -0.42, 0.27, 0.23, 0.24, "stone"),
        (-0.22, 0.19, -0.50, 0.26, 0.22, 0.24, "stone_dark"),
        (0.22, 0.20, -0.49, 0.25, 0.21, 0.23, "stone_mid"),
        # Upper backstop ridge
        (-0.42, 0.35, -0.54, 0.26, 0.28, 0.22, "stone"),
        (0.38, 0.36, -0.53, 0.25, 0.27, 0.22, "stone_mid"),
        (0.0, 0.38, -0.58, 0.30, 0.29, 0.21, "stone_dark"),
        (-0.08, 0.48, -0.56, 0.22, 0.20, 0.18, "stone"),
    ]
    for idx, (bx, by, bz, sx, sy, sz, col) in enumerate(back_boulders):
        vk.add_sphere((sx, sy, sz), (bx, by, bz), col, seg=10, rings=7, noise=0.16, seed=400 + idx, smooth=False)
        if idx % 2 == 0:
            vk.add_sphere((sx * 0.72, 0.05, sz * 0.68), (bx, by + sy * 0.78, bz), ["sage", "pine"][idx % 2], seg=7, rings=5, noise=0.14, seed=450 + idx)

    # Cascading WellWater stream pouring down the rock tiers into the pool
    vk.add_tube_path(
        [
            (0.0, 0.45, -0.46),
            (0.0, 0.38, -0.34),
            (0.01, 0.22, -0.26),
            (0.0, 0.08, -0.18),
        ],
        [0.08, 0.095, 0.11, 0.13],
        "WellWater",
        seg=8,
    )
    # Splash foam pebbles at cascade base
    for k in range(5):
        ang = k * 0.7 - 1.4
        vk.add_sphere((0.045, 0.022, 0.045), (math.sin(ang) * 0.12, 0.08, -0.14 + math.cos(ang) * 0.05), "cream", seg=6, rings=4)

    # Weathered wooden plank stepping board across front-right edge (clears boulders cleanly)
    vk.add_box((0.92, 0.052, 0.28), (0.34, 0.145, 0.62), "oak", rot_g=(0, -0.18, 0), bevel=0.012, bevel_seg=1)
    vk.add_box((0.92, 0.048, 0.10), (0.31, 0.147, 0.42), "honey_wood", rot_g=(0, -0.18, 0), bevel=0.010, bevel_seg=1)
    for lx in (-0.30, 0.30):
        px = 0.34 + lx * math.cos(-0.18)
        pz = 0.56 - lx * math.sin(-0.18)
        vk.add_box((0.08, 0.08, 0.44), (px, 0.085, pz), "cedar", rot_g=(0, -0.18, 0), bevel=0.008, bevel_seg=1)

    # Stave oak water bucket with AgedCopper hoops + clearly visible coiled rope
    add_stave_bucket((0.88, 0.05, 0.44), scale=0.95, has_water=True, has_bail=True)
    # Place coiled rope right on the front-left of the plank / beside the bucket so it is unobstructed
    add_coiled_rope((0.46, 0.165, 0.60), turns=3.0, outer_r=0.145, rope_r=0.015)

    # Small stone accent pebbles around outer perimeter (fills out ~2.24 x 1.65 footprint cleanly)
    accent_stones = [
        (-1.01, 0.02, 0.12, 0.11, 0.08, 0.10, "stone"),
        (1.01, 0.02, -0.18, 0.10, 0.07, 0.09, "stone_mid"),
        (-0.54, 0.02, 0.78, 0.14, 0.06, 0.12, "stone"),
        (-0.16, 0.01, 0.80, 0.12, 0.05, 0.10, "stone_dark"),
    ]
    for idx, (ax, ay, az, sx, sy, sz, col) in enumerate(accent_stones):
        vk.add_sphere((sx, sy, sz), (ax, ay, az), col, seg=7, rings=5, noise=0.15, seed=500 + idx, smooth=False)

    # Woodland ferns & cattail reeds (left side & back-right)
    add_fern_clump((-0.88, 0.05, -0.14), scale=0.95, fronds=7, seed=11)
    add_fern_clump((0.84, 0.10, -0.36), scale=0.82, fronds=6, seed=22)

    reeds = [
        (-0.88, 0.02, -0.38, 0.54, True),
        (-0.96, 0.02, -0.26, 0.46, False),
        (-0.78, 0.04, -0.48, 0.60, True),
        (-0.82, 0.02, 0.28, 0.42, False),
        (0.76, 0.04, -0.52, 0.52, True),
    ]
    for idx, (rx, ry, rz, rh, has_head) in enumerate(reeds):
        lean_x = -0.04 if rx < 0 else 0.04
        vk.add_tube_path(
            [(rx, ry, rz), (rx + lean_x * 0.5, ry + rh * 0.55, rz), (rx + lean_x, ry + rh, rz + 0.02)],
            [0.011, 0.008, 0.005],
            "pine",
            seg=5,
        )
        if has_head:
            vk.add_cyl(0.020, 0.018, 0.10, (rx + lean_x * 0.88, ry + rh * 0.80, rz + 0.016), "cedar", seg=7, bevel_caps=0.006)
        vk.add_leaf_3d((rx, ry + 0.04, rz), idx * 1.4, 0.72, 0.26, 0.04, 0.008, 0.15, "meadow", seg_len=3)

    return vk.finalize_and_export(
        "spring",
        os.path.join(OUT_DIR, "spring.glb"),
        os.path.join(SRC_DIR, "spring.blend"),
    )


# ---------------------------------------------------------------------------
# 2. well.glb (~2.72 x 3.31 x 2.57 m)
# ---------------------------------------------------------------------------

def build_well():
    vk.clear_scene()
    rng = random.Random(202)
    stone_cols = ["stone", "stone_mid", "stone_dark"]

    # Stepped circular flagstone apron (14 radial outer slabs + inner circular step)
    vk.add_cyl(1.16, 1.12, 0.11, (0.0, 0.005, 0.0), "stone_mid", seg=18, bevel_caps=0.012)
    n_pavers = 14
    for i in range(n_pavers):
        ang = 2.0 * math.pi * i / n_pavers
        pr = 1.14 + rng.uniform(-0.03, 0.03)
        px = math.cos(ang) * pr
        pz = math.sin(ang) * pr
        vk.add_box(
            (0.42, 0.085, 0.36),
            (px, 0.005 + rng.uniform(-0.008, 0.008), pz),
            stone_cols[i % 3],
            rot_g=(0, -ang, 0),
            bevel=0.016,
            bevel_seg=1,
        )
    # Inner stepped stone plinth
    vk.add_cyl(0.90, 0.87, 0.12, (0.0, 0.09, 0.0), "stone", seg=18, bevel_caps=0.014)

    # Inner dark well shaft cylinder (prevents gaps between masonry blocks)
    vk.add_cyl(0.57, 0.57, 0.84, (0.0, 0.44, 0.0), "stone_dark", seg=16, bevel_caps=0.006)

    # Clear WellWater inside the well shaft (clearly visible from 3/4 camera)
    vk.add_cyl(0.55, 0.55, 0.04, (0.0, 0.65, 0.0), "WellWater", seg=16, bevel_caps=0.004)
    add_torus_ring((0.0, 0.672, 0.0), 0.22, 0.009, "WellWater", maj_seg=14, min_seg=5)
    add_torus_ring((0.0, 0.672, 0.0), 0.38, 0.008, "WellWater", maj_seg=14, min_seg=5)

    # Coursed radial stone masonry well curb (4 courses x 14 blocks)
    # Leave a small notch in top two courses at spout angle (35 deg from +Z toward +X)
    spout_ang = math.radians(35.0)
    spout_dir_x = math.sin(spout_ang)
    spout_dir_z = math.cos(spout_ang)

    courses = 4
    blocks_per_course = 14
    for c in range(courses):
        cy = 0.22 + c * 0.165
        offset_ang = (math.pi / blocks_per_course) if (c % 2 == 1) else 0.0
        for b in range(blocks_per_course):
            ang = 2.0 * math.pi * b / blocks_per_course + offset_ang
            bx_dir = math.sin(ang)
            bz_dir = math.cos(ang)
            dot = bx_dir * spout_dir_x + bz_dir * spout_dir_z
            if c == 3 and dot > 0.96:
                continue
            r_mid = 0.69
            vk.add_box(
                (0.30, 0.155, 0.25),
                (bx_dir * r_mid, cy, bz_dir * r_mid),
                stone_cols[(b + c) % 3],
                rot_g=(0, ang, 0),
                bevel=0.018,
                bevel_seg=1,
                jitter=0.05,
                rng=rng,
            )

    # Beveled limestone coping ring (14 wedge blocks at y = 0.88..0.97)
    for b in range(blocks_per_course):
        ang = 2.0 * math.pi * b / blocks_per_course
        bx_dir = math.sin(ang)
        bz_dir = math.cos(ang)
        dot = bx_dir * spout_dir_x + bz_dir * spout_dir_z
        if dot > 0.96:
            continue
        vk.add_box(
            (0.36, 0.10, 0.34),
            (bx_dir * 0.69, 0.91, bz_dir * 0.69),
            "cream" if b % 2 == 0 else "stone",
            rot_g=(0, ang, 0),
            bevel=0.020,
            bevel_seg=1,
        )

    # Carved stone overflow irrigation spout (溢水口) at front-right (35 deg)
    # Channel floor + two raised stone side walls + catch basin on apron
    def spout_pt(r_dist, y_val, lat=0.0):
        # Radial along spout_dir, lateral perpendicular in XZ
        lx = spout_dir_z
        lz = -spout_dir_x
        return (spout_dir_x * r_dist + lx * lat, y_val, spout_dir_z * r_dist + lz * lat)

    vk.add_box((0.24, 0.075, 0.56), spout_pt(0.84, 0.72), "stone", rot_g=(0.06, spout_ang, 0), bevel=0.012)
    for side in (-1, 1):
        vk.add_box((0.06, 0.11, 0.54), spout_pt(0.84, 0.78, lat=side * 0.095), "cream", rot_g=(0.06, spout_ang, 0), bevel=0.010)
    # Spout lintel block above opening
    vk.add_box((0.28, 0.08, 0.22), spout_pt(0.69, 0.91), "cream", rot_g=(0, spout_ang, 0), bevel=0.015)

    # Flowing WellWater stream inside spout & curving down to catch basin
    vk.add_tube_path(
        [
            spout_pt(0.56, 0.78),
            spout_pt(0.86, 0.77),
            spout_pt(1.10, 0.73),
            spout_pt(1.17, 0.45),
            spout_pt(1.20, 0.12),
        ],
        [0.055, 0.052, 0.048, 0.036, 0.045],
        "WellWater",
        seg=8,
    )
    # Small stone catch basin / irrigation trough on apron under spout
    basin_c = spout_pt(1.20, 0.07)
    vk.add_cyl(0.22, 0.24, 0.11, basin_c, "stone_dark", seg=12, bevel_caps=0.01)
    vk.add_cyl(0.16, 0.16, 0.04, (basin_c[0], 0.11, basin_c[2]), "WellWater", seg=12, bevel_caps=0.004)

    # Twin chamfered timber roof posts (x = +-0.88, z = 0)
    for side in (-1, 1):
        px = side * 0.88
        # Stepped stone post plinth
        vk.add_box((0.30, 0.24, 0.30), (px, 0.16, 0.0), "stone_dark", bevel=0.02)
        # Main chamfered oak post
        vk.add_box((0.17, 2.06, 0.17), (px, 1.29, 0.0), "oak", bevel=0.028)
        # StarBrass collar brackets (base, winch level, top)
        for by in (0.32, 1.56, 2.18):
            vk.add_box((0.195, 0.055, 0.195), (px, by, 0.0), "StarBrass", bevel=0.006)
        # Diagonal knee-brace from post up to tie beam
        vk.add_box((0.09, 0.56, 0.09), (px - side * 0.22, 2.04, 0.0), "cedar", rot_g=(0, 0, side * 0.78), bevel=0.010)

    # Horizontal tie-beam spanning between posts
    vk.add_box((2.14, 0.16, 0.18), (0.0, 2.28, 0.0), "oak", bevel=0.018)

    # Wooden windlass/winch drum (绞盘) at y = 1.56, z = 0
    # Iron bearing plates & central axle
    for side in (-1, 1):
        vk.add_box((0.03, 0.14, 0.14), (side * 0.79, 1.56, 0.0), "WroughtIron", bevel=0.005)
    vk.add_cyl(0.024, 0.024, 2.04, (0.04, 1.56, 0.0), "WroughtIron", seg=10, rot_g=(0, 0, -math.pi * 0.5), bevel_caps=0.003)
    # Wooden windlass drum + cedar end flanges + StarBrass bands
    vk.add_cyl(0.108, 0.108, 1.06, (0.0, 1.56, 0.0), "honey_wood", seg=12, rot_g=(0, 0, -math.pi * 0.5), bevel_caps=0.006)
    for side in (-1, 1):
        vk.add_cyl(0.162, 0.162, 0.048, (side * 0.54, 1.56, 0.0), "cedar", seg=12, rot_g=(0, 0, -math.pi * 0.5), bevel_caps=0.006)
        vk.add_cyl(0.118, 0.118, 0.025, (side * 0.48, 1.56, 0.0), "StarBrass", seg=12, rot_g=(0, 0, -math.pi * 0.5), bevel_caps=0.003)

    # Coiled rope (桶绳) wrapped around the windlass drum
    for k in range(13):
        rx = -0.24 + k * 0.040
        add_torus_ring((rx, 1.56, 0.0), 0.123, 0.018, "DFBD74", maj_seg=10, min_seg=5, rot_g=(0, 0, -math.pi * 0.5))

    # Vertical hanging rope from drum down to suspended bucket
    vk.add_tube_path([(0.0, 1.48, 0.04), (0.0, 1.38, 0.02), (0.0, 1.24, 0.0)], 0.016, "DFBD74", seg=6)

    # WroughtIron S-crank handle on +X post outer side
    vk.add_tube_path(
        [
            (1.04, 1.56, 0.0),
            (1.10, 1.56, 0.0),
            (1.12, 1.46, 0.06),
            (1.13, 1.36, 0.14),
            (1.18, 1.36, 0.14),
        ],
        0.020,
        "WroughtIron",
        seg=7,
    )
    vk.add_cyl(0.026, 0.026, 0.18, (1.26, 1.36, 0.14), "oak", seg=8, rot_g=(0, 0, -math.pi * 0.5), bevel_caps=0.006)

    # Suspended oak well bucket (吊桶) hanging cleanly over the well opening
    add_stave_bucket((0.0, 0.96, 0.0), scale=0.88, has_water=True, has_bail=True, tilt_g=(0.04, 0.25, -0.05))

    # Thick overhanging shingled sage-teal gable roof + golden star finial
    vk.add_shingled_gable_roof(
        (0.0, 2.34, 0.0),
        width=2.14,
        depth=1.98,
        ridge_h=0.74,
        overhang=0.26,
        eave_thick=0.11,
        roof_hex="2E786E",
        trim_hex="FAF0CE",
        wall_hex="F5E5BF",
        tile_rows=5,
        tile_cols=7,
        seed=17,
    )
    # Prominent golden star ridge finial mounted clearly at front & back ridge peaks
    vk.add_cyl(0.036, 0.024, 0.14, (0.0, 3.16, 1.24), "StarBrass", seg=8)
    vk.add_star_3d((0.0, 3.24, 1.27), 0.115, 0.050, 0.055, 5, "StarBrass")
    vk.add_cyl(0.028, 0.020, 0.10, (0.0, 3.14, -1.24), "StarBrass", seg=8)
    vk.add_sphere((0.044, 0.044, 0.044), (0.0, 3.21, -1.24), "StarBrass", seg=8, rings=5)

    # Spare water bucket at base + wildflower clumps on outer apron
    add_stave_bucket((-1.02, 0.04, 0.42), scale=0.90, has_water=False, has_bail=True, tilt_g=(0, 0.5, 0))
    vk.add_flower_clump((-1.04, 0.02, -0.78), radius=0.28, tone=0, seed=5)
    vk.add_flower_clump((-0.78, 0.02, 1.02), radius=0.24, tone=1, seed=13)

    return vk.finalize_and_export(
        "well",
        os.path.join(OUT_DIR, "well.glb"),
        os.path.join(SRC_DIR, "well.blend"),
    )


# ---------------------------------------------------------------------------
# 3. nursery.glb (~2.62 x 1.61 x 2.49 m)
# ---------------------------------------------------------------------------

def _build_propagation_rack(center_z, top_y, width=2.16, depth=0.72, seed=0):
    """Builds one rustic A-frame wooden propagation rack with slatted tray & WetLoam bed."""
    # 3 braced A-frame leg assemblies along X
    for lx in (-width * 0.44, 0.0, width * 0.44):
        for s_z in (-1, 1):
            # Splayed leg posts
            vk.add_box(
                (0.065, top_y + 0.04, 0.065),
                (lx, top_y * 0.5, center_z + s_z * depth * 0.40),
                "oak",
                rot_g=(s_z * 0.14, 0, 0),
                bevel=0.008,
                bevel_seg=1,
            )
        # Cross tie bars (lower shelf & under-tray)
        vk.add_box((0.06, 0.055, depth * 0.92), (lx, 0.24, center_z), "cedar", bevel=0.006, bevel_seg=1)
        vk.add_box((0.06, 0.06, depth * 0.86), (lx, top_y - 0.07, center_z), "cedar", bevel=0.006, bevel_seg=1)

    # Lower slatted shelf
    for sz_off in (-0.18, 0.0, 0.18):
        vk.add_box((width * 0.94, 0.032, 0.13), (0.0, 0.275, center_z + sz_off), "honey_wood", bevel=0.006, bevel_seg=1)

    # Upper slatted timber tray frame + soil bed
    vk.add_box((width, 0.036, depth), (0.0, top_y - 0.02, center_z), "oak", bevel=0.008, bevel_seg=1)
    for sx_off in (-width * 0.49, width * 0.49):
        vk.add_box((0.045, 0.11, depth + 0.02), (sx_off, top_y + 0.035, center_z), "honey_wood", bevel=0.007, bevel_seg=1)
    for sz_off in (-depth * 0.48, depth * 0.48):
        vk.add_box((width + 0.02, 0.11, 0.045), (0.0, top_y + 0.035, center_z + sz_off), "honey_wood", bevel=0.007, bevel_seg=1)
    # Recessed dark soil bed
    vk.add_box((width - 0.10, 0.045, depth - 0.10), (0.0, top_y + 0.018, center_z), "WetLoam", bevel=0.004, bevel_seg=1)


def build_nursery():
    vk.clear_scene()
    rng = random.Random(303)

    # Overhead wooden slatted shade-rail frame (~2.62 x 1.61 x 2.49 m)
    post_xs = (-1.22, 1.22)
    post_zs = (-1.23, 1.06)
    for px in post_xs:
        for pz in post_zs:
            vk.add_box((0.15, 0.07, 0.15), (px, 0.04, pz), "stone_dark", bevel=0.012, bevel_seg=1)
            vk.add_box((0.10, 1.48, 0.10), (px, 0.78, pz), "oak", bevel=0.012, bevel_seg=1)
            # Corner brace at top
            sx = -1 if px > 0 else 1
            vk.add_box((0.06, 0.34, 0.06), (px + sx * 0.14, 1.38, pz), "cedar", rot_g=(0, 0, -sx * 0.78), bevel=0.006, bevel_seg=1)

    # Side longitudinal beams along Z
    for px in post_xs:
        vk.add_box((0.095, 0.10, 2.46), (px, 1.50, -0.085), "oak", bevel=0.010, bevel_seg=1)
    # Front & back tie beams along X
    for pz in post_zs:
        vk.add_box((2.58, 0.09, 0.095), (0.0, 1.48, pz), "cedar", bevel=0.010, bevel_seg=1)
    # Slatted shade rails across top (y = 1.58)
    n_slats = 8
    for i in range(n_slats):
        sz = -1.25 + (2.36) * (i / (n_slats - 1))
        vk.add_box((2.60, 0.036, 0.075), (0.0, 1.585, sz), "honey_wood", bevel=0.006, bevel_seg=1)

    # Two rows of wooden seedling propagation racks
    _build_propagation_rack(center_z=0.52, top_y=0.66, width=2.14, depth=0.72, seed=1)
    _build_propagation_rack(center_z=-0.64, top_y=0.80, width=2.14, depth=0.72, seed=2)

    # Front rack contents (y_surface ~ 0.70):
    # Left half: 2 wooden seedling flats with lush 3D sprouts & white plant markers
    for fx in (-0.74, -0.24):
        vk.add_box((0.44, 0.07, 0.50), (fx, 0.72, 0.52), "honey_wood", bevel=0.006)
        vk.add_box((0.39, 0.05, 0.45), (fx, 0.745, 0.52), "soil_dry_dark", bevel=0.003)
        for r in range(2):
            for c in range(3):
                sx = fx - 0.12 + c * 0.12
                sz = 0.42 + r * 0.20
                add_sprout_cluster((sx, 0.77, sz), scale=0.88, seed=10 + r * 3 + c + int(fx * 10))
        # Plant label stake
        vk.add_box((0.025, 0.11, 0.008), (fx + 0.15, 0.80, 0.70), "ivory", rot_g=(-0.15, 0, 0), bevel=0.002)

    # Front rack right half: staggered terracotta pots with sprouts & young tomato starts
    front_pots = [
        (0.24, 0.69, 0.40, 0.85, "terracotta", False),
        (0.50, 0.69, 0.62, 0.92, "terracotta_light", True),
        (0.76, 0.69, 0.42, 0.82, "terracotta_dark", False),
    ]
    for idx, (px, py, pz, psc, ptone, is_tom) in enumerate(front_pots):
        add_terracotta_pot((px, py, pz), scale=psc, tone=ptone, with_soil=True)
        if is_tom:
            add_tomato_plant((px, py + 0.17 * psc, pz), height=0.44, stake_h=0.50, tomatoes=2, seed=30 + idx)
        else:
            add_sprout_cluster((px, py + 0.17 * psc, pz), scale=1.15, seed=40 + idx)

    # Small watering trowel resting on front-right tray corner
    vk.add_box((0.045, 0.014, 0.11), (0.94, 0.72, 0.72), "WroughtIron", rot_g=(0, 0.4, 0), bevel=0.004)
    vk.add_cyl(0.015, 0.018, 0.13, (0.98, 0.725, 0.82), "oak", seg=8, rot_g=(math.pi * 0.5, 0.4, 0), bevel_caps=0.004)

    # Back rack contents (y_surface ~ 0.84):
    # Young tomato starts in terracotta pots + seedling flat
    back_pots = [
        (-0.82, 0.83, -0.62, 0.95, "terracotta", True),
        (-0.46, 0.83, -0.74, 0.86, "terracotta_light", False),
        (-0.14, 0.83, -0.54, 0.92, "terracotta_dark", True),
        (0.78, 0.83, -0.64, 0.95, "terracotta", True),
    ]
    for idx, (px, py, pz, psc, ptone, is_tom) in enumerate(back_pots):
        add_terracotta_pot((px, py, pz), scale=psc, tone=ptone, with_soil=True)
        if is_tom:
            add_tomato_plant((px, py + 0.17 * psc, pz), height=0.48, stake_h=0.54, tomatoes=3, seed=60 + idx)
        else:
            add_sprout_cluster((px, py + 0.17 * psc, pz), scale=1.20, seed=70 + idx)

    # Back right-center seedling flat
    vk.add_box((0.52, 0.07, 0.48), (0.30, 0.86, -0.64), "honey_wood", bevel=0.006)
    vk.add_box((0.47, 0.05, 0.43), (0.30, 0.885, -0.64), "WetLoam", bevel=0.003)
    for r in range(2):
        for c in range(3):
            add_sprout_cluster((0.14 + c * 0.16, 0.91, -0.74 + r * 0.20), scale=1.05, seed=90 + r * 3 + c)

    # Lower shelves & ground props: stacked extra clay pots + coiled twine + bucket
    # Stack of 3 nested terracotta pots on front lower shelf
    for k in range(3):
        add_terracotta_pot((-0.72, 0.29 + k * 0.075, 0.52), scale=0.88, tone=["terracotta", "terracotta_light", "terracotta_dark"][k], with_soil=False)
    # Tipped pot on ground front-left
    add_terracotta_pot((-0.88, 0.11, 0.96), scale=0.85, tone="terracotta", with_soil=False, tilted=True, rot_y=0.45)

    # Coiled twine & wooden spool on front lower shelf
    add_coiled_rope((0.46, 0.29, 0.52), turns=3.0, outer_r=0.14, rope_r=0.014)
    vk.add_cyl(0.055, 0.055, 0.12, (0.76, 0.35, 0.54), "E0C178", seg=10, bevel_caps=0.004)
    vk.add_cyl(0.075, 0.075, 0.018, (0.76, 0.30, 0.54), "cedar", seg=10, bevel_caps=0.003)
    vk.add_cyl(0.075, 0.075, 0.018, (0.76, 0.41, 0.54), "cedar", seg=10, bevel_caps=0.003)

    # Small extra pots on back lower shelf
    add_terracotta_pot((0.12, 0.29, -0.64), scale=0.90, tone="terracotta_light", with_soil=False)
    add_terracotta_pot((0.42, 0.29, -0.64), scale=0.90, tone="terracotta", with_soil=False)

    return vk.finalize_and_export(
        "nursery",
        os.path.join(OUT_DIR, "nursery.glb"),
        os.path.join(SRC_DIR, "nursery.blend"),
    )


# ---------------------------------------------------------------------------
# 4. glasshouse.glb (~3.12 x 2.88 x 2.88 m)
# ---------------------------------------------------------------------------

def build_glasshouse():
    vk.clear_scene()
    rng = random.Random(404)
    stone_cols = ["stone", "stone_mid", "stone_dark"]

    hw = 1.42  # half width of timber walls -> total width ~3.10 with eaves/flowerboxes
    hd = 1.20  # half depth of timber walls (-1.20 .. +1.20)
    plinth_h = 0.54
    eave_h = 1.80
    ridge_h = 2.71
    door_hw = 0.44

    # Interior floor (stone + warm terracotta border)
    vk.add_box((hw * 2.04, 0.05, hd * 2.04), (0.0, 0.025, 0.0), "stone_mid", bevel=0.010, bevel_seg=1)
    vk.add_box((1.05, 0.058, hd * 1.92), (0.0, 0.029, 0.0), "terracotta_dark", bevel=0.008, bevel_seg=1)

    # Coursed dressed-stone dwarf wall plinth (y = 0 .. 0.54m)
    def add_stone_wall_course(x0, x1, z0, z1, y_mid, h_c, along_x=True, course_idx=0):
        span = (x1 - x0) if along_x else (z1 - z0)
        n_blk = max(2, int(round(span / 0.42)))
        step = span / n_blk
        for i in range(n_blk):
            col = stone_cols[(i + course_idx) % 3]
            if along_x:
                cx = x0 + (i + 0.5) * step
                cz = (z0 + z1) * 0.5
                vk.add_box((step * 0.96, h_c, 0.16), (cx, y_mid, cz), col, bevel=0.012, bevel_seg=1, jitter=0.04, rng=rng)
            else:
                cx = (x0 + x1) * 0.5
                cz = z0 + (i + 0.5) * step
                vk.add_box((0.16, h_c, step * 0.96), (cx, y_mid, cz), col, bevel=0.012, bevel_seg=1, jitter=0.04, rng=rng)

    for c_i, cy in enumerate((0.10, 0.26, 0.42)):
        # Left & Right walls
        add_stone_wall_course(-hw, -hw, -hd, hd, cy, 0.155, along_x=False, course_idx=c_i)
        add_stone_wall_course(hw, hw, -hd, hd, cy, 0.155, along_x=False, course_idx=c_i + 1)
        # Back wall
        add_stone_wall_course(-hw, hw, -hd, -hd, cy, 0.155, along_x=True, course_idx=c_i + 2)
        # Front wall flanking door
        add_stone_wall_course(-hw, -door_hw, hd, hd, cy, 0.155, along_x=True, course_idx=c_i)
        add_stone_wall_course(door_hw, hw, hd, hd, cy, 0.155, along_x=True, course_idx=c_i + 1)

    # Beveled limestone sill cap along top of dwarf wall (y = 0.50..0.56)
    for sx in (-hw, hw):
        vk.add_box((0.20, 0.065, hd * 2.0 + 0.16), (sx, 0.525, 0.0), "cream", bevel=0.012)
    vk.add_box((hw * 2.0 + 0.16, 0.065, 0.20), (0.0, 0.525, -hd), "cream", bevel=0.012)
    vk.add_box((hw - door_hw + 0.08, 0.065, 0.20), (-(hw + door_hw) * 0.5, 0.525, hd), "cream", bevel=0.012)
    vk.add_box((hw - door_hw + 0.08, 0.065, 0.20), ((hw + door_hw) * 0.5, 0.525, hd), "cream", bevel=0.012)

    # Crisp warm-ivory painted timber structural frame
    # Corner & intermediate wall posts
    post_locs = [
        (-hw, -hd, plinth_h, eave_h),
        (hw, -hd, plinth_h, eave_h),
        (-hw, hd, plinth_h, eave_h),
        (hw, hd, plinth_h, eave_h),
        (-hw, -0.40, plinth_h, eave_h),
        (-hw, 0.40, plinth_h, eave_h),
        (hw, -0.40, plinth_h, eave_h),
        (hw, 0.40, plinth_h, eave_h),
        (-0.48, -hd, plinth_h, eave_h),
        (0.48, -hd, plinth_h, eave_h),
        (-door_hw, hd, 0.04, eave_h),
        (door_hw, hd, 0.04, eave_h),
    ]
    for px, pz, y0, y1 in post_locs:
        vk.add_box((0.085, y1 - y0, 0.085), (px, (y0 + y1) * 0.5, pz), "ivory", bevel=0.010, bevel_seg=1)

    # Eave wall plates & horizontal mid-transoms (y = 1.18)
    for sx in (-hw, hw):
        vk.add_box((0.09, 0.08, hd * 2.0 + 0.08), (sx, eave_h, 0.0), "ivory", bevel=0.010, bevel_seg=1)
        vk.add_box((0.05, 0.045, hd * 2.0), (sx, 1.18, 0.0), "ivory", bevel=0.006, bevel_seg=1)
    vk.add_box((hw * 2.0 + 0.08, 0.08, 0.09), (0.0, eave_h, -hd), "ivory", bevel=0.010, bevel_seg=1)
    vk.add_box((hw * 2.0, 0.045, 0.05), (0.0, 1.18, -hd), "ivory", bevel=0.006, bevel_seg=1)
    for side in (-1, 1):
        cx = side * (hw + door_hw) * 0.5
        w_f = hw - door_hw
        vk.add_box((w_f + 0.04, 0.08, 0.09), (cx, eave_h, hd), "ivory", bevel=0.010, bevel_seg=1)
        vk.add_box((w_f, 0.045, 0.05), (cx, 1.18, hd), "ivory", bevel=0.006, bevel_seg=1)

    # Front header above door + arched door entrance
    vk.add_box((door_hw * 2.0 + 0.08, 0.08, 0.09), (0.0, eave_h, hd), "ivory", bevel=0.010)
    vk.add_box((door_hw * 2.0 - 0.04, 1.62, 0.075), (0.0, 0.85, hd + 0.02), "ivory", bevel=0.010)
    # Recessed door panel (sea_teal) + upper TownGlass 2x2 window + StarBrass knob
    vk.add_box((door_hw * 1.72, 1.54, 0.055), (0.0, 0.82, hd + 0.03), "sea_teal", bevel=0.008)
    vk.add_box((door_hw * 1.24, 0.58, 0.032), (0.0, 1.18, hd + 0.052), "TownGlass", bevel=0.004)
    # Thin door mullions
    vk.add_box((0.028, 0.58, 0.024), (0.0, 1.18, hd + 0.064), "ivory", bevel=0.004)
    vk.add_box((door_hw * 1.24, 0.028, 0.024), (0.0, 1.18, hd + 0.064), "ivory", bevel=0.004)
    # Lower decorative inset & brass handle
    vk.add_box((door_hw * 1.28, 0.48, 0.022), (0.0, 0.44, hd + 0.055), "ivory", bevel=0.005)
    vk.add_sphere((0.034, 0.034, 0.034), (0.26, 0.78, hd + 0.085), "StarBrass", seg=10, rings=6)
    # Arched lintel accents above door
    vk.add_cyl(0.42, 0.42, 0.065, (0.0, 1.58, hd + 0.03), "ivory", seg=14, rot_g=(math.pi * 0.5, 0, 0), scale_xz=(1.0, 0.35), bevel_caps=0.006)
    # Stone stoop step (extends out to z ~ +1.56)
    vk.add_box((1.24, 0.12, 0.40), (0.0, 0.06, hd + 0.18), "stone", bevel=0.016)
    vk.add_box((1.06, 0.06, 0.32), (0.0, 0.14, hd + 0.14), "cream", bevel=0.012)

    # Entrance Lantern sconces flanking door
    for side in (-1, 1):
        vk.add_lantern_fixture((side * 0.56, 1.46, hd + 0.11), scale=0.80, hanging=False)

    # Pitched roof structure (eaves at x = +-1.50, y = 1.76 -> ridge at x = 0, y = 2.74)
    eave_x = hw + 0.08
    eave_y = eave_h - 0.04
    slope_dx = eave_x
    slope_dy = ridge_h - eave_y
    rafter_len = math.hypot(slope_dx, slope_dy)
    slope_ang = math.atan2(slope_dy, slope_dx)
    roof_d = hd * 2.0 + 0.18  # spans z = -1.29 .. +1.29

    # Rafter pairs along Z
    rafter_zs = [-1.24, -0.62, 0.0, 0.62, 1.24]
    for rz in rafter_zs:
        for side in (-1, 1):
            mx = side * slope_dx * 0.5
            my = (eave_y + ridge_h) * 0.5
            vk.add_box((rafter_len + 0.04, 0.075, 0.06), (mx, my, rz), "ivory", rot_g=(0, 0, -side * slope_ang), bevel=0.008)

    # Mid-slope purlins & ridge beam
    for side in (-1, 1):
        vk.add_box((0.055, 0.055, roof_d), (side * slope_dx * 0.5, (eave_y + ridge_h) * 0.5, 0.0), "ivory", rot_g=(0, 0, -side * slope_ang), bevel=0.006)
    vk.add_box((0.11, 0.12, roof_d + 0.04), (0.0, ridge_h + 0.02, 0.0), "ivory", bevel=0.012)

    # Decorative ridge cresting & StarBrass finials (reaches y ~ 2.88m)
    vk.add_box((0.035, 0.04, roof_d), (0.0, ridge_h + 0.105, 0.0), "ivory", bevel=0.005)
    for k in range(9):
        fz = -1.16 + 2.32 * (k / 8.0)
        vk.add_cyl(0.018, 0.010, 0.08, (0.0, ridge_h + 0.11, fz), "StarBrass" if k in (0, 4, 8) else "ivory", seg=6)
        if k in (0, 4, 8):
            vk.add_sphere((0.026, 0.026, 0.026), (0.0, ridge_h + 0.155, fz), "StarBrass", seg=8, rings=5)

    # Transparent GreenhousePane panels (single-quad double-sided, alpha=0.26)
    # Left & Right walls (y = 0.55 .. 1.77)
    for sx in (-hw, hw):
        add_single_quad((sx, 0.55, -hd), (sx, 0.55, hd), (sx, 1.77, hd), (sx, 1.77, -hd), "GreenhousePane", "WallPane")
    # Back wall (z = -hd)
    add_single_quad((-hw, 0.55, -hd), (hw, 0.55, -hd), (hw, 1.77, -hd), (-hw, 1.77, -hd), "GreenhousePane", "BackPane")
    # Front flanking panes (z = +hd)
    add_single_quad((-hw, 0.55, hd), (-door_hw, 0.55, hd), (-door_hw, 1.77, hd), (-hw, 1.77, hd), "GreenhousePane", "FrontPaneL")
    add_single_quad((door_hw, 0.55, hd), (hw, 0.55, hd), (hw, 1.77, hd), (door_hw, 1.77, hd), "GreenhousePane", "FrontPaneR")

    # Roof GreenhousePane slopes (with cutout bay for propped vent on +X slope z in [-0.62, 0.0])
    # Full -X slope:
    add_single_quad((-eave_x, eave_y + 0.02, -1.26), (-eave_x, eave_y + 0.02, 1.26), (0.0, ridge_h + 0.02, 1.26), (0.0, ridge_h + 0.02, -1.26), "GreenhousePane", "RoofPaneL")
    # +X slope bays (back z=-1.26..-0.62, front z=0.0..1.26, and lower half of middle bay)
    add_single_quad((eave_x, eave_y + 0.02, -1.26), (0.0, ridge_h + 0.02, -1.26), (0.0, ridge_h + 0.02, -0.62), (eave_x, eave_y + 0.02, -0.62), "GreenhousePane", "RoofPaneR1")
    add_single_quad((eave_x, eave_y + 0.02, 0.0), (0.0, ridge_h + 0.02, 0.0), (0.0, ridge_h + 0.02, 1.26), (eave_x, eave_y + 0.02, 1.26), "GreenhousePane", "RoofPaneR2")
    # Lower half of middle bay (x from eave_x*0.5 to eave_x)
    mid_x = eave_x * 0.52
    mid_y = (eave_y + ridge_h) * 0.50
    add_single_quad((eave_x, eave_y + 0.02, -0.62), (mid_x, mid_y + 0.02, -0.62), (mid_x, mid_y + 0.02, 0.0), (eave_x, eave_y + 0.02, 0.0), "GreenhousePane", "RoofPaneR_low")

    # Slightly propped-open roof vent on upper +X middle bay (z in [-0.60, -0.02])
    vent_hinge = (0.05, ridge_h - 0.01)
    vent_tip = (mid_x + 0.04, mid_y + 0.21)  # lifted ~0.19m open!
    add_single_quad((vent_tip[0], vent_tip[1], -0.60), (vent_hinge[0], vent_hinge[1], -0.60), (vent_hinge[0], vent_hinge[1], -0.02), (vent_tip[0], vent_tip[1], -0.02), "GreenhousePane", "VentPane")
    # Vent frame rails & brass prop rod
    vent_len = math.hypot(vent_tip[0] - vent_hinge[0], vent_tip[1] - vent_hinge[1])
    vent_ang = math.atan2(vent_hinge[1] - vent_tip[1], vent_tip[0] - vent_hinge[0])
    for vz in (-0.60, -0.02):
        vk.add_box((vent_len, 0.036, 0.036), ((vent_hinge[0] + vent_tip[0]) * 0.5, (vent_hinge[1] + vent_tip[1]) * 0.5, vz), "ivory", rot_g=(0, 0, -vent_ang), bevel=0.005, bevel_seg=1)
    vk.add_box((0.036, 0.036, 0.60), (vent_tip[0], vent_tip[1], -0.31), "ivory", bevel=0.005, bevel_seg=1)
    vk.add_cyl(0.008, 0.008, 0.19, (vent_tip[0] - 0.02, mid_y + 0.11, -0.31), "StarBrass", seg=6)

    # Front & Back roof gable TownGlass clerestory triangles (for ValleyModels.gd night glow!)
    for gz, flip in ((hd, False), (-hd, True)):
        if not flip:
            add_single_tri((-hw + 0.04, eave_h + 0.02, gz), (hw - 0.04, eave_h + 0.02, gz), (0.0, ridge_h - 0.02, gz), "TownGlass", "GableGlassF")
        else:
            add_single_tri((hw - 0.04, eave_h + 0.02, gz), (-hw + 0.04, eave_h + 0.02, gz), (0.0, ridge_h - 0.02, gz), "TownGlass", "GableGlassB")
        # Thin mullions inside gable triangle
        vk.add_box((0.04, 0.88, 0.04), (0.0, eave_h + 0.44, gz), "ivory", bevel=0.005)
        for mx in (-0.56, 0.56):
            vk.add_box((0.034, 0.52, 0.036), (mx, eave_h + 0.26, gz), "ivory", bevel=0.004)

    # Warm interior hanging grow-lamps suspended from the ridge beam
    for lz in (-0.48, 0.48):
        vk.add_lantern_fixture((0.0, 2.22, lz), scale=0.88, hanging=True)

    # -----------------------------------------------------------------------
    # Interior Details (clearly visible through GreenhousePane!)
    # -----------------------------------------------------------------------

    # 1) Left side: Multi-tier wooden potting shelves + potted plants & flowers
    for sy in (0.60, 1.12):
        vk.add_box((0.46, 0.04, 1.88), (-1.06, sy, -0.06), "oak", bevel=0.008)
    for sz in (-0.92, 0.0, 0.82):
        vk.add_box((0.05, 1.16, 0.05), (-1.24, 0.60, sz), "cedar", bevel=0.006)
        vk.add_box((0.05, 1.16, 0.05), (-0.86, 0.60, sz), "cedar", bevel=0.006)

    # Pots & lush plants on lower & upper left shelves
    left_lower = [(-1.05, 0.62, -0.72), (-1.02, 0.62, -0.25), (-1.06, 0.62, 0.25), (-1.02, 0.62, 0.68)]
    for idx, (px, py, pz) in enumerate(left_lower):
        add_terracotta_pot((px, py, pz), scale=0.92, tone=["terracotta", "terracotta_light", "terracotta_dark"][idx % 3])
        if idx % 2 == 0:
            add_fern_clump((px, py + 0.16, pz), scale=0.72, fronds=5, seed=80 + idx)
        else:
            add_sprout_cluster((px, py + 0.16, pz), scale=1.2, seed=90 + idx)

    left_upper = [(-1.04, 1.14, -0.68), (-1.05, 1.14, -0.18), (-1.03, 1.14, 0.32), (-1.05, 1.14, 0.72)]
    for idx, (px, py, pz) in enumerate(left_upper):
        add_terracotta_pot((px, py, pz), scale=0.84, tone=["terracotta_light", "terracotta"][idx % 2])
        vk.add_sphere((0.11, 0.10, 0.11), (px, py + 0.22, pz), ["meadow", "sage", "pine"][idx % 3], seg=8, rings=5, noise=0.14, seed=120 + idx)
        if idx % 2 == 0:
            vk.add_sphere((0.045, 0.04, 0.045), (px + 0.03, py + 0.31, pz + 0.02), ["F27664", "FFDA73", "FA8CA8"][idx % 3], seg=6, rings=4)

    # 2) Right side: Raised wooden planter bed + climbing staked 3D tomato vines heavy with red tomatoes!
    vk.add_box((0.68, 0.42, 1.94), (0.94, 0.24, -0.06), "oak", bevel=0.012, bevel_seg=1)
    vk.add_box((0.70, 0.045, 1.96), (0.94, 0.455, -0.06), "honey_wood", bevel=0.006, bevel_seg=1)
    vk.add_box((0.58, 0.06, 1.84), (0.94, 0.46, -0.06), "WetLoam", bevel=0.005, bevel_seg=1)
    # Horizontal trellis string rails
    for ty in (0.95, 1.45):
        vk.add_cyl(0.010, 0.010, 1.76, (0.94, ty, -0.06), "cedar", seg=6, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.002)

    for idx, tz in enumerate((-0.72, -0.08, 0.56)):
        add_tomato_plant((0.94, 0.46, tz), height=1.16, stake_h=1.24, tomatoes=8, seed=200 + idx * 17, facing_dir=(1.0, 0.0, 0.4))

    # 3) Back-center raised planter bed (visible through front glass door & windows!)
    vk.add_box((1.02, 0.38, 0.52), (0.0, 0.22, -0.82), "oak", bevel=0.010, bevel_seg=1)
    vk.add_box((1.04, 0.04, 0.54), (0.0, 0.415, -0.82), "honey_wood", bevel=0.005, bevel_seg=1)
    vk.add_box((0.92, 0.06, 0.42), (0.0, 0.42, -0.82), "WetLoam", bevel=0.004, bevel_seg=1)
    add_tomato_plant((0.20, 0.43, -0.82), height=0.88, stake_h=0.96, tomatoes=5, seed=311, facing_dir=(0.0, 0.0, 1.0))
    add_fern_clump((-0.24, 0.43, -0.82), scale=0.82, fronds=5, seed=322)

    # 4) Exterior terracotta front flowerboxes flanking the door (z ~ +1.36)
    for side in (-1, 1):
        fx = side * 0.94
        vk.add_box((0.76, 0.19, 0.24), (fx, 0.48, hd + 0.18), "terracotta", bevel=0.012, bevel_seg=1)
        vk.add_box((0.80, 0.04, 0.27), (fx, 0.57, hd + 0.18), "terracotta_dark", bevel=0.008, bevel_seg=1)
        vk.add_box((0.68, 0.04, 0.18), (fx, 0.58, hd + 0.18), "WetLoam", bevel=0.004, bevel_seg=1)
        # Stone brackets under flowerbox
        for bx_off in (-0.24, 0.24):
            vk.add_box((0.08, 0.16, 0.18), (fx + bx_off, 0.34, hd + 0.14), "stone", bevel=0.010, bevel_seg=1)
        # Lush flowers in flowerbox
        for fi in range(4):
            flx = fx - 0.24 + fi * 0.16
            vk.add_sphere((0.10, 0.09, 0.09), (flx, 0.65, hd + 0.18), ["sage", "meadow"][fi % 2], seg=7, rings=4, noise=0.14, seed=400 + fi + side * 10)
            vk.add_sphere((0.044, 0.044, 0.044), (flx, 0.72, hd + 0.20), ["F27664", "FFDA73", "FA8CA8", "FFFFFF"][fi % 4], seg=6, rings=4)

    return vk.finalize_and_export(
        "glasshouse",
        os.path.join(OUT_DIR, "glasshouse.glb"),
        os.path.join(SRC_DIR, "glasshouse.blend"),
    )


if __name__ == "__main__":
    build_spring()
    build_well()
    build_nursery()
    build_glasshouse()
    print("[C1 DONE] All 4 models built successfully.")

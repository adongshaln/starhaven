"""Group C2 Modeler for Stargrain Valley (星穗镇):
Generates hay.glb, mill.glb, blades.glb, lumber.glb, and barn.glb
into /Users/mac/Documents/all project/模拟/模型交付/C/ (and .blend into C/source/).
"""

import math
import os
import random
import sys

import bmesh
from mathutils import Euler, Matrix, Vector

COMMON_DIR = "/Users/mac/Documents/all project/模拟/模型交付/common"
if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import valley_kit as vk  # noqa: E402

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/C"
SRC_DIR = os.path.join(OUT_DIR, "source")


# ---------------------------------------------------------------------------
# Shared Volumetric Helpers (Godot coordinates: X right, Y up, Z front)
# ---------------------------------------------------------------------------
def add_closed_cloth_patch(
    u_count,
    v_count,
    point_fn,
    thickness,
    color_or_mat,
    shade_top=1.08,
    shade_bot=0.80,
    smooth=True,
):
    """Creates a closed 3D volumetric curved cloth slab from a parametric surface fn(u, v) -> (gx, gy, gz)."""
    bm = bmesh.new()
    top_grid = []
    bot_grid = []

    pts = [[Vector(vk.g2b(*point_fn(iu / (u_count - 1), iv / (v_count - 1)))) for iv in range(v_count)] for iu in range(u_count)]

    # Compute smooth finite-difference surface normals in Blender space
    for iu in range(u_count):
        t_row = []
        b_row = []
        for iv in range(v_count):
            iu0 = max(0, iu - 1)
            iu1 = min(u_count - 1, iu + 1)
            iv0 = max(0, iv - 1)
            iv1 = min(v_count - 1, iv + 1)
            du = pts[iu1][iv] - pts[iu0][iv]
            dv = pts[iu][iv1] - pts[iu][iv0]
            n = du.cross(dv)
            if n.length < 1e-6:
                n = Vector((0, -1, 0))
            else:
                n.normalize()
            p = pts[iu][iv]
            t_row.append(bm.verts.new(p + n * (thickness * 0.5)))
            b_row.append(bm.verts.new(p - n * (thickness * 0.5)))
        top_grid.append(t_row)
        bot_grid.append(b_row)

    for iu in range(u_count - 1):
        for iv in range(v_count - 1):
            bm.faces.new((top_grid[iu][iv], top_grid[iu + 1][iv], top_grid[iu + 1][iv + 1], top_grid[iu][iv + 1]))
            bm.faces.new((bot_grid[iu][iv], bot_grid[iu][iv + 1], bot_grid[iu + 1][iv + 1], bot_grid[iu + 1][iv]))

    # Perimeter side walls to guarantee zero open/single-sided faces
    for iu in range(u_count - 1):
        bm.faces.new((bot_grid[iu][0], bot_grid[iu + 1][0], top_grid[iu + 1][0], top_grid[iu][0]))
        bm.faces.new((top_grid[iu][-1], top_grid[iu + 1][-1], bot_grid[iu + 1][-1], bot_grid[iu][-1]))
    for iv in range(v_count - 1):
        bm.faces.new((top_grid[0][iv], top_grid[0][iv + 1], bot_grid[0][iv + 1], bot_grid[0][iv]))
        bm.faces.new((bot_grid[-1][iv], bot_grid[-1][iv + 1], top_grid[-1][iv + 1], top_grid[-1][iv]))

    return vk._new_obj("Cloth3D", bm, (0, 0, 0), (0, 0, 0), color_or_mat, shade_top, shade_bot, 0.0, None, smooth)


def add_hay_bale(center_g, size_g=(0.74, 0.38, 0.42), rot_y=0.0, rng=None):
    """Rectangular twine-tied hay bale with subtle straw wisps."""
    cx, cy, cz = center_g
    w, h, d = size_g
    vk.add_box(
        (w, h, d),
        (cx, cy, cz),
        "wheat_gold",
        rot_g=(0, rot_y, 0),
        bevel=0.032,
        bevel_seg=1,
        jitter=0.06,
        rng=rng,
    )
    rot_m = Matrix.Rotation(rot_y, 3, "Y")
    for sx in (-0.28 * w, 0.28 * w):
        p = rot_m @ Vector((sx, 0.0, 0.0))
        vk.add_box(
            (0.024, h + 0.012, d + 0.012),
            (cx + p.x, cy + p.y, cz + p.z),
            "bark",
            rot_g=(0, rot_y, 0),
            bevel=0.004,
            bevel_seg=1,
        )
    # Small 3D straw tufts on corners
    if rng is not None:
        for k in range(3):
            lx = rng.uniform(-0.36 * w, 0.36 * w)
            ly = rng.uniform(-0.15 * h, 0.35 * h)
            lz = (0.5 * d - 0.01) * (1 if k % 2 == 0 else -1)
            p = rot_m @ Vector((lx, ly, lz))
            vk.add_box(
                (0.08, 0.016, 0.018),
                (cx + p.x, cy + p.y, cz + p.z),
                "wheat_warm",
                rot_g=(rng.uniform(-0.2, 0.2), rot_y + rng.uniform(-0.4, 0.4), rng.uniform(-0.2, 0.2)),
                bevel=0.003,
                bevel_seg=1,
            )


def add_straw_roll(center_g, radius=0.31, length=0.68, rot_y=0.0, rng=None):
    """Horizontal bound cylindrical straw roll with end swirl core & twin twine bands."""
    cx, cy, cz = center_g
    # Cylinder oriented along local Z before yaw
    vk.add_cyl(
        radius,
        radius,
        length,
        (cx, cy, cz),
        "wheat_gold",
        seg=12,
        rot_g=(math.pi * 0.5, rot_y, 0.0),
        bevel_caps=0.032,
        jitter=0.05,
        rng=rng,
    )
    rot_m = Matrix.Rotation(rot_y, 3, "Y")
    # Darker straw spiral core at both ends + twine bands
    for side in (-1, 1):
        p_end = rot_m @ Vector((0, 0, side * (length * 0.5 + 0.004)))
        vk.add_cyl(
            radius * 0.45,
            radius * 0.45,
            0.012,
            (cx + p_end.x, cy + p_end.y, cz + p_end.z),
            "wheat_warm",
            seg=8,
            rot_g=(math.pi * 0.5, rot_y, 0.0),
            bevel_caps=0.003,
        )
        p_twine = rot_m @ Vector((0, 0, side * length * 0.28))
        vk.add_cyl(
            radius + 0.008,
            radius + 0.008,
            0.026,
            (cx + p_twine.x, cy + p_twine.y, cz + p_twine.z),
            "bark",
            seg=12,
            rot_g=(math.pi * 0.5, rot_y, 0.0),
            bevel_caps=0.004,
        )


def add_grain_sack(base_g, scale=1.0, rot_g=(0, 0, 0), color_hex="DFC99B", stripe_hex="C44D36"):
    """Plump stitched burlap grain/flour sack with gathered neck and rope tie."""
    bx, by, bz = base_g
    s = float(scale)
    profile = [
        (0.0, 0.14 * s),
        (0.06 * s, 0.21 * s),
        (0.20 * s, 0.22 * s),
        (0.34 * s, 0.16 * s),
        (0.41 * s, 0.075 * s),
        (0.49 * s, 0.115 * s),
    ]
    vk.add_lathe(profile, (bx, by, bz), color_hex, seg=12, scale_xz=(1.12, 0.90), rot_g=rot_g, jitter=0.03)
    rot_e = Matrix.Rotation(rot_g[1], 3, "Y") @ Matrix.Rotation(rot_g[0], 3, "X") @ Matrix.Rotation(rot_g[2], 3, "Z")
    neck_p = rot_e @ Vector((0, 0.405 * s, 0))
    vk.add_cyl(0.082 * s, 0.082 * s, 0.024 * s, (bx + neck_p.x, by + neck_p.y, bz + neck_p.z), "oak", seg=10, rot_g=rot_g, bevel_caps=0.005)
    # Decorative stripe belly band
    band_p = rot_e @ Vector((0, 0.18 * s, 0))
    vk.add_cyl(0.218 * s, 0.218 * s, 0.045 * s, (bx + band_p.x, by + band_p.y, bz + band_p.z), stripe_hex, seg=12, scale_xz=(1.12, 0.90), rot_g=rot_g, bevel_caps=0.004)


def add_ribbed_pumpkin(base_g, radius=0.14, height=0.13, color_hex="pumpkin_orange", seed=0):
    """Sculpted 3D ribbed pumpkin with curved stem."""
    bx, by, bz = base_g
    rng = random.Random(seed)
    bm = bmesh.new()
    segs = 16
    rings = 8
    verts_grid = []
    for ir in range(rings + 1):
        v = ir / rings
        phi = v * math.pi  # 0 (bot) to pi (top)
        row = []
        for iseg in range(segs):
            ang = 2.0 * math.pi * iseg / segs
            # 8 distinct pumpkin ribs
            lobe = 1.0 + 0.14 * abs(math.cos(4.0 * ang))
            # Flatten top & bottom slightly with dimple
            r_horiz = math.sin(phi) * radius * lobe
            y_val = (0.5 - 0.5 * math.cos(phi)) * height
            if ir == 0:
                y_val += 0.012 * height
            elif ir == rings:
                y_val -= 0.04 * height
            pt = vk.g2b(r_horiz * math.cos(ang), y_val, r_horiz * math.sin(ang))
            row.append(bm.verts.new(pt))
        verts_grid.append(row)

    for ir in range(rings):
        for iseg in range(segs):
            nseg = (iseg + 1) % segs
            bm.faces.new((verts_grid[ir][iseg], verts_grid[ir][nseg], verts_grid[ir + 1][nseg], verts_grid[ir + 1][iseg]))

    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-4)
    vk._new_obj("Pumpkin", bm, (bx, by, bz), (0, rng.uniform(0, 6.28), 0), color_hex, 1.08, 0.78, 0.0, None, True)
    # Curly stem
    stem_yaw = rng.uniform(0, 6.28)
    dx = math.cos(stem_yaw) * 0.025
    dz = math.sin(stem_yaw) * 0.025
    vk.add_tube_path(
        [
            (bx, by + height * 0.88, bz),
            (bx + dx * 0.5, by + height * 1.15, bz + dz * 0.5),
            (bx + dx * 1.3, by + height * 1.24, bz + dz * 1.3),
        ],
        [0.020 * (radius / 0.14), 0.015 * (radius / 0.14), 0.010 * (radius / 0.14)],
        "pine",
        seg=6,
    )


def add_pigment_barrel(base_g, scale=1.0, hoops_color="iron", open_top=False, fill_color=None):
    """Wooden stave barrel using pure Pigment colors (for models requiring only Pigment)."""
    bx, by, bz = base_g
    s = float(scale)
    vk.add_lathe(
        [(0.0, 0.25 * s), (0.18 * s, 0.30 * s), (0.36 * s, 0.32 * s), (0.54 * s, 0.30 * s), (0.68 * s, 0.26 * s)],
        (bx, by, bz),
        "oak",
        seg=14,
        smooth=True,
    )
    for hk in (0.11, 0.34, 0.57):
        r_h = 0.285 * s if hk != 0.34 else 0.324 * s
        vk.add_cyl(r_h, r_h, 0.038 * s, (bx, by + hk * s, bz), hoops_color, seg=14, bevel_caps=0.004)
    if not open_top:
        vk.add_cyl(0.245 * s, 0.245 * s, 0.028 * s, (bx, by + 0.675 * s, bz), "cedar", seg=14, bevel_caps=0.005)
    elif fill_color:
        vk.add_sphere((0.23 * s, 0.08 * s, 0.23 * s), (bx, by + 0.64 * s, bz), fill_color, seg=12, rings=6, noise=0.05)


# ---------------------------------------------------------------------------
# 1. hay.glb (~2.63 x 1.71 x 1.52 m, 3,500-8,000 tris, Pigment)
# ---------------------------------------------------------------------------
def build_hay():
    vk.clear_scene()
    rng = random.Random(20261)

    # Grounding straw-littered dirt pad (very thin, strictly inside footprint)
    vk.add_box((2.36, 0.03, 1.32), (-0.12, 0.005, 0.35), "soil_dry", bevel=0.014, bevel_seg=1)

    # Rustic timber rail fence along back (-Z = -0.34) & right side
    post_positions = [(-1.34, -0.34), (-0.52, -0.34), (0.30, -0.34), (1.10, -0.34), (1.10, 0.32), (1.10, 0.98)]
    for i, (px, pz) in enumerate(post_positions):
        ph = 1.54 if px <= 0.35 else 1.12
        vk.add_cyl(0.058, 0.052, ph, (px, ph * 0.5, pz), "cedar", seg=8, bevel_caps=0.008, jitter=0.04, rng=rng)
        # Small stone collar at post base
        vk.add_cyl(0.085, 0.072, 0.07, (px, 0.035, pz), "stone_mid", seg=7, bevel_caps=0.008, jitter=0.08, rng=rng)

    # Back fence horizontal rails
    for ry in (0.45, 0.88):
        vk.add_box((2.46, 0.065, 0.05), (-0.12, ry, -0.34), "oak", bevel=0.008, bevel_seg=1)
    # Right wing fence rails
    for ry in (0.45, 0.88):
        vk.add_box((0.05, 0.065, 1.34), (1.10, ry, 0.32), "oak", bevel=0.008, bevel_seg=1)

    # Lean-to hay shelter frame on left (-1.34 .. +0.30, Z = -0.34 .. +0.58)
    for px in (-1.34, 0.30):
        vk.add_cyl(0.058, 0.052, 1.24, (px, 0.62, 0.58), "cedar", seg=8, bevel_caps=0.008)
        # Side crossbeam + knee braces
        vk.add_box((0.07, 0.08, 0.98), (px, 1.30, 0.12), "oak", rot_g=(0.30, 0, 0), bevel=0.008, bevel_seg=1)
        vk.add_box((0.06, 0.06, 0.36), (px, 1.08, 0.42), "cedar", rot_g=(-0.65, 0, 0), bevel=0.006, bevel_seg=1)

    # Front header beam & back ridge beam
    vk.add_box((1.72, 0.08, 0.08), (-0.52, 1.18, 0.58), "oak", bevel=0.01, bevel_seg=1)
    vk.add_box((1.72, 0.08, 0.08), (-0.52, 1.48, -0.34), "oak", bevel=0.01, bevel_seg=1)

    # Sloped rustic shingle/plank lean-to roof (peaking ~1.69m)
    roof_pitch = 0.285
    vk.add_box((1.88, 0.055, 1.14), (-0.52, 1.41, 0.13), "cedar", rot_g=(roof_pitch, 0, 0), bevel=0.01, bevel_seg=1)
    roof_woods = ["oak", "honey_wood", "C88D4F", "A46838"]
    for r in range(4):
        z_off = -0.30 + r * 0.27
        y_off = 1.56 - r * 0.08
        for c in range(7):
            x_off = -1.30 + c * 0.26
            vk.add_box(
                (0.24, 0.032, 0.28),
                (x_off, y_off, z_off),
                rng.choice(roof_woods),
                rot_g=(roof_pitch - 0.03, 0, 0),
                bevel=0.006,
                bevel_seg=1,
                jitter=0.06,
                rng=rng,
            )

    # Stacked cylindrical straw rolls under shelter
    add_straw_roll((-0.92, 0.31, 0.08), radius=0.31, length=0.64, rot_y=0.08, rng=rng)
    add_straw_roll((-0.26, 0.31, 0.08), radius=0.31, length=0.64, rot_y=-0.06, rng=rng)
    add_straw_roll((-0.59, 0.80, 0.06), radius=0.29, length=0.60, rot_y=0.03, rng=rng)

    # Rectangular twine-tied hay bales stacked cleanly beside & in front
    add_hay_bale((0.46, 0.19, 0.08), (0.74, 0.38, 0.44), rot_y=0.14, rng=rng)
    add_hay_bale((0.42, 0.19, 0.62), (0.72, 0.38, 0.42), rot_y=-0.10, rng=rng)
    add_hay_bale((0.44, 0.56, 0.34), (0.68, 0.36, 0.42), rot_y=0.22, rng=rng)
    add_hay_bale((-0.42, 0.19, 0.72), (0.72, 0.38, 0.42), rot_y=0.06, rng=rng)

    # Plump stitched burlap grain sacks on front-left & front-right
    add_grain_sack((-1.08, 0.01, 0.76), scale=1.08, rot_g=(0, 0.35, 0.08))
    add_grain_sack((-0.82, 0.01, 0.90), scale=0.88, rot_g=(0.12, -0.4, -0.10), stripe_hex="pine")
    add_grain_sack((0.86, 0.01, 0.84), scale=0.96, rot_g=(0, -0.25, 0))

    # Wooden pitchfork leaning upright against front-right hay bale / post
    pf_base = (0.04, 0.02, 0.98)
    pf_top = (0.14, 1.38, 0.76)
    vk.add_tube_path([pf_base, pf_top], [0.019, 0.017], "honey_wood", seg=8)
    # Cross socket head & 3 curved tines
    head_p = (0.045, 0.24, 0.945)
    vk.add_box((0.22, 0.036, 0.036), head_p, "iron", rot_g=(0.15, 0.12, 0.0), bevel=0.005, bevel_seg=1)
    for tx in (-0.085, 0.0, 0.085):
        vk.add_tube_path(
            [
                (head_p[0] + tx, head_p[1], head_p[2]),
                (head_p[0] + tx, head_p[1] - 0.12, head_p[2] + 0.045),
                (head_p[0] + tx, 0.015, head_p[2] + 0.055),
            ],
            [0.010, 0.008, 0.004],
            "iron",
            seg=6,
        )

    # Woven straw sunhat hung on the front-right corner fence post (1.10, 1.02, 0.98)
    hat_pos = (1.13, 1.04, 1.04)
    hat_rot = (0.95, 0.35, -0.25)
    vk.add_lathe(
        [
            (0.0, 0.25),
            (0.018, 0.23),
            (0.036, 0.13),
            (0.095, 0.11),
            (0.135, 0.065),
            (0.148, 0.005),
        ],
        hat_pos,
        "wheat_gold",
        seg=16,
        rot_g=hat_rot,
        jitter=0.025,
        rng=rng,
    )
    # Terracotta ribbon band on hat crown
    rot_hat = vk.g2b_rot(hat_rot)
    band_off = Matrix.Rotation(hat_rot[1], 3, "Y") @ Matrix.Rotation(hat_rot[0], 3, "X") @ Vector((0, 0.052, 0))
    vk.add_cyl(0.125, 0.121, 0.026, (hat_pos[0] + band_off.x, hat_pos[1] + band_off.y, hat_pos[2] + band_off.z), "terracotta", seg=16, rot_g=hat_rot, bevel_caps=0.003)

    glb = os.path.join(OUT_DIR, "hay.glb")
    blend = os.path.join(SRC_DIR, "hay.blend")
    return vk.finalize_and_export("hay", glb, blend)


# ---------------------------------------------------------------------------
# 2. mill.glb (~3.57 x 5.60 x 3.66 m, 12,000-25,000 tris, Pigment/TownGlass/Lantern)
# CRITICAL CLEARANCE: all verts with r=hypot(x, y-2.99) > 0.26 and y >= 0.80 MUST have Z <= 1.38m!
# ---------------------------------------------------------------------------
def build_mill():
    vk.clear_scene()
    rng = random.Random(20262)

    # Tower center shifted slightly toward -Z so front wall & gallery stay strictly Z <= 1.36m
    cz = -0.18

    # 1. Sculpted polygonal stone-masonry foundation plinth (Y=0..0.44m -> r >= 2.55m > 2.15m)
    vk.add_cyl(1.66, 1.56, 0.42, (0.0, 0.21, cz), "stone_dark", seg=12, bevel_caps=0.022)
    vk.add_cyl(1.60, 1.58, 0.08, (0.0, 0.44, cz), "stone", seg=12, bevel_caps=0.015)

    # Individual dressed coping & plinth stones around 12-sided foundation
    for i in range(12):
        ang = 2.0 * math.pi * i / 12.0
        sx = math.sin(ang) * 1.60
        sz = cz + math.cos(ang) * 1.60
        col = ["stone", "stone_mid", "stone_dark"][i % 3]
        vk.add_box((0.76, 0.24, 0.22), (sx, 0.14, sz), col, rot_g=(0, ang, 0), bevel=0.024, bevel_seg=1, jitter=0.05, rng=rng)

    # Front stone stoop & 3 terraced stone steps reaching Z <= 1.81m (Y <= 0.48m, completely below blade sweep!)
    vk.add_box((1.38, 0.40, 0.56), (0.0, 0.20, 1.32), "stone_mid", bevel=0.022, bevel_seg=1)
    vk.add_box((1.24, 0.27, 0.34), (0.0, 0.135, 1.54), "stone", bevel=0.018, bevel_seg=1)
    vk.add_box((1.12, 0.14, 0.28), (0.0, 0.07, 1.69), "stone_mid", bevel=0.016, bevel_seg=1)
    # Low stone cheek curbs beside steps
    for s in (-1, 1):
        vk.add_box((0.18, 0.34, 0.62), (s * 0.64, 0.17, 1.48), "stone", bevel=0.018, bevel_seg=1)

    # 2. Coursed stone lower drum (Y=0.44..1.90m, maxZ = -0.18 + 1.38 = 1.20m)
    vk.add_cyl(1.38, 1.28, 1.46, (0.0, 1.17, cz), "stone", seg=12, bevel_caps=0.016)
    # Sculpted stone masonry courses & beveled quoins around drum (max r=1.42 -> maxZ <= 1.24m)
    for row in range(5):
        ry = 0.56 + row * 0.28
        rr = 1.39 - row * 0.022
        n_stones = 12
        for k in range(n_stones):
            ang = 2.0 * math.pi * (k + 0.5 * (row % 2)) / n_stones
            # Leave doorway gap on front (+Z) for bottom 4 rows
            if abs(math.sin(ang)) < 0.34 and math.cos(ang) > 0.80 and row < 4:
                continue
            bx = math.sin(ang) * rr
            bz = cz + math.cos(ang) * rr
            col = ["stone", "stone_mid", "stone_dark"][(row + k) % 3]
            vk.add_box((0.44, 0.22, 0.12), (bx, ry, bz), col, rot_g=(0, ang, 0), bevel=0.018, bevel_seg=1, jitter=0.05, rng=rng)

    # 3. Arched timber door on front +Z face (door face at Z <= 1.34m!)
    door_z = cz + 1.34  # 1.16m
    vk.add_box((0.92, 1.22, 0.14), (0.0, 1.03, door_z), "ivory", bevel=0.016, bevel_seg=1)  # Z_max = 1.23m
    # Arched stone/ivory voussoir cap (Y <= 1.78, Z <= 1.27m)
    for k in range(7):
        a = -math.pi * 0.42 + (math.pi * 0.84) * (k / 6.0)
        vx = math.sin(a) * 0.42
        vy = 1.50 + math.cos(a) * 0.24
        vk.add_box((0.15, 0.16, 0.16), (vx, vy, door_z + 0.02), "stone_mid" if k % 2 else "ivory", rot_g=(0, 0, -a), bevel=0.012, bevel_seg=1)
    # Recessed plank door & iron hardware (Z <= 1.27m)
    vk.add_box((0.72, 1.14, 0.07), (0.0, 0.99, door_z + 0.05), "cedar", bevel=0.01, bevel_seg=1)
    for px in (-0.24, -0.08, 0.08, 0.24):
        vk.add_box((0.13, 1.08, 0.025), (px, 0.99, door_z + 0.085), "oak", bevel=0.006, bevel_seg=1)
    # Upper arched/small TownGlass door window + cross muntin
    vk.add_box((0.36, 0.30, 0.03), (0.0, 1.32, door_z + 0.092), "TownGlass", bevel=0.004, bevel_seg=1)
    vk.add_box((0.03, 0.30, 0.026), (0.0, 1.32, door_z + 0.104), "ivory", bevel=0.004, bevel_seg=1)
    vk.add_box((0.36, 0.03, 0.026), (0.0, 1.32, door_z + 0.104), "ivory", bevel=0.004, bevel_seg=1)
    # Iron strap hinges & brass ring handle
    for hy in (0.72, 1.16):
        vk.add_box((0.46, 0.042, 0.02), (-0.12, hy, door_z + 0.096), "iron", bevel=0.004, bevel_seg=1)
    vk.add_sphere((0.035, 0.035, 0.035), (0.24, 0.96, door_z + 0.115), "brass", seg=10, rings=6)

    # Warm Lantern sconces flanking the doorway (Z_max <= 1.34m!)
    for s in (-1, 1):
        lx, ly, lz = s * 0.58, 1.46, door_z + 0.09  # lz = 1.25m, lantern radius 0.09m -> maxZ = 1.34m!
        vk.add_box((0.06, 0.08, 0.10), (lx, ly, lz - 0.04), "iron", bevel=0.006, bevel_seg=1)
        vk.add_lantern_fixture((lx, ly, lz + 0.01), scale=0.72, hanging=False)

    # 4. Recessed mullioned TownGlass windows on lower drum (front-left, front-right, sides & back)
    for ang_deg in (-50, 50, -110, 110, 180):
        ang = math.radians(ang_deg)
        wx = math.sin(ang) * 1.30
        wz = cz + math.cos(ang) * 1.30
        # Orientation outward normal at ang
        rot_y = Matrix.Rotation(ang, 3, "Y")
        def wplace(lx, ly, lz_off):
            v = rot_y @ Vector((lx, ly, lz_off))
            return (wx + v.x, 1.22 + v.y, wz + v.z)
        # Window frame, TownGlass pane, thin mullions, sill, lintel
        vk.add_box((0.50, 0.62, 0.08), wplace(0, 0, 0.0), "ivory", rot_g=(0, ang, 0), bevel=0.01, bevel_seg=1)
        vk.add_box((0.38, 0.50, 0.03), wplace(0, 0, 0.042), "TownGlass", rot_g=(0, ang, 0), bevel=0.004, bevel_seg=1)
        vk.add_box((0.028, 0.50, 0.026), wplace(0, 0, 0.055), "ivory", rot_g=(0, ang, 0), bevel=0.004, bevel_seg=1)
        vk.add_box((0.38, 0.028, 0.026), wplace(0, 0, 0.055), "ivory", rot_g=(0, ang, 0), bevel=0.004, bevel_seg=1)
        vk.add_box((0.58, 0.065, 0.14), wplace(0, -0.33, 0.03), "stone_mid", rot_g=(0, ang, 0), bevel=0.01, bevel_seg=1)
        vk.add_box((0.54, 0.058, 0.11), wplace(0, 0.33, 0.02), "ivory", rot_g=(0, ang, 0), bevel=0.008, bevel_seg=1)

    # 5. Wrap-around wooden gallery/balcony at Y=1.92m (recessed cleanly behind Z <= 1.35m!)
    bal_cz = -0.22
    # Balcony deck: scale_xz=(1.12, 1.0), radius=1.55 -> maxX=±1.736, maxZ = -0.22 + 1.55 = 1.33m <= 1.36m!
    vk.add_cyl(1.55, 1.55, 0.09, (0.0, 1.92, bal_cz), "oak", seg=16, scale_xz=(1.12, 1.0), bevel_caps=0.012)
    vk.add_cyl(1.58, 1.58, 0.055, (0.0, 1.87, bal_cz), "cedar", seg=16, scale_xz=(1.12, 1.0), bevel_caps=0.008)
    # 12 Carved timber corbels under the gallery deck
    for i in range(12):
        ang = 2.0 * math.pi * i / 12.0
        cx_c = math.sin(ang) * 1.36 * 1.12
        cz_c = bal_cz + math.cos(ang) * 1.36
        vk.add_box((0.085, 0.24, 0.26), (cx_c, 1.74, cz_c), "cedar", rot_g=(0.35, ang, 0), bevel=0.008, bevel_seg=1)
    # Turned balusters & top handrail (Y=1.96..2.42m, maxZ <= 1.33m!)
    n_bal = 20
    rail_pts = []
    for i in range(n_bal):
        ang = 2.0 * math.pi * i / n_bal
        bx = math.sin(ang) * 1.48 * 1.12
        bz = bal_cz + math.cos(ang) * 1.48
        rail_pts.append((bx, 2.38, bz))
        if i % 5 == 0:
            # Sturdier corner/newel posts with acorn cap
            vk.add_box((0.075, 0.48, 0.075), (bx, 2.20, bz), "cedar", rot_g=(0, ang, 0), bevel=0.008, bevel_seg=1)
            vk.add_sphere((0.052, 0.062, 0.052), (bx, 2.47, bz), "oak", seg=8, rings=5)
        else:
            vk.add_lathe(
                [(0.0, 0.032), (0.08, 0.024), (0.20, 0.038), (0.34, 0.022), (0.42, 0.030)],
                (bx, 1.96, bz),
                "honey_wood",
                seg=8,
            )
    # Continuous curved wooden handrail ring (closed loop)
    for i in range(n_bal):
        p0 = rail_pts[i]
        p1 = rail_pts[(i + 1) % n_bal]
        vk.add_tube_path([p0, p1], 0.042, "cedar", seg=8, cap_ends=False)

    # 6. Warm ivory-stucco tapered upper tower (Y=1.90..3.68m, maxZ = -0.18 + 1.18 = 1.00m)
    vk.add_cyl(1.18, 0.98, 1.80, (0.0, 2.80, cz), "ivory", seg=12, bevel_caps=0.014)
    # Half-timbered vertical & ring beams around upper tower
    for i in range(8):
        ang = 2.0 * math.pi * (i + 0.5) / 8.0
        tx = math.sin(ang) * 1.09
        tz = cz + math.cos(ang) * 1.09
        vk.add_box((0.085, 1.76, 0.08), (tx, 2.80, tz), "cedar", rot_g=(0.10, ang, 0), bevel=0.008, bevel_seg=1)
    vk.add_cyl(1.14, 1.14, 0.075, (0.0, 2.62, cz), "cedar", seg=12, bevel_caps=0.008)
    vk.add_cyl(1.06, 1.12, 0.10, (0.0, 3.66, cz), "oak", seg=12, bevel_caps=0.01)

    # Upper tower TownGlass windows on front-left (-58 deg), front-right (+58 deg), and back (180 deg)
    for ang_deg in (-58, 58, 180):
        ang = math.radians(ang_deg)
        wx = math.sin(ang) * 1.06
        wz = cz + math.cos(ang) * 1.06
        rot_y = Matrix.Rotation(ang, 3, "Y")
        def uwplace(lx, ly, lz_off):
            v = rot_y @ Vector((lx, ly, lz_off))
            return (wx + v.x, 3.02 + v.y, wz + v.z)
        vk.add_box((0.40, 0.52, 0.07), uwplace(0, 0, 0.0), "oak", rot_g=(0.08, ang, 0), bevel=0.008, bevel_seg=1)
        vk.add_box((0.30, 0.42, 0.03), uwplace(0, 0, 0.038), "TownGlass", rot_g=(0.08, ang, 0), bevel=0.004, bevel_seg=1)
        vk.add_box((0.025, 0.42, 0.024), uwplace(0, 0, 0.05), "ivory", rot_g=(0.08, ang, 0), bevel=0.004, bevel_seg=1)
        vk.add_box((0.30, 0.025, 0.024), uwplace(0, 0, 0.05), "ivory", rot_g=(0.08, ang, 0), bevel=0.004, bevel_seg=1)

    # 7. Timber windshaft housing projecting cleanly to (0, 2.99, 1.50) to receive blade hub!
    # Outer dormer collar kept strictly behind Z <= 1.32m (outside r <= 0.25m)
    vk.add_box((0.42, 0.44, 0.50), (0.0, 2.99, 1.06), "cedar", bevel=0.015, bevel_seg=1)  # Z_max = 1.31m
    vk.add_gable_prism((0.0, 3.19, 1.06), 0.48, 0.52, 0.16, "terracotta")  # Z_max = 1.32m
    # Central shaft boss strictly within r <= 0.23m around (0, 2.99), projecting out to Z = 1.50m
    vk.add_cyl(0.22, 0.20, 0.36, (0.0, 2.99, 1.24), "oak", seg=12, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.01)  # Z to 1.42
    vk.add_cyl(0.225, 0.225, 0.06, (0.0, 2.99, 1.41), "copper", seg=12, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.006)  # Z to 1.44
    vk.add_cyl(0.12, 0.12, 0.16, (0.0, 2.99, 1.42), "iron", seg=12, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.006)  # Z to 1.50

    # 8. Conical tiered terracotta roof (Y=3.68..5.10m, centered at cz=-0.18, r_max=1.50 -> maxZ=1.32m <= 1.36m!)
    n_tiers = 6
    y0, y1 = 3.68, 5.08
    r0, r1 = 1.50, 0.16
    # Solid inner roof cone
    vk.add_cyl(1.42, 0.14, y1 - y0, (0.0, (y0 + y1) * 0.5, cz), "terracotta_dark", seg=12, bevel_caps=0.01)
    # 6 overlapping sculpted 3D conical tile tiers
    for t in range(n_tiers):
        u0 = t / n_tiers
        u1 = (t + 1.08) / n_tiers
        ty0 = y0 + (y1 - y0) * u0
        ty1 = min(y1, y0 + (y1 - y0) * u1)
        tr_bot = r0 * (1.0 - u0 * 0.88)
        tr_top = r0 * (1.0 - min(0.95, u1 * 0.88))
        col = ["terracotta", "terracotta_light", "terracotta"][t % 3]
        vk.add_cyl(tr_bot, tr_top, ty1 - ty0, (0.0, (ty0 + ty1) * 0.5, cz), col, seg=12, bevel_caps=0.012, jitter=0.04, rng=rng)
    # 12 Sculpted hip-ridge tile ribs tapering up the cone
    cone_ang = math.atan2(r0 - r1, y1 - y0)
    slope_len = math.hypot(r0 - r1, y1 - y0)
    for k in range(12):
        ang = 2.0 * math.pi * k / 12.0
        mx = math.sin(ang) * ((r0 + r1) * 0.5)
        mz = cz + math.cos(ang) * ((r0 + r1) * 0.5)
        vk.add_box(
            (0.068, slope_len, 0.068),
            (mx, (y0 + y1) * 0.5 + 0.02, mz),
            "terracotta_dark" if k % 2 else "terracotta_light",
            rot_g=(-cone_ang, ang, 0),
            bevel=0.012,
            bevel_seg=1,
        )
    # Exposed cedar rafter tails under eave (r=1.38 -> maxZ=1.20m)
    for k in range(12):
        ang = 2.0 * math.pi * (k + 0.5) / 12.0
        rx = math.sin(ang) * 1.32
        rz = cz + math.cos(ang) * 1.32
        vk.add_box((0.07, 0.075, 0.24), (rx, 3.65, rz), "cedar", rot_g=(0.35, ang, 0), bevel=0.008, bevel_seg=1)

    # 9. Golden weathervane / star finial (Y = 5.05 .. 5.60m at cz=-0.18)
    vk.add_lathe(
        [(0.0, 0.22), (0.06, 0.16), (0.14, 0.07), (0.34, 0.032), (0.44, 0.018)],
        (0.0, 5.06, cz),
        "brass",
        seg=12,
    )
    vk.add_box((0.36, 0.022, 0.022), (0.0, 5.34, cz), "brass", bevel=0.004, bevel_seg=1)
    vk.add_box((0.022, 0.022, 0.36), (0.0, 5.34, cz), "brass", bevel=0.004, bevel_seg=1)
    vk.add_star_3d((0.0, 5.51, cz), outer_r=0.11, inner_r=0.052, depth=0.045, points=5, color_or_mat="brass")

    # 10. Plump flour sacks & grain barrel nestled beside lower stone base (Y <= 0.78m, below blade sweep!)
    vk.add_barrel((1.22, 0.0, 1.18), scale=0.96, hay=False, open_top=True)
    # Golden wheat fill inside open barrel (Y <= 0.68m)
    vk.add_sphere((0.24, 0.09, 0.24), (1.22, 0.64, 1.18), "wheat_gold", seg=12, rings=6, noise=0.06)
    add_grain_sack((1.06, 0.0, 1.56), scale=0.88, rot_g=(0, -0.35, 0), stripe_hex="terracotta")
    add_grain_sack((-1.10, 0.0, 1.38), scale=0.94, rot_g=(0, 0.42, 0.06), stripe_hex="sea_teal")
    add_grain_sack((-0.82, 0.0, 1.62), scale=0.78, rot_g=(0.08, -0.15, -0.06), stripe_hex="terracotta")

    glb = os.path.join(OUT_DIR, "mill.glb")
    blend = os.path.join(SRC_DIR, "mill.blend")
    return vk.finalize_and_export("mill", glb, blend)


# ---------------------------------------------------------------------------
# 3. blades.glb (~4.14 x 4.14 x 0.54 m, 2,000-5,000 tris, hub at (0,0,0), Z in [-0.11, +0.40])
# ---------------------------------------------------------------------------
def build_blades():
    vk.clear_scene()

    # 1. Octagonal timber hub & AgedCopper bands (Z in [-0.11, +0.22])
    vk.add_cyl(0.245, 0.235, 0.32, (0.0, 0.0, 0.05), "cedar", seg=8, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.015)
    # AgedCopper compression bands
    for hz in (-0.02, 0.14):
        vk.add_cyl(0.252, 0.252, 0.048, (0.0, 0.0, hz), "AgedCopper", seg=8, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.005)
    # Protruding StarBrass boss finial on +Z (Z in [+0.20, +0.40])
    vk.add_lathe(
        [(0.0, 0.17), (0.04, 0.18), (0.10, 0.11), (0.15, 0.055), (0.175, 0.025)],
        (0.0, 0.0, 0.205),
        "StarBrass",
        seg=12,
        rot_g=(math.pi * 0.5, 0, 0),
    )
    vk.add_star_3d((0.0, 0.0, 0.375), outer_r=0.078, inner_r=0.036, depth=0.046, points=5, color_or_mat="StarBrass")

    # 2. 4 symmetrical tapered cedar spars + mortised oak lattice frames + billowed 3D canvas sails
    # Spars aligned along +X, +Y, -X, -Y so bounds span ~[-2.07, +2.07] in X and Y
    for arm_idx in range(4):
        ang = arm_idx * (math.pi * 0.5)
        ca, sa = math.cos(ang), math.sin(ang)

        def to_arm(r_dist, lat, z_val):
            return (r_dist * ca - lat * sa, r_dist * sa + lat * ca, z_val)

        # Tapered cedar main spar (r = 0.18 .. 2.06m, Z centered at +0.05m)
        # Build tapered beam directly with bmesh along arm direction
        bm = bmesh.new()
        r0, r1 = 0.18, 2.065
        w0, w1 = 0.058, 0.034
        t0, t1 = 0.078, 0.044
        z_c = 0.055
        pts0 = [
            vk.g2b(*to_arm(r0, -w0 * 0.5, z_c - t0 * 0.5)),
            vk.g2b(*to_arm(r0, w0 * 0.5, z_c - t0 * 0.5)),
            vk.g2b(*to_arm(r0, w0 * 0.5, z_c + t0 * 0.5)),
            vk.g2b(*to_arm(r0, -w0 * 0.5, z_c + t0 * 0.5)),
        ]
        pts1 = [
            vk.g2b(*to_arm(r1, -w1 * 0.5, z_c - t1 * 0.5)),
            vk.g2b(*to_arm(r1, w1 * 0.5, z_c - t1 * 0.5)),
            vk.g2b(*to_arm(r1, w1 * 0.5, z_c + t1 * 0.5)),
            vk.g2b(*to_arm(r1, -w1 * 0.5, z_c + t1 * 0.5)),
        ]
        v0 = [bm.verts.new(p) for p in pts0]
        v1 = [bm.verts.new(p) for p in pts1]
        bm.faces.new((v0[3], v0[2], v0[1], v0[0]))
        bm.faces.new((v1[0], v1[1], v1[2], v1[3]))
        for i in range(4):
            ni = (i + 1) % 4
            bm.faces.new((v0[i], v0[ni], v1[ni], v1[i]))
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.006, segments=1, affect="EDGES", clamp_overlap=True)
        vk._new_obj("Spar", bm, (0, 0, 0), (0, 0, 0), "cedar", 1.06, 0.80, 0.0, None, True)

        # Copper root collar on spar
        vk.add_cyl(0.068, 0.065, 0.06, to_arm(0.32, 0.0, z_c), "AgedCopper", seg=8, rot_g=(0, 0, ang - math.pi * 0.5), bevel_caps=0.004)

        # Mortised oak sail lattice frame (on trailing side lat in [0.02, 0.42], r in [0.54, 2.00])
        # Subtle aerodynamic sail twist: z_off tilts slightly along lat
        def sail_z(r_dist, lat):
            twist = 0.14 * (1.0 - 0.35 * ((r_dist - 0.54) / 1.46))
            return z_c + 0.015 - lat * twist

        # Outer & inner longitudinal oak rails (proud enough to read clearly from front & back)
        for lat_rail in (0.04, 0.41):
            p_start = to_arm(0.38, lat_rail, sail_z(0.38, lat_rail) + 0.01)
            p_end = to_arm(2.00, lat_rail, sail_z(2.00, lat_rail) + 0.01)
            vk.add_tube_path([p_start, p_end], 0.015, "oak", seg=6)

        # Exposed inner lattice rungs (r = 0.38..0.52) + 7 mortised oak crossbars across sail frame
        for rb in (0.38, 0.48):
            p_l = to_arm(rb, -0.02, sail_z(rb, -0.02) + 0.01)
            p_r = to_arm(rb, 0.42, sail_z(rb, 0.42) + 0.01)
            vk.add_tube_path([p_l, p_r], 0.013, "oak", seg=6)

        n_bars = 7
        for b in range(n_bars):
            rb = 0.56 + (2.00 - 0.56) * (b / (n_bars - 1))
            p_l = to_arm(rb, -0.02, sail_z(rb, -0.02) + 0.022)
            p_r = to_arm(rb, 0.42, sail_z(rb, 0.42) + 0.022)
            vk.add_tube_path([p_l, p_r], 0.012, "oak", seg=6)

        # Gently billowed 3D warm-ivory canvas sail (r in [0.56, 1.72], lat in [0.04, 0.40])
        def canvas_pt(u, v, r_lo=0.56, r_hi=1.72):
            rr = r_lo + (r_hi - r_lo) * u
            lat = 0.04 + 0.36 * v
            billow = 0.036 * math.sin(v * math.pi) * (0.45 + 0.55 * math.sin(u * math.pi))
            return to_arm(rr, lat, sail_z(rr, lat) + 0.006 + billow)

        add_closed_cloth_patch(7, 4, lambda u, v: canvas_pt(u, v, 0.56, 1.72), 0.016, "ivory", 1.08, 0.84, smooth=True)
        # Terracotta accent end-band (r in [1.71, 1.98])
        add_closed_cloth_patch(3, 4, lambda u, v: canvas_pt(u, v, 1.71, 1.98), 0.017, "terracotta", 1.08, 0.82, smooth=True)

        # Rope ties binding sail edges to oak crossbars
        for b in (0, 2, 4, 6):
            rb = 0.56 + (1.96 - 0.56) * (b / 6.0)
            vk.add_cyl(0.018, 0.018, 0.024, to_arm(rb, 0.04, sail_z(rb, 0.04) + 0.008), "bark", seg=6, rot_g=(0, 0, ang), bevel_caps=0.003)

    glb = os.path.join(OUT_DIR, "blades.glb")
    blend = os.path.join(SRC_DIR, "blades.blend")
    return vk.finalize_and_export("blades", glb, blend)


# ---------------------------------------------------------------------------
# 4. lumber.glb (~2.85 x 1.76 x 2.98 m, 4,000-9,000 tris, Pigment)
# ---------------------------------------------------------------------------
def build_lumber():
    vk.clear_scene()
    rng = random.Random(20264)

    # Subtle compacted timber-yard earth base
    vk.add_box((2.68, 0.03, 2.74), (-0.06, -0.015, -0.22), "soil_dry", bevel=0.015, bevel_seg=1)

    # 1. Rough timber frame & terracotta-red canvas lean-to work canopy (back-left: X in [-1.38, 0.86], Z in [-1.62, 0.22])
    post_coords = [
        (-1.34, -1.56, 1.60),
        (0.82, -1.56, 1.60),
        (-1.34, 0.16, 1.24),
        (0.82, 0.16, 1.24),
    ]
    for px, pz, ph in post_coords:
        vk.add_cyl(0.062, 0.054, ph, (px, ph * 0.5 - 0.02, pz), "bark", seg=8, bevel_caps=0.008, jitter=0.04, rng=rng)
        vk.add_cyl(0.09, 0.075, 0.08, (px, 0.02, pz), "stone_mid", seg=7, bevel_caps=0.008)

    # Top beams & rafters
    vk.add_box((2.32, 0.085, 0.085), (-0.26, 1.56, -1.56), "cedar", bevel=0.01, bevel_seg=1)
    vk.add_box((2.32, 0.085, 0.085), (-0.26, 1.20, 0.16), "cedar", bevel=0.01, bevel_seg=1)
    for rx in (-1.34, -0.62, 0.10, 0.82):
        vk.add_box((0.075, 0.08, 1.98), (rx, 1.40, -0.70), "oak", rot_g=(0.205, 0, 0), bevel=0.008, bevel_seg=1)
        # Knee braces
        vk.add_box((0.055, 0.055, 0.42), (rx, 1.06, 0.02), "cedar", rot_g=(-0.72, 0, 0), bevel=0.006, bevel_seg=1)

    # Volumetric 3D terracotta-red canvas canopy with gentle sag & overhanging valance
    def canopy_pt(u, v):
        x = -1.46 + 2.40 * u
        z = -1.68 + 1.96 * v
        y_base = 1.66 - 0.39 * v
        sag = -0.045 * math.sin(min(1.0, (u * 3.0) % 1.0) * math.pi) * math.sin(v * math.pi)
        # Front overhanging drop lip
        if v > 0.90:
            y_base -= (v - 0.90) * 0.65
        return (x, y_base + sag, z)

    add_closed_cloth_patch(10, 8, canopy_pt, 0.026, "terracotta", 1.08, 0.80, smooth=True)
    # Terracotta-dark trim border strip, sewn seam ribs across canopy & corner tie ropes
    vk.add_box((2.42, 0.09, 0.028), (-0.26, 1.20, 0.27), "terracotta_dark", bevel=0.006, bevel_seg=1)
    vk.add_box((2.42, 0.05, 0.04), (-0.26, 1.66, -1.66), "terracotta_dark", bevel=0.006, bevel_seg=1)
    for rx in (-0.98, -0.26, 0.46):
        vk.add_box((0.036, 0.024, 1.94), (rx, 1.47, -0.70), "terracotta_dark", rot_g=(0.20, 0, 0), bevel=0.005, bevel_seg=1)
    for px, pz, ph in post_coords:
        vk.add_cyl(0.072, 0.072, 0.04, (px, ph - 0.08, pz), "ivory", seg=8, bevel_caps=0.004)

    # 2. Neatly stacked beveled planks with timber spacers under canopy (X in [-1.18, -0.05], Z in [-1.35, -0.25])
    vk.add_box((0.96, 0.07, 0.10), (-0.62, 0.035, -1.10), "bark", bevel=0.008, bevel_seg=1)
    vk.add_box((0.96, 0.07, 0.10), (-0.62, 0.035, -0.45), "bark", bevel=0.008, bevel_seg=1)
    for tier in range(5):
        py = 0.10 + tier * 0.085
        for c in range(4 - (tier // 3)):
            px = -0.96 + c * 0.23 + (tier % 2) * 0.04
            col = ["honey_wood", "oak", "cream"][(tier + c) % 3]
            vk.add_box((0.20, 0.052, 1.18), (px, py, -0.78), col, bevel=0.007, bevel_seg=1, jitter=0.05, rng=rng)
        if tier < 4:
            for sz in (-1.12, -0.46):
                vk.add_box((0.88, 0.032, 0.045), (-0.62, py + 0.042, sz), "cedar", bevel=0.004, bevel_seg=1)

    # 3. Barked round logs pyramid stack on right under canopy (X in [0.12, 0.85], Z in [-1.40, -0.25])
    for side_x in (0.14, 0.84):
        for sz in (-1.18, -0.45):
            vk.add_cyl(0.036, 0.032, 0.42, (side_x, 0.20, sz), "cedar", seg=7, bevel_caps=0.005)
    log_centers = [
        (0.28, 0.10, -0.82), (0.50, 0.10, -0.82), (0.72, 0.10, -0.82),
        (0.39, 0.28, -0.82), (0.61, 0.28, -0.82),
        (0.50, 0.46, -0.82),
    ]
    for idx, (lx, ly, lz) in enumerate(log_centers):
        vk.add_cyl(0.105, 0.10, 1.18, (lx, ly, lz), "bark", seg=10, rot_g=(math.pi * 0.5, rng.uniform(-0.03, 0.03), 0), bevel_caps=0.012, jitter=0.04, rng=rng)
        # Pale cut wood end grain discs
        for end_z in (-0.592, 0.592):
            vk.add_cyl(0.088, 0.088, 0.014, (lx, ly, lz + end_z), "cream", seg=10, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.003)

    # 4. Carpenter's sawhorse with fresh plank & hand saw (front-left: X=-0.56, Z=+0.78)
    sh_x, sh_z = -0.56, 0.78
    vk.add_box((1.04, 0.075, 0.085), (sh_x, 0.58, sh_z), "oak", rot_g=(0, 0.12, 0), bevel=0.009, bevel_seg=1)
    for lx in (-0.40, 0.40):
        for s_z in (-1, 1):
            vk.add_box((0.055, 0.62, 0.055), (sh_x + lx, 0.29, sh_z + s_z * 0.14), "cedar", rot_g=(s_z * 0.24, 0.12, 0), bevel=0.006, bevel_seg=1)
    # Work plank resting on sawhorse + crisp carpenter's hand saw
    vk.add_box((1.34, 0.045, 0.24), (sh_x + 0.08, 0.64, sh_z + 0.02), "honey_wood", rot_g=(0, 0.16, 0), bevel=0.007, bevel_seg=1)
    vk.add_box((0.48, 0.010, 0.098), (sh_x + 0.18, 0.668, sh_z + 0.04), "8E98A4", rot_g=(0, 0.42, 0), bevel=0.002, bevel_seg=1)
    vk.add_box((0.12, 0.028, 0.115), (sh_x + 0.42, 0.678, sh_z - 0.07), "cedar", rot_g=(0, 0.42, 0), bevel=0.006, bevel_seg=1)

    # 5. Oak supply barrel (right side: X=+1.05, Z=+0.52)
    add_pigment_barrel((1.06, 0.0, 0.52), scale=0.98, hoops_color="iron", open_top=False)

    # 6. Crate of spare terracotta shingles & tools (front-right: X=+0.56, Z=+0.95)
    cr_x, cr_z = 0.56, 0.95
    vk.add_box((0.68, 0.035, 0.52), (cr_x, 0.018, cr_z), "oak", rot_g=(0, -0.18, 0), bevel=0.006, bevel_seg=1)
    rot_cr = Matrix.Rotation(-0.18, 3, "Y")
    for sx in (-0.31, 0.31):
        for sz in (-0.23, 0.23):
            p = rot_cr @ Vector((sx, 0.19, sz))
            vk.add_box((0.045, 0.36, 0.045), (cr_x + p.x, p.y, cr_z + p.z), "cedar", rot_g=(0, -0.18, 0), bevel=0.005, bevel_seg=1)
    for sy in (0.10, 0.22, 0.33):
        for sz in (-0.24, 0.24):
            p = rot_cr @ Vector((0, sy, sz))
            vk.add_box((0.68, 0.065, 0.022), (cr_x + p.x, p.y, cr_z + p.z), "honey_wood", rot_g=(0, -0.18, 0), bevel=0.004, bevel_seg=1)
        for sx in (-0.32, 0.32):
            p = rot_cr @ Vector((sx, sy, 0))
            vk.add_box((0.022, 0.065, 0.50), (cr_x + p.x, p.y, cr_z + p.z), "honey_wood", rot_g=(0, -0.18, 0), bevel=0.004, bevel_seg=1)
    # Spare terracotta shingles stacked in crate
    for k in range(6):
        p = rot_cr @ Vector((-0.18 + k * 0.065, 0.23, 0.0))
        vk.add_box(
            (0.035, 0.32, 0.36),
            (cr_x + p.x, p.y, cr_z + p.z),
            "terracotta" if k % 2 == 0 else "terracotta_light",
            rot_g=(0, -0.18, -0.24),
            bevel=0.005,
            bevel_seg=1,
        )
    # Carpenter's mallet leaning on crate
    vk.add_tube_path([(cr_x - 0.42, 0.02, cr_z + 0.22), (cr_x - 0.30, 0.42, cr_z + 0.14)], 0.018, "honey_wood", seg=7)
    vk.add_cyl(0.048, 0.048, 0.13, (cr_x - 0.30, 0.42, cr_z + 0.14), "cedar", seg=8, rot_g=(0.3, 0.2, 1.2), bevel_caps=0.008)

    glb = os.path.join(OUT_DIR, "lumber.glb")
    blend = os.path.join(SRC_DIR, "lumber.blend")
    return vk.finalize_and_export("lumber", glb, blend)


# ---------------------------------------------------------------------------
# 5. barn.glb (~3.28 x 3.73 x 3.62 m, 10,000-22,000 tris, Pigment/TownGlass + WroughtIron)
# ---------------------------------------------------------------------------
def build_barn():
    vk.clear_scene()
    rng = random.Random(20265)

    cz = -0.06
    bw, bd = 2.74, 2.94
    wall_h = 2.02

    # 1. Dressed stone foundation curb (Y=0..0.32m)
    vk.add_box((bw + 0.14, 0.30, bd + 0.14), (0.0, 0.15, cz), "stone_dark", bevel=0.018, bevel_seg=1)
    vk.add_box((bw + 0.18, 0.06, bd + 0.18), (0.0, 0.31, cz), "stone", bevel=0.012, bevel_seg=1)
    # Dressed stone perimeter blocks on sides & back
    for i in range(6):
        px = -bw * 0.42 + (bw * 0.84) * (i / 5.0)
        vk.add_box((0.40, 0.24, 0.06), (px, 0.15, cz - bd * 0.5 - 0.07), ["stone", "stone_mid"][i % 2], bevel=0.014, bevel_seg=1)
    for i in range(7):
        pz = cz - bd * 0.44 + (bd * 0.88) * (i / 6.0)
        for s in (-1, 1):
            vk.add_box((0.06, 0.24, 0.38), (s * (bw * 0.5 + 0.07), 0.15, pz), ["stone", "stone_mid"][(i + s) % 2], bevel=0.014, bevel_seg=1)
    # Front stone threshold apron
    vk.add_box((1.44, 0.08, 0.34), (0.0, 0.04, cz + bd * 0.5 + 0.14), "stone", bevel=0.014, bevel_seg=1)

    # 2. Terracotta-red vertical board-and-batten timber siding (Y=0.32..2.12m)
    vk.add_box((bw, wall_h - 0.28, bd), (0.0, 1.22, cz), "terracotta_dark", bevel=0.012, bevel_seg=1)
    # Raised vertical boards & battens on front, back, left, right
    for ix in range(11):
        bx = -bw * 0.46 + (bw * 0.92) * (ix / 10.0)
        # Back wall battens
        vk.add_box((0.07, wall_h - 0.34, 0.04), (bx, 1.22, cz - bd * 0.5 - 0.01), "terracotta" if ix % 2 else "terracotta_light", bevel=0.006, bevel_seg=1, jitter=0.04, rng=rng)
        # Front wall outer side battens (skip center double doorway)
        if abs(bx) > 0.72:
            vk.add_box((0.07, wall_h - 0.34, 0.04), (bx, 1.22, cz + bd * 0.5 + 0.01), "terracotta" if ix % 2 else "terracotta_light", bevel=0.006, bevel_seg=1, jitter=0.04, rng=rng)
    for iz in range(13):
        bz = cz - bd * 0.45 + (bd * 0.90) * (iz / 12.0)
        for s in (-1, 1):
            vk.add_box((0.04, wall_h - 0.34, 0.07), (s * (bw * 0.5 + 0.01), 1.22, bz), "terracotta" if iz % 2 else "terracotta_light", bevel=0.006, bevel_seg=1, jitter=0.04, rng=rng)

    # Crisp ivory corner pilasters & belt rail
    for sx in (-1, 1):
        for sz in (-1, 1):
            vk.add_box((0.16, wall_h - 0.24, 0.16), (sx * (bw * 0.5 - 0.02), 1.22, cz + sz * (bd * 0.5 - 0.02)), "ivory", bevel=0.012, bevel_seg=1)
    vk.add_box((bw + 0.12, 0.09, bd + 0.12), (0.0, 2.10, cz), "ivory", bevel=0.012, bevel_seg=1)

    # 3. Recessed double barn doors with bold ivory X-braces & WroughtIron strap hinges + latch
    front_z = cz + bd * 0.5
    door_w, door_h = 1.28, 1.56
    # Outer ivory jambs & lintel
    vk.add_box((door_w + 0.22, door_h + 0.12, 0.12), (0.0, 0.32 + door_h * 0.5, front_z + 0.01), "ivory", bevel=0.014, bevel_seg=1)
    for side in (-1, 1):
        lx = side * (door_w * 0.25 + 0.005)
        lw = door_w * 0.485
        # Recessed terracotta door leaf
        vk.add_box((lw, door_h - 0.04, 0.06), (lx, 0.32 + door_h * 0.5 - 0.01, front_z + 0.055), "terracotta", bevel=0.008, bevel_seg=1)
        # Ivory perimeter rails & stiles
        vk.add_box((lw, 0.085, 0.032), (lx, 0.32 + 0.05, front_z + 0.085), "ivory", bevel=0.006, bevel_seg=1)
        vk.add_box((lw, 0.085, 0.032), (lx, 0.32 + door_h - 0.06, front_z + 0.085), "ivory", bevel=0.006, bevel_seg=1)
        vk.add_box((0.08, door_h - 0.04, 0.032), (lx - lw * 0.43, 0.32 + door_h * 0.5 - 0.01, front_z + 0.085), "ivory", bevel=0.006, bevel_seg=1)
        vk.add_box((0.08, door_h - 0.04, 0.032), (lx + lw * 0.43, 0.32 + door_h * 0.5 - 0.01, front_z + 0.085), "ivory", bevel=0.006, bevel_seg=1)
        # Bold ivory X-braces
        diag_len = math.hypot(lw * 0.78, door_h * 0.84)
        diag_ang = math.atan2(lw * 0.78, door_h * 0.84)
        for sign in (-1, 1):
            vk.add_box((0.068, diag_len, 0.024), (lx, 0.32 + door_h * 0.5 - 0.01, front_z + 0.082), "ivory", rot_g=(0, 0, sign * diag_ang), bevel=0.005, bevel_seg=1)
        # WroughtIron strap hinges (top & bottom)
        for hy in (0.58, 1.56):
            vk.add_box((0.36, 0.055, 0.022), (side * (door_w * 0.5 - 0.19), hy, front_z + 0.104), "WroughtIron", bevel=0.004, bevel_seg=1)
            vk.add_cyl(0.022, 0.022, 0.08, (side * (door_w * 0.5 - 0.02), hy, front_z + 0.106), "WroughtIron", seg=8, bevel_caps=0.004)
    # Central WroughtIron sliding latch & ring pull
    vk.add_box((0.24, 0.042, 0.028), (0.0, 1.06, front_z + 0.11), "WroughtIron", bevel=0.004, bevel_seg=1)
    vk.add_sphere((0.034, 0.034, 0.034), (0.10, 1.06, front_z + 0.125), "WroughtIron", seg=8, rings=5)

    # Side TownGlass windows with shutters on -X and +X walls
    vk.add_recessed_window((-bw * 0.5 - 0.02, 1.24, cz), 0.56, 0.62, facing="-X", frame_hex="ivory", shutter_hex="pine_dark", flowerbox=False)
    vk.add_recessed_window((bw * 0.5 + 0.02, 1.24, cz), 0.56, 0.62, facing="+X", frame_hex="ivory", shutter_hex="pine_dark", flowerbox=False)

    # 4. Steep dark-pine/slate shingled gambrel roof (Y=2.12..3.36m)
    # Gable infill walls (front & back) in terracotta
    # Lower gambrel wall section: Y=2.12..2.86 (w=2.74 -> top w=1.78), upper peak Y=2.86..3.34 (w=1.78 -> 0)
    bm_g = bmesh.new()
    hw_bot = bw * 0.5
    hw_mid = 0.88
    hd = bd * 0.48
    y_bot, y_mid, y_top = 2.04, 2.76, 3.22
    faces_g = []
    for z_s in (-1, 1):
        zz = z_s * hd
        v0 = bm_g.verts.new(vk.g2b(-hw_bot, y_bot, zz))
        v1 = bm_g.verts.new(vk.g2b(hw_bot, y_bot, zz))
        v2 = bm_g.verts.new(vk.g2b(hw_mid, y_mid, zz))
        v3 = bm_g.verts.new(vk.g2b(0.0, y_top, zz))
        v4 = bm_g.verts.new(vk.g2b(-hw_mid, y_mid, zz))
        if z_s > 0:
            faces_g.append(bm_g.faces.new((v0, v1, v2, v3, v4)))
        else:
            faces_g.append(bm_g.faces.new((v4, v3, v2, v1, v0)))
    # Connect perimeter faces
    bm_g.faces.ensure_lookup_table()
    f_back = list(faces_g[0].verts)
    f_front = list(reversed(faces_g[1].verts))
    n_f = len(f_back)
    for i in range(n_f):
        ni = (i + 1) % n_f
        bm_g.faces.new((f_back[i], f_back[ni], f_front[ni], f_front[i]))
    vk._new_obj("GambrelGable", bm_g, (0.0, 0.0, cz), (0, 0, 0), "terracotta", 1.05, 0.82, 0.0, None, False)

    # Gambrel roof slabs, bargeboards, exposed rafters, and 3D overlapping slate/pine shingles
    overhang_x = 0.21
    overhang_z = 0.16
    span_d = bd + overhang_z * 2.0
    roof_cols = ["pine_dark", "2A4E45", "20443B"]

    # Lower steep slopes + upper gentler slopes
    segments_gambrel = [
        # (x_out, y_out, x_in, y_in, rows)
        (hw_bot + overhang_x, y_bot - 0.12, hw_mid + 0.04, y_mid + 0.02, 4),
        (hw_mid + 0.04, y_mid + 0.02, 0.0, y_top + 0.04, 3),
    ]
    for seg_idx, (xo, yo, xi, yi, nrows) in enumerate(segments_gambrel):
        dx = xo - xi
        dy = yi - yo
        slen = math.hypot(dx, dy)
        sang = math.atan2(dy, dx)
        for side in (-1, 1):
            mx = side * (xo + xi) * 0.5
            my = (yo + yi) * 0.5
            roll = -side * sang
            vk.add_box((slen + 0.06, 0.095, span_d), (mx, my, cz), "pine_dark", rot_g=(0, 0, roll), bevel=0.012, bevel_seg=1)
            # Crisp ivory bargeboards at front (+Z) and back (-Z) eaves
            for zs in (-1, 1):
                vk.add_box((slen + 0.10, 0.11, 0.075), (mx, my + 0.01, cz + zs * (span_d * 0.5 - 0.02)), "ivory", rot_g=(0, 0, roll), bevel=0.008, bevel_seg=1)
            # Exposed cedar rafter tails on lower eave
            if seg_idx == 0:
                for k in range(7):
                    rz = cz - bd * 0.45 + (bd * 0.90) * (k / 6.0)
                    vk.add_box((0.24, 0.075, 0.068), (side * (hw_bot + overhang_x * 0.52), y_bot - 0.08, rz), "cedar", rot_g=(0, 0, roll), bevel=0.006, bevel_seg=1)
            # Sculpted 3D overlapping shingle courses
            ncols = 10
            sh_d = (span_d - 0.10) / ncols
            for r in range(nrows):
                u = (r + 0.5) / nrows
                sx = side * (xo * (1.0 - u) + xi * u)
                sy = yo * (1.0 - u) + yi * u + 0.056
                step_l = slen / nrows * 1.14
                for c in range(ncols):
                    sz = cz - (span_d - 0.10) * 0.5 + sh_d * (c + 0.5)
                    vk.add_box(
                        (step_l, 0.032, sh_d * 0.92),
                        (sx, sy, sz),
                        roof_cols[(r + c) % 3],
                        rot_g=(0, 0, roll - side * 0.04),
                        bevel=0.005,
                        bevel_seg=1,
                        jitter=0.06,
                        rng=rng,
                    )

    # Ridge cap beam
    vk.add_box((0.16, 0.09, span_d + 0.04), (0.0, y_top + 0.05, cz), "ivory", bevel=0.012, bevel_seg=1)
    vk.add_cyl(0.045, 0.045, span_d + 0.08, (0.0, y_top + 0.09, cz), "pine_dark", seg=8, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.006)

    # 5. Small louvered rooftop cupola (Y=3.14..3.72m)
    cup_y = 3.16
    vk.add_box((0.46, 0.18, 0.46), (0.0, cup_y + 0.07, cz), "ivory", bevel=0.01, bevel_seg=1)
    for sx in (-0.18, 0.18):
        for sz in (-0.18, 0.18):
            vk.add_box((0.055, 0.22, 0.055), (sx, cup_y + 0.19, cz + sz), "ivory", bevel=0.005, bevel_seg=1)
    # Louvered dark-pine slats on 4 faces
    for lv in range(3):
        ly = cup_y + 0.14 + lv * 0.052
        for zs in (-1, 1):
            vk.add_box((0.30, 0.022, 0.04), (0.0, ly, cz + zs * 0.20), "pine_dark", rot_g=(zs * 0.4, 0, 0), bevel=0.003, bevel_seg=1)
        for xs in (-1, 1):
            vk.add_box((0.04, 0.022, 0.30), (xs * 0.20, ly, cz), "pine_dark", rot_g=(0, 0, -xs * 0.4), bevel=0.003, bevel_seg=1)
    # Cupola eave trim + clean pyramid cap roof + brass finial peaking at ~3.72m
    vk.add_box((0.48, 0.04, 0.48), (0.0, cup_y + 0.31, cz), "ivory", bevel=0.008, bevel_seg=1)
    vk.add_cyl(0.39, 0.02, 0.18, (0.0, cup_y + 0.42, cz), "pine_dark", seg=4, rot_g=(0, math.pi * 0.25, 0), bevel_caps=0.006)
    vk.add_cyl(0.014, 0.008, 0.11, (0.0, cup_y + 0.51, cz), "brass", seg=8, bevel_caps=0.002)
    vk.add_sphere((0.028, 0.028, 0.028), (0.0, cup_y + 0.56, cz), "brass", seg=8, rings=5)

    # 6. Upper hayloft TownGlass window with open shutters + protruding hay-hoist gable beam & WroughtIron pulley hook
    win_y = 2.40
    win_z = cz + hd + 0.02
    vk.add_box((0.56, 0.52, 0.08), (0.0, win_y, win_z), "ivory", bevel=0.01, bevel_seg=1)
    vk.add_box((0.44, 0.40, 0.03), (0.0, win_y, win_z + 0.042), "TownGlass", bevel=0.004, bevel_seg=1)
    vk.add_box((0.03, 0.40, 0.026), (0.0, win_y, win_z + 0.056), "ivory", bevel=0.004, bevel_seg=1)
    vk.add_box((0.44, 0.03, 0.026), (0.0, win_y, win_z + 0.056), "ivory", bevel=0.004, bevel_seg=1)
    vk.add_box((0.64, 0.06, 0.12), (0.0, win_y - 0.28, win_z + 0.03), "ivory", bevel=0.008, bevel_seg=1)
    # Open wooden shutters flanking hayloft window
    for s in (-1, 1):
        vk.add_box((0.22, 0.46, 0.042), (s * 0.42, win_y, win_z + 0.045), "oak", rot_g=(0, -s * 0.22, 0), bevel=0.006, bevel_seg=1)
        for sl in range(3):
            vk.add_box((0.16, 0.025, 0.052), (s * 0.42, win_y - 0.12 + sl * 0.12, win_z + 0.05), "cedar", rot_g=(0, -s * 0.22, 0), bevel=0.003, bevel_seg=1)

    # Protruding timber hay-hoist gable beam & WroughtIron pulley hook
    beam_y = 2.94
    vk.add_box((0.13, 0.13, 0.62), (0.0, beam_y, cz + hd + 0.22), "cedar", bevel=0.012, bevel_seg=1)
    vk.add_box((0.08, 0.08, 0.34), (0.0, beam_y - 0.14, cz + hd + 0.12), "oak", rot_g=(-0.72, 0, 0), bevel=0.008, bevel_seg=1)
    # WroughtIron pulley wheel, strap & hook hanging from tip (Z ~ +1.76m)
    pulley_z = cz + hd + 0.46
    vk.add_box((0.03, 0.12, 0.05), (0.0, beam_y - 0.08, pulley_z), "WroughtIron", bevel=0.004, bevel_seg=1)
    vk.add_cyl(0.068, 0.068, 0.036, (0.0, beam_y - 0.14, pulley_z), "WroughtIron", seg=12, rot_g=(0, 0, math.pi * 0.5), bevel_caps=0.006)
    vk.add_tube_path(
        [
            (0.0, beam_y - 0.18, pulley_z),
            (0.0, beam_y - 0.28, pulley_z),
            (0.04, beam_y - 0.33, pulley_z),
            (0.0, beam_y - 0.36, pulley_z),
            (-0.035, beam_y - 0.33, pulley_z),
        ],
        0.013,
        "WroughtIron",
        seg=6,
    )

    # 7. Front stacked golden hay bales (front-left) & slatted wooden pumpkin crate overflowing with 3D ribbed pumpkins (front-right)
    add_hay_bale((-1.02, 0.18, front_z + 0.22), (0.64, 0.34, 0.38), rot_y=0.08, rng=rng)
    add_hay_bale((-0.96, 0.51, front_z + 0.20), (0.58, 0.32, 0.36), rot_y=-0.12, rng=rng)

    # Slatted wooden pumpkin crate (front-right: X=+0.96, Z=front_z+0.24)
    cr_x, cr_z = 0.96, front_z + 0.24
    cr_rot = -0.14
    rm_cr = Matrix.Rotation(cr_rot, 3, "Y")
    vk.add_box((0.58, 0.03, 0.46), (cr_x, 0.015, cr_z), "oak", rot_g=(0, cr_rot, 0), bevel=0.006, bevel_seg=1)
    for sx in (-0.26, 0.26):
        for sz in (-0.20, 0.20):
            p = rm_cr @ Vector((sx, 0.16, sz))
            vk.add_box((0.042, 0.30, 0.042), (cr_x + p.x, p.y, cr_z + p.z), "cedar", rot_g=(0, cr_rot, 0), bevel=0.005, bevel_seg=1)
    for sy in (0.08, 0.18, 0.27):
        for sz in (-0.21, 0.21):
            p = rm_cr @ Vector((0, sy, sz))
            vk.add_box((0.58, 0.056, 0.02), (cr_x + p.x, p.y, cr_z + p.z), "honey_wood", rot_g=(0, cr_rot, 0), bevel=0.004, bevel_seg=1)
        for sx in (-0.27, 0.27):
            p = rm_cr @ Vector((sx, sy, 0))
            vk.add_box((0.02, 0.056, 0.44), (cr_x + p.x, p.y, cr_z + p.z), "honey_wood", rot_g=(0, cr_rot, 0), bevel=0.004, bevel_seg=1)
    # Hay cushion inside crate + 5 overflowing miniature 3D ribbed pumpkins
    vk.add_box((0.48, 0.15, 0.36), (cr_x, 0.14, cr_z), "wheat_gold", rot_g=(0, cr_rot, 0), bevel=0.02, bevel_seg=1)
    pumpkins = [
        (-0.13, 0.21, -0.06, 0.120, 0.110, "pumpkin_orange"),
        (0.12, 0.21, -0.05, 0.115, 0.105, "apricot"),
        (-0.11, 0.22, 0.09, 0.115, 0.105, "pumpkin_orange"),
        (0.11, 0.22, 0.09, 0.115, 0.105, "carrot_orange"),
        (0.0, 0.31, 0.01, 0.128, 0.118, "pumpkin_orange"),
    ]
    for idx, (lx, ly, lz, pr, ph, pcol) in enumerate(pumpkins):
        p = rm_cr @ Vector((lx, ly, lz))
        add_ribbed_pumpkin((cr_x + p.x, p.y, cr_z + p.z), radius=pr, height=ph, color_hex=pcol, seed=300 + idx)

    glb = os.path.join(OUT_DIR, "barn.glb")
    blend = os.path.join(SRC_DIR, "barn.blend")
    return vk.finalize_and_export("barn", glb, blend)


# ---------------------------------------------------------------------------
# Entrypoint & Automated Geometry / Clearance Verification
# ---------------------------------------------------------------------------
def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(SRC_DIR, exist_ok=True)

    builders = [
        ("hay", build_hay),
        ("mill", build_mill),
        ("blades", build_blades),
        ("lumber", build_lumber),
        ("barn", build_barn),
    ]
    for name, fn in builders:
        tris, mats = fn()
        print(f"[DONE] {name}: tris={tris}, mats={mats}")


if __name__ == "__main__":
    main()

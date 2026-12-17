"""Group E: Stargrain Valley Full Environment (valley.glb) for 星穗镇.

Constructs the complete Stargrain Valley landscape at world origin (0, 0, 0)
matching exact ValleyWorld.gd coordinates, clearances, stream curve, bridge,
altar plaza, pathways, 8 streetlamps, ranch fences, directional signpost,
riverbank flora, rolling northern hills, misty mountains, and forest framing.
"""

import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

COMMON_DIR = "/Users/mac/Documents/all project/模拟/模型交付/common"
if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import valley_kit as vk  # noqa: E402

OUT_GLB = "/Users/mac/Documents/all project/模拟/模型交付/E/valley.glb"
OUT_BLEND = "/Users/mac/Documents/all project/模拟/模型交付/E/source/valley.blend"

# ---------------------------------------------------------------------------
# Exact World Coordinates & Clear Zones (Godot Y-up meters)
# ---------------------------------------------------------------------------
ALTAR_CENTER = (0.56, 0.15)
BRIDGE_CENTER = (9.96, 0.0)

FARM_PLOT_CENTERS = [
    (-8.60 + col * 2.90, -0.20 + row * 3.07)
    for row in range(3)
    for col in range(3)
]

BUILDING_PADS = [
    # (name, cx, cz, mode, rx, rz)  mode='circle' uses rx as radius
    ("mill", -8.26, -5.30, "circle", 2.25, 2.25),
    ("well", -4.15, -4.93, "circle", 1.75, 1.75),
    ("hall", -0.43, -6.47, "box", 2.75, 2.05),
    ("glasshouse", 3.49, -5.07, "box", 1.90, 1.75),
    ("barn", 6.96, -5.08, "box", 2.00, 2.05),
    ("kitchen", 4.68, 4.05, "box", 2.30, 1.95),
]

STREETLAMP_POS = [
    (-10.50, -1.66),
    (-10.50, 7.62),
    (-1.61, 7.62),
    (6.57, 5.92),
    (2.07, 2.63),
    (2.15, -2.43),
    (-2.09, -2.71),
    (7.41, -1.73),
]


def stream_x(z):
    return 10.21 + 0.52 * math.sin(z * 0.47 - 0.6) + 0.36 * math.sin(z * 0.85)


def lip_half_width(z):
    return 1.30 + 0.16 * math.cos(z * 0.81)


def stream_lips(z):
    cx = stream_x(z)
    hw = lip_half_width(z)
    return cx - hw, cx + hw


def smoothstep(edge0, edge1, x):
    if abs(edge1 - edge0) < 1e-6:
        return 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def in_farm_plot(x, z, margin=0.04):
    for px, pz in FARM_PLOT_CENTERS:
        if abs(x - px) < (1.25 + margin) and abs(z - pz) < (1.22 + margin):
            return True
    return False


def in_building_pad(x, z, margin=0.0):
    for _, bx, bz, mode, rx, rz in BUILDING_PADS:
        if mode == "circle":
            if math.hypot(x - bx, z - bz) < (rx + margin):
                return True
        else:
            if abs(x - bx) < (rx + margin) and abs(z - bz) < (rz + margin):
                return True
    return False


def in_altar_plaza(x, z, radius=2.55):
    return math.hypot(x - ALTAR_CENTER[0], z - ALTAR_CENTER[1]) < radius


def in_river_channel(x, z, margin=0.25):
    if abs(z) > 22.2:
        return False
    lw, le = stream_lips(z)
    return (lw - margin) <= x <= (le + margin)


def in_bridge_zone(x, z, margin=0.35):
    return (7.20 - margin) <= x <= (12.75 + margin) and abs(z) <= (1.35 + margin)


def on_main_path(x, z, margin=0.0):
    # Bridge to plaza ribbon
    if (0.5 <= x <= 7.75) and abs(z) <= (0.95 + margin):
        return True
    # Northern terrace walkway
    if (-9.4 <= x <= 7.8) and abs(z + 2.47) <= (0.82 + margin):
        return True
    # Central N-S spine
    if abs(x - 0.12) <= (1.00 + margin) and (-5.6 <= z <= 9.8):
        return True
    # Southern kitchen branch
    if (0.1 <= x <= 4.8) and (1.5 <= z <= 4.2) and (abs(z - 2.65) <= (0.85 + margin) or x >= 2.2):
        return True
    # Farm yard eastern apron
    if (-1.45 - margin) <= x <= (-0.65 + margin) and (-2.4 <= z <= 7.6):
        return True
    return False


def is_prop_clear(x, z, prop_r=0.35, allow_path=False):
    if in_farm_plot(x, z, margin=prop_r + 0.04):
        return False
    if in_building_pad(x, z, margin=prop_r):
        return False
    if in_altar_plaza(x, z, radius=2.52 + prop_r):
        return False
    if in_river_channel(x, z, margin=prop_r + 0.15):
        return False
    if in_bridge_zone(x, z, margin=prop_r):
        return False
    if not allow_path and on_main_path(x, z, margin=prop_r * 0.65):
        return False
    for lx, lz in STREETLAMP_POS:
        if math.hypot(x - lx, z - lz) < (0.35 + prop_r):
            return False
    if math.hypot(x - 6.85, z + 1.65) < (0.45 + prop_r):
        return False
    return True


# ---------------------------------------------------------------------------
# Lean Multi-Color Mesh Builder Helpers (Pigment vertex color + fast bevel)
# ---------------------------------------------------------------------------
def create_colored_bmesh_object(name, bm, face_hexes, shade_top=1.06, shade_bot=0.80, smooth=False):
    """Finalizes a custom bmesh with per-face Pigment vertex colors."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (co.x * 0.25 + 0.5, co.y * 0.25 + 0.5)

    mesh = bpy.data.meshes.new(f"{name}_M")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm.to_mesh(mesh)
    bm.free()

    mat = vk.get_material("Pigment")
    mesh.materials.append(mat)
    attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")

    cache = {}
    for idx, poly in enumerate(mesh.polygons):
        hex_code = face_hexes[idx]
        if hex_code not in cache:
            cache[hex_code] = vk.hex_to_linear(hex_code)
        br, bg, bb, _ = cache[hex_code]
        t = max(0.0, min(1.0, (poly.normal.z + 1.0) * 0.5))
        shade = shade_bot + (shade_top - shade_bot) * t
        r = max(0.0, min(1.0, br * shade))
        g = max(0.0, min(1.0, bg * shade))
        b = max(0.0, min(1.0, bb * shade))
        for li in poly.loop_indices:
            attr.data[li].color = (r, g, b, 1.0)
        poly.use_smooth = smooth
    return obj


def add_lean_box(size_g, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.012, jitter=0.0, rng=None, smooth=True):
    return vk.add_box(
        size_g,
        center_g,
        color_or_mat,
        rot_g=rot_g,
        bevel=bevel,
        bevel_seg=1,
        smooth=smooth,
        jitter=jitter,
        rng=rng,
    )


def add_chamfer_disc(radius, height, center_g, color_or_mat, seg=7, rot_g=(0, 0, 0), scale_xz=(1.0, 1.0), chamfer=0.012, jitter=0.0, rng=None, smooth=False):
    """Low-poly 1-step chamfered prism (half the tris of 2-seg bevel)."""
    bm = bmesh.new()
    hr = max(0.002, radius - chamfer)
    hh = height * 0.5
    ch = min(chamfer, hh * 0.45)
    sx, sz = scale_xz
    ring_bot = []
    ring_mid_b = []
    ring_mid_t = []
    ring_top = []
    for i in range(seg):
        a = 2.0 * math.pi * (i + 0.5) / seg
        ca, sa = math.cos(a), -math.sin(a)
        ring_bot.append(bm.verts.new((hr * ca * sx, hr * sa * sz, -hh)))
        ring_mid_b.append(bm.verts.new((radius * ca * sx, radius * sa * sz, -hh + ch)))
        ring_mid_t.append(bm.verts.new((radius * ca * sx, radius * sa * sz, hh - ch)))
        ring_top.append(bm.verts.new((hr * ca * sx, hr * sa * sz, hh)))
    bm.faces.new(list(reversed(ring_bot)))
    for i in range(seg):
        ni = (i + 1) % seg
        bm.faces.new((ring_bot[i], ring_bot[ni], ring_mid_b[ni], ring_mid_b[i]))
        bm.faces.new((ring_mid_b[i], ring_mid_b[ni], ring_mid_t[ni], ring_mid_t[i]))
        bm.faces.new((ring_mid_t[i], ring_mid_t[ni], ring_top[ni], ring_top[i]))
    bm.faces.new(ring_top)
    return vk._new_obj("Disc", bm, center_g, rot_g, color_or_mat, 1.06, 0.80, jitter, rng, smooth)


def add_lean_broadleaf(base_g, scale=1.0, palette_idx=0, seed=0):
    """Lean multi-tiered broadleaf tree (~420 tris) for mid/far forest framing."""
    bx, by, bz = base_g
    s = float(scale)
    pal = vk.TREE_PALETTES[palette_idx % len(vk.TREE_PALETTES)]
    rng = random.Random(seed)
    vk.add_lathe(
        [(0.0, 0.18 * s), (0.35 * s, 0.12 * s), (1.10 * s, 0.085 * s), (1.60 * s, 0.055 * s)],
        (bx, by, bz),
        "bark",
        seg=6,
        jitter=0.05,
        rng=rng,
    )
    puffs = [
        (0.0, 1.72, -0.10, 0.86, pal[0]),
        (-0.50, 1.58, 0.06, 0.56, pal[1]),
        (0.50, 1.78, 0.02, 0.58, pal[2]),
        (-0.18, 2.15, 0.04, 0.70, pal[2]),
        (0.08, 2.36, 0.08, 0.48, pal[3]),
    ]
    for i, (dx, dy, dz, r, col) in enumerate(puffs):
        vk.add_sphere(
            (r * s, r * 0.86 * s, r * 0.94 * s),
            (bx + dx * s, by + dy * s, bz + dz * s),
            col,
            seg=8,
            rings=5,
            noise=0.08,
            seed=seed + i * 7,
        )


# ---------------------------------------------------------------------------
# 1. Sculpted Terrain, River Channel, Northern Foothills & Misty Mountains
# ---------------------------------------------------------------------------
def terrain_height(x, z):
    # Check river channel profile first (for z within [-22.2, +22.2])
    lw, le = stream_lips(z)
    river_y = 0.0
    if -22.2 <= z <= 22.2:
        # Channel taper at north/south ends outside [-21.4, +21.4] so water ends cleanly
        end_fade = 1.0
        if z < -21.4:
            end_fade = smoothstep(-22.2, -21.4, z)
        elif z > 21.4:
            end_fade = smoothstep(22.2, 21.4, z)

        if lw + 0.42 <= x <= le - 0.42:
            river_y = -0.68
        elif lw <= x < lw + 0.42:
            t = smoothstep(lw, lw + 0.42, x)
            river_y = -0.02 + (-0.66) * t
        elif le - 0.42 < x <= le:
            t = smoothstep(le, le - 0.42, x)
            river_y = -0.02 + (-0.66) * t
        elif lw - 0.28 <= x < lw:
            t = smoothstep(lw - 0.28, lw, x)
            river_y = -0.02 * t
        elif le < x <= le + 0.28:
            t = smoothstep(le + 0.28, le, x)
            river_y = -0.02 * t
        river_y *= end_fade

    # Outer hills & mountains (strictly 0.0 across central playable valley)
    hill_y = 0.0

    # Northern foothills & misty mountain ridges (Z < -9.3)
    if z < -9.3:
        t_foot = smoothstep(-9.3, -17.5, z)
        # Gentle saddle around the stream corridor so hills slope naturally into banks
        valley_saddle = 0.05 + 0.95 * smoothstep(2.0, 7.5, abs(x - stream_x(z)))
        if z < -21.6:
            valley_saddle = max(valley_saddle, smoothstep(-21.6, -25.0, z))
        # Rolling meadow foothills (up to ~2.1m)
        foothill = t_foot * valley_saddle * (
            1.75
            + 0.42 * math.sin(x * 0.21 + 0.5)
            + 0.28 * math.cos(x * 0.39 - 0.3)
        )
        # Misty northern mountain ridge peaking around Z ~ -24..-25 up to ~8.4m
        t_mtn = smoothstep(-17.2, -24.2, z) * smoothstep(-28.4, -24.5, z)
        mtn_saddle = 0.25 + 0.75 * smoothstep(1.5, 6.0, abs(x - stream_x(z)))
        if z < -22.0:
            mtn_saddle = max(mtn_saddle, smoothstep(-22.0, -25.2, z))
        ridge_peaks = mtn_saddle * (
            3.95
            + 0.85 * math.sin(x * 0.17 + 1.1)
            + 0.55 * math.cos(x * 0.34 - 0.7)
            + 0.28 * math.sin(x * 0.61 + 0.2)
        )
        hill_y += foothill + t_mtn * ridge_peaks

    # Gentle lateral meadow framing (X < -13.5 or X > 13.5)
    if x < -13.5:
        tx = smoothstep(-13.5, -31.5, x)
        hill_y += tx * (1.35 + 0.35 * math.sin(z * 0.26 + 0.7))
    elif x > 13.5:
        tx = smoothstep(13.5, 31.5, x)
        if abs(z) < 2.5 and x < 17.5:
            tx *= smoothstep(13.5, 17.5, x)
        hill_y += tx * (1.25 + 0.34 * math.cos(z * 0.24 - 0.4))

    # Gentle southern outer framing far past playable yard (Z > 11.5)
    if z > 11.5 and (abs(x) > 13.0 or z > 15.5):
        tz = smoothstep(11.5, 22.5, z)
        if not (lw - 1.2 <= x <= le + 1.2):
            hill_y += tz * 0.55 * smoothstep(8.0, 18.0, abs(x))

    # River channel overrides hills where the channel is cut
    if river_y < -0.001:
        return river_y
    return hill_y


def terrain_face_color(cx, cy, cz):
    lw, le = stream_lips(cz)
    if cy < -0.48 and (lw - 0.1 <= cx <= le + 0.1) and abs(cz) <= 22.3:
        w = math.sin(cx * 1.3 + cz * 0.7)
        return "70776C" if w > 0.0 else "7B8071"
    if cy < -0.015 and (lw - 0.25 <= cx <= le + 0.25) and abs(cz) <= 22.3:
        return "946138" if cy < -0.15 else "8C6D46"
    if (lw - 0.45 <= cx <= lw + 0.08 or le - 0.08 <= cx <= le + 0.45) and abs(cz) <= 22.3 and cy <= 0.05:
        return "90B25B"

    # Farm yard compacted earth (smooth warm tone, no striping)
    if -10.05 <= cx <= -1.35 and -1.60 <= cz <= 7.35 and abs(cy) < 0.05:
        w = math.sin(cx * 0.65 + cz * 0.55)
        return "C89A61" if w > 0.0 else "C3955C"

    # Distant misty mountain ridges
    if cz < -18.2 or cy > 3.1:
        w = math.sin(cx * 0.28 + cz * 0.31) + 0.5 * math.cos(cx * 0.52 - cz * 0.22)
        if w > 0.45:
            return "5A979A"
        if w < -0.35:
            return "448279"
        return "4D8F87"

    # Northern rolling foothills
    if cz < -9.3 or cy > 0.35:
        w = math.sin(cx * 0.30 + cz * 0.36) + 0.5 * math.cos(cx * 0.45 - cz * 0.25)
        if w > 0.45:
            return "74A555"
        if w < -0.35:
            return "5A9361"
        return "669D57"

    # Playable valley meadow grass (soft organic variation, no harsh grid)
    w = math.sin(cx * 0.35 + cz * 0.28) + 0.6 * math.cos(cx * 0.22 - cz * 0.41)
    if w > 0.55:
        return "8BB859"
    if w < -0.55:
        return "80AF52"
    return "86B355"


def build_terrain():
    # Sorted Z stations: dense along stream [-22, 22], coarse in mountains [-28.05, -22]
    z_coords = (
        [-28.05, -26.2, -24.5, -23.1, -22.2, -21.8, -21.2]
        + [-20.0 + i * 0.8 for i in range(23)]  # -20.0 to -2.4
        + [-1.8, -1.35, -0.9, -0.45, 0.0, 0.45, 0.9, 1.35, 1.8]
        + [2.4 + i * 0.8 for i in range(23)]  # 2.4 to 20.0
        + [20.8, 21.4, 21.8, 22.2, 22.77]
    )
    # Remove any duplicate/non-increasing Z just in case
    z_clean = []
    for z in sorted(z_coords):
        if not z_clean or z - z_clean[-1] > 0.02:
            z_clean.append(z)

    bm = bmesh.new()
    grid_verts = []

    west_fixed = [-32.0, -26.0, -20.0, -15.5, -12.5, -10.1, -8.1, -6.0, -3.7, -1.4, 1.0, 3.6, 6.0]
    east_fixed = [14.5, 18.0, 22.5, 27.5, 32.0]

    for z in z_clean:
        cx = stream_x(z)
        lw, le = stream_lips(z)
        row_xs = (
            west_fixed
            + [lw - 0.28, lw, lw + 0.42, cx, le - 0.42, le, le + 0.28]
            + east_fixed
        )
        row_v = []
        for x in row_xs:
            y = terrain_height(x, z)
            row_v.append(bm.verts.new(vk.g2b(x, y, z)))
        grid_verts.append((z, row_xs, row_v))

    face_hexes = []
    n_rows = len(grid_verts)
    n_cols = len(grid_verts[0][2])

    for r in range(n_rows - 1):
        z0, xs0, rv0 = grid_verts[r]
        z1, xs1, rv1 = grid_verts[r + 1]
        for c in range(n_cols - 1):
            v00 = rv0[c]
            v10 = rv0[c + 1]
            v11 = rv1[c + 1]
            v01 = rv1[c]
            # Godot +Z = Blender -Y, so (v00, v01, v11, v10) faces +Z_blender (up)!
            bm.faces.new((v00, v01, v11, v10))
            mid_x = 0.25 * (xs0[c] + xs0[c + 1] + xs1[c] + xs1[c + 1])
            mid_z = 0.5 * (z0 + z1)
            mid_y = 0.25 * (v00.co.z + v10.co.z + v11.co.z + v01.co.z)
            face_hexes.append(terrain_face_color(mid_x, mid_y, mid_z))

    # Diorama earth skirt around outer boundary (Y down to -0.75m)
    skirt_y = -0.75
    boundary_loops = []
    # North edge (r=0, left->right)
    north_top = grid_verts[0][2]
    # East edge (c=n_cols-1, top->bottom)
    east_top = [grid_verts[r][2][-1] for r in range(n_rows)]
    # South edge (r=n_rows-1, right->left)
    south_top = list(reversed(grid_verts[-1][2]))
    # West edge (c=0, bottom->top)
    west_top = [grid_verts[r][2][0] for r in range(n_rows - 1, -1, -1)]

    perimeter = north_top[:-1] + east_top[:-1] + south_top[:-1] + west_top[:-1]
    bot_ring = [bm.verts.new((v.co.x, v.co.y, skirt_y)) for v in perimeter]
    np = len(perimeter)
    for i in range(np):
        ni = (i + 1) % np
        bm.faces.new((perimeter[i], perimeter[ni], bot_ring[ni], bot_ring[i]))
        face_hexes.append("7A583B")

    create_colored_bmesh_object("Terrain", bm, face_hexes, shade_top=1.04, shade_bot=0.84, smooth=False)

    # Stone hillside outcrops along northern foothills (Z in [-13.5, -10.3])
    rng = random.Random(101)
    for i in range(15):
        ox = -24.5 + i * 3.5 + rng.uniform(-0.5, 0.5)
        oz = -10.7 - rng.uniform(0.0, 2.2)
        if in_river_channel(ox, oz, margin=1.0):
            continue
        base_y = terrain_height(ox, oz) - 0.18
        rx = rng.uniform(1.15, 1.85)
        ry = rng.uniform(0.75, 1.25)
        rz = rng.uniform(0.95, 1.45)
        col = rng.choice(["8D8771", "A89E89", "958C79"])
        vk.add_sphere((rx, ry, rz), (ox, base_y + ry * 0.42, oz), col, seg=9, rings=6, noise=0.14, seed=200 + i, smooth=False)


# ---------------------------------------------------------------------------
# 2. Arched Wooden Footbridge at (9.96, 0, 0)
# ---------------------------------------------------------------------------
def build_bridge():
    bx, bz = BRIDGE_CENTER
    span_x0, span_x1 = 7.42, 12.50
    span_len = span_x1 - span_x0

    def arch_y(x):
        u = max(0.0, min(1.0, (x - span_x0) / span_len))
        return 0.20 * math.sin(u * math.pi)

    def arch_slope_roll(x):
        u = max(0.0, min(1.0, (x - span_x0) / span_len))
        dy_dx = 0.20 * (math.pi / span_len) * math.cos(u * math.pi)
        return math.atan(dy_dx)

    # Stone masonry abutments seated solidly into both riverbanks (Y = -0.75..+0.12)
    for side, ax_center in [(-1, 7.75), (1, 12.15)]:
        # Main masonry footing
        add_lean_box((1.36, 0.80, 2.48), (ax_center, -0.35, bz), "stone_mid", bevel=0.025, smooth=False)
        # Dressed stone coping cap
        add_lean_box((1.42, 0.11, 2.58), (ax_center, 0.065, bz), "stone", bevel=0.02, smooth=False)
        # Ashlar corner quoins & masonry blocks along front/back faces
        for z_face in (-1.22, 1.22):
            for row, y_b in enumerate((-0.48, -0.18)):
                for k in range(3):
                    qx = ax_center - 0.36 + k * 0.36 + (0.08 if row % 2 else 0.0)
                    add_lean_box((0.32, 0.22, 0.10), (qx, y_b, z_face), "stone_dark" if (k + row) % 2 else "stone", bevel=0.015, smooth=False)
        # Flared stone wing-wall curbs on approach
        for z_s in (-1, 1):
            add_lean_box((0.68, 0.22, 0.24), (ax_center + side * 0.56, 0.09, bz + z_s * 1.20), "stone", rot_g=(0, side * z_s * 0.22, 0), bevel=0.018, smooth=False)

    # 3 curved cedar stringer beams under deck planks
    for z_beam in (-0.94, 0.0, 0.94):
        pts = []
        n_seg = 12
        for i in range(n_seg + 1):
            px = span_x0 + span_len * (i / n_seg)
            py = arch_y(px) + 0.02
            pts.append((px, py, z_beam))
        vk.add_tube_path(pts, 0.075, "cedar", seg=8, cap_ends=True, smooth=False)

    # 21 individual beveled deck planks arching ~0.20m
    n_planks = 21
    rng = random.Random(303)
    for i in range(n_planks):
        u = i / (n_planks - 1)
        px = span_x0 + span_len * u
        py = arch_y(px) + 0.082
        roll = arch_slope_roll(px)
        col = ["C88749", "B97640", "D89D58"][i % 3]
        add_lean_box((0.226, 0.068, 2.38), (px, py, bz), col, rot_g=(0, 0, roll), bevel=0.012, jitter=0.04, rng=rng, smooth=True)

    # Stout cedar handrail posts, chamfered caps, double rails & 6 Lantern post lamps
    post_xs = [7.48 + i * 1.24 for i in range(5)]
    for z_side in (-1.15, 1.15):
        for i, px in enumerate(post_xs):
            py_deck = arch_y(px) + 0.06
            # Stout cedar post extending solidly into abutment/stringer
            post_h = 1.02
            add_lean_box((0.145, post_h, 0.145), (px, py_deck + post_h * 0.5 - 0.12, z_side), "cedar", bevel=0.014)
            # Chamfered cream/oak post cap
            add_lean_box((0.195, 0.075, 0.195), (px, py_deck + post_h - 0.10, z_side), "ivory", bevel=0.014)

            if i in (0, 2, 4):
                # 6 warm Lantern bridge post lamps
                ly = py_deck + post_h + 0.07
                add_chamfer_disc(0.115, 0.045, (px, ly - 0.095, z_side), "StarBrass", seg=6, chamfer=0.006)
                vk.add_cyl(0.088, 0.098, 0.24, (px, ly + 0.04, z_side), "Lantern", seg=6, bevel_caps=0.0)
                for k in range(4):
                    ang = k * math.pi * 0.5 + math.pi * 0.25
                    add_lean_box(
                        (0.016, 0.24, 0.016),
                        (px + math.cos(ang) * 0.095, ly + 0.04, z_side + math.sin(ang) * 0.095),
                        "WroughtIron",
                        bevel=0.002,
                    )
                vk.add_lathe([(0.0, 0.17), (0.12, 0.032)], (px, ly + 0.16, z_side), "sea_teal", seg=6, smooth=False)
                vk.add_sphere((0.035, 0.04, 0.035), (px, ly + 0.30, z_side), "StarBrass", seg=8, rings=4)

            # Double side rails between posts
            if i > 0:
                px_prev = post_xs[i - 1]
                py_prev = arch_y(px_prev) + 0.06
                mx = 0.5 * (px_prev + px)
                dx = px - px_prev
                dy = py_deck - py_prev
                seg_len = math.hypot(dx, dy) + 0.04
                rail_roll = math.atan2(dy, dx)
                # Upper honey-oak rail
                add_lean_box((seg_len, 0.095, 0.085), (mx, 0.5 * (py_prev + py_deck) + 0.76, z_side), "honey_wood", rot_g=(0, 0, rail_roll), bevel=0.01)
                # Lower cedar rail
                add_lean_box((seg_len, 0.072, 0.070), (mx, 0.5 * (py_prev + py_deck) + 0.42, z_side), "cedar", rot_g=(0, 0, rail_roll), bevel=0.008)


# ---------------------------------------------------------------------------
# 3. Altar Plaza (0.56, 0, 0.15) & Golden-Ochre Main Pathways
# ---------------------------------------------------------------------------
def build_plaza_and_paths():
    ax, az = ALTAR_CENTER
    rng = random.Random(404)

    # Flat central circular stone plaza (Y = 0.0..0.020m, completely flat center for altar.glb)
    add_chamfer_disc(2.48, 0.020, (ax, 0.010, az), "D99D5D", seg=32, chamfer=0.006, smooth=False)
    add_chamfer_disc(2.14, 0.008, (ax, 0.020, az), "E4B577", seg=28, chamfer=0.003, smooth=False)

    # 42 beveled cobblestone border ring (Y = 0.02..0.038m)
    for i in range(42):
        ang = 2.0 * math.pi * i / 42.0
        cx = ax + 2.34 * math.cos(ang)
        cz = az + 2.34 * math.sin(ang)
        col = ["EAD19C", "F5DEB3", "E7C68D"][i % 3]
        add_chamfer_disc(0.18, 0.034, (cx, 0.017, cz), col, seg=7, rot_g=(0, ang, 0), chamfer=0.008, jitter=0.04, rng=rng)

    # Subtle golden-ochre packed path base ribbons (Y <= 0.014m, strictly clear of farm plots)
    path_beds = [
        # (center_x, center_z, width, depth)
        (4.10, 0.05, 6.75, 1.72),    # Bridge to Plaza
        (-0.80, -2.47, 17.0, 1.46),  # Northern Building Terrace
        (0.12, -4.10, 1.76, 3.00),   # Spine North of Plaza
        (0.12, 5.85, 1.82, 6.95),    # Spine South of Plaza
        (1.85, 2.75, 1.80, 1.32),    # Soft approach toward Kitchen
        (-1.05, 2.60, 0.72, 9.40),   # Farm East Edge Apron (stops at X=-1.41, clear of plots X<=-1.55)
    ]
    for px, pz, pw, pd in path_beds:
        add_lean_box((pw, 0.014, pd), (px, 0.007, pz), "DCAF70", bevel=0.005, smooth=False)

    # Individually beveled flagstones (Y <= 0.032m, strictly clear of plots & buildings)
    def place_flagstone(x, z, r_base, sx, sz):
        if in_farm_plot(x, z, margin=0.14):
            return
        if in_building_pad(x, z, margin=-0.15):
            return
        if in_altar_plaza(x, z, radius=2.45):
            return
        if in_river_channel(x, z, margin=0.2):
            return
        col = rng.choice(["ECC996", "E7BF83", "F2D09A", "DFB376"])
        h = rng.uniform(0.022, 0.030)
        add_chamfer_disc(
            r_base,
            h,
            (x, h * 0.5, z),
            col,
            seg=7,
            rot_g=(0, rng.uniform(0, math.pi), 0),
            scale_xz=(sx, sz),
            chamfer=0.007,
            jitter=0.04,
            rng=rng,
        )

    # Bridge -> Plaza flagstones
    for j in range(10):
        fx = 2.95 + j * 0.45
        for row in (-1, 0, 1):
            place_flagstone(fx + rng.uniform(-0.04, 0.04), 0.04 + row * 0.46 + rng.uniform(-0.05, 0.05), rng.uniform(0.20, 0.25), rng.uniform(0.85, 1.15), rng.uniform(0.75, 1.0))

    # North-South spine flagstones
    for j in range(28):
        fz = -5.30 + j * 0.54
        if abs(fz - az) < 2.55:
            continue
        for col_i in (-1, 0, 1):
            place_flagstone(0.12 + col_i * 0.52 + rng.uniform(-0.06, 0.06), fz + rng.uniform(-0.05, 0.05), rng.uniform(0.22, 0.29), rng.uniform(0.75, 1.0), rng.uniform(0.85, 1.15))

    # Northern building terrace flagstones
    for j in range(30):
        fx = -9.10 + j * 0.57
        if abs(fx - 0.12) < 0.9:
            continue
        for row in (-0.42, 0.38):
            place_flagstone(fx + rng.uniform(-0.05, 0.05), -2.47 + row + rng.uniform(-0.04, 0.04), rng.uniform(0.21, 0.27), rng.uniform(0.85, 1.15), rng.uniform(0.72, 0.95))

    # Kitchen branch flagstones (stop before kitchen doorway pad)
    for j in range(6):
        fx = 1.25 + j * 0.50
        for row in (-0.36, 0.36):
            place_flagstone(fx + rng.uniform(-0.04, 0.04), 2.75 + row + rng.uniform(-0.04, 0.04), rng.uniform(0.19, 0.24), 1.0, 0.85)

    # Path curb pebbles (Y <= 0.026m, strictly clear of farm plots)
    for i in range(130):
        px = rng.uniform(-9.5, 7.2)
        pz = rng.uniform(-3.6, 9.2)
        if not on_main_path(px, pz, margin=0.18):
            continue
        if in_farm_plot(px, pz, margin=0.12) or in_altar_plaza(px, pz, radius=2.50) or in_building_pad(px, pz, margin=0.0):
            continue
        pr = rng.uniform(0.038, 0.082)
        ph = rng.uniform(0.016, 0.024)
        col = rng.choice(["C59154", "FFE2A0", "ECBD75", "BFA583"])
        add_chamfer_disc(pr, ph, (px, ph * 0.5, pz), col, seg=5, rot_g=(0, rng.uniform(0, 3.14), 0), scale_xz=(1.0, 0.72), chamfer=0.005)


# ---------------------------------------------------------------------------
# 4. 8 Village Streetlamps
# ---------------------------------------------------------------------------
def build_streetlamps():
    for idx, (lx, lz) in enumerate(STREETLAMP_POS):
        # Dressed stone octagonal base plinth
        vk.add_cyl(0.175, 0.145, 0.36, (lx, 0.18, lz), "stone_dark", seg=8, bevel_caps=0.012)
        vk.add_cyl(0.160, 0.120, 0.07, (lx, 0.39, lz), "stone", seg=8, bevel_caps=0.008)
        # Tapered WroughtIron post
        vk.add_cyl(0.072, 0.056, 1.32, (lx, 1.08, lz), "WroughtIron", seg=8, bevel_caps=0.006)
        # StarBrass collar & cradle
        vk.add_cyl(0.110, 0.195, 0.08, (lx, 1.74, lz), "StarBrass", seg=6, bevel_caps=0.008)
        # Hexagonal Lantern glowing glass core
        vk.add_cyl(0.160, 0.182, 0.40, (lx, 1.98, lz), "Lantern", seg=6, bevel_caps=0.0)
        # 6 thin WroughtIron cage ribs
        for k in range(6):
            ang = k * math.pi / 3.0
            rx = lx + math.cos(ang) * 0.172
            rz = lz + math.sin(ang) * 0.172
            add_lean_box((0.020, 0.40, 0.020), (rx, 1.98, rz), "WroughtIron", rot_g=(0, ang, 0), bevel=0.002)
        # Sage-teal flared hexagonal cap
        vk.add_lathe([(0.0, 0.275), (0.09, 0.175), (0.20, 0.062)], (lx, 2.18, lz), "sea_teal", seg=6, smooth=False)
        # Golden StarBrass finial
        vk.add_cyl(0.055, 0.015, 0.10, (lx, 2.41, lz), "StarBrass", seg=6, bevel_caps=0.004)
        vk.add_sphere((0.042, 0.042, 0.042), (lx, 2.48, lz), "StarBrass", seg=8, rings=4)


# ---------------------------------------------------------------------------
# 5. Wooden Ranch Fences & Carved Directional Signpost
# ---------------------------------------------------------------------------
def build_fence_run(x0, z0, n_bays, along_x=True, step=1.10, seed=0):
    rng = random.Random(seed)
    for i in range(n_bays + 1):
        px = x0 + i * step * (1 if along_x else 0)
        pz = z0 + i * step * (0 if along_x else 1)
        tilt_x = rng.uniform(-0.018, 0.018)
        tilt_z = rng.uniform(-0.018, 0.018)
        add_lean_box((0.135, 0.78, 0.135), (px, 0.39, pz), "oak", rot_g=(tilt_x, 0, tilt_z), bevel=0.012)
        add_lean_box((0.175, 0.075, 0.175), (px, 0.80, pz), "honey_wood", rot_g=(tilt_x, 0, tilt_z), bevel=0.010)
        if i < n_bays:
            rx = px + step * 0.5 * (1 if along_x else 0)
            rz = pz + step * 0.5 * (0 if along_x else 1)
            sx = step + 0.02 if along_x else 0.068
            sz = 0.068 if along_x else step + 0.02
            for ry, col in ((0.27, "oak"), (0.57, "honey_wood")):
                add_lean_box((sx, 0.115, sz), (rx, ry, rz), col, bevel=0.008)


def build_fences_and_signpost():
    # West & South farm perimeter fences (outside plots & clear of streetlamps)
    build_fence_run(-10.48, -1.55, 8, along_x=False, step=1.08, seed=501)
    build_fence_run(-10.40, 7.63, 8, along_x=True, step=1.08, seed=502)
    # Southern kitchen garden fence (Z=6.32, strictly south of kitchen clear pad Z<=6.00)
    build_fence_run(2.35, 6.32, 3, along_x=True, step=1.10, seed=503)
    # Northern pasture fences behind buildings (Z=-8.25, clear of hall [-3.18..2.32])
    build_fence_run(-10.25, -8.25, 5, along_x=True, step=1.08, seed=504)
    build_fence_run(3.15, -8.25, 5, along_x=True, step=1.08, seed=505)

    # Carved directional wooden signpost at (6.85, 0, -1.65)
    sx, sz = 6.85, -1.65
    vk.add_cyl(0.16, 0.13, 0.22, (sx, 0.11, sz), "stone_mid", seg=8, bevel_caps=0.01)
    add_lean_box((0.11, 1.62, 0.11), (sx, 0.81, sz), "cedar", bevel=0.012)
    add_lean_box((0.15, 0.06, 0.15), (sx, 1.64, sz), "honey_wood", bevel=0.008)

    # Two directional boards (kept <= 0.78m wide so well clear of lamp at 7.41, -1.73)
    # Upper board: sage-teal pointing west (-X) toward Altar & Farm
    add_lean_box((0.76, 0.24, 0.058), (sx - 0.06, 1.46, sz + 0.08), "sea_teal", rot_g=(0, 0.10, 0), bevel=0.008)
    add_lean_box((0.16, 0.16, 0.056), (sx - 0.44, 1.46, sz + 0.12), "sea_teal", rot_g=(0, 0.10, math.pi * 0.25), bevel=0.006)
    add_lean_box((0.52, 0.045, 0.02), (sx - 0.04, 1.46, sz + 0.115), "ivory", rot_g=(0, 0.10, 0), bevel=0.004)

    # Lower board: warm oak pointing north (-Z) toward Barn & Hall
    add_lean_box((0.68, 0.22, 0.058), (sx - 0.02, 1.15, sz + 0.08), "oak", rot_g=(0, -0.35, 0), bevel=0.008)
    add_lean_box((0.15, 0.15, 0.056), (sx - 0.36, 1.15, sz + 0.20), "oak", rot_g=(0, -0.35, math.pi * 0.25), bevel=0.006)
    add_lean_box((0.44, 0.042, 0.02), (sx - 0.02, 1.15, sz + 0.11), "cream", rot_g=(0, -0.35, 0), bevel=0.004)


# ---------------------------------------------------------------------------
# 6. Riverbank Boulders, Pebbles, Reeds/Cattails, Lily Pads & Lotus Blossoms
# ---------------------------------------------------------------------------
def build_river_flora():
    rng = random.Random(606)

    # Mossy riverbank boulders along stream lips (skipping bridge zone |z| < 1.7)
    for i in range(44):
        rz = -20.5 + i * 0.94 + rng.uniform(-0.2, 0.2)
        if abs(rz) < 1.75:
            continue
        side = -1 if i % 2 == 0 else 1
        lw, le = stream_lips(rz)
        bx = (lw if side < 0 else le) + side * rng.uniform(-0.14, 0.22)
        by = rng.uniform(-0.16, 0.02)
        rad = rng.uniform(0.18, 0.36)
        col = rng.choice(["7E8274", "929382", "A5A18B", "6C8558"])
        vk.add_sphere((rad, rad * 0.65, rad * 1.15), (bx, by, rz), col, seg=7, rings=5, noise=0.14, seed=700 + i, smooth=False)

    # Smooth river pebbles on riverbed (Y ~ -0.66m)
    for i in range(36):
        rz = -19.5 + i * 1.12 + rng.uniform(-0.3, 0.3)
        cx = stream_x(rz) + rng.uniform(-0.75, 0.75)
        rad = rng.uniform(0.08, 0.18)
        col = rng.choice(["7E7A6E", "9B9482", "686D63"])
        vk.add_sphere((rad * 1.2, rad * 0.42, rad), (cx, -0.66, rz), col, seg=6, rings=4, noise=0.08, seed=800 + i, smooth=True)

    # Reeds & cattails along both banks
    for i in range(18):
        rz = -18.5 + i * 2.15 + rng.uniform(-0.35, 0.35)
        if abs(rz) < 1.95:
            continue
        side = -1 if i % 2 == 0 else 1
        lw, le = stream_lips(rz)
        rx = (lw if side < 0 else le) + side * rng.uniform(0.08, 0.28)
        # 4 reed blades per clump
        for b in range(4):
            bx = rx + rng.uniform(-0.12, 0.12)
            bz = rz + rng.uniform(-0.14, 0.14)
            h = rng.uniform(0.45, 0.78)
            col = rng.choice(["548C43", "659E4D", "4B8140"])
            add_lean_box((0.036, h, 0.028), (bx, h * 0.45 - 0.06, bz), col, rot_g=(rng.uniform(-0.14, 0.14), rng.uniform(0, 3.14), rng.uniform(-0.18, 0.18)), bevel=0.004, smooth=False)
        # 2 cattails per clump
        for c_i in range(2):
            cx_c = rx + rng.uniform(-0.10, 0.10)
            cz_c = rz + rng.uniform(-0.10, 0.10)
            ch = rng.uniform(0.62, 0.85)
            vk.add_cyl(0.011, 0.009, ch, (cx_c, ch * 0.5 - 0.08, cz_c), "5E9448", seg=5, bevel_caps=0.0)
            vk.add_cyl(0.026, 0.024, 0.14, (cx_c, ch - 0.14, cz_c), "6E3D26", seg=6, bevel_caps=0.005)

    # Floating 3D lily pads & pink lotus blossoms (Y ~ -0.22m, near sheltered bank eddies)
    lotus_zs = [-14.2, -10.8, -7.4, -5.6, -3.5, 3.3, 5.2, 6.8, 8.6, 11.4, 14.8, 17.5]
    for idx, lz in enumerate(lotus_zs):
        side = -1 if idx % 2 == 0 else 1
        cx = stream_x(lz) + side * rng.uniform(0.68, 0.96)
        # Primary lily pad
        add_chamfer_disc(0.22, 0.024, (cx, -0.22, lz), "5CAA6A", seg=9, scale_xz=(1.0, 0.92), chamfer=0.004, smooth=True)
        # Secondary smaller lily pad
        add_chamfer_disc(0.15, 0.022, (cx + side * 0.16, -0.222, lz + 0.24), "82B961", seg=8, scale_xz=(0.95, 1.05), chamfer=0.004, smooth=True)
        # Sculpted 3D pink lotus blossom on top of pad
        lx, ly, lz_p = cx - side * 0.03, -0.185, lz + 0.02
        for p_i in range(6):
            ang = p_i * math.pi / 3.0 + (0.25 if idx % 2 else 0.0)
            px = lx + math.cos(ang) * 0.048
            pz = lz_p + math.sin(ang) * 0.048
            vk.add_sphere((0.046, 0.028, 0.026), (px, ly, pz), "FFB4CB" if p_i % 2 == 0 else "F79DB3", rot_g=(0, -ang, 0.35), seg=6, rings=4)
        vk.add_sphere((0.028, 0.026, 0.028), (lx, ly + 0.018, lz_p), "wheat_gold", seg=6, rings=4)


# ---------------------------------------------------------------------------
# 7. Flowerbeds, Grass Blade Clusters, Fallen Pine Cones
# ---------------------------------------------------------------------------
def add_lean_flower_cluster(base_g, radius=0.45, tone=0, seed=0):
    """Lush 3D flower cluster (~340 tris) for garden accents."""
    bx, by, bz = base_g
    rng = random.Random(seed)
    petals = [["FFAD2B", "FFF1C8", "F17660"], ["F37D9A", "B88AD9", "FFDAD8"]][tone % 2]
    for i in range(5):
        ang = i * 2.0 * math.pi / 5.0 + rng.uniform(-0.2, 0.2)
        dx, dz = math.cos(ang) * radius * 0.45, math.sin(ang) * radius * 0.45
        vk.add_sphere(
            (radius * 0.34, radius * 0.22, radius * 0.28),
            (bx + dx, by + radius * 0.16, bz + dz),
            ["3A834B", "5B973B", "659C4D"][i % 3],
            seg=6,
            rings=4,
            noise=0.10,
            seed=seed + i,
        )
        fx = bx + dx * 1.15
        fz = bz + dz * 1.15
        fy = by + radius * 0.38
        vk.add_sphere((0.075, 0.036, 0.075), (fx, fy, fz), petals[i % 3], seg=6, rings=4)
        vk.add_sphere((0.028, 0.024, 0.028), (fx, fy + 0.02, fz), "wheat_gold", seg=5, rings=3)


def build_meadow_details():
    rng = random.Random(707)

    # 4 Hero flower clumps near plaza & bridge approaches
    hero_spots = [
        (3.15, -1.35, 0.40, 0),
        (-2.15, 1.35, 0.38, 1),
        (7.75, -2.55, 0.42, 1),
        (-10.85, -3.55, 0.42, 0),
    ]
    for i, (fx, fz, rad, tone) in enumerate(hero_spots):
        if is_prop_clear(fx, fz, prop_r=rad):
            vk.add_flower_clump((fx, 0.0, fz), radius=rad, tone=tone, seed=900 + i)

    # 16 Lean garden flower clusters around village edges
    garden_spots = [
        (-10.95, 1.05), (-10.95, 4.75), (-10.60, 8.20), (-6.10, 8.45),
        (-1.60, 8.30), (2.05, 7.65), (6.90, 5.20), (2.25, 5.35),
        (-5.55, -6.40), (1.85, -6.10), (7.75, -2.95), (6.50, 7.25),
        (-11.10, -6.40), (1.95, 1.45), (12.95, -2.25), (12.95, 2.25),
    ]
    for i, (fx, fz) in enumerate(garden_spots):
        if is_prop_clear(fx, fz, prop_r=0.45):
            add_lean_flower_cluster((fx, 0.0, fz), radius=rng.uniform(0.45, 0.65), tone=i % 2, seed=950 + i)

    # 65 3D grass blade clusters across meadow lawns
    placed_grass = 0
    attempts = 0
    while placed_grass < 65 and attempts < 400:
        attempts += 1
        gx = rng.uniform(-14.5, 14.5)
        gz = rng.uniform(-9.0, 10.5)
        if not is_prop_clear(gx, gz, prop_r=0.22):
            continue
        gy = terrain_height(gx, gz)
        if abs(gy) > 0.05:
            continue
        col = rng.choice(["5E9746", "74A84E", "4E8842"])
        for b in range(3):
            yaw = b * 2.1 + rng.uniform(-0.3, 0.3)
            add_lean_box(
                (0.030, rng.uniform(0.14, 0.22), 0.022),
                (gx + math.cos(yaw) * 0.04, gy + 0.07, gz + math.sin(yaw) * 0.04),
                col,
                rot_g=(0.25, yaw, 0.18),
                bevel=0.003,
                smooth=False,
            )
        placed_grass += 1

    # Fallen pine cones under northern & western conifers
    cone_spots = [
        (-12.6, -7.8), (-13.2, -3.5), (-12.5, 2.4), (-13.0, 6.8),
        (-11.2, -9.6), (-7.0, -9.8), (-2.2, -9.7), (2.8, -9.8),
        (7.4, -9.7), (14.2, -6.5), (14.5, 4.5), (14.1, 8.2),
    ]
    for i, (cx, cz) in enumerate(cone_spots):
        for k in range(2):
            px = cx + rng.uniform(-0.45, 0.45)
            pz = cz + rng.uniform(-0.45, 0.45)
            if not is_prop_clear(px, pz, prop_r=0.12):
                continue
            py = terrain_height(px, pz)
            vk.add_lathe(
                [(0.0, 0.025), (0.04, 0.048), (0.09, 0.040), (0.14, 0.012)],
                (px, py + 0.025, pz),
                "6E432A",
                seg=6,
                rot_g=(1.35, rng.uniform(0, 6.28), 0.2),
                smooth=False,
            )


# ---------------------------------------------------------------------------
# 8. Multi-Tier Forest Framing (North, West, East, Low South)
# ---------------------------------------------------------------------------
def build_forest_framing():
    rng = random.Random(808)

    # 1) Northern Multi-Tier Forest (Z <= -10.4, completely clear of hall/buildings)
    for i in range(19):
        tx = -19.5 + i * 2.15 + rng.uniform(-0.35, 0.35)
        tz = -10.45 + rng.uniform(-0.45, 0.10)
        if abs(tx) < 4.2:
            tz = min(tz, -10.85)
        if in_river_channel(tx, tz, margin=1.6):
            continue
        ty = terrain_height(tx, tz) - 0.08
        pal = [1, 0, 2, 3, 0][i % 5]
        sc = rng.uniform(1.02, 1.38)
        if i % 3 == 0 and abs(tx) < 13.5:
            vk.add_tree_broadleaf((tx, ty, tz), scale=sc, palette_idx=pal, seed=1100 + i)
        else:
            add_lean_broadleaf((tx, ty, tz), scale=sc, palette_idx=pal, seed=1100 + i)

        # Conifer tier right behind
        cx = tx - 0.95 + rng.uniform(-0.3, 0.3)
        cz = -12.0 + rng.uniform(-0.6, 0.4)
        if not in_river_channel(cx, cz, margin=1.6):
            cy = terrain_height(cx, cz) - 0.10
            vk.add_tree_conifer((cx, cy, cz), height=rng.uniform(3.4, 5.2), seed=1200 + i)

    # Far northern hill treeline (Z in [-15.8, -13.5])
    for i in range(16):
        tx = -22.5 + i * 3.0 + rng.uniform(-0.4, 0.4)
        tz = -14.2 + rng.uniform(-1.0, 0.5)
        if in_river_channel(tx, tz, margin=1.8):
            continue
        ty = terrain_height(tx, tz) - 0.12
        if i % 3 == 0:
            add_lean_broadleaf((tx, ty, tz), scale=rng.uniform(1.05, 1.35), palette_idx=i % 2, seed=1300 + i)
        else:
            vk.add_tree_conifer((tx, ty, tz), height=rng.uniform(3.5, 4.7), seed=1350 + i)

    # Headwater mossy boulders where stream emerges from northern valley (Z ~ -21.5)
    hx = stream_x(-21.5)
    for k, (dx, dz, rad, col) in enumerate([
        (-1.1, -0.3, 0.75, "8D8771"), (1.1, -0.2, 0.80, "958C79"),
        (-0.3, -0.8, 0.68, "7E8274"), (0.5, -0.7, 0.62, "6C8558"),
    ]):
        vk.add_sphere((rad * 1.2, rad * 0.75, rad), (hx + dx, 0.15, -21.5 + dz), col, seg=7, rings=5, noise=0.14, seed=1390 + k, smooth=False)

    # 2) Western Forest Framing (X <= -12.4, Z in [-8.0, +10.5])
    for j in range(13):
        tz = -7.6 + j * 1.48 + rng.uniform(-0.25, 0.25)
        tx = -12.6 - rng.uniform(0.0, 1.8)
        ty = terrain_height(tx, tz) - 0.08
        pal = [0, 2, 1, 3][j % 4]
        if j % 3 == 0:
            vk.add_tree_broadleaf((tx, ty, tz), scale=rng.uniform(0.95, 1.32), palette_idx=pal, seed=1400 + j)
        else:
            add_lean_broadleaf((tx, ty, tz), scale=rng.uniform(0.95, 1.32), palette_idx=pal, seed=1400 + j)
        # Outer conifer row
        cx = tx - rng.uniform(1.8, 2.8)
        cz = tz - 0.6
        cy = terrain_height(cx, cz) - 0.10
        vk.add_tree_conifer((cx, cy, cz), height=rng.uniform(3.5, 5.0), seed=1450 + j)

    # 3) Eastern Forest Framing beyond river (X >= 13.5, skipping bridge Z in [-2.4, 2.4])
    for j in range(13):
        tz = -8.2 + j * 1.55 + rng.uniform(-0.25, 0.25)
        if abs(tz) < 2.35:
            continue
        tx = 13.65 + rng.uniform(0.0, 1.7)
        ty = terrain_height(tx, tz) - 0.08
        pal = [0, 1, 2, 3][j % 4]
        if j % 3 == 0:
            vk.add_tree_broadleaf((tx, ty, tz), scale=rng.uniform(1.0, 1.36), palette_idx=pal, seed=1500 + j)
        else:
            add_lean_broadleaf((tx, ty, tz), scale=rng.uniform(1.0, 1.34), palette_idx=pal, seed=1500 + j)
        cx = tx + rng.uniform(1.9, 2.9)
        cz = tz - 0.5
        cy = terrain_height(cx, cz) - 0.10
        vk.add_tree_conifer((cx, cy, cz), height=rng.uniform(3.5, 5.0), seed=1550 + j)

    # 4) Low South Framing Foliage (Z >= 10.8, keeping camera sightline clear!)
    south_shrubs = [
        (-11.8, 10.8, 0.85), (-9.2, 11.4, 0.60), (-6.4, 11.8, 0.50),
        (-3.2, 12.6, 0.45), (2.6, 12.6, 0.45), (6.2, 11.6, 0.55),
        (13.4, 10.8, 0.85), (15.2, 12.2, 1.00), (-13.6, 12.0, 1.00),
    ]
    for i, (sx, sz, sc) in enumerate(south_shrubs):
        sy = terrain_height(sx, sz) - 0.04
        if sc >= 0.85:
            add_lean_broadleaf((sx, sy, sz), scale=sc, palette_idx=i % 2, seed=1600 + i)
        else:
            # Multi-layered low sage/meadow flowering bush (zero sightline obstruction)
            pal = vk.TREE_PALETTES[i % 2]
            vk.add_sphere((0.55 * sc * 1.4, 0.36 * sc * 1.2, 0.52 * sc * 1.4), (sx, sy + 0.16, sz), pal[0], seg=7, rings=4, noise=0.10, seed=1650 + i)
            vk.add_sphere((0.40 * sc * 1.4, 0.30 * sc * 1.2, 0.38 * sc * 1.4), (sx + 0.22, sy + 0.18, sz - 0.12), pal[1], seg=6, rings=4, noise=0.10, seed=1670 + i)
            vk.add_sphere((0.36 * sc * 1.4, 0.28 * sc * 1.2, 0.36 * sc * 1.4), (sx - 0.20, sy + 0.17, sz + 0.10), pal[2], seg=6, rings=4, noise=0.10, seed=1690 + i)
            for b_i in range(3):
                ba = b_i * 2.1 + i
                bcol = ["FFB4CB", "FFE082", "FFF1C8"][(i + b_i) % 3]
                vk.add_sphere((0.06, 0.05, 0.06), (sx + math.cos(ba) * 0.22, sy + 0.32 * sc + 0.14, sz + math.sin(ba) * 0.20), bcol, seg=5, rings=3)


def main():
    vk.clear_scene()
    build_terrain()
    build_bridge()
    build_plaza_and_paths()
    build_streetlamps()
    build_fences_and_signpost()
    build_river_flora()
    build_meadow_details()
    build_forest_framing()
    tris, mats = vk.finalize_and_export("valley", OUT_GLB, OUT_BLEND)
    print(f"[DONE] valley.glb tris={tris} mats={mats}")


if __name__ == "__main__":
    main()

"""Group A Modeler for Stargrain Valley (星穗镇).

Generates all 14 P0 GLBs in `模型交付/A/` (plus `.blend` files in `模型交付/A/source/`)
and 4 optional second-batch GLBs in `模型交付/A/optional/`.

Usage:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/A/source/build_group_a.py"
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

import valley_kit as vk  # noqa: E402

OUT_A = "/Users/mac/Documents/all project/模拟/模型交付/A"
OUT_SRC = os.path.join(OUT_A, "source")
OUT_OPT = os.path.join(OUT_A, "optional")

CROP_GRID_XS = (-0.75, 0.0, 0.75)
CROP_GRID_ZS = (-0.70, 0.0, 0.70)


def _crop_centers():
    """Returns the 9 exact 3x3 crop grid coordinates (gx, gz)."""
    centers = []
    for gz in CROP_GRID_ZS:
        for gx in CROP_GRID_XS:
            centers.append((gx, gz))
    return centers


def _new_custom_bm_obj(name_prefix, bm, color_or_mat, shade_top=1.08, shade_bot=0.78, smooth=True):
    """Wraps a custom Godot-space-converted bmesh into a scene object via valley_kit."""
    return vk._new_obj(name_prefix, bm, (0, 0, 0), (0, 0, 0), color_or_mat, shade_top, shade_bot, 0.0, None, smooth)


def _set_bm_vertex_colors(mesh, bm, hex_per_face_fn, shade_top=1.06, shade_bot=0.80, force_up=False):
    """Creates a Pigment mesh whose faces carry custom per-face linear vertex colors."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if force_up:
        for f in bm.faces:
            if f.normal.z < 0.0:
                f.normal_flip()
    if not bm.loops.layers.uv:
        bm.loops.layers.uv.new("UVMap")
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.y * 0.5 + 0.5)

    bm.to_mesh(mesh)
    bm.free()

    mat = vk.get_material("Pigment")
    mesh.materials.append(mat)

    attr = mesh.color_attributes.get("Color")
    if attr is None:
        attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")

    for poly in mesh.polygons:
        hex_code = hex_per_face_fn(poly)
        br, bg, bb, _ = vk.hex_to_linear(vk.PALETTE.get(hex_code, hex_code))
        t = max(0.0, min(1.0, (poly.normal.z + 1.0) * 0.5))
        shade = shade_bot + (shade_top - shade_bot) * t
        r = max(0.0, min(1.0, br * shade))
        g = max(0.0, min(1.0, bg * shade))
        b = max(0.0, min(1.0, bb * shade))
        for li in poly.loop_indices:
            attr.data[li].color = (r, g, b, 1.0)
        poly.use_smooth = True


def _add_colored_bmesh(name_prefix, bm, hex_per_face_fn, shade_top=1.08, shade_bot=0.80, force_up=False):
    vk._PART_COUNTER += 1
    mesh = bpy.data.meshes.new(f"{name_prefix}_{vk._PART_COUNTER}_M")
    obj = bpy.data.objects.new(f"{name_prefix}_{vk._PART_COUNTER}", mesh)
    bpy.context.collection.objects.link(obj)
    _set_bm_vertex_colors(mesh, bm, hex_per_face_fn, shade_top, shade_bot, force_up=force_up)
    return obj


# ---------------------------------------------------------------------------
# 1 & 2. soil.glb and watered.glb (IDENTICAL outer frame & ridge bounds)
# ---------------------------------------------------------------------------
def _soil_height(gx, gz):
    """Deterministic height field (Godot Y) for the 3-ridge furrowed plot."""
    # Skirt falls cleanly inside timber planks (|gx| > 1.12 or |gz| > 1.09)
    edge_x = max(0.0, (abs(gx) - 1.06) / 0.11)
    edge_z = max(0.0, (abs(gz) - 1.04) / 0.10)
    edge_drop = min(1.0, max(edge_x, edge_z))

    # 3 ridges along Z centered at X in {-0.75, 0, +0.75} for Z in [-1.08, +1.08]
    ridge = 0.0
    for rx in CROP_GRID_XS:
        dx = abs(gx - rx)
        if dx < 0.34:
            # Smooth rounded ridge profile
            ridge = max(ridge, math.cos((dx / 0.34) * math.pi * 0.5) ** 1.35)

    # Taper ridge ends gently near Z = +-1.08
    z_env = 1.0
    if abs(gz) > 0.90:
        u = min(1.0, (abs(gz) - 0.90) / 0.20)
        z_env = math.cos(u * math.pi * 0.5) ** 1.2

    # 9 subtle planting mounds at exact crop centers
    mound = 0.0
    for cx, cz in _crop_centers():
        d = math.hypot(gx - cx, gz - cz)
        if d < 0.22:
            mound = max(mound, math.cos((d / 0.22) * math.pi * 0.5) ** 1.4)

    # Organic hand-tilled micro-ripples
    ripple = 0.005 * math.sin(gx * 16.0 + gz * 3.5) + 0.004 * math.cos(gz * 19.0 - gx * 4.0)

    base_y = 0.145
    gy = base_y + ridge * z_env * 0.095 + mound * 0.011 + ripple * (1.0 - edge_drop * 0.7)
    # Clamp exact ridge/mound peak around Y=0.250m and drop perimeter inside planks
    gy = gy * (1.0 - edge_drop * 0.65) + 0.05 * (edge_drop * 0.65)
    return min(0.250, max(0.04, gy))


def build_plot_base(watered=False):
    """Builds soil.glb or watered.glb with identical outer frame, brackets, and ridge coords."""
    vk.clear_scene()
    rng = random.Random(101)

    # Outer beveled honey-oak timber border frame (exact CSV bounds: X=+-1.267, Z=+-1.233, Y=0.004..0.283)
    plank_h = 0.214
    plank_y = 0.004 + plank_h * 0.5  # 0.111
    plank_t = 0.114
    # Side planks along Z
    for sx in (-1, 1):
        vk.add_box(
            (plank_t, plank_h, 2.34),
            (sx * 1.202, plank_y, 0.0),
            "honey_wood",
            bevel=0.014,
            bevel_seg=2,
            jitter=0.03,
            rng=rng,
        )
        # Decorative timber cap trim strip on side planks
        vk.add_box(
            (plank_t * 0.62, 0.024, 2.20),
            (sx * 1.202, 0.226, 0.0),
            "oak",
            bevel=0.006,
            bevel_seg=1,
        )
    # Front/back planks along X
    for sz in (-1, 1):
        vk.add_box(
            (2.40, plank_h, plank_t),
            (0.0, plank_y, sz * 1.168),
            "honey_wood",
            bevel=0.014,
            bevel_seg=2,
            jitter=0.03,
            rng=rng,
        )
        vk.add_box(
            (2.26, 0.024, plank_t * 0.62),
            (0.0, 0.226, sz * 1.168),
            "oak",
            bevel=0.006,
            bevel_seg=1,
        )

    # 4 notched corner posts (set exact outer bounds: +-1.267, 0.004..0.283, +-1.233)
    post_w = 0.134
    post_h = 0.279
    post_y = 0.004 + post_h * 0.5  # 0.1435 -> minY=0.004, maxY=0.283
    for sx in (-1, 1):
        for sz in (-1, 1):
            px = sx * 1.200  # +-1.267 outer edge
            pz = sz * 1.166  # +-1.233 outer edge
            vk.add_box(
                (post_w, post_h, post_w),
                (px, post_y, pz),
                "oak",
                bevel=0.014,
                bevel_seg=1,
            )
            # Notched cap finial on corner post (slightly inset so maxY stays 0.283)
            vk.add_box(
                (post_w * 0.72, 0.022, post_w * 0.72),
                (px, 0.272, pz),
                "cedar",
                bevel=0.005,
                bevel_seg=1,
            )
            # Small AgedCopper corner L-brackets & rivets (strictly within +-1.267 / +-1.233)
            vk.add_box(
                (post_w * 0.96, 0.040, 0.020),
                (px, 0.175, pz + sz * (post_w * 0.42)),
                "AgedCopper",
                bevel=0.003,
                bevel_seg=1,
            )
            vk.add_box(
                (0.020, 0.040, post_w * 0.96),
                (px + sx * (post_w * 0.42), 0.175, pz),
                "AgedCopper",
                bevel=0.003,
                bevel_seg=1,
            )
            # Tiny top corner copper strap
            vk.add_box(
                (0.052, 0.016, 0.052),
                (px + sx * 0.030, 0.274, pz + sz * 0.030),
                "AgedCopper",
                bevel=0.003,
                bevel_seg=1,
            )

    # Mid-plank wooden pegs along exterior faces
    for sz in (-1, 1):
        for px in (-0.65, 0.0, 0.65):
            vk.add_cyl(0.014, 0.014, 0.020, (px, 0.12, sz * 1.224), "cedar", seg=6, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.0)
    for sx in (-1, 1):
        for pz in (-0.62, 0.0, 0.62):
            vk.add_cyl(0.014, 0.014, 0.020, (sx * 1.258, 0.12, pz), "cedar", seg=6, rot_g=(0, 0, math.pi * 0.5), bevel_caps=0.0)

    # Sculpted furrowed soil bed mesh (30 x 26 grid -> ~1,560 tris)
    nx, nz = 30, 26
    x_min, x_max = -1.16, 1.16
    z_min, z_max = -1.13, 1.13
    bm = bmesh.new()
    grid_verts = []
    for iz in range(nz + 1):
        gz = z_min + (z_max - z_min) * (iz / nz)
        row = []
        for ix in range(nx + 1):
            gx = x_min + (x_max - x_min) * (ix / nx)
            gy = _soil_height(gx, gz)
            row.append(bm.verts.new(vk.g2b(gx, gy, gz)))
        grid_verts.append(row)

    for iz in range(nz):
        for ix in range(nx):
            v00 = grid_verts[iz][ix]
            v10 = grid_verts[iz][ix + 1]
            v11 = grid_verts[iz + 1][ix + 1]
            v01 = grid_verts[iz + 1][ix]
            bm.faces.new((v00, v01, v11, v10))

    if watered:
        _new_custom_bm_obj("WetSoilBed", bm, "WetLoam", shade_top=1.04, shade_bot=0.84, smooth=True)
    else:
        def soil_face_hex(poly):
            # Blender Z = Godot Y
            z_h = poly.center.z
            if z_h < 0.165:
                return "soil_dry_dark"
            if z_h > 0.228:
                return "AB673C"
            return "soil_dry"

        _add_colored_bmesh("DrySoilBed", bm, soil_face_hex, shade_top=1.08, shade_bot=0.78)

    # Soil clods & tiny pebbles tucked along ridges & furrows (identical coordinates for soil & watered)
    clod_rng = random.Random(202)
    for k in range(20):
        # Place clods along ridge flanks & furrow edges (avoid exact crop centers)
        rx = CROP_GRID_XS[k % 3] + clod_rng.choice([-1, 1]) * clod_rng.uniform(0.14, 0.27)
        rz = clod_rng.uniform(-0.98, 0.98)
        ry = _soil_height(rx, rz)
        rad = clod_rng.uniform(0.022, 0.042)
        mat_clod = "WetLoam" if watered else ("soil_dry_dark" if k % 2 == 0 else "soil_dry")
        vk.add_sphere(
            (rad * 1.15, rad * 0.72, rad),
            (rx, ry + rad * 0.22, rz),
            mat_clod,
            seg=6,
            rings=4,
            noise=0.22,
            seed=300 + k,
            smooth=False,
        )

    for k in range(12):
        # Tiny smooth pebbles in the furrows between ridges
        fx = (-0.375 if k % 2 == 0 else 0.375) + clod_rng.uniform(-0.08, 0.08)
        fz = clod_rng.uniform(-0.95, 0.95)
        fy = _soil_height(fx, fz)
        pr = clod_rng.uniform(0.018, 0.032)
        mat_peb = "WetLoam" if watered else ("stone_mid" if k % 2 == 0 else "stone_dark")
        vk.add_sphere(
            (pr * 1.2, pr * 0.65, pr),
            (fx, fy + pr * 0.18, fz),
            mat_peb,
            seg=6,
            rings=4,
            rot_g=(0, clod_rng.uniform(0, 3.14), 0),
            noise=0.10,
            seed=400 + k,
            smooth=True,
        )

    name = "watered" if watered else "soil"
    return vk.finalize_and_export(
        name,
        os.path.join(OUT_A, f"{name}.glb"),
        os.path.join(OUT_SRC, f"{name}.blend"),
    )


# ---------------------------------------------------------------------------
# 3. meadow.glb
# ---------------------------------------------------------------------------
def _meadow_height(gx, gz):
    """Gentle rolling mossy turf mound inside plot footprint."""
    nx = abs(gx) / 1.26
    nz = abs(gz) / 1.23
    edge = max(nx, nz)
    drop = max(0.0, (edge - 0.78) / 0.22)
    h = 0.065 + 0.035 * math.cos(gx * 1.4) * math.cos(gz * 1.4) + 0.018 * math.sin(gx * 3.8 + gz * 2.1)
    if drop > 0.0:
        h = h * (1.0 - drop * 0.85) - 0.072 * (drop ** 1.4)
    return max(-0.072, h)


def _add_meadow_flower_clump(base_g, radius=0.28, tone=0, seed=0):
    """Low-poly 3D cupped foliage + 4 stems + 5-petal wildflower blossoms (~350 tris)."""
    bx, by, bz = base_g
    rng = random.Random(seed)
    petals_pal = [
        ["FFAD2B", "FFF1C8", "F17660"],
        ["F37D9A", "B88AD9", "FFDAD8"],
    ][tone % 2]
    for i in range(4):
        ang = i * math.pi * 0.5 + rng.uniform(-0.25, 0.25)
        dx, dz = math.cos(ang) * radius * 0.48, math.sin(ang) * radius * 0.48
        vk.add_leaf_3d(
            (bx + dx * 0.25, by + 0.015, bz + dz * 0.25),
            ang,
            0.38,
            radius * 0.64,
            radius * 0.36,
            0.018,
            0.20,
            ["3A834B", "5B973B", "659C4D"][i % 3],
            seg_len=2,
        )
        fx = bx + dx * 1.12 + rng.uniform(-0.03, 0.03)
        fz = bz + dz * 1.12 + rng.uniform(-0.03, 0.03)
        fy = by + radius * 0.45
        vk.add_tube_path([(bx + dx * 0.45, by + 0.015, bz + dz * 0.45), (fx, fy, fz)], 0.010, "sage", seg=4)
        p_col = petals_pal[i % 3]
        vk.add_star_3d((fx, fy, fz), 0.056 * radius / 0.28, 0.022 * radius / 0.28, 0.018, 5, p_col, rot_g=(math.pi * 0.5, rng.uniform(0, 3.14), 0))
        vk.add_sphere((0.020, 0.016, 0.020), (fx, fy + 0.010, fz), "wheat_gold", seg=5, rings=3)


def build_meadow():
    vk.clear_scene()
    rng = random.Random(505)

    # Mossy turf base (20 x 18 sculpted grid, matching plot footprint +-1.26 x +-1.23, minY ~ -0.072)
    nx, nz = 20, 18
    bm = bmesh.new()
    verts = []
    for iz in range(nz + 1):
        gz = -1.23 + 2.46 * (iz / nz)
        row = []
        for ix in range(nx + 1):
            gx = -1.26 + 2.52 * (ix / nx)
            gy = _meadow_height(gx, gz)
            row.append(bm.verts.new(vk.g2b(gx, gy, gz)))
        verts.append(row)
    for iz in range(nz):
        for ix in range(nx):
            bm.faces.new((verts[iz][ix], verts[iz][ix + 1], verts[iz + 1][ix + 1], verts[iz + 1][ix]))

    def turf_hex(poly):
        z_h = poly.center.z
        if z_h < 0.01:
            return "pine"
        if z_h > 0.085:
            return "meadow"
        return "sage"

    _add_colored_bmesh("TurfBase", bm, turf_hex, shade_top=1.08, shade_bot=0.78, force_up=True)

    # Low weathered moss-capped tree stump (~0.38m tall) with tiny toadstools
    sx, sz = -0.58, -0.44
    sy = _meadow_height(sx, sz) - 0.02
    vk.add_lathe(
        [(0.0, 0.26), (0.08, 0.19), (0.22, 0.16), (0.37, 0.155)],
        (sx, sy, sz),
        "bark",
        seg=10,
        jitter=0.07,
        rng=rng,
        smooth=True,
    )
    # Flared root spurs
    for k in range(4):
        ang = k * math.pi * 0.5 + 0.4
        vk.add_tube_path(
            [(sx + math.cos(ang) * 0.14, sy + 0.11, sz + math.sin(ang) * 0.14),
             (sx + math.cos(ang) * 0.30, sy + 0.01, sz + math.sin(ang) * 0.30)],
            [0.055, 0.020],
            "bark",
            seg=6,
        )
    # Cut wood top + growth rings
    vk.add_cyl(0.142, 0.142, 0.022, (sx, sy + 0.375, sz), "honey_wood", seg=10, bevel_caps=0.004)
    vk.add_cyl(0.088, 0.088, 0.024, (sx, sy + 0.377, sz), "cream", seg=10, bevel_caps=0.003)
    # Moss cap draping one side of stump
    vk.add_sphere((0.12, 0.045, 0.10), (sx - 0.05, sy + 0.385, sz + 0.04), "meadow", seg=8, rings=4, noise=0.14, seed=11)
    vk.add_sphere((0.08, 0.05, 0.07), (sx - 0.14, sy + 0.25, sz + 0.06), "sage", seg=7, rings=4, noise=0.15, seed=12)

    # 3 tiny toadstools nestled by stump roots
    toad_specs = [(0.24, 0.05, 0.14, 0.075), (0.28, 0.04, 0.21, 0.055), (-0.21, 0.04, 0.22, 0.060)]
    for ti, (dx, dy, dz, th) in enumerate(toad_specs):
        tx, tz = sx + dx, sz + dz
        ty = _meadow_height(tx, tz)
        vk.add_cyl(0.012, 0.009, th, (tx, ty + th * 0.5, tz), "ivory", seg=6, bevel_caps=0.002)
        vk.add_sphere((0.036, 0.020, 0.036), (tx, ty + th, tz), "terracotta_light" if ti == 0 else "apricot", seg=8, rings=4)
        vk.add_sphere((0.008, 0.006, 0.008), (tx + 0.012, ty + th + 0.016, tz + 0.01), "ivory", seg=5, rings=3)

    # Low rustic wooden plot signpost (<= 0.76m tall, keeping sightlines clear)
    px, pz = 0.68, -0.52
    py = _meadow_height(px, pz)
    post_h = 0.62
    vk.add_box((0.075, post_h, 0.075), (px, py + post_h * 0.5 - 0.02, pz), "cedar", rot_g=(0, 0.18, 0.02), bevel=0.008, bevel_seg=1)
    vk.add_box((0.095, 0.028, 0.095), (px, py + post_h - 0.015, pz), "oak", rot_g=(0, 0.18, 0.02), bevel=0.005, bevel_seg=1)
    # Angled signpost board facing +Z / Game 3/4
    vk.add_box((0.44, 0.17, 0.042), (px + 0.04, py + 0.45, pz + 0.05), "honey_wood", rot_g=(-0.05, -0.22, -0.04), bevel=0.008, bevel_seg=1)
    vk.add_box((0.36, 0.085, 0.048), (px + 0.04, py + 0.45, pz + 0.054), "cream", rot_g=(-0.05, -0.22, -0.04), bevel=0.005, bevel_seg=1)
    # Tiny brass rivet on signpost
    vk.add_sphere((0.012, 0.012, 0.012), (px + 0.04, py + 0.45, pz + 0.08), "StarBrass", seg=6, rings=3)

    # Smooth river stones
    stones = [
        (-0.82, 0.55, 0.14, "stone"),
        (-0.68, 0.68, 0.09, "stone_mid"),
        (0.44, 0.58, 0.12, "stone_dark"),
        (0.56, 0.48, 0.075, "stone"),
        (0.84, -0.28, 0.10, "stone_mid"),
        (-0.22, -0.78, 0.09, "stone_dark"),
    ]
    for idx, (rx, rz, rr, col) in enumerate(stones):
        ry = _meadow_height(rx, rz)
        vk.add_sphere((rr * 1.25, rr * 0.62, rr), (rx, ry + rr * 0.25, rz), col, seg=7, rings=4, rot_g=(0, idx * 0.8, 0), noise=0.08, seed=60 + idx)

    # Varied 3D grass blade clumps (add_leaf_3d, seg_len=2)
    clump_centers = [
        (-0.88, -0.82), (-0.15, -0.88), (0.88, -0.76),
        (-0.92, 0.12), (0.08, -0.08), (0.90, 0.24),
        (-0.42, 0.82), (0.28, 0.84),
    ]
    grass_cols = ["5C9654", "7BA84F", "67AD47", "4C8A46"]
    for ci, (cx, cz) in enumerate(clump_centers):
        cy = _meadow_height(cx, cz)
        for bi in range(4):
            yaw = ci * 0.7 + bi * (math.pi * 0.5) + rng.uniform(-0.25, 0.25)
            pitch = rng.uniform(0.55, 1.05)
            length = rng.uniform(0.20, 0.34)
            vk.add_leaf_3d(
                (cx + math.cos(yaw) * 0.03, cy + 0.01, cz + math.sin(yaw) * 0.03),
                yaw,
                pitch,
                length,
                0.048,
                0.012,
                rng.uniform(0.18, 0.36),
                grass_cols[(ci + bi) % len(grass_cols)],
                seg_len=2,
            )

    # 3 multi-petal wildflower clumps
    for fi, (fx, fz, tone) in enumerate([(-0.18, 0.35, 0), (0.48, 0.08, 1), (-0.75, 0.25, 0)]):
        fy = _meadow_height(fx, fz)
        _add_meadow_flower_clump((fx, fy, fz), radius=0.28, tone=tone, seed=700 + fi)

    return vk.finalize_and_export(
        "meadow",
        os.path.join(OUT_A, "meadow.glb"),
        os.path.join(OUT_SRC, "meadow.blend"),
    )


# ---------------------------------------------------------------------------
# 4. sprout.glb & sample_sprout.glb
# ---------------------------------------------------------------------------
def _build_sprout_cluster(cx, cz, seed=0):
    rng = random.Random(seed)
    # 3 tender twin-stemmed sprouts per mound (~0.48 x 0.22 x 0.50m total footprint)
    offsets = [(0.0, 0.0, 1.0), (-0.145, 0.135, 0.86), (0.145, -0.135, 0.88)]
    for si, (ox, oz, sc) in enumerate(offsets):
        bx = cx + ox
        bz = cz + oz
        h = rng.uniform(0.135, 0.180) * sc
        lean_x = rng.uniform(-0.025, 0.025)
        lean_z = rng.uniform(-0.025, 0.025)
        # Tender green stem
        vk.add_tube_path(
            [(bx, 0.0, bz),
             (bx + lean_x * 0.45, h * 0.52, bz + lean_z * 0.45),
             (bx + lean_x, h * 0.88, bz + lean_z)],
            [0.012 * sc, 0.009 * sc, 0.007 * sc],
            "7BB84B",
            seg=6,
        )
        base_yaw = rng.uniform(0.0, math.pi * 2.0)
        top_x, top_y, top_z = bx + lean_x, h * 0.84, bz + lean_z
        # Opposite cupped 3D cotyledon leaves
        for side in (0, 1):
            yaw = base_yaw + side * math.pi + rng.uniform(-0.12, 0.12)
            vk.add_leaf_3d(
                (top_x, top_y, top_z),
                yaw,
                0.24,
                0.145 * sc,
                0.088 * sc,
                0.015 * sc,
                0.26,
                "86C94F" if side == 0 else "78BD47",
                seg_len=3,
            )
        # Smaller young upright true leaf emerging from center
        vk.add_leaf_3d(
            (top_x, top_y + 0.010, top_z),
            base_yaw + math.pi * 0.5,
            0.74,
            0.090 * sc,
            0.052 * sc,
            0.012 * sc,
            0.16,
            "9CD95F",
            seg_len=3,
        )


def build_sprout():
    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_sprout_cluster(cx, cz, seed=100 + idx)
    vk.finalize_and_export("sprout", os.path.join(OUT_A, "sprout.glb"), os.path.join(OUT_SRC, "sprout.blend"))

    vk.clear_scene()
    _build_sprout_cluster(0.0, 0.0, seed=100)
    vk.finalize_and_export("sample_sprout", os.path.join(OUT_A, "sample_sprout.glb"), os.path.join(OUT_SRC, "sample_sprout.blend"))


# ---------------------------------------------------------------------------
# 5. wheat.glb, sample_wheat.glb, optional/wheat_young.glb
# ---------------------------------------------------------------------------
def _add_wheat_ear(base_g, dir_vec_g, length, radius, color_hex, awns=True):
    """Sculpts a plump multi-tiered wheat grain ear + tapering awns oriented along dir_vec_g."""
    d_b = vk.g2b(*dir_vec_g).normalized()
    up_ref = Vector((0, 0, 1)) if abs(d_b.z) < 0.92 else Vector((1, 0, 0))
    side_u = d_b.cross(up_ref).normalized()
    side_v = d_b.cross(side_u).normalized()
    origin = vk.g2b(*base_g)

    bm = bmesh.new()
    # 4 plump staggered grain tiers along the ear axis
    tiers = 4
    for t in range(tiers):
        u0 = (t / tiers) * length * 0.85
        u1 = ((t + 1.05) / tiers) * length * 0.96
        um = (u0 + u1) * 0.5
        tw = radius * (0.85 if t == 0 else (1.15 if t in (1, 2) else 0.72))
        rot_ang = (t % 2) * (math.pi * 0.25)
        for k in range(2):
            ang = rot_ang + k * math.pi * 0.5
            axis_dir = side_u * math.cos(ang) + side_v * math.sin(ang)
            perp_dir = -side_u * math.sin(ang) + side_v * math.cos(ang)
            # Diamond bipyramid spikelet
            vb = bm.verts.new(origin + d_b * u0)
            vt = bm.verts.new(origin + d_b * u1)
            v_l = bm.verts.new(origin + d_b * um + axis_dir * tw)
            v_r = bm.verts.new(origin + d_b * um - axis_dir * tw)
            v_f = bm.verts.new(origin + d_b * um + perp_dir * (tw * 0.72))
            v_b = bm.verts.new(origin + d_b * um - perp_dir * (tw * 0.72))
            ring = (v_l, v_f, v_r, v_b)
            for ri in range(4):
                r_next = ring[(ri + 1) % 4]
                bm.faces.new((vb, r_next, ring[ri]))
                bm.faces.new((vt, ring[ri], r_next))

    if awns:
        # 2 crisp tapering awns extending beyond the tip
        for s in (-1, 1):
            a_base = origin + d_b * (length * 0.78) + side_u * (s * radius * 0.35)
            a_tip = origin + d_b * (length * 1.24) + side_u * (s * radius * 0.72) + Vector((0, 0, -0.010))
            v0 = bm.verts.new(a_base - side_v * 0.004)
            v1 = bm.verts.new(a_base + side_v * 0.004)
            v2 = bm.verts.new(a_base + side_u * (s * 0.006))
            vt = bm.verts.new(a_tip)
            bm.faces.new((v0, v1, vt))
            bm.faces.new((v1, v2, vt))
            bm.faces.new((v2, v0, vt))
            bm.faces.new((v0, v2, v1))

    _new_custom_bm_obj("WheatEar", bm, color_hex, shade_top=1.10, shade_bot=0.80, smooth=False)


def _build_wheat_cluster(cx, cz, num_stalks=5, young=False, seed=0):
    rng = random.Random(seed)
    h_scale = 0.62 if young else 1.0
    stalk_col = "69AB48" if young else "D49B35"
    leaf_cols = ("5D9E43", "77B84F") if young else ("C29C38", "D8B64B")
    ear_cols = ("8CC754", "A2D468") if young else ("F2C249", "F7D463")

    for i in range(num_stalks):
        ang = (2.0 * math.pi * i / num_stalks) + rng.uniform(-0.22, 0.22)
        r0 = rng.uniform(0.012, 0.042)
        r1 = rng.uniform(0.085, 0.155) * (0.80 if young else 1.0)
        h = rng.uniform(0.90, 1.12) * h_scale
        nod_drop = rng.uniform(0.04, 0.09) * h_scale

        dx, dz = math.cos(ang), math.sin(ang)
        p0 = (cx + dx * r0, 0.0, cz + dz * r0)
        p1 = (cx + dx * (r0 + (r1 - r0) * 0.30), h * 0.42, cz + dz * (r0 + (r1 - r0) * 0.30))
        p2 = (cx + dx * (r0 + (r1 - r0) * 0.72), h * 0.85, cz + dz * (r0 + (r1 - r0) * 0.72))
        p3 = (cx + dx * r1, h - nod_drop * 0.25, cz + dz * r1)
        p4 = (cx + dx * (r1 + 0.045), h - nod_drop, cz + dz * (r1 + 0.045))

        vk.add_tube_path(
            [p0, p1, p2, p3, p4],
            [0.013, 0.011, 0.009, 0.008, 0.007],
            stalk_col,
            seg=4,
        )

        # Arching ribbon leaf attached mid-stalk
        leaf_yaw = -ang + rng.uniform(-0.35, 0.35)
        vk.add_leaf_3d(
            p1,
            leaf_yaw,
            rng.uniform(0.62, 0.90),
            rng.uniform(0.24, 0.33) * (0.85 if young else 1.0),
            0.048,
            0.011,
            rng.uniform(0.38, 0.56),
            leaf_cols[i % 2],
            seg_len=2,
        )

        # Grain ear along final stalk segment
        ear_dir = (p4[0] - p3[0], p4[1] - p3[1], p4[2] - p3[2])
        _add_wheat_ear(
            p3,
            ear_dir,
            length=(0.14 if young else rng.uniform(0.16, 0.19)),
            radius=(0.018 if young else rng.uniform(0.025, 0.032)),
            color_hex=ear_cols[i % 2],
            awns=not young,
        )


def build_wheat():
    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_wheat_cluster(cx, cz, num_stalks=5, young=False, seed=200 + idx)
    vk.finalize_and_export("wheat", os.path.join(OUT_A, "wheat.glb"), os.path.join(OUT_SRC, "wheat.blend"))

    vk.clear_scene()
    _build_wheat_cluster(0.0, 0.0, num_stalks=7, young=False, seed=200)
    vk.finalize_and_export("sample_wheat", os.path.join(OUT_A, "sample_wheat.glb"), os.path.join(OUT_SRC, "sample_wheat.blend"))

    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_wheat_cluster(cx, cz, num_stalks=5, young=True, seed=250 + idx)
    vk.finalize_and_export("wheat_young", os.path.join(OUT_OPT, "wheat_young.glb"), os.path.join(OUT_SRC, "wheat_young.blend"))


# ---------------------------------------------------------------------------
# 6. carrot.glb, sample_carrot.glb, optional/carrot_young.glb
# ---------------------------------------------------------------------------
def _add_pinnate_frond(base_g, dir_yaw, pitch, length, color_hex):
    """Builds a compact closed 3D arching pinnate feathery carrot frond."""
    bm = bmesh.new()
    # Petiole segments + 3 pairs of angled V-shaped leaflets in local +X, +Z up
    seg = 4
    pts_x = [length * (i / seg) for i in range(seg + 1)]
    pts_z = [length * (math.sin((i / seg) * math.pi * 0.70) * 0.25 - 0.16 * ((i / seg) ** 2)) for i in range(seg + 1)]

    # Tapered square stem along pts
    rings = []
    for i in range(seg + 1):
        r = 0.008 * (1.0 - 0.55 * (i / seg))
        x, z = pts_x[i], pts_z[i]
        rings.append([
            bm.verts.new((x, -r, z)),
            bm.verts.new((x, 0.0, z + r)),
            bm.verts.new((x, r, z)),
            bm.verts.new((x, 0.0, z - r)),
        ])
    for i in range(seg):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(4):
            nk = (k + 1) % 4
            bm.faces.new((r0[k], r0[nk], r1[nk], r1[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])

    # 3 pairs of feathery 3D diamond leaflets along upper 65% of frond
    for li in (1, 2, 3):
        u = li / seg
        bx = pts_x[li]
        bz = pts_z[li]
        lw = length * (0.34 if li == 2 else 0.26)
        lf_w = lw * 0.36
        for side in (-1, 1):
            # Angled out and slightly forward + up
            v_root = bm.verts.new((bx, side * 0.004, bz))
            v_tip = bm.verts.new((bx + lw * 0.52, side * lw * 0.85, bz + lw * 0.24))
            v_mid_a = bm.verts.new((bx + lw * 0.35, side * lw * 0.36 - side * lf_w * 0.35, bz + lw * 0.16 + 0.008))
            v_mid_b = bm.verts.new((bx + lw * 0.15, side * lw * 0.52 + side * lf_w * 0.45, bz + lw * 0.16 + 0.008))
            v_mid_bot = bm.verts.new((bx + lw * 0.25, side * lw * 0.44, bz + lw * 0.08 - 0.007))
            # Closed tetrahedron-diamond leaflet
            bm.faces.new((v_root, v_mid_a, v_tip, v_mid_b) if side > 0 else (v_root, v_mid_b, v_tip, v_mid_a))
            if side > 0:
                bm.faces.new((v_root, v_mid_bot, v_mid_a))
                bm.faces.new((v_mid_a, v_mid_bot, v_tip))
                bm.faces.new((v_tip, v_mid_bot, v_mid_b))
                bm.faces.new((v_mid_b, v_mid_bot, v_root))
            else:
                bm.faces.new((v_root, v_mid_b, v_mid_bot))
                bm.faces.new((v_mid_b, v_mid_bot, v_tip))
                bm.faces.new((v_tip, v_mid_bot, v_mid_a))
                bm.faces.new((v_mid_a, v_mid_bot, v_root))

    # Terminal leaflet at frond tip so ends look lush and feathery
    tx = pts_x[-1]
    tz = pts_z[-1]
    tl = length * 0.18
    v_r = bm.verts.new((pts_x[-2], 0.0, pts_z[-2]))
    v_t = bm.verts.new((tx + tl * 0.45, 0.0, tz + tl * 0.12))
    v_l = bm.verts.new((tx, -tl * 0.34, tz + 0.008))
    v_ri = bm.verts.new((tx, tl * 0.34, tz + 0.008))
    v_b = bm.verts.new((tx, 0.0, tz - 0.008))
    bm.faces.new((v_r, v_ri, v_t, v_l))
    bm.faces.new((v_r, v_l, v_b))
    bm.faces.new((v_l, v_t, v_b))
    bm.faces.new((v_t, v_ri, v_b))
    bm.faces.new((v_ri, v_r, v_b))

    rot_m = Euler((0.0, -pitch, dir_yaw), "XYZ").to_matrix()
    for v in bm.verts:
        v.co = rot_m @ v.co

    return vk._new_obj("Frond", bm, base_g, (0, 0, 0), color_hex, 1.10, 0.78, 0.0, None, True)


def _build_carrot_cluster(cx, cz, young=False, seed=0, full_detail=False):
    rng = random.Random(seed)
    if young:
        roots = [(0.0, 0.0, 1.0, 0.0)]
    elif full_detail:
        roots = [
            (0.0, 0.0, 1.0, 0.0),
            (-0.11, 0.09, 0.78, 0.08),
            (0.10, -0.08, 0.82, -0.07),
        ]
    else:
        roots = [
            (-0.04, -0.03, 1.0, 0.04),
            (0.09, 0.07, 0.80, -0.06),
        ]

    frond_cols = ("4B9B44", "65B34E", "7CC459")
    for ri, (ox, oz, sc, tilt) in enumerate(roots):
        rx = cx + ox
        rz = cz + oz
        h_root = (0.12 if young else 0.27) * sc
        r_max = (0.042 if young else 0.078) * sc

        # Sculpted conical carrot root shoulder planted into soil with horizontal root ring grooves
        profile = [
            (0.0, r_max * 0.62),
            (h_root * 0.25, r_max * 0.86),
            (h_root * 0.46, r_max * 0.96),
            (h_root * 0.56, r_max * 0.85),  # ring groove 1
            (h_root * 0.72, r_max * 1.00),
            (h_root * 0.82, r_max * 0.89),  # ring groove 2
            (h_root * 0.98, r_max * 0.44),
        ]
        vk.add_lathe(
            profile,
            (rx, 0.0, rz),
            "carrot_orange" if ri == 0 else "EC6E1C",
            seg=8,
            rot_g=(tilt, rng.uniform(0, 6.28), tilt * 0.5),
            smooth=True,
        )

        # Layered arching 3D pinnate feathery green fronds from crown
        n_fronds = 4 if ri == 0 else 3
        crown_y = h_root * 0.92
        for fi in range(n_fronds):
            yaw = (2.0 * math.pi * fi / n_fronds) + ri * 0.8 + rng.uniform(-0.2, 0.2)
            pitch = rng.uniform(0.82, 1.22)
            flen = (0.26 if young else rng.uniform(0.36, 0.44)) * sc
            _add_pinnate_frond((rx, crown_y, rz), yaw, pitch, flen, frond_cols[(fi + ri) % 3])


def build_carrot():
    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_carrot_cluster(cx, cz, young=False, seed=300 + idx, full_detail=False)
    vk.finalize_and_export("carrot", os.path.join(OUT_A, "carrot.glb"), os.path.join(OUT_SRC, "carrot.blend"))

    vk.clear_scene()
    _build_carrot_cluster(0.0, 0.0, young=False, seed=300, full_detail=True)
    vk.finalize_and_export("sample_carrot", os.path.join(OUT_A, "sample_carrot.glb"), os.path.join(OUT_SRC, "sample_carrot.blend"))

    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_carrot_cluster(cx, cz, young=True, seed=350 + idx, full_detail=False)
    vk.finalize_and_export("carrot_young", os.path.join(OUT_OPT, "carrot_young.glb"), os.path.join(OUT_SRC, "carrot_young.blend"))


# ---------------------------------------------------------------------------
# 7. tomato.glb, sample_tomato.glb, optional/tomato_young.glb
# ---------------------------------------------------------------------------
def _add_tomato_fruit(center_g, radius, color_hex, calyx_scale=1.0):
    """Plump oblate tomato topped by a crisp 5-point green star calyx."""
    cx, cy, cz = center_g
    # Tiny green pedicel stem
    vk.add_cyl(0.005, 0.004, 0.030, (cx, cy + radius * 0.90, cz), "4B8C43", seg=4, bevel_caps=0.0)
    # Plump slightly oblate glossy tomato body
    vk.add_sphere((radius, radius * 0.86, radius), (cx, cy, cz), color_hex, seg=8, rings=4, smooth=True)
    # 5-point green star calyx sitting on shoulder
    vk.add_star_3d(
        (cx, cy + radius * 0.78, cz),
        radius * 0.62 * calyx_scale,
        radius * 0.22 * calyx_scale,
        0.015,
        5,
        "3D7A38",
        rot_g=(math.pi * 0.5, 0.0, 0.0),
        smooth=False,
    )


def _add_yellow_blossom(center_g, scale=1.0):
    cx, cy, cz = center_g
    vk.add_star_3d((cx, cy, cz), 0.036 * scale, 0.014 * scale, 0.012 * scale, 5, "FFDA47", rot_g=(math.pi * 0.42, 0.0, 0.0), smooth=False)
    vk.add_sphere((0.010 * scale, 0.008 * scale, 0.010 * scale), (cx, cy + 0.005, cz), "E89B2D", seg=5, rings=3)


def _build_tomato_cluster(cx, cz, young=False, seed=0):
    rng = random.Random(seed)
    stake_h = 0.86 if young else 1.09

    # Tapered cedar support stakes (crossed A-frame / teepee) + twine lashings
    for side in (-1, 1):
        vk.add_cyl(
            0.022,
            0.013,
            stake_h,
            (cx + side * 0.08, stake_h * 0.5, cz + side * 0.03),
            "cedar",
            seg=6,
            rot_g=(side * 0.04, 0, side * 0.14),
            bevel_caps=0.0,
        )
    # Twine lashings at mid & upper crossing
    vk.add_cyl(0.036, 0.036, 0.028, (cx, stake_h * 0.72, cz), "cream", seg=6, bevel_caps=0.0)
    vk.add_cyl(0.042, 0.042, 0.024, (cx, stake_h * 0.40, cz), "cream", seg=6, bevel_caps=0.0)

    # Curling 3D climbing vine stem winding around stakes
    vine_pts = [
        (cx - 0.03, 0.0, cz + 0.02),
        (cx + 0.07, stake_h * 0.22, cz + 0.06),
        (cx + 0.05, stake_h * 0.45, cz - 0.06),
        (cx - 0.06, stake_h * 0.68, cz - 0.04),
        (cx - 0.04, stake_h * 0.88, cz + 0.05),
        (cx + 0.02, stake_h * 0.96, cz + 0.01),
    ]
    vk.add_tube_path(vine_pts, [0.017, 0.015, 0.013, 0.011, 0.009, 0.007], "468846", seg=5)

    # Lobed green foliage clusters
    leaf_cols = ("478C45", "5EA14C", "6AB355")
    for li in range(5):
        u = 0.22 + li * 0.14
        ly = stake_h * u
        yaw = li * 1.25 + rng.uniform(-0.22, 0.22)
        vk.add_leaf_3d(
            (cx + math.cos(-yaw) * 0.04, ly, cz + math.sin(-yaw) * 0.04),
            yaw,
            rng.uniform(0.12, 0.35),
            rng.uniform(0.24, 0.31),
            rng.uniform(0.12, 0.16),
            0.018,
            rng.uniform(0.22, 0.36),
            leaf_cols[li % 3],
            seg_len=2,
        )

    # Hanging clusters of tomatoes (or blossoms + green tomatoes for young)
    if young:
        for bi in range(3):
            ba = bi * 2.1 + 0.5
            _add_yellow_blossom((cx + math.cos(ba) * 0.14, 0.44 + bi * 0.12, cz + math.sin(ba) * 0.14), scale=1.0)
        for gi in range(2):
            ga = gi * 2.8 + 1.2
            _add_tomato_fruit((cx + math.cos(ga) * 0.12, 0.30 + gi * 0.14, cz + math.sin(ga) * 0.12), 0.040, "74B843")
    else:
        tomato_spots = [
            (0.13, 0.62, 0.11, 0.068, "tomato_red"),
            (-0.14, 0.52, 0.12, 0.064, "DE4B26"),
            (0.11, 0.36, -0.13, 0.066, "tomato_red"),
            (-0.12, 0.76, -0.10, 0.056, "F26E29"),
        ]
        for dx, ty, dz, tr, tcol in tomato_spots:
            _add_tomato_fruit((cx + dx, ty, cz + dz), tr, tcol)


def build_tomato():
    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_tomato_cluster(cx, cz, young=False, seed=400 + idx)
    vk.finalize_and_export("tomato", os.path.join(OUT_A, "tomato.glb"), os.path.join(OUT_SRC, "tomato.blend"))

    vk.clear_scene()
    _build_tomato_cluster(0.0, 0.0, young=False, seed=400)
    vk.finalize_and_export("sample_tomato", os.path.join(OUT_A, "sample_tomato.glb"), os.path.join(OUT_SRC, "sample_tomato.blend"))

    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_tomato_cluster(cx, cz, young=True, seed=450 + idx)
    vk.finalize_and_export("tomato_young", os.path.join(OUT_OPT, "tomato_young.glb"), os.path.join(OUT_SRC, "tomato_young.blend"))


# ---------------------------------------------------------------------------
# 8. pumpkin.glb, sample_pumpkin.glb, optional/pumpkin_young.glb
# ---------------------------------------------------------------------------
def _add_ribbed_pumpkin(center_g, radius, height, color_hex, ribs=9, yaw=0.0):
    """Builds a deeply 9-ribbed plump rounded pumpkin + gnarled twisted ridged woody stem."""
    cx, cy, cz = center_g
    bm = bmesh.new()
    u_seg = ribs * 3  # 27 radial segments: smooth rounded rib lobes + crisp deep creases
    v_rings = 5
    rings = []

    for iv in range(1, v_rings):
        phi = math.pi * iv / v_rings  # 0 (top) to pi (bottom)
        sin_p = math.sin(phi)
        cos_p = math.cos(phi)
        # Oblate pumpkin profile with top & bottom dimple
        y_local = (cos_p * 0.5 + 0.5) * height
        if iv == 1:
            y_local -= height * 0.06
        elif iv == v_rings - 1:
            y_local += height * 0.04

        ring = []
        for iu in range(u_seg):
            theta = 2.0 * math.pi * iu / u_seg + yaw
            # Rounded lobe (iu%3 in 0,1) and crisp crease (iu%3 == 2)
            mod = iu % 3
            if mod == 1:
                rib_k = 0.82  # deep rib groove
            else:
                rib_k = 1.00  # plump rounded rib shoulder
            rad = radius * sin_p * rib_k
            v = bm.verts.new((rad * math.cos(theta), -rad * math.sin(theta), y_local))
            ring.append(v)
        rings.append(ring)

    top_dimple = bm.verts.new((0.0, 0.0, height * 0.85))
    bot_dimple = bm.verts.new((0.0, 0.0, height * 0.03))

    for iu in range(u_seg):
        niu = (iu + 1) % u_seg
        bm.faces.new((top_dimple, rings[0][iu], rings[0][niu]))
        bm.faces.new((bot_dimple, rings[-1][niu], rings[-1][iu]))

    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for iu in range(u_seg):
            niu = (iu + 1) % u_seg
            bm.faces.new((r0[iu], r1[iu], r1[niu], r0[niu]))

    vk._new_obj("Pumpkin", bm, (cx, cy, cz), (0, 0, 0), color_hex, 1.08, 0.78, 0.0, None, True)

    # Gnarled twisted ridged woody stem
    stem_pts = [
        (cx, cy + height * 0.82, cz),
        (cx + math.cos(yaw) * radius * 0.08, cy + height * 0.98, cz + math.sin(yaw) * radius * 0.08),
        (cx + math.cos(yaw + 0.8) * radius * 0.18, cy + height * 1.15, cz + math.sin(yaw + 0.8) * radius * 0.18),
        (cx + math.cos(yaw + 1.4) * radius * 0.25, cy + height * 1.24, cz + math.sin(yaw + 1.4) * radius * 0.25),
    ]
    vk.add_tube_path(
        stem_pts,
        [radius * 0.20, radius * 0.13, radius * 0.095, radius * 0.065],
        "4D6B36",
        seg=5,
        smooth=False,
    )


def _add_tendril_helix(start_g, dir_yaw, length=0.22, turns=2.2):
    """3D spiral corkscrew tendril along dir_yaw."""
    sx, sy, sz = start_g
    pts = []
    steps = 8
    dx, dz = math.cos(dir_yaw), -math.sin(dir_yaw)
    px, pz = -dz, dx
    for i in range(steps + 1):
        u = i / steps
        ang = u * turns * 2.0 * math.pi
        rad = 0.022 * (1.0 - 0.55 * u)
        pts.append((
            sx + dx * (u * length) + px * (math.cos(ang) * rad),
            sy + math.sin(ang) * rad + 0.025 * math.sin(u * math.pi),
            sz + dz * (u * length) + pz * (math.cos(ang) * rad),
        ))
    vk.add_tube_path(pts, 0.0055, "5E9E47", seg=4)


def _build_pumpkin_cluster(cx, cz, young=False, seed=0):
    rng = random.Random(seed)
    p_rad = 0.115 if young else rng.uniform(0.185, 0.210)
    p_h = 0.16 if young else rng.uniform(0.24, 0.28)
    p_col = "86BA56" if young else ("pumpkin_orange" if seed % 2 == 0 else "E86C1A")

    _add_ribbed_pumpkin((cx + rng.uniform(-0.03, 0.03), 0.0, cz + rng.uniform(-0.03, 0.03)), p_rad, p_h, p_col, ribs=9, yaw=rng.uniform(0, 6.28))

    # Broad cupped scalloped pumpkin leaves on upright petioles arching up to ~0.55m (or ~0.35m for young)
    leaf_cols = ("468A45", "5B9C4B", "3A7842")
    n_leaves = 4
    for li in range(n_leaves):
        yaw = li * (math.pi * 0.5) + rng.uniform(-0.28, 0.28)
        pitch = rng.uniform(0.85, 1.15) if not young else rng.uniform(0.60, 0.90)
        llen = rng.uniform(0.28, 0.34) if not young else 0.20
        lwid = llen * 0.80
        stem_h = rng.uniform(0.20, 0.30) if (not young and li % 2 == 0) else (0.14 if not young else 0.10)
        lx = cx + math.cos(-yaw) * (p_rad * 0.72)
        lz = cz + math.sin(-yaw) * (p_rad * 0.72)
        vk.add_tube_path([(lx, 0.02, lz), (lx + math.cos(-yaw) * 0.04, stem_h, lz + math.sin(-yaw) * 0.04)], [0.011, 0.008], "4D8C42", seg=4)
        vk.add_leaf_3d((lx + math.cos(-yaw) * 0.04, stem_h, lz + math.sin(-yaw) * 0.04), yaw, pitch, llen, lwid, 0.018, 0.12, leaf_cols[li % 3], seg_len=3)

    # Sprawling creeping vine + spiral corkscrew 3D tendrils
    va = rng.uniform(0, 6.28)
    vx, vz = math.cos(va), math.sin(va)
    vk.add_tube_path(
        [(cx, 0.02, cz),
         (cx + vx * 0.16, 0.035, cz + vz * 0.16),
         (cx + vx * 0.28 + vz * 0.08, 0.025, cz + vz * 0.28 - vx * 0.08)],
        [0.015, 0.011, 0.008],
        "4D8C42",
        seg=5,
    )
    _add_tendril_helix((cx + vx * 0.22, 0.04, cz + vz * 0.22), -va + 0.5, length=0.14, turns=2.0)
    _add_tendril_helix((cx - vx * 0.14, 0.06, cz - vz * 0.14), -va + 2.4, length=0.12, turns=1.8)


def build_pumpkin():
    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_pumpkin_cluster(cx, cz, young=False, seed=500 + idx)
    vk.finalize_and_export("pumpkin", os.path.join(OUT_A, "pumpkin.glb"), os.path.join(OUT_SRC, "pumpkin.blend"))

    vk.clear_scene()
    _build_pumpkin_cluster(0.0, 0.0, young=False, seed=500)
    vk.finalize_and_export("sample_pumpkin", os.path.join(OUT_A, "sample_pumpkin.glb"), os.path.join(OUT_SRC, "sample_pumpkin.blend"))

    vk.clear_scene()
    for idx, (cx, cz) in enumerate(_crop_centers()):
        _build_pumpkin_cluster(cx, cz, young=True, seed=550 + idx)
    vk.finalize_and_export("pumpkin_young", os.path.join(OUT_OPT, "pumpkin_young.glb"), os.path.join(OUT_SRC, "pumpkin_young.blend"))


# ---------------------------------------------------------------------------
# 9. watering_can.glb
# ---------------------------------------------------------------------------
def build_watering_can():
    """Builds vintage curved enamel watering_can.glb (~0.89 x 0.70 x 0.44m, spout strictly +X)."""
    vk.clear_scene()

    # Main vintage curved enamel steel body (bottom center pivot at Y=0, oval XZ)
    body_profile = [
        (0.000, 0.185),
        (0.025, 0.205),
        (0.110, 0.212),
        (0.220, 0.198),
        (0.350, 0.172),
        (0.435, 0.162),
    ]
    vk.add_lathe(body_profile, (0.0, 0.0, 0.0), "EnamelTeal", seg=22, scale_xz=(1.04, 1.04), smooth=True)

    # Interior dark recess disk at top opening so it looks hollow
    vk.add_cyl(0.150, 0.150, 0.015, (0.0, 0.426, 0.0), "WroughtIron", seg=20, scale_xz=(1.04, 1.04), bevel_caps=0.0)

    # Rolled cream rim around top opening (EnamelCream)
    rim_pts = []
    for i in range(21):
        a = 2.0 * math.pi * i / 20
        rim_pts.append((0.166 * 1.04 * math.cos(a), 0.438, 0.166 * 1.04 * math.sin(a)))
    vk.add_tube_path(rim_pts, 0.014, "EnamelCream", seg=8, cap_ends=False)

    # Crescent splash guard over front (+X) half of top opening
    bm = bmesh.new()
    sg_seg = 12
    for i in range(sg_seg):
        a0 = -math.pi * 0.55 + math.pi * 1.10 * (i / sg_seg)
        a1 = -math.pi * 0.55 + math.pi * 1.10 * ((i + 1) / sg_seg)
        r_out = 0.164
        v0 = bm.verts.new(vk.g2b(r_out * 1.04 * math.cos(a0), 0.442, r_out * 1.04 * math.sin(a0)))
        v1 = bm.verts.new(vk.g2b(r_out * 1.04 * math.cos(a1), 0.442, r_out * 1.04 * math.sin(a1)))
        v2 = bm.verts.new(vk.g2b(0.03, 0.445, r_out * 0.76 * math.sin(a1)))
        v3 = bm.verts.new(vk.g2b(0.03, 0.445, r_out * 0.76 * math.sin(a0)))
        bm.faces.new((v0, v1, v2, v3))
    bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=0.010)
    _new_custom_bm_obj("SplashGuard", bm, "EnamelTeal", smooth=True)

    # StarBrass waist band around middle belly
    vk.add_cyl(0.203, 0.201, 0.032, (0.0, 0.205, 0.0), "StarBrass", seg=22, scale_xz=(1.04, 1.04), bevel_caps=0.004)
    # StarBrass bottom foot ring
    vk.add_cyl(0.194, 0.190, 0.022, (0.0, 0.011, 0.0), "StarBrass", seg=22, scale_xz=(1.04, 1.04), bevel_caps=0.003)

    # Small Pigment farm emblem badge on both sides (+Z and -Z) of body
    for sz in (-1, 1):
        vk.add_cyl(0.044, 0.044, 0.012, (0.0, 0.295, sz * 0.196), "cream", seg=10, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.003)
        vk.add_star_3d((0.0, 0.295, sz * 0.204), 0.028, 0.013, 0.010, 5, "StarBrass", rot_g=(0, 0 if sz > 0 else math.pi, 0))

    # Gracefully curved top arch handle (apex Y = 0.703m) + turned honey-oak wooden grip (Pigment)
    arch_pts = [
        (-0.155, 0.435, 0.0),
        (-0.152, 0.525, 0.0),
        (-0.130, 0.605, 0.0),
        (-0.085, 0.662, 0.0),
        (-0.030, 0.684, 0.0),
        (0.035, 0.684, 0.0),
        (0.090, 0.658, 0.0),
        (0.128, 0.595, 0.0),
        (0.142, 0.515, 0.0),
        (0.140, 0.440, 0.0),
    ]
    vk.add_tube_path(arch_pts, 0.014, "EnamelTeal", seg=10)
    # Turned honey-oak wooden grip centered at top arch apex (sets maxY ~ 0.703m)
    vk.add_cyl(0.020, 0.020, 0.135, (0.002, 0.683, 0.0), "honey_wood", seg=12, rot_g=(0, 0, math.pi * 0.5), bevel_caps=0.005)
    for sx in (-1, 1):
        vk.add_cyl(0.022, 0.022, 0.012, (0.002 + sx * 0.068, 0.683, 0.0), "StarBrass", seg=10, rot_g=(0, 0, math.pi * 0.5), bevel_caps=0.002)

    # Rear D-handle extending back to X = -0.293m
    rear_pts = [
        (-0.155, 0.390, 0.0),
        (-0.240, 0.385, 0.0),
        (-0.280, 0.305, 0.0),
        (-0.278, 0.195, 0.0),
        (-0.235, 0.115, 0.0),
        (-0.180, 0.095, 0.0),
    ]
    vk.add_tube_path(rear_pts, 0.014, "EnamelTeal", seg=10)

    # Tapered conical spout strictly along +X
    spout_pts = [
        (0.145, 0.105, 0.0),
        (0.240, 0.185, 0.0),
        (0.345, 0.305, 0.0),
        (0.435, 0.425, 0.0),
        (0.495, 0.495, 0.0),
    ]
    vk.add_tube_path(spout_pts, [0.048, 0.036, 0.028, 0.023, 0.021], "EnamelTeal", seg=14)

    # Reinforcing stay brace between upper body & spout
    vk.add_tube_path([(0.160, 0.395, 0.0), (0.360, 0.365, 0.0)], 0.009, "StarBrass", seg=8)

    # Flared perforated StarBrass rose / showerhead at spout tip (maxX ~ +0.601m)
    rose_dir = Vector((0.495 - 0.435, 0.495 - 0.425, 0.0)).normalized()
    pitch_spout = math.atan2(rose_dir.y, rose_dir.x)
    # In Godot, cylinder height is along Y; rotating around Z by -(pi/2 - pitch_spout) points +Y along spout_dir (+X,+Y)
    rose_rot_z = -(math.pi * 0.5 - pitch_spout)
    rose_center = (0.495 + rose_dir.x * 0.042, 0.495 + rose_dir.y * 0.042, 0.0)
    vk.add_cyl(0.023, 0.068, 0.086, rose_center, "StarBrass", seg=16, rot_g=(0, 0, rose_rot_z), bevel_caps=0.004)

    # Perforated cream/brass face plate & tiny nozzle ring on rose front
    face_center = (0.495 + rose_dir.x * 0.086, 0.495 + rose_dir.y * 0.086, 0.0)
    vk.add_cyl(0.060, 0.060, 0.010, face_center, "EnamelCream", seg=16, rot_g=(0, 0, rose_rot_z), bevel_caps=0.002)
    # 7 raised brass nozzle dots in rosette pattern on rose face
    u_vec = Vector((-rose_dir.y, rose_dir.x, 0.0))
    for ni in range(7):
        if ni == 0:
            off_y, off_z = 0.0, 0.0
        else:
            ang = (ni - 1) * math.pi / 3.0
            off_y, off_z = 0.032 * math.cos(ang), 0.032 * math.sin(ang)
        dot_pos = (
            face_center[0] + rose_dir.x * 0.006 + u_vec.x * off_y,
            face_center[1] + rose_dir.y * 0.006 + u_vec.y * off_y,
            off_z,
        )
        vk.add_sphere((0.007, 0.007, 0.007), dot_pos, "StarBrass", seg=6, rings=4)

    # Side flange ring around rose
    vk.add_cyl(0.072, 0.072, 0.012, (face_center[0] - rose_dir.x * 0.004, face_center[1] - rose_dir.y * 0.004, 0.0), "StarBrass", seg=16, rot_g=(0, 0, rose_rot_z), bevel_caps=0.002)

    return vk.finalize_and_export(
        "watering_can",
        os.path.join(OUT_A, "watering_can.glb"),
        os.path.join(OUT_SRC, "watering_can.blend"),
    )


def main():
    os.makedirs(OUT_A, exist_ok=True)
    os.makedirs(OUT_SRC, exist_ok=True)
    os.makedirs(OUT_OPT, exist_ok=True)

    build_plot_base(watered=False)
    build_plot_base(watered=True)
    build_meadow()
    build_sprout()
    build_wheat()
    build_carrot()
    build_tomato()
    build_pumpkin()
    build_watering_can()
    print("[DONE] All 14 P0 + 4 optional Group A GLBs generated.")


if __name__ == "__main__":
    main()

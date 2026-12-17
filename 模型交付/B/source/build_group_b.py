"""Group B Hero Asset Builder for Stargrain Valley (星穗镇).

Builds and exports:
  1. altar.glb      - Stepped octagonal limestone star-grain altar with carved friezes,
                      4 fluted pillars + turquoise finials + votive braziers,
                      front ceremonial steps + offering table (top Y=1.54m),
                      rear StarBrass crescent halo-arch + 8-point star finial,
                      and 4 corner floral sage & wildflower garden clusters.
  2. heartstone.glb - Double-terminated hexagonal-bipyramidal hero star crystal
                      with chamfered bezel facets, stepped equatorial girdle,
                      and 3 fused asymmetrical secondary spires (sole material: Pigment).
  3. corona.glb     - Double-banded sculpted astrolabe filigree ring in XZ plane
                      with inner open radius >= 0.530m, radial filigree struts,
                      4 cardinal 3D star-points, and 8 intermediate star-beads.
"""

import math
import os
import random
import sys
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

ROOT = "/Users/mac/Documents/all project/模拟"
COMMON_DIR = os.path.join(ROOT, "模型交付", "common")
OUT_DIR = os.path.join(ROOT, "模型交付", "B")
SRC_DIR = os.path.join(OUT_DIR, "source")

if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import valley_kit as vk


# ---------------------------------------------------------------------------
# Custom procedural geometry helpers (using valley_kit material/export conventions)
# ---------------------------------------------------------------------------

def add_fluted_pillar_shaft(base_g, height, r_bot, r_top, sides, flute_depth, color_or_mat, rings=4):
    """Creates a hexagonal/polygonal fluted column shaft with concave flutes along Godot Y."""
    bm = bmesh.new()
    n_verts = sides * 2
    ring_verts = []
    for ri in range(rings + 1):
        u = ri / rings
        y_val = height * u
        r_cur = r_bot + (r_top - r_bot) * u
        flute_k = math.sin(min(1.0, max(0.0, (u - 0.05) / 0.90)) * math.pi)
        flute_k = min(1.0, flute_k * 1.45) if 0.05 < u < 0.95 else 0.0
        cur_ring = []
        for i in range(n_verts):
            ang = 2.0 * math.pi * i / n_verts + math.pi / sides
            if i % 2 == 0:
                rad = r_cur
            else:
                rad = r_cur * math.cos(math.pi / sides) - flute_depth * flute_k
            cur_ring.append(bm.verts.new((rad * math.cos(ang), -rad * math.sin(ang), y_val)))
        ring_verts.append(cur_ring)

    bm.faces.new(list(reversed(ring_verts[0])))
    for ri in range(rings):
        r0 = ring_verts[ri]
        r1 = ring_verts[ri + 1]
        for i in range(n_verts):
            ni = (i + 1) % n_verts
            bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    bm.faces.new(ring_verts[-1])
    return vk._new_obj("FlutedShaft", bm, base_g, (0, 0, 0), color_or_mat, 1.07, 0.80, 0.0, None, False)


def add_octagon_ring_plate(center_g, r_inner, r_outer, thickness, color_or_mat, seg=8, rot_y=0.0, bevel=0.008):
    """Creates a beveled hollow octagonal/circular stone collar or ring slab in XZ."""
    bm = bmesh.new()
    half_h = thickness * 0.5
    ang_off = math.pi / seg
    bot_in, bot_out, top_in, top_out = [], [], [], []
    for i in range(seg):
        ang = 2.0 * math.pi * i / seg + ang_off
        ca, sa = math.cos(ang), math.sin(ang)
        bot_in.append(bm.verts.new((r_inner * ca, -r_inner * sa, -half_h)))
        bot_out.append(bm.verts.new((r_outer * ca, -r_outer * sa, -half_h)))
        top_in.append(bm.verts.new((r_inner * ca, -r_inner * sa, half_h)))
        top_out.append(bm.verts.new((r_outer * ca, -r_outer * sa, half_h)))

    for i in range(seg):
        ni = (i + 1) % seg
        bm.faces.new((top_in[i], top_out[i], top_out[ni], top_in[ni]))
        bm.faces.new((bot_out[i], bot_in[i], bot_in[ni], bot_out[ni]))
        bm.faces.new((bot_out[i], bot_out[ni], top_out[ni], top_out[i]))
        bm.faces.new((top_in[i], top_in[ni], bot_in[ni], bot_in[i]))

    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, thickness * 0.3), segments=1, affect="EDGES", clamp_overlap=True)
    return vk._new_obj("OctRing", bm, center_g, (0, rot_y, 0), color_or_mat, 1.06, 0.82, 0.0, None, False)


def add_chamfered_torus_xz(center_g, r_inner, r_outer, half_h, seg, color_or_mat, chamfer=0.006, smooth=False):
    """Creates a clean chamfered rectangular-section ring in the XZ plane with exact inner radius."""
    bm = bmesh.new()
    c = min(chamfer, (r_outer - r_inner) * 0.35, half_h * 0.6)
    profile = [
        (r_inner, -half_h + c),
        (r_inner + c, -half_h),
        (r_outer - c, -half_h),
        (r_outer, -half_h + c),
        (r_outer, half_h - c),
        (r_outer - c, half_h),
        (r_inner + c, half_h),
        (r_inner, half_h - c),
    ]
    n_p = len(profile)
    rings = []
    for i in range(seg):
        ang = 2.0 * math.pi * i / seg
        ca, sa = math.cos(ang), math.sin(ang)
        ring = []
        for r_val, y_val in profile:
            ring.append(bm.verts.new((r_val * ca, -r_val * sa, y_val)))
        rings.append(ring)

    for i in range(seg):
        ni = (i + 1) % seg
        r0 = rings[i]
        r1 = rings[ni]
        for pi in range(n_p):
            npi = (pi + 1) % n_p
            bm.faces.new((r0[pi], r1[pi], r1[npi], r0[npi]))

    return vk._new_obj("ChamfRing", bm, center_g, (0, 0, 0), color_or_mat, 1.08, 0.78, 0.0, None, smooth)


def add_faceted_gem_octa(center_g, rx, ry, rz, color_or_mat, rot_g=(0, 0, 0), sides=6):
    """Flat-shaded elongated diamond/bipyramid gem."""
    bm = bmesh.new()
    top = bm.verts.new((0.0, 0.0, ry))
    bot = bm.verts.new((0.0, 0.0, -ry))
    eq = []
    for i in range(sides):
        ang = 2.0 * math.pi * i / sides
        eq.append(bm.verts.new((rx * math.cos(ang), -rz * math.sin(ang), 0.0)))
    for i in range(sides):
        ni = (i + 1) % sides
        bm.faces.new((top, eq[i], eq[ni]))
        bm.faces.new((bot, eq[ni], eq[i]))
    return vk._new_obj("GemOcta", bm, center_g, rot_g, color_or_mat, 1.14, 0.76, 0.0, None, False)


def add_double_term_crystal(center_g, radius, height, color_or_mat, rot_g=(0, 0, 0), girdle=True, shade_top=1.15, shade_bot=0.72):
    """Builds a sculpted double-terminated hexagonal crystal with chamfered bezel facets and optional stepped equatorial girdle."""
    bm = bmesh.new()
    hh = height * 0.5
    sides = 6
    n_ring = sides * 2

    if girdle:
        levels = [
            (-0.74, 0.44, 0.94),
            (-0.28, 0.78, 0.95),
            (-0.08, 0.92, 0.96),
            (-0.04, 1.00, 0.97),
            ( 0.04, 1.00, 0.97),
            ( 0.08, 0.92, 0.96),
            ( 0.30, 0.77, 0.95),
            ( 0.74, 0.43, 0.94),
        ]
    else:
        levels = [
            (-0.66, 0.56, 0.95),
            (-0.12, 0.96, 0.97),
            ( 0.14, 0.96, 0.97),
            ( 0.68, 0.52, 0.95),
        ]

    bot_apex = bm.verts.new((0.0, 0.0, -hh))
    top_apex = bm.verts.new((0.0, 0.0, hh))

    rings = []
    for y_f, r_f, ch_k in levels:
        ring = []
        for i in range(n_ring):
            corner_idx = i // 2
            sub = i % 2
            ang_c = 2.0 * math.pi * corner_idx / sides
            delta = 0.11 if sub == 1 else -0.11
            ang = ang_c + delta
            rad = radius * r_f * (1.0 if sub == 0 else ch_k)
            ring.append(bm.verts.new((rad * math.cos(ang), -rad * math.sin(ang), hh * y_f)))
        rings.append(ring)

    r_first = rings[0]
    for i in range(n_ring):
        ni = (i + 1) % n_ring
        bm.faces.new((bot_apex, r_first[ni], r_first[i]))

    for ri in range(len(rings) - 1):
        r0 = rings[ri]
        r1 = rings[ri + 1]
        for i in range(n_ring):
            ni = (i + 1) % n_ring
            bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))

    r_last = rings[-1]
    for i in range(n_ring):
        ni = (i + 1) % n_ring
        bm.faces.new((top_apex, r_last[i], r_last[ni]))

    return vk._new_obj("StarCrystal", bm, center_g, rot_g, color_or_mat, shade_top, shade_bot, 0.0, None, False)


def add_wheat_relief_sheaf(center_g, yaw, scale=1.0):
    """Carved 3D wheat-ear relief sheaf + curved stalks mounted outward along yaw."""
    cx, cy, cz = center_g
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    for ang_tilt, h_mul in [(-0.24, 0.88), (0.0, 1.06), (0.24, 0.88)]:
        pts = [
            place(0.0, -0.13 * scale, 0.0),
            place(math.sin(ang_tilt) * 0.05 * scale, 0.02 * scale, 0.015 * scale),
            place(math.sin(ang_tilt) * 0.11 * scale, 0.17 * h_mul * scale, 0.022 * scale),
        ]
        vk.add_tube_path(pts, [0.011 * scale, 0.009 * scale, 0.006 * scale], "StarBrass", seg=4)
        for k in range(3):
            ky = (0.065 + k * 0.044) * h_mul * scale
            kx = math.sin(ang_tilt) * (0.06 + k * 0.018) * scale
            for side in (-1, 1):
                add_faceted_gem_octa(
                    place(kx + side * 0.012 * scale, ky, 0.024 * scale),
                    0.013 * scale,
                    0.024 * scale,
                    0.013 * scale,
                    "wheat_gold",
                    rot_g=(0.0, yaw, side * -0.45),
                    sides=4,
                )


def _check_altar_clearance():
    """Verify QA-3 overhead crystal clearance before exporting altar.glb."""
    offending = []
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        for v in obj.data.vertices:
            b = mw @ v.co
            gx, gy, gz = b.x, b.z, -b.y
            if gy > 2.85 and gz > -0.55 and math.hypot(gx, gz) < 0.85:
                offending.append((gx, gy, gz))
    if offending:
        raise RuntimeError(f"Altar overhead clearance violated by {len(offending)} verts, e.g. {offending[0]}")


# ---------------------------------------------------------------------------
# 1. ALTAR BUILDER
# ---------------------------------------------------------------------------

def build_altar():
    vk.clear_scene()
    rng = random.Random(101)

    # ------------------------------------------------------------------
    # A. Stepped Octagonal Weathered Limestone Dais (r = 1.85 m)
    # ------------------------------------------------------------------
    vk.add_cyl(1.90, 1.85, 0.13, (0, -0.025, 0), "stone_dark", seg=8, rot_g=(0, math.pi / 8.0, 0), bevel_caps=0.01, smooth=False)
    vk.add_cyl(1.85, 1.76, 0.20, (0, 0.14, 0), "stone", seg=8, rot_g=(0, math.pi / 8.0, 0), bevel_caps=0.018, smooth=False)

    # 8 individual beveled masonry coping slabs forming the stepped rim of Tier 1
    for i in range(8):
        ang = i * math.pi / 4.0
        cx = math.cos(ang) * 1.56
        cz = math.sin(ang) * 1.56
        if cz > 1.15 and abs(cx) < 0.55:
            continue
        vk.add_box(
            (0.98, 0.065, 0.40),
            (cx, 0.255, cz),
            "stone_mid" if i % 2 else "stone",
            rot_g=(0, -ang + math.pi * 0.5, 0),
            bevel=0.014,
            bevel_seg=1,
            smooth=False,
            jitter=0.03,
            rng=rng,
        )

    # Recessed inlaid StarBrass 8-point compass lines + octagonal inlay ring on Tier 1 top (Y = 0.242)
    add_octagon_ring_plate((0, 0.242, 0), 1.36, 1.43, 0.016, "StarBrass", seg=8, rot_y=0.0, bevel=0.003)
    for i in range(8):
        ang = i * math.pi / 4.0
        if math.sin(ang) > 0.85:
            continue
        r_mid = 1.12
        vk.add_box(
            (0.036, 0.016, 0.72),
            (math.cos(ang) * r_mid, 0.244, math.sin(ang) * r_mid),
            "StarBrass",
            rot_g=(0, math.pi * 0.5 - ang, 0),
            bevel=0.003,
            bevel_seg=1,
            smooth=False,
        )
        vk.add_cyl(0.048, 0.042, 0.024, (math.cos(ang) * 1.40, 0.252, math.sin(ang) * 1.40), "AgedCopper", seg=6, bevel_caps=0.004, smooth=False)

    # Tier 2 octagonal pedestal step (Y = 0.24 .. 0.48)
    vk.add_cyl(1.40, 1.32, 0.24, (0, 0.36, 0), "stone_mid", seg=8, rot_g=(0, math.pi / 8.0, 0), bevel_caps=0.016, smooth=False)
    add_octagon_ring_plate((0, 0.48, 0), 0.94, 1.24, 0.035, "AgedCopper", seg=8, rot_y=0.0, bevel=0.008)

    # Tier 3 sculpted central stone drum (Y = 0.48 .. 0.98)
    vk.add_cyl(0.98, 0.90, 0.50, (0, 0.73, 0), "stone", seg=16, bevel_caps=0.016, smooth=True)
    vk.add_cyl(1.03, 1.00, 0.045, (0, 0.505, 0), "AgedCopper", seg=16, bevel_caps=0.008, smooth=True)
    vk.add_cyl(0.94, 0.96, 0.048, (0, 0.965, 0), "AgedCopper", seg=16, bevel_caps=0.008, smooth=True)
    vk.add_cyl(0.97, 0.97, 0.025, (0, 0.54, 0), "StarBrass", seg=16, bevel_caps=0.005, smooth=True)
    vk.add_cyl(0.93, 0.93, 0.025, (0, 0.92, 0), "StarBrass", seg=16, bevel_caps=0.005, smooth=True)

    # Carved 3D twining vine & wheat-ear relief friezes around the stone drum
    vine_pts = []
    n_vine = 28
    for vi in range(n_vine + 1):
        t = vi / n_vine
        ang = math.pi * 0.68 + t * (2.0 * math.pi * 0.82)
        vy = 0.73 + 0.115 * math.sin(t * 6.0 * math.pi)
        vr = 0.94 - (vy - 0.48) * 0.14 + 0.015
        vine_pts.append((math.cos(ang) * vr, vy, math.sin(ang) * vr))
    vk.add_tube_path(vine_pts, 0.015, "sage", seg=4, cap_ends=True, smooth=True)

    for k in range(8):
        ang = k * math.pi / 4.0
        if k == 2:  # Skip front +Z step join
            continue
        r_drum = 0.945
        wx = math.cos(ang) * r_drum
        wz = math.sin(ang) * r_drum
        out_yaw = math.atan2(math.cos(ang), math.sin(ang))
        add_wheat_relief_sheaf((wx, 0.73, wz), out_yaw, scale=0.88)

    # ------------------------------------------------------------------
    # B. Front (+Z) Carved Ceremonial Steps & Offering Table (top Y = 1.54m)
    # ------------------------------------------------------------------
    step_specs = [
        (1.62, 0.11, 1.12, 0.22, 0.34),
        (1.36, 0.32, 1.04, 0.22, 0.32),
        (1.12, 0.54, 0.96, 0.22, 0.32),
        (0.88, 0.76, 0.90, 0.22, 0.32),
    ]
    for idx_s, (sz, sy, sw, sh, sd) in enumerate(step_specs):
        col_s = "ivory" if idx_s % 2 == 1 else "stone"
        vk.add_box((sw, sh, sd), (0.0, sy, sz), col_s, bevel=0.016, bevel_seg=1, smooth=False)
        # Carved tread slab & StarBrass nosing inlay
        vk.add_box((sw + 0.03, 0.036, sd + 0.025), (0.0, sy + sh * 0.5 - 0.01, sz + 0.008), "ivory", bevel=0.008, bevel_seg=1, smooth=False)
        vk.add_box((sw * 0.86, 0.020, 0.032), (0.0, sy + sh * 0.5 + 0.002, sz + sd * 0.5 - 0.008), "StarBrass", bevel=0.003, bevel_seg=1, smooth=False)

    # Flanking scrolled cheek-walls (balustrades) alongside the steps
    for side in (-1, 1):
        cx = side * 0.56
        vk.add_box((0.15, 0.42, 1.05), (cx, 0.46, 1.24), "stone_mid", rot_g=(0.56, 0, 0), bevel=0.015, bevel_seg=1, smooth=False)
        vk.add_box((0.17, 0.06, 1.08), (cx, 0.66, 1.24), "ivory", rot_g=(0.56, 0, 0), bevel=0.01, bevel_seg=1, smooth=False)
        vk.add_box((0.20, 0.42, 0.20), (cx, 0.21, 1.68), "stone", bevel=0.015, bevel_seg=1, smooth=False)
        vk.add_cyl(0.095, 0.075, 0.04, (cx, 0.44, 1.68), "AgedCopper", seg=8, bevel_caps=0.006, smooth=False)
        vk.add_sphere((0.062, 0.068, 0.062), (cx, 0.51, 1.68), "StarBrass", seg=8, rings=5)

    # Upper offering pedestal column & flared stone corbel (Y = 0.98 .. 1.36)
    vk.add_cyl(0.76, 0.62, 0.20, (0, 1.08, 0), "stone_mid", seg=8, rot_g=(0, math.pi / 8.0, 0), bevel_caps=0.014, smooth=False)
    vk.add_cyl(0.62, 0.88, 0.22, (0, 1.29, 0), "stone", seg=8, rot_g=(0, math.pi / 8.0, 0), bevel_caps=0.016, smooth=False)
    add_octagon_ring_plate((0, 1.38, 0), 0.70, 0.92, 0.040, "AgedCopper", seg=8, rot_y=0.0, bevel=0.008)

    # Carved stone offering table slab (EXACT TOP Y = 1.540 m)
    vk.add_cyl(0.84, 0.86, 0.12, (0, 1.46, 0), "ivory", seg=8, rot_g=(0, math.pi / 8.0, 0), bevel_caps=0.012, smooth=False)
    add_octagon_ring_plate((0, 1.522, 0), 0.46, 0.84, 0.036, "stone", seg=8, rot_y=0.0, bevel=0.006)
    add_octagon_ring_plate((0, 1.533, 0), 0.58, 0.64, 0.014, "StarBrass", seg=8, rot_y=0.0, bevel=0.002)
    for i in range(8):
        ang = i * math.pi / 4.0
        vk.add_box(
            (0.028, 0.014, 0.16),
            (math.cos(ang) * 0.70, 1.533, math.sin(ang) * 0.70),
            "StarBrass",
            rot_g=(0, math.pi * 0.5 - ang, 0),
            bevel=0.002,
            bevel_seg=1,
            smooth=False,
        )

    # Front (+Z) carved stone offering apron ledge extending forward at Y = 1.45..1.54
    vk.add_box((0.68, 0.10, 0.36), (0.0, 1.49, 0.74), "ivory", bevel=0.014, bevel_seg=1, smooth=False)
    vk.add_box((0.56, 0.018, 0.22), (0.0, 1.531, 0.78), "StarBrass", bevel=0.003, bevel_seg=1, smooth=False)

    # Recessed warm glowing "Lantern" offering basin inside rim (Y = 1.50 .. 1.528 m)
    # AgedCopper collar lip creates warm rich contrast around the glowing Lantern pool
    add_chamfered_torus_xz((0, 1.522, 0), 0.41, 0.465, 0.016, 16, "AgedCopper", chamfer=0.005, smooth=False)
    vk.add_cyl(0.42, 0.42, 0.028, (0, 1.514, 0), "Lantern", seg=16, bevel_caps=0.004, smooth=True)
    add_chamfered_torus_xz((0, 1.526, 0), 0.23, 0.258, 0.010, 12, "StarBrass", chamfer=0.003, smooth=False)

    # ------------------------------------------------------------------
    # C. 4 Sculpted Hexagonal Fluted Pillars + Turquoise Finials + Votive Braziers
    # ------------------------------------------------------------------
    pillar_specs = [
        (-1.48,  0.14, 0.24, 1.38, False),
        ( 1.48,  0.14, 0.24, 1.38, False),
        (-1.52, -0.95, 0.24, 2.02, True),
        ( 1.52, -0.95, 0.24, 2.02, True),
    ]

    for idx, (px, pz, by, sh_h, is_rear) in enumerate(pillar_specs):
        vk.add_cyl(0.32, 0.28, 0.18, (px, by + 0.09, pz), "stone_dark", seg=6, bevel_caps=0.012, smooth=False)
        vk.add_cyl(0.27, 0.23, 0.14, (px, by + 0.25, pz), "stone_mid", seg=6, bevel_caps=0.010, smooth=False)
        vk.add_cyl(0.24, 0.24, 0.04, (px, by + 0.33, pz), "AgedCopper", seg=6, bevel_caps=0.006, smooth=False)

        shaft_bot = by + 0.35
        add_fluted_pillar_shaft((px, shaft_bot, pz), sh_h, 0.195, 0.165, sides=6, flute_depth=0.026, color_or_mat="ivory", rings=4)

        for frac in (0.36, 0.72):
            ry = shaft_bot + sh_h * frac
            r_band = (0.195 + (0.165 - 0.195) * frac) + 0.014
            vk.add_cyl(r_band, r_band, 0.038, (px, ry, pz), "StarBrass", seg=6, bevel_caps=0.006, smooth=False)

        cap_y = shaft_bot + sh_h
        vk.add_cyl(0.175, 0.245, 0.11, (px, cap_y + 0.055, pz), "stone", seg=6, bevel_caps=0.010, smooth=False)
        vk.add_cyl(0.265, 0.265, 0.055, (px, cap_y + 0.135, pz), "AgedCopper", seg=6, bevel_caps=0.008, smooth=False)
        vk.add_cyl(0.285, 0.285, 0.045, (px, cap_y + 0.182, pz), "ivory", seg=6, bevel_caps=0.008, smooth=False)
        vk.add_cyl(0.18, 0.15, 0.045, (px, cap_y + 0.225, pz), "StarBrass", seg=6, bevel_caps=0.006, smooth=False)

        fin_h = 0.34 if is_rear else 0.28
        fin_r = 0.095 if is_rear else 0.082
        fin_y = cap_y + 0.24 + fin_h * 0.45
        add_double_term_crystal((px, fin_y, pz), fin_r, fin_h, "turquoise", rot_g=(0, idx * 0.4, 0), girdle=False)
        for c_i in range(3):
            ca = c_i * 2.0 * math.pi / 3.0 + idx * 0.3
            vk.add_box(
                (0.020, 0.12, 0.024),
                (px + math.cos(ca) * (fin_r * 0.92), cap_y + 0.29, pz + math.sin(ca) * (fin_r * 0.92)),
                "StarBrass",
                rot_g=(0, -ca, 0.18),
                bevel=0.003,
                bevel_seg=1,
                smooth=False,
            )

        # Warm "Lantern" votive brazier
        br_y = shaft_bot + sh_h * (0.78 if is_rear else 0.72)
        in_dir_x = -1.0 if px > 0 else 1.0
        bx = px + in_dir_x * 0.26
        bz = pz + (0.14 if is_rear else 0.16)
        vk.add_tube_path(
            [(px + in_dir_x * 0.16, br_y - 0.12, pz), (px + in_dir_x * 0.22, br_y - 0.02, pz + 0.07), (bx, br_y + 0.04, bz)],
            [0.024, 0.018, 0.016],
            "AgedCopper",
            seg=5,
            cap_ends=True,
            smooth=True,
        )
        vk.add_cyl(0.055, 0.125, 0.075, (bx, br_y + 0.075, bz), "AgedCopper", seg=8, bevel_caps=0.005, smooth=False)
        vk.add_cyl(0.130, 0.130, 0.022, (bx, br_y + 0.118, bz), "StarBrass", seg=8, bevel_caps=0.003, smooth=False)
        vk.add_sphere((0.068, 0.088, 0.068), (bx, br_y + 0.155, bz), "Lantern", seg=8, rings=5)
        for k in range(4):
            ka = k * math.pi * 0.5 + math.pi * 0.25
            vk.add_box(
                (0.014, 0.105, 0.014),
                (bx + math.cos(ka) * 0.095, br_y + 0.165, bz + math.sin(ka) * 0.095),
                "StarBrass",
                rot_g=(0, -ka, 0),
                bevel=0.002,
                bevel_seg=1,
                smooth=False,
            )
        vk.add_cyl(0.095, 0.025, 0.05, (bx, br_y + 0.235, bz), "AgedCopper", seg=8, bevel_caps=0.004, smooth=False)

    # ------------------------------------------------------------------
    # D. Rear (Z = -0.95 m) Sweeping Sculpted StarBrass Crescent Halo-Arch
    #    & Crowned 3D Eight-Point Golden Star Finial (Y ≈ 3.18 - 3.46 m)
    # ------------------------------------------------------------------
    arch_z = -0.95
    outer_pts, inner_pts = [], []
    n_arch = 20
    for i in range(n_arch + 1):
        u = i / n_arch
        ang = math.pi * (0.08 + u * 0.84)
        ax = math.cos(ang) * 1.54
        ay = 2.18 + math.sin(ang) * 1.03
        outer_pts.append((ax, ay, arch_z))

        ix = math.cos(ang) * 1.32
        iy = 2.16 + math.sin(ang) * 0.86
        inner_pts.append((ix, iy, arch_z))

    outer_radii = [0.052 - 0.012 * abs(math.cos(math.pi * (0.08 + (i / n_arch) * 0.84))) for i in range(n_arch + 1)]
    inner_radii = [0.034] * (n_arch + 1)
    vk.add_tube_path(outer_pts, outer_radii, "StarBrass", seg=7, cap_ends=True, smooth=True)
    vk.add_tube_path(inner_pts, inner_radii, "StarBrass", seg=7, cap_ends=True, smooth=True)

    for i in range(2, n_arch - 1, 2):
        p_out = Vector(outer_pts[i])
        p_in = Vector(inner_pts[i])
        mid = (p_out + p_in) * 0.5
        vk.add_tube_path([tuple(p_in), tuple(p_out)], 0.016, "AgedCopper", seg=5, cap_ends=True, smooth=True)
        if i % 4 == 0:
            add_faceted_gem_octa(tuple(mid), 0.042, 0.042, 0.036, "cyan_glow")
            vk.add_cyl(0.048, 0.048, 0.024, tuple(mid), "StarBrass", seg=6, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.004, smooth=False)

    for side in (-1, 1):
        horn_pts = []
        horn_r = []
        for k in range(7):
            t = k / 6.0
            ang = math.pi * 0.5 - side * (0.14 + t * 0.48)
            hx = math.cos(ang) * (1.20 + 0.05 * t)
            hy = 2.02 + math.sin(ang) * (1.16 - 0.06 * t)
            horn_pts.append((hx, hy, arch_z))
            horn_r.append(0.038 * (1.0 - 0.65 * t) + 0.008)
        vk.add_tube_path(horn_pts, horn_r, "StarBrass", seg=5, cap_ends=True, smooth=True)

    vk.add_cyl(0.085, 0.060, 0.085, (0.0, 3.22, arch_z), "AgedCopper", seg=8, bevel_caps=0.006, smooth=False)
    vk.add_star_3d((0.0, 3.315, arch_z), outer_r=0.148, inner_r=0.062, depth=0.072, points=8, color_or_mat="StarBrass", smooth=False)
    add_faceted_gem_octa((0.0, 3.315, arch_z + 0.028), 0.042, 0.042, 0.025, "cyan_glow")
    add_faceted_gem_octa((0.0, 3.315, arch_z - 0.028), 0.042, 0.042, 0.025, "cyan_glow")

    # ------------------------------------------------------------------
    # E. 4 Corner Floral Sage & Wildflower Garden Clusters (outer recesses)
    # ------------------------------------------------------------------
    corner_clusters = [
        (-1.58,  1.22, 0, 11,  2.4),
        ( 1.58,  1.22, 1, 23,  0.7),
        (-1.58, -1.22, 1, 37, -2.4),
        ( 1.58, -1.22, 0, 53, -0.7),
    ]
    for cx, cz, tone, c_seed, c_yaw in corner_clusters:
        crng = random.Random(c_seed)
        vk.add_cyl(0.36, 0.33, 0.08, (cx, 0.04, cz), "soil_dry_dark", seg=8, bevel_caps=0.010, smooth=False)
        for s_i in range(6):
            sa = c_yaw + (s_i - 2.5) * 0.48
            sx = cx + math.cos(sa) * 0.36
            sz = cz + math.sin(sa) * 0.36
            vk.add_sphere((0.095, 0.062, 0.085), (sx, 0.052, sz), "stone_mid" if s_i % 2 else "stone_dark", seg=6, rings=4, noise=0.12, seed=c_seed + s_i, smooth=False)

        # Lush sculpted 3D sage leaf rosettes filling the garden bed
        for l_i in range(8):
            la = l_i * math.pi / 4.0 + crng.uniform(-0.14, 0.14)
            vk.add_leaf_3d(
                (cx + math.cos(la) * 0.06, 0.075, cz + math.sin(la) * 0.06),
                la,
                0.35 + (l_i % 2) * 0.14,
                0.31,
                0.16,
                0.018,
                0.18,
                ["sage", "pine", "meadow"][l_i % 3],
                seg_len=3,
                smooth=True,
            )

        petal_cols = [["wheat_gold", "ivory", "apricot"], ["sakura", "ivory", "turquoise"]][tone % 2]
        for f_i in range(4):
            fa = f_i * math.pi * 0.5 + crng.uniform(-0.22, 0.22)
            fr = crng.uniform(0.12, 0.24)
            fx = cx + math.cos(fa) * fr
            fz = cz + math.sin(fa) * fr
            fy = crng.uniform(0.21, 0.32)
            vk.add_tube_path([(cx + math.cos(fa) * 0.05, 0.075, cz + math.sin(fa) * 0.05), (fx, fy, fz)], 0.011, "sage", seg=4)
            pcol = petal_cols[f_i % 3]
            for p_i in range(5):
                pa = p_i * 2.0 * math.pi / 5.0
                vk.add_sphere(
                    (0.034, 0.016, 0.028),
                    (fx + math.cos(pa) * 0.032, fy, fz + math.sin(pa) * 0.032),
                    pcol,
                    seg=5,
                    rings=3,
                )
            vk.add_sphere((0.022, 0.020, 0.022), (fx, fy + 0.01, fz), "wheat_gold", seg=5, rings=3)

    _check_altar_clearance()

    glb_path = os.path.join(OUT_DIR, "altar.glb")
    blend_path = os.path.join(SRC_DIR, "altar.blend")
    tris, mats = vk.finalize_and_export("altar", glb_path, blend_path)
    return tris, mats, glb_path


# ---------------------------------------------------------------------------
# 2. HEARTSTONE BUILDER
# ---------------------------------------------------------------------------

def build_heartstone():
    vk.clear_scene()

    # Main hero double-terminated hexagonal-bipyramidal star crystal
    # Geometric center at (0, 0, 0), height = 1.35 m (-0.675 .. +0.675)
    add_double_term_crystal(
        center_g=(0.0, 0.0, 0.0),
        radius=0.280,
        height=1.350,
        color_or_mat="turquoise",
        rot_g=(0.0, 0.0, 0.0),
        girdle=True,
        shade_top=1.18,
        shade_bot=0.72,
    )

    # 3 smaller fused asymmetrical secondary crystal spires orbiting the waist
    # Clearly proud of the main crystal silhouette while strictly within r <= 0.368 m
    spires = [
        # (yaw_ang, base_y, base_r, spire_r, spire_h, tilt_rad, col)
        (0.35,  -0.05, 0.215, 0.088, 0.66, 0.28, "cyan_glow"),
        (2.42,   0.05, 0.210, 0.080, 0.56, 0.30, "turquoise"),
        (4.52,  -0.11, 0.218, 0.084, 0.50, 0.31, "cyan_glow"),
    ]
    for yaw, by, br, sr, sh, tilt, col in spires:
        cx = math.cos(yaw) * br
        cz = math.sin(yaw) * br
        obj = add_double_term_crystal(
            center_g=(0.0, 0.0, 0.0),
            radius=sr,
            height=sh,
            color_or_mat=col,
            rot_g=(0.0, 0.0, 0.0),
            girdle=True,
            shade_top=1.18,
            shade_bot=0.76,
        )
        radial_b = Vector((math.cos(yaw), -math.sin(yaw), 0.0))
        axis_b = Vector((0.0, 0.0, 1.0)).cross(radial_b).normalized()
        rot_m = Matrix.Rotation(tilt, 4, axis_b)
        obj.matrix_world = Matrix.Translation(vk.g2b(cx, by, cz)) @ rot_m

    # Verify strict XZ radius <= 0.375 m on all vertices before export
    bpy.context.view_layer.update()
    max_r = 0.0
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        for v in obj.data.vertices:
            w = mw @ v.co
            r_xz = math.hypot(w.x, w.y)
            if r_xz > max_r:
                max_r = r_xz
    print(f"[HEARTSTONE CHECK] max XZ radius = {max_r:.4f} m (limit <= 0.375 m)")
    if max_r > 0.375:
        raise RuntimeError(f"heartstone max XZ radius {max_r:.4f} exceeds 0.375 m")

    glb_path = os.path.join(OUT_DIR, "heartstone.glb")
    blend_path = os.path.join(SRC_DIR, "heartstone.blend")
    tris, mats = vk.finalize_and_export("heartstone", glb_path, blend_path)
    if mats != ["Pigment"]:
        raise RuntimeError(f"heartstone materials must be ONLY ['Pigment'], got {mats}")
    return tris, mats, glb_path


# ---------------------------------------------------------------------------
# 3. CORONA BUILDER
# ---------------------------------------------------------------------------

def build_corona():
    vk.clear_scene()

    # Chamfered inner concentric ring: r_in = 0.532 m -> chord midpoint >= 0.530 m
    add_chamfered_torus_xz((0, 0, 0), r_inner=0.532, r_outer=0.558, half_h=0.022, seg=36, color_or_mat="StarBrass", chamfer=0.006, smooth=False)

    # Chamfered outer concentric ring: r_in = 0.580 m .. r_out = 0.604 m
    add_chamfered_torus_xz((0, 0, 0), r_inner=0.580, r_outer=0.604, half_h=0.026, seg=36, color_or_mat="StarBrass", chamfer=0.007, smooth=False)

    # Pigmented gold inlaid filigree trim ring
    add_chamfered_torus_xz((0, 0, 0), r_inner=0.588, r_outer=0.596, half_h=0.029, seg=36, color_or_mat="wheat_gold", chamfer=0.002, smooth=False)

    # 16 delicate radial filigree struts connecting inner and outer bands
    for i in range(16):
        ang = i * 2.0 * math.pi / 16.0
        ca, sa = math.cos(ang), math.sin(ang)
        vk.add_box(
            (0.016, 0.022, 0.032),
            (ca * 0.569, 0.0, sa * 0.569),
            "StarBrass",
            rot_g=(0, math.pi * 0.5 - ang, 0),
            bevel=0.0,
            smooth=False,
        )

    # 4 diagonal filigree diamond mounts at 45, 135, 225, 315 deg
    for i in range(4):
        ang = math.pi * 0.25 + i * math.pi * 0.5
        ca, sa = math.cos(ang), math.sin(ang)
        vk.add_box(
            (0.030, 0.036, 0.030),
            (ca * 0.569, 0.0, sa * 0.569),
            "StarBrass",
            rot_g=(0, math.pi * 0.5 - ang + math.pi * 0.25, 0),
            bevel=0.003,
            bevel_seg=1,
            smooth=False,
        )
        add_faceted_gem_octa((ca * 0.569, 0.0, sa * 0.569), 0.018, 0.028, 0.018, "turquoise", sides=4)

    # 8 intermediate star-beads (at 30, 60, 120, 150, 210, 240, 300, 330 deg)
    bead_angles = [math.radians(a) for a in (30, 60, 120, 150, 210, 240, 300, 330)]
    for b_i, ang in enumerate(bead_angles):
        ca, sa = math.cos(ang), math.sin(ang)
        bx, bz = ca * 0.569, sa * 0.569
        vk.add_cyl(0.023, 0.023, 0.022, (bx, 0.0, bz), "StarBrass", seg=6, bevel_caps=0.0, smooth=False)
        col = "cyan_glow" if b_i % 2 == 0 else "wheat_gold"
        add_faceted_gem_octa((bx, 0.0, bz), 0.022, 0.036, 0.022, col, rot_g=(0, -ang, 0), sides=6)

    # 4 cardinal 3D star-points at +X, -X, +Z, -Z (r_tip up to 0.627 m, height up to +-0.067 m)
    cardinal_specs = [
        (0.0,           0.627, 0.067),
        (math.pi,       0.627, 0.067),
        (math.pi * 0.5, 0.606, 0.056),
        (math.pi * 1.5, 0.606, 0.056),
    ]
    for ang, r_tip, ch in cardinal_specs:
        ca, sa = math.cos(ang), math.sin(ang)
        yaw = math.pi * 0.5 - ang
        r_center = 0.585
        bm = bmesh.new()
        v_tip = bm.verts.new((0.0, -(r_tip - r_center), 0.0))
        v_back = bm.verts.new((0.0, (r_center - 0.548), 0.0))
        v_left = bm.verts.new((-0.050, 0.0, 0.0))
        v_right = bm.verts.new((0.050, 0.0, 0.0))
        v_top = bm.verts.new((0.0, 0.0, ch))
        v_bot = bm.verts.new((0.0, 0.0, -ch))
        for a, b, c in [
            (v_top, v_left, v_tip), (v_top, v_tip, v_right),
            (v_top, v_right, v_back), (v_top, v_back, v_left),
            (v_bot, v_tip, v_left), (v_bot, v_right, v_tip),
            (v_bot, v_back, v_right), (v_bot, v_left, v_back),
        ]:
            bm.faces.new((a, b, c))
        vk._new_obj("CardinalStar", bm, (ca * r_center, 0.0, sa * r_center), (0, yaw, 0), "StarBrass", 1.12, 0.78, 0.0, None, False)

        add_faceted_gem_octa((ca * 0.578, 0.0, sa * 0.578), 0.024, ch * 0.78, 0.024, "cyan_glow", rot_g=(0, yaw, 0), sides=6)

    # Verify strict inner open radius >= 0.525 m on all vertices
    bpy.context.view_layer.update()
    min_r = 999.0
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        for v in obj.data.vertices:
            w = mw @ v.co
            r_xz = math.hypot(w.x, w.y)
            if r_xz < min_r:
                min_r = r_xz
    print(f"[CORONA CHECK] min inner XZ radius = {min_r:.4f} m (limit >= 0.525 m)")
    if min_r < 0.525:
        raise RuntimeError(f"corona min inner radius {min_r:.4f} < 0.525 m")

    glb_path = os.path.join(OUT_DIR, "corona.glb")
    blend_path = os.path.join(SRC_DIR, "corona.blend")
    tris, mats = vk.finalize_and_export("corona", glb_path, blend_path)
    return tris, mats, glb_path


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(SRC_DIR, exist_ok=True)
    os.makedirs(os.path.join(OUT_DIR, "preview"), exist_ok=True)

    r_altar = build_altar()
    r_heart = build_heartstone()
    r_corona = build_corona()

    print("\n=== Group B Build Summary ===")
    print(f"  altar.glb:      tris={r_altar[0]:6d}, mats={r_altar[1]}")
    print(f"  heartstone.glb: tris={r_heart[0]:6d}, mats={r_heart[1]}")
    print(f"  corona.glb:     tris={r_corona[0]:6d}, mats={r_corona[1]}")

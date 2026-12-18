"""Group Z1 (M1) Original 3D Architectural Models for Starhaven (星穗镇 0.21.0):
  1. bakery.glb      - 奶油蛋糕店 (8x7 grid, max 3.84 x 4.10 x 3.34 m)
  2. flower_shop.glb - 四季花房   (7x7 grid, max 3.34 x 3.60 x 3.34 m)

Reuses shared coordinate & material helpers from 模型交付/common/valley_kit.py.
Coordinate convention:
  Godot (Y up, +Z front, +X right) <-> Blender (Z up, -Y front, +X right)
  Origin at bottom-center (0, 0, 0), identity root transform, minY = 0.000 m.
  Both buildings have their main entrance on +Z centered at X = 0.0 with a
  flush, zero-step >=1.0 m wide clear walk-in passage.
  Triangle budget: strictly within 1,000 - 8,000 tris per building, batched by material.
"""

import math
import os
import random
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
COMMON_DIR = os.path.join(ROOT, "模型交付", "common")
if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector
import valley_kit as vk

OUT_DIR = os.path.join(ROOT, "模型交付", "Z1")
SRC_DIR = os.path.join(OUT_DIR, "source")

# Warm Starhaven architectural palette extensions (all baked to Pigment COLOR_0)
PAL = {
    "cream_wall": "FAF0D7",
    "cream_trim": "FFF7E4",
    "cream_frost": "FFF9EB",
    "buttercream": "F7DF9C",
    "sponge": "E7B56B",
    "sponge_dark": "C98F49",
    "strawberry": "E03846",
    "berry_dark": "A8293A",
    "pink_icing": "F7A3B8",
    "choco": "5E3626",
    "mint_cream": "96D4B6",
    "lavender": "B382DB",
    "sun_yellow": "F8C537",
    "apricot_bloom": "F27244",
    "rose_bloom": "ED5C80",
    "tulip_red": "E64A45",
    "white_bloom": "FFF8EB",
    "terra_roof": "C6533B",
    "terra_light": "DC6E4E",
    "terra_dark": "9F3D2B",
    "teal_eave": "2F888C",
    "teal_dark": "236972",
    "teal_soft": "4DA4A2",
    "shingle_cedar": "A45F3E",
    "shingle_warm": "BE744A",
    "shingle_dark": "874B30",
    "shingle_sage": "4B7E6D",
    "shingle_sage_hi": "5D947E",
    "honey_wood": "D89D58",
    "oak": "B77742",
    "cedar": "884C30",
    "bark": "5E3B2B",
    "stone_light": "CFC6B3",
    "stone_mid": "B2A896",
    "stone_dark": "8A8275",
    "pave_warm": "DDD2BE",
    "leaf_dark": "336E4B",
    "leaf_mid": "4E8E4E",
    "leaf_bright": "74AA4E",
    "soil": "6B442A",
    "interior_warm": "F2E1C4",
    "interior_wood": "C98E52",
}


def col(name):
    return PAL.get(name, vk.PALETTE.get(name, name))


# ---------------------------------------------------------------------------
# Crisp Low-Poly Architectural & Botanical Primitives (Strict Tri Discipline)
# ---------------------------------------------------------------------------

def box(size_g, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.0, bevel_seg=1,
        smooth=False, shade_top=1.06, shade_bot=0.82, jitter=0.0, rng=None):
    """Box primitive: defaults to clean 12-tri crisp edges; pass bevel>0 on hero volumes."""
    return vk.add_box(
        size_g, center_g, col(color_or_mat), rot_g=rot_g,
        bevel=bevel, bevel_seg=bevel_seg, smooth=smooth,
        shade_top=shade_top, shade_bot=shade_bot, jitter=jitter, rng=rng,
    )


def cyl(r_bot, r_top, height, center_g, color_or_mat, seg=10, rot_g=(0, 0, 0),
        bevel_caps=0.0, smooth=True, scale_xz=(1.0, 1.0), shade_top=1.06, shade_bot=0.82):
    return vk.add_cyl(
        r_bot, r_top, height, center_g, col(color_or_mat), seg=seg, rot_g=rot_g,
        bevel_caps=bevel_caps, smooth=smooth, scale_xz=scale_xz,
        shade_top=shade_top, shade_bot=shade_bot,
    )


def sphere(radii_g, center_g, color_or_mat, seg=7, rings=4, rot_g=(0, 0, 0),
           noise=0.0, seed=0, smooth=True, shade_top=1.08, shade_bot=0.80):
    return vk.add_sphere(
        radii_g, center_g, col(color_or_mat), seg=seg, rings=rings, rot_g=rot_g,
        noise=noise, seed=seed, smooth=smooth, shade_top=shade_top, shade_bot=shade_bot,
    )


def add_quad(p0_g, p1_g, p2_g, p3_g, color_or_mat, prefix="Quad", smooth=False):
    bm = bmesh.new()
    verts = [bm.verts.new(vk.g2b(*p)) for p in (p0_g, p1_g, p2_g, p3_g)]
    bm.faces.new(verts)
    return vk._new_obj(prefix, bm, (0, 0, 0), (0, 0, 0), col(color_or_mat), smooth=smooth)


def add_beam_between(p0_g, p1_g, thickness_w, thickness_h, color_or_mat, up_hint=(0, 1, 0)):
    """Exact oriented 3D rectangular rib/beam connecting p0_g to p1_g with zero angle-sign ambiguity!"""
    a = vk.g2b(*p0_g)
    b = vk.g2b(*p1_g)
    axis = b - a
    length = axis.length
    if length < 1e-5:
        return None
    t = axis.normalized()
    up_b = vk.g2b(*up_hint).normalized()
    if abs(t.dot(up_b)) > 0.96:
        up_b = Vector((1.0, 0.0, 0.0))
    side = t.cross(up_b).normalized()
    nrm = side.cross(t).normalized()

    hw = thickness_w * 0.5
    hh = thickness_h * 0.5
    bm = bmesh.new()
    ring0 = [
        bm.verts.new(a - side * hw - nrm * hh),
        bm.verts.new(a + side * hw - nrm * hh),
        bm.verts.new(a + side * hw + nrm * hh),
        bm.verts.new(a - side * hw + nrm * hh),
    ]
    ring1 = [
        bm.verts.new(b - side * hw - nrm * hh),
        bm.verts.new(b + side * hw - nrm * hh),
        bm.verts.new(b + side * hw + nrm * hh),
        bm.verts.new(b - side * hw + nrm * hh),
    ]
    bm.faces.new(list(reversed(ring0)))
    bm.faces.new(ring1)
    for i in range(4):
        ni = (i + 1) % 4
        bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i]))
    return vk._new_obj("Beam", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.08, shade_bot=0.78, smooth=False)


def add_frustum_hip_roof(center_xz, y_bot, y_top, bot_w, bot_d, top_w, top_d, color_or_mat):
    """Solid tapered hip-roof frustum with clean outward normals."""
    cx, cz = center_xz
    bm = bmesh.new()
    bw, bd = bot_w * 0.5, bot_d * 0.5
    tw, td = top_w * 0.5, top_d * 0.5
    b0 = bm.verts.new(vk.g2b(cx - bw, y_bot, cz - bd))
    b1 = bm.verts.new(vk.g2b(cx + bw, y_bot, cz - bd))
    b2 = bm.verts.new(vk.g2b(cx + bw, y_bot, cz + bd))
    b3 = bm.verts.new(vk.g2b(cx - bw, y_bot, cz + bd))
    t0 = bm.verts.new(vk.g2b(cx - tw, y_top, cz - td))
    t1 = bm.verts.new(vk.g2b(cx + tw, y_top, cz - td))
    t2 = bm.verts.new(vk.g2b(cx + tw, y_top, cz + td))
    t3 = bm.verts.new(vk.g2b(cx - tw, y_top, cz + td))
    bm.faces.new((b0, b1, b2, b3))
    bm.faces.new((t3, t2, t1, t0))
    bm.faces.new((b0, t0, t1, b1))
    bm.faces.new((b1, t1, t2, b2))
    bm.faces.new((b2, t2, t3, b3))
    bm.faces.new((b3, t3, t0, b0))
    return vk._new_obj("HipRoof", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.08, shade_bot=0.78, smooth=False)


def add_curved_arc_wall(center_xz, y0, y1, r_outer, r_inner, ang_start, ang_end,
                        segs, color_or_mat, smooth=True):
    """Thick curved cylindrical-arc solid wall segment (real architectural thickness)."""
    cx, cz = center_xz
    bm = bmesh.new()
    ob, ot, ib, it = [], [], [], []
    for i in range(segs + 1):
        a = ang_start + (ang_end - ang_start) * (i / segs)
        ca, sa = math.cos(a), math.sin(a)
        ob.append(bm.verts.new(vk.g2b(cx + ca * r_outer, y0, cz + sa * r_outer)))
        ot.append(bm.verts.new(vk.g2b(cx + ca * r_outer, y1, cz + sa * r_outer)))
        ib.append(bm.verts.new(vk.g2b(cx + ca * r_inner, y0, cz + sa * r_inner)))
        it.append(bm.verts.new(vk.g2b(cx + ca * r_inner, y1, cz + sa * r_inner)))
    for i in range(segs):
        bm.faces.new((ob[i], ob[i + 1], ot[i + 1], ot[i]))
        bm.faces.new((ib[i + 1], ib[i], it[i], it[i + 1]))
        bm.faces.new((ot[i], ot[i + 1], it[i + 1], it[i]))
        bm.faces.new((ib[i], ib[i + 1], ob[i + 1], ob[i]))
    bm.faces.new((ib[0], ob[0], ot[0], it[0]))
    bm.faces.new((ob[-1], ib[-1], it[-1], ot[-1]))
    return vk._new_obj("CurvedArc", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.07, shade_bot=0.80, smooth=smooth)


def add_curved_glass_sheet(center_xz, y0, y1, radius, ang_start, ang_end, segs, mat_name="GreenhousePane"):
    """Single-layer curved transparent showcase glass (strictly <= 1 transparent layer)."""
    cx, cz = center_xz
    bm = bmesh.new()
    vb, vt = [], []
    for i in range(segs + 1):
        a = ang_start + (ang_end - ang_start) * (i / segs)
        ca, sa = math.cos(a), math.sin(a)
        vb.append(bm.verts.new(vk.g2b(cx + ca * radius, y0, cz + sa * radius)))
        vt.append(bm.verts.new(vk.g2b(cx + ca * radius, y1, cz + sa * radius)))
    for i in range(segs):
        bm.faces.new((vb[i], vb[i + 1], vt[i + 1], vt[i]))
    return vk._new_obj("CurvedGlass", bm, (0, 0, 0), (0, 0, 0), mat_name, smooth=True)


def add_curved_disk_slab(center_xz, y0, y1, radius, ang_start, ang_end, segs, color_or_mat,
                         back_z_offset=0.0, smooth=True):
    """Closed solid semi-circular / arc shelf or roof cap."""
    cx, cz = center_xz
    bm = bmesh.new()
    top_ring = []
    bot_ring = []
    for i in range(segs + 1):
        a = ang_start + (ang_end - ang_start) * (i / segs)
        px = cx + math.cos(a) * radius
        pz = cz + math.sin(a) * radius
        bot_ring.append(bm.verts.new(vk.g2b(px, y0, pz)))
        top_ring.append(bm.verts.new(vk.g2b(px, y1, pz)))
    if abs(back_z_offset) > 1e-4:
        p_end_x = cx + math.cos(ang_end) * radius
        p_start_x = cx + math.cos(ang_start) * radius
        z_back = cz + back_z_offset
        bot_ring.append(bm.verts.new(vk.g2b(p_end_x, y0, z_back)))
        top_ring.append(bm.verts.new(vk.g2b(p_end_x, y1, z_back)))
        bot_ring.append(bm.verts.new(vk.g2b(p_start_x, y0, z_back)))
        top_ring.append(bm.verts.new(vk.g2b(p_start_x, y1, z_back)))

    n = len(bot_ring)
    bm.faces.new(list(reversed(bot_ring)))
    bm.faces.new(top_ring)
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((bot_ring[i], bot_ring[ni], top_ring[ni], top_ring[i]))
    return vk._new_obj("CurvedSlab", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.08, shade_bot=0.80, smooth=smooth)


def add_scallop_strip(p0_g, p1_g, y_top, radius, thickness, count, color_or_mat):
    """Builds an entire scalloped frosting valance strip in ONE compact bmesh (~14 tris per scallop)."""
    a = Vector(p0_g)
    b = Vector(p1_g)
    span_vec = b - a
    span_len = span_vec.length
    tangent = span_vec.normalized()
    # Outward normal in XZ plane (perpendicular to tangent)
    out = Vector((-tangent.z, 0.0, tangent.x))
    ht = thickness * 0.5
    segs = 4  # crisp 4-segment semicircle arch per scallop

    bm = bmesh.new()
    step = span_len / count
    for k in range(count):
        c = a + tangent * ((k + 0.5) * step)
        r = min(radius, step * 0.495)
        front_pts = []
        back_pts = []
        for s in range(segs + 1):
            ang = math.pi * (s / segs)  # 0 .. pi (hanging downward from y_top)
            px = c + tangent * (math.cos(ang) * r)
            py = y_top - math.sin(ang) * r
            f_p = Vector((px.x + out.x * ht, py, px.z + out.z * ht))
            b_p = Vector((px.x - out.x * ht, py, px.z - out.z * ht))
            front_pts.append(bm.verts.new(vk.g2b(f_p.x, f_p.y, f_p.z)))
            back_pts.append(bm.verts.new(vk.g2b(b_p.x, b_p.y, b_p.z)))
        bm.faces.new(front_pts)
        bm.faces.new(list(reversed(back_pts)))
        for s in range(segs):
            bm.faces.new((front_pts[s], back_pts[s], back_pts[s + 1], front_pts[s + 1]))
        bm.faces.new((front_pts[-1], back_pts[-1], back_pts[0], front_pts[0]))
    return vk._new_obj("ScallopStrip", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.08, shade_bot=0.84, smooth=False)


def add_compact_lantern(center_g, scale=1.0, hanging=False, wall_offset_g=None):
    """Low-poly volumetric warm lantern (WroughtIron + StarBrass + Lantern core, NO embedded lights)."""
    cx, cy, cz = center_g
    s = float(scale)
    if hanging:
        cyl(0.011 * s, 0.011 * s, 0.16 * s, (cx, cy + 0.19 * s, cz), "WroughtIron", seg=5)
    elif wall_offset_g is not None:
        wx, wy, wz = wall_offset_g
        box((abs(wx) + 0.024 * s, 0.022 * s, abs(wz) + 0.024 * s),
            (cx + wx * 0.5, cy + 0.11 * s, cz + wz * 0.5), "WroughtIron")
        box((0.048 * s, 0.105 * s, 0.022 * s), (cx + wx, cy + 0.09 * s, cz + wz), "WroughtIron")
    cyl(0.095 * s, 0.025 * s, 0.070 * s, (cx, cy + 0.098 * s, cz), "WroughtIron", seg=6)
    cyl(0.064 * s, 0.074 * s, 0.145 * s, (cx, cy, cz), "Lantern", seg=6)
    cyl(0.082 * s, 0.065 * s, 0.032 * s, (cx, cy - 0.085 * s, cz), "StarBrass", seg=6)


def add_lattice_window(center_g, width, height, facing="+Z", frame_col="honey_wood",
                       sill_col="cream_trim", cols=2, rows=2, shutter_col=None,
                       mullion_w=0.028):
    """Crisp wood-mullioned window with recessed TownGlass pane & proud beveled sill."""
    cx, cy, cz = center_g
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    fw = 0.055
    # Crisp 4-bar casing
    box((width + fw * 2, fw, 0.078), place(0, height * 0.5 + fw * 0.5, 0.016), frame_col, rot_g=(0, yaw, 0))
    box((width + fw * 2, fw, 0.078), place(0, -height * 0.5 - fw * 0.5, 0.016), frame_col, rot_g=(0, yaw, 0))
    box((fw, height, 0.078), place(-width * 0.5 - fw * 0.5, 0, 0.016), frame_col, rot_g=(0, yaw, 0))
    box((fw, height, 0.078), place(width * 0.5 + fw * 0.5, 0, 0.016), frame_col, rot_g=(0, yaw, 0))

    # Clean TownGlass pane proud of backing wall
    box((width + 0.01, height + 0.01, 0.020), place(0, 0, 0.020), "TownGlass", rot_g=(0, yaw, 0))

    # Crisp wood lattice mullions proud of glass
    for c in range(1, cols):
        mx = -width * 0.5 + width * (c / cols)
        box((mullion_w, height, 0.024), place(mx, 0, 0.036), frame_col, rot_g=(0, yaw, 0))
    for r in range(1, rows):
        my = -height * 0.5 + height * (r / rows)
        box((width, mullion_w, 0.024), place(0, my, 0.036), frame_col, rot_g=(0, yaw, 0))

    # Hero beveled sill & header ledge
    box((width + 0.18, 0.055, 0.12), place(0, -height * 0.5 - fw - 0.015, 0.036), sill_col,
        rot_g=(0, yaw, 0), bevel=0.008)
    box((width + 0.16, 0.048, 0.095), place(0, height * 0.5 + fw + 0.015, 0.028), sill_col,
        rot_g=(0, yaw, 0))

    if shutter_col:
        sw = max(0.14, min(0.22, width * 0.28))
        for s in (-1, 1):
            sx = s * (width * 0.5 + fw + sw * 0.5 + 0.015)
            box((sw, height + 0.06, 0.036), place(sx, 0, 0.025), shutter_col, rot_g=(0, yaw, 0))


def add_sculpted_flower(center_g, radius, petal_col, center_col="sun_yellow",
                        tilt_g=(0, 0, 0), petals=5):
    """Crisp sculpted 3D star-cup blossom (~20 tris) + tiny faceted stamen cap (~10 tris)."""
    bm = bmesh.new()
    v_bot = bm.verts.new((0.0, 0.0, -radius * 0.24))
    v_top = bm.verts.new((0.0, 0.0, radius * 0.22))
    ring = []
    n = petals * 2
    for i in range(n):
        ang = 2.0 * math.pi * i / n
        r = radius if (i % 2 == 0) else radius * 0.46
        z = radius * (0.30 if i % 2 == 0 else 0.04)
        ring.append(bm.verts.new((math.cos(ang) * r, -math.sin(ang) * r, z)))
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((v_top, ring[i], ring[ni]))
        bm.faces.new((v_bot, ring[ni], ring[i]))
    vk._new_obj("Blossom", bm, center_g, tilt_g, col(petal_col), shade_top=1.14, shade_bot=0.78, smooth=False)

    # Compact 5-sided pyramidal stamen jewel (10 tris instead of 48-tri sphere!)
    bm2 = bmesh.new()
    sr = radius * 0.34
    base_v = [bm2.verts.new((math.cos(2 * math.pi * i / 5) * sr, -math.sin(2 * math.pi * i / 5) * sr, radius * 0.14)) for i in range(5)]
    apex = bm2.verts.new((0.0, 0.0, radius * 0.36))
    bm2.faces.new(list(reversed(base_v)))
    for i in range(5):
        bm2.faces.new((base_v[i], base_v[(i + 1) % 5], apex))
    vk._new_obj("Stamen", bm2, center_g, tilt_g, col(center_col), shade_top=1.12, shade_bot=0.86, smooth=False)


def add_foliage_tuft(base_g, radius, height, color_or_mat, seed=0):
    """Crisp faceted 3D leaf-crown rosette (5 sculpted angled leaves in one bmesh, ~30 tris)."""
    rng = random.Random(seed)
    bm = bmesh.new()
    n_leaves = 5
    for i in range(n_leaves):
        ang = (2.0 * math.pi * i / n_leaves) + rng.uniform(-0.18, 0.18)
        ca, sa = math.cos(ang), math.sin(ang)
        px, py = -sa, ca
        L = radius * rng.uniform(0.90, 1.12)
        W = radius * 0.36
        H = height * rng.uniform(0.78, 1.12)
        v0 = bm.verts.new((ca * 0.015, -sa * 0.015, 0.0))
        v1 = bm.verts.new((ca * L * 0.55 + px * W, -(sa * L * 0.55 + py * W), H * 0.72))
        v2 = bm.verts.new((ca * L, -sa * L, H * 0.45))
        v3 = bm.verts.new((ca * L * 0.55 - px * W, -(sa * L * 0.55 - py * W), H * 0.72))
        v_mid = bm.verts.new((ca * L * 0.50, -sa * L * 0.50, H * 0.94))
        bm.faces.new((v0, v1, v_mid))
        bm.faces.new((v1, v2, v_mid))
        bm.faces.new((v2, v3, v_mid))
        bm.faces.new((v3, v0, v_mid))
        bm.faces.new((v0, v3, v2, v1))
    return vk._new_obj("FoliageTuft", bm, base_g, (0, 0, 0), col(color_or_mat),
                       shade_top=1.10, shade_bot=0.76, smooth=False)


def add_floral_bucket(base_g, r_bot, r_top, height, bucket_col, hoop_mat,
                      bloom_cols, leaf_col="leaf_mid", seed=0):
    """Staved flower bucket with brass/iron hoops & generous vibrant 3D flower cluster."""
    bx, by, bz = base_g
    rng = random.Random(seed)
    # Tapered bucket body + 2 hoops
    cyl(r_bot, r_top, height, (bx, by + height * 0.5, bz), bucket_col, seg=8)
    cyl(r_top + 0.011, r_top + 0.011, 0.025, (bx, by + height - 0.013, bz), hoop_mat, seg=8)
    cyl(r_bot + (r_top - r_bot) * 0.30 + 0.008, r_bot + (r_top - r_bot) * 0.30 + 0.008,
        0.019, (bx, by + height * 0.30, bz), hoop_mat, seg=8)
    top_y = by + height
    # Lush foliage collar
    add_foliage_tuft((bx, top_y - 0.01, bz), r_top * 1.45, r_top * 0.85, leaf_col, seed=seed)
    # 5 generous colorful sculpted 3D blossoms (readable even at 96 px!)
    for i in range(5):
        if i == 0:
            fx, fy, fz = bx, top_y + r_top * 0.90, bz
            tilt = (0.14, rng.uniform(0, 6.28), 0.0)
            rad = r_top * 0.58
        else:
            ang = (2.0 * math.pi * (i - 1) / 4.0) + rng.uniform(-0.22, 0.22)
            dist = r_top * rng.uniform(0.56, 0.84)
            fx = bx + math.cos(ang) * dist
            fz = bz + math.sin(ang) * dist
            fy = top_y + r_top * rng.uniform(0.52, 0.74)
            tilt = (0.48 * math.sin(ang), 0.0, -0.48 * math.cos(ang))
            rad = r_top * rng.uniform(0.48, 0.56)
        bcol = bloom_cols[i % len(bloom_cols)]
        ccol = "cream_frost" if bcol == "sun_yellow" else "sun_yellow"
        add_sculpted_flower((fx, fy, fz), rad, bcol, center_col=ccol, tilt_g=tilt, petals=5)


def add_strawberry(center_g, scale=1.0):
    """Crisp sculpted 3D strawberry in one compact bmesh (~18 tris)."""
    s = float(scale)
    bm = bmesh.new()
    seg = 6
    r_mid = 0.044 * s
    v_bot = bm.verts.new((0.0, 0.0, -0.042 * s))
    v_top = bm.verts.new((0.0, 0.0, 0.048 * s))
    ring = [bm.verts.new((math.cos(2 * math.pi * i / seg) * r_mid,
                          -math.sin(2 * math.pi * i / seg) * r_mid, -0.016 * s)) for i in range(seg)]
    for i in range(seg):
        ni = (i + 1) % seg
        bm.faces.new((ring[i], ring[ni], v_top))
        bm.faces.new((ring[ni], ring[i], v_bot))
    vk._new_obj("Berry", bm, center_g, (0, 0, 0), col("strawberry"), shade_top=1.10, shade_bot=0.76, smooth=True)
    cyl(0.036 * s, 0.016 * s, 0.016 * s,
        (center_g[0], center_g[1] - 0.040 * s, center_g[2]), "leaf_mid", seg=5)


def add_tiered_cake(base_g, radius, scale=1.0, style="strawberry"):
    """Sculpted 3D cake on a StarBrass pedestal stand (compact tri budget, high readability)."""
    bx, by, bz = base_g
    s = float(scale)
    R = float(radius) * s

    # Brass cake stand pedestal
    cyl(R * 0.56, R * 0.34, 0.04 * s, (bx, by + 0.02 * s, bz), "StarBrass", seg=10)
    cyl(R * 0.17, R * 0.17, 0.11 * s, (bx, by + 0.08 * s, bz), "StarBrass", seg=7)
    cyl(R * 1.12, R * 1.14, 0.036 * s, (bx, by + 0.146 * s, bz), "StarBrass", seg=12)
    plate_y = by + 0.164 * s

    if style == "rooftop":
        h1 = 0.34 * s
        h2 = 0.27 * s
        cyl(R * 0.98, R * 0.96, h1, (bx, plate_y + h1 * 0.5, bz), "sponge", seg=14)
        cyl(R * 1.02, R * 1.00, 0.095 * s, (bx, plate_y + h1 - 0.02 * s, bz), "cream_frost", seg=14)
        cyl(R * 0.995, R * 0.995, 0.055 * s, (bx, plate_y + h1 * 0.48, bz), "pink_icing", seg=14)
        # Piped buttercream pearls & strawberries around tier 1 (10 alternating)
        n_sc = 10
        for i in range(n_sc):
            ang = 2.0 * math.pi * i / n_sc
            sx = bx + math.cos(ang) * R * 0.98
            sz = bz + math.sin(ang) * R * 0.98
            sphere((0.064 * s, 0.052 * s, 0.064 * s), (sx, plate_y + 0.042 * s, sz),
                   "cream_frost", seg=6, rings=3)
            tx = bx + math.cos(ang) * R * 0.78
            tz = bz + math.sin(ang) * R * 0.78
            if i % 2 == 0:
                add_strawberry((tx, plate_y + h1 + 0.068 * s, tz), scale=1.30 * s)
            else:
                sphere((0.056 * s, 0.048 * s, 0.056 * s), (tx, plate_y + h1 + 0.055 * s, tz),
                       "cream_frost", seg=6, rings=3)

        # Upper pink berry glaze tier + snowy cream crown
        t2_y = plate_y + h1 + 0.02 * s
        R2 = R * 0.62
        cyl(R2, R2 * 0.97, h2, (bx, t2_y + h2 * 0.5, bz), "pink_icing", seg=12)
        cyl(R2 * 1.05, R2 * 1.02, 0.076 * s, (bx, t2_y + h2 - 0.015 * s, bz), "cream_frost", seg=12)
        for i in range(6):
            ang = 2.0 * math.pi * i / 6.0
            rx = bx + math.cos(ang) * R2 * 0.66
            rz = bz + math.sin(ang) * R2 * 0.66
            if i % 2 == 0:
                add_strawberry((rx, t2_y + h2 + 0.064 * s, rz), scale=1.25 * s)
            else:
                sphere((0.050 * s, 0.045 * s, 0.050 * s), (rx, t2_y + h2 + 0.048 * s, rz),
                       "cream_frost", seg=6, rings=3)
        # Hero strawberry + StarBrass star topper
        add_strawberry((bx, t2_y + h2 + 0.092 * s, bz), scale=1.50 * s)
        cyl(0.012 * s, 0.012 * s, 0.22 * s, (bx, t2_y + h2 + 0.19 * s, bz), "StarBrass", seg=5)
        vk.add_star_3d((bx, t2_y + h2 + 0.30 * s, bz), 0.11 * s, 0.050 * s, 0.036 * s, 5, "StarBrass")

    elif style == "strawberry":
        h1 = 0.20 * s
        cyl(R, R * 0.98, h1, (bx, plate_y + h1 * 0.5, bz), "cream_frost", seg=10)
        cyl(R * 1.02, R * 1.02, 0.042 * s, (bx, plate_y + h1 * 0.46, bz), "pink_icing", seg=10)
        cyl(R * 1.04, R * 1.01, 0.050 * s, (bx, plate_y + h1 - 0.01 * s, bz), "cream_frost", seg=10)
        for i in range(4):
            ang = 2.0 * math.pi * i / 4.0 + 0.4
            add_strawberry((bx + math.cos(ang) * R * 0.60, plate_y + h1 + 0.048 * s,
                            bz + math.sin(ang) * R * 0.60), scale=0.92 * s)
        add_strawberry((bx, plate_y + h1 + 0.065 * s, bz), scale=1.05 * s)

    elif style == "choco":
        h1 = 0.21 * s
        cyl(R, R * 0.97, h1, (bx, plate_y + h1 * 0.5, bz), "sponge", seg=10)
        cyl(R * 1.04, R * 1.02, 0.076 * s, (bx, plate_y + h1 - 0.02 * s, bz), "choco", seg=10)
        for i in range(5):
            ang = 2.0 * math.pi * i / 5.0
            sphere((0.032 * s, 0.028 * s, 0.032 * s),
                   (bx + math.cos(ang) * R * 0.62, plate_y + h1 + 0.028 * s,
                    bz + math.sin(ang) * R * 0.62), "buttercream", seg=5, rings=3)
        add_strawberry((bx, plate_y + h1 + 0.062 * s, bz), scale=0.98 * s)


# ---------------------------------------------------------------------------
# 1. bakery.glb — 奶油蛋糕店 (8x7 grid, max 3.84 x 4.10 x 3.34 m)
# ---------------------------------------------------------------------------

def build_bakery():
    vk.clear_scene()

    wall_hw = 1.62
    z_back = -1.34
    z_front = 0.94
    z_mid = (z_back + z_front) * 0.5
    wall_d = z_front - z_back
    eave_y = 2.02

    # 1) Ground flush stone apron (minY = 0.000, Y top = 0.018 m -> ZERO protruding step!)
    box((3.56, 0.018, 3.10), (0.0, 0.009, 0.02), "pave_warm")
    for k in range(3):
        pz = 1.06 + k * 0.20
        box((0.92, 0.006, 0.16), (0.0, 0.019, pz), "cream_trim" if k % 2 == 0 else "stone_light")

    # 2) Main Bakery Shell (Warm Cream Plaster + Stone Plinth + Cream Cornices)
    box((wall_hw * 2.0 + 0.04, 0.36, wall_d + 0.04), (0.0, 0.18, z_mid), "stone_mid", bevel=0.008)
    box((wall_hw * 2.0, eave_y - 0.34, wall_d), (0.0, 0.34 + (eave_y - 0.34) * 0.5, z_mid),
        "cream_wall", bevel=0.012)
    # Waist & upper belt moldings
    box((wall_hw * 2.0 + 0.08, 0.055, wall_d + 0.08), (0.0, 0.38, z_mid), "cream_trim")
    box((wall_hw * 2.0 + 0.09, 0.075, wall_d + 0.09), (0.0, 1.92, z_mid), "cream_trim")

    # Four sturdy corner pilasters
    for sx in (-1, 1):
        for sz_pos in (z_back, z_front):
            box((0.15, eave_y - 0.04, 0.15), (sx * (wall_hw - 0.02), eave_y * 0.5, sz_pos),
                "cream_trim", bevel=0.008)
            box((0.17, 0.38, 0.17), (sx * (wall_hw - 0.02), 0.19, sz_pos), "stone_light")

    # 3) Center +Z Entrance (X = 0.0, clear passage >= 1.04 m wide, zero step!)
    door_w = 0.94
    door_h = 1.66
    for sx in (-1, 1):
        box((0.11, door_h + 0.12, 0.11), (sx * 0.52, (door_h + 0.12) * 0.5, z_front + 0.02), "cream_trim")
    box((1.18, 0.11, 0.14), (0.0, 1.72, z_front + 0.03), "cream_trim", bevel=0.008)
    # Double-panel patisserie door (positioned cleanly forward of plinth at z_front+0.02)
    box((door_w, door_h, 0.055), (0.0, door_h * 0.5, z_front + 0.01), "honey_wood")
    box((0.042, door_h - 0.06, 0.035), (0.0, door_h * 0.5, z_front + 0.036), "cream_trim")
    for sx in (-1, 1):
        box((0.34, 0.72, 0.024), (sx * 0.22, 1.18, z_front + 0.042), "TownGlass")
        box((0.34, 0.024, 0.018), (sx * 0.22, 1.18, z_front + 0.056), "cream_trim")
        box((0.024, 0.72, 0.018), (sx * 0.22, 1.18, z_front + 0.056), "cream_trim")
        box((0.34, 0.44, 0.020), (sx * 0.22, 0.40, z_front + 0.040), "oak")
        # Vertical StarBrass patisserie door pull handles
        cyl(0.014, 0.014, 0.22, (sx * 0.055, 0.86, z_front + 0.082), "StarBrass", seg=6)
        for dy in (-0.08, 0.08):
            box((0.018, 0.018, 0.040), (sx * 0.055, 0.86 + dy, z_front + 0.060), "StarBrass")
    # Flat brass threshold plate flush at door base (Y = 0.000..0.022, NO step protrusion!)
    box((door_w + 0.08, 0.022, 0.12), (0.0, 0.011, z_front + 0.03), "StarBrass")

    # Small Brass Doorbell (小号黄铜门铃): prominent hanging shopkeeper's brass bell + brass chime button!
    box((0.024, 0.024, 0.16), (0.34, 1.66, z_front + 0.10), "WroughtIron")
    box((0.048, 0.072, 0.024), (0.34, 1.66, z_front + 0.035), "StarBrass")
    cyl(0.010, 0.010, 0.050, (0.34, 1.62, z_front + 0.17), "StarBrass", seg=6)
    cyl(0.064, 0.026, 0.086, (0.34, 1.56, z_front + 0.17), "StarBrass", seg=9)
    sphere((0.022, 0.022, 0.022), (0.34, 1.508, z_front + 0.17), "StarBrass", seg=6, rings=3)
    # Brass push-bell plate on right entrance pilaster
    box((0.062, 0.096, 0.022), (0.52, 1.02, z_front + 0.08), "StarBrass")
    sphere((0.018, 0.018, 0.018), (0.52, 1.02, z_front + 0.096), "cream_frost", seg=5, rings=3)

    # Cozy arched overhead entry canopy (Y = 1.84..2.02, zero walk-in obstruction!)
    add_curved_disk_slab((0.0, z_front), 1.84, 1.92, 0.56, 0.0, math.pi, 9,
                         "cream_trim", back_z_offset=-0.04, smooth=True)
    add_curved_disk_slab((0.0, z_front), 1.92, 2.02, 0.52, 0.0, math.pi, 9,
                         "terra_roof", back_z_offset=-0.04, smooth=True)
    for sx in (-1, 1):
        box((0.034, 0.24, 0.034), (sx * 0.51, 1.74, z_front + 0.18), "WroughtIron", rot_g=(0.75, 0, 0))
        add_compact_lantern((sx * 0.54, 1.50, z_front + 0.16), scale=0.82,
                            wall_offset_g=(0.0, 0.0, -0.09))

    # 4) Twin Thick Curved Bay Showcase Windows (带厚度的弧形橱窗) + 3D Cake Display Stands (立体蛋糕展示台)
    bay_r_out = 0.50
    bay_r_in = 0.43  # 7 cm genuine architectural wall & frame thickness!
    for side in (-1, 1):
        bx = side * 1.09
        cz = z_front
        # Opaque recessed warm cream alcove backing (guarantees <= 1 glass layer!)
        box((0.92, 1.16, 0.06), (bx, 1.12, cz + 0.01), "interior_warm")
        box((0.92, 0.04, 0.12), (bx, 0.58, cz + 0.06), "interior_wood")

        # Curved thick lower wainscoting & stone skirting (Y = 0.00..0.54)
        add_curved_disk_slab((bx, cz), 0.00, 0.54, bay_r_out, 0.0, math.pi, 9, "cream_wall")
        add_curved_arc_wall((bx, cz), 0.00, 0.34, bay_r_out + 0.015, bay_r_out - 0.02,
                            0.0, math.pi, 9, "stone_light")
        # Thick protruding curved cream stone sill (Y = 0.54..0.61)
        add_curved_disk_slab((bx, cz), 0.54, 0.61, bay_r_out + 0.04, 0.0, math.pi, 9, "cream_trim")

        # Thick curved upper frame & terracotta mini bay roof cap
        add_curved_arc_wall((bx, cz), 1.60, 1.70, bay_r_out + 0.035, bay_r_in - 0.02,
                            0.0, math.pi, 9, "cream_trim")
        add_curved_disk_slab((bx, cz), 1.70, 1.78, bay_r_out + 0.05, 0.0, math.pi, 9, "cream_trim")
        cyl(bay_r_out + 0.04, bay_r_out * 0.55, 0.14, (bx, 1.85, cz + 0.08), "terra_roof",
            seg=9, scale_xz=(1.0, 0.72))

        # 4 stout vertical curved-bay mullions + upper transom bar
        for ang_deg in (8, 62, 118, 172):
            ang = math.radians(ang_deg)
            mx = bx + math.cos(ang) * (bay_r_out - 0.015)
            mz = cz + math.sin(ang) * (bay_r_out - 0.015)
            box((0.056, 1.02, 0.062), (mx, 1.11, mz), "honey_wood",
                rot_g=(0, ang - math.pi * 0.5, 0))
        add_curved_arc_wall((bx, cz), 1.42, 1.46, bay_r_out + 0.006, bay_r_in + 0.01,
                            0.04, math.pi - 0.04, 9, "cream_trim")

        # SINGLE-LAYER curved transparent showcase glass recessed 3.5 cm inside thick outer sill/frame!
        add_curved_glass_sheet((bx, cz), 0.61, 1.60, bay_r_out - 0.035, 0.05, math.pi - 0.05,
                               9, "GreenhousePane")
        # Warm showcase ceiling bulb (Lantern material — glows warmly at night!)
        sphere((0.046, 0.034, 0.046), (bx, 1.57, cz + 0.22), "Lantern", seg=6, rings=3)

        # 3D Cake Display Stand (立体蛋糕展示台) clearly readable inside curved window!
        add_curved_disk_slab((bx, cz), 0.61, 0.73, 0.36, 0.08, math.pi - 0.08, 7, "honey_wood")
        if side == -1:
            add_tiered_cake((bx - 0.02, 0.73, cz + 0.18), radius=0.195, scale=1.0, style="strawberry")
            for dx, dz, tcol in ((-0.23, 0.14, "buttercream"), (0.22, 0.16, "pink_icing")):
                cyl(0.068, 0.058, 0.058, (bx + dx, 0.76, cz + dz), "sponge_dark", seg=7)
                sphere((0.065, 0.044, 0.065), (bx + dx, 0.80, cz + dz), tcol, seg=6, rings=3)
                sphere((0.024, 0.024, 0.024), (bx + dx, 0.84, cz + dz), "strawberry", seg=5, rings=3)
        else:
            add_tiered_cake((bx + 0.02, 0.73, cz + 0.18), radius=0.195, scale=1.0, style="choco")
            cyl(0.060, 0.060, 0.16, (bx - 0.21, 0.79, cz + 0.15), "sponge", seg=7,
                rot_g=(0, 0.35, math.pi * 0.5))
            cyl(0.042, 0.042, 0.166, (bx - 0.21, 0.79, cz + 0.15), "cream_frost", seg=7,
                rot_g=(0, 0.35, math.pi * 0.5))
            cyl(0.068, 0.058, 0.058, (bx + 0.22, 0.76, cz + 0.14), "sponge_dark", seg=7)
            sphere((0.064, 0.042, 0.064), (bx + 0.22, 0.80, cz + 0.14), "mint_cream", seg=6, rings=3)
            sphere((0.024, 0.024, 0.024), (bx + 0.22, 0.84, cz + 0.14), "sun_yellow", seg=5, rings=3)

    # 5) Side Walls (-X, +X) & Back Wall (-Z) Windows & Service Details
    # Side windows at Y=1.24, Z=-0.22 (clean flat walls & sills at Y=0.80 for M3 upgrade_window anchor!)
    add_lattice_window((-wall_hw, 1.24, -0.22), 0.92, 0.76, facing="-X",
                       frame_col="cream_trim", sill_col="cream_trim", cols=3, rows=2,
                       shutter_col="terra_light")
    add_lattice_window((wall_hw, 1.24, -0.22), 0.92, 0.76, facing="+X",
                       frame_col="cream_trim", sill_col="cream_trim", cols=3, rows=2,
                       shutter_col="terra_light")

    # Back wall (-Z, Z = -1.34)
    add_lattice_window((-0.94, 1.24, z_back), 0.76, 0.72, facing="-Z",
                       frame_col="cream_trim", sill_col="cream_trim", cols=2, rows=2,
                       shutter_col="honey_wood")
    add_lattice_window((0.94, 1.24, z_back), 0.76, 0.72, facing="-Z",
                       frame_col="cream_trim", sill_col="cream_trim", cols=2, rows=2,
                       shutter_col="honey_wood")
    # Rear wooden delivery door cleanly proud of stone plinth (z_back - 0.035 -> zero seam!)
    box((0.76, 1.48, 0.055), (0.0, 0.75, z_back - 0.032), "oak")
    box((0.84, 0.075, 0.085), (0.0, 1.51, z_back - 0.036), "cream_trim")
    box((0.44, 0.44, 0.022), (0.0, 1.12, z_back - 0.062), "TownGlass")
    box((0.44, 0.024, 0.018), (0.0, 1.12, z_back - 0.075), "cream_trim")
    box((0.024, 0.44, 0.018), (0.0, 1.12, z_back - 0.075), "cream_trim")
    sphere((0.026, 0.026, 0.026), (-0.24, 0.72, z_back - 0.076), "StarBrass", seg=6, rings=3)
    # Tucked cream milk churn & wooden pastry supply crate on back (Z >= -1.56)
    cyl(0.11, 0.11, 0.24, (0.60, 0.14, z_back - 0.14), "cream_trim", seg=8)
    cyl(0.11, 0.065, 0.08, (0.60, 0.30, z_back - 0.14), "cream_trim", seg=8)
    cyl(0.072, 0.072, 0.035, (0.60, 0.355, z_back - 0.14), "StarBrass", seg=8)
    box((0.36, 0.26, 0.22), (-0.64, 0.15, z_back - 0.14), "honey_wood")
    box((0.38, 0.04, 0.24), (-0.64, 0.29, z_back - 0.14), "oak")

    # 6) Low Terracotta Hip Roof (赤陶矮屋顶) + Cream Scalloped Eave Trim (奶油色檐边)
    roof_cz = -0.16
    roof_w = 3.66    # X in [-1.83, +1.83] (<= 1.92)
    roof_d = 2.86    # Z in [-1.59, +1.27] (<= 1.67)

    # Thick cream cornice box & eave soffit (Y = 1.97..2.09)
    box((roof_w, 0.11, roof_d), (0.0, 2.025, roof_cz), "cream_trim", bevel=0.010)
    # Continuous compact scalloped cream frosting valance along all 4 eaves!
    hz_r = roof_d * 0.5 - 0.025
    hw_r = roof_w * 0.5 - 0.025
    add_scallop_strip((-hw_r + 0.04, 1.975, roof_cz + hz_r), (hw_r - 0.04, 1.975, roof_cz + hz_r),
                      1.975, 0.105, 0.048, 13, "cream_frost")
    add_scallop_strip((hw_r - 0.04, 1.975, roof_cz - hz_r), (-hw_r + 0.04, 1.975, roof_cz - hz_r),
                      1.975, 0.105, 0.048, 13, "cream_frost")
    add_scallop_strip((-hw_r, 1.975, roof_cz - hz_r + 0.04), (-hw_r, 1.975, roof_cz + hz_r - 0.04),
                      1.975, 0.105, 0.048, 10, "cream_frost")
    add_scallop_strip((hw_r, 1.975, roof_cz + hz_r - 0.04), (hw_r, 1.975, roof_cz - hz_r + 0.04),
                      1.975, 0.105, 0.048, 10, "cream_frost")

    # Warm cedar exposed rafter tails tucked neatly under the cream eave
    for i in range(7):
        rx = -1.44 + 2.88 * (i / 6.0)
        for sz_edge in (roof_cz + roof_d * 0.5 - 0.12, roof_cz - roof_d * 0.5 + 0.12):
            box((0.062, 0.062, 0.22), (rx, 1.93, sz_edge), "cedar")

    # Low Terracotta Two-Tier Hip Roof (Y = 2.08..2.74)
    add_frustum_hip_roof((0.0, roof_cz), 2.08, 2.44, roof_w - 0.04, roof_d - 0.04,
                         2.74, 2.06, "terra_roof")
    add_frustum_hip_roof((0.0, roof_cz), 2.43, 2.50, 2.82, 2.14, 2.74, 2.06, "cream_trim")
    add_frustum_hip_roof((0.0, roof_cz), 2.50, 2.74, 2.70, 2.02, 1.84, 1.38, "terra_light")

    # Exact flush-aligned terracotta standing-seam tile ribs on all 4 lower slopes (via add_beam_between!)
    for idx, sx in enumerate((-1.28, -0.85, -0.425, 0.0, 0.425, 0.85, 1.28)):
        rcol = "terra_dark" if idx % 2 == 0 else "terra_light"
        for sgn in (-1, 1):
            p0 = (sx, 2.10, roof_cz + sgn * (roof_d * 0.5 - 0.04))
            p1 = (sx * 0.75, 2.445, roof_cz + sgn * 1.03)
            add_beam_between(p0, p1, 0.068, 0.042, rcol)
    for idx, sz_off in enumerate((-0.82, -0.41, 0.0, 0.41, 0.82)):
        rcol = "terra_dark" if idx % 2 == 0 else "terra_light"
        for sgn in (-1, 1):
            p0 = (sgn * (roof_w * 0.5 - 0.04), 2.10, roof_cz + sz_off)
            p1 = (sgn * 1.37, 2.445, roof_cz + sz_off * 0.74)
            add_beam_between(p0, p1, 0.068, 0.042, rcol)

    # 4 Cream Hip Ridge Caps along the 4 diagonal roof hips
    for sx in (-1, 1):
        for sz in (-1, 1):
            p0 = (sx * (roof_w * 0.5 - 0.04), 2.09, roof_cz + sz * (roof_d * 0.5 - 0.04))
            p1 = (sx * 0.92, 2.74, roof_cz + sz * 0.69)
            add_beam_between(p0, p1, 0.074, 0.074, "cream_trim")

    # Flat crown terrace trim & brass corner finials (Y = 2.74..2.98)
    box((1.92, 0.08, 1.46), (0.0, 2.76, roof_cz), "cream_trim", bevel=0.010)
    box((1.72, 0.05, 1.26), (0.0, 2.82, roof_cz), "buttercream")
    for sx in (-1, 1):
        for sz in (-1, 1):
            cyl(0.040, 0.040, 0.13, (sx * 0.88, 2.86, roof_cz + sz * 0.65), "cream_trim", seg=6)
            sphere((0.045, 0.045, 0.045), (sx * 0.88, 2.95, roof_cz + sz * 0.65), "StarBrass", seg=6, rings=3)

    # 7) ICONIC ROOFTOP DESSERT SCULPTURE (斜俯视时由屋顶甜品造型辨认!)
    add_tiered_cake((0.0, 2.835, roof_cz), radius=0.56, scale=1.0, style="rooftop")

    return vk.finalize_and_export(
        "bakery",
        os.path.join(OUT_DIR, "bakery.glb"),
        os.path.join(SRC_DIR, "bakery.blend"),
    )


# ---------------------------------------------------------------------------
# 2. flower_shop.glb — 四季花房 (7x7 grid, max 3.34 x 3.60 x 3.34 m)
# ---------------------------------------------------------------------------

def add_pitched_roof_slab(p_eave_x, p_ridge_x, y_eave, y_ridge, z_min, z_max,
                          thickness, roof_col, batten_col=None, eave_trim_col=None,
                          rafter_count=4, batten_count=4):
    """Solid pitched roof slab — always computes left-to-right slope angle so normals ALWAYS point up!"""
    # Order endpoints strictly left-to-right so roll is in (-pi/2, +pi/2)
    if p_eave_x < p_ridge_x:
        x0, y0, x1, y1 = p_eave_x, y_eave, p_ridge_x, y_ridge
    else:
        x0, y0, x1, y1 = p_ridge_x, y_ridge, p_eave_x, y_eave

    dx = x1 - x0
    dy = y1 - y0
    slope_len = math.hypot(dx, dy)
    roll = math.atan2(dy, dx)  # strictly in (-pi/2, +pi/2)
    # Upward unit normal to roof plane in Godot XY
    nx = -dy / slope_len
    ny = dx / slope_len  # always > 0!
    mx = (x0 + x1) * 0.5
    my = (y0 + y1) * 0.5
    mz = (z_min + z_max) * 0.5
    zd = z_max - z_min

    # Main solid timber/shingle roof deck
    box((slope_len, thickness, zd), (mx, my, mz), roof_col, rot_g=(0, 0, roll))

    # Crisp thin standing-seam / batten ribs running down the slope (adds tactile texture without stripey look!)
    if batten_col and batten_count > 0:
        for k in range(batten_count):
            bz = z_min + 0.14 + (zd - 0.28) * (k / max(1, batten_count - 1))
            box((slope_len - 0.04, 0.028, 0.045),
                (mx + nx * (thickness * 0.55), my + ny * (thickness * 0.55), bz),
                batten_col, rot_g=(0, 0, roll))
        # Subtle mid-slope horizontal overlap lap shadow trim
        box((slope_len * 0.52, 0.018, zd - 0.08),
            (x0 + dx * 0.26 + nx * (thickness * 0.52), y0 + dy * 0.26 + ny * (thickness * 0.52), mz),
            batten_col, rot_g=(0, 0, roll))

    # Exposed timber rafters underneath
    for k in range(rafter_count):
        rz = z_min + 0.12 + (zd - 0.24) * (k / max(1, rafter_count - 1))
        box((slope_len + 0.03, 0.068, 0.060),
            (mx - nx * (thickness * 0.68), my - ny * (thickness * 0.68), rz),
            "oak", rot_g=(0, 0, roll))

    # Blue-green cornice eaves & gable bargeboards (蓝绿色檐口!)
    if eave_trim_col:
        box((0.065, 0.135, zd + 0.04), (p_eave_x, y_eave - 0.025, mz), eave_trim_col, bevel=0.006)
        for z_edge in (z_min + 0.02, z_max - 0.02):
            box((slope_len + 0.05, thickness * 1.28, 0.068),
                (mx + nx * 0.012, my + ny * 0.012, z_edge),
                eave_trim_col, rot_g=(0, 0, roll))


def add_gable_infill_x(x_left, x_right, x_peak, y_base, y_peak, z_pos, thickness, color_or_mat):
    """Triangular gable end wall lying in XY plane at z_pos with finite thickness along Z."""
    bm = bmesh.new()
    hz = thickness * 0.5
    f0 = bm.verts.new(vk.g2b(x_left, y_base, z_pos + hz))
    f1 = bm.verts.new(vk.g2b(x_right, y_base, z_pos + hz))
    f2 = bm.verts.new(vk.g2b(x_peak, y_peak, z_pos + hz))
    b0 = bm.verts.new(vk.g2b(x_left, y_base, z_pos - hz))
    b1 = bm.verts.new(vk.g2b(x_right, y_base, z_pos - hz))
    b2 = bm.verts.new(vk.g2b(x_peak, y_peak, z_pos - hz))
    bm.faces.new((f0, f1, f2))
    bm.faces.new((b1, b0, b2))
    bm.faces.new((f0, b0, b1, f1))
    bm.faces.new((f1, b1, b2, f2))
    bm.faces.new((f2, b2, b0, f0))
    return vk._new_obj("GableWall", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.05, shade_bot=0.84, smooth=False)


def build_flower_shop():
    vk.clear_scene()

    # Strictly inside 7x7 grid = 3.50 x 3.50 m, max envelope 3.34 x 3.60 x 3.34 m:
    # X in [-1.62, +1.62], Y in [0.000, ~3.55], Z in [-1.62, +1.58]
    # Main entrance on +Z centered at X = 0.0 with >= 1.04 m flush zero-step passage!

    # 1) Ground flush stone-and-timber courtyard mat (minY = 0.000, Y top = 0.018 -> ZERO step!)
    box((3.16, 0.018, 3.12), (0.0, 0.009, 0.0), "pave_warm")
    for k in range(3):
        pz = 0.88 + k * 0.28
        box((0.92, 0.006, 0.22), (0.0, 0.019, pz), "stone_light" if k % 2 == 0 else "cream_trim")

    # 2) Main Florist Cottage Body (Higher left-center cottage + lower staggered right wing)
    x_l = -1.34
    x_r = 1.34
    z_b = -1.34
    z_f = 0.68
    z_mid = (z_b + z_f) * 0.5
    body_d = z_f - z_b

    # Lower coursed stone foundation skirting (Y = 0.00..0.44)
    box((x_r - x_l + 0.04, 0.44, body_d + 0.04), (0.0, 0.22, z_mid), "stone_mid", bevel=0.008)
    # Main warm cream stucco cottage volumes
    box((1.88, 1.68, body_d), (-0.40, 0.44 + 0.84, z_mid), "cream_wall", bevel=0.010)
    box((0.80, 1.50, body_d), (0.94, 0.44 + 0.75, z_mid), "cream_wall", bevel=0.010)

    # Exposed timber corner posts
    for px in (-1.34, 0.54, 1.34):
        ph = 2.12 if px < 1.0 else 1.94
        for pz in (z_b, z_f):
            box((0.11, ph, 0.11), (px, ph * 0.5, pz), "oak")

    # Split horizontal timber waist belt at Y = 0.46 so it NEVER clips across front or back door!
    for sx in (-1, 1):
        box((0.055, 0.06, body_d + 0.08), (sx * (x_r + 0.025), 0.46, z_mid), "oak")
    # Front waist belt flanking doorway (X in [-1.36, -0.52] and [+0.52, +1.36])
    box((0.84, 0.06, 0.055), (-0.94, 0.46, z_f + 0.025), "oak")
    box((0.84, 0.06, 0.055), (0.94, 0.46, z_f + 0.025), "oak")
    # Back waist belt flanking back door (X in [-1.36, -0.32] and [+0.42, +1.36])
    box((1.04, 0.06, 0.055), (-0.84, 0.46, z_b - 0.025), "oak")
    box((0.94, 0.06, 0.055), (0.89, 0.46, z_b - 0.025), "oak")

    # Teal cornice belts along upper walls
    box((1.94, 0.065, body_d + 0.08), (-0.40, 2.08, z_mid), "teal_eave")
    box((0.84, 0.065, body_d + 0.08), (0.94, 1.92, z_mid), "teal_eave")

    # 3) STAGGERED DOUBLE-PITCH ROOF & PERGOLA (错落双坡棚架 + 蓝绿色檐口 + 保留屋顶结构!)
    # Pitch A (Main higher solid shingled gable on left-center: X -1.56..+0.62, peak X=-0.44, Y=3.34)
    peak_x = -0.44
    peak_y = 3.34
    z_roof_min = -1.52
    z_roof_max = 0.92
    add_gable_infill_x(-1.34, 0.54, peak_x, 2.10, peak_y - 0.06, z_f - 0.02, 0.10, "cream_wall")
    add_gable_infill_x(-1.34, 0.54, peak_x, 2.10, peak_y - 0.06, z_b + 0.02, 0.10, "cream_wall")
    for gz in (z_f + 0.04, z_b - 0.04):
        box((0.075, 1.10, 0.045), (peak_x, 2.65, gz), "oak")
        box((1.72, 0.065, 0.045), (-0.40, 2.14, gz), "oak")
        if gz > 0:
            box((0.36, 0.36, 0.045), (peak_x, 2.58, gz + 0.01), "teal_eave")
            box((0.26, 0.26, 0.024), (peak_x, 2.58, gz + 0.028), "TownGlass")
            box((0.26, 0.024, 0.020), (peak_x, 2.58, gz + 0.042), "cream_trim")
            box((0.024, 0.26, 0.020), (peak_x, 2.58, gz + 0.042), "cream_trim")

    # Left & Right slopes of Main Pitch A (solid shingled wood roof with subtle standing battens + teal eaves!)
    add_pitched_roof_slab(-1.56, peak_x, 2.06, peak_y, z_roof_min, z_roof_max,
                          0.092, "shingle_cedar", batten_col="shingle_dark",
                          eave_trim_col="teal_eave", rafter_count=4, batten_count=5)
    add_pitched_roof_slab(0.62, peak_x, 2.16, peak_y, z_roof_min, z_roof_max,
                          0.092, "shingle_cedar", batten_col="shingle_dark",
                          eave_trim_col="teal_eave", rafter_count=4, batten_count=5)
    # Teal ridge beam + StarBrass botanical finials (max Y = 3.54 m <= 3.60 m!)
    box((0.16, 0.10, z_roof_max - z_roof_min + 0.06), (peak_x, peak_y + 0.05, (z_roof_min + z_roof_max) * 0.5),
        "teal_dark", bevel=0.008)
    for fz in (z_roof_min + 0.06, z_roof_max - 0.06):
        cyl(0.026, 0.014, 0.11, (peak_x, peak_y + 0.12, fz), "StarBrass", seg=6)
        sphere((0.036, 0.036, 0.036), (peak_x, peak_y + 0.18, fz), "StarBrass", seg=6, rings=3)

    # Pitch B (Lower Offset Second Pitch on Right Wing — Exact Left-to-Right Slope Angle!)
    # Runs cleanly above pergola from upper junction X = +0.52 (Y = 2.54) down to right eave X = +1.58 (Y = 1.96)
    p2_x_lo, p2_y_lo = 0.52, 2.54
    p2_x_hi, p2_y_hi = 1.58, 1.96
    p2_dx = p2_x_hi - p2_x_lo
    p2_dy = p2_y_hi - p2_y_lo
    p2_len = math.hypot(p2_dx, p2_dy)
    p2_roll = math.atan2(p2_dy, p2_dx)  # -28.7 deg -> strictly upward normal, clears pergola!
    p2_nx = -p2_dy / p2_len
    p2_ny = p2_dx / p2_len
    p2_mx = (p2_x_lo + p2_x_hi) * 0.5
    p2_my = (p2_y_lo + p2_y_hi) * 0.5

    # Back half of Pitch B (Z in [-1.46, -0.22]): SOLID sage-teal shingled slope!
    add_pitched_roof_slab(p2_x_hi, p2_x_lo, p2_y_hi, p2_y_lo, -1.46, -0.22,
                          0.088, "shingle_sage", batten_col="teal_dark",
                          eave_trim_col="teal_eave", rafter_count=3, batten_count=3)

    # Front conservatory skylight bay of Pitch B (Z in [-0.22, +0.92]):
    # Prominent exposed solid oak rafters + teal cornice/bargeboard + SINGLE GreenhousePane skylight quad!
    for rz in (-0.22, 0.34, 0.88):
        box((p2_len + 0.03, 0.078, 0.068), (p2_mx, p2_my, rz), "oak", rot_g=(0, 0, p2_roll))
    # Front teal bargeboard seamlessly aligned along the exact slope
    box((p2_len + 0.06, 0.115, 0.068), (p2_mx + p2_nx * 0.014, p2_my + p2_ny * 0.014, 0.92),
        "teal_eave", rot_g=(0, 0, p2_roll))
    # Right lower teal eave fascia running cleanly full length of Pitch B (Z in [-1.46, +0.94])
    box((0.068, 0.135, 2.42), (p2_x_hi, p2_y_hi - 0.025, -0.26), "teal_eave", bevel=0.006)
    # Mid-slope timber purlin across skylight bay
    box((0.055, 0.055, 1.12), (p2_mx + p2_nx * 0.015, p2_my + p2_ny * 0.015, 0.34), "oak",
        rot_g=(0, 0, p2_roll))
    # SINGLE-LAYER transparent GreenhousePane skylight sheet (strictly <= 1 transparent layer!)
    add_quad((0.56, 2.515, -0.20), (1.53, 1.985, -0.20), (1.53, 1.985, 0.87), (0.56, 2.515, 0.87),
             "GreenhousePane", prefix="SkylightPane", smooth=False)
    # Opaque interior cream/wood walls underneath Pitch B (prevents any second transparent surface!)
    add_gable_infill_x(0.54, 1.34, 0.54, 1.92, 2.48, z_b + 0.02, 0.10, "cream_wall")
    add_gable_infill_x(0.54, 1.34, 0.54, 1.92, 2.48, z_f - 0.02, 0.09, "cream_wall")

    # 4) Front Open Timber Pergola Trellis (前廊木棚架: Z in [+0.68, +1.46], cleanly below Pitch B eave!)
    perg_y = 1.82
    perg_z = 1.42
    for px in (-1.38, -0.58, 0.58, 1.38):
        box((0.12, 0.12, 0.12), (px, 0.06, perg_z), "stone_dark")
        box((0.088, perg_y - 0.10, 0.088), (px, 0.12 + (perg_y - 0.10) * 0.5, perg_z), "oak")
        if abs(px) > 1.0:
            sx = -1 if px > 0 else 1
            box((0.055, 0.26, 0.055), (px + sx * 0.11, perg_y - 0.17, perg_z), "cedar",
                rot_g=(0, 0, -sx * 0.72))
        else:
            box((0.055, 0.26, 0.055), (px, perg_y - 0.17, perg_z - 0.11), "cedar",
                rot_g=(0.72, 0, 0))
    # Front teal-painted pergola fascia beam & side oak tie beams
    box((2.96, 0.090, 0.092), (0.0, perg_y + 0.02, perg_z), "teal_eave", bevel=0.006)
    for px in (-1.38, -0.58, 0.58, 1.38):
        box((0.075, 0.080, 0.84), (px, perg_y + 0.02, 1.05), "oak")
    # Overhead open wooden pergola shade slats (Z in [+0.96, +1.44], zero collision with Pitch B!)
    for i in range(4):
        sz = 0.96 + i * 0.155
        box((2.92, 0.034, 0.060), (0.0, perg_y + 0.082, sz), "honey_wood")
    # Climbing vine clusters & vibrant blossoms along the pergola header
    for vx, vcol in ((-1.10, "rose_bloom"), (-0.76, "white_bloom"), (0.80, "sun_yellow"), (1.14, "lavender")):
        add_foliage_tuft((vx, perg_y + 0.065, perg_z + 0.02), 0.17, 0.11, "leaf_bright", seed=int((vx + 2) * 30))
        add_sculpted_flower((vx + 0.04, perg_y + 0.14, perg_z + 0.05), 0.078, vcol, tilt_g=(0.55, 0, 0))

    # 5) Centered +Z Cottage Doorway (X = 0.0, clear 1.04 m flush approach, ZERO step!)
    door_w = 0.90
    door_h = 1.64
    for sx in (-1, 1):
        box((0.09, door_h + 0.08, 0.09), (sx * 0.49, (door_h + 0.08) * 0.5, z_f + 0.020), "cream_trim")
    box((1.08, 0.09, 0.10), (0.0, door_h + 0.06, z_f + 0.020), "cream_trim")
    box((door_w, door_h, 0.055), (0.0, door_h * 0.5, z_f + 0.016), "teal_dark")
    # Upper 2x2 wood-grid window on door (TownGlass)
    box((0.58, 0.64, 0.022), (0.0, 1.18, z_f + 0.046), "TownGlass")
    box((0.58, 0.026, 0.020), (0.0, 1.18, z_f + 0.060), "cream_trim")
    box((0.026, 0.64, 0.020), (0.0, 1.18, z_f + 0.060), "cream_trim")
    # Clean lower recessed panel & StarBrass doorknob
    box((0.60, 0.44, 0.020), (0.0, 0.42, z_f + 0.046), "teal_soft")
    sphere((0.030, 0.030, 0.030), (0.32, 0.80, z_f + 0.072), "StarBrass", seg=6, rings=3)
    # Flush timber threshold plate (Y = 0.000..0.020, NO step!)
    box((0.96, 0.020, 0.10), (0.0, 0.010, z_f + 0.04), "oak")

    # Warm Lanterns (separate Lantern material, ZERO embedded lights!)
    for sx in (-1, 1):
        add_compact_lantern((sx * 0.56, 1.46, z_f + 0.15), scale=0.78, wall_offset_g=(0.0, 0.0, -0.09))
    add_compact_lantern((0.0, 1.64, 1.12), scale=0.78, hanging=True)

    # 6) Wood Lattice Windows (木格窗) on Front, Left, Right, and Back Walls
    add_lattice_window((-0.94, 1.24, z_f), 0.56, 0.72, facing="+Z",
                       frame_col="honey_wood", sill_col="cream_trim", cols=2, rows=3)
    add_lattice_window((0.94, 1.16, z_f), 0.56, 0.80, facing="+Z",
                       frame_col="honey_wood", sill_col="cream_trim", cols=2, rows=3)
    add_lattice_window((x_l, 1.28, -0.34), 1.04, 0.76, facing="-X",
                       frame_col="honey_wood", sill_col="cream_trim", cols=3, rows=2,
                       shutter_col="teal_soft")
    add_lattice_window((x_r, 1.16, -0.34), 1.04, 0.70, facing="+X",
                       frame_col="honey_wood", sill_col="cream_trim", cols=3, rows=2,
                       shutter_col="teal_soft")
    add_lattice_window((-0.78, 1.28, z_b), 0.76, 0.72, facing="-Z",
                       frame_col="honey_wood", sill_col="cream_trim", cols=3, rows=2)
    add_lattice_window((0.86, 1.14, z_b), 0.66, 0.64, facing="-Z",
                       frame_col="honey_wood", sill_col="cream_trim", cols=2, rows=2)
    # Clean back garden wooden door (proud of stone plinth -> zero seam!)
    box((0.66, 1.44, 0.055), (0.06, 0.73, z_b - 0.032), "oak")
    box((0.74, 0.075, 0.085), (0.06, 1.47, z_b - 0.036), "teal_eave")
    box((0.36, 0.42, 0.022), (0.06, 1.08, z_b - 0.062), "TownGlass")
    box((0.36, 0.022, 0.018), (0.06, 1.08, z_b - 0.075), "cream_trim")
    box((0.022, 0.42, 0.018), (0.06, 1.08, z_b - 0.075), "cream_trim")
    sphere((0.026, 0.026, 0.026), (-0.16, 0.70, z_b - 0.076), "StarBrass", seg=6, rings=3)

    # 7) TIERED FLOWER BUCKETS & VIBRANT 3D FLOWER CLUSTERS FLANKING THE DOOR (门边分层花桶与实体花簇!)
    for side in (-1, 1):
        cx = side * 0.98
        for dx in (-0.34, 0.34):
            box((0.045, 0.50, 0.28), (cx + dx, 0.25, 0.94), "oak")
            box((0.045, 0.22, 0.30), (cx + dx, 0.11, 1.24), "oak")
        box((0.76, 0.038, 0.30), (cx, 0.49, 0.94), "honey_wood")
        box((0.76, 0.038, 0.30), (cx, 0.22, 1.26), "honey_wood")

    # Left: Spring Sakura & Summer Sunflowers
    add_floral_bucket((-1.16, 0.51, 0.94), 0.095, 0.125, 0.22, "oak", "StarBrass",
                      ["rose_bloom", "pink_icing", "white_bloom"], "leaf_bright", seed=11)
    add_floral_bucket((-0.80, 0.51, 0.94), 0.095, 0.125, 0.24, "teal_soft", "StarBrass",
                      ["sun_yellow", "apricot_bloom", "sun_yellow"], "leaf_mid", seed=12)
    add_floral_bucket((-1.16, 0.24, 1.26), 0.100, 0.130, 0.21, "terra_light", "terra_dark",
                      ["tulip_red", "rose_bloom", "pink_icing"], "leaf_mid", seed=13)
    add_floral_bucket((-0.80, 0.24, 1.26), 0.100, 0.130, 0.20, "oak", "WroughtIron",
                      ["lavender", "white_bloom", "pink_icing"], "leaf_dark", seed=14)

    # Right: Autumn Marigolds/Tulips & Winter Snowdrops/Lavender
    add_floral_bucket((0.80, 0.51, 0.94), 0.095, 0.125, 0.24, "oak", "StarBrass",
                      ["apricot_bloom", "sun_yellow", "tulip_red"], "leaf_mid", seed=21)
    add_floral_bucket((1.16, 0.51, 0.94), 0.095, 0.125, 0.22, "teal_eave", "StarBrass",
                      ["lavender", "rose_bloom", "white_bloom"], "leaf_dark", seed=22)
    add_floral_bucket((0.80, 0.24, 1.26), 0.100, 0.130, 0.20, "terra_roof", "terra_dark",
                      ["sun_yellow", "apricot_bloom", "rose_bloom"], "leaf_bright", seed=23)
    add_floral_bucket((1.16, 0.24, 1.26), 0.100, 0.130, 0.21, "oak", "StarBrass",
                      ["white_bloom", "pink_icing", "rose_bloom"], "leaf_dark", seed=24)

    # 8) Compact Side Flower Racks & Back Pots (花盆和侧架收在地界内! Strictly inside |X|<=1.62, |Z|<=1.62)
    for side in (-1, 1):
        rx = side * 1.46
        for rz in (-0.78, 0.10):
            box((0.04, 0.72, 0.04), (rx + side * 0.08, 0.38, rz), "oak")
        for sy in (0.34, 0.70):
            box((0.20, 0.032, 0.94), (rx, sy, -0.34), "honey_wood")
        for idx, pz in enumerate((-0.64, -0.34, -0.04)):
            pcol = ["terra_light", "terra_roof", "cream_trim"][(idx + (1 if side > 0 else 0)) % 3]
            cyl(0.055, 0.072, 0.11, (rx, 0.77, pz), pcol, seg=7)
            add_foliage_tuft((rx, 0.82, pz), 0.095, 0.075, "leaf_mid", seed=50 + idx + side * 7)
            bcol = ["rose_bloom", "sun_yellow", "lavender", "apricot_bloom"][(idx + (2 if side > 0 else 0)) % 4]
            add_sculpted_flower((rx, 0.895, pz), 0.064, bcol, petals=5)
        cyl(0.062, 0.078, 0.12, (rx, 0.42, -0.52), "terra_roof", seg=7)
        cyl(0.062, 0.078, 0.12, (rx, 0.42, -0.18), "terra_light", seg=7)

    # Back-side tucked rain barrel & terracotta planter (Z >= -1.56, strictly inside lot!)
    cyl(0.14, 0.155, 0.36, (-0.76, 0.20, z_b - 0.16), "oak", seg=8)
    cyl(0.152, 0.152, 0.025, (-0.76, 0.10, z_b - 0.16), "WroughtIron", seg=8)
    cyl(0.158, 0.158, 0.025, (-0.76, 0.30, z_b - 0.16), "WroughtIron", seg=8)
    box((0.46, 0.18, 0.20), (0.86, 0.11, z_b - 0.14), "terra_roof")
    add_foliage_tuft((0.76, 0.20, z_b - 0.14), 0.11, 0.09, "leaf_bright", seed=91)
    add_foliage_tuft((0.96, 0.20, z_b - 0.14), 0.11, 0.09, "leaf_mid", seed=92)
    add_sculpted_flower((0.76, 0.285, z_b - 0.14), 0.064, "rose_bloom")
    add_sculpted_flower((0.96, 0.285, z_b - 0.14), 0.064, "sun_yellow")

    return vk.finalize_and_export(
        "flower_shop",
        os.path.join(OUT_DIR, "flower_shop.glb"),
        os.path.join(SRC_DIR, "flower_shop.blend"),
    )


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(SRC_DIR, exist_ok=True)
    b_tris, b_mats = build_bakery()
    f_tris, f_mats = build_flower_shop()
    print(f"[Z1 BUILD COMPLETE] bakery={b_tris} tris ({b_mats}), flower_shop={f_tris} tris ({f_mats})")

"""Group Z2 (M2) Original 3D Architectural Models for Starhaven (星穗镇 0.22.0):
  1. infirmary.glb - 保健室   (8x8 grid,  max 3.84 x 4.00 x 3.84 m)
  2. bathhouse.glb - 星穗汤屋 (10x8 grid, max 4.84 x 4.55 x 3.84 m)

Reuses shared coordinate & material helpers from 模型交付/common/valley_kit.py.
All paths are derived relative to this script directory (no machine-specific paths).

Coordinate convention:
  Godot (Y up, +Z front, +X right) <-> Blender (Z up, -Y front, +X right)
  Origin at bottom-center (0, 0, 0), identity root transform, minY = 0.000 m.
  Both buildings have their main entrance on +Z centered at X = 0.0 with a
  flush, zero-step >=1.0 m wide clear walk-in passage.
  bathhouse.glb additionally carries a clean Empty child node `SteamSocket`
  at the top of its copper exhaust pipe for future steam VFX attachment.
  Triangle budget: strictly within 1,000 - 8,000 tris per building, batched by material.
"""

import math
import os
import random
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "../../.."))
COMMON_DIR = os.path.join(ROOT, "模型交付", "common")
if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector
import valley_kit as vk

OUT_DIR = os.path.join(ROOT, "模型交付", "Z2")
SRC_DIR = os.path.join(OUT_DIR, "source")

# Exact bathhouse SteamSocket coordinates in Godot space (Y-up, +Z front, +X right)
STEAM_SOCKET_G = (2.060, 4.440, -0.820)

# Warm Starhaven Z2 palette extensions (baked to Pigment COLOR_0)
PAL = {
    # Infirmary: low milky-cream plaster + fresh mint-green roof + soothing herbs & cushions
    "milk_wall": "FBF4E2",
    "cream_trim": "FFF9EC",
    "cream_warm": "F3E7CC",
    "mint_roof": "6EC2A3",
    "mint_light": "8ED8BC",
    "mint_dark": "4C9D82",
    "mint_eave": "5FB597",
    "mint_soft": "C3ECDA",
    "bottle_aqua": "47B7B0",
    "bottle_neck": "8CE0D8",
    "cushion_cream": "FDF7E8",
    "blanket_mint": "96D9BE",
    "pillow_peach": "F4C4A4",
    "herb_dark": "34734E",
    "herb_mid": "4E9964",
    "herb_bright": "74C084",
    "chamomile": "FFF9E0",
    "chamomile_core": "F2C249",
    "lavender": "A580D8",
    "soil_dark": "654128",
    "interior_sun": "F6EAD0",

    # Bathhouse: warm timber beams + deep blue-green curved tile eaves + river stone + indigo noren
    "deep_teal_roof": "1E5863",
    "deep_teal_dark": "143F49",
    "deep_teal_hi": "2E737F",
    "warm_plaster": "F3E7CC",
    "hinoki": "E0B270",
    "honey_wood": "D89D58",
    "oak": "B57540",
    "cedar": "864A2E",
    "bark": "5A3828",
    "noren_indigo": "235164",
    "noren_band": "336E82",
    "stone_cap": "DCD5C4",
    "stone_light": "CEC6B4",
    "stone_mid": "ABA290",
    "stone_dark": "847D70",
    "pave_warm": "DFD6C4",
    "towel_cream": "FAF3E0",
    "towel_teal": "79B9B5",
}


def col(name):
    return PAL.get(name, vk.PALETTE.get(name, name))


# ---------------------------------------------------------------------------
# Crisp Low-Poly Architectural & Botanical Primitives (Strict Tri Discipline)
# ---------------------------------------------------------------------------

def box(size_g, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.0, bevel_seg=1,
        smooth=False, shade_top=1.06, shade_bot=0.82, jitter=0.0, rng=None):
    return vk.add_box(
        size_g, center_g, col(color_or_mat), rot_g=rot_g,
        bevel=bevel, bevel_seg=bevel_seg, smooth=smooth,
        shade_top=shade_top, shade_bot=shade_bot, jitter=jitter, rng=rng,
    )


def cyl(r_bot, r_top, height, center_g, color_or_mat, seg=8, rot_g=(0, 0, 0),
        bevel_caps=0.0, smooth=True, scale_xz=(1.0, 1.0), shade_top=1.06, shade_bot=0.82):
    return vk.add_cyl(
        r_bot, r_top, height, center_g, col(color_or_mat), seg=seg, rot_g=rot_g,
        bevel_caps=bevel_caps, smooth=smooth, scale_xz=scale_xz,
        shade_top=shade_top, shade_bot=shade_bot,
    )


def sphere(radii_g, center_g, color_or_mat, seg=6, rings=3, rot_g=(0, 0, 0),
           noise=0.0, seed=0, smooth=True, shade_top=1.08, shade_bot=0.80):
    return vk.add_sphere(
        radii_g, center_g, col(color_or_mat), seg=seg, rings=rings, rot_g=rot_g,
        noise=noise, seed=seed, smooth=smooth, shade_top=shade_top, shade_bot=shade_bot,
    )


def add_gem_bud(center_g, radius, height, color_or_mat, seg=5):
    """Ultra-compact 5-sided pyramidal/bipyramid finial or flower center (10 tris vs 36-tri sphere)."""
    bm = bmesh.new()
    ring = [
        bm.verts.new((math.cos(2.0 * math.pi * i / seg) * radius,
                      -math.sin(2.0 * math.pi * i / seg) * radius, 0.0))
        for i in range(seg)
    ]
    v_top = bm.verts.new((0.0, 0.0, height * 0.65))
    v_bot = bm.verts.new((0.0, 0.0, -height * 0.35))
    for i in range(seg):
        ni = (i + 1) % seg
        bm.faces.new((ring[i], ring[ni], v_top))
        bm.faces.new((ring[ni], ring[i], v_bot))
    return vk._new_obj("Bud", bm, center_g, (0, 0, 0), col(color_or_mat),
                       shade_top=1.12, shade_bot=0.82, smooth=False)


def add_beam_between(p0_g, p1_g, thickness_w, thickness_h, color_or_mat, up_hint=(0, 1, 0)):
    """Exact oriented 3D rectangular rib/beam connecting p0_g to p1_g."""
    a = vk.g2b(*p0_g)
    b = vk.g2b(*p1_g)
    axis = b - a
    if axis.length < 1e-5:
        return None
    t = axis.normalized()
    up_b = vk.g2b(*up_hint).normalized()
    if abs(t.dot(up_b)) > 0.96:
        up_b = Vector((1.0, 0.0, 0.0))
    side = t.cross(up_b).normalized()
    nrm = side.cross(t).normalized()
    hw, hh = thickness_w * 0.5, thickness_h * 0.5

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


def _rounded_rect_loop_2d(w, h, r, segs=2):
    """Returns CCW 2D points [(x, y), ...] for a rounded rectangle centered at (0, 0)."""
    r = max(0.004, min(r, w * 0.48, h * 0.48))
    hx = w * 0.5 - r
    hy = h * 0.5 - r
    pts = []
    corners = [
        (hx, hy, 0.0, math.pi * 0.5),
        (-hx, hy, math.pi * 0.5, math.pi),
        (-hx, -hy, math.pi, math.pi * 1.5),
        (hx, -hy, math.pi * 1.5, math.pi * 2.0),
    ]
    for cx, cy, a0, a1 in corners:
        for i in range(segs + 1):
            a = a0 + (a1 - a0) * (i / segs)
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def add_rounded_plate(w, h, depth, radius, center_g, facing, color_or_mat,
                      segs=2, smooth=False, single_sided=False):
    """Extruded rounded-corner plate oriented along facing ('+Z','-Z','+X','-X').
    When single_sided=True, emits a single outward-facing polygon (ideal for single-layer glass!).
    """
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    pts = _rounded_rect_loop_2d(w, h, radius, segs=segs)
    bm = bmesh.new()
    if single_sided:
        front = [bm.verts.new(vk.g2b(px, py, 0.0)) for px, py in pts]
        bm.faces.new(front)
    else:
        hz = depth * 0.5
        front = [bm.verts.new(vk.g2b(px, py, hz)) for px, py in pts]
        back = [bm.verts.new(vk.g2b(px, py, -hz)) for px, py in pts]
        bm.faces.new(front)
        bm.faces.new(list(reversed(back)))
        n = len(pts)
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((front[i], back[i], back[ni], front[ni]))
    return vk._new_obj("RoundPlate", bm, center_g, (0, yaw, 0), col(color_or_mat),
                       shade_top=1.07, shade_bot=0.80, smooth=smooth)


def add_rounded_ring_frame(w_in, h_in, r_in, border, depth, center_g, facing, color_or_mat, segs=2):
    """True hollow extruded rounded-corner window frame (genuine architectural thickness, crisp low-poly)."""
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    in_pts = _rounded_rect_loop_2d(w_in, h_in, r_in, segs=segs)
    out_pts = _rounded_rect_loop_2d(w_in + border * 2.0, h_in + border * 2.0, r_in + border, segs=segs)
    bm = bmesh.new()
    hz = depth * 0.5
    fi = [bm.verts.new(vk.g2b(px, py, hz)) for px, py in in_pts]
    fo = [bm.verts.new(vk.g2b(px, py, hz)) for px, py in out_pts]
    bi = [bm.verts.new(vk.g2b(px, py, -hz)) for px, py in in_pts]
    bo = [bm.verts.new(vk.g2b(px, py, -hz)) for px, py in out_pts]
    n = len(in_pts)
    for i in range(n):
        ni = (i + 1) % n
        # Front bezel, outer casing rim, inner window reveal (back sits flush against solid wall!)
        bm.faces.new((fi[i], fo[i], fo[ni], fi[ni]))
        bm.faces.new((fo[i], bo[i], bo[ni], fo[ni]))
        bm.faces.new((bi[i], fi[i], fi[ni], bi[ni]))
    return vk._new_obj("RoundFrame", bm, center_g, (0, yaw, 0), col(color_or_mat),
                       shade_top=1.08, shade_bot=0.80, smooth=False)


def add_rounded_window(center_g, width, height, radius, facing="+Z",
                       frame_col="cream_trim", accent_col="mint_eave",
                       sill_col="cream_trim", mullions_v=2, glass_mat="TownGlass"):
    """Signature Infirmary rounded-corner daylight window (圆角采光窗).
    Uses vertical slender mullions only (explicitly avoids any '+' medical cross!).
    """
    cx, cy, cz = center_g
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Outer mint halo trim + proud thick cream rounded casing
    if accent_col:
        add_rounded_ring_frame(width + 0.075, height + 0.075, radius + 0.036, 0.036, 0.052,
                               place(0, 0, 0.012), facing, accent_col, segs=2)
    add_rounded_ring_frame(width, height, radius, 0.052, 0.082,
                           place(0, 0, 0.028), facing, frame_col, segs=2)
    # Recessed single clean TownGlass rounded pane (single outward sheet proud of wall -> 0 z-fight!)
    add_rounded_plate(width + 0.018, height + 0.018, 0.018, radius + 0.006,
                      place(0, 0, 0.028), facing, glass_mat, segs=2, smooth=False, single_sided=True)
    # Slender vertical warm-wood mullions only (bright, airy, NO '+' cross!)
    for c in range(1, mullions_v):
        mx = -width * 0.5 + width * (c / mullions_v)
        dx_edge = abs(mx) - (width * 0.5 - radius)
        dy_trim = 0.0
        if dx_edge > 0.0:
            dy_trim = radius - math.sqrt(max(0.0, radius * radius - dx_edge * dx_edge))
        mh = max(0.06, height - dy_trim * 2.0 + 0.01)
        box((0.026, mh, 0.024), place(mx, 0, 0.042), "honey_wood", rot_g=(0, yaw, 0))
    # Sunlit sill shelf below rounded window
    box((width + 0.22, 0.052, 0.13), place(0, -height * 0.5 - 0.068, 0.042), sill_col,
        rot_g=(0, yaw, 0))


def add_compact_lantern(center_g, scale=1.0, hanging=False, wall_offset_g=None,
                        frame_mat="WroughtIron", cap_mat="WroughtIron", base_mat="StarBrass"):
    """Volumetric warm lantern with separate Lantern core (NO embedded light)."""
    cx, cy, cz = center_g
    s = float(scale)
    if hanging:
        cyl(0.011 * s, 0.011 * s, 0.16 * s, (cx, cy + 0.19 * s, cz), frame_mat, seg=5)
    elif wall_offset_g is not None:
        wx, wy, wz = wall_offset_g
        box((abs(wx) + 0.024 * s, 0.022 * s, abs(wz) + 0.024 * s),
            (cx + wx * 0.5, cy + 0.11 * s, cz + wz * 0.5), frame_mat)
        box((0.048 * s, 0.105 * s, 0.022 * s), (cx + wx, cy + 0.09 * s, cz + wz), frame_mat)
    cyl(0.096 * s, 0.026 * s, 0.068 * s, (cx, cy + 0.098 * s, cz), cap_mat, seg=6)
    cyl(0.066 * s, 0.075 * s, 0.145 * s, (cx, cy, cz), "Lantern", seg=6)
    cyl(0.084 * s, 0.066 * s, 0.032 * s, (cx, cy - 0.085 * s, cz), base_mat, seg=6)


def add_herb_tuft(base_g, radius, height, leaf_col="herb_mid", style="chamomile", seed=0):
    """Lush, compact 3D medicinal herb cluster (chamomile / lavender / mint — clear even at 96 px!)."""
    rng = random.Random(seed)
    bx, by, bz = base_g
    bm = bmesh.new()
    n_leaves = 5
    for i in range(n_leaves):
        ang = (2.0 * math.pi * i / n_leaves) + rng.uniform(-0.18, 0.18)
        ca, sa = math.cos(ang), math.sin(ang)
        px, py = -sa, ca
        L = radius * rng.uniform(0.95, 1.18)
        W = radius * 0.40
        H = height * rng.uniform(0.84, 1.18)
        v0 = bm.verts.new((ca * 0.012, -sa * 0.012, 0.0))
        v1 = bm.verts.new((ca * L * 0.52 + px * W, -(sa * L * 0.52 + py * W), H * 0.72))
        v2 = bm.verts.new((ca * L, -sa * L, H * 0.44))
        v3 = bm.verts.new((ca * L * 0.52 - px * W, -(sa * L * 0.52 - py * W), H * 0.72))
        v_mid = bm.verts.new((ca * L * 0.48, -sa * L * 0.48, H * 0.96))
        bm.faces.new((v0, v1, v_mid))
        bm.faces.new((v1, v2, v_mid))
        bm.faces.new((v2, v3, v_mid))
        bm.faces.new((v3, v0, v_mid))
        bm.faces.new((v0, v3, v2, v1))
    vk._new_obj("HerbTuft", bm, base_g, (0, 0, 0), col(leaf_col),
                shade_top=1.10, shade_bot=0.76, smooth=False)

    if style == "chamomile":
        for k in range(3):
            a = k * 2.1 + seed * 0.7
            ox = math.cos(a) * radius * 0.44
            oz = math.sin(a) * radius * 0.44
            fy = by + height * rng.uniform(0.92, 1.22)
            cyl(0.044, 0.046, 0.018, (bx + ox, fy, bz + oz), "chamomile", seg=5)
            add_gem_bud((bx + ox, fy + 0.014, bz + oz), 0.025, 0.024, "chamomile_core", seg=5)
    elif style == "lavender":
        for k in range(3):
            a = k * 2.1 + seed * 0.5
            ox = math.cos(a) * radius * 0.36
            oz = math.sin(a) * radius * 0.36
            sh = height * rng.uniform(1.08, 1.38)
            cyl(0.030, 0.012, sh * 0.72, (bx + ox, by + sh * 0.85, bz + oz), "lavender", seg=5)
    elif style == "mint":
        for k in range(2):
            a = k * 3.1 + seed
            add_gem_bud((bx + math.cos(a) * radius * 0.30, by + height * 0.98, bz + math.sin(a) * radius * 0.30),
                        0.056, 0.060, "herb_bright", seg=5)


def add_herb_box(center_g, length, depth, height, yaw=0.0, styles=("chamomile", "mint", "lavender"), seed=10):
    """Slatted wooden medicinal herb planter box (药草箱) with dark soil, lush 3D herbs & blank wooden tag."""
    cx, cy, cz = center_g
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Slatted wooden crate body + horizontal oak trim bands + cream rim + dark soil bed
    box((length, height - 0.03, depth), place(0, height * 0.5, 0), "honey_wood", rot_g=(0, yaw, 0))
    for ry in (height * 0.24, height * 0.68):
        box((length + 0.020, 0.032, depth + 0.020), place(0, ry, 0), "oak", rot_g=(0, yaw, 0))
    box((length + 0.04, 0.034, depth + 0.04), place(0, height - 0.01, 0), "cream_trim", rot_g=(0, yaw, 0))
    box((length - 0.05, 0.026, depth - 0.05), place(0, height - 0.004, 0), "soil_dark", rot_g=(0, yaw, 0))

    # Lush 3D sculpted medicinal herb clusters (clearly readable in overhead & 96px!)
    n = len(styles)
    for i, st in enumerate(styles):
        lx = -length * 0.34 + (length * 0.68) * (i / max(1, n - 1)) if n > 1 else 0.0
        lcol = ["herb_dark", "herb_mid", "herb_bright"][i % 3]
        add_herb_tuft(place(lx, height + 0.005, 0.0), min(0.145, depth * 0.62), 0.148,
                      leaf_col=lcol, style=st, seed=seed + i * 7)
    # Blank wooden botanical marker stake (ZERO text!)
    box((0.014, 0.13, 0.010), place(length * 0.24, height + 0.055, depth * 0.24), "oak", rot_g=(0, yaw, 0))
    box((0.062, 0.038, 0.012), place(length * 0.24, height + 0.115, depth * 0.24), "cream_trim", rot_g=(0, yaw, 0))


def add_reclining_chair(base_g, yaw=0.0, scale=1.0, with_blanket=True):
    """Clearly readable wooden reclining rest chair (可见的休息靠椅) with cushion, rolled pillow & mint blanket."""
    bx, by, bz = base_g
    s = float(scale)
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx * s, ly * s, lz * s))
        return (bx + v.x, by + v.y, bz + v.z)

    def bpart(sz, loc, c, rx=0.0, bevel=0.0):
        box((sz[0] * s, sz[1] * s, sz[2] * s), place(*loc), c,
            rot_g=(rx, yaw, 0.0), bevel=bevel * s)

    # Warm-oak lounge frame (legs, side rails, armrests)
    for sx in (-0.24, 0.24):
        bpart((0.044, 0.26, 0.044), (sx, 0.13, 0.30), "oak")
        bpart((0.044, 0.28, 0.044), (sx, 0.14, -0.24), "oak")
        bpart((0.042, 0.050, 0.68), (sx, 0.25, 0.04), "oak")
        bpart((0.036, 0.22, 0.036), (sx, 0.36, 0.24), "oak")
        bpart((0.036, 0.22, 0.036), (sx, 0.36, -0.18), "oak")
        bpart((0.058, 0.036, 0.52), (sx, 0.47, 0.03), "honey_wood")
    bpart((0.46, 0.032, 0.58), (0.0, 0.255, 0.05), "honey_wood")
    bpart((0.48, 0.46, 0.042), (0.0, 0.48, -0.28), "oak", rx=-0.52)
    # Plump padded ivory-cream lounge cushions (hero bevel kept on main cushion!)
    bpart((0.42, 0.088, 0.56), (0.0, 0.315, 0.06), "cushion_cream", bevel=0.016)
    bpart((0.41, 0.42, 0.082), (0.0, 0.505, -0.245), "cushion_cream", rx=-0.52, bevel=0.016)
    # Rolled soft peach-cream headrest pillow
    cyl(0.060 * s, 0.060 * s, 0.36 * s, place(0.0, 0.65, -0.31), "pillow_peach",
        seg=7, rot_g=(0.0, yaw, math.pi * 0.5))
    # Soft mint folded rest blanket draped over lower foot of chair
    if with_blanket:
        bpart((0.43, 0.046, 0.22), (0.0, 0.365, 0.23), "blanket_mint")
        bpart((0.43, 0.145, 0.042), (0.0, 0.295, 0.345), "blanket_mint")


def add_apothecary_emblem(center_g, facing="+Z", scale=1.0):
    """Iconic 3D sculpted leaf + apothecary glass bottle door ornament (叶片与药瓶组合的立体门饰).
    100% botanical & apothecary: NO crosses, NO logos, NO text!
    """
    cx, cy, cz = center_g
    s = float(scale)
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx * s, ly * s, lz * s))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Cream circular medallion backing + StarBrass outer bezel ring
    cyl(0.285 * s, 0.285 * s, 0.038 * s, place(0, 0, 0.0), "StarBrass", seg=14, rot_g=(math.pi * 0.5, yaw, 0))
    cyl(0.252 * s, 0.252 * s, 0.046 * s, place(0, 0, 0.008), "cream_trim", seg=14, rot_g=(math.pi * 0.5, yaw, 0))

    # Two bold sculpted 3D curved botanical leaves cradling the medicine bottle
    for side in (-1, 1):
        bm = bmesh.new()
        seg_n = 4
        top_r, bot_r = [], []
        for i in range(seg_n + 1):
            u = i / seg_n
            ang = math.radians(-82 + 128 * u)
            rad = 0.165 * s + 0.032 * s * math.sin(u * math.pi)
            lx = side * math.cos(ang) * rad
            ly = math.sin(ang) * rad - 0.015 * s
            hw = 0.058 * s * (math.sin(max(0.05, min(0.98, u * 0.92 + 0.05)) * math.pi) ** 0.70)
            if i == seg_n:
                hw = 0.004 * s
            rx_d = side * math.cos(ang)
            ry_d = math.sin(ang)
            z_f = (0.048 + 0.020 * math.sin(u * math.pi)) * s
            z_b = 0.026 * s
            p_in = (lx - rx_d * hw * 0.85, ly - ry_d * hw * 0.85)
            p_sp = (lx, ly)
            p_ou = (lx + rx_d * hw, ly + ry_d * hw)
            top_r.append([
                bm.verts.new(vk.g2b(p_in[0], p_in[1], z_f - 0.008 * s)),
                bm.verts.new(vk.g2b(p_sp[0], p_sp[1], z_f + 0.008 * s)),
                bm.verts.new(vk.g2b(p_ou[0], p_ou[1], z_f - 0.006 * s)),
            ])
            bot_r.append([
                bm.verts.new(vk.g2b(p_in[0], p_in[1], z_b)),
                bm.verts.new(vk.g2b(p_sp[0], p_sp[1], z_b)),
                bm.verts.new(vk.g2b(p_ou[0], p_ou[1], z_b)),
            ])
        for i in range(seg_n):
            t0, t1 = top_r[i], top_r[i + 1]
            b0, b1 = bot_r[i], bot_r[i + 1]
            bm.faces.new((t0[0], t0[1], t1[1], t1[0]))
            bm.faces.new((t0[1], t0[2], t1[2], t1[1]))
            bm.faces.new((b0[1], b0[0], b1[0], b1[1]))
            bm.faces.new((b0[2], b0[1], b1[1], b1[2]))
            bm.faces.new((b0[0], t0[0], t1[0], b1[0]))
            bm.faces.new((t0[2], b0[2], b1[2], t1[2]))
        bm.faces.new((bot_r[0][0], bot_r[0][1], top_r[0][1], top_r[0][0]))
        bm.faces.new((bot_r[0][1], bot_r[0][2], top_r[0][2], top_r[0][1]))
        bm.faces.new((top_r[-1][0], top_r[-1][1], bot_r[-1][1], bot_r[-1][0]))
        bm.faces.new((top_r[-1][1], top_r[-1][2], bot_r[-1][2], bot_r[-1][1]))
        lcol = "herb_mid" if side < 0 else "herb_bright"
        vk._new_obj("EmblemLeaf", bm, center_g, (0, yaw, 0), col(lcol),
                    shade_top=1.12, shade_bot=0.78, smooth=True)

    # Center sculpted 3D round-bellied apothecary medicine bottle
    bottle_profile = [
        (-0.155 * s, 0.055 * s),
        (-0.135 * s, 0.092 * s),
        (-0.065 * s, 0.105 * s),
        (0.005 * s, 0.090 * s),
        (0.055 * s, 0.044 * s),
        (0.118 * s, 0.044 * s),
        (0.138 * s, 0.056 * s),
    ]
    vk.add_lathe(bottle_profile, place(0.0, 0.0, 0.072), col("bottle_aqua"),
                 seg=10, scale_xz=(1.0, 0.65), rot_g=(0, yaw, 0), smooth=True)
    cyl(0.107 * s, 0.105 * s, 0.066 * s, place(0.0, -0.062, 0.072), "cream_trim",
        seg=10, scale_xz=(1.0, 0.66), rot_g=(0, yaw, 0))
    cyl(0.050 * s, 0.050 * s, 0.024 * s, place(0.0, 0.078, 0.072), "StarBrass",
        seg=8, scale_xz=(1.0, 0.68), rot_g=(0, yaw, 0))
    cyl(0.036 * s, 0.044 * s, 0.054 * s, place(0.0, 0.168, 0.072), "oak",
        seg=8, scale_xz=(1.0, 0.72), rot_g=(0, yaw, 0))
    add_gem_bud(place(0.0, -0.185, 0.066), 0.026 * s, 0.032 * s, "StarBrass", seg=5)


# ---------------------------------------------------------------------------
# 1. infirmary.glb — 保健室 (8x8 grid, max 3.84 x 4.00 x 3.84 m)
# ---------------------------------------------------------------------------

def build_infirmary():
    vk.clear_scene()

    wall_hw = 1.52
    z_back = -1.26
    z_front = 0.76
    z_mid = (z_back + z_front) * 0.5
    wall_d = z_front - z_back
    eave_y = 1.94

    # 1) Ground flush stone apron (minY = 0.000, Y top = 0.018 -> ZERO protruding step!)
    box((3.44, 0.018, 3.16), (0.0, 0.009, 0.00), "pave_warm")
    for k in range(3):
        pz = 0.94 + k * 0.24
        box((0.92, 0.005, 0.18), (0.0, 0.019, pz), "cream_trim" if k % 2 == 0 else "stone_light")

    # 2) Low Creamy-White Plaster Cottage Shell (低矮奶白墙面)
    box((wall_hw * 2.0 + 0.04, 0.32, wall_d + 0.04), (0.0, 0.16, z_mid), "stone_light")
    box((wall_hw * 2.0, eave_y - 0.30, wall_d), (0.0, 0.30 + (eave_y - 0.30) * 0.5, z_mid),
        "milk_wall", bevel=0.010)

    # Split waist molding at Y = 0.34 m (never crosses front or back door!)
    for sx in (-1, 1):
        box((0.055, 0.048, wall_d + 0.08), (sx * (wall_hw + 0.02), 0.34, z_mid), "cream_trim")
    box((0.98, 0.048, 0.055), (-1.04, 0.34, z_front + 0.02), "cream_trim")
    box((0.98, 0.048, 0.055), (1.04, 0.34, z_front + 0.02), "cream_trim")
    box((1.12, 0.048, 0.055), (-0.97, 0.34, z_back - 0.02), "cream_trim")
    box((1.12, 0.048, 0.055), (0.97, 0.34, z_back - 0.02), "cream_trim")

    # Soft mint frieze band & corner pilasters
    box((wall_hw * 2.0 + 0.08, 0.075, wall_d + 0.08), (0.0, 1.88, z_mid), "mint_soft")
    for sx in (-1, 1):
        for pz in (z_back, z_front):
            box((0.14, eave_y - 0.02, 0.14), (sx * (wall_hw - 0.01), (eave_y - 0.02) * 0.5, pz), "cream_trim")
            box((0.16, 0.34, 0.16), (sx * (wall_hw - 0.01), 0.17, pz), "stone_mid")

    # 3) Centered +Z Entrance Doorway (X = 0.0, >= 1.04 m clear zero-step walk-in passage!)
    door_w = 0.92
    door_h = 1.66
    for sx in (-1, 1):
        box((0.10, door_h + 0.10, 0.10), (sx * 0.51, (door_h + 0.10) * 0.5, z_front + 0.022), "cream_trim")
    box((1.14, 0.10, 0.12), (0.0, door_h + 0.08, z_front + 0.026), "cream_trim")
    box((door_w, door_h, 0.054), (0.0, door_h * 0.5, z_front + 0.016), "honey_wood")
    box((0.038, door_h - 0.06, 0.032), (0.0, door_h * 0.5, z_front + 0.040), "cream_trim")
    for sx in (-1, 1):
        add_rounded_plate(0.32, 0.68, 0.018, 0.11, (sx * 0.22, 1.18, z_front + 0.048), "+Z",
                          "TownGlass", segs=2, single_sided=True)
        add_rounded_ring_frame(0.32, 0.68, 0.11, 0.024, 0.030, (sx * 0.22, 1.18, z_front + 0.052),
                               "+Z", "cream_trim", segs=2)
        box((0.32, 0.44, 0.020), (sx * 0.22, 0.40, z_front + 0.044), "mint_soft")
        cyl(0.013, 0.013, 0.20, (sx * 0.052, 0.84, z_front + 0.080), "StarBrass", seg=6)
        for dy in (-0.075, 0.075):
            box((0.016, 0.016, 0.036), (sx * 0.052, 0.84 + dy, z_front + 0.060), "StarBrass")
    box((door_w + 0.08, 0.020, 0.10), (0.0, 0.010, z_front + 0.03), "StarBrass")

    # Flanking Warm Door Lanterns (separate Lantern material, strictly outside +-0.52 m passage!)
    for sx in (-1, 1):
        add_compact_lantern((sx * 0.56, 1.48, z_front + 0.15), scale=0.80,
                            wall_offset_g=(0.0, 0.0, -0.09),
                            frame_mat="WroughtIron", cap_mat="WroughtIron", base_mat="StarBrass")

    # 4) Front-Left Open Covered Sun-Veranda with CLEARLY VISIBLE Wooden Reclining Rest Chair + Tea Stool + Herb Box!
    ver_z = 1.44
    box((1.06, 0.022, 0.76), (-1.10, 0.029, 1.12), "honey_wood")
    for px in (-1.52, -0.60):
        box((0.12, 0.14, 0.12), (px, 0.07, ver_z), "stone_mid")
        box((0.088, 1.80, 0.088), (px, 0.14 + 0.90, ver_z), "cream_trim")
        box((0.050, 0.24, 0.050), (px, 1.76, ver_z - 0.12), "mint_eave", rot_g=(0.74, 0, 0))
    box((1.06, 0.085, 0.090), (-1.06, 1.90, ver_z), "cream_trim")
    for px in (-1.52, -0.60):
        box((0.075, 0.080, 0.72), (px, 1.90, 1.10), "cream_trim")
    add_compact_lantern((-1.06, 1.70, 1.24), scale=0.76, hanging=True)

    # VISIBLE WOODEN RECLINING REST CHAIR #1
    add_reclining_chair((-1.04, 0.040, 1.12), yaw=0.22, scale=0.94, with_blanket=True)
    # Round oak tea stool & ceramic teacup
    cyl(0.105, 0.105, 0.026, (-1.40, 0.30, 1.32), "honey_wood", seg=7)
    cyl(0.024, 0.028, 0.26, (-1.40, 0.17, 1.32), "oak", seg=5)
    cyl(0.068, 0.068, 0.020, (-1.40, 0.05, 1.32), "oak", seg=7)
    cyl(0.032, 0.038, 0.046, (-1.40, 0.336, 1.32), "cream_trim", seg=6)
    cyl(0.032, 0.032, 0.008, (-1.40, 0.358, 1.32), "mint_light", seg=6)

    # Wooden Herb Box #1 neatly along left veranda edge
    add_herb_box((-1.54, 0.018, 1.04), length=0.58, depth=0.22, height=0.30,
                 yaw=math.pi * 0.5, styles=("chamomile", "mint", "lavender"), seed=101)
    # Rounded-corner sunlit window behind veranda chair
    add_rounded_window((-1.06, 1.16, z_front), 0.72, 0.76, 0.18, facing="+Z",
                       frame_col="cream_trim", accent_col="mint_eave", mullions_v=2)

    # 5) Front-Right Sunlit Rounded-Corner Bay Window + Visible Indoor Rest Chair #2 + Herb Box #2
    bay_cx = 1.09
    bay_w = 0.98
    bay_d = 0.46
    bay_zc = z_front + bay_d * 0.5
    box((bay_w - 0.10, 1.24, 0.05), (bay_cx, 1.16, z_front + 0.02), "interior_sun")
    box((bay_w + 0.04, 0.32, bay_d + 0.04), (bay_cx, 0.16, bay_zc), "stone_light")
    box((bay_w, 0.24, bay_d), (bay_cx, 0.42, bay_zc), "milk_wall")
    box((bay_w + 0.08, 0.055, bay_d + 0.08), (bay_cx, 0.56, bay_zc + 0.01), "cream_trim")
    for sx in (-1, 1):
        box((0.085, 1.10, bay_d), (bay_cx + sx * (bay_w * 0.5 - 0.042), 1.12, bay_zc), "cream_trim")
    box((bay_w + 0.08, 0.24, bay_d + 0.06), (bay_cx, 1.78, bay_zc), "milk_wall")
    box((bay_w + 0.12, 0.065, bay_d + 0.10), (bay_cx, 1.66, bay_zc + 0.01), "mint_eave")
    box((bay_w - 0.12, 0.04, bay_d - 0.04), (bay_cx, 0.59, bay_zc), "honey_wood")
    add_reclining_chair((bay_cx + 0.03, 0.61, bay_zc - 0.02), yaw=-1.18, scale=0.68, with_blanket=True)
    # Indoor warm sunroom bulb (Lantern material!)
    add_gem_bud((bay_cx, 1.59, bay_zc + 0.02), 0.048, 0.056, "Lantern", seg=6)
    bay_front_z = z_front + bay_d
    add_rounded_ring_frame(0.74, 0.88, 0.22, 0.056, 0.078,
                           (bay_cx, 1.11, bay_front_z), "+Z", "cream_trim", segs=2)
    # SINGLE-LAYER GreenhousePane glass sheet
    add_rounded_plate(0.75, 0.89, 0.016, 0.22,
                      (bay_cx, 1.11, bay_front_z - 0.012), "+Z", "GreenhousePane", segs=2, single_sided=True)
    for mx in (-0.23, 0.23):
        box((0.026, 0.82, 0.024), (bay_cx + mx, 1.11, bay_front_z + 0.018), "honey_wood")
    add_rounded_window((bay_cx + bay_w * 0.5, 1.11, bay_zc), 0.24, 0.72, 0.09, facing="+X",
                       frame_col="cream_trim", accent_col=None, mullions_v=1)
    add_herb_box((bay_cx, 0.018, 1.40), length=0.84, depth=0.24, height=0.34,
                 yaw=0.0, styles=("lavender", "chamomile", "mint"), seed=102)

    # 6) Side Walls (-X, +X) & Back Wall (-Z) Rounded-Corner Daylight Windows & Herb Boxes
    add_rounded_window((-wall_hw, 1.16, -0.24), 1.12, 0.82, 0.22, facing="-X",
                       frame_col="cream_trim", accent_col="mint_eave", mullions_v=3)
    add_rounded_window((wall_hw, 1.16, -0.24), 1.12, 0.82, 0.22, facing="+X",
                       frame_col="cream_trim", accent_col="mint_eave", mullions_v=3)
    add_herb_box((-wall_hw - 0.13, 0.018, -0.24), length=0.92, depth=0.24, height=0.32,
                 yaw=-math.pi * 0.5, styles=("mint", "chamomile", "lavender"), seed=103)
    add_herb_box((wall_hw + 0.13, 0.018, -0.24), length=0.92, depth=0.24, height=0.32,
                 yaw=math.pi * 0.5, styles=("chamomile", "lavender", "mint"), seed=104)

    # Back wall (-Z, Z = -1.26)
    add_rounded_window((-0.94, 1.16, z_back), 0.72, 0.78, 0.18, facing="-Z",
                       frame_col="cream_trim", accent_col="mint_eave", mullions_v=2)
    add_rounded_window((0.94, 1.16, z_back), 0.72, 0.78, 0.18, facing="-Z",
                       frame_col="cream_trim", accent_col="mint_eave", mullions_v=2)
    box((0.72, 1.50, 0.054), (0.0, 0.76, z_back - 0.032), "honey_wood")
    box((0.82, 0.075, 0.082), (0.0, 1.53, z_back - 0.036), "cream_trim")
    add_rounded_plate(0.42, 0.48, 0.018, 0.14, (0.0, 1.12, z_back - 0.062), "-Z",
                      "TownGlass", segs=2, single_sided=True)
    add_rounded_ring_frame(0.42, 0.48, 0.14, 0.024, 0.028, (0.0, 1.12, z_back - 0.066),
                           "-Z", "cream_trim", segs=2)
    add_gem_bud((-0.23, 0.72, z_back - 0.076), 0.026, 0.032, "StarBrass", seg=5)
    add_herb_box((-0.94, 0.018, z_back - 0.16), length=0.68, depth=0.22, height=0.28,
                 yaw=math.pi, styles=("lavender", "mint"), seed=105)
    box((0.74, 0.044, 0.24), (0.94, 0.30, z_back - 0.16), "honey_wood")
    box((0.68, 0.050, 0.21), (0.94, 0.345, z_back - 0.16), "blanket_mint")
    for dx in (-0.30, 0.30):
        box((0.050, 0.28, 0.22), (0.94 + dx, 0.15, z_back - 0.16), "oak")

    # 7) LOW MINT-GREEN HIPPED ROOF (薄荷绿屋檐) + ARCHED ENTRY GABLE + 3D LEAF & BOTTLE EMBLEM
    roof_cz = 0.04
    roof_w = 3.56   # X in [-1.78, +1.78]
    roof_d = 3.16   # Z in [-1.54, +1.62]

    box((roof_w, 0.095, roof_d), (0.0, 1.975, roof_cz), "mint_eave", bevel=0.012)
    box((roof_w + 0.04, 0.036, roof_d + 0.04), (0.0, 1.930, roof_cz), "cream_trim")
    for i in range(5):
        rx = -1.36 + 2.72 * (i / 4.0)
        for ez in (roof_cz - roof_d * 0.5 + 0.12, roof_cz + roof_d * 0.5 - 0.12):
            box((0.056, 0.056, 0.20), (rx, 1.89, ez), "oak")

    add_frustum_hip_roof((0.0, roof_cz), 2.02, 2.74, roof_w - 0.04, roof_d - 0.04,
                         1.72, 1.24, "mint_roof")
    for idx, sx in enumerate((-1.26, -0.84, -0.42, 0.0, 0.42, 0.84, 1.26)):
        rcol = "mint_dark" if idx % 2 == 0 else "mint_light"
        for sgn in (-1, 1):
            p0 = (sx, 2.04, roof_cz + sgn * (roof_d * 0.5 - 0.04))
            p1 = (sx * 0.49, 2.745, roof_cz + sgn * 0.62)
            add_beam_between(p0, p1, 0.062, 0.038, rcol)
    for idx, sz_off in enumerate((-0.96, -0.48, 0.0, 0.48, 0.96)):
        rcol = "mint_dark" if idx % 2 == 0 else "mint_light"
        for sgn in (-1, 1):
            p0 = (sgn * (roof_w * 0.5 - 0.04), 2.04, roof_cz + sz_off)
            p1 = (sgn * 0.86, 2.745, roof_cz + sz_off * 0.40)
            add_beam_between(p0, p1, 0.062, 0.038, rcol)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p0 = (sx * (roof_w * 0.5 - 0.04), 2.03, roof_cz + sz * (roof_d * 0.5 - 0.04))
            p1 = (sx * 0.86, 2.75, roof_cz + sz * 0.62)
            add_beam_between(p0, p1, 0.072, 0.072, "cream_trim")

    # 8) Front Centered Arched Entry Gable + Sculpted 3D Leaf & Apothecary Bottle Emblem
    g_z_front = 1.54
    g_z_back = 0.56
    g_r_in = 0.62
    g_r_out = 0.72
    bm_arch = bmesh.new()
    segs_a = 8
    fi, fo, bi, bo = [], [], [], []
    for i in range(segs_a + 1):
        a = math.pi * (i / segs_a)
        ca, sa = math.cos(a), math.sin(a)
        fi.append(bm_arch.verts.new(vk.g2b(ca * g_r_in, 2.02 + sa * g_r_in, g_z_front + 0.06)))
        fo.append(bm_arch.verts.new(vk.g2b(ca * g_r_out, 2.02 + sa * g_r_out, g_z_front + 0.06)))
        bi.append(bm_arch.verts.new(vk.g2b(ca * g_r_in, 2.02 + sa * g_r_in, g_z_back)))
        bo.append(bm_arch.verts.new(vk.g2b(ca * g_r_out, 2.02 + sa * g_r_out, g_z_back)))
    for i in range(segs_a):
        bm_arch.faces.new((fi[i], fo[i], fo[i + 1], fi[i + 1]))
        bm_arch.faces.new((bo[i], bi[i], bi[i + 1], bo[i + 1]))
        bm_arch.faces.new((fo[i], bo[i], bo[i + 1], fo[i + 1]))
        bm_arch.faces.new((bi[i], fi[i], fi[i + 1], bi[i + 1]))
    bm_arch.faces.new((fi[0], bi[0], bo[0], fo[0]))
    bm_arch.faces.new((fo[-1], bo[-1], bi[-1], fi[-1]))
    vk._new_obj("ArchHood", bm_arch, (0, 0, 0), (0, 0, 0), col("mint_eave"),
                shade_top=1.10, shade_bot=0.78, smooth=True)

    bm_tym = bmesh.new()
    f_pts, b_pts = [], []
    for i in range(segs_a + 1):
        a = math.pi * (i / segs_a)
        px = math.cos(a) * (g_r_in + 0.01)
        py = 2.02 + math.sin(a) * (g_r_in + 0.01)
        f_pts.append(bm_tym.verts.new(vk.g2b(px, py, g_z_front - 0.02)))
        b_pts.append(bm_tym.verts.new(vk.g2b(px, py, g_z_back + 0.06)))
    bm_tym.faces.new(f_pts)
    bm_tym.faces.new(list(reversed(b_pts)))
    for i in range(len(f_pts)):
        ni = (i + 1) % len(f_pts)
        bm_tym.faces.new((f_pts[i], b_pts[i], b_pts[ni], f_pts[ni]))
    vk._new_obj("ArchTympanum", bm_tym, (0, 0, 0), (0, 0, 0), col("milk_wall"),
                shade_top=1.06, shade_bot=0.84, smooth=False)

    bm_trim = bmesh.new()
    ti, to, tbi, tbo = [], [], [], []
    for i in range(segs_a + 1):
        a = math.pi * (i / segs_a)
        ca, sa = math.cos(a), math.sin(a)
        ti.append(bm_trim.verts.new(vk.g2b(ca * (g_r_in - 0.01), 2.02 + sa * (g_r_in - 0.01), g_z_front + 0.095)))
        to.append(bm_trim.verts.new(vk.g2b(ca * (g_r_in + 0.055), 2.02 + sa * (g_r_in + 0.055), g_z_front + 0.095)))
        tbi.append(bm_trim.verts.new(vk.g2b(ca * (g_r_in - 0.01), 2.02 + sa * (g_r_in - 0.01), g_z_front + 0.04)))
        tbo.append(bm_trim.verts.new(vk.g2b(ca * (g_r_in + 0.055), 2.02 + sa * (g_r_in + 0.055), g_z_front + 0.04)))
    for i in range(segs_a):
        bm_trim.faces.new((ti[i], to[i], to[i + 1], ti[i + 1]))
        bm_trim.faces.new((to[i], tbo[i], tbo[i + 1], to[i + 1]))
        bm_trim.faces.new((tbi[i], ti[i], ti[i + 1], tbi[i + 1]))
    vk._new_obj("ArchTrim", bm_trim, (0, 0, 0), (0, 0, 0), col("cream_trim"),
                shade_top=1.08, shade_bot=0.82, smooth=True)

    add_apothecary_emblem((0.0, 2.33, g_z_front + 0.01), facing="+Z", scale=1.02)

    # 9) Raised Sunlit Clerestory Roof Lantern (Y = 2.72..3.58 m, warm glow at dusk!)
    cl_w, cl_d = 1.62, 1.14
    box((cl_w + 0.14, 0.070, cl_d + 0.14), (0.0, 2.755, roof_cz), "cream_trim")
    box((cl_w, 0.34, cl_d), (0.0, 2.95, roof_cz), "milk_wall")
    for sgn, face in ((1, "+Z"), (-1, "-Z")):
        for wx in (-0.38, 0.38):
            add_rounded_plate(0.50, 0.22, 0.016, 0.08,
                              (wx, 2.95, roof_cz + sgn * (cl_d * 0.5 + 0.012)), face,
                              "TownGlass", segs=2, single_sided=True)
            add_rounded_ring_frame(0.50, 0.22, 0.08, 0.026, 0.032,
                                   (wx, 2.95, roof_cz + sgn * (cl_d * 0.5 + 0.015)), face,
                                   "cream_trim", segs=2)
    for sgn, face in ((1, "+X"), (-1, "-X")):
        add_rounded_plate(0.76, 0.22, 0.016, 0.08,
                          (sgn * (cl_w * 0.5 + 0.012), 2.95, roof_cz), face,
                          "TownGlass", segs=2, single_sided=True)
        add_rounded_ring_frame(0.76, 0.22, 0.08, 0.026, 0.032,
                               (sgn * (cl_w * 0.5 + 0.015), 2.95, roof_cz), face,
                               "cream_trim", segs=2)
    # Softly pitched mint-green clerestory cap with matching cream hip ribs + StarBrass finials
    box((cl_w + 0.26, 0.068, cl_d + 0.26), (0.0, 3.135, roof_cz), "mint_eave", bevel=0.008)
    add_frustum_hip_roof((0.0, roof_cz), 3.17, 3.46, cl_w + 0.22, cl_d + 0.22, 0.54, 0.14, "mint_light")
    for sx in (-1, 1):
        for sz in (-1, 1):
            p0 = (sx * (cl_w * 0.5 + 0.10), 3.175, roof_cz + sz * (cl_d * 0.5 + 0.10))
            p1 = (sx * 0.27, 3.465, roof_cz + sz * 0.07)
            add_beam_between(p0, p1, 0.044, 0.044, "cream_trim")
    box((0.58, 0.052, 0.16), (0.0, 3.47, roof_cz), "cream_trim")
    for fx in (-0.22, 0.22):
        cyl(0.020, 0.012, 0.08, (fx, 3.52, roof_cz), "StarBrass", seg=5)
        add_gem_bud((fx, 3.575, roof_cz), 0.032, 0.044, "StarBrass", seg=5)

    return vk.finalize_and_export(
        "infirmary",
        os.path.join(OUT_DIR, "infirmary.glb"),
        os.path.join(SRC_DIR, "infirmary.blend"),
    )


# ---------------------------------------------------------------------------
# 2. bathhouse.glb — 星穗汤屋 (10x8 grid, max 4.84 x 4.55 x 3.84 m)
# ---------------------------------------------------------------------------

def _add_curved_ribs_batched(all_top_pts, corner_indices, rib_col):
    """Sweeps continuous curved standing ceramic tile ribs & corner hip ridges in ONE compact bmesh
    (zero internal segment caps, ~63% fewer triangles AND smoother continuous curves!).
    """
    levels = len(all_top_pts) - 1
    n = len(all_top_pts[0])
    bm = bmesh.new()
    up_b = Vector((0.0, 0.0, 1.0))

    for idx in range(n):
        is_corner = idx in corner_indices
        if not is_corner and (idx % 2 != 0):
            continue
        rw = 0.070 if is_corner else 0.044
        rh = 0.064 if is_corner else 0.032
        hw, hh = rw * 0.5, rh * 0.5

        pts_b = [vk.g2b(*all_top_pts[lv][idx]) for lv in range(levels + 1)]
        rings = []
        for lv, p in enumerate(pts_b):
            if lv == 0:
                t = (pts_b[1] - pts_b[0]).normalized()
            elif lv == levels:
                t = (pts_b[-1] - pts_b[-2]).normalized()
            else:
                t = ((pts_b[lv] - pts_b[lv - 1]).normalized() + (pts_b[lv + 1] - pts_b[lv]).normalized()).normalized()
            side = t.cross(up_b)
            if side.length < 1e-5:
                side = Vector((1.0, 0.0, 0.0))
            else:
                side.normalize()
            nrm = side.cross(t).normalized()
            rings.append([
                bm.verts.new(p - side * hw - nrm * (hh * 0.35)),
                bm.verts.new(p + side * hw - nrm * (hh * 0.35)),
                bm.verts.new(p + side * hw + nrm * hh),
                bm.verts.new(p - side * hw + nrm * hh),
            ])
        # Cap start & end; connect left, top, right exposed faces (bottom rests inside roof deck!)
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        for lv in range(levels):
            r0, r1 = rings[lv], rings[lv + 1]
            bm.faces.new((r0[1], r0[2], r1[2], r1[1]))  # right flank
            bm.faces.new((r0[2], r0[3], r1[3], r1[2]))  # top ridge
            bm.faces.new((r0[3], r0[0], r1[0], r1[3]))  # left flank

    vk._new_obj("CurvedRibs", bm, (0, 0, 0), (0, 0, 0), col(rib_col),
                shade_top=1.08, shade_bot=0.76, smooth=False)


def add_curved_eave_roof(center_xz, y_eave, y_ridge, bot_w, bot_d, top_w, top_d,
                         thickness, roof_col, rib_col, corner_lift=0.14,
                         curve_pow=1.50, levels=4, segs_x=6, segs_z=4, add_ribs=True):
    """True thick sweeping concave curved-eave hip roof (深蓝绿曲面檐) with upturned corners & continuous tile ribs."""
    cx, cz = center_xz

    def sample_ring(t, y_offset=0.0, inset=0.0):
        flare = 0.06 * ((1.0 - t) ** 2.2)
        hw = max(0.04, (bot_w * (1.0 - t) + top_w * t) * 0.5 + flare - inset)
        hd = max(0.04, (bot_d * (1.0 - t) + top_d * t) * 0.5 + flare - inset)
        y_base = y_eave + (y_ridge - y_eave) * (t ** curve_pow) + y_offset
        lift = corner_lift * ((1.0 - t) ** 1.85)
        pts = []
        for i in range(segs_x):
            u = i / segs_x
            x = -hw + 2.0 * hw * u
            cf = abs(2.0 * u - 1.0) ** 2.2
            pts.append((cx + x, y_base + lift * cf, cz - hd))
        for i in range(segs_z):
            u = i / segs_z
            z = -hd + 2.0 * hd * u
            cf = abs(2.0 * u - 1.0) ** 2.2
            pts.append((cx + hw, y_base + lift * cf, cz + z))
        for i in range(segs_x):
            u = i / segs_x
            x = hw - 2.0 * hw * u
            cf = abs(2.0 * u - 1.0) ** 2.2
            pts.append((cx + x, y_base + lift * cf, cz + hd))
        for i in range(segs_z):
            u = i / segs_z
            z = hd - 2.0 * hd * u
            cf = abs(2.0 * u - 1.0) ** 2.2
            pts.append((cx - hw, y_base + lift * cf, cz + z))
        return pts

    bm = bmesh.new()
    top_rings, bot_rings = [], []
    for lv in range(levels + 1):
        t = lv / levels
        tp = sample_ring(t, y_offset=0.0, inset=0.0)
        bp = sample_ring(t, y_offset=-thickness, inset=0.03 * (1.0 - t))
        top_rings.append([bm.verts.new(vk.g2b(*p)) for p in tp])
        bot_rings.append([bm.verts.new(vk.g2b(*p)) for p in bp])

    n = len(top_rings[0])
    for lv in range(levels):
        tr0, tr1 = top_rings[lv], top_rings[lv + 1]
        br0, br1 = bot_rings[lv], bot_rings[lv + 1]
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((tr0[i], tr1[i], tr1[ni], tr0[ni]))
            bm.faces.new((br0[ni], br1[ni], br1[i], br0[i]))
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((top_rings[0][i], top_rings[0][ni], bot_rings[0][ni], bot_rings[0][i]))
    bm.faces.new(list(reversed(top_rings[-1])))
    bm.faces.new(bot_rings[-1])

    vk._new_obj("CurvedRoof", bm, (0, 0, 0), (0, 0, 0), col(roof_col),
                shade_top=1.10, shade_bot=0.76, smooth=True)

    if add_ribs:
        all_top_pts = [sample_ring(lv / levels, y_offset=0.016, inset=0.0) for lv in range(levels + 1)]
        corner_indices = {0, segs_x, segs_x + segs_z, 2 * segs_x + segs_z}
        _add_curved_ribs_batched(all_top_pts, corner_indices, rib_col)
        for idx in corner_indices:
            cp = all_top_pts[0][idx]
            add_gem_bud((cp[0], cp[1] + 0.032, cp[2]), 0.040, 0.056, "StarBrass", seg=5)


def add_shoji_window(center_g, width, height, facing="+Z", frame_col="oak",
                     cols=3, rows=2, glass_mat="TownGlass", with_sill=True):
    """Warm timber-framed bathhouse lattice window with clean TownGlass pane."""
    cx, cy, cz = center_g
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    fw = 0.050
    box((width + fw * 2, fw, 0.072), place(0, height * 0.5 + fw * 0.5, 0.018), frame_col, rot_g=(0, yaw, 0))
    box((width + fw * 2, fw, 0.072), place(0, -height * 0.5 - fw * 0.5, 0.018), frame_col, rot_g=(0, yaw, 0))
    box((fw, height, 0.072), place(-width * 0.5 - fw * 0.5, 0, 0.018), frame_col, rot_g=(0, yaw, 0))
    box((fw, height, 0.072), place(width * 0.5 + fw * 0.5, 0, 0.018), frame_col, rot_g=(0, yaw, 0))
    box((width + 0.01, height + 0.01, 0.020), place(0, 0, 0.020), glass_mat, rot_g=(0, yaw, 0))
    for c in range(1, cols):
        mx = -width * 0.5 + width * (c / cols)
        box((0.024, height, 0.024), place(mx, 0, 0.036), "honey_wood", rot_g=(0, yaw, 0))
    for r in range(1, rows):
        my = -height * 0.5 + height * (r / rows)
        box((width, 0.024, 0.024), place(0, my, 0.036), "honey_wood", rot_g=(0, yaw, 0))
    if with_sill:
        box((width + 0.16, 0.048, 0.11), place(0, -height * 0.5 - fw - 0.014, 0.034), "cedar",
            rot_g=(0, yaw, 0))


def add_bath_lantern_post(center_g, scale=1.0):
    """Square timber-cage bathhouse warm lantern (Lantern core + cedar frame + curved cap)."""
    cx, cy, cz = center_g
    s = float(scale)
    add_frustum_hip_roof((cx, cz), cy + 0.11 * s, cy + 0.18 * s, 0.24 * s, 0.24 * s, 0.06 * s, 0.06 * s, "deep_teal_dark")
    add_gem_bud((cx, cy + 0.195 * s, cz), 0.024 * s, 0.034 * s, "StarBrass", seg=5)
    box((0.125 * s, 0.185 * s, 0.125 * s), (cx, cy, cz), "Lantern")
    for sx in (-1, 1):
        for sz in (-1, 1):
            box((0.022 * s, 0.20 * s, 0.022 * s), (cx + sx * 0.072 * s, cy, cz + sz * 0.072 * s), "cedar")
    box((0.18 * s, 0.032 * s, 0.18 * s), (cx, cy - 0.105 * s, cz), "cedar")


def add_wooden_tub(base_g, r_bot, r_top, height, wall_thick=0.036, seg=10,
                   wood_col="hinoki", hoop_mat="AgedCopper", with_water=False):
    """True hollow thick-walled wooden stave bath tub or bucket (木桶) with copper/brass hoops."""
    bx, by, bz = base_g
    bm = bmesh.new()
    ob, ot, ib, it = [], [], [], []
    y_floor = 0.045 if height > 0.30 else 0.022
    r_in_b = max(0.02, r_bot - wall_thick)
    r_in_t = max(0.02, r_top - wall_thick)
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        ca, sa = math.cos(a), math.sin(a)
        ob.append(bm.verts.new(vk.g2b(ca * r_bot, 0.0, sa * r_bot)))
        ot.append(bm.verts.new(vk.g2b(ca * r_top, height, sa * r_top)))
        ib.append(bm.verts.new(vk.g2b(ca * r_in_b, y_floor, sa * r_in_b)))
        it.append(bm.verts.new(vk.g2b(ca * r_in_t, height, sa * r_in_t)))
    bm.faces.new(list(reversed(ob)))
    bm.faces.new(ib)
    for i in range(seg):
        ni = (i + 1) % seg
        bm.faces.new((ob[i], ob[ni], ot[ni], ot[i]))
        bm.faces.new((ib[ni], ib[i], it[i], it[ni]))
        bm.faces.new((ot[i], ot[ni], it[ni], it[i]))
    vk._new_obj("WoodTub", bm, base_g, (0, 0, 0), col(wood_col),
                shade_top=1.10, shade_bot=0.78, smooth=True)

    hoop_fracs = (0.24, 0.74) if height < 0.34 else (0.22, 0.56, 0.84)
    hoop_h = 0.020 if height < 0.34 else 0.030
    for f in hoop_fracs:
        rh = r_bot + (r_top - r_bot) * f + 0.008
        cyl(rh, rh, hoop_h, (bx, by + height * f, bz), hoop_mat, seg=seg)

    if with_water:
        rw = r_in_b + (r_in_t - r_in_b) * 0.82
        cyl(rw, rw, 0.020, (bx, by + height * 0.82, bz), "WellWater", seg=seg)


def add_noren_panel(center_x, y_top, y_bot, z_rod, width, thickness=0.020):
    """Sculpted 3D gently billowing short bathhouse noren curtain panel (短门帘, ZERO text)."""
    bm_top = bmesh.new()
    bm_hem = bmesh.new()
    hw = width * 0.5
    h_total = y_top - y_bot
    hem_start_u = 0.78

    def panel_section(bm, u0, u1, steps):
        f_rows, b_rows = [], []
        for s in range(steps + 1):
            u = u0 + (u1 - u0) * (s / steps)
            py = y_top - h_total * u
            pz = z_rod + 0.030 * math.sin(u * math.pi * 0.85) + 0.012 * (u ** 1.6)
            fl = bm.verts.new(vk.g2b(center_x - hw, py, pz + thickness * 0.5))
            fr = bm.verts.new(vk.g2b(center_x + hw, py, pz + thickness * 0.5))
            bl = bm.verts.new(vk.g2b(center_x - hw, py, pz - thickness * 0.5))
            br = bm.verts.new(vk.g2b(center_x + hw, py, pz - thickness * 0.5))
            f_rows.append((fl, fr))
            b_rows.append((bl, br))
        for s in range(steps):
            fl0, fr0 = f_rows[s]
            fl1, fr1 = f_rows[s + 1]
            bl0, br0 = b_rows[s]
            bl1, br1 = b_rows[s + 1]
            bm.faces.new((fl0, fl1, fr1, fr0))
            bm.faces.new((br0, br1, bl1, bl0))
            bm.faces.new((bl0, bl1, fl1, fl0))
            bm.faces.new((fr0, fr1, br1, br0))
        bm.faces.new((f_rows[0][0], f_rows[0][1], b_rows[0][1], b_rows[0][0]))
        bm.faces.new((b_rows[-1][0], b_rows[-1][1], f_rows[-1][1], f_rows[-1][0]))

    panel_section(bm_top, 0.0, hem_start_u, 3)
    panel_section(bm_hem, hem_start_u, 1.0, 1)
    vk._new_obj("NorenMain", bm_top, (0, 0, 0), (0, 0, 0), col("noren_indigo"),
                shade_top=1.08, shade_bot=0.80, smooth=True)
    vk._new_obj("NorenHem", bm_hem, (0, 0, 0), (0, 0, 0), col("cream_trim"),
                shade_top=1.08, shade_bot=0.84, smooth=True)
    for dx in (-hw * 0.58, hw * 0.58):
        box((0.022, 0.028, 0.028), (center_x + dx, y_top + 0.008, z_rod), "StarBrass")


def add_stone_wall_courses(p0_xz, p1_xz, y_bot, y_top, thickness, normal_xz, seed=0):
    """Sculpted coursed river-stone masonry wall + protruding coping cap + bold dressed relief stones."""
    x0, z0 = p0_xz
    x1, z1 = p1_xz
    dx, dz = x1 - x0, z1 - z0
    length = math.hypot(dx, dz)
    if length < 0.08:
        return
    yaw = math.atan2(-dz, dx)
    mx, mz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
    h = y_top - y_bot
    box((length, h - 0.055, thickness), (mx, y_bot + (h - 0.055) * 0.5, mz),
        "stone_mid", rot_g=(0, yaw, 0))
    box((length + 0.05, 0.064, thickness + 0.052), (mx, y_top - 0.028, mz),
        "stone_cap", rot_g=(0, yaw, 0), bevel=0.008)

    # Bold alternating dressed stone blocks (crisp, tactile, low-poly!)
    rng = random.Random(seed)
    ux, uz = dx / length, dz / length
    nx, nz = normal_xz
    rows = 2
    row_h = (h - 0.075) / rows
    cols = max(2, int(round(length / 0.44)))
    col_w = (length - 0.06) / cols
    for r in range(rows):
        ry = y_bot + 0.025 + row_h * (r + 0.5)
        for c in range(cols):
            if (r + c) % 2 == 1 and cols >= 3:
                continue  # alternating raised dressed ashlar blocks against base stone mortar!
            u_pos = -length * 0.5 + 0.03 + col_w * (c + 0.5)
            bx = mx + ux * u_pos + nx * (thickness * 0.5 + 0.010)
            bz = mz + uz * u_pos + nz * (thickness * 0.5 + 0.010)
            scol = "stone_light" if (r + seed) % 2 == 0 else "stone_dark"
            bw = col_w * rng.uniform(0.84, 0.94)
            bh = row_h * 0.80
            box((bw, bh, 0.022), (bx, ry, bz), scol, rot_g=(0, yaw, 0))


def finalize_and_export_with_socket(model_name, glb_path, blend_path, socket_name, socket_pos_g):
    """Joins all meshes cleanly into one identity-root mesh AND attaches a clean Empty child node
    `socket_name` at exact Godot coordinates `socket_pos_g` (NO camera/light/particle/animation!).
    """
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    if blend_path:
        os.makedirs(os.path.dirname(blend_path), exist_ok=True)

    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No meshes found when exporting {model_name}")

    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()

    active = bpy.context.view_layer.objects.active
    active.name = model_name
    active.data.name = model_name

    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    active.location = (0.0, 0.0, 0.0)
    active.rotation_euler = (0.0, 0.0, 0.0)
    active.scale = (1.0, 1.0, 1.0)

    socket = bpy.data.objects.new(socket_name, None)
    socket.empty_display_type = "PLAIN_AXES"
    socket.empty_display_size = 0.18
    bpy.context.collection.objects.link(socket)
    socket.parent = active
    socket.location = vk.g2b(*socket_pos_g)
    socket.rotation_euler = (0.0, 0.0, 0.0)
    socket.scale = (1.0, 1.0, 1.0)

    if blend_path:
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    bpy.ops.object.select_all(action="DESELECT")
    active.select_set(True)
    socket.select_set(True)
    bpy.context.view_layer.objects.active = active

    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_vertex_color="MATERIAL",
        export_normals=True,
        export_texcoords=True,
        export_cameras=False,
        export_lights=False,
        export_animations=False,
    )
    tris = sum(max(0, len(p.vertices) - 2) for p in active.data.polygons)
    mats = [m.name for m in active.data.materials]
    print(f"[EXPORTED] {model_name:18s} tris={tris:6d} mats={mats} socket={socket_name}@{socket_pos_g} -> {glb_path}")
    return tris, mats


def build_bathhouse():
    vk.clear_scene()

    wall_hw = 1.90
    z_back = -1.32
    z_front = 0.96
    z_mid = (z_back + z_front) * 0.5
    wall_d = z_front - z_back
    eave_y = 2.04

    # 1) Flush Courtyard Flagstone Base (minY = 0.000, Y top = 0.018 -> ZERO protruding step!)
    box((4.42, 0.018, 3.36), (0.0, 0.009, 0.00), "pave_warm")
    for k in range(3):
        pz = 1.10 + k * 0.23
        box((0.96, 0.005, 0.17), (0.0, 0.019, pz), "stone_cap" if k % 2 == 0 else "stone_light")

    # 2) Main Bathhouse Hall: Coursed Stone Base + Warm Timber Beam Framing (暖木梁架)
    box((wall_hw * 2.0, eave_y - 0.72, wall_d), (0.0, 0.72 + (eave_y - 0.72) * 0.5, z_mid),
        "warm_plaster")
    box((wall_hw * 2.0 + 0.04, 0.76, wall_d - 0.14), (0.0, 0.38, z_mid - 0.04), "stone_mid")
    # Front stone plinth wings flanking centered +Z doorway
    for sx in (-1, 1):
        box((1.34, 0.76, 0.18), (sx * 1.25, 0.38, z_front - 0.07), "stone_mid")
        box((1.38, 0.056, 0.22), (sx * 1.25, 0.77, z_front - 0.06), "stone_cap")
    # Side & SPLIT rear stone wall courses (cleanly split around rear door X in [-0.56, +0.20] -> ZERO clipping!)
    add_stone_wall_courses((-wall_hw - 0.02, z_back), (-wall_hw - 0.02, z_front),
                           0.0, 0.78, 0.09, (-1, 0), seed=21)
    add_stone_wall_courses((wall_hw + 0.02, z_front), (wall_hw + 0.02, z_back),
                           0.0, 0.78, 0.09, (1, 0), seed=22)
    add_stone_wall_courses((-wall_hw - 0.02, z_back - 0.02), (-0.58, z_back - 0.02),
                           0.0, 0.78, 0.09, (0, -1), seed=23)
    add_stone_wall_courses((0.22, z_back - 0.02), (wall_hw + 0.02, z_back - 0.02),
                           0.0, 0.78, 0.09, (0, -1), seed=24)

    # Expressive Warm Timber Post-and-Beam Framing (暖木梁架)
    for px in (-wall_hw, -0.66, 0.66, wall_hw):
        for pz in (z_back, z_front):
            box((0.125, eave_y + 0.02, 0.125), (px, (eave_y + 0.02) * 0.5, pz), "oak")
            box((0.15, 0.14, 0.15), (px, 0.07, pz), "stone_dark")
    for pz in (-0.56, 0.20):
        for px in (-wall_hw, wall_hw):
            box((0.115, eave_y - 0.74, 0.115), (px, 0.76 + (eave_y - 0.74) * 0.5, pz), "oak")
    box((wall_hw * 2.0 + 0.14, 0.10, wall_d + 0.14), (0.0, eave_y - 0.04, z_mid), "cedar")
    for sx in (-1, 1):
        box((0.085, 0.085, wall_d + 0.10), (sx * (wall_hw + 0.02), 1.66, z_mid), "oak")
        box((1.28, 0.080, 0.085), (sx * 1.28, 1.66, z_front + 0.02), "oak")
    box((wall_hw * 2.0 + 0.10, 0.085, 0.085), (0.0, 1.66, z_back - 0.02), "oak")
    # Decorative cedar eave knee braces
    for px in (-1.48, -0.92, 0.92, 1.48):
        for sz in (-1, 1):
            bz = z_front + 0.12 if sz > 0 else z_back - 0.12
            box((0.064, 0.24, 0.064), (px, 1.88, bz), "cedar", rot_g=(sz * 0.72, 0, 0))
    for pz in (-0.86, 0.44):
        for sx in (-1, 1):
            box((0.064, 0.24, 0.064), (sx * (wall_hw + 0.12), 1.88, pz), "cedar", rot_g=(0, 0, -sx * 0.72))

    # 3) Front, Side & Back Shoji Lattice Windows (TownGlass) + Clean Unclipped Rear Service Door
    add_shoji_window((-1.28, 1.24, z_front), 0.92, 0.64, facing="+Z", frame_col="oak", cols=3, rows=2)
    add_shoji_window((1.28, 1.24, z_front), 0.92, 0.64, facing="+Z", frame_col="oak", cols=3, rows=2)
    add_shoji_window((-wall_hw, 1.28, -0.18), 1.28, 0.62, facing="-X", frame_col="oak", cols=4, rows=2)
    add_shoji_window((wall_hw, 1.28, 0.22), 0.92, 0.62, facing="+X", frame_col="oak", cols=3, rows=2)
    add_shoji_window((-1.24, 1.28, z_back), 0.92, 0.62, facing="-Z", frame_col="oak", cols=3, rows=2)
    add_shoji_window((1.12, 1.28, z_back), 0.92, 0.62, facing="-Z", frame_col="oak", cols=3, rows=2)
    # Clean rear wooden boiler/service door (centered in stone wall gap X in [-0.58, +0.22] -> ZERO clipping!)
    box((0.72, 1.50, 0.056), (-0.18, 0.76, z_back - 0.042), "cedar")
    for sx in (-1, 1):
        box((0.068, 1.54, 0.088), (-0.18 + sx * 0.38, 0.77, z_back - 0.046), "oak")
    box((0.84, 0.080, 0.095), (-0.18, 1.54, z_back - 0.048), "oak")
    box((0.42, 0.44, 0.022), (-0.18, 1.16, z_back - 0.074), "TownGlass")
    box((0.42, 0.022, 0.018), (-0.18, 1.16, z_back - 0.088), "honey_wood")
    box((0.022, 0.44, 0.018), (-0.18, 1.16, z_back - 0.088), "honey_wood")
    box((0.44, 0.44, 0.018), (-0.18, 0.44, z_back - 0.072), "hinoki")
    add_gem_bud((-0.44, 0.76, z_back - 0.088), 0.026, 0.032, "StarBrass", seg=5)

    # 4) Centered +Z Sliding Bathhouse Doors, Timber Porch Gantry & Short Noren Curtain (短门帘, 避开通行开口!)
    door_w = 1.04
    door_h = 1.72
    box((door_w + 0.12, 0.020, 0.12), (0.0, 0.010, z_front + 0.02), "cedar")
    box((door_w + 0.12, 0.095, 0.12), (0.0, door_h + 0.05, z_front + 0.02), "oak")
    box((door_w, door_h, 0.054), (0.0, door_h * 0.5, z_front + 0.005), "cedar")
    box((0.042, door_h - 0.04, 0.032), (0.0, door_h * 0.5, z_front + 0.030), "oak")
    for sx in (-1, 1):
        box((0.40, 0.88, 0.022), (sx * 0.25, 1.16, z_front + 0.036), "TownGlass")
        for gx in (-0.10, 0.10):
            box((0.020, 0.88, 0.018), (sx * 0.25 + gx, 1.16, z_front + 0.050), "honey_wood")
        for gy in (0.94, 1.16, 1.38):
            box((0.40, 0.020, 0.018), (sx * 0.25, gy, z_front + 0.050), "honey_wood")
        box((0.40, 0.56, 0.020), (sx * 0.25, 0.36, z_front + 0.036), "hinoki")
        box((0.036, 0.12, 0.026), (sx * 0.062, 0.82, z_front + 0.048), "StarBrass")

    # Projecting Timber Porch Gantry (X = +-0.74, Z = +1.50 -> 1.36 m clear width!)
    porch_z = 1.50
    for sx in (-1, 1):
        px = sx * 0.74
        box((0.20, 0.62, 0.20), (px, 0.31, porch_z), "stone_mid")
        box((0.24, 0.064, 0.24), (px, 0.64, porch_z), "stone_cap", bevel=0.008)
        box((0.12, 1.40, 0.12), (px, 0.66 + 0.70, porch_z), "oak")
        box((0.095, 0.10, 0.64), (px, 2.02, 1.24), "cedar")
        box((0.052, 0.22, 0.052), (px - sx * 0.11, 1.88, porch_z), "cedar", rot_g=(0, 0, sx * 0.76))
        add_bath_lantern_post((px, 1.44, porch_z + 0.14), scale=0.86)
        box((0.040, 0.040, 0.12), (px, 1.48, porch_z + 0.06), "WroughtIron")

    box((1.72, 0.11, 0.13), (0.0, 2.02, porch_z), "cedar")
    cyl(0.022, 0.022, 1.38, (0.0, 1.95, 1.46), "honey_wood", seg=6, rot_g=(0, 0, math.pi * 0.5))
    for sx in (-1, 1):
        add_gem_bud((sx * 0.70, 1.95, 1.46), 0.030, 0.038, "StarBrass", seg=5)
    # 4 short sculpted indigo-teal noren panels (Y >= 1.62 -> 100% clears Y < 1.60 doorway!)
    add_noren_panel(-0.44, 1.93, 1.62, 1.46, width=0.25)
    add_noren_panel(-0.15, 1.93, 1.66, 1.46, width=0.25)
    add_noren_panel(0.15, 1.93, 1.66, 1.46, width=0.25)
    add_noren_panel(0.44, 1.93, 1.62, 1.46, width=0.25)

    # Entrance Portico Curved Deep Blue-Green Canopy Roof
    add_curved_eave_roof((0.0, 1.34), 2.08, 2.52, 1.88, 0.78, 0.86, 0.14,
                         0.085, "deep_teal_roof", "deep_teal_dark",
                         corner_lift=0.08, curve_pow=1.42, levels=3, segs_x=4, segs_z=2, add_ribs=True)
    box((0.92, 0.065, 0.16), (0.0, 2.54, 1.34), "deep_teal_dark")
    for fx in (-0.42, 0.42):
        add_gem_bud((fx, 2.59, 1.34), 0.040, 0.052, "StarBrass", seg=5)

    # 5) Low Stone Courtyard Dwarf Walls (石砌矮墙, height 0.46 m so wooden tubs & buckets shine prominently!)
    add_stone_wall_courses((-2.14, 1.56), (-0.82, 1.56), 0.0, 0.46, 0.16, (0, 1), seed=31)
    add_stone_wall_courses((-2.14, 0.96), (-2.14, 1.56), 0.0, 0.46, 0.16, (-1, 0), seed=32)
    box((0.22, 0.56, 0.22), (-2.14, 0.28, 1.56), "stone_mid")
    box((0.26, 0.064, 0.26), (-2.14, 0.58, 1.56), "stone_cap", bevel=0.008)
    # Slatted wooden duckboard + HERO WOODEN SOAKING TUB (rim Y = 0.62 m clearly visible over 0.46 m dwarf wall!)
    box((1.16, 0.042, 0.56), (-1.48, 0.039, 1.24), "cedar")
    add_wooden_tub((-1.32, 0.060, 1.24), r_bot=0.30, r_top=0.34, height=0.56,
                   wall_thick=0.038, seg=10, wood_col="hinoki", hoop_mat="AgedCopper", with_water=True)
    # Wooden bath stool + smaller cedar bath bucket beside soaking tub
    box((0.26, 0.036, 0.22), (-1.86, 0.26, 1.26), "hinoki")
    for dx in (-0.09, 0.09):
        box((0.038, 0.22, 0.20), (-1.86 + dx, 0.15, 1.26), "oak")
    add_wooden_tub((-1.86, 0.278, 1.26), r_bot=0.10, r_top=0.12, height=0.22,
                   wall_thick=0.018, seg=8, wood_col="hinoki", hoop_mat="AgedCopper")
    # Folded bath towels draped cleanly on soaking tub rim
    box((0.18, 0.044, 0.12), (-1.03, 0.635, 1.24), "towel_cream")
    box((0.14, 0.032, 0.10), (-1.03, 0.670, 1.24), "towel_teal")

    # Front-Right Low Stone Dwarf Wall (0.46 m) + Raised Wooden Bench & 3 Wooden Bath Buckets (木桶, top Y=0.72 m!)
    add_stone_wall_courses((0.82, 1.56), (2.14, 1.56), 0.0, 0.46, 0.16, (0, 1), seed=33)
    add_stone_wall_courses((2.14, 1.56), (2.14, 0.96), 0.0, 0.46, 0.16, (1, 0), seed=34)
    box((0.22, 0.56, 0.22), (2.14, 0.28, 1.56), "stone_mid")
    box((0.26, 0.064, 0.26), (2.14, 0.58, 1.56), "stone_cap", bevel=0.008)
    box((1.06, 0.044, 0.42), (1.48, 0.42, 1.24), "honey_wood")
    for dx in (-0.42, 0.42):
        box((0.060, 0.40, 0.36), (1.48 + dx, 0.21, 1.24), "oak")
    add_wooden_tub((1.18, 0.442, 1.24), r_bot=0.13, r_top=0.155, height=0.28,
                   wall_thick=0.022, seg=8, wood_col="hinoki", hoop_mat="AgedCopper")
    add_wooden_tub((1.52, 0.442, 1.24), r_bot=0.13, r_top=0.155, height=0.26,
                   wall_thick=0.022, seg=8, wood_col="oak", hoop_mat="StarBrass")
    add_wooden_tub((1.83, 0.442, 1.24), r_bot=0.105, r_top=0.128, height=0.22,
                   wall_thick=0.020, seg=8, wood_col="hinoki", hoop_mat="AgedCopper")
    cyl(0.012, 0.012, 0.32, (1.56, 0.72, 1.22), "hinoki", seg=5, rot_g=(0.0, 0.0, -0.35))
    box((0.22, 0.058, 0.14), (1.52, 0.16, 1.24), "towel_cream")

    # Warm hanging eave lanterns flanking front veranda eaves (Lantern material!)
    for sx in (-1, 1):
        add_compact_lantern((sx * 1.48, 1.80, 1.18), scale=0.80, hanging=True,
                            frame_mat="WroughtIron", cap_mat="deep_teal_dark", base_mat="StarBrass")

    # 6) Rear Courtyard Details: Stone Boiler Firebox + Firewood Stack + Rear Cedar Tub
    pipe_x, pipe_z = STEAM_SOCKET_G[0], STEAM_SOCKET_G[2]  # (2.06, -0.82)
    box((0.46, 1.06, 0.72), (2.04, 0.53, pipe_z), "stone_dark")
    box((0.50, 0.075, 0.76), (2.04, 1.07, pipe_z), "stone_cap", bevel=0.008)
    box((0.036, 0.40, 0.36), (2.28, 0.44, pipe_z), "WroughtIron")
    box((0.048, 0.042, 0.14), (2.29, 0.44, pipe_z - 0.12), "StarBrass")
    cyl(0.055, 0.055, 0.036, (2.28, 0.82, pipe_z + 0.14), "StarBrass", seg=7, rot_g=(0, 0, math.pi * 0.5))
    # Firewood logs tucked behind back wall (Z = -1.48)
    for row in range(3):
        for k in range(3 - row):
            lx = 0.84 + k * 0.125 + row * 0.060
            ly = 0.072 + row * 0.098
            cyl(0.050, 0.048, 0.26, (lx, ly, z_back - 0.18), "bark" if (row + k) % 2 == 0 else "cedar",
                seg=5, rot_g=(math.pi * 0.5, 0, 0))
    add_wooden_tub((-1.18, 0.018, z_back - 0.18), r_bot=0.14, r_top=0.165, height=0.30,
                   wall_thick=0.022, seg=8, wood_col="hinoki", hoop_mat="AgedCopper")

    # 7) TWO-TIER DEEP BLUE-GREEN CURVED-EAVE ROOF (深蓝绿曲面檐) + RAISED STEAM CLERESTORY PAVILION
    roof_cz = -0.16
    for i in range(7):
        rx = -1.80 + 3.60 * (i / 6.0)
        for ez in (roof_cz - 1.40, roof_cz + 1.40):
            box((0.062, 0.062, 0.22), (rx, 1.98, ez), "cedar")
    for j in range(4):
        rz = roof_cz - 1.04 + 2.08 * (j / 3.0)
        for ex in (-2.12, 2.12):
            box((0.22, 0.062, 0.062), (ex, 1.98, rz), "cedar")

    # Tier 1: Wide sweeping concave lower curved hip roof
    add_curved_eave_roof((0.0, roof_cz), 2.04, 2.98, 4.46, 2.90, 2.38, 1.42,
                         0.11, "deep_teal_roof", "deep_teal_dark",
                         corner_lift=0.14, curve_pow=1.52, levels=4, segs_x=6, segs_z=4, add_ribs=True)

    # Raised Upper Steam-Vent Clerestory Monitor Pavilion (Y = 2.94..3.52 m)
    mon_w, mon_d = 2.16, 1.24
    box((mon_w, 0.56, mon_d), (0.0, 3.22, roof_cz), "warm_plaster")
    for sx in (-1, 1):
        for sz in (-1, 1):
            box((0.095, 0.58, 0.095), (sx * mon_w * 0.5, 3.22, roof_cz + sz * mon_d * 0.5), "oak")
    box((mon_w + 0.14, 0.075, mon_d + 0.14), (0.0, 3.50, roof_cz), "cedar")
    for sgn, face in ((1, "+Z"), (-1, "-Z")):
        for wx in (-0.54, 0.54):
            add_shoji_window((wx, 3.22, roof_cz + sgn * mon_d * 0.5), 0.78, 0.34,
                             facing=face, frame_col="oak", cols=2, rows=1, with_sill=False)
    for sgn, face in ((1, "+X"), (-1, "-X")):
        add_shoji_window((sgn * mon_w * 0.5, 3.22, roof_cz), 0.88, 0.34,
                         facing=face, frame_col="oak", cols=2, rows=1, with_sill=False)

    # Tier 2: Sweeping concave upper crown curved-eave roof
    add_curved_eave_roof((0.0, roof_cz), 3.50, 4.12, 2.74, 1.66, 1.26, 0.18,
                         0.095, "deep_teal_roof", "deep_teal_dark",
                         corner_lift=0.11, curve_pow=1.48, levels=3, segs_x=4, segs_z=4, add_ribs=True)
    box((1.34, 0.082, 0.19), (0.0, 4.14, roof_cz), "deep_teal_dark")
    box((1.22, 0.036, 0.11), (0.0, 4.19, roof_cz), "deep_teal_hi")
    for sx in (-1, 1):
        cyl(0.044, 0.022, 0.12, (sx * 0.64, 4.21, roof_cz), "StarBrass", seg=6)
        add_gem_bud((sx * 0.64, 4.285, roof_cz), 0.046, 0.064, "StarBrass", seg=5)

    # 8) SIGNATURE GLEAMING COPPER EXHAUST PIPE (铜色排气管) + SteamSocket at (2.060, 4.440, -0.820)
    cyl(0.195, 0.175, 0.075, (pipe_x, 1.13, pipe_z), "StarBrass", seg=10)
    cyl(0.140, 0.128, 3.10, (pipe_x, 1.15 + 1.55, pipe_z), "AgedCopper", seg=10)
    cyl(0.195, 0.155, 0.14, (pipe_x, 2.18, pipe_z), "StarBrass", seg=10)
    for by in (1.58, 2.74, 3.56, 4.14):
        cyl(0.152, 0.152, 0.045, (pipe_x, by, pipe_z), "StarBrass", seg=10)
    vk.add_tube_path(
        [
            (wall_hw - 0.02, 1.56, pipe_z),
            (wall_hw + 0.09, 1.58, pipe_z),
            (pipe_x - 0.02, 1.66, pipe_z),
            (pipe_x, 1.80, pipe_z),
        ],
        [0.062, 0.062, 0.058, 0.056],
        "AgedCopper",
        seg=7,
    )
    # Sturdy WroughtIron wall-tie brackets anchored SOLIDLY into wall (Y=1.88) & upper roof corner (Y=3.54 -> zero floating!)
    box((0.28, 0.040, 0.056), (1.96, 1.88, pipe_z), "WroughtIron")
    add_beam_between((pipe_x - 0.11, 3.54, pipe_z), (1.30, 3.54, pipe_z + 0.06), 0.042, 0.042, "WroughtIron")
    # Exhaust nozzle + 4 iron struts + conical AgedCopper rain cowl cap
    cyl(0.145, 0.152, 0.060, (pipe_x, 4.25, pipe_z), "AgedCopper", seg=10)
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        box((0.020, 0.11, 0.020),
            (pipe_x + math.cos(ang) * 0.11, 4.32, pipe_z + math.sin(ang) * 0.11), "WroughtIron")
    cyl(0.215, 0.035, 0.088, (pipe_x, 4.38, pipe_z), "AgedCopper", seg=10)
    add_gem_bud((pipe_x, 4.425, pipe_z), 0.028, 0.032, "StarBrass", seg=5)

    return finalize_and_export_with_socket(
        "bathhouse",
        os.path.join(OUT_DIR, "bathhouse.glb"),
        os.path.join(SRC_DIR, "bathhouse.blend"),
        "SteamSocket",
        STEAM_SOCKET_G,
    )


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(SRC_DIR, exist_ok=True)
    i_tris, i_mats = build_infirmary()
    b_tris, b_mats = build_bathhouse()
    print(f"[Z2 BUILD COMPLETE] infirmary={i_tris} tris ({i_mats}), bathhouse={b_tris} tris ({b_mats})")

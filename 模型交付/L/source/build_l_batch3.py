"""Build Group L Batch 3 (5 inventory icons): ui_steel, ui_seaglass, ui_flour, ui_bread, ui_bento."""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import l_kit as K

OUT_DIR = os.path.dirname(HERE)


def _transform_all_meshes(rot_g=(0, 0, 0), offset_g=(0, 0, 0)):
    """Rotate and translate all current mesh objects in Godot coordinates."""
    bpy.context.view_layer.update()
    rm = K.g2b_rot(rot_g).to_matrix().to_4x4()
    off = K.g2b(*offset_g)
    xf = Matrix.Translation(off) @ rm
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.matrix_world = xf @ obj.matrix_world
    bpy.context.view_layer.update()


def _catmull(pts, samples_per_seg=4):
    if len(pts) < 2:
        return pts
    ext = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for s in range(samples_per_seg):
            t = s / samples_per_seg
            t2, t3 = t * t, t * t * t
            x = 0.5 * (
                (2 * p1[0])
                + (-p0[0] + p2[0]) * t
                + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3
            )
            y = 0.5 * (
                (2 * p1[1])
                + (-p0[1] + p2[1]) * t
                + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3
            )
            z = 0.5 * (
                (2 * p1[2])
                + (-p0[2] + p2[2]) * t
                + (2 * p0[2] - 5 * p1[2] + 4 * p2[2] - p3[2]) * t2
                + (-p0[2] + 3 * p1[2] - 3 * p2[2] + p3[2]) * t3
            )
            out.append((x, y, z))
    out.append(pts[-1])
    return out


# ---------------------------------------------------------------------------
# 1. ui_steel.glb
# ---------------------------------------------------------------------------
def _build_steel_ingot(center_g, rot_g, size_g=(0.78, 0.24, 0.36)):
    w, h, d = size_g
    # Main precision-beveled metallic silver-blue ingot body (crisp faceted bevels for sharp metallic reads)
    K.add_ingot(size_g, center_g, "IronShine", taper=0.74, rot_g=rot_g, bevel=0.022, bevel_seg=3, smooth=False)

    rm = K.g2b_rot(rot_g).to_matrix()
    c_b = K.g2b(*center_g)

    def _to_world_g(lx, ly, lz):
        pb = c_b + rm @ K.g2b(lx, ly, lz)
        return (pb.x, pb.z, -pb.y)

    # Bold steel-navy recessed base collar so silhouette reads crisply against pale UI backdrops
    K.add_ingot(
        (w * 1.01, h * 0.20, d * 1.01),
        _to_world_g(0.0, -h * 0.38, 0.0),
        "steel_dark",
        taper=0.95,
        rot_g=rot_g,
        bevel=0.010,
        bevel_seg=2,
        smooth=False,
    )

    # Top longitudinal deep steel-navy recessed groove + raised metallic shoulder ribs
    K.add_box(
        (w * 0.56, 0.032, d * 0.26),
        _to_world_g(0.0, h * 0.49, 0.0),
        "deep_navy",
        rot_g=rot_g,
        bevel=0.006,
        bevel_seg=2,
    )
    for sz in (-1.0, 1.0):
        K.add_ingot(
            (w * 0.62, 0.044, d * 0.17),
            _to_world_g(0.0, h * 0.515, sz * d * 0.20),
            "IronShine",
            taper=0.76,
            rot_g=rot_g,
            bevel=0.009,
            bevel_seg=2,
            smooth=False,
        )

    # Two bold transverse recessed steel-navy milled bands wrapping the ingot
    for sx in (-1.0, 1.0):
        K.add_ingot(
            (0.056, h * 0.96, d * 1.02),
            _to_world_g(sx * w * 0.22, 0.0, 0.0),
            "steel_dark",
            taper=0.75,
            rot_g=rot_g,
            bevel=0.007,
            bevel_seg=2,
            smooth=False,
        )

    # Crisp ice-white chamfer edge accents tucked neatly along the top-front and top-back beveled edges
    for sz in (-1.0, 1.0):
        K.add_box(
            (w * 0.50, 0.018, 0.020),
            _to_world_g(0.0, h * 0.495, sz * d * 0.315),
            "ice_white",
            rot_g=rot_g,
            bevel=0.005,
            bevel_seg=2,
        )

    # Precision center steel-blue emblem plate & end hex rivets
    K.add_box(
        (0.13, 0.024, 0.075),
        _to_world_g(0.0, h * 0.512, 0.0),
        "steel_blue",
        rot_g=rot_g,
        bevel=0.006,
        bevel_seg=2,
    )
    for sx in (-1.0, 1.0):
        K.add_cyl(
            0.028, 0.024, 0.026,
            _to_world_g(sx * w * 0.31, h * 0.50, 0.0),
            "ice_white",
            seg=6,
            rot_g=rot_g,
            bevel_caps=0.004,
            smooth=False,
        )


def build_ui_steel():
    K.clear_scene()
    # Two crisp silver-blue steel ingots stacked dynamically at ~28 deg yaw offset
    # Bottom ingot rotated -34 deg so its front corner & flank project cleanly;
    # Top ingot rotated -6 deg (+28 deg offset from bottom) and shifted slightly right-up for dynamic cross silhouette
    _build_steel_ingot(
        center_g=(-0.055, 0.120, 0.045),
        rot_g=(0.0, math.radians(-34), 0.0),
        size_g=(0.80, 0.24, 0.36),
    )
    _build_steel_ingot(
        center_g=(0.055, 0.340, -0.030),
        rot_g=(math.radians(5), math.radians(-6), math.radians(-3)),
        size_g=(0.76, 0.23, 0.34),
    )
    # Pitch stack gently toward camera so top recessed steel-navy grooves & 28-deg angle read sharply
    _transform_all_meshes(rot_g=(math.radians(17), 0.0, 0.0))
    K.finalize_ui_icon("ui_steel", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 2. ui_seaglass.glb
# ---------------------------------------------------------------------------
def _add_seaglass_pebble(radii_g, center_g, rot_g, color_or_mat, lobe2=0.12, lobe3=0.09, phase=0.4, seg=22, rings=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    rx, ry, rz = radii_g
    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        r_xy = math.hypot(x, y)
        ang = math.atan2(y, x)
        outline = 1.0 + lobe2 * math.cos(2.0 * ang + phase) + lobe3 * math.cos(3.0 * ang - phase * 0.7)
        sz_sign = 1.0 if z >= 0.0 else -1.0
        pz = sz_sign * (abs(z) ** 0.72)
        rim_boost = 1.0 + 0.06 * (r_xy ** 2)
        v.co.x = x * float(rx) * outline * rim_boost
        v.co.y = y * float(rz) * outline * rim_boost
        v.co.z = pz * float(ry)
    return K._commit_bmesh("LSeaGlass", bm, center_g, rot_g, color_or_mat, shade_top=1.10, shade_bot=0.84, smooth=True)


def _add_frost_rim_arc(radii_g, center_g, rot_g, lobe2, lobe3, phase, color="ice_white", tube_r=0.014):
    rx, ry, rz = radii_g
    rm = K.g2b_rot(rot_g).to_matrix()
    c_b = K.g2b(*center_g)
    pts_g = []
    for i in range(9):
        t = i / 8.0
        ang = -math.pi * 0.84 + t * (math.pi * 0.68)
        outline = 1.0 + lobe2 * math.cos(2.0 * ang + phase) + lobe3 * math.cos(3.0 * ang - phase * 0.7)
        lx = math.cos(ang) * rx * outline * 0.99
        ly_b = math.sin(ang) * rz * outline * 0.99
        lz_b = ry * 0.42
        pb = c_b + rm @ Vector((lx, ly_b, lz_b))
        pts_g.append((pb.x, pb.z, -pb.y))
    radii = [tube_r * (0.45 + 0.55 * math.sin(math.pi * i / 8.0)) for i in range(9)]
    K.add_tube_path(pts_g, radii, color, seg=7, cap_ends=True)


def build_ui_seaglass():
    K.clear_scene()
    # Cairn of 4 smooth pillowy ocean-tumbled sea-glass pieces:
    # Piece 1 (bottom): broad sea-teal matte-frosted pebble + soft aqua-frost rim highlight
    p1 = dict(radii_g=(0.40, 0.120, 0.33), center_g=(-0.01, 0.120, 0.01), rot_g=(0.03, 0.22, -0.04), lobe2=0.12, lobe3=0.09, phase=0.3)
    _add_seaglass_pebble(**p1, color_or_mat="sea_teal")
    _add_frost_rim_arc(p1["radii_g"], p1["center_g"], p1["rot_g"], p1["lobe2"], p1["lobe3"], p1["phase"], color="aqua_frost", tube_r=0.015)

    # Piece 2 (lower-middle): plump sky-cyan matte-frosted pebble + soft ice-white rim highlight
    p2 = dict(radii_g=(0.32, 0.105, 0.27), center_g=(0.03, 0.310, 0.02), rot_g=(-0.04, -0.34, 0.05), lobe2=0.14, lobe3=-0.08, phase=1.1)
    _add_seaglass_pebble(**p2, color_or_mat="sky_cyan")
    _add_frost_rim_arc(p2["radii_g"], p2["center_g"], p2["rot_g"], p2["lobe2"], p2["lobe3"], p2["phase"], color="ice_white", tube_r=0.013)

    # Piece 3 (upper-front translucent frosted wafer): SeaGlassFrost shell over rich sea-teal/lake-blue core
    p3 = dict(radii_g=(0.27, 0.098, 0.23), center_g=(-0.025, 0.490, 0.04), rot_g=(0.14, 0.28, -0.06), lobe2=0.10, lobe3=0.11, phase=2.0)
    _add_seaglass_pebble((0.20, 0.062, 0.17), p3["center_g"], p3["rot_g"], "sea_teal", lobe2=0.10, lobe3=0.11, phase=2.0, seg=14, rings=9)
    _add_seaglass_pebble(**p3, color_or_mat="SeaGlassFrost")
    _add_frost_rim_arc(p3["radii_g"], p3["center_g"], p3["rot_g"], p3["lobe2"], p3["lobe3"], p3["phase"], color="ice_white", tube_r=0.013)

    # Piece 4 (top crown wafer): tilted translucent SeaGlassFrost shell over sky-cyan core + pale-frost rim highlight
    p4 = dict(radii_g=(0.205, 0.092, 0.175), center_g=(0.02, 0.660, 0.02), rot_g=(0.19, -0.40, 0.09), lobe2=0.15, lobe3=0.07, phase=0.7)
    _add_seaglass_pebble((0.145, 0.056, 0.125), p4["center_g"], p4["rot_g"], "lake_blue", lobe2=0.15, lobe3=0.07, phase=0.7, seg=14, rings=8)
    _add_seaglass_pebble(**p4, color_or_mat="SeaGlassFrost")
    _add_frost_rim_arc(p4["radii_g"], p4["center_g"], p4["rot_g"], p4["lobe2"], p4["lobe3"], p4["phase"], color="ice_white", tube_r=0.012)

    K.finalize_ui_icon("ui_seaglass", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 3. ui_flour.glb
# ---------------------------------------------------------------------------
def _sack_radius_profile(y_norm, ang):
    if y_norm < 0.72:
        t = y_norm / 0.72
        base_r = 0.21 + 0.11 * math.sin(min(1.0, t * 1.35) * math.pi * 0.78) - 0.19 * (t ** 2.4)
        corner_bulge = 1.0 + 0.055 * (1.0 - t) * math.cos(4.0 * ang + math.pi * 0.25)
        pleat = 1.0 + (0.02 + 0.06 * (t ** 2)) * math.cos(7.0 * ang)
    else:
        t = (y_norm - 0.72) / 0.28
        base_r = 0.125 + 0.105 * (t ** 0.75) - 0.022 * (t ** 3)
        corner_bulge = 1.0
        pleat = 1.0 + (0.08 + 0.07 * t) * math.cos(7.0 * ang)
    r = max(0.03, base_r * corner_bulge * pleat)
    return r * 1.08, r * 0.90


def _build_cloth_sack(cx, cz):
    bm = bmesh.new()
    n_rings = 14
    n_seg = 22
    h_sack = 0.80
    rings = []
    for ri in range(n_rings):
        yn = ri / (n_rings - 1)
        y_val = 0.015 + yn * h_sack
        ring = []
        for si in range(n_seg):
            ang = 2.0 * math.pi * si / n_seg
            rx, rz = _sack_radius_profile(yn, ang)
            ring.append(bm.verts.new((rx * math.cos(ang), -rz * math.sin(ang), y_val)))
        rings.append(ring)

    bm.faces.new(list(reversed(rings[0])))
    for ri in range(1, n_rings):
        p, c = rings[ri - 1], rings[ri]
        for si in range(n_seg):
            ns = (si + 1) % n_seg
            bm.faces.new((p[si], p[ns], c[ns], c[si]))
    bm.faces.new(rings[-1])
    K._commit_bmesh("LSack", bm, (cx, 0.0, cz), (0, 0, 0), "ivory", shade_top=1.08, shade_bot=0.80, smooth=True)

    # Clean decorative coral and honey woven stripes wrapping the belly (NO text!)
    stripe_specs = [
        (0.24, 0.30, "coral"),
        (0.32, 0.36, "honey"),
        (0.185, 0.220, "honey"),
    ]
    for yn0, yn1, col in stripe_specs:
        sbm = bmesh.new()
        r_bot, r_top = [], []
        for si in range(n_seg):
            ang = 2.0 * math.pi * si / n_seg
            rx0, rz0 = _sack_radius_profile(yn0, ang)
            rx1, rz1 = _sack_radius_profile(yn1, ang)
            r_bot.append(sbm.verts.new(((rx0 + 0.008) * math.cos(ang), -(rz0 + 0.008) * math.sin(ang), 0.015 + yn0 * h_sack)))
            r_top.append(sbm.verts.new(((rx1 + 0.008) * math.cos(ang), -(rz1 + 0.008) * math.sin(ang), 0.015 + yn1 * h_sack)))
        for si in range(n_seg):
            ns = (si + 1) % n_seg
            sbm.faces.new((r_bot[si], r_bot[ns], r_top[ns], r_top[si]))
        K._commit_bmesh("LSackStripe", sbm, (cx, 0.0, cz), (0, 0, 0), col, shade_top=1.08, shade_bot=0.84, smooth=True)

    # Flour mound peeking inside top gathered collar
    K.add_sphere((0.145, 0.095, 0.125), (cx, 0.72, cz), "white", seg=14, rings=8)
    K.add_sphere((0.085, 0.060, 0.075), (cx + 0.04, 0.76, cz + 0.03), "ivory", seg=10, rings=7)

    # Periwinkle + sea-teal cinched tie cord & knot
    y_neck = 0.015 + 0.72 * h_sack
    K.add_torus(0.142, 0.023, (cx, y_neck - 0.016, cz), "periwinkle", major_seg=20, minor_seg=8, rot_g=(0, 0, 0), scale_xyz=(1.08, 1.0, 0.90))
    K.add_torus(0.142, 0.019, (cx, y_neck + 0.018, cz), "sea_teal", major_seg=20, minor_seg=8, rot_g=(0, 0, 0), scale_xyz=(1.08, 1.0, 0.90))
    K.add_sphere((0.042, 0.038, 0.035), (cx + 0.02, y_neck, cz + 0.135), "periwinkle", seg=10, rings=6)
    t1 = [(cx + 0.01, y_neck - 0.01, cz + 0.14), (cx - 0.03, y_neck - 0.08, cz + 0.19), (cx - 0.06, y_neck - 0.16, cz + 0.22)]
    t2 = [(cx + 0.03, y_neck - 0.01, cz + 0.14), (cx + 0.07, y_neck - 0.09, cz + 0.18), (cx + 0.10, y_neck - 0.17, cz + 0.20)]
    K.add_tube_path(_catmull(t1, 2), [0.018, 0.016, 0.015, 0.015, 0.020], "sea_teal", seg=7, cap_ends=True)
    K.add_tube_path(_catmull(t2, 2), [0.018, 0.016, 0.015, 0.015, 0.020], "periwinkle", seg=7, cap_ends=True)


def _build_wooden_scoop(center_g, rot_g):
    bm = bmesh.new()
    r_out = 0.145
    r_in = 0.114
    length = 0.30
    n_arc = 9
    arc_angles = [math.radians(-18 + 216 * i / (n_arc - 1)) for i in range(n_arc)]

    def _make_u_ring(z_pos, ro, ri):
        outer = [bm.verts.new((ro * math.cos(a), z_pos, ro * math.sin(a))) for a in arc_angles]
        inner = [bm.verts.new((ri * math.cos(a), z_pos, ri * math.sin(a))) for a in reversed(arc_angles)]
        return outer, inner

    o_back, i_back = _make_u_ring(length * 0.5, r_out * 0.92, r_in * 0.90)
    o_mid, i_mid = _make_u_ring(0.0, r_out, r_in)
    o_front, i_front = _make_u_ring(-length * 0.5, r_out * 1.05, r_in * 1.04)

    rings = [(o_back, i_back), (o_mid, i_mid), (o_front, i_front)]
    for k in range(2):
        o0, i0 = rings[k]
        o1, i1 = rings[k + 1]
        for j in range(n_arc - 1):
            bm.faces.new((o0[j], o0[j + 1], o1[j + 1], o1[j]))
            bm.faces.new((i0[j], i0[j + 1], i1[j + 1], i1[j]))
        bm.faces.new((o0[-1], i0[0], i1[0], o1[-1]))
        bm.faces.new((i0[-1], o0[0], o1[0], i1[-1]))
    for j in range(n_arc - 1):
        bm.faces.new((o_front[j], o_front[j + 1], i_front[n_arc - 2 - j], i_front[n_arc - 1 - j]))
    back_center = bm.verts.new((0.0, length * 0.5 + 0.02, 0.0))
    for j in range(n_arc - 1):
        bm.faces.new((o_back[j + 1], o_back[j], back_center))
        bm.faces.new((i_back[j + 1], i_back[j], back_center))
    bm.faces.new((o_back[0], i_back[-1], back_center))
    bm.faces.new((i_back[0], o_back[-1], back_center))

    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.008, segments=1, affect="EDGES", clamp_overlap=True)
    K._commit_bmesh("LScoop", bm, center_g, rot_g, "warm_wood", shade_top=1.08, shade_bot=0.78, smooth=True)

    rm = K.g2b_rot(rot_g).to_matrix()
    c_b = K.g2b(*center_g)

    def _w(lx, ly, lz):
        pb = c_b + rm @ K.g2b(lx, ly, lz)
        return (pb.x, pb.z, -pb.y)

    # Wooden collar & chunky handle
    K.add_cyl(0.058, 0.052, 0.055, _w(0.0, 0.0, -0.175), "bark", seg=12, rot_g=(rot_g[0] + math.pi * 0.5, rot_g[1], rot_g[2]), bevel_caps=0.008)
    K.add_cyl(0.046, 0.056, 0.22, _w(0.0, 0.0, -0.285), "wood_pale", seg=12, rot_g=(rot_g[0] + math.pi * 0.5, rot_g[1], rot_g[2]), bevel_caps=0.014)
    K.add_sphere((0.054, 0.054, 0.054), _w(0.0, 0.0, -0.395), "warm_wood", seg=10, rings=7, rot_g=rot_g)

    # Overflowing fluffy white flour puffs inside scoop bowl
    puffs = [
        (0.0, 0.060, -0.02, 0.122, 0.095, 0.130, "white"),
        (-0.04, 0.075, 0.04, 0.092, 0.080, 0.095, "ivory"),
        (0.045, 0.070, 0.05, 0.090, 0.075, 0.092, "white"),
        (0.0, 0.115, 0.01, 0.088, 0.072, 0.090, "white"),
        (0.0, 0.040, 0.125, 0.095, 0.065, 0.085, "white"),
    ]
    for lx, ly, lz, rx, ry, rz, col in puffs:
        K.add_sphere((rx, ry, rz), _w(lx, ly, lz), col, seg=10, rings=7, rot_g=rot_g)


def build_ui_flour():
    K.clear_scene()
    # Plump cinched ivory cloth sack slightly left-back
    _build_cloth_sack(-0.13, -0.04)

    # Chunky warm-wood scoop front-right, nicely separated so sack, wood scoop, and white flour all pop
    _build_wooden_scoop((0.23, 0.13, 0.21), (math.radians(12), math.radians(-42), math.radians(6)))
    # Soft spilled flour puff on ground at mouth of scoop
    K.add_sphere((0.11, 0.045, 0.34), (0.11, 0.036, 0.34), "white", seg=10, rings=7)

    K.finalize_ui_icon("ui_flour", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 4. ui_bread.glb
# ---------------------------------------------------------------------------
def build_ui_bread():
    K.clear_scene()
    # Plump golden-brown artisan batard loaf with THREE bold diagonal score slashes
    # Build custom loaf mesh along X axis with rich golden-brown crust -> warm gold sides
    bm = bmesh.new()
    n_u = 36
    n_v = 20
    rx, ry, rz = 0.44, 0.35, 0.27
    grid = []
    for iu in range(n_u):
        u = (iu / (n_u - 1)) * 2.0 - 1.0
        end_taper = math.sqrt(max(0.02, 1.0 - (u ** 2) * 0.94))
        row = []
        for iv in range(n_v):
            ang = 2.0 * math.pi * iv / n_v
            ca, sa = math.cos(ang), math.sin(ang)
            z_b = sa * ry * end_taper
            if z_b < 0.0:
                z_b *= 0.32
            y_b = -ca * rz * end_taper
            x_b = u * rx
            row.append(bm.verts.new((x_b, y_b, z_b)))
        grid.append(row)

    for iu in range(n_u - 1):
        for iv in range(n_v):
            niv = (iv + 1) % n_v
            bm.faces.new((grid[iu][iv], grid[iu + 1][iv], grid[iu + 1][niv], grid[iu][niv]))
    bm.faces.new(list(reversed(grid[0])))
    bm.faces.new(grid[-1])
    # Rich golden-brown baked crust overall so creamy bread_crumb slashes pop at 48px
    K._commit_bmesh("LBread", bm, (0.0, 0.13, 0.0), (0, 0, 0), "bread_crust", shade_top=1.14, shade_bot=0.78, smooth=True)

    # Warm golden-amber shoulder highlights & dark toasted base rim
    K.add_sphere((0.40, 0.09, 0.24), (0.0, 0.06, 0.0), "croquette", seg=20, rings=8)

    # THREE bold diagonal score slashes sculpted flush into the top-front crown!
    # Tapered at both ends so they hug the loaf silhouette seamlessly rather than protruding past edges
    slash_centers_x = (-0.20, 0.00, 0.20)
    for sx in slash_centers_x:
        crumb_pts = []
        lip_top_pts = []
        lip_bot_pts = []
        n_pts = 9
        for k in range(n_pts):
            t = (k / (n_pts - 1)) * 2.0 - 1.0
            lx = sx + t * 0.095
            lz = t * 0.155
            u_val = lx / rx
            end_t = math.sqrt(max(0.05, 1.0 - (u_val ** 2) * 0.94))
            z_ratio = max(-0.92, min(0.92, lz / (rz * end_t)))
            dome_y = 0.13 + ry * end_t * math.sqrt(max(0.05, 1.0 - z_ratio ** 2))
            # Sink ends smoothly into loaf surface
            taper_y = 0.014 * (1.0 - t * t) - 0.010 * (t * t)
            crumb_pts.append((lx, dome_y + taper_y, lz))
            # Raised toasted crust ears flanking each slash
            lip_top_pts.append((lx - 0.040, dome_y + taper_y + 0.010, lz + 0.022))
            lip_bot_pts.append((lx + 0.040, dome_y + taper_y + 0.010, lz - 0.022))

        crumb_radii = [0.008 + 0.032 * (1.0 - ((k / (n_pts - 1)) * 2.0 - 1.0) ** 2) for k in range(n_pts)]
        K.add_tube_path(crumb_pts, crumb_radii, "bread_crumb", seg=10, cap_ends=True)

        lip_radii = [0.006 + 0.020 * (1.0 - ((k / (n_pts - 1)) * 2.0 - 1.0) ** 2) for k in range(n_pts)]
        K.add_tube_path(lip_top_pts, lip_radii, "bread_gold", seg=8, cap_ends=True)
        K.add_tube_path(lip_bot_pts, lip_radii, "croquette", seg=8, cap_ends=True)

    # Angle ~25 deg toward camera and pitch upward slightly so all 3 slashes read crisply at 48px
    _transform_all_meshes(rot_g=(math.radians(24), math.radians(-24), math.radians(4)))
    K.finalize_ui_icon("ui_bread", OUT_DIR, target_span=0.92)


# ---------------------------------------------------------------------------
# 5. ui_bento.glb
# ---------------------------------------------------------------------------
def build_ui_bento():
    K.clear_scene()
    bw, bh, bd = 0.84, 0.21, 0.60
    wall_t = 0.056

    # Deep navy lacquer base rim + coral-dark lower body for crisp silhouette pop
    K.add_box((bw - 0.02, 0.045, bd - 0.02), (0.0, 0.022, 0.0), "bento_coral_dk", bevel=0.016, bevel_seg=2)
    K.add_box((bw - 0.07, 0.025, bd - 0.07), (0.0, 0.054, 0.0), "deep_navy", bevel=0.008, bevel_seg=1)

    # 4 rounded outer coral-red lacquer tray walls
    K.add_box((bw, bh, wall_t), (0.0, bh * 0.5 + 0.01, bd * 0.5 - wall_t * 0.5), "bento_coral", bevel=0.018, bevel_seg=2)
    K.add_box((bw, bh, wall_t), (0.0, bh * 0.5 + 0.01, -bd * 0.5 + wall_t * 0.5), "bento_coral", bevel=0.018, bevel_seg=2)
    K.add_box((wall_t, bh, bd), (-bw * 0.5 + wall_t * 0.5, bh * 0.5 + 0.01, 0.0), "bento_coral", bevel=0.018, bevel_seg=2)
    K.add_box((wall_t, bh, bd), (bw * 0.5 - wall_t * 0.5, bh * 0.5 + 0.01, 0.0), "bento_coral", bevel=0.018, bevel_seg=2)

    # Interior T-shaped compartment dividers
    K.add_box((0.036, bh * 0.74, bd - wall_t * 1.6), (-0.01, bh * 0.45, 0.0), "bento_coral_dk", bevel=0.008, bevel_seg=2)
    K.add_box((bw * 0.44, bh * 0.68, 0.032), (0.19, bh * 0.44, 0.01), "bento_coral_dk", bevel=0.007, bevel_seg=2)

    # --- Compartment 1 (Left): Fluffy white rice + red plum dot + navy nori strip ---
    K.add_box((0.33, 0.145, 0.44), (-0.20, 0.125, 0.0), "rice_white", bevel=0.042, bevel_seg=3)
    rice_puffs = [
        (-0.27, 0.180, -0.11, 0.072),
        (-0.15, 0.185, -0.10, 0.068),
        (-0.24, 0.195, 0.02, 0.080),
        (-0.14, 0.188, 0.10, 0.070),
        (-0.26, 0.180, 0.13, 0.068),
        (-0.20, 0.202, -0.01, 0.086),
    ]
    for rx, ry, rz, rad in rice_puffs:
        K.add_sphere((rad, rad * 0.58, rad), (rx, ry, rz), "rice_white", seg=12, rings=8)
    # Bold red umeboshi plum dot
    K.add_sphere((0.072, 0.050, 0.072), (-0.20, 0.252, -0.015), "plum_red", seg=14, rings=9)
    # Crisp deep-navy nori strip across front of rice
    K.add_box((0.25, 0.026, 0.078), (-0.20, 0.212, 0.135), "deep_navy", rot_g=(0.15, 0.08, 0.0), bevel=0.007, bevel_seg=1)

    # --- Compartment 2 (Right-Back): Golden rolled omelette slices (tamago) + coral carrot accents ---
    for idx, tx in enumerate((0.10, 0.195, 0.29)):
        K.add_box(
            (0.084, 0.130, 0.165),
            (tx, 0.160 + idx * 0.007, -0.125 + idx * 0.010),
            "tamago",
            rot_g=(0.18, 0.05, -0.14),
            bevel=0.024,
            bevel_seg=2,
        )
        K.add_box(
            (0.044, 0.040, 0.169),
            (tx + 0.004, 0.164 + idx * 0.007, -0.125 + idx * 0.010),
            "honey_deep",
            rot_g=(0.18, 0.05, -0.14),
            bevel=0.008,
            bevel_seg=1,
        )
    # Coral carrot medallions tucked in front-right of tamago
    for cx, cz, rot_y in ((0.315, -0.030, 0.3), (0.245, -0.025, -0.4)):
        K.add_cyl(0.050, 0.050, 0.036, (cx, 0.208, cz), "coral", seg=12, rot_g=(0.35, rot_y, 0.1), bevel_caps=0.008)
        K.add_sphere((0.018, 0.014, 0.018), (cx, 0.225, cz), "honey", seg=8, rings=5)

    # --- Compartment 3 (Right-Front): Bright green broccoli + glazed amber croquette ---
    K.add_cyl(0.026, 0.035, 0.095, (0.105, 0.135, 0.135), "sprout", seg=10, rot_g=(0.2, 0.0, 0.15), bevel_caps=0.006)
    florets = [
        (0.095, 0.215, 0.115, 0.064, "broccoli"),
        (0.145, 0.205, 0.150, 0.056, "broccoli"),
        (0.080, 0.198, 0.165, 0.052, "sprout"),
        (0.122, 0.236, 0.135, 0.050, "sprout"),
    ]
    for fx, fy, fz, fr, fcol in florets:
        K.add_sphere((fr, fr * 0.90, fr), (fx, fy, fz), fcol, seg=11, rings=8)

    # Glazed amber croquette on right-front corner
    K.add_sphere((0.118, 0.082, 0.088), (0.265, 0.168, 0.135), "croquette", seg=16, rings=10, rot_g=(0.0, -0.22, 0.0))
    K.add_sphere((0.084, 0.032, 0.058), (0.265, 0.222, 0.135), "honey_deep", seg=12, rings=7, rot_g=(0.0, -0.22, 0.0))
    sauce_pts = [
        (0.195, 0.238, 0.125),
        (0.230, 0.250, 0.162),
        (0.265, 0.254, 0.112),
        (0.300, 0.248, 0.158),
        (0.332, 0.232, 0.125),
    ]
    K.add_tube_path(_catmull(sauce_pts, 2), 0.013, "bark_dark", seg=7, cap_ends=True)

    # --- Propped open rounded coral lacquer lid behind tray ---
    # Angled back more openly (~58 deg) so food tray occupies a bigger hero share at 48px
    lid_pivot_y = bh - 0.01
    lid_pivot_z = -bd * 0.5 - 0.01
    lid_rot = (math.radians(58), 0.0, 0.0)
    lid_center = (0.0, lid_pivot_y + 0.195, lid_pivot_z - 0.165)
    K.add_box((bw + 0.02, 0.048, bd * 0.88), lid_center, "bento_coral", rot_g=lid_rot, bevel=0.024, bevel_seg=3)
    # Recessed inner coral-dark lid lip + warm ivory/honey decorative crest on lid
    K.add_box((bw - 0.07, 0.024, bd * 0.74), (0.0, lid_pivot_y + 0.192, lid_pivot_z - 0.140), "bento_coral_dk", rot_g=lid_rot, bevel=0.014, bevel_seg=2)
    K.add_box((0.22, 0.036, 0.058), (0.0, lid_pivot_y + 0.395, lid_pivot_z - 0.295), "ivory", rot_g=lid_rot, bevel=0.010, bevel_seg=2)
    K.add_box((0.12, 0.040, 0.034), (0.0, lid_pivot_y + 0.398, lid_pivot_z - 0.296), "honey", rot_g=lid_rot, bevel=0.008, bevel_seg=1)

    # Pitch open bento box ~30 deg forward toward camera
    _transform_all_meshes(rot_g=(math.radians(30), math.radians(-8), 0.0))
    K.finalize_ui_icon("ui_bento", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_steel()
    build_ui_seaglass()
    build_ui_flour()
    build_ui_bread()
    build_ui_bento()
    print("[BATCH 3 COMPLETE]")

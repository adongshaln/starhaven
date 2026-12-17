"""Shared Blender 5.2.4 LTS toy-enamel sculpting & normalization kit for Group L (15 Inventory Icons).

Conventions:
  - Godot Y-up, +Z front, +X right <-> Blender Z-up, -Y front, +X right
  - Auto-normalized on export:
      * Uniformly scaled so longest span is in [0.85, 1.00] m (default 0.92 m)
      * Centered at X = 0, Z = 0 within [-0.50, +0.50] m
      * Grounded at minY = 0.000 m within [0.00, 1.00] m
      * Single mesh object, identity root transform
  - Materials:
      * Pigment        (COLOR_0 vertex colors, glossy toy enamel Roughness=0.45)
      * BrassMetal     (warm brass trim/hoops)
      * CopperOre      (metallic orange-red copper veins)
      * RoseBronze     (warm rose-copper ingots)
      * IronShine      (gleaming silver-blue iron facets & steel ingots)
      * CoalGloss      (glossy jet-black coal lumps)
      * QuartzCrystal  (semi-translucent violet-white quartz shell)
      * SeaGlassFrost  (semi-translucent frosted sky-cyan sea glass)
      * WaterGloss     (glossy clear-blue water droplet/surface)
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Euler

PAL = {
    "ivory": "FFFCF4",
    "cream": "FFF6E3",
    "cream_shadow": "EDE2C9",
    "periwinkle": "6578DC",
    "coral": "FF8061",
    "coral_deep": "E6573C",
    "honey": "FFCA57",
    "honey_deep": "F0A82E",
    "sea_teal": "43BFB4",
    "deep_navy": "354364",
    "slate": "6F809C",
    "slate_dark": "4A5770",
    "granite_light": "DCE3EC",
    "granite_mid": "B8C4D4",
    "granite_dark": "8A99B0",
    "bark": "8C5738",
    "bark_dark": "633B24",
    "sapwood": "F7D59C",
    "heartwood": "DE9E57",
    "pith": "9E6234",
    "straw": "F7C84B",
    "straw_light": "FFE27A",
    "straw_warm": "E39F32",
    "humus_dark": "4A3022",
    "humus_mid": "664430",
    "warm_wood": "D69B5E",
    "wood_pale": "EDC087",
    "leaf": "54BA6E",
    "sprout": "8FE05E",
    "lake_blue": "3CAED6",
    "lake_deep": "287DA8",
    "sky_cyan": "62D9E8",
    "aqua_frost": "9EF2FA",
    "ice_white": "EEF8FF",
    "steel_blue": "9CBBE0",
    "steel_dark": "546F94",
    "copper_bright": "FF7B47",
    "rose_bronze": "EA8B6C",
    "rose_deep": "BA5D45",
    "coal_dark": "1E2433",
    "coal_edge": "47536E",
    "lavender": "CCB8FF",
    "lavender_deep": "9C82E8",
    "bread_crust": "D98336",
    "bread_gold": "F2AD54",
    "bread_crumb": "FFF3D1",
    "bento_coral": "FF6D52",
    "bento_coral_dk": "D94832",
    "rice_white": "FFFDF7",
    "plum_red": "E63E45",
    "tamago": "FFD24C",
    "broccoli": "49B35F",
    "croquette": "C97434",
    "white": "FFFFFF",
}

SPECIAL_MATS = (
    "BrassMetal",
    "CopperOre",
    "RoseBronze",
    "IronShine",
    "CoalGloss",
    "QuartzCrystal",
    "SeaGlassFrost",
    "WaterGloss",
)
_PART_COUNTER = 0


def g2b(gx, gy, gz):
    return Vector((float(gx), -float(gz), float(gy)))


def g2b_size(w, h, d):
    return (float(w), float(d), float(h))


def g2b_rot(rot_g):
    rx, ry, rz = rot_g
    return Euler((float(rx), -float(rz), float(ry)), "XYZ")


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear(hex_str):
    s = hex_str.strip().lstrip("#")
    r = int(s[0:2], 16) / 255.0
    g = int(s[2:4], 16) / 255.0
    b = int(s[4:6], 16) / 255.0
    return (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b), 1.0)


def clear_scene():
    global _PART_COUNTER
    _PART_COUNTER = 0
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for col in (
        bpy.data.objects,
        bpy.data.meshes,
        bpy.data.materials,
        bpy.data.images,
        bpy.data.cameras,
        bpy.data.lights,
    ):
        for item in list(col):
            try:
                col.remove(item, do_unlink=True)
            except Exception:
                pass


def get_material(name):
    existing = bpy.data.materials.get(name)
    if existing is not None:
        return existing
    mat = bpy.data.materials.new(name=name)
    if mat.node_tree is None:
        mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")

    if name == "Pigment":
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.45
        bsdf.inputs["Metallic"].default_value = 0.0
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.48
        mat.use_backface_culling = True
    elif name == "BrassMetal":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("E8B84B")
        bsdf.inputs["Metallic"].default_value = 0.82
        bsdf.inputs["Roughness"].default_value = 0.22
        mat.use_backface_culling = True
    elif name == "CopperOre":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("F06A3E")
        bsdf.inputs["Metallic"].default_value = 0.78
        bsdf.inputs["Roughness"].default_value = 0.22
        mat.use_backface_culling = True
    elif name == "RoseBronze":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("E5886C")
        bsdf.inputs["Metallic"].default_value = 0.84
        bsdf.inputs["Roughness"].default_value = 0.20
        mat.use_backface_culling = True
    elif name == "IronShine":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("C0D6EC")
        bsdf.inputs["Metallic"].default_value = 0.86
        bsdf.inputs["Roughness"].default_value = 0.16
        mat.use_backface_culling = True
    elif name == "CoalGloss":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("1A2130")
        bsdf.inputs["Metallic"].default_value = 0.18
        bsdf.inputs["Roughness"].default_value = 0.14
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.85
        mat.use_backface_culling = True
    elif name == "QuartzCrystal":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("DFD0FF")
        bsdf.inputs["Alpha"].default_value = 0.76
        bsdf.inputs["Roughness"].default_value = 0.10
        bsdf.inputs["Metallic"].default_value = 0.08
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = hex_to_linear("BFA6FF")
            bsdf.inputs["Emission Strength"].default_value = 0.22
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
        mat.use_backface_culling = False
    elif name == "SeaGlassFrost":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("6CE8EE")
        bsdf.inputs["Alpha"].default_value = 0.80
        bsdf.inputs["Roughness"].default_value = 0.34
        bsdf.inputs["Metallic"].default_value = 0.04
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
        mat.use_backface_culling = False
    elif name == "WaterGloss":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("4AC6FF")
        bsdf.inputs["Alpha"].default_value = 0.88
        bsdf.inputs["Roughness"].default_value = 0.08
        bsdf.inputs["Metallic"].default_value = 0.06
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.80
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
        mat.use_backface_culling = False
    else:
        raise ValueError(f"Unknown Group L material: {name}")
    return mat


def _resolve_mat(color_or_mat):
    if color_or_mat in SPECIAL_MATS:
        return get_material(color_or_mat), None
    if color_or_mat == "Pigment":
        return get_material("Pigment"), PAL["ivory"]
    return get_material("Pigment"), PAL.get(color_or_mat, color_or_mat)


def _commit_bmesh(prefix, bm, center_g, rot_g, color_or_mat, shade_top=1.08, shade_bot=0.82, smooth=True):
    global _PART_COUNTER
    _PART_COUNTER += 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for lp in f.loops:
            lp[uv].uv = (lp.vert.co.x * 0.5 + 0.5, lp.vert.co.y * 0.5 + 0.5)

    mesh = bpy.data.meshes.new(f"{prefix}_{_PART_COUNTER}_M")
    bm.to_mesh(mesh)
    bm.free()

    mat, hex_code = _resolve_mat(color_or_mat)
    mesh.materials.append(mat)
    rot_e = g2b_rot(rot_g)

    if hex_code is not None:
        br, bg, bb, _ = hex_to_linear(hex_code)
        attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
        rm = rot_e.to_matrix()
        for poly in mesh.polygons:
            nz = (rm @ poly.normal).z
            t = max(0.0, min(1.0, (nz + 1.0) * 0.5))
            k = shade_bot + (shade_top - shade_bot) * t
            col = (min(1.0, br * k), min(1.0, bg * k), min(1.0, bb * k), 1.0)
            for li in poly.loop_indices:
                attr.data[li].color = col

    for poly in mesh.polygons:
        poly.use_smooth = smooth

    obj = bpy.data.objects.new(f"{prefix}_{_PART_COUNTER}", mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = g2b(*center_g)
    obj.rotation_euler = rot_e
    return obj


def add_box(size_g, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.016, bevel_seg=2, smooth=True, **kw):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = g2b_size(*size_g)
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    if bevel > 0.0:
        bw = min(bevel, min(abs(sx), abs(sy), abs(sz)) * 0.43)
        if bw > 1e-4:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bw, segments=bevel_seg, affect="EDGES", clamp_overlap=True)
    return _commit_bmesh("LBox", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_cyl(r_bot, r_top, height, center_g, color_or_mat, seg=18, rot_g=(0, 0, 0), bevel_caps=0.008, scale_xz=(1.0, 1.0), smooth=True, **kw):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=max(3, int(seg)),
        radius1=float(r_bot), radius2=float(r_top), depth=float(height),
    )
    sx, sz = scale_xz
    if sx != 1.0 or sz != 1.0:
        for v in bm.verts:
            v.co.x *= sx
            v.co.y *= sz
    if bevel_caps > 0.0:
        cap_edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 0.001]
        bw = min(bevel_caps, min(max(r_bot, 0.002), max(r_top, 0.002), height * 0.35))
        if cap_edges and bw > 1e-4:
            bmesh.ops.bevel(bm, geom=cap_edges, offset=bw, segments=2, affect="EDGES", clamp_overlap=True)
    return _commit_bmesh("LCyl", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_sphere(radii_g, center_g, color_or_mat, seg=16, rings=10, rot_g=(0, 0, 0), smooth=True, **kw):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=max(6, int(seg)), v_segments=max(4, int(rings)), radius=1.0)
    rx, ry, rz = radii_g
    for v in bm.verts:
        v.co.x *= float(rx)
        v.co.y *= float(rz)
        v.co.z *= float(ry)
    return _commit_bmesh("LSphere", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_torus(major_r, minor_r, center_g, color_or_mat, major_seg=22, minor_seg=10, rot_g=(0, 0, 0), arc_rad=2.0 * math.pi, scale_xyz=(1.0, 1.0, 1.0), smooth=True, **kw):
    bm = bmesh.new()
    closed = abs(arc_rad - 2.0 * math.pi) < 1e-4
    n_maj = max(4, int(major_seg))
    steps = n_maj if closed else n_maj + 1
    sx, sy, sz = scale_xyz
    rings = []
    for i in range(steps):
        u = (i / n_maj) * arc_rad
        cu, su = math.cos(u), math.sin(u)
        ring = []
        for j in range(minor_seg):
            v = 2.0 * math.pi * j / minor_seg
            cv, sv = math.cos(v), math.sin(v)
            r = major_r + minor_r * cv
            ring.append(bm.verts.new((r * cu * sx, -r * su * sz, minor_r * sv * sy)))
        rings.append(ring)

    for i in range(n_maj):
        r0 = rings[i]
        r1 = rings[(i + 1) % n_maj] if closed else rings[i + 1]
        for j in range(minor_seg):
            nj = (j + 1) % minor_seg
            bm.faces.new((r0[j], r1[j], r1[nj], r0[nj]))
    if not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return _commit_bmesh("LTorus", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_lathe(profile_ry, center_g, color_or_mat, seg=18, scale_xz=(1.0, 1.0), rot_g=(0, 0, 0), smooth=True, **kw):
    bm = bmesh.new()
    rings = []
    sx, sz = scale_xz
    for y_val, r_val in profile_ry:
        rr = max(0.0015, float(r_val))
        ring = []
        for i in range(max(3, int(seg))):
            ang = 2.0 * math.pi * (i + 0.5) / seg
            ring.append(bm.verts.new((rr * math.cos(ang) * sx, -rr * math.sin(ang) * sz, float(y_val))))
        rings.append(ring)
    bm.faces.new(list(reversed(rings[0])))
    for ri in range(1, len(rings)):
        p, c = rings[ri - 1], rings[ri]
        n = len(c)
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((p[i], p[ni], c[ni], c[i]))
    bm.faces.new(rings[-1])
    return _commit_bmesh("LLathe", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_tube_path(points_g, radii, color_or_mat, seg=10, cap_ends=True, smooth=True, **kw):
    pts = [g2b(*p) for p in points_g]
    n_pts = len(pts)
    r_list = [float(radii)] * n_pts if isinstance(radii, (int, float)) else [float(r) for r in radii]
    bm = bmesh.new()
    rings = []
    prev_n = None
    for idx, p in enumerate(pts):
        if idx == 0:
            t = (pts[1] - pts[0]).normalized()
        elif idx == n_pts - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = ((pts[idx] - pts[idx - 1]).normalized() + (pts[idx + 1] - pts[idx]).normalized())
            t = t.normalized() if t.length > 1e-6 else (pts[idx] - pts[idx - 1]).normalized()
        if prev_n is None:
            up = Vector((0, 0, 1)) if abs(t.z) < 0.92 else Vector((1, 0, 0))
            n = t.cross(up).normalized()
        else:
            n = prev_n - t * prev_n.dot(t)
            n = n.normalized() if n.length > 1e-6 else t.cross(Vector((0, 0, 1)) if abs(t.z) < 0.92 else Vector((1, 0, 0))).normalized()
        b = t.cross(n).normalized()
        prev_n = n
        rad = max(0.001, r_list[idx])
        rings.append([bm.verts.new(p + (n * math.cos(2.0 * math.pi * s / seg) + b * math.sin(2.0 * math.pi * s / seg)) * rad) for s in range(seg)])
    for ri in range(1, len(rings)):
        r0, r1 = rings[ri - 1], rings[ri]
        for s in range(seg):
            ns = (s + 1) % seg
            bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))
    if cap_ends:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return _commit_bmesh("LTube", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=smooth, **kw)


def add_extruded_poly(pts_xy, depth_z, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.008, bevel_seg=2, smooth=True, **kw):
    bm = bmesh.new()
    hd = depth_z * 0.5
    front = [bm.verts.new((float(x), -hd, float(y))) for x, y in pts_xy]
    back = [bm.verts.new((float(x), hd, float(y))) for x, y in pts_xy]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    n = len(pts_xy)
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((front[ni], front[i], back[i], back[ni]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=bevel_seg, affect="EDGES", clamp_overlap=True)
    return _commit_bmesh("LPoly", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_faceted_rock(radii_g, center_g, color_or_mat, seed=1, subdiv=2, jitter=0.20, bevel=0.008, bevel_seg=1, rot_g=(0, 0, 0), smooth=False, **kw):
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=max(1, min(3, int(subdiv))), radius=1.0)
    rx, ry, rz = radii_g
    # Assign deterministic plane cuts / radial jitter for distinct mineral facets
    for v in bm.verts:
        scale = 1.0 + rng.uniform(-jitter, jitter)
        if v.co.z < -0.55:
            v.co.z *= 0.72
        v.co.x *= float(rx) * scale
        v.co.y *= float(rz) * scale
        v.co.z *= float(ry) * scale
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=bevel_seg, affect="EDGES", clamp_overlap=True)
    return _commit_bmesh("LRock", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_crystal_prism(r_base, r_shoulder, height, tip_h, center_g, color_or_mat, sides=6, rot_g=(0, 0, 0), bevel=0.004, smooth=False, **kw):
    """Build a faceted hexagonal crystal shaft with pyramidal apex pointing +Y in Godot."""
    bm = bmesh.new()
    base_ring = []
    sh_ring = []
    shaft_h = max(0.02, float(height) - float(tip_h))
    for i in range(sides):
        ang = 2.0 * math.pi * i / sides
        ca, sa = math.cos(ang), math.sin(ang)
        base_ring.append(bm.verts.new((r_base * ca, r_base * sa, 0.0)))
        sh_ring.append(bm.verts.new((r_shoulder * ca, r_shoulder * sa, shaft_h)))
    apex = bm.verts.new((0.0, 0.0, float(height)))
    bm.faces.new(list(reversed(base_ring)))
    for i in range(sides):
        ni = (i + 1) % sides
        bm.faces.new((base_ring[i], base_ring[ni], sh_ring[ni], sh_ring[i]))
        bm.faces.new((sh_ring[i], sh_ring[ni], apex))
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    return _commit_bmesh("LCrystal", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_ingot(size_g, center_g, color_or_mat, taper=0.76, rot_g=(0, 0, 0), bevel=0.016, bevel_seg=2, smooth=True, **kw):
    """Trapezoidal metal ingot with crisp chamfered corners."""
    bm = bmesh.new()
    w, h, d = size_g
    hw, hh, hd = w * 0.5, h * 0.5, d * 0.5
    tw, td = hw * taper, hd * taper
    b0 = bm.verts.new((-hw, -hd, -hh))
    b1 = bm.verts.new((hw, -hd, -hh))
    b2 = bm.verts.new((hw, hd, -hh))
    b3 = bm.verts.new((-hw, hd, -hh))
    t0 = bm.verts.new((-tw, -td, hh))
    t1 = bm.verts.new((tw, -td, hh))
    t2 = bm.verts.new((tw, td, hh))
    t3 = bm.verts.new((-tw, td, hh))
    bm.faces.new((b3, b2, b1, b0))
    bm.faces.new((t0, t1, t2, t3))
    bm.faces.new((b0, b1, t1, t0))
    bm.faces.new((b1, b2, t2, t1))
    bm.faces.new((b2, b3, t3, t2))
    bm.faces.new((b3, b0, t0, t3))
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=bevel_seg, affect="EDGES", clamp_overlap=True)
    return _commit_bmesh("LIngot", bm, center_g, rot_g, color_or_mat, smooth=smooth, **kw)


def add_leaf_3d(root_g, dir_yaw, pitch, length, width, thickness, curl, color_or_mat, seg_len=4):
    bm = bmesh.new()
    top_rows, bot_rows = [], []
    for i in range(seg_len + 1):
        u = i / seg_len
        fwd = length * u
        az = length * (math.sin(u * math.pi * 0.65) * 0.20 - curl * (u ** 2.0))
        hw = 0.002 if i == seg_len else width * 0.5 * math.sin(max(0.05, min(0.97, u * 0.90 + 0.06)) * math.pi) ** 0.72
        th = thickness * (1.0 - 0.6 * u)
        cup = hw * 0.22
        if i == 0:
            w0 = max(0.004, width * 0.16)
            t_l, t_c, t_r = bm.verts.new((0, -w0, th * 0.5)), bm.verts.new((0, 0, th * 0.45)), bm.verts.new((0, w0, th * 0.5))
            b_l, b_c, b_r = bm.verts.new((0, -w0 * 0.85, -th * 0.5)), bm.verts.new((0, 0, -th * 0.55)), bm.verts.new((0, w0 * 0.85, -th * 0.5))
        else:
            t_l, t_c, t_r = bm.verts.new((fwd, -hw, az + cup + th * 0.45)), bm.verts.new((fwd, 0, az + th * 0.5)), bm.verts.new((fwd, hw, az + cup + th * 0.45))
            b_l, b_c, b_r = bm.verts.new((fwd, -hw * 0.92, az + cup - th * 0.45)), bm.verts.new((fwd, 0, az - th * 0.5)), bm.verts.new((fwd, hw * 0.92, az + cup - th * 0.45))
        top_rows.append((t_l, t_c, t_r))
        bot_rows.append((b_l, b_c, b_r))
    for i in range(seg_len):
        tl0, tc0, tr0 = top_rows[i]
        tl1, tc1, tr1 = top_rows[i + 1]
        bl0, bc0, br0 = bot_rows[i]
        bl1, bc1, br1 = bot_rows[i + 1]
        bm.faces.new((tl0, tc0, tc1, tl1))
        bm.faces.new((tc0, tr0, tr1, tc1))
        bm.faces.new((bc0, bl0, bl1, bc1))
        bm.faces.new((br0, bc0, bc1, br1))
        bm.faces.new((bl0, tl0, tl1, bl1))
        bm.faces.new((tr0, br0, br1, tr1))
    tl0, tc0, tr0 = top_rows[0]
    bl0, bc0, br0 = bot_rows[0]
    bm.faces.new((bl0, bc0, tc0, tl0))
    bm.faces.new((bc0, br0, tr0, tc0))
    tl1, tc1, tr1 = top_rows[-1]
    bl1, bc1, br1 = bot_rows[-1]
    bm.faces.new((tl1, tc1, bc1, bl1))
    bm.faces.new((tc1, tr1, br1, bc1))
    rm = Euler((0.0, -pitch, dir_yaw), "XYZ").to_matrix()
    for v in bm.verts:
        v.co = rm @ v.co
    return _commit_bmesh("LLeaf", bm, root_g, (0, 0, 0), color_or_mat, smooth=True)


def finalize_ui_icon(name, out_dir, target_span=0.92):
    glb_path = os.path.join(out_dir, f"{name}.glb")
    blend_path = os.path.join(out_dir, "source", f"{name}.blend")
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(os.path.dirname(blend_path), exist_ok=True)

    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()

    active = bpy.context.view_layer.objects.active
    active.name = name
    active.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    pts = [v.co for v in active.data.vertices]
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    zs = [p.z for p in pts]
    w_raw = max(xs) - min(xs)
    d_raw = max(ys) - min(ys)
    h_raw = max(zs) - min(zs)
    max_raw = max(w_raw, d_raw, h_raw)
    s = target_span / max_raw
    s = min(s, 0.96 / max(w_raw, 1e-6), 0.96 / max(d_raw, 1e-6), 0.98 / max(h_raw, 1e-6))

    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    min_z = min(zs)

    for v in active.data.vertices:
        v.co.x = (v.co.x - cx) * s
        v.co.y = (v.co.y - cy) * s
        v.co.z = (v.co.z - min_z) * s
    active.data.update()

    active.location = (0.0, 0.0, 0.0)
    active.rotation_euler = (0.0, 0.0, 0.0)
    active.scale = (1.0, 1.0, 1.0)

    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    bpy.ops.object.select_all(action="DESELECT")
    active.select_set(True)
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
    print(f"[EXPORTED L] {name:14s} tris={tris:4d} dims=({w_raw*s:.3f}, {h_raw*s:.3f}, {d_raw*s:.3f}) mats={mats}")
    return tris, mats

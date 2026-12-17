"""Shared Blender 5.2.4 LTS toy-enamel sculpting & normalization kit for Group J (20 3D UI Icons).

Conventions:
  - Godot Y-up, +Z front, +X right <-> Blender Z-up, -Y front, +X right
  - Auto-normalized on export:
      * Uniformly scaled so longest span is in [0.85, 1.00] m (default 0.92 m)
      * Centered at X = 0, Z = 0 within [-0.50, +0.50] m
      * Grounded at minY = 0.000 m within [0.00, 1.00] m
      * Single mesh object, identity root transform
  - Materials:
      * Pigment      (COLOR_0 vertex colors, glossy toy enamel Roughness=0.46)
      * BrassMetal   (glossy metallic brass accent)
      * CrystalGlow  (luminous cyan-teal crystal for ui_altar)
      * IceCrystal   (crisp glacial crystal highlight for ui_snow / raindrops)
      * ClearLens    (transparent glass lens)
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

PAL = {
    "ivory": "FFFCF4",
    "periwinkle": "6578DC",
    "coral": "FF8061",
    "honey": "FFCA57",
    "sea_teal": "43BFB4",
    "deep_navy": "354364",
    "tomato": "E8473C",
    "mint": "6EDBC6",
    "rose": "FF8585",
    "sakura": "FFA4B8",
    "sakura_light": "FFE2EA",
    "amber": "D9842E",
    "warm_wood": "D9A066",
    "bark": "8C593B",
    "compost": "5C3B28",
    "cream_shadow": "EDE4D0",
    "sky": "74B9F2",
    "ice_blue": "80D2FF",
    "slate_blue": "6B82A8",
    "slate_light": "A8BEDE",
    "lake_blue": "3BB2C4",
    "leaf": "58B872",
    "sprout": "8AD65E",
    "vinyl": "262E42",
    "steel": "DCE6F2",
    "kraft": "C9986A",
    "wicker": "DFAC66",
    "white": "FFFFFF",
    "brass": "E8B84B",
    "peach": "FFA58A",
}

SPECIAL_MATS = ("BrassMetal", "CrystalGlow", "IceCrystal", "ClearLens")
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
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for col in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.cameras, bpy.data.lights):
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
        bsdf.inputs["Roughness"].default_value = 0.46
        bsdf.inputs["Metallic"].default_value = 0.0
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.48
        mat.use_backface_culling = True
    elif name == "BrassMetal":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("E8B84B")
        bsdf.inputs["Metallic"].default_value = 0.82
        bsdf.inputs["Roughness"].default_value = 0.22
        mat.use_backface_culling = True
    elif name == "CrystalGlow":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("32E2D4")
        bsdf.inputs["Roughness"].default_value = 0.14
        bsdf.inputs["Metallic"].default_value = 0.22
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = hex_to_linear("3BF0E2")
            bsdf.inputs["Emission Strength"].default_value = 0.80
        mat.use_backface_culling = True
    elif name == "IceCrystal":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("DFF7FF")
        bsdf.inputs["Roughness"].default_value = 0.10
        bsdf.inputs["Metallic"].default_value = 0.15
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.75
        mat.use_backface_culling = True
    elif name == "ClearLens":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("C2F2F8")
        bsdf.inputs["Alpha"].default_value = 0.30
        bsdf.inputs["Roughness"].default_value = 0.08
        bsdf.inputs["Metallic"].default_value = 0.0
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
        mat.use_backface_culling = False
    else:
        raise ValueError(f"Unknown Group J material: {name}")
    return mat


def _resolve_mat(color_or_mat):
    if color_or_mat in SPECIAL_MATS:
        return get_material(color_or_mat), None
    if color_or_mat == "Pigment":
        return get_material("Pigment"), PAL["ivory"]
    return get_material("Pigment"), PAL.get(color_or_mat, color_or_mat)


def _commit_bmesh(prefix, bm, center_g, rot_g, color_or_mat, shade_top=1.07, shade_bot=0.83, smooth=True):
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


def add_box(size_g, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.018, bevel_seg=2, smooth=True):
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
    return _commit_bmesh("JBox", bm, center_g, rot_g, color_or_mat, smooth=smooth)


def add_cyl(r_bot, r_top, height, center_g, color_or_mat, seg=18, rot_g=(0, 0, 0), bevel_caps=0.008, scale_xz=(1.0, 1.0), smooth=True):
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
    return _commit_bmesh("JCyl", bm, center_g, rot_g, color_or_mat, smooth=smooth)


def add_sphere(radii_g, center_g, color_or_mat, seg=18, rings=12, rot_g=(0, 0, 0), smooth=True):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=max(6, int(seg)), v_segments=max(4, int(rings)), radius=1.0)
    rx, ry, rz = radii_g
    for v in bm.verts:
        v.co.x *= float(rx)
        v.co.y *= float(rz)
        v.co.z *= float(ry)
    return _commit_bmesh("JSphere", bm, center_g, rot_g, color_or_mat, smooth=smooth)


def add_torus(major_r, minor_r, center_g, color_or_mat, major_seg=24, minor_seg=12, rot_g=(0, 0, 0), arc_rad=2.0 * math.pi, scale_xyz=(1.0, 1.0, 1.0), smooth=True):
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
    return _commit_bmesh("JTorus", bm, center_g, rot_g, color_or_mat, smooth=smooth)


def add_lathe(profile_ry, center_g, color_or_mat, seg=18, scale_xz=(1.0, 1.0), rot_g=(0, 0, 0), smooth=True):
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
    return _commit_bmesh("JLathe", bm, center_g, rot_g, color_or_mat, smooth=smooth)


def add_tube_path(points_g, radii, color_or_mat, seg=10, cap_ends=True, smooth=True):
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
    return _commit_bmesh("JTube", bm, (0, 0, 0), (0, 0, 0), color_or_mat, smooth=smooth)


def add_star_3d(center_g, outer_r, inner_r, depth, points, color_or_mat, rot_g=(0, 0, 0), smooth=False):
    bm = bmesh.new()
    hd = depth * 0.5
    fa = bm.verts.new((0.0, -hd, 0.0))
    ba = bm.verts.new((0.0, hd, 0.0))
    ring = []
    tot = points * 2
    for i in range(tot):
        ang = math.pi * 0.5 + 2.0 * math.pi * i / tot
        r = outer_r if i % 2 == 0 else inner_r
        ring.append(bm.verts.new((r * math.cos(ang), 0.0, r * math.sin(ang))))
    for i in range(tot):
        v0, v1 = ring[i], ring[(i + 1) % tot]
        bm.faces.new((fa, v0, v1))
        bm.faces.new((ba, v1, v0))
    return _commit_bmesh("JStar", bm, center_g, rot_g, color_or_mat, smooth=smooth)


def add_extruded_poly(pts_xy, depth_z, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.010, bevel_seg=2, smooth=True):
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
    return _commit_bmesh("JPoly", bm, center_g, rot_g, color_or_mat, smooth=smooth)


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
    return _commit_bmesh("JLeaf", bm, root_g, (0, 0, 0), color_or_mat, smooth=True)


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
    s = min(s, 0.98 / max(w_raw, 1e-6), 0.98 / max(d_raw, 1e-6), 0.98 / max(h_raw, 1e-6))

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
    print(f"[EXPORTED J] {name:14s} tris={tris:4d} dims=({w_raw*s:.3f}, {h_raw*s:.3f}, {d_raw*s:.3f}) mats={mats}")
    return tris, mats

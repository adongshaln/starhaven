"""Shared Blender 5.2.4 LTS toolkit for Stargrain Valley (星穗镇) 3D models.

Coordinate mapping:
  Godot (Y up, +Z front, +X right) <-> Blender (Z up, -Y front, +X right):
    g2b(gx, gy, gz) = Vector((gx, -gz, gy))
    g2b_size(w, h, d) = (w, d, h)
  Rotations in Godot:
    - yaw around Godot +Y   -> Blender +Z rotation (+yaw)
    - pitch around Godot +X -> Blender +X rotation (+pitch)
    - roll around Godot +Z  -> Blender -Y rotation (-roll)
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

PALETTE = {
    "ivory": "FAF0CE",
    "cream": "F5E5BF",
    "honey_wood": "D89D58",
    "oak": "B97640",
    "cedar": "8E4A2E",
    "bark": "5B3829",
    "terracotta": "C44D36",
    "terracotta_dark": "9D3A27",
    "terracotta_light": "DF6E4B",
    "sage": "5C9654",
    "meadow": "7BA84F",
    "pine": "366E56",
    "pine_dark": "245346",
    "stone": "C6BCA6",
    "stone_mid": "A39A88",
    "stone_dark": "7E776B",
    "brass": "E6B64E",
    "copper": "C77242",
    "iron": "3B424C",
    "turquoise": "25C7BB",
    "cyan_glow": "5BE9E0",
    "sea_teal": "286373",
    "soil_dry": "AB6338",
    "soil_dry_dark": "874A28",
    "carrot_orange": "FF7E26",
    "pumpkin_orange": "F27C1E",
    "tomato_red": "DE3726",
    "wheat_gold": "F2C249",
    "wheat_warm": "D99A2E",
    "sakura": "F79DB3",
    "apricot": "E88D4F",
}

TREE_PALETTES = [
    ("2E6758", "468857", "72AD5B", "A4CC62"),  # 0: warm meadow green
    ("266A68", "338873", "56AA84", "95C976"),  # 1: sage teal
    ("B35679", "DB7790", "F79CAA", "FFCCD3"),  # 2: sakura blossom
    ("BA6438", "E48F40", "F3B64F", "FFE082"),  # 3: golden autumn
]


def g2b(gx, gy, gz):
    return Vector((float(gx), -float(gz), float(gy)))


def g2b_size(w, h, d):
    return (float(w), float(d), float(h))


def g2b_rot(rot_g):
    rx, ry, rz = rot_g
    # Godot (pitch X, yaw Y, roll Z) -> Blender Euler (X, -Z, Y)
    return Euler((float(rx), -float(rz), float(ry)), "XYZ")


def srgb_to_linear_channel(c):
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear(hex_str):
    s = hex_str.strip().lstrip("#")
    r = int(s[0:2], 16) / 255.0
    g = int(s[2:4], 16) / 255.0
    b = int(s[4:6], 16) / 255.0
    return (
        srgb_to_linear_channel(r),
        srgb_to_linear_channel(g),
        srgb_to_linear_channel(b),
        1.0,
    )


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Remove any lingering data blocks
    for col in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.cameras, bpy.data.lights):
        for item in list(col):
            try:
                col.remove(item, do_unlink=True)
            except Exception:
                pass


def _ensure_nodes(mat):
    if mat.node_tree is None:
        mat.use_nodes = True
    return mat.node_tree


def get_material(name):
    existing = bpy.data.materials.get(name)
    if existing is not None:
        return existing

    mat = bpy.data.materials.new(name=name)
    nt = _ensure_nodes(mat)
    bsdf = nt.nodes.get("Principled BSDF")

    if name == "Pigment":
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.87
        bsdf.inputs["Metallic"].default_value = 0.0
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.25
        mat.use_backface_culling = True
    elif name == "TownGlass":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("589797")
        bsdf.inputs["Roughness"].default_value = 0.24
        bsdf.inputs["Metallic"].default_value = 0.0
        mat.use_backface_culling = True
    elif name == "Lantern":
        col = hex_to_linear("FFE7B0")
        emit = hex_to_linear("FFBB64")
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Roughness"].default_value = 0.35
        bsdf.inputs["Metallic"].default_value = 0.0
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emit
            bsdf.inputs["Emission Strength"].default_value = 0.85
        mat.use_backface_culling = True
    elif name == "WetLoam":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("4F301F")
        bsdf.inputs["Roughness"].default_value = 0.36
        bsdf.inputs["Metallic"].default_value = 0.0
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.65
        mat.use_backface_culling = True
    elif name == "GreenhousePane":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("92E2DC")
        bsdf.inputs["Alpha"].default_value = 0.26
        bsdf.inputs["Roughness"].default_value = 0.12
        bsdf.inputs["Metallic"].default_value = 0.0
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
        mat.use_backface_culling = False
    elif name == "StarBrass":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("E6B54C")
        bsdf.inputs["Metallic"].default_value = 0.78
        bsdf.inputs["Roughness"].default_value = 0.28
        mat.use_backface_culling = True
    elif name == "AgedCopper":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("C47142")
        bsdf.inputs["Metallic"].default_value = 0.70
        bsdf.inputs["Roughness"].default_value = 0.36
        mat.use_backface_culling = True
    elif name == "WroughtIron":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("3C434C")
        bsdf.inputs["Metallic"].default_value = 0.62
        bsdf.inputs["Roughness"].default_value = 0.46
        mat.use_backface_culling = True
    elif name == "EnamelTeal":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("3B9AA6")
        bsdf.inputs["Metallic"].default_value = 0.10
        bsdf.inputs["Roughness"].default_value = 0.26
        mat.use_backface_culling = True
    elif name == "EnamelCream":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("EDE6D6")
        bsdf.inputs["Metallic"].default_value = 0.06
        bsdf.inputs["Roughness"].default_value = 0.28
        mat.use_backface_culling = True
    elif name == "WellWater":
        bsdf.inputs["Base Color"].default_value = hex_to_linear("3BAEC4")
        bsdf.inputs["Metallic"].default_value = 0.05
        bsdf.inputs["Roughness"].default_value = 0.14
        mat.use_backface_culling = True
    else:
        raise ValueError(f"Unknown material name: {name}")
    return mat


def _resolve_material(color_or_mat):
    """Returns (material_obj, pigment_hex_or_None)."""
    if isinstance(color_or_mat, str):
        known = {
            "Pigment", "TownGlass", "Lantern", "WetLoam", "GreenhousePane",
            "StarBrass", "AgedCopper", "WroughtIron", "EnamelTeal",
            "EnamelCream", "WellWater",
        }
        if color_or_mat in known:
            if color_or_mat == "Pigment":
                return get_material("Pigment"), PALETTE["ivory"]
            return get_material(color_or_mat), None
        hex_code = PALETTE.get(color_or_mat, color_or_mat)
        return get_material("Pigment"), hex_code
    raise ValueError(f"Unsupported color_or_mat: {color_or_mat!r}")


def _apply_mesh_data(mesh, bm, color_or_mat, shade_top=1.06, shade_bot=0.80, jitter=0.0, rng=None, smooth=True, world_rot=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if not bm.loops.layers.uv:
        bm.loops.layers.uv.new("UVMap")
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.y * 0.5 + 0.5)

    bm.to_mesh(mesh)
    bm.free()

    mat, hex_code = _resolve_material(color_or_mat)
    mesh.materials.append(mat)

    if hex_code is not None:
        base_r, base_g, base_b, _ = hex_to_linear(hex_code)
        attr = mesh.color_attributes.get("Color")
        if attr is None:
            attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
        rot_mat = world_rot.to_matrix() if world_rot is not None else Matrix.Identity(3)
        part_jit = 1.0 + (rng.uniform(-jitter, jitter) if (jitter > 0.0 and rng is not None) else 0.0)
        for poly in mesh.polygons:
            n_world = rot_mat @ poly.normal
            # Top faces slightly brighter, bottom faces subtly shaded
            t = max(0.0, min(1.0, (n_world.z + 1.0) * 0.5))
            shade = (shade_bot + (shade_top - shade_bot) * t) * part_jit
            r = max(0.0, min(1.0, base_r * shade))
            g = max(0.0, min(1.0, base_g * shade))
            b = max(0.0, min(1.0, base_b * shade))
            for li in poly.loop_indices:
                attr.data[li].color = (r, g, b, 1.0)

    for poly in mesh.polygons:
        poly.use_smooth = smooth


_PART_COUNTER = 0


def _new_obj(name_prefix, bm, center_g, rot_g, color_or_mat, shade_top=1.06, shade_bot=0.80, jitter=0.0, rng=None, smooth=True):
    global _PART_COUNTER
    _PART_COUNTER += 1
    mesh = bpy.data.meshes.new(f"{name_prefix}_{_PART_COUNTER}_M")
    obj = bpy.data.objects.new(f"{name_prefix}_{_PART_COUNTER}", mesh)
    bpy.context.collection.objects.link(obj)
    rot_e = g2b_rot(rot_g)
    _apply_mesh_data(mesh, bm, color_or_mat, shade_top, shade_bot, jitter, rng, smooth, rot_e)
    obj.location = g2b(*center_g)
    obj.rotation_euler = rot_e
    return obj


def add_box(size_g, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.012, bevel_seg=2, smooth=True, shade_top=1.06, shade_bot=0.80, jitter=0.0, rng=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = g2b_size(*size_g)
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    if bevel > 0.0:
        bw = min(bevel, min(abs(sx), abs(sy), abs(sz)) * 0.42)
        if bw > 1e-4:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bw, segments=bevel_seg, affect="EDGES", clamp_overlap=True)
    return _new_obj("Box", bm, center_g, rot_g, color_or_mat, shade_top, shade_bot, jitter, rng, smooth)


def add_cyl(r_bot, r_top, height, center_g, color_or_mat, seg=16, rot_g=(0, 0, 0), bevel_caps=0.006, smooth=True, scale_xz=(1.0, 1.0), shade_top=1.06, shade_bot=0.80, jitter=0.0, rng=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=max(3, int(seg)),
        radius1=float(r_bot),
        radius2=float(r_top),
        depth=float(height),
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
    return _new_obj("Cyl", bm, center_g, rot_g, color_or_mat, shade_top, shade_bot, jitter, rng, smooth)


def add_lathe(profile_ry, center_g, color_or_mat, seg=16, scale_xz=(1.0, 1.0), rot_g=(0, 0, 0), jitter=0.0, rng=None, smooth=True, shade_top=1.06, shade_bot=0.80):
    """Revolves a profile [(y, r), ...] in Godot local space around vertical axis Y."""
    bm = bmesh.new()
    rings = []
    sx, sz = scale_xz
    r_local = rng or random.Random(42)
    for y_val, r_val in profile_ry:
        ring = []
        rr = max(0.0015, float(r_val))
        for i in range(max(3, int(seg))):
            ang = 2.0 * math.pi * (i + 0.5) / seg
            rad = rr * (1.0 + r_local.uniform(-jitter, jitter)) if jitter > 0.0 else rr
            # Blender X = gx, Blender Y = -gz, Blender Z = gy
            v = bm.verts.new((rad * math.cos(ang) * sx, -rad * math.sin(ang) * sz, float(y_val)))
            ring.append(v)
        rings.append(ring)

    bm.faces.new(list(reversed(rings[0])))
    for ri in range(1, len(rings)):
        prev_r = rings[ri - 1]
        curr_r = rings[ri]
        n = len(curr_r)
        for i in range(n):
            ni = (i + 1) % n
            bm.faces.new((prev_r[i], prev_r[ni], curr_r[ni], curr_r[i]))
    bm.faces.new(rings[-1])
    return _new_obj("Lathe", bm, center_g, rot_g, color_or_mat, shade_top, shade_bot, jitter=0.0, rng=rng, smooth=smooth)


def add_sphere(radii_g, center_g, color_or_mat, seg=16, rings=10, rot_g=(0, 0, 0), noise=0.0, seed=0, smooth=True, shade_top=1.06, shade_bot=0.80):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=max(6, int(seg)), v_segments=max(4, int(rings)), radius=1.0)
    rx, ry, rz = radii_g  # Godot X, Y, Z -> Blender X, Z, Y
    r_local = random.Random(seed)
    for v in bm.verts:
        k = 1.0 + (r_local.uniform(-noise, noise) if noise > 0.0 else 0.0)
        v.co.x *= float(rx) * k
        v.co.y *= float(rz) * k
        v.co.z *= float(ry) * k
    return _new_obj("Sphere", bm, center_g, rot_g, color_or_mat, shade_top, shade_bot, 0.0, None, smooth)


def add_tube_path(points_g, radii, color_or_mat, seg=10, cap_ends=True, smooth=True, shade_top=1.06, shade_bot=0.80):
    """Sweeps a closed circular tube along a 3D polyline in Godot space."""
    pts = [g2b(*p) for p in points_g]
    n_pts = len(pts)
    if n_pts < 2:
        raise ValueError("add_tube_path requires at least 2 points")
    if isinstance(radii, (int, float)):
        r_list = [float(radii)] * n_pts
    else:
        r_list = [float(r) for r in radii]
        if len(r_list) != n_pts:
            raise ValueError("radii length must match points_g length")

    bm = bmesh.new()
    rings = []
    prev_normal = None

    for idx, p in enumerate(pts):
        if idx == 0:
            tangent = (pts[1] - pts[0]).normalized()
        elif idx == n_pts - 1:
            tangent = (pts[-1] - pts[-2]).normalized()
        else:
            t1 = (pts[idx] - pts[idx - 1]).normalized()
            t2 = (pts[idx + 1] - pts[idx]).normalized()
            tangent = t1 + t2
            if tangent.length < 1e-6:
                tangent = t1
            else:
                tangent.normalize()

        if prev_normal is None:
            up = Vector((0, 0, 1)) if abs(tangent.z) < 0.92 else Vector((1, 0, 0))
            normal = tangent.cross(up).normalized()
        else:
            normal = prev_normal - tangent * prev_normal.dot(tangent)
            if normal.length < 1e-6:
                up = Vector((0, 0, 1)) if abs(tangent.z) < 0.92 else Vector((1, 0, 0))
                normal = tangent.cross(up).normalized()
            else:
                normal.normalize()
        binormal = tangent.cross(normal).normalized()
        prev_normal = normal

        rad = max(0.001, r_list[idx])
        ring = []
        for s in range(seg):
            ang = 2.0 * math.pi * s / seg
            offset = (normal * math.cos(ang) + binormal * math.sin(ang)) * rad
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    for ri in range(1, len(rings)):
        r0 = rings[ri - 1]
        r1 = rings[ri]
        for s in range(seg):
            ns = (s + 1) % seg
            bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))

    if cap_ends:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])

    return _new_obj("Tube", bm, (0, 0, 0), (0, 0, 0), color_or_mat, shade_top, shade_bot, 0.0, None, smooth)


def add_leaf_3d(root_g, dir_yaw, pitch, length, width, thickness, curl, color_or_mat, seg_len=5, smooth=True):
    """Builds a true closed volumetric 3D cupped leaf blade with midrib crease and finite thickness."""
    bm = bmesh.new()
    top_rows = []
    bot_rows = []

    for i in range(seg_len + 1):
        u = i / seg_len
        # Along local +X (forward), Z (up arch), Y (width)
        fwd = length * u
        arc_z = length * (math.sin(u * math.pi * 0.65) * 0.22 - curl * (u ** 2.0))
        # Tapered lanceolate profile
        half_w = width * 0.5 * math.sin(max(0.04, min(0.98, u * 0.92 + 0.06)) * math.pi) ** 0.72
        if i == seg_len:
            half_w = 0.002
        th = thickness * (1.0 - 0.65 * u)
        cup = half_w * 0.22

        if i == 0:
            # Narrow stem base ring (5 points)
            w0 = max(0.003, width * 0.14)
            t_l = bm.verts.new((0.0, -w0, th * 0.5))
            t_c = bm.verts.new((0.0, 0.0, th * 0.45))
            t_r = bm.verts.new((0.0, w0, th * 0.5))
            b_l = bm.verts.new((0.0, -w0 * 0.85, -th * 0.5))
            b_c = bm.verts.new((0.0, 0.0, -th * 0.55))
            b_r = bm.verts.new((0.0, w0 * 0.85, -th * 0.5))
        else:
            t_l = bm.verts.new((fwd, -half_w, arc_z + cup + th * 0.45))
            t_c = bm.verts.new((fwd, 0.0, arc_z + th * 0.5))
            t_r = bm.verts.new((fwd, half_w, arc_z + cup + th * 0.45))
            b_l = bm.verts.new((fwd, -half_w * 0.94, arc_z + cup - th * 0.45))
            b_c = bm.verts.new((fwd, 0.0, arc_z - th * 0.5))
            b_r = bm.verts.new((fwd, half_w * 0.94, arc_z + cup - th * 0.45))
        top_rows.append((t_l, t_c, t_r))
        bot_rows.append((b_l, b_c, b_r))

    for i in range(seg_len):
        tl0, tc0, tr0 = top_rows[i]
        tl1, tc1, tr1 = top_rows[i + 1]
        bl0, bc0, br0 = bot_rows[i]
        bl1, bc1, br1 = bot_rows[i + 1]
        # Top halves
        bm.faces.new((tl0, tc0, tc1, tl1))
        bm.faces.new((tc0, tr0, tr1, tc1))
        # Bottom halves
        bm.faces.new((bc0, bl0, bl1, bc1))
        bm.faces.new((br0, bc0, bc1, br1))
        # Side edges
        bm.faces.new((bl0, tl0, tl1, bl1))
        bm.faces.new((tr0, br0, br1, tr1))

    # Base cap & tip cap
    tl0, tc0, tr0 = top_rows[0]
    bl0, bc0, br0 = bot_rows[0]
    bm.faces.new((bl0, bc0, tc0, tl0))
    bm.faces.new((bc0, br0, tr0, tc0))

    tl1, tc1, tr1 = top_rows[-1]
    bl1, bc1, br1 = bot_rows[-1]
    bm.faces.new((tl1, tc1, bc1, bl1))
    bm.faces.new((tc1, tr1, br1, bc1))

    # Rotate local +X leaf by pitch (upwards) and yaw (around Godot +Y = Blender +Z)
    rot_m = Euler((0.0, -pitch, dir_yaw), "XYZ").to_matrix()
    for v in bm.verts:
        v.co = rot_m @ v.co

    return _new_obj("Leaf3D", bm, root_g, (0, 0, 0), color_or_mat, 1.10, 0.78, 0.0, None, smooth)


def add_star_3d(center_g, outer_r, inner_r, depth, points, color_or_mat, rot_g=(0, 0, 0), smooth=False):
    """Sculpted double-sided faceted 3D star facing Godot +Z (Blender -Y)."""
    bm = bmesh.new()
    half_d = depth * 0.5
    front_apex = bm.verts.new((0.0, -half_d, 0.0))
    back_apex = bm.verts.new((0.0, half_d, 0.0))
    ring = []
    total = points * 2
    for i in range(total):
        ang = math.pi * 0.5 + 2.0 * math.pi * i / total
        r = outer_r if i % 2 == 0 else inner_r
        ring.append(bm.verts.new((r * math.cos(ang), 0.0, r * math.sin(ang))))
    for i in range(total):
        v0 = ring[i]
        v1 = ring[(i + 1) % total]
        bm.faces.new((front_apex, v0, v1))
        bm.faces.new((back_apex, v1, v0))
    return _new_obj("Star3D", bm, center_g, rot_g, color_or_mat, 1.12, 0.78, 0.0, None, smooth)


def add_gable_prism(center_g, width, depth, height, color_or_mat, rot_g=(0, 0, 0)):
    """Triangular prism with ridge along Godot Z (depth), base centered at center_g.y."""
    bm = bmesh.new()
    hw, hd = width * 0.5, depth * 0.5
    v0 = bm.verts.new((-hw, -hd, 0.0))
    v1 = bm.verts.new((hw, -hd, 0.0))
    v2 = bm.verts.new((hw, hd, 0.0))
    v3 = bm.verts.new((-hw, hd, 0.0))
    v4 = bm.verts.new((0.0, -hd, height))
    v5 = bm.verts.new((0.0, hd, height))
    bm.faces.new((v0, v3, v2, v1))
    bm.faces.new((v0, v1, v4))
    bm.faces.new((v2, v3, v5))
    bm.faces.new((v0, v4, v5, v3))
    bm.faces.new((v1, v2, v5, v4))
    return _new_obj("Gable", bm, center_g, rot_g, color_or_mat, 1.04, 0.84, 0.0, None, False)


def add_shingled_gable_roof(base_center_g, width, depth, ridge_h, overhang=0.22, eave_thick=0.11, roof_hex="C44D36", trim_hex="FAF0CE", wall_hex="F5E5BF", tile_rows=5, tile_cols=10, seed=0):
    """Builds a thick overhanging gable roof with sculpted 3D shingle courses, bargeboards, rafter tails, and ridge cap."""
    cx, cy, cz = base_center_g
    rng = random.Random(seed)
    span_w = width + overhang * 2.0
    span_d = depth + overhang * 2.0
    half_w = span_w * 0.5
    slope_len = math.hypot(half_w, ridge_h)
    slope_ang = math.atan2(ridge_h, half_w)

    # Gable end masonry/stucco infill
    add_gable_prism((cx, cy, cz), width * 0.96, depth * 0.96, ridge_h * 0.97, wall_hex)

    # Thick roof deck slabs + bargeboards + ridge beam
    for side in (-1, 1):
        mid_x = cx + side * half_w * 0.5
        mid_y = cy + ridge_h * 0.5
        roll = -side * slope_ang
        add_box((slope_len + 0.06, eave_thick, span_d), (mid_x, mid_y, cz), roof_hex, rot_g=(0, 0, roll), bevel=0.014)
        # Bargeboard trim on front (+Z) and back (-Z) eaves
        for z_sign in (-1, 1):
            add_box(
                (slope_len + 0.12, eave_thick * 1.15, 0.085),
                (mid_x, mid_y + 0.01, cz + z_sign * (span_d * 0.5 - 0.02)),
                trim_hex,
                rot_g=(0, 0, roll),
                bevel=0.01,
            )
        # Exposed rafter tails along lower eave
        for k in range(max(3, tile_cols // 2 + 1)):
            rz = cz - depth * 0.45 + (depth * 0.90) * (k / max(1, tile_cols // 2))
            add_box(
                (0.24, 0.08, 0.075),
                (cx + side * (width * 0.5 + overhang * 0.55), cy + 0.02, rz),
                "cedar",
                rot_g=(0, 0, roll),
                bevel=0.008,
            )
        # Sculpted 3D overlapping shingle courses
        sh_d = (span_d - 0.12) / max(1, tile_cols)
        for r in range(tile_rows):
            u = (r + 0.48) / tile_rows
            sx = cx + side * half_w * (1.0 - u)
            sy = cy + ridge_h * u + eave_thick * 0.56
            step_len = slope_len / tile_rows * 1.12
            for c in range(tile_cols):
                sz = cz - (span_d - 0.12) * 0.5 + sh_d * (c + 0.5)
                if (r + c) % 2 == 0 or tile_rows <= 4:
                    add_box(
                        (step_len, 0.038, sh_d * 0.92),
                        (sx, sy, sz),
                        roof_hex,
                        rot_g=(0, 0, roll - side * 0.045),
                        bevel=0.007,
                        jitter=0.06,
                        rng=rng,
                    )

    # Ridge cap beam & trim
    add_box((0.20, 0.13, span_d + 0.08), (cx, cy + ridge_h + 0.055, cz), trim_hex, bevel=0.016)
    add_cyl(0.055, 0.055, span_d + 0.12, (cx, cy + ridge_h + 0.11, cz), roof_hex, seg=10, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.008)


def add_recessed_window(center_g, width, height, facing="+Z", frame_hex="FAF0CE", sill_hex="E8D6B5", cols=2, rows=2, shutter_hex=None, flowerbox=False, seed=0):
    """Architectural window with unobstructed TownGlass pane, proud frame, thin mullions, sill, optional shutters and flowerbox."""
    cx, cy, cz = center_g
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Outer backing frame
    add_box((width + 0.14, height + 0.14, 0.08), place(0, 0, 0.0), frame_hex, rot_g=(0, yaw, 0), bevel=0.012)
    # Clean TownGlass pane proud of backing frame (+0.04m)
    add_box((width, height, 0.032), place(0, 0, 0.042), "TownGlass", rot_g=(0, yaw, 0), bevel=0.004)
    # Thin mullions proud of glass by only 0.016m (unobstructed glass readability)
    for c in range(1, cols):
        mx = -width * 0.5 + width * (c / cols)
        add_box((0.034, height, 0.026), place(mx, 0, 0.056), frame_hex, rot_g=(0, yaw, 0), bevel=0.005)
    for r in range(1, rows):
        my = -height * 0.5 + height * (r / rows)
        add_box((width, 0.034, 0.026), place(0, my, 0.056), frame_hex, rot_g=(0, yaw, 0), bevel=0.005)
    # Beveled sill & lintel
    add_box((width + 0.22, 0.075, 0.16), place(0, -height * 0.5 - 0.06, 0.03), sill_hex, rot_g=(0, yaw, 0), bevel=0.012)
    add_box((width + 0.18, 0.065, 0.12), place(0, height * 0.5 + 0.06, 0.02), frame_hex, rot_g=(0, yaw, 0), bevel=0.01)

    if shutter_hex:
        sw = max(0.16, width * 0.30)
        for s in (-1, 1):
            sx = s * (width * 0.5 + 0.09 + sw * 0.5)
            add_box((sw, height, 0.055), place(sx, 0, 0.025), shutter_hex, rot_g=(0, yaw, 0), bevel=0.008)
            for l_i in range(3):
                ly = (l_i - 1) * (height * 0.28)
                add_box((sw * 0.78, 0.032, 0.07), place(sx, ly, 0.03), "cedar", rot_g=(0, yaw, 0), bevel=0.004)

    if flowerbox:
        fw = width + 0.08
        add_box((fw, 0.16, 0.20), place(0, -height * 0.5 - 0.02, 0.14), "oak", rot_g=(0, yaw, 0), bevel=0.012)
        add_box((fw * 0.92, 0.04, 0.16), place(0, -height * 0.5 + 0.05, 0.14), "soil_dry_dark", rot_g=(0, yaw, 0), bevel=0.004)
        n_fl = max(3, int(fw / 0.20))
        rng = random.Random(seed)
        for fi in range(n_fl):
            fx = -fw * 0.36 + (fw * 0.72) * (fi / max(1, n_fl - 1))
            add_sphere((0.10, 0.09, 0.09), place(fx, -height * 0.5 + 0.10, 0.14), "sage", seg=10, rings=6, noise=0.12, seed=seed + fi)
            petal = ["F27664", "FFDA73", "FA8CA8"][fi % 3]
            add_sphere((0.042, 0.042, 0.042), place(fx + rng.uniform(-0.02, 0.02), -height * 0.5 + 0.17, 0.16), petal, seg=8, rings=5)


def add_door_entrance(center_g, width=0.82, height=1.36, facing="+Z", door_hex="286373", frame_hex="FAF0CE", add_lamps=True):
    """Recessed arched/framed doorway with upper TownGlass window, brass handle, stone step, and optional wall lanterns."""
    cx, cy, cz = center_g
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    add_box((width + 0.18, height + 0.12, 0.14), place(0, height * 0.5, 0.0), frame_hex, rot_g=(0, yaw, 0), bevel=0.014)
    add_box((width, height, 0.08), place(0, height * 0.5 - 0.02, 0.045), door_hex, rot_g=(0, yaw, 0), bevel=0.01)
    # Upper door glass window
    add_box((width * 0.62, height * 0.32, 0.03), place(0, height * 0.68, 0.088), "TownGlass", rot_g=(0, yaw, 0), bevel=0.004)
    add_box((0.032, height * 0.32, 0.024), place(0, height * 0.68, 0.10), frame_hex, rot_g=(0, yaw, 0), bevel=0.004)
    # Lower panel recess & brass knob
    add_box((width * 0.66, height * 0.28, 0.025), place(0, height * 0.25, 0.085), frame_hex, rot_g=(0, yaw, 0), bevel=0.005)
    add_sphere((0.038, 0.038, 0.038), place(width * 0.30, height * 0.44, 0.115), "StarBrass", seg=10, rings=6)
    # Stone stoop step
    add_box((width + 0.38, 0.13, 0.42), place(0, 0.065, 0.16), "stone", rot_g=(0, yaw, 0), bevel=0.018)

    if add_lamps:
        for s in (-1, 1):
            add_lantern_fixture(place(s * (width * 0.5 + 0.18), height * 0.88, 0.11), scale=0.85, hanging=False)


def add_lantern_fixture(center_g, scale=1.0, hanging=False):
    """Volumetric wrought-iron/brass cage lantern with glowing Lantern core."""
    cx, cy, cz = center_g
    s = float(scale)
    if hanging:
        add_cyl(0.014 * s, 0.014 * s, 0.18 * s, (cx, cy + 0.22 * s, cz), "WroughtIron", seg=8)
    add_cyl(0.11 * s, 0.03 * s, 0.08 * s, (cx, cy + 0.11 * s, cz), "WroughtIron", seg=6)
    add_cyl(0.075 * s, 0.085 * s, 0.17 * s, (cx, cy, cz), "Lantern", seg=6)
    add_cyl(0.095 * s, 0.095 * s, 0.035 * s, (cx, cy - 0.095 * s, cz), "StarBrass", seg=6)
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        add_box((0.016 * s, 0.17 * s, 0.016 * s), (cx + math.cos(ang) * 0.082 * s, cy, cz + math.sin(ang) * 0.082 * s), "WroughtIron", bevel=0.003)


def add_barrel(base_g, scale=1.0, hay=False, open_top=False):
    """Bulged wooden stave barrel with copper/iron hoops (or bound hay cylinder)."""
    bx, by, bz = base_g
    s = float(scale)
    if hay:
        add_lathe(
            [(0.0, 0.27 * s), (0.34 * s, 0.32 * s), (0.68 * s, 0.27 * s)],
            (bx, by, bz),
            "wheat_gold",
            seg=14,
            jitter=0.04,
            smooth=True,
        )
        for hk in (0.14, 0.54):
            add_cyl(0.315 * s, 0.315 * s, 0.045 * s, (bx, by + hk * s, bz), "F2DF99", seg=14, bevel_caps=0.005)
    else:
        add_lathe(
            [(0.0, 0.26 * s), (0.18 * s, 0.31 * s), (0.38 * s, 0.33 * s), (0.58 * s, 0.31 * s), (0.72 * s, 0.27 * s)],
            (bx, by, bz),
            "oak",
            seg=14,
            smooth=True,
        )
        for hk in (0.12, 0.36, 0.60):
            r_h = 0.295 * s if hk != 0.36 else 0.335 * s
            add_cyl(r_h, r_h, 0.042 * s, (bx, by + hk * s, bz), "WroughtIron", seg=14, bevel_caps=0.004)
        if not open_top:
            add_cyl(0.255 * s, 0.255 * s, 0.03 * s, (bx, by + 0.715 * s, bz), "cedar", seg=14, bevel_caps=0.005)


def add_flower_clump(base_g, radius=0.35, tone=0, seed=0):
    """3D cupped foliage + 3D multi-petal flowers."""
    bx, by, bz = base_g
    rng = random.Random(seed)
    petals_pal = [
        ["FFAD2B", "FFF1C8", "F17660"],
        ["F37D9A", "B88AD9", "FFDAD8"],
    ][tone % 2]
    for i in range(6):
        ang = i * math.pi / 3.0 + rng.uniform(-0.2, 0.2)
        dx, dz = math.cos(ang) * radius * 0.48, math.sin(ang) * radius * 0.48
        add_leaf_3d(
            (bx + dx * 0.25, by + 0.02, bz + dz * 0.25),
            ang,
            0.35,
            radius * 0.65,
            radius * 0.38,
            0.022,
            0.20,
            ["3A834B", "5B973B", "659C4D"][i % 3],
            seg_len=3,
        )
        fx = bx + dx * 1.15 + rng.uniform(-0.04, 0.04)
        fz = bz + dz * 1.15 + rng.uniform(-0.04, 0.04)
        fy = by + radius * 0.42
        add_tube_path([(bx + dx * 0.5, by + 0.02, bz + dz * 0.5), (fx, fy, fz)], 0.012, "sage", seg=5)
        p_col = petals_pal[i % 3]
        for p_i in range(5):
            pa = p_i * 2.0 * math.pi / 5.0
            add_sphere((0.038 * radius / 0.35, 0.018 * radius / 0.35, 0.030 * radius / 0.35), (fx + math.cos(pa) * 0.035, fy, fz + math.sin(pa) * 0.035), p_col, seg=6, rings=4)
        add_sphere((0.024, 0.022, 0.024), (fx, fy + 0.01, fz), "wheat_gold", seg=6, rings=4)


def add_tree_broadleaf(base_g, scale=1.0, palette_idx=0, seed=0):
    """Volumetric stylized Q-version broadleaf tree with tapered trunk, branches & layered foliage puffs."""
    bx, by, bz = base_g
    s = float(scale)
    pal = TREE_PALETTES[palette_idx % len(TREE_PALETTES)]
    rng = random.Random(seed)
    # Tapered organic trunk
    add_lathe(
        [(0.0, 0.19 * s), (0.35 * s, 0.12 * s), (1.05 * s, 0.095 * s), (1.65 * s, 0.065 * s)],
        (bx, by, bz),
        "bark",
        seg=8,
        jitter=0.06,
        rng=rng,
    )
    # Root flare & 2 side limbs
    for side in (-1, 1):
        add_tube_path(
            [(bx, by + 0.88 * s, bz), (bx + side * 0.48 * s, by + 1.44 * s, bz + side * 0.12 * s)],
            [0.085 * s, 0.052 * s],
            "bark",
            seg=6,
        )
    # Canopy puffs (multi-layered 3D spheres with gentle organic wobble)
    puffs = [
        (0.0, 1.72, -0.14, 0.88, pal[0]),
        (-0.56, 1.58, 0.05, 0.56, pal[1]),
        (0.54, 1.80, 0.02, 0.60, pal[2]),
        (-0.22, 2.15, 0.04, 0.72, pal[2]),
        (0.14, 1.72, 0.48, 0.48, pal[1]),
        (0.06, 2.38, 0.08, 0.50, pal[3]),
    ]
    for i, (dx, dy, dz, r, col) in enumerate(puffs):
        add_sphere((r * s, r * 0.86 * s, r * 0.94 * s), (bx + dx * s, by + dy * s, bz + dz * s), col, seg=12, rings=8, noise=0.08, seed=seed + i * 7)


def add_tree_conifer(base_g, height=4.4, seed=0):
    """Layered pine/conifer with tapered trunk and 4 sculpted overlapping tiers."""
    bx, by, bz = base_g
    h = float(height)
    rng = random.Random(seed)
    add_cyl(0.065 * h, 0.025 * h, h * 0.55, (bx, by + h * 0.275, bz), "bark", seg=7, bevel_caps=0.0)
    tiers = ["245547", "31694D", "478657", "63994F"]
    for k, col in enumerate(tiers):
        w = h * (0.245 - k * 0.032)
        tier_y = by + h * (0.20 + k * 0.145)
        add_lathe(
            [(0.0, w * 0.82), (0.045 * h, w), (0.22 * h, w * 0.54), (0.40 * h, 0.022)],
            (bx, tier_y, bz),
            col,
            seg=9,
            jitter=0.07,
            rng=rng,
        )


def finalize_and_export(model_name, glb_path, blend_path=None):
    """Joins all mesh parts into one clean mesh at origin (0,0,0), applies transforms, saves .blend & exports .glb."""
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    if blend_path:
        os.makedirs(os.path.dirname(blend_path), exist_ok=True)

    # Remove non-mesh objects if any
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

    # Apply transforms cleanly while keeping object origin at (0, 0, 0)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    active.location = (0.0, 0.0, 0.0)
    active.rotation_euler = (0.0, 0.0, 0.0)
    active.scale = (1.0, 1.0, 1.0)

    # Verify outward normals once more on joined mesh? Avoid flipping intentional concave/double-sided caps;
    # individual parts already had recalc_face_normals.

    if blend_path:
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
    print(f"[EXPORTED] {model_name:18s} tris={tris:6d} mats={mats} -> {glb_path}")
    return tris, mats

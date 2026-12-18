"""Group Z3 (M3) Original 3D Models for Starhaven (星穗镇 0.23.0):
  1. plaza_fountain.glb  - 喷泉钟楼广场   (9x9 grid, max 4.34 x 5.60 x 4.34 m)
  2. boulevard_tile.glb  - 林荫路路面块   (1x1 grid, 0.500 +/-0.002 x <=0.075 x 0.500 +/-0.002 m, <=120 tris)
  3. boulevard_verge.glb - 林荫路边带     (max 0.46 x 1.50 x 0.46 m, <=700 tris)
  4. upgrade_window.glb  - 二级窗台花箱   (max 0.90 x 0.46 x 0.28 m, <=700 tris)
  5. upgrade_lamp.glb    - 三级檐灯       (max 0.36 x 0.58 x 0.32 m, <=700 tris)

Reuses shared coordinate & material helpers from 模型交付/common/valley_kit.py.
Coordinate convention:
  Godot (Y up, +Z front, +X right) <-> Blender (Z up, -Y front, +X right)
  Origin at bottom-center (0, 0, 0), identity root transform.
  Zero third-party assets, zero external textures, zero cameras/lights/animations.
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

OUT_DIR = os.path.join(ROOT, "模型交付", "Z3")
SRC_DIR = os.path.join(OUT_DIR, "source")

# Unified Starhaven architectural palette (wood, brass, soft green/teal, terracotta, warm stone)
PAL = {
    "cream_wall": "FAF0D7",
    "cream_trim": "FFF7E4",
    "ivory_dial": "FDF6E3",
    "stone_light": "DDD3BF",
    "stone_warm": "CFC4AD",
    "stone_mid": "B4A995",
    "stone_dark": "8B8273",
    "pave_sand": "DCCAA4",     # Matches existing tile0..3 sandstone mortar seam
    "pave_edge": "D9CEB8",     # Warm limestone boulevard curb trim
    "pave_slate": "9BA8A3",    # Refined cool sage-slate carriageway stone
    "pave_slate_dk": "879691", # Subtle dressed slate contrast
    "pave_diamond": "E2D7BF",  # Warm center inlay stone
    "pave_terra": "C66D54",    # Subtle warm terracotta keystone accent
    "terra_roof": "C6533B",
    "terra_light": "DA6D4F",
    "terra_dark": "9D3D2B",
    "teal_roof": "3A8B8B",
    "teal_soft": "52A29E",
    "teal_dark": "286B70",
    "sage_paint": "5D9464",
    "sage_soft": "76AA78",
    "honey_wood": "D89D58",
    "oak": "B77742",
    "cedar": "884C30",
    "bark": "5E3B2B",
    "leaf_dark": "346F4E",
    "leaf_mid": "4E8F53",
    "leaf_bright": "77AF54",
    "leaf_sun": "9BC566",
    "soil": "5E3B24",
    "flw_coral": "EB6E5B",
    "flw_gold": "F7CA48",
    "flw_rose": "F48AA6",
    "flw_cream": "FFF8E7",
    "water_deep": "2A7E94",
}


def col(name):
    return PAL.get(name, vk.PALETTE.get(name, name))


# ---------------------------------------------------------------------------
# Crisp Low-Poly Helpers
# ---------------------------------------------------------------------------

def box(size_g, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.0, bevel_seg=1,
        smooth=False, shade_top=1.06, shade_bot=0.82, jitter=0.0, rng=None):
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


def add_chamfered_slab(center_xz, y0, y1, w, d, chamfer, color_or_mat, smooth=False):
    """Solid octagonal/chamfered rectangular plinth slab in Godot space."""
    cx, cz = center_xz
    hw, hd = w * 0.5, d * 0.5
    c = min(chamfer, hw * 0.45, hd * 0.45)
    pts_2d = [
        (cx - hw + c, cz - hd),
        (cx + hw - c, cz - hd),
        (cx + hw, cz - hd + c),
        (cx + hw, cz + hd - c),
        (cx + hw - c, cz + hd),
        (cx - hw + c, cz + hd),
        (cx - hw, cz + hd - c),
        (cx - hw, cz - hd + c),
    ]
    bm = bmesh.new()
    bot = [bm.verts.new(vk.g2b(px, y0, pz)) for px, pz in pts_2d]
    top = [bm.verts.new(vk.g2b(px, y1, pz)) for px, pz in pts_2d]
    bm.faces.new(list(reversed(bot)))
    bm.faces.new(top)
    n = len(pts_2d)
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((bot[i], bot[ni], top[ni], top[i]))
    return vk._new_obj("ChamferSlab", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.06, shade_bot=0.80, smooth=smooth)


def add_hollow_ring(center_xz, y0, y1, r_outer, r_inner, segs, color_or_mat, smooth=True, phase=0.0):
    """Closed solid circular/octagonal fountain basin curb wall with real thickness."""
    cx, cz = center_xz
    bm = bmesh.new()
    ob, ot, ib, it = [], [], [], []
    for i in range(segs):
        a = phase + 2.0 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        ob.append(bm.verts.new(vk.g2b(cx + ca * r_outer, y0, cz + sa * r_outer)))
        ot.append(bm.verts.new(vk.g2b(cx + ca * r_outer, y1, cz + sa * r_outer)))
        ib.append(bm.verts.new(vk.g2b(cx + ca * r_inner, y0, cz + sa * r_inner)))
        it.append(bm.verts.new(vk.g2b(cx + ca * r_inner, y1, cz + sa * r_inner)))
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((ob[i], ob[ni], ot[ni], ot[i]))
        bm.faces.new((ib[ni], ib[i], it[i], it[ni]))
        bm.faces.new((ot[i], ot[ni], it[ni], it[i]))
        bm.faces.new((ib[i], ib[ni], ob[ni], ob[i]))
    return vk._new_obj("RingWall", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.07, shade_bot=0.80, smooth=smooth)


def add_frustum(center_xz, y0, y1, bot_w, bot_d, top_w, top_d, color_or_mat):
    cx, cz = center_xz
    bw, bd = bot_w * 0.5, bot_d * 0.5
    tw, td = top_w * 0.5, top_d * 0.5
    bm = bmesh.new()
    b0 = bm.verts.new(vk.g2b(cx - bw, y0, cz - bd))
    b1 = bm.verts.new(vk.g2b(cx + bw, y0, cz - bd))
    b2 = bm.verts.new(vk.g2b(cx + bw, y0, cz + bd))
    b3 = bm.verts.new(vk.g2b(cx - bw, y0, cz + bd))
    t0 = bm.verts.new(vk.g2b(cx - tw, y1, cz - td))
    t1 = bm.verts.new(vk.g2b(cx + tw, y1, cz - td))
    t2 = bm.verts.new(vk.g2b(cx + tw, y1, cz + td))
    t3 = bm.verts.new(vk.g2b(cx - tw, y1, cz + td))
    bm.faces.new((b0, b1, b2, b3))
    bm.faces.new((t3, t2, t1, t0))
    bm.faces.new((b0, t0, t1, b1))
    bm.faces.new((b1, t1, t2, b2))
    bm.faces.new((b2, t2, t3, b3))
    bm.faces.new((b3, t3, t0, b0))
    return vk._new_obj("Frustum", bm, (0, 0, 0), (0, 0, 0), col(color_or_mat),
                       shade_top=1.08, shade_bot=0.78, smooth=False)


def add_wedge_leaf(root_g, yaw, pitch, length, width, thickness, color_or_mat):
    """Ultra-crisp 8-tri 3D faceted trailing leaf blade (low-poly budget friendly)."""
    bm = bmesh.new()
    hw = width * 0.5
    ht = thickness * 0.5
    v_base = bm.verts.new((0.0, 0.0, 0.0))
    v_ml_t = bm.verts.new((length * 0.45, -hw, ht))
    v_mr_t = bm.verts.new((length * 0.45, hw, ht))
    v_mc_b = bm.verts.new((length * 0.45, 0.0, -ht))
    v_tip = bm.verts.new((length, 0.0, -length * 0.14))
    bm.faces.new((v_base, v_ml_t, v_mr_t))
    bm.faces.new((v_ml_t, v_tip, v_mr_t))
    bm.faces.new((v_base, v_mr_t, v_mc_b))
    bm.faces.new((v_base, v_mc_b, v_ml_t))
    bm.faces.new((v_mc_b, v_mr_t, v_tip))
    bm.faces.new((v_mc_b, v_tip, v_ml_t))
    rot_m = Euler((0.0, -pitch, yaw), "XYZ").to_matrix()
    for v in bm.verts:
        v.co = rot_m @ v.co
    bm.normal_update()
    return vk._new_obj("WedgeLeaf", bm, root_g, (0, 0, 0), col(color_or_mat),
                       shade_top=1.10, shade_bot=0.78, smooth=False)


def add_mini_lantern(center_g, scale=1.0, hanging=False):
    """Budget-friendly wrought-iron & StarBrass lantern with glowing Lantern core."""
    cx, cy, cz = center_g
    s = float(scale)
    if hanging:
        cyl(0.014 * s, 0.014 * s, 0.14 * s, (cx, cy + 0.18 * s, cz), "WroughtIron", seg=6)
    cyl(0.088 * s, 0.095 * s, 0.032 * s, (cx, cy - 0.095 * s, cz), "StarBrass", seg=6)
    cyl(0.068 * s, 0.078 * s, 0.16 * s, (cx, cy, cz), "Lantern", seg=6)
    cyl(0.115 * s, 0.028 * s, 0.082 * s, (cx, cy + 0.115 * s, cz), "WroughtIron", seg=6)
    cyl(0.022 * s, 0.008 * s, 0.04 * s, (cx, cy + 0.168 * s, cz), "StarBrass", seg=6)
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        box((0.015 * s, 0.16 * s, 0.015 * s),
            (cx + math.cos(ang) * 0.078 * s, cy, cz + math.sin(ang) * 0.078 * s),
            "WroughtIron")


def finalize_with_pivots(model_name, glb_path, blend_path, pivots=None):
    """Joins all mesh parts into one identity-root mesh, optionally attaches named Empty
    pivot children (for non-animated runtime rotation axes like clock hands), and exports GLB 2.0.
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

    pivot_objs = []
    if pivots:
        for pname, pos_g, rot_g in pivots:
            emp = bpy.data.objects.new(pname, None)
            emp.empty_display_type = "ARROWS"
            emp.empty_display_size = 0.25
            bpy.context.collection.objects.link(emp)
            emp.parent = active
            emp.location = vk.g2b(*pos_g)
            emp.rotation_euler = vk.g2b_rot(rot_g)
            emp.scale = (1.0, 1.0, 1.0)
            pivot_objs.append(emp)

    if blend_path:
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    bpy.ops.object.select_all(action="DESELECT")
    active.select_set(True)
    for emp in pivot_objs:
        emp.select_set(True)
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
    print(f"[EXPORTED] {model_name:18s} tris={tris:6d} pivots={len(pivot_objs)} mats={mats} -> {glb_path}")
    return tris, mats


# ===========================================================================
# 1. plaza_fountain.glb — 喷泉钟楼广场 (9x9 grid, max 4.34 x 5.60 x 4.34 m)
# ===========================================================================

def _add_clock_dial(center_g, facing, radius=0.43):
    """Sculpted 3D Starhaven clock face with StarBrass bezel, teal ring, ivory dial,
    12 solid 3D tick markers, and center StarBrass hub (no baked hands).
    """
    cx, cy, cz = center_g
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Outer brass bezel cylinder (aligned along local +Z)
    cyl(radius, radius, 0.056, place(0, 0, 0.010), "StarBrass", seg=14,
        rot_g=(math.pi * 0.5, yaw, 0), smooth=True)
    # Soft teal inner bezel ring
    cyl(radius * 0.89, radius * 0.89, 0.022, place(0, 0, 0.036), "teal_roof", seg=14,
        rot_g=(math.pi * 0.5, yaw, 0), smooth=True)
    # Crisp ivory clock face disk (proud of teal ring, zero coplanarity)
    cyl(radius * 0.78, radius * 0.78, 0.018, place(0, 0, 0.044), "ivory_dial", seg=14,
        rot_g=(math.pi * 0.5, yaw, 0), smooth=True)

    # 12 sculpted 3D solid hour tick markers
    for h in range(12):
        ang = math.pi * 0.5 - h * (2.0 * math.pi / 12.0)
        is_cardinal = (h % 3 == 0)
        r_mid = radius * (0.61 if is_cardinal else 0.65)
        tx = math.cos(ang) * r_mid
        ty = math.sin(ang) * r_mid
        tw = 0.040 if is_cardinal else 0.022
        tl = 0.105 if is_cardinal else 0.060
        t_col = "StarBrass" if is_cardinal else "WroughtIron"
        # Roll in clock plane: rotate around local +Z
        roll_rad = ang - math.pi * 0.5
        # Build oriented marker cleanly in local XY then rotate by yaw around Y
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co.x *= tw
            v.co.y *= 0.020  # Blender Y -> Godot -Z (depth)
            v.co.z *= tl     # Blender Z -> Godot Y (radial length)
        m_roll = Euler((0.0, -roll_rad, 0.0), "XYZ").to_matrix()
        m_yaw = Euler((0.0, 0.0, yaw), "XYZ").to_matrix()
        for v in bm.verts:
            v.co = m_yaw @ (m_roll @ v.co)
        bm.normal_update()
        vk._new_obj("Tick", bm, place(tx, ty, 0.058), (0, 0, 0), col(t_col),
                    shade_top=1.08, shade_bot=0.82, smooth=False)

    # Central brass boss hub (for runtime hands mount)
    cyl(0.046, 0.038, 0.036, place(0, 0, 0.060), "StarBrass", seg=10,
        rot_g=(math.pi * 0.5, yaw, 0), smooth=True)


def _add_lancet_window(center_g, w, h, facing, frame_col="cream_trim"):
    """Crisp arched-top TownGlass tower window with thin brass/cream mullion."""
    cx, cy, cz = center_g
    yaw = {"+Z": 0.0, "-Z": math.pi, "+X": math.pi * 0.5, "-X": -math.pi * 0.5}[facing]
    rot_y = Matrix.Rotation(yaw, 3, "Y")

    def place(lx, ly, lz):
        v = rot_y @ Vector((lx, ly, lz))
        return (cx + v.x, cy + v.y, cz + v.z)

    # Outer stone/cream surround
    box((w + 0.11, h + 0.10, 0.05), place(0, 0, 0.005), frame_col, rot_g=(0, yaw, 0))
    # TownGlass pane proud of surround
    box((w, h, 0.026), place(0, 0, 0.028), "TownGlass", rot_g=(0, yaw, 0))
    # Arch top cap
    cyl(w * 0.5 + 0.045, w * 0.5 + 0.045, 0.05, place(0, h * 0.5, 0.005), frame_col,
        seg=10, rot_g=(math.pi * 0.5, yaw, 0), smooth=True)
    cyl(w * 0.48, w * 0.48, 0.028, place(0, h * 0.5, 0.028), "TownGlass",
        seg=10, rot_g=(math.pi * 0.5, yaw, 0), smooth=True)
    # Cross mullions
    box((0.024, h + w * 0.45, 0.022), place(0, w * 0.22, 0.038), frame_col, rot_g=(0, yaw, 0))
    box((w, 0.024, 0.022), place(0, 0.06, 0.038), frame_col, rot_g=(0, yaw, 0))
    # Sill
    box((w + 0.18, 0.055, 0.11), place(0, -h * 0.5 - 0.045, 0.03), "stone_light", rot_g=(0, yaw, 0))


def build_plaza_fountain():
    vk.clear_scene()

    # ------------------------------------------------------------------
    # 1. STONE PLAZA TERRACE (石台, 4.20 x 4.20 m, chamfered corners)
    # ------------------------------------------------------------------
    # Lower flush stone apron base (Y = 0.000 .. 0.024 m) covering full plaza + clear +Z entry
    add_chamfered_slab((0.0, 0.0), 0.000, 0.024, 4.20, 4.20, 0.42, "stone_mid")
    # Main raised stone plaza terrace split cleanly around +Z open entrance apron
    # Back + central main deck (Z = -2.02 .. +1.56, Y = 0.024 .. 0.130)
    add_chamfered_slab((0.0, -0.22), 0.024, 0.130, 4.04, 3.58, 0.36, "stone_light")
    # Front-left and front-right terrace wings flanking the +Z entrance (X in [-1.98..-0.64] and [+0.64..+1.98])
    for sx in (-1, 1):
        box((1.34, 0.106, 0.58), (sx * 1.31, 0.077, 1.72), "stone_light")
        box((1.24, 0.020, 0.46), (sx * 1.31, 0.138, 1.72), "pave_edge")

    # Flush entrance welcome walkway apron at +Z middle (X in [-0.62, +0.62], Z in [+1.48, +2.08])
    # Kept completely flat & low (Y <= 0.028 m) at outer edge, stepping gently to plaza at Z=+1.56
    box((1.22, 0.022, 0.62), (0.0, 0.011, 1.78), "pave_edge")
    # Low graceful welcome transition step at Z = +1.55 (outside entrance outer apron)
    box((1.24, 0.062, 0.18), (0.0, 0.045, 1.54), "stone_warm")

    # Decorative radial stone paving inlays on plaza deck (distinct Y=0.138, zero coplanarity)
    box((3.56, 0.014, 3.16), (0.0, 0.134, -0.20), "stone_warm")
    # Four warm radial stone runner strips leading toward the fountain
    box((0.76, 0.016, 2.74), (0.0, 0.138, 0.06), "pave_edge")
    box((3.24, 0.016, 0.70), (0.0, 0.138, 0.50), "pave_edge")
    # Subtle slate-teal accent border trim around fountain forecourt (stays cleanly behind Z=+1.62)
    add_hollow_ring((0.0, 0.50), 0.132, 0.146, 1.12, 1.00, 16, "pave_slate", smooth=False)

    # ------------------------------------------------------------------
    # 2. LOW PERIMETER BALUSTRADE & CORNER PLANTERS (矮栏与绿意花坛)
    # ------------------------------------------------------------------
    # Perimeter stone coping piers + low railings (Y = 0.13 .. 0.54 m), open at +Z middle (|X| < 0.68)
    pier_positions = [
        (-0.72, 1.94), (+0.72, 1.94),  # Front entrance gate piers (with lamps!)
        (-1.90, 1.88), (+1.90, 1.88),  # Front outer corners
        (-1.94, 0.56), (+1.94, 0.56),  # Mid-side piers
        (-1.94, -0.78), (+1.94, -0.78),
        (-1.86, -1.86), (+1.86, -1.86), # Rear corners (with lamps!)
        (-0.68, -1.94), (+0.68, -1.94), # Rear mid piers
    ]
    for px, pz in pier_positions:
        box((0.22, 0.44, 0.22), (px, 0.34, pz), "stone_light")
        box((0.27, 0.06, 0.27), (px, 0.58, pz), "cream_trim")
        # Small brass cap finial on non-lamp piers
        is_lamp_pier = (abs(px) < 0.80 and pz > 1.8) or (abs(px) > 1.7 and pz < -1.7)
        if not is_lamp_pier:
            sphere((0.055, 0.065, 0.055), (px, 0.65, pz), "StarBrass", seg=6, rings=3)

    # 4 Plaza Warm Lanterns on the entrance gate piers & rear corner piers
    for lx, lz in [(-0.72, 1.94), (+0.72, 1.94), (-1.86, -1.86), (+1.86, -1.86)]:
        cyl(0.032, 0.024, 0.34, (lx, 0.76, lz), "WroughtIron", seg=6)
        add_mini_lantern((lx, 1.00, lz), scale=0.92, hanging=False)

    # Low stone dwarf walls + wrought-iron top rail segments between piers
    def rail_span(p0, p1):
        x0, z0 = p0
        x1, z1 = p1
        dx, dz = x1 - x0, z1 - z0
        dist = math.hypot(dx, dz)
        if dist < 0.22:
            return
        mx, mz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
        yaw = math.atan2(dx, dz)  # align local +Z along span
        length = dist - 0.16
        # Low stone sill & top rail
        box((0.12, 0.12, length), (mx, 0.19, mz), "stone_mid", rot_g=(0, yaw, 0))
        box((0.14, 0.06, length), (mx, 0.50, mz), "cream_trim", rot_g=(0, yaw, 0))
        # Subtle balusters
        n_bal = max(2, int(length / 0.26))
        for k in range(n_bal):
            u = (k + 0.5) / n_bal
            bx = x0 + dx * (0.12 + 0.76 * u)
            bz = z0 + dz * (0.12 + 0.76 * u)
            box((0.05, 0.24, 0.05), (bx, 0.36, bz), "stone_light")

    # Front left & right flanks (leaving X in [-0.72, +0.72] wide open!)
    rail_span((-1.90, 1.88), (-0.72, 1.94))
    rail_span((+0.72, 1.94), (+1.90, 1.88))
    # Left & right sides
    for sx in (-1, 1):
        rail_span((sx * 1.90, 1.88), (sx * 1.94, 0.56))
        rail_span((sx * 1.94, 0.56), (sx * 1.94, -0.78))
        rail_span((sx * 1.94, -0.78), (sx * 1.86, -1.86))
    # Rear balustrade
    rail_span((-1.86, -1.86), (-0.68, -1.94))
    rail_span((-0.68, -1.94), (+0.68, -1.94))
    rail_span((+0.68, -1.94), (+1.86, -1.86))

    # 4 Lush Greenery Corner Planter Beds inside the plaza corners
    corner_beds = [
        (-1.52, +1.50, 10),
        (+1.52, +1.50, 20),
        (-1.52, -1.50, 30),
        (+1.52, -1.50, 40),
    ]
    for bx, bz, sd in corner_beds:
        box((0.54, 0.16, 0.54), (bx, 0.20, bz), "terra_roof")
        box((0.46, 0.04, 0.46), (bx, 0.27, bz), "soil")
        sphere((0.20, 0.17, 0.20), (bx, 0.37, bz), "leaf_dark", seg=6, rings=4, noise=0.08, seed=sd)
        sphere((0.15, 0.14, 0.15), (bx + 0.07, 0.43, bz - 0.05), "leaf_mid", seg=6, rings=4, noise=0.08, seed=sd + 1)
        sphere((0.12, 0.11, 0.12), (bx - 0.08, 0.41, bz + 0.06), "leaf_bright", seg=6, rings=3, noise=0.07, seed=sd + 2)
        for fi, (dx, dy, dz, fc) in enumerate([
            (-0.07, 0.51, 0.05, "flw_cream"),
            (0.08, 0.52, -0.04, "flw_gold"),
            (0.01, 0.54, 0.07, "flw_coral"),
        ]):
            sphere((0.038, 0.034, 0.038), (bx + dx, dy, bz + dz), fc, seg=5, rings=3)

    # Two charming wooden plaza benches flanking the fountain (left & right)
    for sx in (-1, 1):
        bx = sx * 1.48
        bz = 0.50
        yaw = -sx * math.pi * 0.5  # Face inward toward the fountain
        box((0.80, 0.055, 0.26), (bx, 0.36, bz), "honey_wood", rot_g=(0, yaw, 0))
        box((0.80, 0.18, 0.045), (bx + sx * 0.11, 0.49, bz), "oak", rot_g=(0, yaw, 0))
        for dz in (-0.28, 0.28):
            box((0.24, 0.22, 0.05), (bx, 0.24, bz + dz), "WroughtIron")

    # ------------------------------------------------------------------
    # 3. TIERED SHALLOW FOUNTAIN BASIN (浅池，水面与池沿严格错开高度)
    # ------------------------------------------------------------------
    fcx, fcz = 0.0, 0.50
    # Outer stepped stone footing (Y = 0.13 .. 0.24 m)
    cyl(1.06, 1.03, 0.11, (fcx, 0.185, fcz), "stone_mid", seg=12, smooth=False)
    # Recessed pool floor (Y = 0.24 m, deep teal-slate tile)
    cyl(0.86, 0.86, 0.03, (fcx, 0.245, fcz), "water_deep", seg=12, smooth=False)
    # Hollow octagonal/12-sided stone basin curb wall (Y = 0.22 .. 0.52 m, rim top = 0.52 m)
    add_hollow_ring((fcx, fcz), 0.22, 0.52, 0.98, 0.82, 12, "stone_light", smooth=False)
    # Beveled cream-stone coping cap ring on basin rim (Y = 0.52 .. 0.56 m, rim top = 0.56 m)
    add_hollow_ring((fcx, fcz), 0.52, 0.56, 1.02, 0.80, 12, "cream_trim", smooth=False)

    # Lower Pool Water Surface (WellWater) at Y = 0.43 m — clearly 0.13 m BELOW rim (0.56 m) and 0.17 m ABOVE floor (0.26 m)!
    cyl(0.83, 0.83, 0.020, (fcx, 0.420, fcz), "WellWater", seg=12, smooth=True)
    # Subtle concentric bright water ripple ring (Y = 0.436 m, non-coplanar)
    add_hollow_ring((fcx, fcz), 0.431, 0.438, 0.52, 0.45, 12, "cream_trim", smooth=True)

    # Central Sculpted Tiered Fountain Pedestal & Bowl
    vk.add_lathe(
        [(0.24, 0.30), (0.34, 0.22), (0.56, 0.14), (0.76, 0.15), (0.84, 0.24)],
        (fcx, 0.0, fcz), col("stone_light"), seg=10, smooth=True
    )
    # Upper stone fountain bowl (rim Y = 0.94 m) + recessed upper water disk (Y = 0.89 m, offset by 5cm!)
    add_hollow_ring((fcx, fcz), 0.83, 0.94, 0.42, 0.34, 10, "cream_trim", smooth=True)
    cyl(0.36, 0.22, 0.07, (fcx, 0.825, fcz), "stone_warm", seg=10, smooth=True)
    cyl(0.345, 0.345, 0.018, (fcx, 0.880, fcz), "WellWater", seg=10, smooth=True)

    # Upper spout column + StarBrass finial crown
    cyl(0.095, 0.055, 0.30, (fcx, 1.03, fcz), "stone_light", seg=8, smooth=True)
    cyl(0.11, 0.08, 0.05, (fcx, 1.19, fcz), "StarBrass", seg=8, smooth=True)
    sphere((0.068, 0.082, 0.068), (fcx, 1.26, fcz), "StarBrass", seg=8, rings=4)

    # 4 Graceful Sculpted Water Jets arcing from upper spout into the shallow basin
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        ca, sa = math.cos(ang), math.sin(ang)
        pts = [
            (fcx + ca * 0.08, 1.18, fcz + sa * 0.08),
            (fcx + ca * 0.24, 1.24, fcz + sa * 0.24),
            (fcx + ca * 0.42, 1.02, fcz + sa * 0.42),
            (fcx + ca * 0.56, 0.44, fcz + sa * 0.56),
        ]
        vk.add_tube_path(pts, [0.020, 0.022, 0.020, 0.028], "WellWater", seg=6, cap_ends=True)

    # ------------------------------------------------------------------
    # 4. STAGGERED SLENDER CLOCK TOWER (错层细钟楼, Z_center = -0.86 m)
    # ------------------------------------------------------------------
    tcx, tcz = 0.0, -0.86

    # --- Tier 1: Stone Plinth & Warm Stucco Tower Base (Y = 0.13 .. 2.02 m, 1.44 x 1.44 m) ---
    box((1.56, 0.34, 1.56), (tcx, 0.30, tcz), "stone_mid", bevel=0.012, bevel_seg=1)
    box((1.44, 1.58, 1.44), (tcx, 1.24, tcz), "cream_wall", bevel=0.012, bevel_seg=1)
    # Corner dressed stone quoins / pilasters
    for sx in (-1, 1):
        for sz in (-1, 1):
            box((0.18, 1.62, 0.18), (tcx + sx * 0.67, 1.24, tcz + sz * 0.67), "stone_light")
    # Decorative arched timber & glass front alcove facing fountain (+Z)
    _add_lancet_window((tcx, 1.18, tcz + 0.72), 0.44, 0.72, "+Z", frame_col="honey_wood")
    _add_lancet_window((tcx, 1.18, tcz - 0.72), 0.40, 0.66, "-Z", frame_col="cream_trim")

    # --- Staggered Side Wings (错层结构: asymmetric left turret annex + right terraced porch) ---
    # Left (-X) Stepped Stair Turret Wing (height to Y = 2.48 m with pitched terracotta cap)
    lx_c = tcx - 0.94
    box((0.68, 0.30, 0.92), (lx_c, 0.28, tcz), "stone_mid")
    box((0.62, 1.66, 0.84), (lx_c, 1.24, tcz), "cream_wall")
    box((0.68, 0.08, 0.90), (lx_c, 2.08, tcz), "cream_trim")
    # Terracotta hip roof on left annex (Y = 2.10 .. 2.54 m)
    add_frustum((lx_c, tcz), 2.10, 2.52, 0.78, 1.00, 0.12, 0.36, "terra_roof")
    box((0.14, 0.06, 0.40), (lx_c, 2.53, tcz), "cream_trim")
    sphere((0.048, 0.060, 0.048), (lx_c, 2.60, tcz), "StarBrass", seg=7, rings=4)
    _add_lancet_window((lx_c, 1.28, tcz + 0.42), 0.26, 0.48, "+Z", frame_col="honey_wood")
    _add_lancet_window((lx_c - 0.31, 1.28, tcz), 0.28, 0.48, "-X", frame_col="cream_trim")

    # Right (+X) Lower Stepped Garden Porch / Bell-Chime Alcove (height to Y = 1.98 m)
    rx_c = tcx + 0.92
    box((0.64, 0.30, 0.86), (rx_c, 0.28, tcz), "stone_mid")
    box((0.58, 1.24, 0.78), (rx_c, 1.03, tcz), "cream_wall")
    box((0.66, 0.08, 0.86), (rx_c, 1.66, tcz), "cream_trim")
    # Soft teal-green sloped terrace roof on right annex (Y = 1.68 .. 2.04 m) — chromatic balance!
    add_frustum((rx_c, tcz), 1.68, 2.02, 0.74, 0.94, 0.14, 0.34, "teal_roof")
    sphere((0.045, 0.055, 0.045), (rx_c, 2.07, tcz), "StarBrass", seg=7, rings=4)
    _add_lancet_window((rx_c, 1.05, tcz + 0.39), 0.26, 0.44, "+Z", frame_col="honey_wood")
    _add_lancet_window((rx_c + 0.29, 1.05, tcz), 0.26, 0.44, "+X", frame_col="cream_trim")

    # --- Terracotta Stepped Skirt Transition (Y = 1.98 .. 2.26 m, stepping in 1.44 -> 1.12 m) ---
    box((1.54, 0.09, 1.54), (tcx, 2.00, tcz), "cream_trim")
    add_frustum((tcx, tcz), 2.04, 2.30, 1.62, 1.62, 1.14, 1.14, "terra_roof")

    # --- Tier 2: Slender Middle Tower Shaft (Y = 2.28 .. 3.12 m, 1.12 x 1.12 m) ---
    box((1.12, 0.86, 1.12), (tcx, 2.71, tcz), "cream_wall")
    # Vertical oak/honey-wood corner timber pilasters framing the slender shaft
    for sx in (-1, 1):
        for sz in (-1, 1):
            box((0.12, 0.88, 0.12), (tcx + sx * 0.54, 2.71, tcz + sz * 0.54), "honey_wood")
    # Slim TownGlass lancet windows on all 4 faces of mid shaft
    for fdir, fx, fz in [("+Z", 0, 0.56), ("-Z", 0, -0.56), ("+X", 0.56, 0), ("-X", -0.56, 0)]:
        _add_lancet_window((tcx + fx, 2.70, tcz + fz), 0.26, 0.44, fdir, frame_col="honey_wood")

    # --- Tier 3: Clock Chamber (Y = 3.12 .. 4.18 m, 1.10 x 1.10 m) ---
    # Projecting cream & brass belt cornice under the clock chamber
    box((1.28, 0.09, 1.28), (tcx, 3.14, tcz), "cream_trim", bevel=0.010, bevel_seg=1)
    box((1.22, 0.04, 1.22), (tcx, 3.20, tcz), "StarBrass")
    # Clock chamber walls
    box((1.10, 0.98, 1.10), (tcx, 3.69, tcz), "cream_wall")
    # Teal-green corner pilasters framing the clock chamber
    for sx in (-1, 1):
        for sz in (-1, 1):
            box((0.13, 1.00, 0.13), (tcx + sx * 0.53, 3.69, tcz + sz * 0.53), "teal_roof")

    # 4-Sided Bold Sculpted Clock Dials (Y_center = 3.68 m, radius = 0.43 m)
    dial_y = 3.68
    dial_offset = 0.55
    _add_clock_dial((tcx, dial_y, tcz + dial_offset), "+Z", radius=0.43)
    _add_clock_dial((tcx, dial_y, tcz - dial_offset), "-Z", radius=0.43)
    _add_clock_dial((tcx + dial_offset, dial_y, tcz), "+X", radius=0.43)
    _add_clock_dial((tcx - dial_offset, dial_y, tcz), "-X", radius=0.43)

    # --- Tier 4: Overhanging Cornice, Glowing Belfry Lantern & Tall Slender Spire (Y = 4.18 .. 5.52 m) ---
    # Deep eaves overhang cornice (terracotta + ivory trim)
    box((1.34, 0.10, 1.34), (tcx, 4.20, tcz), "cream_trim")
    add_frustum((tcx, tcz), 4.24, 4.44, 1.46, 1.46, 0.72, 0.72, "terra_roof")
    box((0.76, 0.05, 0.76), (tcx, 4.45, tcz), "cream_trim")

    # Open Octagonal Glowing Lantern Belfry (Y = 4.46 .. 4.78 m)
    cyl(0.32, 0.32, 0.045, (tcx, 4.48, tcz), "stone_light", seg=8, smooth=False)
    # Warm glowing Lantern cylinder core (visible at dusk/night!)
    cyl(0.19, 0.19, 0.28, (tcx, 4.62, tcz), "Lantern", seg=8, smooth=True)
    # 4 slender wrought-iron belfry corner columns + brass collars
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        px = tcx + math.cos(ang) * 0.285
        pz = tcz + math.sin(ang) * 0.285
        cyl(0.026, 0.022, 0.30, (px, 4.62, pz), "WroughtIron", seg=6)
        cyl(0.034, 0.034, 0.028, (px, 4.50, pz), "StarBrass", seg=6)
        cyl(0.034, 0.034, 0.028, (px, 4.74, pz), "StarBrass", seg=6)
    # Flared belfry cap collar
    cyl(0.41, 0.34, 0.065, (tcx, 4.79, tcz), "cream_trim", seg=8, smooth=False)

    # Tall Slender Octagonal Teal-Green Spire (Y = 4.81 .. 5.36 m, unmistakable pointed landmark!)
    cyl(0.37, 0.024, 0.56, (tcx, 5.09, tcz), "teal_roof", seg=8, smooth=False)
    cyl(0.095, 0.048, 0.055, (tcx, 5.34, tcz), "StarBrass", seg=8, smooth=True)
    # Crown StarBrass 3D Star Finial (Y = 5.36 .. 5.52 m, safely below 5.60 m limit!)
    vk.add_star_3d((tcx, 5.44, tcz), 0.088, 0.038, 0.038, 5, "StarBrass", rot_g=(0, 0, 0))
    vk.add_star_3d((tcx, 5.44, tcz), 0.088, 0.038, 0.038, 5, "StarBrass", rot_g=(0, math.pi * 0.5, 0))

    # Named Empty Center Pivots for runtime clock hands (local +Z outward, +Y = 12 o'clock)
    # Exact Z offset from tower center: dial_offset (0.55) + hub front (0.078) = 0.628 m
    piv_r = dial_offset + 0.080
    pivots = [
        ("ClockPivot_Front", (tcx, dial_y, tcz + piv_r), (0.0, 0.0, 0.0)),
        ("ClockPivot_Right", (tcx + piv_r, dial_y, tcz), (0.0, math.pi * 0.5, 0.0)),
        ("ClockPivot_Back",  (tcx, dial_y, tcz - piv_r), (0.0, math.pi, 0.0)),
        ("ClockPivot_Left",  (tcx - piv_r, dial_y, tcz), (0.0, -math.pi * 0.5, 0.0)),
    ]

    return finalize_with_pivots(
        "plaza_fountain",
        os.path.join(OUT_DIR, "plaza_fountain.glb"),
        os.path.join(SRC_DIR, "plaza_fountain.blend"),
        pivots=pivots,
    )


# ===========================================================================
# 2. boulevard_tile.glb — 林荫路通用路面块 (0.500 x <=0.075 x 0.500 m, <=120 tris)
# ===========================================================================

def build_boulevard_tile():
    """Single watertight manifold dressed-stone boulevard paver tile (<= 120 tris).
    Exact footprint: X, Z in [-0.2500, +0.2500] (0.5000 m), Y in [-0.0080, +0.0260] (height 0.034 m).
    Outer perimeter top edge sits at Y = +0.0180 m in warm sandstone mortar, matching
    assets/library/settlement/tile0..3.glb (Y = -0.0080 .. +0.0180 m) seamlessly on all 4 sides.
    Strictly 4-way symmetric, flat, zero zebra stripes, zero protruding trunks/lamps.
    """
    vk.clear_scene()

    bm = bmesh.new()
    # Grid coordinates (symmetric on X and Z)
    # Outer edge: +/-0.2500 (Y = 0.0180, matches existing tile0..3!)
    # Curb bevel lip: +/-0.2220 (Y = 0.0245, smooth flush boulevard paver)
    # Inner ashlar border: +/-0.1460 (Y = 0.0245)
    xs = [-0.2500, -0.2220, -0.1460, 0.1460, 0.2220, 0.2500]
    zs = [-0.2500, -0.2220, -0.1460, 0.1460, 0.2220, 0.2500]

    def y_at(ix, iz):
        if ix in (0, 5) or iz in (0, 5):
            return 0.0180
        return 0.0245

    top_v = [[None] * 6 for _ in range(6)]
    for iz in range(6):
        for ix in range(6):
            top_v[iz][ix] = bm.verts.new(vk.g2b(xs[ix], y_at(ix, iz), zs[iz]))

    # Bottom 4 corner verts (Y = -0.0080, exact match to tile0..3.glb)
    # Actually match perimeter vertices so the mesh is 100% watertight with zero T-junctions!
    bot_ring_coords = []
    # Walk perimeter clockwise in (ix, iz)
    perim_idx = []
    for ix in range(6):
        perim_idx.append((ix, 0))
    for iz in range(1, 6):
        perim_idx.append((5, iz))
    for ix in range(4, -1, -1):
        perim_idx.append((ix, 5))
    for iz in range(4, 0, -1):
        perim_idx.append((0, iz))

    # Build top grid faces with per-face color tag
    face_tags = {}

    # Center diamond vertices inside cell (ix in [2,3], iz in [2,3] => [-0.146, +0.146]^2)
    # Midpoints of the inner square edges at Y = 0.0260 (crisp 1.5mm raised medallion)
    dm_n = bm.verts.new(vk.g2b(0.0, 0.0260, -0.1460))
    dm_e = bm.verts.new(vk.g2b(0.1460, 0.0260, 0.0))
    dm_s = bm.verts.new(vk.g2b(0.0, 0.0260, 0.1460))
    dm_w = bm.verts.new(vk.g2b(-0.1460, 0.0260, 0.0))

    # Helper to create face with upward normal check
    def add_face(verts, tag):
        f = bm.faces.new(verts)
        face_tags[f] = tag
        return f

    for iz in range(5):
        for ix in range(5):
            v00 = top_v[iz][ix]
            v10 = top_v[iz][ix + 1]
            v11 = top_v[iz + 1][ix + 1]
            v01 = top_v[iz + 1][ix]

            if ix == 2 and iz == 2:
                # Subdivide central square into 4 slate corner spandrels + warm limestone center diamond
                # Note: connect directly to dm_n/e/s/w? That would introduce T-verts on neighbors
                # UNLESS neighbors also share dm_n/e/s/w! Let's make the 4 adjacent band cells
                # cleanly split as triangles/quads sharing dm_n/e/s/w, OR keep dm slightly inset
                # and connected cleanly to v00..v11!
                # Even cleaner: place diamond corners slightly inset at 0.118 on the axes?
                # Wait: connecting (v00, dm_n, dm_w) etc. only puts dm_n on the edge (v00, v10).
                # So we simply split the 4 adjacent edge cells (2,1), (3,2), (2,3), (1,2) into 2 quads/tris
                # that share dm_n, dm_e, dm_s, dm_w -> ZERO T-junctions and super crisp bevel!
                add_face((v00, dm_n, dm_w), "pave_slate_dk")
                add_face((v10, dm_e, dm_n), "pave_slate_dk")
                add_face((v11, dm_s, dm_e), "pave_slate_dk")
                add_face((v01, dm_w, dm_s), "pave_slate_dk")
                add_face((dm_n, dm_e, dm_s, dm_w), "pave_diamond")
                continue

            # Adjacent cells sharing the midpoint vertex with center square (zero T-junctions!)
            if ix == 2 and iz == 1:
                add_face((v00, v10, dm_n), "pave_slate")
                add_face((v00, dm_n, v01), "pave_slate")
                add_face((v10, v11, dm_n), "pave_slate")
                continue
            if ix == 3 and iz == 2:
                add_face((v10, v11, dm_e), "pave_slate")
                add_face((v00, v10, dm_e), "pave_slate")
                add_face((dm_e, v11, v01), "pave_slate")
                continue
            if ix == 2 and iz == 3:
                add_face((v01, dm_s, v11), "pave_slate")
                add_face((v00, dm_s, v01), "pave_slate")
                add_face((v10, v11, dm_s), "pave_slate")
                continue
            if ix == 1 and iz == 2:
                add_face((v00, dm_w, v01), "pave_slate")
                add_face((v00, v10, dm_w), "pave_slate")
                add_face((dm_w, v11, v01), "pave_slate")
                continue

            # Outer chamfer border ring (connects seamlessly to tile0..3 at Y=0.018)
            is_outer = (ix in (0, 4) or iz in (0, 4))
            if is_outer:
                tag = "pave_sand" if (ix in (0, 4) and iz in (0, 4)) else "pave_edge"
            else:
                # 4 inner corner accent pavers (ix in {1,3}, iz in {1,3})
                tag = "pave_diamond"
            add_face((v00, v10, v11, v01), tag)

    # Outer skirt walls down to Y = -0.0080 (4 corner bottom verts -> clean low-poly skirt)
    # Using only the 4 bottom corners keeps skirt ultra-lean (8 tris + 2 bottom = 10 tris? Wait:
    # skirt segments along each edge share the 6 top edge verts -> fan to 2 bottom corners per edge = 6 tris/side = 24 tris!)
    b_nw = bm.verts.new(vk.g2b(-0.2500, -0.0080, -0.2500))
    b_ne = bm.verts.new(vk.g2b(0.2500, -0.0080, -0.2500))
    b_se = bm.verts.new(vk.g2b(0.2500, -0.0080, 0.2500))
    b_sw = bm.verts.new(vk.g2b(-0.2500, -0.0080, 0.2500))

    # Build 4 side walls with zero T-junctions by triangulating top edge strip to bottom edge
    def add_side_wall(top_strip, b0, b1):
        # top_strip has 6 verts from corner0 to corner1
        add_face((b0, b1, top_strip[3], top_strip[2]), "stone_mid")
        add_face((b0, top_strip[2], top_strip[1]), "stone_mid")
        add_face((b0, top_strip[1], top_strip[0]), "stone_mid")
        add_face((b1, top_strip[5], top_strip[4]), "stone_mid")
        add_face((b1, top_strip[4], top_strip[3]), "stone_mid")

    add_side_wall([top_v[0][ix] for ix in range(6)], b_nw, b_ne)
    add_side_wall([top_v[iz][5] for iz in range(6)], b_ne, b_se)
    add_side_wall([top_v[5][ix] for ix in range(5, -1, -1)], b_se, b_sw)
    add_side_wall([top_v[iz][0] for iz in range(5, -1, -1)], b_sw, b_nw)

    # Bottom cap
    add_face((b_nw, b_sw, b_se, b_ne), "stone_dark")

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    # Assign UV + per-face Pigment COLOR_0 directly
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (co.x * 2.0 + 0.5, co.y * 2.0 + 0.5)

    # Record face color tags by index before to_mesh
    bm.faces.ensure_lookup_table()
    poly_tags = [face_tags.get(f, "pave_edge") for f in bm.faces]

    mesh = bpy.data.meshes.new("boulevard_tile")
    obj = bpy.data.objects.new("boulevard_tile", mesh)
    bpy.context.collection.objects.link(obj)
    bm.to_mesh(mesh)
    bm.free()

    mat = vk.get_material("Pigment")
    mesh.materials.append(mat)
    attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    for pi, poly in enumerate(mesh.polygons):
        tag = poly_tags[pi]
        br, bg, bb, _ = vk.hex_to_linear(col(tag))
        t = max(0.0, min(1.0, (poly.normal.z + 1.0) * 0.5))
        shade = 0.84 + 0.20 * t
        r, g, b = min(1.0, br * shade), min(1.0, bg * shade), min(1.0, bb * shade)
        for li in poly.loop_indices:
            attr.data[li].color = (r, g, b, 1.0)
        poly.use_smooth = False

    return finalize_with_pivots(
        "boulevard_tile",
        os.path.join(OUT_DIR, "boulevard_tile.glb"),
        os.path.join(SRC_DIR, "boulevard_tile.blend"),
    )


# ===========================================================================
# 3. boulevard_verge.glb — 林荫路边带 (max 0.46 x 1.50 x 0.46 m, <=700 tris)
# ===========================================================================

def build_boulevard_verge():
    vk.clear_scene()
    rng = random.Random(303)

    # 1. Chamfered Stone Curb Planter (护沿, 0.41 x 0.12 x 0.41 m, fits inside 0.46 m envelope)
    add_chamfered_slab((0.0, 0.0), 0.000, 0.036, 0.41, 0.41, 0.055, "stone_dark")
    # 4 raised stone curb rim walls forming recessed tree-pit bed
    curb_w = 0.39
    curb_t = 0.055
    for sz in (-1, 1):
        box((curb_w, 0.088, curb_t), (0.0, 0.078, sz * (curb_w - curb_t) * 0.5), "stone_light")
    for sx in (-1, 1):
        box((curb_t, 0.088, curb_w - curb_t * 2.0), (sx * (curb_w - curb_t) * 0.5, 0.078, 0.0), "stone_light")
    # Recessed soil & sage moss bed inside curb (Y = 0.085 m, safely below curb top 0.122 m)
    box((0.28, 0.048, 0.28), (0.0, 0.064, 0.0), "soil")
    box((0.25, 0.016, 0.25), (0.0, 0.092, 0.0), "leaf_dark")

    # 2. Delicate WroughtIron Protective Tree Guard Rail + 4 StarBrass corner studs
    p_off = 0.168
    for sx in (-1, 1):
        for sz in (-1, 1):
            box((0.020, 0.20, 0.020), (sx * p_off, 0.215, sz * p_off), "WroughtIron")
            box((0.028, 0.022, 0.028), (sx * p_off, 0.320, sz * p_off), "StarBrass")
    for sz in (-1, 1):
        box((p_off * 2.0, 0.018, 0.018), (0.0, 0.295, sz * p_off), "WroughtIron")
    for sx in (-1, 1):
        box((0.018, 0.018, p_off * 2.0), (sx * p_off, 0.295, 0.0), "WroughtIron")

    # 3. Slender Ornamental Boulevard Tree Trunk & Forked Limbs (纤细小树)
    vk.add_lathe(
        [(0.07, 0.050), (0.28, 0.036), (0.64, 0.028), (0.94, 0.020)],
        (0.0, 0.0, 0.0), col("bark"), seg=7, jitter=0.04, rng=rng, smooth=True
    )
    # 2 slender upper fork limbs
    vk.add_tube_path([(0.0, 0.72, 0.0), (0.085, 0.94, 0.045)], [0.020, 0.013], col("cedar"), seg=5)
    vk.add_tube_path([(0.0, 0.78, 0.0), (-0.075, 0.98, -0.040)], [0.018, 0.012], col("cedar"), seg=5)

    # 4. Airy Sculpted Layered Foliage Crown (strictly within |X|,|Z| <= 0.218 m, Y <= 1.44 m)
    puffs = [
        ((0.195, 0.165, 0.195), (0.00, 1.00, 0.00), "leaf_dark", 11),
        ((0.155, 0.140, 0.155), (0.058, 1.11, 0.048), "leaf_mid", 12),
        ((0.152, 0.138, 0.152), (-0.060, 1.13, -0.045), "leaf_mid", 13),
        ((0.145, 0.132, 0.145), (-0.048, 1.04, 0.058), "leaf_bright", 14),
        ((0.140, 0.130, 0.140), (0.050, 1.22, -0.038), "leaf_bright", 15),
        ((0.125, 0.128, 0.125), (0.00, 1.30, 0.01), "leaf_sun", 16),
    ]
    for rad, ctr, c_key, sd in puffs:
        sphere(rad, ctr, c_key, seg=7, rings=4, noise=0.05, seed=sd, smooth=True)

    # Tiny sculpted warm blossom accents dotted on the sunlit crown
    for bx, by, bz, fc in [
        (0.115, 1.15, 0.075, "flw_cream"),
        (-0.105, 1.20, -0.055, "flw_gold"),
        (0.048, 1.34, 0.055, "flw_cream"),
    ]:
        sphere((0.028, 0.025, 0.028), (bx, by, bz), fc, seg=5, rings=3)

    return finalize_with_pivots(
        "boulevard_verge",
        os.path.join(OUT_DIR, "boulevard_verge.glb"),
        os.path.join(SRC_DIR, "boulevard_verge.blend"),
    )


# ===========================================================================
# 4. upgrade_window.glb — 二级窗台花箱 (max 0.90 x 0.46 x 0.28 m, <=700 tris)
# ===========================================================================

def build_upgrade_window():
    """Level-2 Window Flowerbox.
    Origin: bottom-center (0, 0, 0).
    Bounds: X in [-0.410, +0.410] (0.82 m), Y in [0.000, +0.405] (0.405 m), Z in [-0.120, +0.120] (0.24 m).
    Wall mounting backplane sits flat at Z = -0.120 m; decorative front faces +Z (outward from wall).
    """
    vk.clear_scene()

    # 1. Flat Wall-Mounting Backplate & Twin WroughtIron Corbel Brackets (back plane strictly Z = -0.120 m)
    # Mounting bar at Z = -0.120 .. -0.098 m
    box((0.68, 0.13, 0.022), (0.0, 0.145, -0.109), "cedar")
    # Two curved/stepped WroughtIron wall corbel support brackets touching Y = 0.000 m at bottom tip
    for sx in (-1, 1):
        bx = sx * 0.255
        # Vertical back leg flush with Z = -0.120
        box((0.032, 0.115, 0.022), (bx, 0.0575, -0.109), "WroughtIron")
        # Horizontal support arm under planter trough
        box((0.032, 0.022, 0.185), (bx, 0.098, -0.018), "WroughtIron")
        # Diagonal brace strut connecting lower wall tip to front underside
        vk.add_tube_path(
            [(bx, 0.016, -0.106), (bx, 0.048, -0.048), (bx, 0.096, 0.042)],
            [0.013, 0.012, 0.012],
            "WroughtIron",
            seg=4,
        )

    # 2. Warm Wood & Sage-Panel Planter Trough (Y = 0.105 .. 0.275 m, Z = -0.118 .. +0.098 m)
    box((0.76, 0.155, 0.200), (0.0, 0.182, -0.014), "oak")
    # Decorative soft sage front & side wooden inset panels
    box((0.66, 0.100, 0.018), (0.0, 0.182, 0.088), "sage_paint")
    for sx in (-1, 1):
        box((0.018, 0.100, 0.135), (sx * 0.382, 0.182, -0.014), "sage_paint")
    # Thick flared honey-wood top rim collar (outermost X = +/-0.405, front Z = +0.105)
    box((0.81, 0.030, 0.224), (0.0, 0.264, -0.008), "honey_wood")
    # Recessed dark soil bed inside rim
    box((0.72, 0.024, 0.165), (0.0, 0.270, -0.010), "soil")
    # StarBrass corner strap accents & center rosette medallion on +Z front
    for sx in (-1, 1):
        box((0.026, 0.145, 0.024), (sx * 0.372, 0.182, 0.086), "StarBrass")
    cyl(0.034, 0.034, 0.018, (0.0, 0.182, 0.098), "StarBrass", seg=8,
        rot_g=(math.pi * 0.5, 0.0, 0.0), smooth=True)

    # 3. Sculpted Lush Greenery Mound & Trailing Front Leaves (strictly within Y <= 0.415, Z <= +0.126, total <= 700 tris)
    foliage_clusters = [
        ((0.115, 0.082, 0.082), (-0.255, 0.305, -0.006), "leaf_dark", 41),
        ((0.125, 0.094, 0.086), (-0.110, 0.318, -0.008), "leaf_mid", 42),
        ((0.130, 0.098, 0.088), (0.030, 0.322, -0.006), "leaf_bright", 43),
        ((0.120, 0.090, 0.084), (0.175, 0.312, -0.008), "leaf_mid", 44),
        ((0.105, 0.080, 0.078), (0.285, 0.302, -0.006), "leaf_dark", 45),
    ]
    for rad, ctr, c_key, sd in foliage_clusters:
        sphere(rad, ctr, c_key, seg=6, rings=4, noise=0.07, seed=sd, smooth=True)

    # 4 Crisp Low-Poly Trailing Leaves draping cleanly over front rim (strictly Z <= +0.124)
    for lx, yaw in [(-0.27, -1.42), (-0.09, -1.60), (0.11, -1.50), (0.28, -1.72)]:
        add_wedge_leaf((lx, 0.278, 0.056), yaw, -0.66, 0.086, 0.056, 0.016, "leaf_bright")

    # 6 Bright Miniature Sculpted Blossoms (coral, butter-gold, cream, rose — crisp 20-tri rosettes)
    blossoms = [
        (-0.26, 0.372, 0.016, "flw_coral"),
        (-0.14, 0.392, 0.020, "flw_gold"),
        (-0.01, 0.386, 0.026, "flw_cream"),
        (0.11, 0.395, 0.016, "flw_rose"),
        (0.22, 0.380, 0.022, "flw_gold"),
        (0.30, 0.365, 0.010, "flw_coral"),
    ]
    for fx, fy, fz, fc in blossoms:
        sphere((0.042, 0.032, 0.042), (fx, fy, fz), fc, seg=5, rings=3)

    return finalize_with_pivots(
        "upgrade_window",
        os.path.join(OUT_DIR, "upgrade_window.glb"),
        os.path.join(SRC_DIR, "upgrade_window.blend"),
    )


# ===========================================================================
# 5. upgrade_lamp.glb — 三级檐灯 (max 0.36 x 0.58 x 0.32 m, <=700 tris)
# ===========================================================================

def build_upgrade_lamp():
    """Level-3 Eave / Wall Coach Lantern.
    Origin: bottom-center (0, 0, 0).
    Bounds: X in [-0.135, +0.135] (0.27 m), Y in [0.000, +0.520] (0.52 m), Z in [-0.140, +0.140] (0.28 m).
    Flat wall-mounting backplate sits at Z = -0.140 m; lantern projects outward along +Z (away from wall).
    Emissive core uses material 'Lantern' (auto-driven by ValleyModels.gd day/night dimming),
    centered locally at (0.000, 0.215, +0.036).
    """
    vk.clear_scene()

    # 1. Ornate WroughtIron Wall-Mounting Backplate (flat back strictly at Z = -0.140 m)
    box((0.090, 0.260, 0.022), (0.0, 0.315, -0.129), "WroughtIron")
    # Decorative beveled crest caps top & bottom of backplate
    box((0.062, 0.044, 0.024), (0.0, 0.456, -0.128), "WroughtIron")
    box((0.062, 0.044, 0.024), (0.0, 0.174, -0.128), "WroughtIron")
    # Two StarBrass mounting rivets
    for ry in (0.430, 0.200):
        cyl(0.014, 0.014, 0.014, (0.0, ry, -0.115), "StarBrass", seg=6,
            rot_g=(math.pi * 0.5, 0.0, 0.0), smooth=True)

    # 2. Sweeping WroughtIron Cantilever Bracket Arm + Lower Scroll Brace (projecting to +Z)
    # Upper arched arm from backplate (Z=-0.125, Y=0.415) up & out to hook (Z=+0.036, Y=0.488)
    vk.add_tube_path(
        [
            (0.0, 0.410, -0.126),
            (0.0, 0.465, -0.088),
            (0.0, 0.506, -0.025),
            (0.0, 0.496, +0.036),
            (0.0, 0.456, +0.036),
        ],
        [0.016, 0.014, 0.013, 0.013, 0.011],
        "WroughtIron",
        seg=6,
    )
    # Lower scroll diagonal brace from backplate (Z=-0.125, Y=0.225) up to mid-arm
    vk.add_tube_path(
        [
            (0.0, 0.225, -0.126),
            (0.0, 0.305, -0.095),
            (0.0, 0.398, -0.058),
            (0.0, 0.468, -0.038),
        ],
        [0.012, 0.011, 0.011, 0.011],
        "WroughtIron",
        seg=6,
    )
    # Decorative brass collar ring at the lantern suspension hook
    cyl(0.022, 0.022, 0.022, (0.0, 0.448, 0.036), "StarBrass", seg=6)

    # 3. Suspended Hexagonal Coach Lantern Body (centered at X = 0, Z = +0.036)
    lz = 0.036
    # Bottom StarBrass tapered drop finial reaching exact Y = 0.000 m
    cyl(0.008, 0.028, 0.056, (0.0, 0.028, lz), "StarBrass", seg=6)
    cyl(0.034, 0.068, 0.044, (0.0, 0.076, lz), "WroughtIron", seg=6)
    # Lower brass gallery rim
    cyl(0.078, 0.084, 0.024, (0.0, 0.110, lz), "StarBrass", seg=6)

    # Glowing Warm Lantern Core (Material: 'Lantern' — day/night controlled by ValleyModels.gd)
    cyl(0.064, 0.080, 0.195, (0.0, 0.218, lz), "Lantern", seg=6, smooth=True)

    # 4 Slender WroughtIron Corner Cage Ribs framing the Lantern core (unobstructed warm glow)
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        ca, sa = math.cos(ang), math.sin(ang)
        vk.add_tube_path(
            [(ca * 0.072, 0.118, lz + sa * 0.072), (ca * 0.088, 0.318, lz + sa * 0.088)],
            [0.010, 0.010],
            "WroughtIron",
            seg=4,
        )

    # Upper brass collar + flared pagoda eaves hood (teal-green & wrought iron rooflet, radius 0.112 m => max Z = 0.036 + 0.112 = +0.148 m!)
    cyl(0.095, 0.098, 0.022, (0.0, 0.324, lz), "StarBrass", seg=6)
    cyl(0.112, 0.060, 0.072, (0.0, 0.370, lz), "teal_roof", seg=6, smooth=False)
    cyl(0.066, 0.062, 0.014, (0.0, 0.408, lz), "StarBrass", seg=6, smooth=False)
    cyl(0.056, 0.022, 0.038, (0.0, 0.430, lz), "WroughtIron", seg=6, smooth=False)

    return finalize_with_pivots(
        "upgrade_lamp",
        os.path.join(OUT_DIR, "upgrade_lamp.glb"),
        os.path.join(SRC_DIR, "upgrade_lamp.blend"),
    )


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(SRC_DIR, exist_ok=True)
    results = {}
    results["plaza_fountain"] = build_plaza_fountain()
    results["boulevard_tile"] = build_boulevard_tile()
    results["boulevard_verge"] = build_boulevard_verge()
    results["upgrade_window"] = build_upgrade_window()
    results["upgrade_lamp"] = build_upgrade_lamp()
    print("\n=== Z3 BUILD SUMMARY ===")
    for k, (tris, mats) in results.items():
        print(f"  {k:18s}: tris={tris:5d}  mats={mats}")


if __name__ == "__main__":
    main()

"""Group N Modeler for Stargrain Valley (星穗镇) — 泥地大田与相关 UI.

Delivers 4 self-contained GLB 2.0 assets into `/Users/mac/Documents/all project/模拟/模型交付/N/`:
  1. field_dry.glb   (3.000 x 0.244 x 2.500 m, seamless periodic open-field dry soil)
  2. field_wet.glb   (3.000 x 0.244 x 2.500 m, identical geometry, dark moist WetLoam)
  3. ui_loam.glb     (<= 1x1x1 m, open burlap sack of soft loam + garden trowel, NO sprout)
  4. ui_cropland.glb (<= 1x1x1 m, rustic log-fenced farmland diorama, front lower than back)

Usage:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/N/source/build_group_n.py"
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
OUT_N = os.path.join(ROOT, "模型交付", "N")
OUT_SRC = os.path.join(OUT_N, "source")

if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import valley_kit as vk  # noqa: E402

# Crop grid points inside the 3.0m x 2.5m plot (3x3 layout)
CROP_GRID_XS = (-0.75, 0.0, 0.75)
CROP_GRID_ZS = (-0.70, 0.0, 0.70)

FIELD_HALF_X = 1.500
FIELD_HALF_Z = 1.250


def _ensure_wet_soil_mat():
    """Creates/gets a damp vertex-colored WetLoam material matching watered.glb's wet sheen."""
    mat = bpy.data.materials.get("WetLoam")
    if mat is None:
        mat = bpy.data.materials.new(name="WetLoam")
    if mat.node_tree is None:
        mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Color"
    nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.36
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.56
    mat.use_backface_culling = True
    return mat


def _field_height_and_grad(gx, gz):
    """Exact X-periodic (3.0m) & Z-periodic (2.5m) open-field height field Y(x, z) and gradient.

    Using ONLY cosine harmonics whose periods divide 3.0m (in X) and 2.5m (in Z) ensures:
      - H(-1.50, z) == H(+1.50, z) and dH/dx(+-1.50, z) == 0 everywhere
      - H(x, -1.25) == H(x, +1.25) and dH/dz(x, +-1.25) == 0 everywhere
      - 4 soil ridges across 3.0m width align cleanly with X in {-0.75, 0.0, +0.75} crop rows
        AND repeat seamlessly across the tile border at X = +-1.50!
    """
    kx_ridge = 2.0 * math.pi / 0.750  # 4 full cycles across 3.000m
    kx1 = 2.0 * math.pi / 3.000
    kz1 = 2.0 * math.pi / 2.500

    # Primary soil ridges (smooth rounded crest, concave furrow)
    c_r = math.cos(kx_ridge * gx)
    s_r = math.sin(kx_ridge * gx)
    u_r = 0.5 + 0.5 * c_r
    ridge_amp = 0.031
    if u_r > 1e-6:
        ridge = (u_r ** 1.25) * ridge_amp
        dr_dx = ridge_amp * 1.25 * (u_r ** 0.25) * (-0.5 * kx_ridge * s_r)
    else:
        ridge = 0.0
        dr_dx = 0.0

    # Gentle longitudinal undulation along Z (2 cycles per 2.5m) + fine tilled ripples (6/8 cycles)
    cz2 = math.cos(2.0 * kz1 * gz)
    sz2 = math.sin(2.0 * kz1 * gz)
    cx2 = math.cos(2.0 * kx1 * gx)
    sx2 = math.sin(2.0 * kx1 * gx)
    cz6 = math.cos(6.0 * kz1 * gz)
    sz6 = math.sin(6.0 * kz1 * gz)
    cx8 = math.cos(8.0 * kx1 * gx)
    sx8 = math.sin(8.0 * kx1 * gx)
    cz4 = math.cos(4.0 * kz1 * gz)
    sz4 = math.sin(4.0 * kz1 * gz)

    undul = 0.0042 * cz2 * cx2 + 0.0022 * cz6
    du_dx = -0.0042 * cz2 * (2.0 * kx1 * sx2)
    du_dz = -0.0042 * cx2 * (2.0 * kz1 * sz2) - 0.0022 * (6.0 * kz1 * sz6)

    micro = 0.0028 * cx8 * (0.65 + 0.35 * cz4)
    dm_dx = -0.0028 * (8.0 * kx1 * sx8) * (0.65 + 0.35 * cz4)
    dm_dz = -0.0028 * cx8 * (0.35 * 4.0 * kz1 * sz4)

    y = 0.205 + ridge + undul + micro
    dy_dx = dr_dx + du_dx + dm_dx
    dy_dz = du_dz + dm_dz
    return y, dy_dx, dy_dz


def _verify_field_periodicity():
    max_dx = 0.0
    max_dz = 0.0
    for i in range(65):
        gz = -FIELD_HALF_Z + (2.0 * FIELD_HALF_Z) * (i / 64.0)
        y0, gx0, gz0 = _field_height_and_grad(-FIELD_HALF_X, gz)
        y1, gx1, gz1 = _field_height_and_grad(FIELD_HALF_X, gz)
        max_dx = max(max_dx, abs(y0 - y1), abs(gx0), abs(gx1), abs(gz0 - gz1))
    for i in range(65):
        gx = -FIELD_HALF_X + (2.0 * FIELD_HALF_X) * (i / 64.0)
        y0, gx0, gz0 = _field_height_and_grad(gx, -FIELD_HALF_Z)
        y1, gx1, gz1 = _field_height_and_grad(gx, FIELD_HALF_Z)
        max_dz = max(max_dz, abs(y0 - y1), abs(gz0), abs(gz1), abs(gx0 - gx1))
    if max_dx > 1e-9 or max_dz > 1e-9:
        raise RuntimeError(f"Field periodicity check failed: max_dx={max_dx}, max_dz={max_dz}")


def _lerp_hex(hex_a, hex_b, t):
    t = max(0.0, min(1.0, float(t)))
    ra, ga, ba, _ = vk.hex_to_linear(hex_a)
    rb, gb, bb, _ = vk.hex_to_linear(hex_b)
    return (ra + (rb - ra) * t, ga + (gb - ga) * t, ba + (bb - ba) * t, 1.0)


def _soil_color_at(gx, gy, gz, ny_normal, watered):
    """Deterministic periodic soil color blended smoothly from furrow to sunlit ridge."""
    # Map height cleanly in [0.198, 0.244] -> [0, 1]
    ht = max(0.0, min(1.0, (gy - 0.198) / 0.046))
    # Subtle periodic horizontal variation (exact period 3.0m x 2.5m so tiling matches)
    kx2 = 2.0 * math.pi * 2.0 / 3.000
    kz2 = 2.0 * math.pi * 2.0 / 2.500
    var = 0.5 + 0.5 * math.cos(kx2 * gx + math.cos(kz2 * gz) * 0.8)
    slope_shade = 0.89 + 0.15 * max(0.0, min(1.0, ny_normal))

    if watered:
        # Deep moist chocolate-espresso in furrows to rich dark damp loam crests
        c0 = _lerp_hex("28130A", "3C1F12", ht)
        c1 = _lerp_hex("381D11", "542F1C", ht)
        r = (c0[0] * (1.0 - var * 0.35) + c1[0] * (var * 0.35)) * slope_shade
        g = (c0[1] * (1.0 - var * 0.35) + c1[1] * (var * 0.35)) * slope_shade
        b = (c0[2] * (1.0 - var * 0.35) + c1[2] * (var * 0.35)) * slope_shade
    else:
        # Warm terracotta loam matching assets/library/valley/soil.glb (#874A28 .. #BD7344)
        c0 = _lerp_hex("824625", "AC6539", ht)
        c1 = _lerp_hex("96542E", "BF7647", ht)
        r = (c0[0] * (1.0 - var * 0.38) + c1[0] * (var * 0.38)) * slope_shade
        g = (c0[1] * (1.0 - var * 0.38) + c1[1] * (var * 0.38)) * slope_shade
        b = (c0[2] * (1.0 - var * 0.38) + c1[2] * (var * 0.38)) * slope_shade
    return (max(0.0, min(1.0, r)), max(0.0, min(1.0, g)), max(0.0, min(1.0, b)), 1.0)


def _create_field_soil_obj(watered):
    """Builds the exact seamless open-field topsoil grid + closed side/bottom bank."""
    nx, nz = 40, 32
    xs = [-FIELD_HALF_X + (2.0 * FIELD_HALF_X) * (ix / nx) for ix in range(nx + 1)]
    zs = [-FIELD_HALF_Z + (2.0 * FIELD_HALF_Z) * (iz / nz) for iz in range(nz + 1)]

    # 1. Top sculpted surface (separate vertex set so edge normals stay horizontal & seam-free!)
    bm_top = bmesh.new()
    top_grid = []
    analytic_normals_b = []
    for iz, gz in enumerate(zs):
        row_v = []
        row_n = []
        for ix, gx in enumerate(xs):
            gy, dy_dx, dy_dz = _field_height_and_grad(gx, gz)
            v = bm_top.verts.new(vk.g2b(gx, gy, gz))
            # Analytical normal in Godot: (-dy_dx, 1, -dy_dz) -> Blender: (-dy_dx, +dy_dz, 1)
            nb = Vector((-dy_dx, dy_dz, 1.0)).normalized()
            row_v.append(v)
            row_n.append(nb)
        top_grid.append(row_v)
        analytic_normals_b.append(row_n)

    for iz in range(nz):
        for ix in range(nx):
            bm_top.faces.new((
                top_grid[iz][ix],
                top_grid[iz + 1][ix],
                top_grid[iz + 1][ix + 1],
                top_grid[iz][ix + 1],
            ))

    bmesh.ops.recalc_face_normals(bm_top, faces=bm_top.faces)
    for f in bm_top.faces:
        if f.normal.z < 0.0:
            f.normal_flip()
    uv = bm_top.loops.layers.uv.verify()
    for f in bm_top.faces:
        for lp in f.loops:
            lp[uv].uv = ((lp.vert.co.x / 3.0) + 0.5, (lp.vert.co.y / 2.5) + 0.5)

    vk._PART_COUNTER += 1
    mesh_top = bpy.data.meshes.new(f"FieldTop_{vk._PART_COUNTER}_M")
    bm_top.to_mesh(mesh_top)
    bm_top.free()

    mat_top = _ensure_wet_soil_mat() if watered else vk.get_material("Pigment")
    mesh_top.materials.append(mat_top)
    attr = mesh_top.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")

    # Flatten analytic normals in vertex order matching top_grid
    vert_normals = [n for row in analytic_normals_b for n in row]
    for poly in mesh_top.polygons:
        poly.use_smooth = True
        for li in poly.loop_indices:
            vi = mesh_top.loops[li].vertex_index
            co = mesh_top.vertices[vi].co
            gx, gy, gz = co.x, co.z, -co.y
            nrm = vert_normals[vi]
            attr.data[li].color = _soil_color_at(gx, gy, gz, nrm.z, watered)

    mesh_top.normals_split_custom_set_from_vertices(vert_normals)
    obj_top = bpy.data.objects.new(f"FieldTop_{vk._PART_COUNTER}", mesh_top)
    bpy.context.collection.objects.link(obj_top)

    # 2. Perimeter side skirts + closed bottom at exact Y = 0.000 (keeps bottom >= 0 and prevents grass gaps)
    bm_skirt = bmesh.new()
    # Trace boundary clockwise viewed from +Y:
    # Back (-Z: x -1.5->+1.5), Right (+X: z -1.25->+1.25), Front (+Z: x +1.5->-1.5), Left (-X: z +1.25->-1.25)
    ring_pts = []
    for ix in range(nx):
        ring_pts.append((xs[ix], zs[0]))
    for iz in range(nz):
        ring_pts.append((xs[-1], zs[iz]))
    for ix in range(nx, 0, -1):
        ring_pts.append((xs[ix], zs[-1]))
    for iz in range(nz, 0, -1):
        ring_pts.append((xs[0], zs[iz]))

    top_ring = []
    bot_ring = []
    for gx, gz in ring_pts:
        gy, _, _ = _field_height_and_grad(gx, gz)
        top_ring.append(bm_skirt.verts.new(vk.g2b(gx, gy, gz)))
        bot_ring.append(bm_skirt.verts.new(vk.g2b(gx, 0.000, gz)))

    n_ring = len(ring_pts)
    for i in range(n_ring):
        ni = (i + 1) % n_ring
        bm_skirt.faces.new((top_ring[i], bot_ring[i], bot_ring[ni], top_ring[ni]))
    bm_skirt.faces.new(list(reversed(bot_ring)))

    bmesh.ops.recalc_face_normals(bm_skirt, faces=bm_skirt.faces)
    uv_s = bm_skirt.loops.layers.uv.verify()
    for f in bm_skirt.faces:
        for lp in f.loops:
            lp[uv_s].uv = (lp.vert.co.x * 0.5 + 0.5, lp.vert.co.z * 0.5 + 0.5)

    vk._PART_COUNTER += 1
    mesh_sk = bpy.data.meshes.new(f"FieldSkirt_{vk._PART_COUNTER}_M")
    bm_skirt.to_mesh(mesh_sk)
    bm_skirt.free()
    mesh_sk.materials.append(mat_top)
    attr_sk = mesh_sk.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    skirt_col = vk.hex_to_linear("2C180F" if watered else "784021")
    for poly in mesh_sk.polygons:
        poly.use_smooth = False
        for li in poly.loop_indices:
            attr_sk.data[li].color = skirt_col
    obj_sk = bpy.data.objects.new(f"FieldSkirt_{vk._PART_COUNTER}", mesh_sk)
    bpy.context.collection.objects.link(obj_sk)


def build_field_tile(watered=False):
    """Builds field_dry.glb or field_wet.glb with 100% identical geometry & seamless tiling."""
    vk.clear_scene()
    _verify_field_periodicity()
    _create_field_soil_obj(watered)

    # Identical deterministic small soil clods & 4 tiny mineral pebbles inside border
    # Keeping >= 0.16m away from all 9 crop spots and >= 0.16m inside tile borders
    rng = random.Random(701)
    placed = []
    attempts = 0
    while len(placed) < 20 and attempts < 400:
        attempts += 1
        rx = rng.uniform(-1.32, 1.32)
        rz = rng.uniform(-1.08, 1.08)
        # Stay clear of the 9 3x3 crop placement centers
        if any(math.hypot(rx - cx, rz - cz) < 0.17 for cx in CROP_GRID_XS for cz in CROP_GRID_ZS):
            continue
        if any(math.hypot(rx - px, rz - pz) < 0.18 for (px, pz) in placed):
            continue
        placed.append((rx, rz))
        ry, _, _ = _field_height_and_grad(rx, rz)
        rad = rng.uniform(0.022, 0.038)
        h_clod = min(rad * 0.56, max(0.004, (0.246 - ry) * 0.72))
        rot_y = rng.uniform(0, 3.14)
        if watered:
            col = "361C10" if len(placed) % 2 == 0 else "4A2817"
            _add_wet_clod((rad * 1.15, h_clod, rad * 0.95), (rx, ry + h_clod * 0.25, rz), col, rot_g=(0, rot_y, 0), seed=800 + len(placed))
        else:
            col = "8E4F2C" if len(placed) % 2 == 0 else "B56B3E"
            vk.add_sphere(
                (rad * 1.15, h_clod, rad * 0.95),
                (rx, ry + h_clod * 0.25, rz),
                col,
                seg=8,
                rings=5,
                rot_g=(0, rot_y, 0),
                noise=0.10,
                seed=800 + len(placed),
                smooth=True,
            )

    # 4 tiny furrow pebbles using Pigment (guarantees Pigment+COLOR_0 exists on both dry & wet)
    pebble_spots = [(-1.125, -0.42), (-0.375, 0.38), (0.375, -0.35), (1.125, 0.44)]
    for k, (px, pz) in enumerate(pebble_spots):
        py, _, _ = _field_height_and_grad(px, pz)
        pr = 0.022 + (k % 2) * 0.005
        col = "40281B" if watered else ("9C8E7C" if k % 2 == 0 else "857666")
        vk.add_sphere(
            (pr * 1.2, pr * 0.52, pr),
            (px, py + pr * 0.16, pz),
            col,
            seg=6,
            rings=4,
            rot_g=(0, k * 0.85, 0),
            noise=0.08,
            seed=900 + k,
            smooth=True,
        )

    name = "field_wet" if watered else "field_dry"
    return vk.finalize_and_export(
        name,
        os.path.join(OUT_N, f"{name}.glb"),
        os.path.join(OUT_SRC, f"{name}.blend"),
    )


def _add_wet_clod(radii_g, center_g, hex_col, rot_g=(0, 0, 0), seed=0):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=5, radius=1.0)
    rx, ry, rz = radii_g
    r_local = random.Random(seed)
    for v in bm.verts:
        k = 1.0 + r_local.uniform(-0.10, 0.10)
        v.co.x *= float(rx) * k
        v.co.y *= float(rz) * k
        v.co.z *= float(ry) * k
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for lp in f.loops:
            lp[uv].uv = (lp.vert.co.x * 0.5 + 0.5, lp.vert.co.y * 0.5 + 0.5)
    vk._PART_COUNTER += 1
    mesh = bpy.data.meshes.new(f"WetClod_{vk._PART_COUNTER}_M")
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(_ensure_wet_soil_mat())
    attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    col = vk.hex_to_linear(hex_col)
    for poly in mesh.polygons:
        poly.use_smooth = True
        for li in poly.loop_indices:
            attr.data[li].color = col
    obj = bpy.data.objects.new(f"WetClod_{vk._PART_COUNTER}", mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = vk.g2b(*center_g)
    obj.rotation_euler = vk.g2b_rot(rot_g)
    return obj


def _normalize_to_unit_cube(name, target_span=0.92):
    """Joins meshes, normalizes longest span to target_span (within +-0.5 X/Z, 0..1 Y), exports."""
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
    s = min(s, 0.96 / max(w_raw, 1e-6), 0.96 / max(d_raw, 1e-6), 0.96 / max(h_raw, 1e-6))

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

    return vk.finalize_and_export(
        name,
        os.path.join(OUT_N, f"{name}.glb"),
        os.path.join(OUT_SRC, f"{name}.blend"),
    )


def build_ui_loam():
    """ui_loam: Open burlap sack filled with soft loam soil + small hand trowel (ZERO sprouts)."""
    vk.clear_scene()
    # Slight pitch forward (+X rotation ~9 deg) so open mouth & soil mound show cleanly from (0, 0.3, 1)
    tilt = math.radians(9)
    rm = vk.g2b_rot((tilt, 0, 0)).to_matrix()

    def sack_pt(gx, gy, gz):
        pb = rm @ vk.g2b(gx, gy - 0.25, gz)
        return (pb.x, pb.z + 0.25, -pb.y)

    # 1. Plump woven burlap sack body (bottom 0..0.52) with rolled wide open cuff
    prof = [
        (0.00, 0.140),
        (0.03, 0.245),
        (0.14, 0.295),
        (0.30, 0.280),
        (0.42, 0.225),
        (0.48, 0.238),
        (0.53, 0.255),
    ]
    vk.add_lathe(prof, sack_pt(0.0, 0.0, 0.0), "D2A670", seg=22, scale_xz=(1.06, 0.94), rot_g=(tilt, 0, 0))

    # Rolled open burlap cuff rim at top mouth
    bm_cuff = bmesh.new()
    n_c = 24
    r_maj = 0.248
    r_min = 0.036
    rings = []
    for i in range(n_c):
        ang = 2.0 * math.pi * i / n_c
        wob = 1.0 + 0.035 * math.sin(ang * 4.0)
        cu, su = math.cos(ang), math.sin(ang)
        ring = []
        for j in range(10):
            v_ang = 2.0 * math.pi * j / 10
            cv, sv = math.cos(v_ang), math.sin(v_ang)
            rr = r_maj * wob + r_min * cv
            pb = vk.g2b(rr * cu * 1.06, 0.515 + r_min * sv, rr * su * 0.94)
            ring.append(bm_cuff.verts.new(pb))
        rings.append(ring)
    for i in range(n_c):
        r0, r1 = rings[i], rings[(i + 1) % n_c]
        for j in range(10):
            nj = (j + 1) % 10
            bm_cuff.faces.new((r0[j], r1[j], r1[nj], r0[nj]))
    for v in bm_cuff.verts:
        v.co = rm @ (v.co - vk.g2b(0, 0.25, 0)) + vk.g2b(0, 0.25, 0)
    vk._new_obj("SackCuff", bm_cuff, (0, 0, 0), (0, 0, 0), "E5BE8A", smooth=True)

    # Bottom sack corner ears (classic burlap pouch silhouette)
    for sx in (-1.0, 1.0):
        vk.add_sphere((0.085, 0.068, 0.082), sack_pt(sx * 0.245, 0.075, 0.03), "B88752", seg=10, rings=7, rot_g=(tilt, 0, sx * -0.45))

    # Decorative stitched horizontal burlap bands (warm jute contrast, zero text)
    for y_band, col_b in ((0.18, "C08E56"), (0.24, "9C6D3E")):
        vk.add_cyl(0.296, 0.292, 0.030, sack_pt(0.0, y_band, 0.0), col_b, seg=22, rot_g=(tilt, 0, 0), bevel_caps=0.004, scale_xz=(1.06, 0.94))

    # Ivory hemp tie cord cinched below the rolled cuff + front knot & tails
    cord_pts = []
    for i in range(25):
        ang = 2.0 * math.pi * i / 24
        rr = 0.236
        cord_pts.append(sack_pt(rr * 1.06 * math.cos(ang), 0.435, rr * 0.94 * math.sin(ang)))
    vk.add_tube_path(cord_pts, 0.018, "ivory", seg=8, cap_ends=False)
    vk.add_sphere((0.036, 0.030, 0.032), sack_pt(0.0, 0.435, 0.235), "F0DFB8", seg=10, rings=6, rot_g=(tilt, 0, 0))
    vk.add_tube_path([sack_pt(0.0, 0.435, 0.235), sack_pt(-0.055, 0.34, 0.265)], [0.015, 0.010], "ivory", seg=7)
    vk.add_tube_path([sack_pt(0.0, 0.435, 0.235), sack_pt(0.055, 0.33, 0.260)], [0.015, 0.010], "ivory", seg=7)

    # 2. Generous overflowing soft terracotta-brown loam mound inside open mouth (NO sprouts!)
    vk.add_sphere((0.235, 0.145, 0.205), sack_pt(0.0, 0.505, 0.0), "soil_dry", seg=18, rings=10, rot_g=(tilt, 0, 0), noise=0.07, seed=55)
    loam_clods = [
        (-0.12, 0.585, 0.06, 0.078, "AB6338"),
        (0.04, 0.625, 0.02, 0.088, "BD7243"),
        (-0.03, 0.595, -0.08, 0.080, "8E4E2B"),
        (0.11, 0.575, 0.09, 0.068, "9E5A32"),
        (-0.15, 0.555, -0.04, 0.065, "8E4E2B"),
        (0.01, 0.560, 0.15, 0.062, "AB6338"),
        (-0.08, 0.545, 0.16, 0.052, "BD7243"),
        (0.16, 0.545, -0.05, 0.056, "8E4E2B"),
    ]
    for k, (lx, ly, lz, lr, lcol) in enumerate(loam_clods):
        vk.add_sphere((lr * 1.12, lr * 0.78, lr), sack_pt(lx, ly, lz), lcol, seg=8, rings=5, noise=0.18, seed=60 + k, smooth=False)

    # 3. Bold hand garden trowel (小铲) planted diagonally on upper-right side of mound
    trowel_pos = sack_pt(0.16, 0.695, 0.05)
    # Tilt blade downward-left into the loam, handle up-right & slightly forward (+Z)
    t_rot = (math.radians(16), math.radians(-16), math.radians(-38))
    trm = vk.g2b_rot(t_rot).to_matrix()

    def tp(lx, ly, lz):
        pb = trm @ vk.g2b(lx, ly, lz)
        return (trowel_pos[0] + pb.x, trowel_pos[1] + pb.z, trowel_pos[2] - pb.y)

    # Cupped steel trowel scoop blade (slightly wider & prouder so blade + handle both pop at 64px)
    bm_spade = bmesh.new()
    rows_sp = []
    # Local Y goes from -0.22 (pointed tip buried in mound) to 0.0 (neck)
    prof_sp = [
        (-0.22, 0.012, 0.016),
        (-0.16, 0.072, 0.026),
        (-0.08, 0.094, 0.028),
        (-0.01, 0.074, 0.018),
        (0.02, 0.026, 0.009),
    ]
    for ly, hw, cup in prof_sp:
        pts_x = (-hw, -hw * 0.48, 0.0, hw * 0.48, hw)
        row_t, row_b = [], []
        for px in pts_x:
            u = abs(px) / max(hw, 1e-4)
            cz = cup * (u ** 1.6)
            row_t.append(bm_spade.verts.new(vk.g2b(px, ly, cz + 0.009)))
            row_b.append(bm_spade.verts.new(vk.g2b(px, ly, cz - 0.009)))
        rows_sp.append((row_t, row_b))
    for i in range(len(rows_sp) - 1):
        rt0, rb0 = rows_sp[i]
        rt1, rb1 = rows_sp[i + 1]
        for j in range(4):
            bm_spade.faces.new((rt0[j], rt0[j + 1], rt1[j + 1], rt1[j]))
            bm_spade.faces.new((rb0[j + 1], rb0[j], rb1[j], rb1[j + 1]))
        bm_spade.faces.new((rb0[0], rt0[0], rt1[0], rb1[0]))
        bm_spade.faces.new((rt0[4], rb0[4], rb1[4], rt1[4]))
    for j in range(4):
        bm_spade.faces.new((rows_sp[0][1][j], rows_sp[0][1][j + 1], rows_sp[0][0][j + 1], rows_sp[0][0][j]))
        bm_spade.faces.new((rows_sp[-1][0][j], rows_sp[-1][0][j + 1], rows_sp[-1][1][j + 1], rows_sp[-1][1][j]))
    for v in bm_spade.verts:
        v.co = trm @ v.co + vk.g2b(*trowel_pos)
    vk._new_obj("TrowelBlade", bm_spade, (0, 0, 0), (0, 0, 0), "C8D7E8", shade_top=1.10, shade_bot=0.76, smooth=True)

    # Tiny soil crumb resting on the trowel blade
    vk.add_sphere((0.042, 0.025, 0.036), tp(0.0, -0.10, 0.014), "AB6338", seg=7, rings=4, noise=0.15, seed=99, smooth=False)

    # Steel tang + Brass ferrule + Turned warm-wood & coral handle
    vk.add_cyl(0.015, 0.015, 0.075, tp(0.0, 0.045, 0.0), "9EB0C4", seg=10, rot_g=t_rot, bevel_caps=0.002)
    vk.add_cyl(0.025, 0.022, 0.045, tp(0.0, 0.095, 0.0), "StarBrass", seg=14, rot_g=t_rot, bevel_caps=0.005)
    handle_prof = [
        (0.115, 0.024),
        (0.145, 0.034),
        (0.205, 0.040),
        (0.265, 0.044),
        (0.295, 0.036),
    ]
    vk.add_lathe(handle_prof, trowel_pos, "honey_wood", seg=14, rot_g=t_rot)
    # Coral grip cap with ivory hanging loop eyelet so trowel handle pops at 64px!
    vk.add_sphere((0.038, 0.032, 0.038), tp(0.0, 0.305, 0.0), "FF8061", seg=12, rings=8, rot_g=t_rot)

    return _normalize_to_unit_cube("ui_loam", target_span=0.92)


def _cropland_ground_y(gx, gz):
    """Sloped diorama terrain: noticeably higher at the back (-Z) and lower at the front (+Z)."""
    # Map gz from [-0.39, +0.39] -> u in [0 (back), 1 (front)]
    u = max(0.0, min(1.0, (gz + 0.39) / 0.78))
    return 0.335 - 0.185 * u  # back=0.335m, front=0.150m


def build_ui_cropland():
    """ui_cropland: Rustic log-fenced farmland diorama with front gate gap, ridges, sparse sprouts, front lower than back."""
    vk.clear_scene()

    # 1. Sloped earth cutaway diorama base (flat Y=0.000 bottom, higher back, lower front)
    # Footprint X in [-0.44, +0.44], Z in [-0.39, +0.39]
    nx, nz = 18, 16
    xs = [-0.44 + 0.88 * (i / nx) for i in range(nx + 1)]
    zs = [-0.39 + 0.78 * (j / nz) for j in range(nz + 1)]

    # Top earth & grass border mesh (green grass along outer ~0.07m perimeter, tilled earth interior)
    bm_terr = bmesh.new()
    grid_t = []
    for gz in zs:
        row = []
        for gx in xs:
            gy = _cropland_ground_y(gx, gz)
            # Subtle perimeter bevel drop at very edge
            edge = max(abs(gx) / 0.44, abs(gz) / 0.39)
            if edge > 0.94:
                gy -= 0.014
            row.append(bm_terr.verts.new(vk.g2b(gx, gy, gz)))
        grid_t.append(row)
    for j in range(nz):
        for i in range(nx):
            bm_terr.faces.new((grid_t[j][i], grid_t[j + 1][i], grid_t[j + 1][i + 1], grid_t[j][i + 1]))

    bmesh.ops.recalc_face_normals(bm_terr, faces=bm_terr.faces)
    for f in bm_terr.faces:
        if f.normal.z < 0.0:
            f.normal_flip()
    uv = bm_terr.loops.layers.uv.verify()
    for f in bm_terr.faces:
        for lp in f.loops:
            lp[uv].uv = (lp.vert.co.x + 0.5, lp.vert.co.y + 0.5)
    vk._PART_COUNTER += 1
    m_terr = bpy.data.meshes.new(f"CropTerrace_{vk._PART_COUNTER}_M")
    bm_terr.to_mesh(m_terr)
    bm_terr.free()
    m_terr.materials.append(vk.get_material("Pigment"))
    attr_t = m_terr.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    for poly in m_terr.polygons:
        poly.use_smooth = True
        cx, gz_c = poly.center.x, -poly.center.y
        is_path = (abs(cx) < 0.13 and gz_c > 0.24)
        is_grass = (not is_path) and (abs(cx) > 0.34 or gz_c < -0.29 or gz_c > 0.29)
        col = vk.hex_to_linear("72AA4C" if is_grass else "874A28")
        for li in poly.loop_indices:
            attr_t.data[li].color = col
    o_terr = bpy.data.objects.new(f"CropTerrace_{vk._PART_COUNTER}", m_terr)
    bpy.context.collection.objects.link(o_terr)

    # Cutaway sloped earth walls down to flat Y = 0.000
    bm_wall = bmesh.new()
    ring_pts = (
        [(xs[i], zs[0]) for i in range(nx)]
        + [(xs[-1], zs[j]) for j in range(nz)]
        + [(xs[i], zs[-1]) for i in range(nx, 0, -1)]
        + [(xs[0], zs[j]) for j in range(nz, 0, -1)]
    )
    top_r, bot_r = [], []
    for gx, gz in ring_pts:
        gy = _cropland_ground_y(gx, gz) - 0.014
        top_r.append(bm_wall.verts.new(vk.g2b(gx, gy, gz)))
        bot_r.append(bm_wall.verts.new(vk.g2b(gx, 0.000, gz)))
    for i in range(len(ring_pts)):
        ni = (i + 1) % len(ring_pts)
        bm_wall.faces.new((top_r[i], bot_r[i], bot_r[ni], top_r[ni]))
    bm_wall.faces.new(list(reversed(bot_r)))
    vk._new_obj("DioramaWall", bm_wall, (0, 0, 0), (0, 0, 0), "6E3F24", smooth=False)

    # 2. Front entrance stone slabs inside the front fence gap
    for k, gz_st in enumerate((0.365, 0.275)):
        gy_st = _cropland_ground_y(0.0, gz_st)
        vk.add_box((0.18 - k * 0.03, 0.032, 0.085), (0.0, gy_st + 0.012, gz_st), "stone" if k == 0 else "stone_mid", rot_g=(0.22, (k - 0.5) * 0.12, 0), bevel=0.010)

    # 3. 4 bold sculpted tilled soil ridges sloping down toward +Z front (clear furrows at 64px!)
    ridge_xs = (-0.21, -0.07, 0.07, 0.21)
    for ridx, rx in enumerate(ridge_xs):
        bm_r = bmesh.new()
        nu, nv = 12, 8
        grid_r = []
        for iu in range(nu + 1):
            gz = -0.265 + 0.52 * (iu / nu)
            z_env = math.sin((iu / nu) * math.pi) ** 0.42
            row = []
            for iv in range(nv + 1):
                fv = (iv / nv) * 2.0 - 1.0  # -1..+1 across ridge width
                gx = rx + fv * 0.056
                base_y = _cropland_ground_y(gx, gz)
                ridge_h = 0.062 * z_env * (math.cos(fv * math.pi * 0.5) ** 1.15)
                row.append(bm_r.verts.new(vk.g2b(gx, base_y + ridge_h, gz)))
            grid_r.append(row)
        for iu in range(nu):
            for iv in range(nv):
                bm_r.faces.new((grid_r[iu][iv], grid_r[iu + 1][iv], grid_r[iu + 1][iv + 1], grid_r[iu][iv + 1]))
        vk._new_obj("SoilRidge", bm_r, (0, 0, 0), (0, 0, 0), "BA7244" if ridx % 2 == 0 else "AD6539", shade_top=1.10, shade_bot=0.78, smooth=True)

    # 4. Sparse fresh green seedlings (零星嫩苗 — 6 crisp 2-leaf sprouts across ridges)
    sprouts = [
        (-0.21, -0.15, 1.05, 0.2),
        (-0.21, 0.09, 0.92, 1.4),
        (-0.07, -0.02, 1.12, 0.8),
        (0.07, -0.17, 0.98, 2.2),
        (0.07, 0.12, 1.08, -0.5),
        (0.21, -0.05, 1.00, 1.1),
    ]
    for sx, sz, sc, syaw in sprouts:
        sy = _cropland_ground_y(sx, sz) + 0.055
        vk.add_cyl(0.013 * sc, 0.009 * sc, 0.060 * sc, (sx, sy + 0.024 * sc, sz), "46A852", seg=7, bevel_caps=0.0)
        vk.add_leaf_3d((sx, sy + 0.048 * sc, sz), syaw, 0.42, 0.090 * sc, 0.054 * sc, 0.015 * sc, 0.14, "7AE052", seg_len=3)
        vk.add_leaf_3d((sx, sy + 0.048 * sc, sz), syaw + 2.85, 0.48, 0.082 * sc, 0.048 * sc, 0.014 * sc, 0.14, "42A356", seg_len=3)

    # 5. Outer rustic log fence (外圈原木栏) — taller at back (-Z), stepping lower at front (+Z), open front doorway!
    def add_fence_post(px, pz, height_above_ground, radius=0.036):
        gy = _cropland_ground_y(px, pz)
        y_bot = gy - 0.03
        y_top = gy + height_above_ground
        h = y_top - y_bot
        yc = 0.5 * (y_bot + y_top)
        vk.add_cyl(radius * 1.04, radius * 0.96, h, (px, yc, pz), "oak", seg=10, bevel_caps=0.006)
        vk.add_cyl(radius * 0.84, radius * 0.82, 0.014, (px, y_top + 0.004, pz), "cedar", seg=10, bevel_caps=0.003)

    def add_rail(p0_xz, p1_xz, frac_h0, frac_h1, r_rail=0.022, col="honey_wood"):
        x0, z0 = p0_xz
        x1, z1 = p1_xz
        y0 = _cropland_ground_y(x0, z0) + frac_h0
        y1 = _cropland_ground_y(x1, z1) + frac_h1
        vk.add_tube_path([(x0, y0, z0), (x1, y1, z1)], r_rail, col, seg=8, cap_ends=True)

    # Back row (-Z = -0.355): tall protective timber fence
    back_xs = (-0.39, -0.14, 0.14, 0.39)
    for bx in back_xs:
        add_fence_post(bx, -0.355, 0.275, radius=0.038)
    add_rail((-0.39, -0.355), (0.39, -0.355), 0.115, 0.115, r_rail=0.023, col="oak")
    add_rail((-0.39, -0.355), (0.39, -0.355), 0.215, 0.215, r_rail=0.024, col="honey_wood")

    # Side rows (left X=-0.39, right X=+0.39): stepping lower from back (-0.355) -> mid (-0.11, +0.13) -> front (+0.355)
    side_z_h = [(-0.115, 0.235), (0.125, 0.200), (0.355, 0.175)]
    for sx in (-0.39, 0.39):
        for sz, sh in side_z_h:
            add_fence_post(sx, sz, sh, radius=0.035)
        add_rail((sx, -0.355), (sx, 0.355), 0.110, 0.075, r_rail=0.022, col="oak")
        add_rail((sx, -0.355), (sx, 0.355), 0.210, 0.138, r_rail=0.023, col="honey_wood")

    # Front gate posts & short low wings (Z = +0.355), leaving wide clear center doorway X in [-0.15, +0.15]!
    for gx_gate in (-0.155, 0.155):
        add_fence_post(gx_gate, 0.355, 0.195, radius=0.040)
    # Left & right low front fence rails stopping cleanly at gate posts
    add_rail((-0.39, 0.355), (-0.155, 0.355), 0.075, 0.075, r_rail=0.021, col="oak")
    add_rail((-0.39, 0.355), (-0.155, 0.355), 0.138, 0.138, r_rail=0.022, col="honey_wood")
    add_rail((0.155, 0.355), (0.39, 0.355), 0.075, 0.075, r_rail=0.021, col="oak")
    add_rail((0.155, 0.355), (0.39, 0.355), 0.138, 0.138, r_rail=0.022, col="honey_wood")

    return _normalize_to_unit_cube("ui_cropland", target_span=0.92)


if __name__ == "__main__":
    build_field_tile(watered=False)
    build_field_tile(watered=True)
    build_ui_loam()
    build_ui_cropland()
    print("[GROUP N BUILD COMPLETE]")

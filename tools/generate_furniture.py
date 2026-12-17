"""
Headless Blender 5.2.4 script for V2 Cutaway Dollhouse high-craft stylized furniture GLBs:
  - assets/furniture/bed.glb    (Bed + plush 2-tone bedding + nightstand + warm bedside lamp)
  - assets/furniture/desk.glb   (Schale-style white/maple desk + monitor + notebook + lamp + chair)
  - assets/furniture/fridge.glb (Retro mint double-door fridge + wooden sideboard + coffee machine + pudding)
  - assets/furniture/sofa.glb   (Subsurf plush apricot-pink 2-seater sofa + throw pillows + round oak coffee table + mug/magazine)

Conventions:
  - Origin at bottom center (0, 0, 0)
  - Blender Z-up -> glTF/Godot Y-up (export_yup=True)
  - Blender -Y front -> glTF/Godot +Z front
  - Clean matte stylized PBR materials (roughness 0.78~0.92, gentle metallic accents only on hardware)
"""

import os
import sys
import math
import bpy
import bmesh
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "furniture")
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb_to_linear(c):
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def make_material(name, hex_rgb, roughness=0.84, metallic=0.0, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    if mat.node_tree is None:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    r = srgb_to_linear(((hex_rgb >> 16) & 0xFF) / 255.0)
    g = srgb_to_linear(((hex_rgb >> 8) & 0xFF) / 255.0)
    b = srgb_to_linear((hex_rgb & 0xFF) / 255.0)
    bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (r, g, b, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def set_smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True


def create_beveled_box(name, size, center, mat, bevel_width=0.025, segments=3, rot=(0, 0, 0), subsurf=0):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)

    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    if bevel_width > 0.0:
        max_b = min(sx, sy, sz) * 0.46
        bw = min(bevel_width, max_b)
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bw,
            segments=segments,
            affect="EDGES",
            clamp_overlap=True,
        )
    bm.to_mesh(mesh)
    bm.free()

    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    if subsurf > 0:
        mod = obj.modifiers.new(name="Subsurf", type="SUBSURF")
        mod.levels = subsurf
        mod.render_levels = subsurf
    set_smooth(obj)
    return obj


def create_plush_cushion(name, size, center, mat, rot=(0, 0, 0), subsurf_levels=2, bevel_ratio=0.22):
    """Creates a soft pillowy rounded cushion with subtle puffed center using Bevel + Subdivision."""
    sx, sy, sz = size
    bw = min(sx, sy, sz) * bevel_ratio
    obj = create_beveled_box(name, size, center, mat, bevel_width=bw, segments=2, rot=rot, subsurf=subsurf_levels)
    return obj


def create_cylinder(name, radius_bottom, radius_top, depth, center, mat, vertices=24, rot=(0, 0, 0), bevel_caps=0.0):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)

    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=vertices,
        radius1=radius_bottom,
        radius2=radius_top,
        depth=depth,
    )
    if bevel_caps > 0.0:
        cap_edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 0.001]
        if cap_edges:
            bmesh.ops.bevel(bm, geom=cap_edges, offset=bevel_caps, segments=2, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()

    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    set_smooth(obj)
    return obj


def create_uv_sphere(name, radii, center, mat, segments=24, rings=14, rot=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)

    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
    rx, ry, rz = radii
    for v in bm.verts:
        v.co.x *= rx
        v.co.y *= ry
        v.co.z *= rz
    bm.to_mesh(mesh)
    bm.free()

    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    set_smooth(obj)
    return obj


def _smoothstep(edge0, edge1, x):
    if abs(edge1 - edge0) < 1e-8:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def create_interactive_quilt(name, mat_sky, mat_ivory, nx=28, ny=32):
    """
    Creates a unified double-sided thick plush duvet mesh ('QuiltInteractive') with NO modifiers
    and 2 calibrated glTF Morph Targets (Shape Keys):
      - Basis       : Neatly flattened duvet over mattress (X in [-0.575, 0.575], Y in [-0.92, 0.24])
      - QuiltOpen   : Smooth 180-deg diagonal fold peeling back the right/upper sleeping corner,
                      flipping the ivory underside face-up onto the lower-left quilt surface
      - QuiltTucked : Pulled up & gently puffed over the sleeping body channel (peak Z=0.785m,
                      collar arch Z~0.725m cleanly below chin, sides & foot tucked flush)
    Material slots:
      - Slot 0: QuiltMistBlue (top surface Y < 0.10 & lower perimeter seam)
      - Slot 1: QuiltIvory    (entire bottom lining & folded collar cuff Y >= 0.10)
    """
    x_min, x_max = -0.575, 0.575
    y_min, y_max = -0.92, 0.24

    def basis_profile(x, y):
        tx = (x - x_min) / (x_max - x_min)
        ty = (y - y_min) / (y_max - y_min)
        ax = abs(x) / x_max
        ex = _smoothstep(1.0, 0.78, ax)
        ey = _smoothstep(0.0, 0.12, ty) * _smoothstep(1.0, 0.88, ty)
        edge_puff = ex * ey

        # Soft edge drape over rounded mattress corners
        drape_x = 0.022 * (_smoothstep(0.84, 1.0, ax) ** 1.5)
        drape_y = 0.012 * (_smoothstep(0.08, 0.0, ty) ** 1.5)
        z_bot = 0.566 - drape_x - drape_y

        # Folded ivory collar cuff thickening at Y in [0.10, 0.24]
        cuff_u = max(0.0, min(1.0, (y - 0.09) / 0.15))
        cuff_bump = math.sin(cuff_u * math.pi) * ex if y >= 0.09 else 0.0

        # Subtle organic quilted fluff variation
        tuft = 0.0035 * math.sin(tx * math.pi * 4.0) * math.sin(ty * math.pi * 4.0) * edge_puff

        thick = 0.018 + 0.036 * (0.45 + 0.55 * edge_puff) + 0.013 * cuff_bump + tuft
        z_top = z_bot + thick
        z_mid = 0.5 * (z_bot + z_top)
        half_t = 0.5 * thick
        return z_mid, half_t

    def eval_basis(x, y, layer_s, rim_ox=0.0, rim_oy=0.0):
        z_mid, half_t = basis_profile(x, y)
        return Vector((x + rim_ox, y + rim_oy, z_mid + layer_s * half_t))

    # Diagonal fold line unit normal: u = (x + 0.16) * 0.74 + (y + 0.26) * 0.67
    f_len = math.hypot(0.74, 0.67)
    fnx, fny = 0.74 / f_len, 0.67 / f_len
    fp0x, fp0y = -0.16, -0.26

    def eval_open(x, y, layer_s, rim_ox=0.0, rim_oy=0.0):
        px = x + rim_ox
        py = y + rim_oy
        z_mid, half_t = basis_profile(x, y)
        h_off = layer_s * half_t

        u = (px - fp0x) * fnx + (py - fp0y) * fny
        if u <= 0.0:
            # Subtle fabric crease settle just next to fold line
            settle = -0.004 * _smoothstep(-0.14, 0.0, u)
            return Vector((px, py, z_mid + h_off + settle))

        u_bend = 0.105
        h_lift = 0.076  # Flipped mid-plane at ~0.669m -> underside ~0.640m > underlying top 0.622m
        r_x = 0.038     # > max half_t (~0.033m) so inner curve never pinches or self-intersects

        if u < u_bend:
            f = u / u_bend
            theta = math.pi * f
            s_along = r_x * math.sin(theta)
            dz_center = 0.5 * h_lift * (1.0 - math.cos(theta))
        else:
            theta = math.pi
            u_past = u - u_bend
            # Gather fabric slack so the folded corner stays neatly atop the lower-left quilt & clears the footboard
            s_along = -u_past * 0.78
            arch = 0.011 * math.sin(min(u_past / 0.56, 1.0) * math.pi)
            dz_center = h_lift + arch

        ds = s_along - u
        # True 3D bend: rotate thickness offset continuously by theta (ivory bottom -> face UP!)
        out_x = px + ds * fnx - math.sin(theta) * fnx * h_off
        out_y = py + ds * fny - math.sin(theta) * fny * h_off
        # Keep folded tip safely clear of footboard inner face (Y_bl = -0.922)
        if out_y < -0.905:
            out_y = -0.905 - (out_y + 0.905) * 0.15
        out_z = z_mid + dz_center + math.cos(theta) * h_off
        return Vector((out_x, out_y, out_z))

    def eval_tucked(x, y, layer_s, rim_ox=0.0, rim_oy=0.0):
        px = x + rim_ox
        py = y + rim_oy
        z_mid, half_t = basis_profile(x, y)

        x_c = -0.04
        dx = x - x_c
        abs_dx = abs(dx)

        # Gaussian body mound (sigma_x = 0.27) smoothly tucked to mattress past |x - x_c| > 0.36
        gx = math.exp(-0.5 * ((dx / 0.27) ** 2))
        side_tuck = _smoothstep(0.50, 0.30, abs_dx)
        lat = gx * side_tuck

        # Longitudinal body envelope: flat at footboard (Y < -0.68), full dome over legs/torso,
        # gentle chest collar arch at Y in [0.12, 0.22] (~0.755m, 7cm+ above torso & strictly below chin)
        foot_up = _smoothstep(-0.72, -0.32, y)
        collar_scale = 1.0 - 0.245 * _smoothstep(0.02, 0.22, y)
        mound = lat * foot_up * collar_scale

        # Peak top height Z_bl = 0.818m at torso center (Basis top 0.622m + 0.196m lift = 0.818m)
        lift = 0.196 * mound

        # Gently tuck peripheral side edges & footboard flush onto mattress top (Z_bl ~ 0.570m)
        periph = 1.0 - lat * foot_up
        edge_press = -0.010 * periph * _smoothstep(0.32, 0.52, abs_dx)
        foot_press = -0.008 * _smoothstep(-0.62, -0.82, y)

        # Realistic lateral draw-in when blanket tents over the sleeping figure
        draw_in = -math.copysign(0.024, dx) * _smoothstep(0.18, 0.52, abs_dx) * foot_up if abs_dx > 0.01 else 0.0

        # Preserve full fluffy duvet thickness over body, slightly sleeker at tucked edges
        tucked_half_t = half_t * (0.94 + 0.08 * mound)
        out_x = px + draw_in
        out_y = py
        out_z = z_mid + lift + edge_press + foot_press + layer_s * tucked_half_t
        return Vector((out_x, out_y, out_z))

    # Build watertight closed double-sided grid + rounded mid-seam rim in bmesh
    bm = bmesh.new()
    vert_specs = []  # parallel list of (x, y, layer_s, rim_ox, rim_oy) in exact vertex index order

    top_grid = [[None] * (nx + 1) for _ in range(ny + 1)]
    bot_grid = [[None] * (nx + 1) for _ in range(ny + 1)]

    for j in range(ny + 1):
        y = y_min + (y_max - y_min) * (j / ny)
        for i in range(nx + 1):
            x = x_min + (x_max - x_min) * (i / nx)
            v = bm.verts.new(eval_basis(x, y, 1.0))
            top_grid[j][i] = v
            vert_specs.append((x, y, 1.0, 0.0, 0.0))

    for j in range(ny + 1):
        y = y_min + (y_max - y_min) * (j / ny)
        for i in range(nx + 1):
            x = x_min + (x_max - x_min) * (i / nx)
            v = bm.verts.new(eval_basis(x, y, -1.0))
            bot_grid[j][i] = v
            vert_specs.append((x, y, -1.0, 0.0, 0.0))

    # Build CCW perimeter ring indices (South -> East -> North -> West)
    perim_coords = []
    for i in range(nx):
        perim_coords.append((i, 0))
    for j in range(ny):
        perim_coords.append((nx, j))
    for i in range(nx, 0, -1):
        perim_coords.append((i, ny))
    for j in range(ny, 0, -1):
        perim_coords.append((0, j))

    rim_verts = []
    rim_out_bulge = 0.011
    for (i, j) in perim_coords:
        x = x_min + (x_max - x_min) * (i / nx)
        y = y_min + (y_max - y_min) * (j / ny)
        ox = -1.0 if i == 0 else (1.0 if i == nx else 0.0)
        oy = -1.0 if j == 0 else (1.0 if j == ny else 0.0)
        olen = math.hypot(ox, oy)
        rox = (ox / olen) * rim_out_bulge if olen > 0.0 else 0.0
        roy = (oy / olen) * rim_out_bulge if olen > 0.0 else 0.0
        v = bm.verts.new(eval_basis(x, y, 0.0, rox, roy))
        rim_verts.append(v)
        vert_specs.append((x, y, 0.0, rox, roy))

    bm.verts.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    def assign_face_uvs(face):
        for loop in face.loops:
            vx, vy, _ls, _rox, _roy = vert_specs[loop.vert.index]
            u_coord = (vx - x_min) / (x_max - x_min)
            v_coord = (vy - y_min) / (y_max - y_min)
            loop[uv_layer].uv = (u_coord, v_coord)

    # Top surface quads (+Z normal): Ivory collar for Y >= 0.10, Mist Blue below
    for j in range(ny):
        y_mid_cell = y_min + (y_max - y_min) * ((j + 0.5) / ny)
        mat_idx = 1 if y_mid_cell >= 0.10 else 0
        for i in range(nx):
            f = bm.faces.new((top_grid[j][i], top_grid[j][i + 1], top_grid[j + 1][i + 1], top_grid[j + 1][i]))
            f.material_index = mat_idx
            f.smooth = True
            assign_face_uvs(f)

    # Bottom surface quads (-Z normal): 100% Warm Ivory lining
    for j in range(ny):
        for i in range(nx):
            f = bm.faces.new((bot_grid[j][i], bot_grid[j + 1][i], bot_grid[j + 1][i + 1], bot_grid[j][i + 1]))
            f.material_index = 1
            f.smooth = True
            assign_face_uvs(f)

    # Rounded perimeter side quads (outward normals)
    p_count = len(perim_coords)
    for k in range(p_count):
        k_next = (k + 1) % p_count
        i0, j0 = perim_coords[k]
        i1, j1 = perim_coords[k_next]
        y_mid_edge = y_min + (y_max - y_min) * (0.5 * (j0 + j1) / ny)
        side_mat = 1 if y_mid_edge >= 0.10 else 0

        f_up = bm.faces.new((rim_verts[k], rim_verts[k_next], top_grid[j1][i1], top_grid[j0][i0]))
        f_up.material_index = side_mat
        f_up.smooth = True
        assign_face_uvs(f_up)

        f_dn = bm.faces.new((bot_grid[j0][i0], bot_grid[j1][i1], rim_verts[k_next], rim_verts[k]))
        f_dn.material_index = side_mat
        f_dn.smooth = True
        assign_face_uvs(f_dn)

    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector((0.0, 0.0, 0.0))
    obj.data.materials.append(mat_sky)    # Slot 0: QuiltMistBlue
    obj.data.materials.append(mat_ivory)  # Slot 1: QuiltIvory
    set_smooth(obj)

    # Create Basis + 2 Morph Target Shape Keys (no modifiers attached so export keeps all targets intact!)
    obj.shape_key_add(name="Basis", from_mix=False)

    sk_open = obj.shape_key_add(name="QuiltOpen", from_mix=False)
    sk_open.value = 0.0
    for idx, (vx, vy, ls, rox, roy) in enumerate(vert_specs):
        sk_open.data[idx].co = eval_open(vx, vy, ls, rox, roy)

    sk_tucked = obj.shape_key_add(name="QuiltTucked", from_mix=False)
    sk_tucked.value = 0.0
    for idx, (vx, vy, ls, rox, roy) in enumerate(vert_specs):
        sk_tucked.data[idx].co = eval_tucked(vx, vy, ls, rox, roy)

    return obj


def _bevel_axis_coords(half_len, fillet_r, n_mid, n_bev=3):
    """Generates sorted 1D coordinates in [-half_len, +half_len] with extra density inside fillet zones."""
    inner = max(0.0, half_len - fillet_r)
    pts = []
    for k in range(n_bev):
        t = k / n_bev
        pts.append(-half_len + fillet_r * t)
    for k in range(n_mid + 1):
        t = k / n_mid
        pts.append(-inner + (2.0 * inner) * t)
    for k in range(1, n_bev + 1):
        t = k / n_bev
        pts.append(inner + fillet_r * t)
    return pts


def create_deformable_mattress(name, mat):
    """
    Creates a modifier-free, UV-mapped, smoothly rounded subdivided mattress mesh ('Mattress')
    with top surface Z_bl = 0.565m and a calibrated Shape Key 'MattressIndented' (-0.024m sag
    at torso/hip zone x=-0.04, y_bl=0.06, sigma_x=0.26, sigma_y=0.42 -> Z_bl=0.541m).
    """
    cx, cy, cz = 0.0, -0.01, 0.4475
    hx, hy, hz = 0.56, 0.92, 0.1175  # Z_bl in [0.330, 0.565], X in [-0.56, 0.56], Y in [-0.93, 0.91]
    fillet_r = 0.042

    xs = _bevel_axis_coords(hx, fillet_r, n_mid=22, n_bev=3)
    ys = _bevel_axis_coords(hy, fillet_r, n_mid=36, n_bev=3)
    zs = _bevel_axis_coords(hz, fillet_r, n_mid=2, n_bev=3)
    nx, ny, nz = len(xs) - 1, len(ys) - 1, len(zs) - 1

    core_x = hx - fillet_r
    core_y = hy - fillet_r
    core_z = hz - fillet_r

    bm = bmesh.new()
    vert_map = {}
    vert_local_coords = []

    def get_vert(ix, iy, iz):
        key = (ix, iy, iz)
        v = vert_map.get(key)
        if v is not None:
            return v
        lx, ly, lz = xs[ix], ys[iy], zs[iz]
        qx = max(-core_x, min(core_x, lx))
        qy = max(-core_y, min(core_y, ly))
        qz = max(-core_z, min(core_z, lz))
        dx, dy, dz = lx - qx, ly - qy, lz - qz
        dlen = math.sqrt(dx * dx + dy * dy + dz * dz)
        if dlen > fillet_r and dlen > 1e-7:
            s = fillet_r / dlen
            lx = qx + dx * s
            ly = qy + dy * s
            lz = qz + dz * s
        v = bm.verts.new((lx, ly, lz))
        vert_map[key] = v
        vert_local_coords.append((lx, ly, lz))
        return v

    # Top (+Z) & Bottom (-Z)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((get_vert(i, j, nz), get_vert(i + 1, j, nz), get_vert(i + 1, j + 1, nz), get_vert(i, j + 1, nz)))
            bm.faces.new((get_vert(i, j, 0), get_vert(i, j + 1, 0), get_vert(i + 1, j + 1, 0), get_vert(i + 1, j, 0)))

    # Front (-Y) & Back (+Y)
    for k in range(nz):
        for i in range(nx):
            bm.faces.new((get_vert(i, 0, k), get_vert(i + 1, 0, k), get_vert(i + 1, 0, k + 1), get_vert(i, 0, k + 1)))
            bm.faces.new((get_vert(i, ny, k), get_vert(i, ny, k + 1), get_vert(i + 1, ny, k + 1), get_vert(i + 1, ny, k)))

    # Right (+X) & Left (-X)
    for k in range(nz):
        for j in range(ny):
            bm.faces.new((get_vert(nx, j, k), get_vert(nx, j + 1, k), get_vert(nx, j + 1, k + 1), get_vert(nx, j, k + 1)))
            bm.faces.new((get_vert(0, j, k), get_vert(0, j, k + 1), get_vert(0, j + 1, k + 1), get_vert(0, j + 1, k)))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()

    uv_layer = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        face.smooth = True
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u = (co.x + hx) / (2.0 * hx)
                v = (co.y + hy) / (2.0 * hy)
            elif ax >= ay:
                u = (co.y + hy) / (2.0 * hy)
                v = (co.z + hz) / (2.0 * hz)
            else:
                u = (co.x + hx) / (2.0 * hx)
                v = (co.z + hz) / (2.0 * hz)
            loop[uv_layer].uv = (u, v)

    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector((cx, cy, cz))
    obj.data.materials.append(mat)
    set_smooth(obj)

    obj.shape_key_add(name="Basis", from_mix=False)
    sk_indent = obj.shape_key_add(name="MattressIndented", from_mix=False)
    sk_indent.value = 0.0

    for idx, (lx, ly, lz) in enumerate(vert_local_coords):
        wx = cx + lx
        wy = cy + ly
        wz = cz + lz
        top_w = _smoothstep(0.45, 0.545, wz)
        g = math.exp(-0.5 * (((wx - (-0.04)) / 0.26) ** 2 + ((wy - 0.06) / 0.42) ** 2))
        edge_fade = (
            _smoothstep(0.555, 0.42, abs(wx))
            * _smoothstep(-0.92, -0.74, wy)
            * _smoothstep(0.90, 0.72, wy)
        )
        dz = -0.024 * g * top_w * edge_fade
        sk_indent.data[idx].co = Vector((lx, ly, lz + dz))

    return obj


def create_deformable_pillow(name, mat):
    """
    Creates a pole-free, modifier-free, UV-mapped plush bed pillow ('PillowMain') placed at
    Blender (-0.04, +0.62, 0.585) with radii (0.36, 0.21, 0.080), unoccupied top Z_bl = 0.665m.
    Bakes Shape Key 'PillowIndented':
      - Smooth head hollow centered at (x=-0.04, y_bl=0.54), sigma=(0.16, 0.14) down to Z_bl=0.580m
      - Gentle outward/upward cradle puff on left/right & headboard outer margins up to Z_bl=0.688m
    """
    cx, cy, cz = -0.04, 0.62, 0.585
    rx, ry, rz_top, rz_bot = 0.36, 0.21, 0.080, 0.032

    nx, ny, nz = 28, 18, 8
    bm = bmesh.new()
    vert_map = {}
    vert_info = []  # parallel list of (px, py, pz, sx, sy, sz)

    def get_vert(ix, iy, iz):
        key = (ix, iy, iz)
        v = vert_map.get(key)
        if v is not None:
            return v
        u = -1.0 + 2.0 * (ix / nx)
        vv = -1.0 + 2.0 * (iy / ny)
        w = -1.0 + 2.0 * (iz / nz)
        u2, v2, w2 = u * u, vv * vv, w * w
        sx = u * math.sqrt(max(0.0, 1.0 - 0.5 * v2 - 0.5 * w2 + (v2 * w2) / 3.0))
        sy = vv * math.sqrt(max(0.0, 1.0 - 0.5 * u2 - 0.5 * w2 + (u2 * w2) / 3.0))
        sz = w * math.sqrt(max(0.0, 1.0 - 0.5 * u2 - 0.5 * v2 + (u2 * v2) / 3.0))

        # Gently plump rectangular-pillow silhouette in XY while keeping C1-smooth dome top & snug underside
        px = rx * math.copysign(abs(sx) ** 0.88, sx)
        py = ry * math.copysign(abs(sy) ** 0.88, sy)
        pz = (rz_top * sz) if sz >= 0.0 else (rz_bot * sz)

        v = bm.verts.new((px, py, pz))
        vert_map[key] = v
        vert_info.append((px, py, pz, sx, sy, sz))
        return v

    # Top (+Z) & Bottom (-Z)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((get_vert(i, j, nz), get_vert(i + 1, j, nz), get_vert(i + 1, j + 1, nz), get_vert(i, j + 1, nz)))
            bm.faces.new((get_vert(i, j, 0), get_vert(i, j + 1, 0), get_vert(i + 1, j + 1, 0), get_vert(i + 1, j, 0)))

    # Front (-Y) & Back (+Y)
    for k in range(nz):
        for i in range(nx):
            bm.faces.new((get_vert(i, 0, k), get_vert(i + 1, 0, k), get_vert(i + 1, 0, k + 1), get_vert(i, 0, k + 1)))
            bm.faces.new((get_vert(i, ny, k), get_vert(i, ny, k + 1), get_vert(i + 1, ny, k + 1), get_vert(i + 1, ny, k)))

    # Right (+X) & Left (-X)
    for k in range(nz):
        for j in range(ny):
            bm.faces.new((get_vert(nx, j, k), get_vert(nx, j + 1, k), get_vert(nx, j + 1, k + 1), get_vert(nx, j, k + 1)))
            bm.faces.new((get_vert(0, j, k), get_vert(0, j, k + 1), get_vert(0, j + 1, k + 1), get_vert(0, j + 1, k)))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()

    uv_layer = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        face.smooth = True
        for loop in face.loops:
            co = loop.vert.co
            u_coord = (co.x + rx) / (2.0 * rx)
            v_coord = (co.y + ry) / (2.0 * ry)
            loop[uv_layer].uv = (u_coord, v_coord)

    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = Vector((cx, cy, cz))
    obj.data.materials.append(mat)
    set_smooth(obj)

    obj.shape_key_add(name="Basis", from_mix=False)
    sk_indent = obj.shape_key_add(name="PillowIndented", from_mix=False)
    sk_indent.value = 0.0

    hx_hollow, hy_hollow = -0.04, 0.54
    sig_x, sig_y = 0.16, 0.14

    for idx, (px, py, pz, sx, sy, sz) in enumerate(vert_info):
        wx = cx + px
        wy = cy + py
        wz = cz + pz

        dx_h = (wx - hx_hollow) / sig_x
        dy_h = (wy - hy_hollow) / sig_y
        r2_h = dx_h * dx_h + dy_h * dy_h
        r_h = math.sqrt(r2_h)
        g_hollow = math.exp(-0.5 * r2_h)

        top_w = _smoothstep(-0.12, 0.28, sz)
        bot_w = _smoothstep(0.05, -0.35, sz)

        # Smooth central head hollow down to Z_bl = 0.580m
        dz_hollow = min(0.0, 0.580 - wz) * g_hollow * top_w

        # Gentle volume-conserving cradle puff on left/right & headboard outer margins up to Z_bl ~ 0.688m
        rim_ring = _smoothstep(0.95, 1.55, r_h)
        not_front = _smoothstep(0.45, 0.60, wy)
        top_dome = _smoothstep(0.05, 0.55, sz)
        dz_rim = 0.056 * rim_ring * not_front * top_dome

        # Keep underside settled smoothly against depressed mattress with zero self-intersection
        dz_bot = -0.007 * g_hollow * bot_w

        # Subtle outward puff at sides & headboard rim
        out_w = rim_ring * not_front * _smoothstep(-0.20, 0.20, sz)
        dx_out = 0.016 * (px / rx) * out_w
        dy_out = 0.012 * max(0.0, py / ry) * out_w

        new_pz = pz + dz_hollow + dz_rim + dz_bot
        if sz >= 0.0:
            new_pz = max(new_pz, 0.576 - cz)

        sk_indent.data[idx].co = Vector((px + dx_out, py + dy_out, new_pz))

    return obj


def export_glb(filepath):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_morph=True,
        export_morph_normal=True,
        export_materials="EXPORT",
    )
    print(f"[Generated V2] {filepath}")


# ---------------------------------------------------------------------------
# 1. BED_01: Natural Oak Bed + Two-Tone Plush Quilt + Nightstand + Warm Bedside Lamp
#    Headboard at +Y (Godot -Z), Nightstand at +X side near headboard
# ---------------------------------------------------------------------------
def build_bed():
    clear_scene()
    m_wood = make_material("OakWood", 0xD7AE84, roughness=0.80)
    m_wood_accent = make_material("OakWarm", 0xC2946A, roughness=0.82)
    m_cream = make_material("SheetCream", 0xFAF6EF, roughness=0.90)
    m_quilt_sky = make_material("QuiltMistBlue", 0xA7CDE8, roughness=0.92)
    m_quilt_trim = make_material("QuiltIvory", 0xF3ECE2, roughness=0.92)
    m_pillow_butter = make_material("PillowButter", 0xF8E1A6, roughness=0.92)
    m_pillow_rose = make_material("PillowSakura", 0xF4BFC9, roughness=0.92)
    m_lamp_ceramic = make_material("LampBaseCream", 0xF4ECE1, roughness=0.72)
    m_lamp_shade = make_material("LampShadeWarm", 0xFFF2D6, roughness=0.82, emission_strength=0.65)
    m_brass = make_material("BrassSoft", 0xDFBE7A, roughness=0.40, metallic=0.55)
    m_clock = make_material("ClockMint", 0xB8DFD2, roughness=0.75)

    # Tapered oak legs
    for i, (lx, ly) in enumerate(((-0.52, -0.92), (0.52, -0.92), (-0.52, 0.92), (0.52, 0.92))):
        create_cylinder(f"BedLeg_{i}", 0.030, 0.042, 0.22, (lx, ly, 0.11), m_wood_accent)

    # Rounded bed base frame
    create_beveled_box("BedFrame", (1.22, 2.00, 0.17), (0.0, 0.0, 0.265), m_wood, bevel_width=0.035, segments=4)

    # Rounded oak headboard (+Y end) with gentle slat bars
    create_beveled_box("HeadboardMain", (1.24, 0.085, 0.78), (0.0, 0.96, 0.65), m_wood, bevel_width=0.04, segments=4)
    create_beveled_box("HeadboardInset", (1.06, 0.035, 0.50), (0.0, 0.915, 0.67), m_wood_accent, bevel_width=0.018, segments=3)
    # Soft upholstered cream headboard cushion
    create_plush_cushion("HeadboardPad", (1.02, 0.10, 0.42), (0.0, 0.87, 0.68), m_quilt_trim, subsurf_levels=2, bevel_ratio=0.25)

    # Low rounded footboard
    create_beveled_box("Footboard", (1.24, 0.075, 0.28), (0.0, -0.96, 0.37), m_wood, bevel_width=0.03, segments=4)

    # Deformable plush mattress (modifier-free, UV-mapped, Shape Key: MattressIndented)
    mattress_obj = create_deformable_mattress("Mattress", m_cream)

    # Unified double-sided interactive duvet with Basis / QuiltOpen / QuiltTucked shape keys
    quilt_obj = create_interactive_quilt("QuiltInteractive", m_quilt_sky, m_quilt_trim, nx=28, ny=32)

    # Deformable soft main pillow (modifier-free, UV-mapped, Shape Key: PillowIndented) + decorative accent pillow
    pillow_obj = create_deformable_pillow("PillowMain", m_pillow_butter)
    create_uv_sphere("PillowAccent", (0.21, 0.16, 0.095), (0.30, 0.48, 0.62), m_pillow_rose, segments=24, rings=14, rot=(0.12, 0.0, -0.38))

    # Print exact V3.6 bed surface calibration telemetry
    m_loc = mattress_obj.location
    m_basis_max_z = max(v.co.z + m_loc.z for v in mattress_obj.data.vertices)
    m_ind_key = mattress_obj.data.shape_keys.key_blocks["MattressIndented"]
    m_ind_center_z = min(
        (m_ind_key.data[i].co.z + m_loc.z)
        for i, v in enumerate(mattress_obj.data.vertices)
        if abs((v.co.x + m_loc.x) - (-0.04)) < 0.06 and abs((v.co.y + m_loc.y) - 0.06) < 0.06 and (v.co.z + m_loc.z) > 0.50
    )
    p_loc = pillow_obj.location
    p_basis_max_z = max(v.co.z + p_loc.z for v in pillow_obj.data.vertices)
    p_ind_key = pillow_obj.data.shape_keys.key_blocks["PillowIndented"]
    p_ind_max_z = max(d.co.z + p_loc.z for d in p_ind_key.data)
    p_ind_hollow_z = min(
        (p_ind_key.data[i].co.z + p_loc.z)
        for i, v in enumerate(pillow_obj.data.vertices)
        if abs((v.co.x + p_loc.x) - (-0.04)) < 0.05 and abs((v.co.y + p_loc.y) - 0.54) < 0.05 and v.co.z > 0.0
    )
    q_tuck_key = quilt_obj.data.shape_keys.key_blocks["QuiltTucked"]
    q_tuck_max_z = max(d.co.z for d in q_tuck_key.data)
    q_collar_z = max(
        d.co.z
        for i, d in enumerate(q_tuck_key.data)
        if abs(quilt_obj.data.vertices[i].co.x - (-0.04)) < 0.05 and abs(quilt_obj.data.vertices[i].co.y - 0.22) < 0.03
    )
    print(
        f"[Bed V3.6 Metrics] Mattress top={m_basis_max_z:.4f}m indented_center={m_ind_center_z:.4f}m | "
        f"Pillow top={p_basis_max_z:.4f}m hollow={p_ind_hollow_z:.4f}m rim_peak={p_ind_max_z:.4f}m | "
        f"QuiltTucked peak={q_tuck_max_z:.4f}m collar(y=0.22)={q_collar_z:.4f}m"
    )

    # --- Matching Nightstand + Warm Bedside Lamp on +X side near headboard ---
    nx, ny = 0.89, 0.74
    for i, (ox, oy) in enumerate(((-0.18, -0.17), (0.18, -0.17), (-0.18, 0.17), (0.18, 0.17))):
        create_cylinder(f"NightLeg_{i}", 0.016, 0.022, 0.12, (nx + ox, ny + oy, 0.06), m_wood_accent)
    create_beveled_box("NightstandBody", (0.46, 0.44, 0.42), (nx, ny, 0.32), m_wood, bevel_width=0.024, segments=3)
    create_beveled_box("NightDrawerTop", (0.40, 0.024, 0.16), (nx, ny - 0.222, 0.42), m_quilt_trim, bevel_width=0.008)
    create_beveled_box("NightDrawerBot", (0.40, 0.024, 0.16), (nx, ny - 0.222, 0.23), m_quilt_trim, bevel_width=0.008)
    create_uv_sphere("NightKnobTop", (0.016, 0.015, 0.016), (nx, ny - 0.242, 0.42), m_brass, segments=14, rings=10)
    create_uv_sphere("NightKnobBot", (0.016, 0.015, 0.016), (nx, ny - 0.242, 0.23), m_brass, segments=14, rings=10)

    # Warm-glow rounded bedside lamp
    create_uv_sphere("BedLampBase", (0.072, 0.072, 0.088), (nx + 0.03, ny + 0.03, 0.605), m_lamp_ceramic, segments=22, rings=14)
    create_cylinder("BedLampNeck", 0.012, 0.012, 0.08, (nx + 0.03, ny + 0.03, 0.70), m_brass)
    create_cylinder("BedLampShade", 0.125, 0.085, 0.165, (nx + 0.03, ny + 0.03, 0.79), m_lamp_shade, vertices=28, bevel_caps=0.008)

    # Cute mini round alarm clock on nightstand
    create_cylinder("AlarmClock", 0.042, 0.042, 0.028, (nx - 0.13, ny - 0.09, 0.572), m_clock, rot=(math.pi / 2, 0.0, 0.25), bevel_caps=0.006)

    export_glb(os.path.join(OUT_DIR, "bed.glb"))


# ---------------------------------------------------------------------------
# 2. DESK_01: Schale-Style Clean White & Maple Study Desk + Monitor + Lamp + Chair
#    Back at +Y (Godot -Z), Front / Chair at -Y (Godot +Z)
# ---------------------------------------------------------------------------
def build_desk():
    clear_scene()
    m_maple = make_material("DeskMaple", 0xDFBA91, roughness=0.80)
    m_white = make_material("DeskWhite", 0xF7F5F0, roughness=0.82)
    m_sky = make_material("DeskSky", 0xB6D8F2, roughness=0.84)
    m_brass = make_material("DeskBrass", 0xDFBE7A, roughness=0.38, metallic=0.55)
    m_dark_bezel = make_material("MonitorBezel", 0x3A4352, roughness=0.65)
    m_screen = make_material("MonitorScreen", 0xD8EEFF, roughness=0.35, emission_strength=0.45)
    m_lamp_body = make_material("EyeLampBlue", 0x8EC3EB, roughness=0.68)
    m_lamp_glow = make_material("EyeLampGlow", 0xFFF3D4, roughness=0.30, emission_strength=0.95)
    m_book = make_material("NotebookTeal", 0x8CC5D6, roughness=0.85)
    m_paper = make_material("PaperCream", 0xFAF8F3, roughness=0.90)
    m_chair_fabric = make_material("ChairMist", 0xC8DDF0, roughness=0.90)
    m_mint = make_material("CupMint", 0xA8DEC8, roughness=0.78)
    m_peach = make_material("PencilPeach", 0xF2A699, roughness=0.80)

    dy = 0.04
    # Clean beveled maple desktop (1.38 x 0.70 x 0.048 at z = 0.736)
    create_beveled_box("DeskTop", (1.38, 0.70, 0.048), (0.0, dy, 0.736), m_maple, bevel_width=0.016, segments=3)

    # Left crisp white tubular/wooden A-frame legs
    create_cylinder("DeskLegFL", 0.022, 0.028, 0.72, (-0.59, dy - 0.27, 0.36), m_white)
    create_cylinder("DeskLegBL", 0.022, 0.028, 0.72, (-0.59, dy + 0.27, 0.36), m_white)
    create_beveled_box("DeskLeftBar", (0.036, 0.54, 0.038), (-0.59, dy, 0.17), m_white, bevel_width=0.008)

    # Right white drawer pedestal + pastel sky drawer fronts + brass knobs
    create_beveled_box("DrawerPedestal", (0.40, 0.62, 0.66), (0.46, dy + 0.01, 0.385), m_white, bevel_width=0.020, segments=3)
    for fx in (0.31, 0.61):
        for fy in (dy - 0.24, dy + 0.26):
            create_cylinder(f"PedFoot_{fx:.2f}_{fy:.2f}", 0.016, 0.020, 0.055, (fx, fy, 0.027), m_maple)
    for idx, dz in enumerate((0.18, 0.385, 0.59)):
        create_beveled_box(f"DrawerFront_{idx}", (0.34, 0.024, 0.17), (0.46, dy - 0.305, dz), m_sky, bevel_width=0.009)
        create_beveled_box(f"DrawerPull_{idx}", (0.08, 0.018, 0.016), (0.46, dy - 0.324, dz), m_brass, bevel_width=0.005)

    # Sleek Desktop Monitor (centered-right back of desk)
    mx, my = 0.06, dy + 0.19
    create_beveled_box("MonBase", (0.20, 0.14, 0.016), (mx, my, 0.768), m_white, bevel_width=0.006)
    create_beveled_box("MonStand", (0.045, 0.026, 0.14), (mx, my + 0.02, 0.84), m_white, bevel_width=0.006)
    create_beveled_box("MonFrame", (0.54, 0.032, 0.33), (mx, my - 0.01, 1.03), m_dark_bezel, bevel_width=0.012, segments=3)
    create_beveled_box("MonDisplay", (0.50, 0.010, 0.29), (mx, my - 0.025, 1.03), m_screen, bevel_width=0.003)

    # Slim wireless keyboard + mouse pad
    create_beveled_box("DeskMat", (0.56, 0.24, 0.006), (0.04, dy - 0.12, 0.763), m_sky, bevel_width=0.002)
    create_beveled_box("Keyboard", (0.32, 0.11, 0.012), (-0.02, dy - 0.11, 0.772), m_white, bevel_width=0.004)
    create_uv_sphere("Mouse", (0.028, 0.044, 0.016), (0.22, dy - 0.12, 0.772), m_white, segments=16, rings=10)

    # Open notebook & pastel pencil cup
    create_beveled_box("NotebookCover", (0.28, 0.20, 0.012), (-0.36, dy - 0.12, 0.766), m_book, bevel_width=0.004, rot=(0, 0, 0.12))
    create_beveled_box("NotebookPages", (0.26, 0.18, 0.011), (-0.36, dy - 0.12, 0.775), m_paper, bevel_width=0.003, rot=(0, 0, 0.12))
    create_cylinder("PencilCup", 0.036, 0.040, 0.095, (0.48, dy + 0.14, 0.808), m_mint, bevel_caps=0.004)
    create_cylinder("Pencil1", 0.005, 0.005, 0.14, (0.47, dy + 0.14, 0.84), m_peach, rot=(0.14, 0.10, 0))
    create_cylinder("Pencil2", 0.005, 0.005, 0.13, (0.495, dy + 0.15, 0.835), m_brass, rot=(-0.12, -0.08, 0))

    # Eye-care Desk Lamp (back-left corner)
    lx, ly = -0.50, dy + 0.19
    create_cylinder("LampBase", 0.088, 0.080, 0.024, (lx, ly, 0.772), m_lamp_body, bevel_caps=0.006)
    create_cylinder("LampArm1", 0.011, 0.011, 0.28, (lx, ly + 0.03, 0.90), m_brass, rot=(-0.22, 0.0, 0.0))
    create_cylinder("LampArm2", 0.010, 0.010, 0.22, (lx + 0.03, ly - 0.03, 1.07), m_brass, rot=(0.62, 0.0, -0.22))
    create_cylinder("LampHead", 0.105, 0.045, 0.12, (lx + 0.08, ly - 0.11, 1.09), m_lamp_body, rot=(0.45, 0.0, -0.32), bevel_caps=0.006)
    create_uv_sphere("LampBulb", (0.036, 0.036, 0.028), (lx + 0.08, ly - 0.12, 1.05), m_lamp_glow, segments=14, rings=10)

    # Cozy Rounded Study Chair positioned cleanly for real seated interaction (-Y front)
    cx, cy = -0.10, -0.45
    for i, (ox, oy) in enumerate(((-0.18, -0.17), (0.18, -0.17), (-0.18, 0.17), (0.18, 0.17))):
        create_cylinder(f"ChairLeg_{i}", 0.017, 0.022, 0.43, (cx + ox, cy + oy, 0.215), m_maple)
    create_plush_cushion("ChairSeat", (0.45, 0.43, 0.075), (cx, cy, 0.455), m_chair_fabric, subsurf_levels=2, bevel_ratio=0.30)
    create_cylinder("ChairPostL", 0.016, 0.016, 0.37, (cx - 0.17, cy - 0.18, 0.63), m_maple, rot=(-0.10, 0.0, 0.0))
    create_cylinder("ChairPostR", 0.016, 0.016, 0.37, (cx + 0.17, cy - 0.18, 0.63), m_maple, rot=(-0.10, 0.0, 0.0))
    create_plush_cushion("ChairBack", (0.44, 0.075, 0.27), (cx, cy - 0.20, 0.74), m_chair_fabric, rot=(-0.10, 0.0, 0.0), subsurf_levels=2, bevel_ratio=0.30)

    export_glb(os.path.join(OUT_DIR, "desk.glb"))


# ---------------------------------------------------------------------------
# 3. FRIDGE_01: Retro Mint-Cream Double-Door Fridge + Mini Oak Sideboard + Coffee Machine & Pudding
#    Doors on -Y (Godot +Z). Sideboard on +X side so when placed on Right Wall (-90 deg Y),
#    sideboard sits toward front (+Z world) completely unobstructed!
# ---------------------------------------------------------------------------
def build_fridge():
    clear_scene()
    m_mint = make_material("FridgeMintBody", 0xBFE6D3, roughness=0.58)
    m_door = make_material("FridgeMintDoor", 0xCEEFDF, roughness=0.52)
    m_gold_metal = make_material("ChampagneMetal", 0xE6D3B3, roughness=0.32, metallic=0.68)
    m_foot = make_material("FridgeFoot", 0x4E5566, roughness=0.80)
    m_mag_pink = make_material("MagPink", 0xF5A3BC, roughness=0.75)
    m_mag_yellow = make_material("MagYellow", 0xF9DF8B, roughness=0.80)
    m_mag_blue = make_material("MagBlue", 0x90C9F0, roughness=0.75)

    m_oak = make_material("SideboardOak", 0xD8AE82, roughness=0.82)
    m_cream = make_material("SideboardCream", 0xF7F1E6, roughness=0.84)
    m_coffee = make_material("CoffeeBody", 0xF2C2B8, roughness=0.62)
    m_coffee_dark = make_material("CoffeeDark", 0x454A57, roughness=0.60)
    m_plate = make_material("PlateWhite", 0xFAF8F5, roughness=0.55)
    m_pudding = make_material("PuddingCustard", 0xF9DA78, roughness=0.52)
    m_caramel = make_material("PuddingCaramel", 0x9E5329, roughness=0.45)

    # --- Retro Rounded Fridge (centered at x = -0.34) with Hinged Upper Door & Stocked Interior ---
    fx0 = -0.34
    m_inner_white = make_material("FridgeInterior", 0xFFFBF2, roughness=0.65, emission_strength=0.18)
    m_shelf_glass = make_material("FridgeShelf", 0xD9F0F8, roughness=0.35)
    m_milk = make_material("MilkCarton", 0xF5FAFF, roughness=0.72)
    m_milk_stripe = make_material("MilkBlue", 0x7ABCEB, roughness=0.75)

    for i, (ox, oy) in enumerate(((-0.29, -0.27), (0.29, -0.27), (-0.29, 0.27), (0.29, 0.27))):
        create_cylinder(f"FridgeFoot_{i}", 0.038, 0.044, 0.05, (fx0 + ox, oy, 0.025), m_foot)

    # Main fridge shell (recessed upper front slightly so interior shelves & snacks show cleanly when door opens!)
    create_beveled_box("FridgeBodyLower", (0.78, 0.68, 0.62), (fx0, 0.05, 0.36), m_mint, bevel_width=0.065, segments=4)
    create_beveled_box("FridgeBodyBack", (0.78, 0.36, 1.06), (fx0, 0.21, 1.18), m_mint, bevel_width=0.06, segments=4)
    create_beveled_box("FridgeWallLeft", (0.07, 0.36, 1.04), (fx0 - 0.355, -0.10, 1.18), m_mint, bevel_width=0.02, segments=3)
    create_beveled_box("FridgeWallRight", (0.07, 0.36, 1.04), (fx0 + 0.355, -0.10, 1.18), m_mint, bevel_width=0.02, segments=3)
    create_beveled_box("FridgeTopCap", (0.78, 0.68, 0.08), (fx0, 0.05, 1.67), m_mint, bevel_width=0.035, segments=4)

    # Stocked glowing interior shelves + milk carton + pastel snack pudding cups
    create_beveled_box("FridgeInnerBack", (0.64, 0.04, 0.92), (fx0, 0.03, 1.16), m_inner_white, bevel_width=0.005)
    create_beveled_box("FridgeShelf1", (0.64, 0.30, 0.022), (fx0, -0.11, 0.96), m_shelf_glass, bevel_width=0.004)
    create_beveled_box("FridgeShelf2", (0.64, 0.30, 0.022), (fx0, -0.11, 1.30), m_shelf_glass, bevel_width=0.004)
    # Snacks inside upper compartment (ShelfPuddingItem is grabbable and hidden when chibi takes it!)
    create_beveled_box("InsideMilk", (0.09, 0.09, 0.20), (fx0 - 0.16, -0.10, 1.07), m_milk, bevel_width=0.01)
    create_beveled_box("InsideMilkBand", (0.094, 0.094, 0.06), (fx0 - 0.16, -0.10, 1.09), m_milk_stripe, bevel_width=0.004)
    pud_pivot = bpy.data.objects.new("ShelfPuddingItem", None)
    pud_pivot.location = Vector((fx0 + 0.06, -0.14, 0.975))
    bpy.context.collection.objects.link(pud_pivot)
    for part in [
        create_cylinder("InsidePudPlate", 0.056, 0.068, 0.014, (0.0, 0.0, 0.007), m_plate, bevel_caps=0.004),
        create_cylinder("InsidePudBody", 0.048, 0.036, 0.058, (0.0, 0.0, 0.042), m_pudding, bevel_caps=0.006),
        create_cylinder("InsidePudCaramel", 0.038, 0.032, 0.014, (0.0, 0.0, 0.072), m_caramel, bevel_caps=0.005),
    ]:
        part.parent = pud_pivot
    create_cylinder("InsidePudding2", 0.048, 0.038, 0.065, (fx0 + 0.21, -0.11, 1.005), m_mag_pink, bevel_caps=0.006)
    create_beveled_box("InsideCakeBox", (0.18, 0.16, 0.12), (fx0 + 0.04, -0.10, 1.37), m_mag_yellow, bevel_width=0.012)

    # Lower freezer door (fixed)
    create_beveled_box("FridgeLowerDoor", (0.74, 0.095, 0.52), (fx0, -0.32, 0.345), m_door, bevel_width=0.042, segments=4)

    # Hinged Upper Door Pivot at LEFT hinge (fx0 - 0.36, -0.32, 1.155)
    # When placed on Right Wall (-90 deg Y), hinge is on the back side so opening (-92 deg Y) swings away from camera!
    hinge_pos = Vector((fx0 - 0.36, -0.32, 1.155))
    door_pivot = bpy.data.objects.new("UpperDoorPivot", None)
    door_pivot.location = hinge_pos
    bpy.context.collection.objects.link(door_pivot)

    def attach_to_door(obj):
        obj.location = obj.location - hinge_pos
        obj.parent = door_pivot

    hx = fx0 + 0.25
    attach_to_door(create_beveled_box("FridgeUpperDoor", (0.74, 0.095, 1.00), (fx0, -0.32, 1.155), m_door, bevel_width=0.042, segments=4))
    attach_to_door(create_cylinder("HandleUpper", 0.015, 0.015, 0.30, (hx, -0.405, 0.90), m_gold_metal, bevel_caps=0.008))
    attach_to_door(create_cylinder("HandleUTop", 0.011, 0.011, 0.05, (hx, -0.378, 1.03), m_gold_metal, rot=(math.pi / 2, 0, 0)))
    attach_to_door(create_cylinder("HandleUBot", 0.011, 0.011, 0.05, (hx, -0.378, 0.77), m_gold_metal, rot=(math.pi / 2, 0, 0)))
    attach_to_door(create_beveled_box("FridgeLogo", (0.18, 0.016, 0.042), (fx0, -0.372, 1.48), m_gold_metal, bevel_width=0.007))
    attach_to_door(create_beveled_box("StickyNote", (0.11, 0.008, 0.11), (fx0 - 0.14, -0.372, 1.24), m_mag_yellow, bevel_width=0.002, rot=(0, 0.07, 0)))
    attach_to_door(create_cylinder("MagnetPink", 0.025, 0.025, 0.014, (fx0 - 0.14, -0.378, 1.28), m_mag_pink, rot=(math.pi / 2, 0, 0)))
    attach_to_door(create_cylinder("MagnetBlue", 0.028, 0.028, 0.014, (fx0 - 0.20, -0.374, 1.05), m_mag_blue, rot=(math.pi / 2, 0, 0)))

    create_cylinder("HandleLower", 0.015, 0.015, 0.22, (hx, -0.405, 0.44), m_gold_metal, bevel_caps=0.008)
    create_cylinder("HandleLTop", 0.011, 0.011, 0.05, (hx, -0.378, 0.53), m_gold_metal, rot=(math.pi / 2, 0, 0))
    create_cylinder("HandleLBot", 0.011, 0.011, 0.05, (hx, -0.378, 0.35), m_gold_metal, rot=(math.pi / 2, 0, 0))

    # --- Adjacent Mini Wooden Sideboard Cabinet (x = +0.44, height = 0.84m) ---
    sx0 = 0.44
    for i, (ox, oy) in enumerate(((-0.26, -0.22), (0.26, -0.22), (-0.26, 0.22), (0.26, 0.22))):
        create_cylinder(f"SideLeg_{i}", 0.018, 0.024, 0.14, (sx0 + ox, oy + 0.04, 0.07), m_oak)
    create_beveled_box("SideboardBody", (0.68, 0.56, 0.68), (sx0, 0.04, 0.48), m_cream, bevel_width=0.022, segments=3)
    create_beveled_box("SideboardTop", (0.72, 0.60, 0.045), (sx0, 0.04, 0.835), m_oak, bevel_width=0.016, segments=3)
    # Two cabinet doors on front (-Y)
    create_beveled_box("SideDoorL", (0.30, 0.022, 0.58), (sx0 - 0.16, -0.245, 0.48), m_oak, bevel_width=0.008)
    create_beveled_box("SideDoorR", (0.30, 0.022, 0.58), (sx0 + 0.16, -0.245, 0.48), m_oak, bevel_width=0.008)
    create_uv_sphere("SideKnobL", (0.015, 0.015, 0.015), (sx0 - 0.05, -0.265, 0.52), m_gold_metal, segments=14, rings=10)
    create_uv_sphere("SideKnobR", (0.015, 0.015, 0.015), (sx0 + 0.05, -0.265, 0.52), m_gold_metal, segments=14, rings=10)

    # Compact Pastel Coffee Machine on sideboard (left half)
    cmx, cmy = sx0 - 0.14, 0.08
    create_beveled_box("CoffeeBase", (0.20, 0.24, 0.035), (cmx, cmy, 0.875), m_coffee_dark, bevel_width=0.010)
    create_beveled_box("CoffeeTower", (0.18, 0.14, 0.25), (cmx, cmy + 0.04, 1.01), m_coffee, bevel_width=0.024, segments=3)
    create_beveled_box("CoffeeHead", (0.17, 0.20, 0.085), (cmx, cmy - 0.01, 1.11), m_coffee, bevel_width=0.020, segments=3)
    create_cylinder("CoffeeMug", 0.032, 0.035, 0.068, (cmx, cmy - 0.05, 0.928), m_plate, bevel_caps=0.005)

    # Ceramic Plate + Caramel Pudding on sideboard (right half)
    px, py = sx0 + 0.17, -0.02
    create_cylinder("PuddingPlate", 0.095, 0.115, 0.018, (px, py, 0.866), m_plate, vertices=28, bevel_caps=0.004)
    create_cylinder("PuddingBody", 0.064, 0.044, 0.072, (px, py, 0.908), m_pudding, vertices=26, bevel_caps=0.008)
    create_cylinder("PuddingCaramel", 0.048, 0.040, 0.018, (px, py, 0.946), m_caramel, vertices=24, bevel_caps=0.006)

    export_glb(os.path.join(OUT_DIR, "fridge.glb"))


# ---------------------------------------------------------------------------
# 4. SOFA_01: Ultra-Plush Subsurf Apricot-Pink Sofa + Throw Pillows + Round Oak Coffee Table
#    Backrest at +Y (Godot -Z), Open Seat & Coffee Table at -Y (Godot +Z)
# ---------------------------------------------------------------------------
def build_sofa():
    clear_scene()
    m_wood = make_material("SofaOak", 0xCFA072, roughness=0.80)
    m_sofa_main = make_material("SofaApricotPink", 0xF2B8B0, roughness=0.92)
    m_sofa_cushion = make_material("SofaSoftApricot", 0xF7CBC4, roughness=0.92)
    m_pillow_sky = make_material("PillowSkyBlue", 0xA8D4EE, roughness=0.92)
    m_pillow_butter = make_material("PillowCreamYellow", 0xF9E6AC, roughness=0.92)
    m_mug = make_material("MugCream", 0xFAF6EE, roughness=0.60)
    m_tea = make_material("MugTea", 0xB87A4B, roughness=0.40)
    m_mag_cover = make_material("MagSky", 0x99C9EC, roughness=0.82)
    m_mag_page = make_material("MagPaper", 0xFAF8F4, roughness=0.88)

    # Splayed tapered oak legs
    legs = [
        (-0.68, -0.28, (-0.08, -0.08, 0)),
        (0.68, -0.28, (-0.08, 0.08, 0)),
        (-0.68, 0.28, (0.08, -0.08, 0)),
        (0.68, 0.28, (0.08, 0.08, 0)),
    ]
    for i, (lx, ly, rot) in enumerate(legs):
        create_cylinder(f"SofaLeg_{i}", 0.022, 0.036, 0.15, (lx, ly, 0.075), m_wood, rot=rot)

    # Warm oak plinth
    create_beveled_box("SofaPlinth", (1.54, 0.76, 0.065), (0.0, 0.0, 0.16), m_wood, bevel_width=0.018, segments=3)

    # Plush rounded upholstered base deck
    create_plush_cushion("SofaDeck", (1.58, 0.78, 0.18), (0.0, 0.0, 0.275), m_sofa_main, subsurf_levels=2, bevel_ratio=0.25)

    # Two super-plump Subsurf seat cushions
    create_plush_cushion("SeatCushionL", (0.66, 0.68, 0.20), (-0.33, -0.05, 0.42), m_sofa_cushion, subsurf_levels=2, bevel_ratio=0.28)
    create_plush_cushion("SeatCushionR", (0.66, 0.68, 0.20), (0.33, -0.05, 0.42), m_sofa_cushion, subsurf_levels=2, bevel_ratio=0.28)

    # Plush rounded backrest + two pillowy back cushions
    create_plush_cushion("SofaBackFrame", (1.60, 0.22, 0.54), (0.0, 0.29, 0.61), m_sofa_main, subsurf_levels=2, bevel_ratio=0.28)
    create_plush_cushion("BackCushionL", (0.65, 0.20, 0.40), (-0.33, 0.17, 0.65), m_sofa_cushion, rot=(0.13, 0, 0), subsurf_levels=2, bevel_ratio=0.30)
    create_plush_cushion("BackCushionR", (0.65, 0.20, 0.40), (0.33, 0.17, 0.65), m_sofa_cushion, rot=(0.13, 0, 0), subsurf_levels=2, bevel_ratio=0.30)

    # Plump pillowy armrests
    create_plush_cushion("ArmrestL", (0.21, 0.80, 0.40), (-0.72, -0.01, 0.47), m_sofa_main, subsurf_levels=2, bevel_ratio=0.32)
    create_plush_cushion("ArmrestR", (0.21, 0.80, 0.40), (0.72, -0.01, 0.47), m_sofa_main, subsurf_levels=2, bevel_ratio=0.32)

    # Contrasting cozy throw pillows
    create_plush_cushion("ThrowPillowL", (0.30, 0.13, 0.30), (-0.50, 0.02, 0.60), m_pillow_sky, rot=(0.24, 0.18, -0.50), subsurf_levels=2, bevel_ratio=0.34)
    create_plush_cushion("ThrowPillowR", (0.30, 0.13, 0.30), (0.49, 0.02, 0.60), m_pillow_butter, rot=(0.22, -0.20, 0.46), subsurf_levels=2, bevel_ratio=0.34)

    # --- Small Round Oak Coffee Table positioned neatly at front-right (-Y, +X) ---
    tx, ty = 0.28, -0.84
    create_cylinder("CoffeeTableTop", 0.29, 0.29, 0.036, (tx, ty, 0.39), m_wood, vertices=32, bevel_caps=0.012)
    for i in range(3):
        ang = i * (2.0 * math.pi / 3.0) + 0.4
        lx = tx + math.cos(ang) * 0.17
        ly = ty + math.sin(ang) * 0.17
        create_cylinder(f"TableLeg_{i}", 0.016, 0.022, 0.38, (lx, ly, 0.19), m_wood)

    # Ceramic mug + pastel magazine on coffee table
    create_cylinder("TableMug", 0.034, 0.038, 0.074, (tx - 0.10, ty + 0.06, 0.445), m_mug, vertices=20, bevel_caps=0.005)
    create_cylinder("TableMugTea", 0.032, 0.032, 0.008, (tx - 0.10, ty + 0.06, 0.475), m_tea, vertices=18)
    create_beveled_box("MagazineCover", (0.20, 0.15, 0.010), (tx + 0.07, ty - 0.05, 0.413), m_mag_cover, bevel_width=0.003, rot=(0, 0, -0.28))
    create_beveled_box("MagazinePage", (0.19, 0.14, 0.008), (tx + 0.07, ty - 0.05, 0.420), m_mag_page, bevel_width=0.002, rot=(0, 0, -0.28))

    export_glb(os.path.join(OUT_DIR, "sofa.glb"))


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--bed-only" in argv:
        build_bed()
        print("[Done V3.5] Rebuilt bed.glb only in:", OUT_DIR)
    else:
        build_bed()
        build_desk()
        build_fridge()
        build_sofa()
        print("[Done V2] All 4 upgraded furniture GLBs exported to:", OUT_DIR)

"""
Headless Blender 5.2.4 generator for 8 high-craft Blue Archive Cafe & Cozy Lifestyle
furniture GLB models in assets/library/furniture/ba_*.glb:

  1. ba_momo_peroro_sofa.glb         - Momo Friends Peroro-sama bean/plush loveseat + sculpted Peroro cushion
  2. ba_gelato_dessert_counter.glb   - Blue Archive Cafe glass gelato & pastry display counter + cakes/macarons/POS
  3. ba_espresso_bar_station.glb     - Schale lounge dual-group espresso machine bar + grinder + pour-over + mugs
  4. ba_gamedev_arcade_cabinet.glb   - Millennium Game Dev Dept glowing dual-stick candy arcade cabinet
  5. ba_trinity_teaparty_set.glb     - Trinity sculpted round tea table + 3-tier silver afternoon tea stand + tea set
  6. ba_schale_whiteboard_partition.glb - Schale office mobile tactical whiteboard partition + sticky notes & schedule
  7. ba_loaded_bookcase.glb          - Warm oak multi-shelf bookcase loaded with books, baskets & Peroro trophy
  8. ba_cozy_tv_console.glb          - Mid-century oak gaming TV console + console/controllers + Monstera planter

Conventions:
  - Origin strictly at bottom center (0, 0, 0) (Blender min_z == 0.0, center_x == 0.0, center_y == 0.0)
  - Blender Z-up -> glTF/Godot Y-up (export_yup=True)
  - Blender -Y front -> glTF/Godot +Z front
  - Calibrated for 1.0m-tall Q-chibi characters
  - Packed procedural PNG detail textures + clean matte stylized Principled BSDF materials
"""

import math
import os
import struct
import zlib
import bpy
import bmesh
from mathutils import Vector, Euler

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "library", "furniture")
os.makedirs(OUT_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# Pure-Python PNG writer + Blender packed texture helper (zero external deps)
# ---------------------------------------------------------------------------
def _png_chunk(chunk_type, data):
    chunk = chunk_type + data
    crc = zlib.crc32(chunk) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk + struct.pack(">I", crc)


def make_packed_image(name, width, height, pixel_fn):
    """Creates an RGBA PNG in memory via a temp staging file, loads & packs into Blender."""
    raw_rows = bytearray()
    for y in range(height):
        raw_rows.append(0)  # PNG filter type 0
        for x in range(width):
            r, g, b, a = pixel_fn(x, y, width, height)
            raw_rows.extend((max(0, min(255, int(r))),
                             max(0, min(255, int(g))),
                             max(0, min(255, int(b))),
                             max(0, min(255, int(a)))))
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=6)
    png_bytes = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", idat)
        + _png_chunk(b"IEND", b"")
    )
    tmp_dir = "/tmp/ba_sim_asset_staging/tex_gen"
    os.makedirs(tmp_dir, exist_ok=True)
    tmp_path = os.path.join(tmp_dir, f"{name}.png")
    with open(tmp_path, "wb") as f:
        f.write(png_bytes)
    img = bpy.data.images.load(tmp_path)
    img.name = name
    img.pack()
    return img


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear(hex_rgb):
    r = srgb_to_linear(((hex_rgb >> 16) & 0xFF) / 255.0)
    g = srgb_to_linear(((hex_rgb >> 8) & 0xFF) / 255.0)
    b = srgb_to_linear((hex_rgb & 0xFF) / 255.0)
    return (r, g, b, 1.0)


def make_material(name, hex_rgb, roughness=0.84, metallic=0.0, emission_strength=0.0, alpha=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    col = hex_to_linear(hex_rgb)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else None
    if emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = col
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_textured_material(name, img, roughness=0.78, metallic=0.0, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def set_smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True


def assign_box_uvs(bm, scale=1.0):
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x * scale + 0.5, co.y * scale + 0.5)
            elif ax >= ay:
                loop[uv_layer].uv = (co.y * scale + 0.5, co.z * scale + 0.5)
            else:
                loop[uv_layer].uv = (co.x * scale + 0.5, co.z * scale + 0.5)


def create_beveled_box(name, size, center, mat, bevel_width=0.02, segments=3, rot=(0, 0, 0), subsurf=0):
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
        bw = min(bevel_width, min(sx, sy, sz) * 0.45)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bw, segments=segments, affect="EDGES", clamp_overlap=True)
    assign_box_uvs(bm, scale=1.0 / max(sx, sy, sz, 0.01))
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


def create_uv_panel(name, width, height, depth, center, mat, rot=(0, 0, 0)):
    """Flat graphic panel facing -Y with exact [0,1]x[0,1] UVs on the front face."""
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= width
        v.co.y *= depth
        v.co.z *= height
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            u = (co.x / width) + 0.5
            v = (co.z / height) + 0.5
            loop[uv_layer].uv = (u, v)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    return obj


def create_cylinder(name, r_bot, r_top, depth, center, mat, vertices=24, rot=(0, 0, 0), bevel_caps=0.0):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=vertices,
        radius1=r_bot, radius2=r_top, depth=depth,
    )
    if bevel_caps > 0.0:
        cap_edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 0.001]
        if cap_edges:
            bmesh.ops.bevel(bm, geom=cap_edges, offset=bevel_caps, segments=2, affect="EDGES", clamp_overlap=True)
    assign_box_uvs(bm, scale=1.0)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    set_smooth(obj)
    return obj


def create_sphere(name, radii, center, mat, segments=24, rings=14, rot=(0, 0, 0)):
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
    assign_box_uvs(bm, scale=1.0)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    set_smooth(obj)
    return obj


def create_torus(name, major_r, minor_r, center, mat, major_seg=28, minor_seg=12, rot=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    verts_grid = []
    for i in range(major_seg):
        theta = 2.0 * math.pi * i / major_seg
        ct, st = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(minor_seg):
            phi = 2.0 * math.pi * j / minor_seg
            r = major_r + minor_r * math.cos(phi)
            x = r * ct
            y = r * st
            z = minor_r * math.sin(phi)
            ring.append(bm.verts.new((x, y, z)))
        verts_grid.append(ring)
    for i in range(major_seg):
        ni = (i + 1) % major_seg
        for j in range(minor_seg):
            nj = (j + 1) % minor_seg
            bm.faces.new((verts_grid[i][j], verts_grid[ni][j], verts_grid[ni][nj], verts_grid[i][nj]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    assign_box_uvs(bm, scale=1.0)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    set_smooth(obj)
    return obj


def normalize_and_export(filename):
    """Applies modifiers, centers XY to (0,0) and aligns min_z strictly to 0.0, packs textures, exports GLB."""
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    # Apply modifiers cleanly first
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.modifiers:
            bpy.context.view_layer.objects.active = obj
            for mod in list(obj.modifiers):
                bpy.ops.object.modifier_apply(modifier=mod.name)

    bpy.context.view_layer.update()
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    xs, ys, zs = [], [], []
    for m in meshes:
        mw = m.matrix_world
        for v in m.data.vertices:
            w = mw @ v.co
            xs.append(w.x)
            ys.append(w.y)
            zs.append(w.z)
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    min_z = min(zs)
    shift = Vector((-cx, -cy, -min_z))
    for obj in bpy.data.objects:
        if obj.parent is None:
            obj.location += shift

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    for img in bpy.data.images:
        if img.packed_file is None and img.filepath:
            try:
                img.pack()
            except Exception:
                pass

    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    w, d, h = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    print(f"[Generated BA] {filename:36s} dims=({w:.2f}, {d:.2f}, {h:.2f})m")


def make_woven_fabric_image(name, base_rgb, stripe_rgb):
    r0, g0, b0 = base_rgb
    r1, g1, b1 = stripe_rgb
    def px(x, y, w, h):
        weave = ((x // 2 + y // 2) % 2) * 8 - 4
        stripe = 1 if (y % 16) < 2 or (x % 16) < 2 else 0
        t = 0.16 if stripe else 0.0
        r = r0 * (1 - t) + r1 * t + weave
        g = g0 * (1 - t) + g1 * t + weave
        b = b0 * (1 - t) + b1 * t + weave
        return (r, g, b, 255)
    return make_packed_image(name, 64, 64, px)


def make_wood_grain_image(name, base_rgb, grain_rgb):
    r0, g0, b0 = base_rgb
    r1, g1, b1 = grain_rgb
    def px(x, y, w, h):
        wave = 0.5 + 0.5 * math.sin((y * 0.45) + 1.8 * math.sin(x * 0.12))
        t = 0.22 * wave
        return (r0 * (1 - t) + r1 * t, g0 * (1 - t) + g1 * t, b0 * (1 - t) + b1 * t, 255)
    return make_packed_image(name, 64, 64, px)


# ---------------------------------------------------------------------------
# 1. ba_momo_peroro_sofa.glb - Momo Friends Peroro-sama Plush Loveseat + Peroro Cushion
# ---------------------------------------------------------------------------
def build_momo_peroro_sofa():
    clear_scene()
    img_fab = make_woven_fabric_image("PeroroSofaFabric", (142, 215, 224), (112, 188, 200))
    m_sofa = make_textured_material("PeroroAquaPlush", img_fab, roughness=0.92)
    m_cream = make_material("PeroroCreamTrim", 0xFFF7E8, roughness=0.90)
    m_wood = make_material("BeechLeg", 0xD9B083, roughness=0.80)
    m_peroro_body = make_material("PeroroWhite", 0xFDFCF8, roughness=0.90)
    m_peroro_comb = make_material("PeroroCoral", 0xF26D7D, roughness=0.84)
    m_peroro_beak = make_material("PeroroGold", 0xF7C143, roughness=0.80)
    m_peroro_eye = make_material("PeroroInk", 0x252B37, roughness=0.45)
    m_peroro_blush = make_material("PeroroBlush", 0xF8A6B8, roughness=0.88)
    m_peroro_bow = make_material("PeroroMint", 0x7EDBC6, roughness=0.85)
    m_pillow_pink = make_material("MomoPink", 0xF8C5D0, roughness=0.92)

    # Chunky tapered beechwood feet
    for i, (lx, ly) in enumerate(((-0.72, -0.34), (0.72, -0.34), (-0.72, 0.34), (0.72, 0.34))):
        create_cylinder(f"Leg_{i}", 0.032, 0.044, 0.13, (lx, ly, 0.065), m_wood, bevel_caps=0.006)

    # Rounded sofa base & curved cream piping trim
    create_beveled_box("SofaBase", (1.68, 0.86, 0.18), (0.0, 0.02, 0.20), m_sofa, bevel_width=0.065, segments=3, subsurf=1)
    create_beveled_box("SofaTrim", (1.62, 0.82, 0.045), (0.0, 0.01, 0.125), m_cream, bevel_width=0.02, segments=2)

    # Two super-plush rounded seat cushions (seat top ~0.44m)
    create_beveled_box("SeatLeft", (0.72, 0.72, 0.17), (-0.365, -0.02, 0.36), m_sofa, bevel_width=0.06, segments=2, subsurf=2)
    create_beveled_box("SeatRight", (0.72, 0.72, 0.17), (0.365, -0.02, 0.36), m_sofa, bevel_width=0.06, segments=2, subsurf=2)

    # Soft enveloping bean-like backrest + rounded side armrests
    create_beveled_box("BackRestMain", (1.62, 0.26, 0.56), (0.0, 0.34, 0.58), m_sofa, bevel_width=0.10, segments=2, subsurf=2)
    create_beveled_box("BackCushionL", (0.68, 0.18, 0.40), (-0.35, 0.21, 0.60), m_cream, bevel_width=0.065, segments=2, subsurf=2, rot=(-0.14, 0, 0))
    create_beveled_box("BackCushionR", (0.68, 0.18, 0.40), (0.35, 0.21, 0.60), m_cream, bevel_width=0.065, segments=2, subsurf=2, rot=(-0.14, 0, 0))
    create_beveled_box("ArmLeft", (0.24, 0.82, 0.44), (-0.79, 0.02, 0.42), m_sofa, bevel_width=0.095, segments=2, subsurf=2)
    create_beveled_box("ArmRight", (0.24, 0.82, 0.44), (0.79, 0.02, 0.42), m_sofa, bevel_width=0.095, segments=2, subsurf=2)

    # Iconic Sculpted Peroro-sama Plushie Cushion sitting on the left seat!
    px, py, pz = -0.44, -0.01, 0.60
    create_sphere("PeroroBody", (0.17, 0.145, 0.19), (px, py, pz), m_peroro_body, segments=24, rings=16, rot=(0.08, 0.06, -0.18))
    # Fluffy little wings
    create_sphere("PeroroWingL", (0.048, 0.085, 0.095), (px - 0.17, py + 0.01, pz - 0.02), m_peroro_body, rot=(0.0, 0.35, -0.2))
    create_sphere("PeroroWingR", (0.048, 0.085, 0.095), (px + 0.16, py + 0.03, pz - 0.02), m_peroro_body, rot=(0.0, -0.35, -0.2))
    # Iconic 3-lobe red crest comb
    create_sphere("PeroroComb1", (0.032, 0.042, 0.055), (px - 0.02, py + 0.00, pz + 0.205), m_peroro_comb, rot=(0.15, 0.0, -0.18))
    create_sphere("PeroroComb2", (0.028, 0.038, 0.048), (px + 0.015, py + 0.035, pz + 0.195), m_peroro_comb, rot=(-0.10, 0.0, -0.18))
    create_sphere("PeroroComb3", (0.024, 0.030, 0.038), (px + 0.03, py + 0.072, pz + 0.178), m_peroro_comb, rot=(-0.25, 0.0, -0.18))
    # Cute yellow beak + iconic wide derpy Peroro eyes + pink blush + mint ribbon
    create_sphere("PeroroBeakTop", (0.045, 0.045, 0.024), (px - 0.02, py - 0.145, pz + 0.025), m_peroro_beak, rot=(0.1, 0, -0.18))
    create_sphere("PeroroBeakBot", (0.036, 0.036, 0.018), (px - 0.02, py - 0.138, pz - 0.002), m_peroro_beak, rot=(-0.15, 0, -0.18))
    create_sphere("PeroroEyeL", (0.026, 0.016, 0.030), (px - 0.085, py - 0.120, pz + 0.068), m_peroro_eye)
    create_sphere("PeroroEyeR", (0.026, 0.016, 0.030), (px + 0.048, py - 0.132, pz + 0.065), m_peroro_eye)
    create_sphere("PeroroEyeShineL", (0.008, 0.008, 0.008), (px - 0.092, py - 0.132, pz + 0.078), m_peroro_body)
    create_sphere("PeroroEyeShineR", (0.008, 0.008, 0.008), (px + 0.040, py - 0.144, pz + 0.075), m_peroro_body)
    create_sphere("PeroroBlushL", (0.026, 0.010, 0.016), (px - 0.115, py - 0.105, pz + 0.022), m_peroro_blush)
    create_sphere("PeroroBlushR", (0.026, 0.010, 0.016), (px + 0.082, py - 0.118, pz + 0.018), m_peroro_blush)
    create_sphere("PeroroFootL", (0.042, 0.052, 0.022), (px - 0.065, py - 0.055, pz - 0.175), m_peroro_beak)
    create_sphere("PeroroFootR", (0.042, 0.052, 0.022), (px + 0.055, py - 0.065, pz - 0.175), m_peroro_beak)
    create_sphere("PeroroBowCenter", (0.026, 0.022, 0.022), (px - 0.015, py - 0.132, pz - 0.065), m_peroro_bow)

    # Secondary pink pastel round pillow on right side
    create_beveled_box("MomoPillow", (0.32, 0.13, 0.30), (0.50, 0.06, 0.56), m_pillow_pink, bevel_width=0.055, segments=2, subsurf=2, rot=(-0.18, 0.12, 0.32))

    normalize_and_export("ba_momo_peroro_sofa.glb")


# ---------------------------------------------------------------------------
# 2. ba_gelato_dessert_counter.glb - Blue Archive Cafe Glass Dessert & Gelato Counter
# ---------------------------------------------------------------------------
def build_gelato_dessert_counter():
    clear_scene()
    img_wood = make_wood_grain_image("CafeOak", (222, 186, 144), (195, 152, 108))
    m_wood = make_textured_material("CounterOak", img_wood, roughness=0.80)
    m_cream = make_material("CounterCream", 0xFAF6EE, roughness=0.80)
    m_sky = make_material("CounterSky", 0x9BD1F2, roughness=0.78)
    m_brass = make_material("CounterBrass", 0xE2C17A, roughness=0.35, metallic=0.65)
    m_glass = make_material("ShowcaseGlass", 0xDDF4FF, roughness=0.12, metallic=0.05, alpha=0.32)
    m_cake_sponge = make_material("CakeSponge", 0xF7DE9E, roughness=0.88)
    m_cake_cream = make_material("CakeCream", 0xFFFDF8, roughness=0.85)
    m_strawberry = make_material("Strawberry", 0xEA4F64, roughness=0.55)
    m_mac_pink = make_material("MacaronPink", 0xF7A8C0, roughness=0.82)
    m_mac_mint = make_material("MacaronMint", 0x9AE5CB, roughness=0.82)
    m_mac_lemon = make_material("MacaronLemon", 0xFCE38A, roughness=0.82)
    m_mac_lav = make_material("MacaronLavender", 0xCDB8F7, roughness=0.82)
    m_dark = make_material("POSDark", 0x353E4D, roughness=0.55)
    m_pos_glow = make_material("POSGlow", 0xC8ECFF, roughness=0.30, emission_strength=0.6)

    # Menu plaque texture with pastel blue/pink horizontal stripes & cake icon
    def menu_px(x, y, w, h):
        if y < 6 or y >= h - 6 or x < 6 or x >= w - 6:
            return (226, 193, 122, 255)  # brass border
        if y > h - 22:
            return (155, 209, 242, 255)  # sky header band
        # cute pastel menu rows
        if 14 <= x <= 46 and (16 <= y <= 20 or 26 <= y <= 30 or 36 <= y <= 40):
            return (240, 140, 165, 255)
        if 54 <= x <= 112 and (16 <= y <= 20 or 26 <= y <= 30 or 36 <= y <= 40):
            return (110, 130, 155, 255)
        return (252, 247, 238, 255)
    img_menu = make_packed_image("CafeDessertMenu", 128, 64, menu_px)
    m_menu = make_textured_material("DessertMenuSign", img_menu, roughness=0.65)

    # Base plinth + fluted sky-blue cafe cabinet body
    create_beveled_box("Plinth", (1.66, 0.72, 0.08), (0.0, 0.0, 0.04), m_wood, bevel_width=0.015)
    create_beveled_box("CabinetBody", (1.62, 0.68, 0.64), (0.0, 0.0, 0.40), m_cream, bevel_width=0.025)
    # Decorative vertical pastel sky slats on front (-Y)
    for i in range(9):
        sx = -0.68 + i * 0.17
        create_beveled_box(f"FrontSlat_{i}", (0.12, 0.028, 0.48), (sx, -0.345, 0.40), m_sky, bevel_width=0.008)
    # Brass front kickplate & counter marble/cream top (height ~0.76m)
    create_beveled_box("BrassTrim", (1.64, 0.02, 0.028), (0.0, -0.352, 0.69), m_brass, bevel_width=0.005)
    create_beveled_box("CounterTop", (1.70, 0.76, 0.055), (0.0, 0.0, 0.745), m_wood, bevel_width=0.018)

    # Refrigerated glass showcase on left-center (X in [-0.76, 0.34])
    create_beveled_box("DisplayFloor", (1.06, 0.56, 0.03), (-0.21, -0.02, 0.785), m_cream, bevel_width=0.008)
    create_beveled_box("DisplayShelfMid", (1.02, 0.38, 0.02), (-0.21, 0.04, 0.985), m_glass, bevel_width=0.004)
    # Brass corner stanchions & top rail
    for i, (cx, cy) in enumerate(((-0.74, -0.30), (0.32, -0.30), (-0.74, 0.26), (0.32, 0.26))):
        h_post = 0.40 if cy < 0 else 0.44
        create_cylinder(f"GlassPost_{i}", 0.012, 0.012, h_post, (cx, cy, 0.77 + h_post * 0.5), m_brass)
    create_beveled_box("GlassFront", (1.06, 0.016, 0.39), (-0.21, -0.295, 0.975), m_glass, bevel_width=0.003, rot=(0.10, 0, 0))
    create_beveled_box("GlassTop", (1.08, 0.54, 0.018), (-0.21, 0.00, 1.19), m_glass, bevel_width=0.004)
    create_beveled_box("GlassSideL", (0.016, 0.54, 0.41), (-0.74, -0.02, 0.98), m_glass, bevel_width=0.003)
    create_beveled_box("GlassSideR", (0.016, 0.54, 0.41), (0.32, -0.02, 0.98), m_glass, bevel_width=0.003)

    # Desserts inside showcase:
    # A) Two-tier Strawberry Shortcake on brass cake pedestal (bottom left)
    create_cylinder("CakeStandBase", 0.07, 0.04, 0.045, (-0.50, -0.04, 0.82), m_brass)
    create_cylinder("CakeStandPlate", 0.145, 0.145, 0.014, (-0.50, -0.04, 0.848), m_cream, bevel_caps=0.004)
    create_cylinder("CakeLayer1", 0.115, 0.115, 0.075, (-0.50, -0.04, 0.892), m_cake_cream, bevel_caps=0.01)
    create_cylinder("CakeStripe", 0.117, 0.117, 0.016, (-0.50, -0.04, 0.892), m_cake_sponge)
    for k in range(6):
        ang = k * math.pi / 3.0
        create_sphere(f"Berry_{k}", (0.018, 0.018, 0.022), (-0.50 + 0.072 * math.cos(ang), -0.04 + 0.072 * math.sin(ang), 0.942), m_strawberry)
    create_sphere("BerryTop", (0.022, 0.022, 0.026), (-0.50, -0.04, 0.952), m_strawberry)

    # B) Colorful Macaron Tray (bottom center)
    create_beveled_box("MacTray", (0.32, 0.24, 0.015), (-0.12, -0.05, 0.808), m_cream, bevel_width=0.004)
    mac_mats = [m_mac_pink, m_mac_mint, m_mac_lemon, m_mac_lav]
    for row in range(2):
        for col_i in range(4):
            mx = -0.23 + col_i * 0.072
            my = -0.10 + row * 0.095
            mm = mac_mats[(row * 2 + col_i) % 4]
            create_cylinder(f"MacB_{row}_{col_i}", 0.026, 0.026, 0.014, (mx, my, 0.824), mm, bevel_caps=0.005)
            create_cylinder(f"MacF_{row}_{col_i}", 0.024, 0.024, 0.008, (mx, my, 0.835), m_cake_cream)
            create_cylinder(f"MacT_{row}_{col_i}", 0.026, 0.026, 0.014, (mx, my, 0.846), mm, bevel_caps=0.005)

    # C) Two Tall Berry Parfait Cups (bottom right)
    for idx, px in enumerate((0.12, 0.23)):
        create_cylinder(f"ParfaitFoot_{idx}", 0.032, 0.012, 0.025, (px, -0.05, 0.812), m_glass)
        create_cylinder(f"ParfaitCup_{idx}", 0.024, 0.042, 0.095, (px, -0.05, 0.87), m_cake_cream)
        create_sphere(f"ParfaitScoop_{idx}", (0.034, 0.034, 0.030), (px, -0.05, 0.93), m_mac_pink if idx == 0 else m_mac_mint)
        create_sphere(f"ParfaitBerry_{idx}", (0.015, 0.015, 0.018), (px, -0.05, 0.962), m_strawberry)

    # D) Upper Shelf Cupcakes & Swiss Rolls
    for i, cx in enumerate((-0.56, -0.40, -0.24, -0.08, 0.08)):
        create_cylinder(f"CupBase_{i}", 0.026, 0.034, 0.038, (cx, 0.04, 1.015), m_cake_sponge)
        create_sphere(f"CupFrost_{i}", (0.036, 0.036, 0.028), (cx, 0.04, 1.048), mac_mats[i % 4])
        create_sphere(f"CupTop_{i}", (0.011, 0.011, 0.013), (cx, 0.04, 1.076), m_strawberry)

    # Mini POS Cash Register + Menu Board on right counter (X ~ 0.56)
    create_beveled_box("POSBase", (0.28, 0.24, 0.06), (0.56, -0.02, 0.805), m_cream, bevel_width=0.012)
    create_cylinder("POSNeck", 0.018, 0.022, 0.14, (0.56, 0.04, 0.89), m_brass)
    create_beveled_box("POSScreen", (0.24, 0.03, 0.17), (0.56, 0.02, 1.00), m_dark, bevel_width=0.008, rot=(0.25, 0, -0.18))
    create_beveled_box("POSScreenFace", (0.21, 0.01, 0.14), (0.56, 0.006, 1.00), m_pos_glow, bevel_width=0.002, rot=(0.25, 0, -0.18))
    # Menu stand plaque on showcase top
    create_beveled_box("MenuStandFoot", (0.28, 0.08, 0.018), (-0.21, 0.05, 1.21), m_wood, bevel_width=0.005)
    create_uv_panel("MenuSign", 0.34, 0.17, 0.016, (-0.21, 0.05, 1.305), m_menu, rot=(0.10, 0, 0))

    normalize_and_export("ba_gelato_dessert_counter.glb")


# ---------------------------------------------------------------------------
# 3. ba_espresso_bar_station.glb - Schale Dual-Group Espresso Bar + Grinder + Pour-Over
# ---------------------------------------------------------------------------
def build_espresso_bar_station():
    clear_scene()
    img_wood = make_wood_grain_image("SchaleWalnut", (166, 122, 86), (130, 92, 62))
    m_walnut = make_textured_material("BarWalnut", img_wood, roughness=0.78)
    m_white = make_material("BarMarble", 0xF7F6F2, roughness=0.68)
    m_chrome = make_material("EspressoChrome", 0xDCE3EC, roughness=0.22, metallic=0.88)
    m_sky = make_material("SchaleBlue", 0x5CA9E6, roughness=0.45, metallic=0.15)
    m_dark = make_material("EspressoDark", 0x2F3640, roughness=0.55)
    m_brass = make_material("KettleCopper", 0xD99B66, roughness=0.32, metallic=0.72)
    m_bean = make_material("CoffeeBeans", 0x4A2E1F, roughness=0.85)
    m_glass = make_material("HopperGlass", 0xE6F2FA, roughness=0.14, alpha=0.40)
    m_mug_w = make_material("MugCream", 0xFAF4E8, roughness=0.65)
    m_mug_b = make_material("MugSky", 0x9BD0F5, roughness=0.65)
    m_syrup1 = make_material("SyrupCaramel", 0xC97D36, roughness=0.30)
    m_syrup2 = make_material("SyrupVanilla", 0xF0D28B, roughness=0.30)

    # Bar counter body (height ~0.76m)
    create_beveled_box("BarBase", (1.58, 0.68, 0.70), (0.0, 0.0, 0.35), m_walnut, bevel_width=0.022)
    for i in range(5):
        create_beveled_box(f"BarPanel_{i}", (0.26, 0.025, 0.52), (-0.60 + i * 0.30, -0.342, 0.36), m_white, bevel_width=0.008)
    create_beveled_box("BarTop", (1.66, 0.74, 0.055), (0.0, 0.0, 0.728), m_white, bevel_width=0.018)

    # Dual-Group Italian Espresso Machine (center-left X = -0.24)
    ex, ey = -0.24, 0.04
    create_beveled_box("EspDripTray", (0.58, 0.38, 0.055), (ex, ey - 0.04, 0.785), m_chrome, bevel_width=0.012)
    create_beveled_box("EspMainBody", (0.58, 0.28, 0.34), (ex, ey + 0.04, 0.96), m_sky, bevel_width=0.026)
    create_beveled_box("EspFrontPlate", (0.52, 0.04, 0.14), (ex, ey - 0.11, 1.03), m_chrome, bevel_width=0.01)
    # Two group heads & portafilters with dark handles
    for gx in (ex - 0.14, ex + 0.14):
        create_cylinder(f"GroupHead_{gx:.2f}", 0.048, 0.054, 0.065, (gx, ey - 0.12, 0.95), m_chrome, bevel_caps=0.005)
        create_cylinder(f"PFHandle_{gx:.2f}", 0.013, 0.016, 0.12, (gx, ey - 0.21, 0.93), m_dark, rot=(math.pi / 2 + 0.15, 0, 0))
        create_cylinder(f"SteamWand_{gx:.2f}", 0.007, 0.007, 0.13, (gx + (0.09 if gx > ex else -0.09), ey - 0.11, 0.90), m_chrome, rot=(0.25, 0.2 if gx > ex else -0.2, 0))
    # Pressure gauges + cup warmer rail on top
    create_cylinder("GaugeL", 0.024, 0.024, 0.016, (ex - 0.05, ey - 0.135, 1.045), m_white, rot=(math.pi / 2, 0, 0))
    create_cylinder("GaugeR", 0.024, 0.024, 0.016, (ex + 0.05, ey - 0.135, 1.045), m_white, rot=(math.pi / 2, 0, 0))
    create_beveled_box("WarmRailL", (0.014, 0.24, 0.045), (ex - 0.27, ey + 0.04, 1.15), m_chrome, bevel_width=0.004)
    create_beveled_box("WarmRailR", (0.014, 0.24, 0.045), (ex + 0.27, ey + 0.04, 1.15), m_chrome, bevel_width=0.004)
    # Stacked espresso cups warming on top
    for i, cx in enumerate((ex - 0.16, ex - 0.06, ex + 0.06, ex + 0.16)):
        create_cylinder(f"TopCup_{i}", 0.028, 0.034, 0.055, (cx, ey + 0.04, 1.158), m_mug_w if i % 2 == 0 else m_mug_b, bevel_caps=0.004)

    # Coffee Bean Grinder (right of espresso machine, X = 0.24)
    gx, gy = 0.24, 0.04
    create_beveled_box("GrinderBase", (0.16, 0.22, 0.22), (gx, gy, 0.865), m_dark, bevel_width=0.018)
    create_cylinder("HopperGlass", 0.045, 0.088, 0.18, (gx, gy, 1.06), m_glass)
    create_cylinder("HopperBeans", 0.040, 0.072, 0.11, (gx, gy, 1.03), m_bean)
    create_cylinder("HopperLid", 0.092, 0.092, 0.016, (gx, gy, 1.158), m_dark, bevel_caps=0.004)

    # Gooseneck Pour-Over Kettle & Dripper (right side, X = 0.56)
    kx, ky = 0.56, -0.02
    create_cylinder("KettleBody", 0.068, 0.052, 0.125, (kx, ky, 0.82), m_brass, bevel_caps=0.006)
    create_cylinder("KettleLid", 0.050, 0.050, 0.012, (kx, ky, 0.888), m_brass)
    create_sphere("KettleKnob", (0.014, 0.014, 0.014), (kx, ky, 0.905), m_dark)
    create_cylinder("KettleSpout", 0.008, 0.006, 0.12, (kx - 0.08, ky, 0.84), m_brass, rot=(0, -0.65, 0))
    create_torus("KettleHandle", 0.036, 0.008, (kx + 0.075, ky, 0.82), m_dark, rot=(math.pi / 2, 0, 0))

    # Mug Tree Rack + Syrup Bottles (left side, X = -0.66)
    create_cylinder("MugTreeBase", 0.075, 0.075, 0.018, (-0.66, -0.06, 0.765), m_walnut, bevel_caps=0.004)
    create_cylinder("MugTreePole", 0.014, 0.012, 0.28, (-0.66, -0.06, 0.905), m_walnut)
    for i, (ang, zoff) in enumerate(((0.3, 0.87), (2.4, 0.94), (4.5, 1.00))):
        mx = -0.66 + 0.055 * math.cos(ang)
        my = -0.06 + 0.055 * math.sin(ang)
        create_cylinder(f"HangMug_{i}", 0.030, 0.032, 0.062, (mx, my, zoff), m_mug_b if i == 1 else m_mug_w, rot=(0.45, 0, ang), bevel_caps=0.004)
    create_cylinder("Syrup1", 0.032, 0.028, 0.17, (0.44, 0.16, 0.84), m_syrup1, bevel_caps=0.006)
    create_cylinder("Syrup2", 0.032, 0.028, 0.17, (0.54, 0.16, 0.84), m_syrup2, bevel_caps=0.006)
    create_cylinder("SyrupCap1", 0.014, 0.014, 0.04, (0.44, 0.16, 0.945), m_white)
    create_cylinder("SyrupCap2", 0.014, 0.014, 0.04, (0.54, 0.16, 0.945), m_white)

    normalize_and_export("ba_espresso_bar_station.glb")


# ---------------------------------------------------------------------------
# 4. ba_gamedev_arcade_cabinet.glb - Millennium Game Dev Dept Candy Arcade Cabinet
# ---------------------------------------------------------------------------
def build_gamedev_arcade_cabinet():
    clear_scene()
    m_white = make_material("MillenniumWhite", 0xF5F8FC, roughness=0.52)
    m_cyan = make_material("MillenniumCyan", 0x3EC6F0, roughness=0.48)
    m_pink = make_material("GameDevPink", 0xFF6B9D, roughness=0.48)
    m_yellow = make_material("GameDevYellow", 0xFFD95A, roughness=0.48)
    m_dark = make_material("CabinetSlate", 0x262D3B, roughness=0.50)
    m_chrome = make_material("StickMetal", 0xDDE5EE, roughness=0.22, metallic=0.88)

    # Pixel-art glowing arcade screen texture (space shooter / retro RPG grid)
    def scr_px(x, y, w, h):
        # Scanline darkening
        scan = 0.86 if (y % 4 == 0) else 1.0
        # Starfield background
        r, g, b = 18, 26, 62
        if ((x * 37 + y * 91) % 97) == 0:
            r, g, b = 180, 235, 255
        # Pixel ground & retro HUD bar
        if y < 16:
            r, g, b = 60, 200, 240
        elif y > h - 14:
            r, g, b = 32, 42, 85
            if 10 < x < 48 and h - 10 < y < h - 4:
                r, g, b = 255, 107, 157  # HP bar P1
            if 78 < x < 116 and h - 10 < y < h - 4:
                r, g, b = 90, 235, 180   # HP bar P2
        # Cute pixel sprites (Momoi/Midori twins ships / boss)
        if 34 <= x <= 50 and 30 <= y <= 46:
            r, g, b = 255, 130, 175
        if 76 <= x <= 92 and 30 <= y <= 46:
            r, g, b = 110, 230, 170
        if 52 <= x <= 76 and 66 <= y <= 84:
            r, g, b = 255, 220, 95
        return (r * scan, g * scan, b * scan, 255)

    def marq_px(x, y, w, h):
        # Millennium cyan/pink neon marquee stripe banner
        if y < 6 or y >= h - 6:
            return (40, 50, 75, 255)
        t = x / float(w)
        r = 62 * (1 - t) + 255 * t
        g = 198 * (1 - t) + 115 * t
        b = 240 * (1 - t) + 175 * t
        # Geometric emblem center
        cx, cy = w * 0.5, h * 0.5
        if abs(x - cx) < 14 and abs(y - cy) < 10:
            return (255, 255, 255, 255)
        return (r, g, b, 255)

    img_scr = make_packed_image("ArcadeScreenTex", 128, 96, scr_px)
    img_marq = make_packed_image("ArcadeMarqueeTex", 128, 32, marq_px)
    m_screen = make_textured_material("ArcadeScreenMat", img_scr, roughness=0.20, emission_strength=1.15)
    m_marquee = make_textured_material("ArcadeMarqueeMat", img_marq, roughness=0.25, emission_strength=1.05)

    # Lower candy-cab cabinet body (footprint ~0.78 x 0.72m, total height ~1.62m)
    create_beveled_box("BasePlinth", (0.76, 0.72, 0.08), (0.0, 0.0, 0.04), m_dark, bevel_width=0.015)
    create_beveled_box("LowerBody", (0.74, 0.66, 0.68), (0.0, 0.02, 0.42), m_white, bevel_width=0.032)
    create_beveled_box("CoinDoor", (0.34, 0.03, 0.36), (0.0, -0.315, 0.36), m_dark, bevel_width=0.008)
    create_beveled_box("CoinSlotL", (0.05, 0.02, 0.07), (-0.07, -0.332, 0.44), m_pink, bevel_width=0.004)
    create_beveled_box("CoinSlotR", (0.05, 0.02, 0.07), (0.07, -0.332, 0.44), m_cyan, bevel_width=0.004)
    # Cyan side racing stripes
    create_beveled_box("SideStripeL", (0.022, 0.56, 1.32), (-0.372, 0.04, 0.78), m_cyan, bevel_width=0.008)
    create_beveled_box("SideStripeR", (0.022, 0.56, 1.32), (0.372, 0.04, 0.78), m_cyan, bevel_width=0.008)

    # Control deck (protruding forward at height ~0.76m for chibi characters!)
    create_beveled_box("ControlDeck", (0.78, 0.34, 0.11), (0.0, -0.26, 0.75), m_white, bevel_width=0.028, rot=(0.10, 0, 0))
    create_beveled_box("DeckTrim", (0.70, 0.26, 0.018), (0.0, -0.26, 0.808), m_cyan, bevel_width=0.006, rot=(0.10, 0, 0))
    # Dual Ball-Top Joysticks (P1 Pink = Momoi, P2 Mint/Cyan = Midori)
    for sx, bmat in ((-0.22, m_pink), (0.09, m_cyan)):
        create_cylinder(f"StickBase_{sx:.2f}", 0.032, 0.032, 0.012, (sx, -0.27, 0.82), m_dark)
        create_cylinder(f"StickShaft_{sx:.2f}", 0.007, 0.007, 0.075, (sx, -0.27, 0.855), m_chrome)
        create_sphere(f"StickBall_{sx:.2f}", (0.022, 0.022, 0.022), (sx, -0.27, 0.896), bmat)
    # 12 Colorful Arcade Buttons (6 per player)
    btn_mats = [m_pink, m_yellow, m_cyan]
    for p_off in (-0.12, 0.19):
        for r_i in range(2):
            for c_i in range(3):
                bx = p_off + c_i * 0.044
                by = -0.24 - r_i * 0.042
                bz = 0.822 - r_i * 0.004
                create_cylinder(f"Btn_{p_off:.2f}_{r_i}_{c_i}", 0.016, 0.015, 0.014, (bx, by, bz), btn_mats[c_i], bevel_caps=0.003)

    # Upper CRT Monitor Housing + Angled Glowing Screen
    create_beveled_box("MonitorHood", (0.74, 0.56, 0.62), (0.0, 0.06, 1.09), m_white, bevel_width=0.035)
    create_beveled_box("ScreenBezel", (0.62, 0.06, 0.48), (0.0, -0.19, 1.10), m_dark, bevel_width=0.018, rot=(0.18, 0, 0))
    create_uv_panel("CRTScreen", 0.54, 0.40, 0.015, (0.0, -0.215, 1.10), m_screen, rot=(0.18, 0, 0))

    # Top Glowing Marquee Canopy + Dual Speakers
    create_beveled_box("MarqueeBox", (0.76, 0.44, 0.22), (0.0, -0.02, 1.50), m_white, bevel_width=0.028)
    create_uv_panel("MarqueeSign", 0.66, 0.15, 0.016, (0.0, -0.242, 1.50), m_marquee)
    create_cylinder("SpeakerL", 0.045, 0.045, 0.02, (-0.23, -0.21, 1.38), m_dark, rot=(math.pi / 2, 0, 0))
    create_cylinder("SpeakerR", 0.045, 0.045, 0.02, (0.23, -0.21, 1.38), m_dark, rot=(math.pi / 2, 0, 0))

    normalize_and_export("ba_gamedev_arcade_cabinet.glb")


# ---------------------------------------------------------------------------
# 5. ba_trinity_teaparty_set.glb - Trinity Ornate Round Tea Table + 3-Tier Stand + Teapot Set
# ---------------------------------------------------------------------------
def build_trinity_teaparty_set():
    clear_scene()
    m_ivory = make_material("TrinityIvory", 0xFAF6EE, roughness=0.72)
    m_gold = make_material("TrinityGold", 0xE5C16C, roughness=0.30, metallic=0.75)
    m_silver = make_material("TeaSilver", 0xE2E7EE, roughness=0.22, metallic=0.86)
    m_rose = make_material("TeaRose", 0xF4B4C6, roughness=0.82)
    m_cream = make_material("SconeCream", 0xF5E4BE, roughness=0.88)
    m_scone = make_material("BakedScone", 0xD8A262, roughness=0.86)
    m_berry = make_material("TeaBerry", 0xE64B63, roughness=0.55)
    m_matcha = make_material("RollMatcha", 0x8CC78C, roughness=0.86)
    m_tea = make_material("BlackTea", 0x8A3B1E, roughness=0.20)

    # Delicate lace tablecloth texture
    def lace_px(x, y, w, h):
        dx = (x - w * 0.5) / (w * 0.5)
        dy = (y - h * 0.5) / (h * 0.5)
        r = math.hypot(dx, dy)
        ang = math.atan2(dy, dx)
        petal = 0.5 + 0.5 * math.sin(ang * 16.0)
        if 0.80 < r < 0.96 and petal > 0.45:
            return (232, 198, 128, 255)  # golden lace trim
        if abs(r - 0.55) < 0.04:
            return (245, 224, 232, 255)  # soft rose ring
        return (252, 248, 242, 255)
    img_lace = make_packed_image("TrinityLaceTex", 96, 96, lace_px)
    m_lace = make_textured_material("TrinityLaceMat", img_lace, roughness=0.88)

    # Ornate Turned-Pedestal Round Table (height ~0.74m, diameter 1.16m)
    create_cylinder("PedestalFoot", 0.30, 0.24, 0.06, (0.0, 0.0, 0.03), m_ivory, vertices=32, bevel_caps=0.015)
    create_torus("FootGoldRing", 0.265, 0.012, (0.0, 0.0, 0.06), m_gold)
    create_cylinder("PedestalColumn", 0.075, 0.060, 0.56, (0.0, 0.0, 0.35), m_ivory, vertices=28)
    create_sphere("ColumnBulb1", (0.115, 0.115, 0.095), (0.0, 0.0, 0.20), m_ivory)
    create_sphere("ColumnBulb2", (0.095, 0.095, 0.075), (0.0, 0.0, 0.50), m_ivory)
    create_torus("ColumnGoldMid", 0.088, 0.011, (0.0, 0.0, 0.35), m_gold)
    # Sculpted table apron + round tabletop
    create_cylinder("TableApron", 0.52, 0.56, 0.06, (0.0, 0.0, 0.675), m_ivory, vertices=36, bevel_caps=0.01)
    create_torus("TableGoldRim", 0.578, 0.013, (0.0, 0.0, 0.72), m_gold, major_seg=40)
    create_cylinder("TableTop", 0.58, 0.58, 0.042, (0.0, 0.0, 0.722), m_ivory, vertices=36, bevel_caps=0.012)
    create_cylinder("LaceDoily", 0.44, 0.44, 0.008, (0.0, 0.0, 0.746), m_lace, vertices=32)

    # 3-Tier Silver Afternoon Tea Pastry Stand (center)
    tz = 0.75
    create_cylinder("StandFoot", 0.08, 0.05, 0.025, (0.0, 0.0, tz + 0.012), m_silver, bevel_caps=0.004)
    create_cylinder("StandRod", 0.009, 0.009, 0.38, (0.0, 0.0, tz + 0.21), m_silver)
    create_torus("StandLoop", 0.028, 0.006, (0.0, 0.0, tz + 0.42), m_gold, rot=(math.pi / 2, 0, 0))
    tiers = [(0.16, tz + 0.04), (0.125, tz + 0.17), (0.09, tz + 0.29)]
    for idx, (tr, ty) in enumerate(tiers):
        create_cylinder(f"TierPlate_{idx}", tr * 0.92, tr, 0.012, (0.0, 0.0, ty), m_ivory, vertices=28, bevel_caps=0.003)
        create_torus(f"TierRim_{idx}", tr, 0.004, (0.0, 0.0, ty + 0.004), m_gold, major_seg=28)
    # Pastries on each tier!
    for k in range(5):
        a = k * (2 * math.pi / 5)
        create_cylinder(f"Scone_{k}", 0.026, 0.024, 0.026, (0.095 * math.cos(a), 0.095 * math.sin(a), tz + 0.058), m_scone, bevel_caps=0.006)
        create_sphere(f"SconeJam_{k}", (0.014, 0.014, 0.009), (0.095 * math.cos(a), 0.095 * math.sin(a), tz + 0.074), m_berry)
    for k in range(4):
        a = k * (math.pi / 2) + 0.35
        create_cylinder(f"RollCake_{k}", 0.022, 0.022, 0.032, (0.068 * math.cos(a), 0.068 * math.sin(a), tz + 0.192), m_matcha if k % 2 == 0 else m_rose, bevel_caps=0.005)
    for k in range(3):
        a = k * (2 * math.pi / 3)
        create_sphere(f"TopSweet_{k}", (0.020, 0.020, 0.016), (0.042 * math.cos(a), 0.042 * math.sin(a), tz + 0.308), m_rose if k != 1 else m_cream)
        create_sphere(f"TopBerry_{k}", (0.009, 0.009, 0.010), (0.042 * math.cos(a), 0.042 * math.sin(a), tz + 0.324), m_berry)

    # Porcelain Teapot (at +X = 0.28, +Y = -0.14)
    tx, ty = 0.28, -0.14
    create_sphere("TeapotBody", (0.072, 0.072, 0.064), (tx, ty, tz + 0.066), m_ivory)
    create_torus("TeapotGoldBand", 0.068, 0.005, (tx, ty, tz + 0.088), m_gold)
    create_sphere("TeapotLid", (0.040, 0.040, 0.020), (tx, ty, tz + 0.128), m_ivory)
    create_sphere("TeapotKnob", (0.012, 0.012, 0.012), (tx, ty, tz + 0.150), m_gold)
    create_cylinder("TeapotSpout", 0.015, 0.008, 0.085, (tx - 0.078, ty, tz + 0.082), m_ivory, rot=(0, -0.75, 0))
    create_torus("TeapotHandle", 0.038, 0.008, (tx + 0.072, ty, tz + 0.072), m_gold, rot=(math.pi / 2, 0, 0))

    # Two Porcelain Teacups & Saucers (at left & front-left)
    for idx, (cx, cy) in enumerate(((-0.28, -0.16), (-0.12, 0.28))):
        create_cylinder(f"Saucer_{idx}", 0.048, 0.068, 0.012, (cx, cy, tz + 0.006), m_ivory, bevel_caps=0.003)
        create_cylinder(f"Cup_{idx}", 0.028, 0.042, 0.048, (cx, cy, tz + 0.036), m_ivory, bevel_caps=0.003)
        create_cylinder(f"CupTea_{idx}", 0.036, 0.036, 0.006, (cx, cy, tz + 0.052), m_tea)
        create_torus(f"CupHandle_{idx}", 0.016, 0.004, (cx + 0.040, cy, tz + 0.038), m_gold, rot=(math.pi / 2, 0, 0))

    normalize_and_export("ba_trinity_teaparty_set.glb")


# ---------------------------------------------------------------------------
# 6. ba_schale_whiteboard_partition.glb - Schale Office Mobile Tactical Whiteboard
# ---------------------------------------------------------------------------
def build_schale_whiteboard_partition():
    clear_scene()
    m_frame = make_material("AlumSilver", 0xD4DCE6, roughness=0.35, metallic=0.68)
    m_blue = make_material("SchaleAccent", 0x5EA8E5, roughness=0.58)
    m_dark = make_material("CasterRubber", 0x303642, roughness=0.72)
    m_note_y = make_material("NoteYellow", 0xFFE885, roughness=0.88)
    m_note_p = make_material("NotePink", 0xFFB8CE, roughness=0.88)
    m_note_m = make_material("NoteMint", 0xA8ECD4, roughness=0.88)
    m_note_b = make_material("NoteBlue", 0xA8DAFF, roughness=0.88)
    m_mk_red = make_material("MarkerRed", 0xE65564, roughness=0.50)
    m_mk_blue = make_material("MarkerBlue", 0x4594E5, roughness=0.50)
    m_mk_blk = make_material("MarkerBlk", 0x2A303A, roughness=0.50)

    # Crisp tactical schedule & Kivotos diagram whiteboard texture!
    def wb_px(x, y, w, h):
        r, g, b = 248, 250, 253
        # Subtle calendar grid lines on left half
        if 14 <= x <= 122 and 18 <= y <= 106:
            if (x - 14) % 18 == 0 or (y - 18) % 18 == 0:
                r, g, b = 205, 222, 238
            if 90 <= y <= 106:
                r, g, b = 94, 168, 229  # Schedule header bar
            elif 38 <= x <= 52 and 56 <= y <= 70:
                r, g, b = 255, 190, 208  # Highlighted day
            elif 74 <= x <= 88 and 38 <= y <= 52:
                r, g, b = 175, 232, 210  # Cafe duty block
        # Right half: Kivotos tactical flow boxes & arrows
        if 142 <= x <= 198 and 76 <= y <= 100:
            r, g, b = 220, 240, 255
            if x in (142, 198) or y in (76, 100):
                r, g, b = 68, 138, 210
        if 148 <= x <= 232 and 34 <= y <= 58:
            r, g, b = 255, 244, 212
            if x in (148, 232) or y in (34, 58):
                r, g, b = 225, 155, 70
        # Connecting tactical blue line
        if 168 <= x <= 171 and 58 <= y <= 76:
            r, g, b = 68, 138, 210
        return (r, g, b, 255)

    img_wb = make_packed_image("SchaleWhiteboardTex", 256, 128, wb_px)
    m_wb = make_textured_material("WhiteboardSurface", img_wb, roughness=0.22)

    # Mobile rolling H-frame stand with 4 swivel casters (width ~1.46m, height ~1.62m)
    for sx in (-0.64, 0.64):
        create_beveled_box(f"FootBar_{sx:.2f}", (0.055, 0.52, 0.042), (sx, 0.0, 0.078), m_frame, bevel_width=0.012)
        create_cylinder(f"Upright_{sx:.2f}", 0.022, 0.022, 1.44, (sx, 0.0, 0.80), m_frame)
        create_beveled_box(f"BlueCap_{sx:.2f}", (0.054, 0.054, 0.045), (sx, 0.0, 1.54), m_blue, bevel_width=0.012)
        for cy in (-0.21, 0.21):
            create_cylinder(f"CasterWheel_{sx:.2f}_{cy:.2f}", 0.028, 0.028, 0.022, (sx, cy, 0.028), m_dark, rot=(0, math.pi / 2, 0))
            create_cylinder(f"CasterStem_{sx:.2f}_{cy:.2f}", 0.008, 0.008, 0.035, (sx, cy, 0.052), m_frame)
    create_cylinder("CrossBar", 0.018, 0.018, 1.28, (0.0, 0.0, 0.34), m_frame, rot=(0, math.pi / 2, 0))

    # Framed Porcelain Whiteboard Panel (center Z = 1.12m)
    create_beveled_box("BoardFrame", (1.36, 0.042, 0.88), (0.0, 0.0, 1.12), m_frame, bevel_width=0.012)
    create_beveled_box("BoardBack", (1.30, 0.018, 0.82), (0.0, 0.012, 1.12), m_blue, bevel_width=0.004)
    create_uv_panel("BoardFront", 1.28, 0.80, 0.012, (0.0, -0.020, 1.12), m_wb)

    # Full-width Aluminum Marker Tray + Colored Markers + Eraser
    create_beveled_box("MarkerTray", (1.22, 0.085, 0.022), (0.0, -0.055, 0.69), m_frame, bevel_width=0.005)
    create_cylinder("Marker1", 0.009, 0.009, 0.12, (-0.24, -0.065, 0.708), m_mk_red, rot=(0, math.pi / 2, 0.06))
    create_cylinder("Marker2", 0.009, 0.009, 0.12, (-0.06, -0.065, 0.708), m_mk_blue, rot=(0, math.pi / 2, -0.04))
    create_cylinder("Marker3", 0.009, 0.009, 0.12, (0.12, -0.065, 0.708), m_mk_blk, rot=(0, math.pi / 2, 0.02))
    create_beveled_box("Eraser", (0.11, 0.042, 0.028), (0.34, -0.065, 0.715), m_blue, bevel_width=0.006)

    # 3D Sticky Notes & Magnets stuck on the whiteboard surface!
    notes = [
        (-0.46, 1.32, 0.08, m_note_y),
        (-0.34, 1.30, -0.06, m_note_p),
        (0.42, 1.36, 0.05, m_note_m),
        (0.51, 1.24, -0.10, m_note_y),
        (0.45, 0.88, 0.07, m_note_b),
        (-0.50, 0.86, -0.05, m_note_p),
    ]
    for i, (nx, nz, rz, nmat) in enumerate(notes):
        create_beveled_box(f"StickyNote_{i}", (0.085, 0.006, 0.085), (nx, -0.029, nz), nmat, bevel_width=0.002, rot=(0, rz, 0))
        create_cylinder(f"Magnet_{i}", 0.011, 0.011, 0.010, (nx, -0.034, nz + 0.032), m_blue if i % 2 == 0 else m_mk_red, rot=(math.pi / 2, 0, 0))

    normalize_and_export("ba_schale_whiteboard_partition.glb")


# ---------------------------------------------------------------------------
# 7. ba_loaded_bookcase.glb - Warm Maple Full-Loaded Bookcase + Peroro Trophy & Baskets
# ---------------------------------------------------------------------------
def build_loaded_bookcase():
    clear_scene()
    img_wood = make_wood_grain_image("MapleBookcase", (224, 185, 138), (196, 154, 106))
    m_wood = make_textured_material("BookcaseMaple", img_wood, roughness=0.80)
    m_back = make_material("BookcaseBack", 0xF5EFE4, roughness=0.86)
    m_basket = make_material("WovenBasket", 0xD2A673, roughness=0.90)
    m_gold = make_material("TrophyGold", 0xE8C468, roughness=0.32, metallic=0.72)
    m_pot = make_material("PlantPot", 0xEAE3D8, roughness=0.76)
    m_leaf = make_material("LeafGreen", 0x6BB57A, roughness=0.80)
    book_mats = [
        make_material("BookSky", 0x7ABAE8, roughness=0.84),
        make_material("BookCoral", 0xEC828D, roughness=0.84),
        make_material("BookMint", 0x83D1B6, roughness=0.84),
        make_material("BookButter", 0xF2D379, roughness=0.84),
        make_material("BookNavy", 0x4E6A96, roughness=0.84),
        make_material("BookLav", 0xB8A1E3, roughness=0.84),
        make_material("BookCream", 0xF5ECE0, roughness=0.86),
    ]

    # Dimensions: 1.06m wide x 0.36m deep x ~1.64m tall (right in 1.45~1.75m spec!)
    create_beveled_box("Plinth", (1.02, 0.34, 0.06), (0.0, 0.0, 0.03), m_wood, bevel_width=0.012)
    create_beveled_box("SideL", (0.042, 0.34, 1.40), (-0.50, 0.0, 0.76), m_wood, bevel_width=0.010)
    create_beveled_box("SideR", (0.042, 0.34, 1.40), (0.50, 0.0, 0.76), m_wood, bevel_width=0.010)
    create_beveled_box("TopCap", (1.08, 0.37, 0.040), (0.0, -0.005, 1.46), m_wood, bevel_width=0.014)
    create_beveled_box("BackBoard", (0.98, 0.022, 1.38), (0.0, 0.158, 0.75), m_back, bevel_width=0.004)

    shelf_zs = [0.08, 0.40, 0.73, 1.06]
    for i, sz in enumerate(shelf_zs):
        create_beveled_box(f"Shelf_{i}", (0.98, 0.32, 0.028), (0.0, 0.0, sz), m_wood, bevel_width=0.006)

    # Bottom shelf: 2 woven storage baskets
    for idx, bx in enumerate((-0.24, 0.24)):
        create_beveled_box(f"Basket_{idx}", (0.40, 0.27, 0.22), (bx, -0.01, 0.205), m_basket, bevel_width=0.025)
        create_beveled_box(f"BasketHandle_{idx}", (0.12, 0.025, 0.032), (bx, -0.15, 0.24), m_wood, bevel_width=0.006)

    # Shelf 1 (Z=0.415): Full row of upright + leaning books
    bx = -0.44
    for i in range(11):
        bw = 0.042 + (i % 3) * 0.010
        bh = 0.20 + (i % 4) * 0.022
        bm = book_mats[i % len(book_mats)]
        tilt = -0.22 if i == 10 else 0.0
        create_beveled_box(f"S1Book_{i}", (bw, 0.21, bh), (bx + bw * 0.5 + (0.04 if tilt else 0), 0.01, 0.415 + bh * 0.5), bm, bevel_width=0.005, rot=(0, tilt, 0))
        bx += bw + 0.008
    # Stacked horizontal books on right of shelf 1
    for i in range(3):
        create_beveled_box(f"S1Stack_{i}", (0.20, 0.18, 0.034), (0.32, 0.0, 0.432 + i * 0.035), book_mats[(i + 2) % len(book_mats)], bevel_width=0.005, rot=(0, 0, (i - 1) * 0.08))

    # Shelf 2 (Z=0.745): Books on left & right + Golden Peroro Trophy in center!
    bx = -0.44
    for i in range(6):
        bw = 0.044 + (i % 2) * 0.012
        bh = 0.21 + ((i + 1) % 3) * 0.022
        create_beveled_box(f"S2BookL_{i}", (bw, 0.21, bh), (bx + bw * 0.5, 0.01, 0.745 + bh * 0.5), book_mats[(i + 3) % len(book_mats)], bevel_width=0.005)
        bx += bw + 0.007
    # Center mini golden trophy
    create_cylinder("TrophyBase", 0.055, 0.045, 0.042, (0.0, 0.0, 0.766), m_wood, bevel_caps=0.004)
    create_sphere("TrophyFig", (0.052, 0.046, 0.058), (0.0, 0.0, 0.840), m_gold)
    create_sphere("TrophyCrest", (0.014, 0.018, 0.020), (0.0, 0.0, 0.902), m_gold)
    bx = 0.15
    for i in range(5):
        bw = 0.046 + (i % 2) * 0.010
        bh = 0.20 + (i % 3) * 0.024
        create_beveled_box(f"S2BookR_{i}", (bw, 0.21, bh), (bx + bw * 0.5, 0.01, 0.745 + bh * 0.5), book_mats[(i + 5) % len(book_mats)], bevel_width=0.005)
        bx += bw + 0.007

    # Shelf 3 (Z=1.075): Books + Cute Trailing Potted Plant
    bx = -0.44
    for i in range(8):
        bw = 0.045 + (i % 3) * 0.008
        bh = 0.20 + (i % 3) * 0.025
        create_beveled_box(f"S3Book_{i}", (bw, 0.20, bh), (bx + bw * 0.5, 0.01, 1.075 + bh * 0.5), book_mats[(i + 1) % len(book_mats)], bevel_width=0.005)
        bx += bw + 0.008
    # Potted plant on right of Shelf 3
    create_cylinder("ShelfPot", 0.052, 0.068, 0.100, (0.30, -0.01, 1.125), m_pot, bevel_caps=0.005)
    for k in range(6):
        ang = k * math.pi / 3.0
        create_sphere(f"ShelfLeaf_{k}", (0.045, 0.028, 0.018), (0.30 + 0.055 * math.cos(ang), -0.01 + 0.055 * math.sin(ang), 1.198), m_leaf, rot=(0.35, 0, ang))
    create_sphere("ShelfLeafTop", (0.040, 0.040, 0.036), (0.30, -0.01, 1.215), m_leaf)

    # Top decorations (Photo frame, peak ~1.67m)
    create_beveled_box("TopFrame", (0.16, 0.022, 0.20), (-0.28, 0.02, 1.58), m_wood, bevel_width=0.006, rot=(-0.15, 0, 0.12))
    create_beveled_box("TopFrameMat", (0.12, 0.010, 0.16), (-0.28, 0.008, 1.58), m_back, bevel_width=0.002, rot=(-0.15, 0, 0.12))

    normalize_and_export("ba_loaded_bookcase.glb")


# ---------------------------------------------------------------------------
# 8. ba_cozy_tv_console.glb - Mid-Century Oak Gaming TV Console + Monstera Planter
# ---------------------------------------------------------------------------
def build_cozy_tv_console():
    clear_scene()
    img_wood = make_wood_grain_image("ConsoleOak", (214, 170, 122), (182, 136, 88))
    m_oak = make_textured_material("ConsoleOakMat", img_wood, roughness=0.78)
    m_cream = make_material("ConsoleCream", 0xF7F3EA, roughness=0.82)
    m_dark = make_material("TVBezel", 0x2A313D, roughness=0.48)
    m_con_w = make_material("ConsoleWhite", 0xF5F7FA, roughness=0.45)
    m_con_b = make_material("JoyCyan", 0x4EC5F1, roughness=0.48)
    m_con_r = make_material("JoyCoral", 0xF76E7C, roughness=0.48)
    m_pot = make_material("MonsteraPot", 0xEFE6D8, roughness=0.75)
    m_soil = make_material("PlanterSoil", 0x5B4333, roughness=0.92)
    m_stem = make_material("MonsteraStem", 0x4B8B56, roughness=0.80)
    m_leaf = make_material("MonsteraLeaf", 0x529E63, roughness=0.72)

    # Cozy glowing TV home dashboard screen texture
    def tv_px(x, y, w, h):
        # Soft twilight sky gradient + cozy game tiles
        t = y / float(h)
        r = 58 * (1 - t) + 125 * t
        g = 118 * (1 - t) + 195 * t
        b = 185 * (1 - t) + 245 * t
        # 3 bright app tiles in center
        if 20 <= y <= 52:
            if 16 <= x <= 42:
                return (255, 165, 190, 255)
            if 50 <= x <= 78:
                return (140, 230, 195, 255)
            if 86 <= x <= 112:
                return (255, 224, 130, 255)
        return (r, g, b, 255)
    img_tv = make_packed_image("CozyTVScreenTex", 128, 72, tv_px)
    m_tv_scr = make_textured_material("TVScreenGlow", img_tv, roughness=0.20, emission_strength=0.85)

    # Tapered oak legs & rounded media cabinet (shifted slightly left so Monstera planter sits beside it)
    cx = -0.22
    for i, (lx, ly) in enumerate(((cx - 0.56, -0.17), (cx + 0.56, -0.17), (cx - 0.56, 0.17), (cx + 0.56, 0.17))):
        create_cylinder(f"TVLeg_{i}", 0.018, 0.028, 0.16, (lx, ly, 0.08), m_oak, bevel_caps=0.004)
    create_beveled_box("Cabinet", (1.32, 0.44, 0.36), (cx, 0.0, 0.34), m_oak, bevel_width=0.025)
    # Left & Right cream slatted doors + Center open console bay
    create_beveled_box("DoorL", (0.40, 0.026, 0.28), (cx - 0.42, -0.222, 0.34), m_cream, bevel_width=0.008)
    create_beveled_box("DoorR", (0.40, 0.026, 0.28), (cx + 0.42, -0.222, 0.34), m_cream, bevel_width=0.008)
    create_beveled_box("CenterBay", (0.38, 0.36, 0.26), (cx, -0.03, 0.34), m_dark, bevel_width=0.008)
    create_beveled_box("BayShelf", (0.38, 0.36, 0.02), (cx, -0.03, 0.34), m_oak, bevel_width=0.004)

    # Handheld-Dock Game Console + Dual Controllers
    create_beveled_box("GameDock", (0.16, 0.055, 0.095), (cx + 0.36, -0.02, 0.568), m_con_w, bevel_width=0.008)
    create_beveled_box("JoyL", (0.026, 0.048, 0.092), (cx + 0.27, -0.02, 0.568), m_con_b, bevel_width=0.006)
    create_beveled_box("JoyR", (0.026, 0.048, 0.092), (cx + 0.45, -0.02, 0.568), m_con_r, bevel_width=0.006)
    # Two gamepads in the center shelf
    create_beveled_box("Gamepad1", (0.13, 0.08, 0.032), (cx - 0.08, -0.08, 0.372), m_con_w, bevel_width=0.012, rot=(0, 0, 0.14))
    create_beveled_box("Gamepad2", (0.13, 0.08, 0.032), (cx + 0.08, -0.08, 0.372), m_con_b, bevel_width=0.012, rot=(0, 0, -0.12))

    # Flatscreen TV on dual angled feet
    create_beveled_box("TVFootL", (0.04, 0.20, 0.024), (cx - 0.30, 0.02, 0.532), m_dark, bevel_width=0.006)
    create_beveled_box("TVFootR", (0.04, 0.20, 0.024), (cx + 0.30, 0.02, 0.532), m_dark, bevel_width=0.006)
    create_beveled_box("TVBody", (0.98, 0.045, 0.58), (cx - 0.04, 0.04, 0.84), m_dark, bevel_width=0.014)
    create_uv_panel("TVScreen", 0.92, 0.52, 0.012, (cx - 0.04, 0.016, 0.84), m_tv_scr)

    # Sculpted Indoor Monstera Deliciosa Ceramic Floor Planter (at right side, X = 0.68)
    px, py = 0.68, 0.02
    create_cylinder("PotBase", 0.145, 0.185, 0.30, (px, py, 0.15), m_pot, vertices=28, bevel_caps=0.012)
    create_torus("PotRim", 0.185, 0.014, (px, py, 0.295), m_pot)
    create_cylinder("PotSoil", 0.168, 0.168, 0.02, (px, py, 0.275), m_soil)
    # 7 arching Monstera stems + broad glossy heart-shaped leaves
    leaf_specs = [
        (0.0, 0.38, 0.16, 0.58, 0.45),
        (1.05, 0.44, 0.19, 0.68, 0.38),
        (2.15, 0.36, 0.18, 0.56, 0.50),
        (3.20, 0.48, 0.15, 0.74, 0.30),
        (4.25, 0.40, 0.20, 0.62, 0.46),
        (5.25, 0.34, 0.17, 0.52, 0.52),
        (0.55, 0.54, 0.08, 0.82, 0.18),
    ]
    for i, (ang, sh, spread, lz, tilt) in enumerate(leaf_specs):
        dx = spread * math.cos(ang)
        dy = spread * math.sin(ang)
        create_cylinder(f"Stem_{i}", 0.010, 0.007, sh, (px + dx * 0.5, py + dy * 0.5, 0.28 + sh * 0.48), m_stem, rot=(tilt * math.sin(ang), -tilt * math.cos(ang), 0))
        create_sphere(f"LeafMain_{i}", (0.115, 0.095, 0.012), (px + dx, py + dy, lz), m_leaf, segments=16, rings=10, rot=(tilt * 0.85, 0, ang))
        create_sphere(f"LeafLobe_{i}", (0.068, 0.072, 0.011), (px + dx * 1.18, py + dy * 1.18, lz - 0.012), m_leaf, segments=14, rings=8, rot=(tilt * 0.95, 0, ang + 0.35))

    normalize_and_export("ba_cozy_tv_console.glb")


def main():
    build_momo_peroro_sofa()
    build_gelato_dessert_counter()
    build_espresso_bar_station()
    build_gamedev_arcade_cabinet()
    build_trinity_teaparty_set()
    build_schale_whiteboard_partition()
    build_loaded_bookcase()
    build_cozy_tv_console()
    print("=== All 8 bespoke Blue Archive & lifestyle furniture GLBs generated ===")


if __name__ == "__main__":
    main()

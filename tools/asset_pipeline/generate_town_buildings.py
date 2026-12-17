"""
Headless Blender 5.2.4 generator for 6 iconic Kivotos Town / Life-Sim miniature
diorama exterior building GLB models in assets/library/buildings/bldg_*.glb:

  1. bldg_angel24_convenience.glb - Angel 24 24h Convenience Store (single-story ~3.9m)
  2. bldg_corner_dessert_cafe.glb - Street-Corner Dessert Cafe (two-story ~5.8m)
  3. bldg_academy_clubhouse.glb   - Kivotos Academy Classroom & Club Building (two-story ~6.6m)
  4. bldg_suburban_villa.glb      - Cozy Two-Story Suburban House (two-story ~6.1m)
  5. bldg_bakery_bookshop.glb     - Shopping Street Bakery & Bookshop (two-story ~5.9m)
  6. bldg_park_gazebo_plaza.glb   - Town Mini Park Gazebo, Benches & Blossom Trees (~3.7m)

Conventions:
  - Origin strictly at bottom center (0, 0, 0) (Blender min_z == 0.0, center_x == 0.0, center_y == 0.0)
  - Blender Z-up -> glTF/Godot Y-up (export_yup=True)
  - Blender -Y front -> glTF/Godot +Z front
  - Crisp packed procedural PNG signage, awnings, clocks & street artwork (zero external files)
  - Rich bevels, overhangs, recessed multi-pane windows, rooftop AC units, street props
"""

import math
import os
import struct
import zlib
import bpy
import bmesh
from mathutils import Vector, Euler

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "library", "buildings")
os.makedirs(OUT_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# Pure-Python PNG texture + pixel bitmap font renderer (zero external deps)
# ---------------------------------------------------------------------------
FONT_5X7 = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "G": ["01111", "10000", "10000", "10111", "10001", "10001", "01111"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "&": ["01100", "10010", "10100", "01000", "10101", "10010", "01101"],
    " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}


def _png_chunk(chunk_type, data):
    chunk = chunk_type + data
    return struct.pack(">I", len(data)) + chunk + struct.pack(">I", zlib.crc32(chunk) & 0xFFFFFFFF)


def make_packed_image_from_buf(name, width, height, buf):
    """buf is a flat bytearray of length width*height*4 (row 0 = top in PNG, we flip from bottom-up UV)."""
    raw = bytearray()
    for y in range(height - 1, -1, -1):  # UV v=0 is bottom, PNG row 0 is top
        raw.append(0)
        start = y * width * 4
        raw.extend(buf[start : start + width * 4])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png_bytes = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", zlib.compress(bytes(raw), level=6))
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


def make_canvas(w, h, rgba):
    buf = bytearray(w * h * 4)
    r, g, b, a = rgba
    for i in range(0, len(buf), 4):
        buf[i] = r
        buf[i + 1] = g
        buf[i + 2] = b
        buf[i + 3] = a
    return buf


def fill_rect(buf, w, h, x0, y0, x1, y1, rgba):
    r, g, b, a = rgba
    for y in range(max(0, y0), min(h, y1)):
        for x in range(max(0, x0), min(w, x1)):
            idx = (y * w + x) * 4
            buf[idx] = r
            buf[idx + 1] = g
            buf[idx + 2] = b
            buf[idx + 3] = a


def draw_text(buf, w, h, text, start_x, start_y, scale, rgba):
    """Draws crisp bitmap text where start_y is the bottom-left baseline in UV space."""
    cx = start_x
    for ch in text.upper():
        glyph = FONT_5X7.get(ch, FONT_5X7[" "])
        for row_i, row in enumerate(glyph):
            for col_i, bit in enumerate(row):
                if bit == "1":
                    # row 0 is top of glyph -> higher UV y
                    py = start_y + (6 - row_i) * scale
                    px = cx + col_i * scale
                    fill_rect(buf, w, h, px, py, px + scale, py + scale, rgba)
        cx += 6 * scale


# ---------------------------------------------------------------------------
# Blender geometry & material helpers
# ---------------------------------------------------------------------------
def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear(hex_rgb):
    return (
        srgb_to_linear(((hex_rgb >> 16) & 0xFF) / 255.0),
        srgb_to_linear(((hex_rgb >> 8) & 0xFF) / 255.0),
        srgb_to_linear((hex_rgb & 0xFF) / 255.0),
        1.0,
    )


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
    if emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = col
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_textured_material(name, img, roughness=0.72, metallic=0.0, emission_strength=0.0):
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


def set_smooth(obj, smooth=True):
    for poly in obj.data.polygons:
        poly.use_smooth = smooth


def assign_box_uvs(bm, scale=0.5):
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


def box(name, size, center, mat, bevel=0.03, seg=2, rot=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name + "_M")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    if bevel > 0.0:
        bw = min(bevel, min(sx, sy, sz) * 0.42)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bw, segments=seg, affect="EDGES", clamp_overlap=True)
    assign_box_uvs(bm)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    set_smooth(obj, True)
    return obj


def panel(name, w, h, d, center, mat, rot=(0, 0, 0)):
    """Signboard panel facing -Y with exact [0,1]x[0,1] front UVs."""
    mesh = bpy.data.meshes.new(name + "_M")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= w
        v.co.y *= d
        v.co.z *= h
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (co.x / w + 0.5, co.z / h + 0.5)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    return obj


def cyl(name, r1, r2, depth, center, mat, seg=24, rot=(0, 0, 0), bevel_caps=0.0):
    mesh = bpy.data.meshes.new(name + "_M")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=depth)
    if bevel_caps > 0.0:
        edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 0.001]
        if edges:
            bmesh.ops.bevel(bm, geom=edges, offset=bevel_caps, segments=2, affect="EDGES", clamp_overlap=True)
    assign_box_uvs(bm)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    set_smooth(obj, True)
    return obj


def sphere(name, radii, center, mat, seg=20, rings=12, rot=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name + "_M")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    rx, ry, rz = radii
    for v in bm.verts:
        v.co.x *= rx
        v.co.y *= ry
        v.co.z *= rz
    assign_box_uvs(bm)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    set_smooth(obj, True)
    return obj


def gable_prism(name, width, depth, height, center, mat):
    """Creates a clean triangular pitched gable prism along X (ridge running along X)."""
    mesh = bpy.data.meshes.new(name + "_M")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    hw, hd = width * 0.5, depth * 0.5
    v0 = bm.verts.new((-hw, -hd, 0.0))
    v1 = bm.verts.new((hw, -hd, 0.0))
    v2 = bm.verts.new((hw, hd, 0.0))
    v3 = bm.verts.new((-hw, hd, 0.0))
    v4 = bm.verts.new((-hw, 0.0, height))
    v5 = bm.verts.new((hw, 0.0, height))
    bm.faces.new((v0, v3, v2, v1))  # bottom
    bm.faces.new((v0, v1, v5, v4))  # front slope
    bm.faces.new((v2, v3, v4, v5))  # back slope
    bm.faces.new((v3, v0, v4))      # left gable
    bm.faces.new((v1, v2, v5))      # right gable
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    assign_box_uvs(bm)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(center)
    obj.data.materials.append(mat)
    return obj


def add_mullioned_window(prefix, center, width, height, frame_mat, glass_mat, sill_mat, cols=2, rows=2, facing="-Y"):
    """Builds a recessed architectural window with outer frame, inner mullions, sill & glass."""
    cx, cy, cz = center
    if facing == "-Y":
        box(f"{prefix}_Frame", (width + 0.14, 0.12, height + 0.14), (cx, cy, cz), frame_mat, bevel=0.015)
        box(f"{prefix}_Glass", (width, 0.04, height), (cx, cy - 0.03, cz), glass_mat, bevel=0.004)
        box(f"{prefix}_Sill", (width + 0.22, 0.18, 0.07), (cx, cy - 0.04, cz - height * 0.5 - 0.07), sill_mat, bevel=0.015)
        for c in range(1, cols):
            mx = cx - width * 0.5 + width * (c / cols)
            box(f"{prefix}_MV_{c}", (0.04, 0.07, height), (mx, cy - 0.04, cz), frame_mat, bevel=0.008)
        for r in range(1, rows):
            mz = cz - height * 0.5 + height * (r / rows)
            box(f"{prefix}_MH_{r}", (width, 0.07, 0.04), (cx, cy - 0.04, mz), frame_mat, bevel=0.008)
    elif facing == "+X":
        box(f"{prefix}_Frame", (0.12, width + 0.14, height + 0.14), (cx, cy, cz), frame_mat, bevel=0.015)
        box(f"{prefix}_Glass", (0.04, width, height), (cx + 0.03, cy, cz), glass_mat, bevel=0.004)
        box(f"{prefix}_Sill", (0.18, width + 0.22, 0.07), (cx + 0.04, cy, cz - height * 0.5 - 0.07), sill_mat, bevel=0.015)
        for c in range(1, cols):
            my = cy - width * 0.5 + width * (c / cols)
            box(f"{prefix}_MV_{c}", (0.07, 0.04, height), (cx + 0.04, my, cz), frame_mat, bevel=0.008)


def add_striped_awning(prefix, center, width, depth, mat_a, mat_b, stripes=9):
    """Builds a charming scalloped striped cafe/shop fabric awning sloping forward (-Y)."""
    cx, cy, cz = center
    sw = width / stripes
    for i in range(stripes):
        sx = cx - width * 0.5 + sw * (i + 0.5)
        m = mat_a if i % 2 == 0 else mat_b
        box(f"{prefix}_S_{i}", (sw + 0.004, depth, 0.08), (sx, cy, cz), m, bevel=0.015, rot=(0.38, 0, 0))
        # Rounded scalloped valence tab at front edge
        cyl(f"{prefix}_Val_{i}", sw * 0.48, sw * 0.48, 0.05, (sx, cy - depth * 0.46, cz - depth * 0.20), m, seg=14, rot=(math.pi / 2, 0, 0))


def add_ac_unit(prefix, center, mat_body, mat_dark, rot_z=0.0):
    cx, cy, cz = center
    box(f"{prefix}_Body", (0.68, 0.30, 0.52), (cx, cy, cz + 0.26), mat_body, bevel=0.02, rot=(0, 0, rot_z))
    cyl(f"{prefix}_Fan", 0.17, 0.17, 0.04, (cx - 0.10, cy - 0.15, cz + 0.26), mat_dark, seg=20, rot=(math.pi / 2, 0, rot_z))


def add_flower_box(prefix, center, width, mat_wood, mat_leaf, flower_mats):
    cx, cy, cz = center
    box(f"{prefix}_Box", (width, 0.24, 0.22), (cx, cy, cz), mat_wood, bevel=0.018)
    n = max(3, int(width / 0.24))
    for i in range(n):
        fx = cx - width * 0.38 + (width * 0.76) * (i / max(1, n - 1))
        sphere(f"{prefix}_Bush_{i}", (0.14, 0.13, 0.12), (fx, cy, cz + 0.15), mat_leaf, seg=12, rings=8)
        sphere(f"{prefix}_Flw_{i}", (0.055, 0.055, 0.055), (fx + (0.03 if i % 2 else -0.03), cy - 0.06, cz + 0.23), flower_mats[i % len(flower_mats)], seg=10, rings=8)


def normalize_and_export(filename):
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
    tris = sum(sum(len(p.vertices) - 2 for p in m.data.polygons) for m in meshes)
    packed = sum(1 for img in bpy.data.images if img.packed_file is not None)
    w, d, h = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
    print(f"[Generated BLDG] {filename:34s} tris={tris:5d} imgs={packed} dims=({w:.2f}, {d:.2f}, {h:.2f})m")


# ---------------------------------------------------------------------------
# 1. bldg_angel24_convenience.glb - Angel 24 Convenience Store (Kivotos Tribute)
# ---------------------------------------------------------------------------
def build_angel24_convenience():
    clear_scene()
    m_sidewalk = make_material("Sidewalk", 0xD9DDE2, roughness=0.88)
    m_wall = make_material("A24WallWhite", 0xF5F8FC, roughness=0.80)
    m_tile = make_material("A24LowerTile", 0xDCEAF6, roughness=0.78)
    m_sky = make_material("A24SkyBlue", 0x39A8F0, roughness=0.52)
    m_mint = make_material("A24MintBand", 0x62D8C9, roughness=0.55)
    m_dark = make_material("A24FrameDark", 0x323D4E, roughness=0.55)
    m_glass = make_material("A24Glass", 0xD5F0FF, roughness=0.12, alpha=0.35)
    m_warm_int = make_material("A24InteriorLight", 0xFFF7E4, roughness=0.82, emission_strength=0.45)
    m_ac = make_material("ACWhite", 0xE6EBF0, roughness=0.75)
    m_pink = make_material("SnackPink", 0xF78BA8, roughness=0.75)
    m_yellow = make_material("SnackYellow", 0xFAD76B, roughness=0.75)
    m_red = make_material("DrinkRed", 0xEC626C, roughness=0.70)
    m_green = make_material("DrinkGreen", 0x72CE96, roughness=0.70)

    # Crisp backlit "ANGEL 24" fascia banner texture
    w, h = 256, 64
    buf = make_canvas(w, h, (248, 252, 255, 255))
    fill_rect(buf, w, h, 0, 52, w, 64, (57, 168, 240, 255))   # top sky stripe
    fill_rect(buf, w, h, 0, 0, w, 10, (98, 216, 201, 255))    # bottom mint stripe
    fill_rect(buf, w, h, 0, 10, w, 15, (57, 168, 240, 255))   # accent blue stripe
    draw_text(buf, w, h, "ANGEL 24", 46, 20, 4, (36, 118, 205, 255))
    img_sign = make_packed_image_from_buf("Angel24FasciaTex", w, h, buf)
    m_sign = make_textured_material("Angel24FasciaMat", img_sign, roughness=0.35, emission_strength=0.65)

    # Sidewalk base & main store shell (single-story ~3.88m tall)
    box("SidewalkPlinth", (6.20, 4.80, 0.16), (0.0, -0.20, 0.08), m_sidewalk, bevel=0.04)
    # Interior bright backdrop + visible merchandise shelves through wide glass storefront!
    box("InteriorBack", (5.10, 3.10, 2.75), (0.0, 0.35, 1.54), m_warm_int, bevel=0.02)
    for row_i, sy in enumerate((0.25, -0.45)):
        box(f"ShelfRack_{row_i}", (2.40, 0.34, 1.55), (-0.95, sy, 0.94), m_wall, bevel=0.015)
        for p_i in range(6):
            px = -1.95 + p_i * 0.40
            pm = [m_pink, m_yellow, m_sky, m_green, m_red, m_mint][(p_i + row_i * 2) % 6]
            box(f"Product_{row_i}_{p_i}", (0.28, 0.24, 0.26), (px, sy - 0.04, 1.25), pm, bevel=0.01)
            box(f"ProductLow_{row_i}_{p_i}", (0.28, 0.24, 0.24), (px, sy - 0.04, 0.85), pm, bevel=0.01)
    # Drink cooler along right interior wall
    box("DrinkCooler", (1.20, 0.45, 1.90), (1.70, 0.10, 1.12), m_sky, bevel=0.02)

    # Exterior walls wrapping left, right, back, upper parapet & front columns
    box("BackWall", (5.50, 0.28, 3.05), (0.0, 1.80, 1.68), m_wall, bevel=0.03)
    box("LeftWall", (0.28, 3.50, 3.05), (-2.62, 0.20, 1.68), m_wall, bevel=0.03)
    box("RightWall", (0.28, 3.50, 3.05), (2.62, 0.20, 1.68), m_wall, bevel=0.03)
    box("LeftTileBase", (0.32, 3.54, 0.65), (-2.62, 0.20, 0.48), m_tile, bevel=0.02)
    box("RightTileBase", (0.32, 3.54, 0.65), (2.62, 0.20, 0.48), m_tile, bevel=0.02)
    # Front storefront framing pillars + low wall + large translucent windows + sliding glass doors
    box("FrontKickL", (2.55, 0.24, 0.56), (-1.28, -1.42, 0.44), m_tile, bevel=0.02)
    box("FrontKickR", (0.90, 0.24, 0.56), (2.12, -1.42, 0.44), m_tile, bevel=0.02)
    for px in (-2.55, -1.28, 0.02, 1.65, 2.55):
        box(f"FrontPillar_{px:.2f}", (0.14, 0.22, 2.50), (px, -1.42, 1.41), m_dark, bevel=0.015)
    box("WindowGlassL", (2.44, 0.04, 1.92), (-1.28, -1.42, 1.68), m_glass, bevel=0.005)
    box("WindowGlassR", (0.82, 0.04, 1.92), (2.12, -1.42, 1.68), m_glass, bevel=0.005)
    # Automatic sliding entrance doors with blue safety decal stripe
    box("DoorFrameTop", (1.66, 0.24, 0.14), (0.84, -1.42, 2.56), m_dark, bevel=0.015)
    box("SlidingDoorL", (0.76, 0.05, 2.34), (0.44, -1.45, 1.33), m_glass, bevel=0.006)
    box("SlidingDoorR", (0.76, 0.05, 2.34), (1.24, -1.45, 1.33), m_glass, bevel=0.006)
    box("DoorStripe", (1.56, 0.07, 0.12), (0.84, -1.46, 1.25), m_sky, bevel=0.005)

    # Iconic Angel 24 Overhanging Backlit Fascia Canopy + Roof Slab + Rooftop AC Units
    box("CanopySlab", (5.84, 4.10, 0.26), (0.0, 0.02, 2.86), m_wall, bevel=0.03)
    box("FasciaSignBox", (5.88, 0.28, 0.88), (0.0, -1.94, 3.30), m_wall, bevel=0.03)
    panel("Angel24FrontBanner", 5.64, 0.78, 0.04, (0.0, -2.085, 3.30), m_sign)
    box("SideBandL", (0.10, 3.92, 0.24), (-2.91, 0.02, 3.30), m_sky, bevel=0.015)
    box("SideBandR", (0.10, 3.92, 0.24), (2.91, 0.02, 3.30), m_sky, bevel=0.015)
    box("RoofParapet", (5.76, 3.88, 0.34), (0.0, 0.05, 3.16), m_wall, bevel=0.03)
    add_ac_unit("RoofAC1", (-1.35, 0.75, 3.32), m_ac, m_dark)
    add_ac_unit("RoofAC2", (-0.50, 0.75, 3.32), m_ac, m_dark)

    # Street Props: Iconic Blue Beverage Vending Machine (front-left) + A-Frame Promo Stand + Trash Bin
    vx, vy = -2.25, -1.88
    box("VendingBody", (0.86, 0.56, 1.62), (vx, vy, 0.97), m_sky, bevel=0.03)
    box("VendingDisplay", (0.72, 0.06, 0.78), (vx, vy - 0.27, 1.30), m_warm_int, bevel=0.01)
    for r_i in range(3):
        for c_i in range(5):
            cm = [m_red, m_green, m_sky, m_yellow, m_pink][(r_i + c_i) % 5]
            cyl(f"Can_{r_i}_{c_i}", 0.036, 0.036, 0.12, (vx - 0.24 + c_i * 0.12, vy - 0.30, 1.05 + r_i * 0.22), cm, seg=10)
    box("VendingSlot", (0.62, 0.08, 0.24), (vx, vy - 0.26, 0.45), m_dark, bevel=0.01)
    # Promo A-frame stand near entrance
    box("AFrameFront", (0.48, 0.04, 0.78), (2.15, -2.05, 0.54), m_mint, bevel=0.01, rot=(0.18, 0, -0.2))
    box("AFrameBack", (0.48, 0.04, 0.78), (2.22, -1.86, 0.54), m_mint, bevel=0.01, rot=(-0.18, 0, -0.2))
    box("TrashBin", (0.38, 0.34, 0.68), (-1.45, -1.82, 0.50), m_wall, bevel=0.025)
    box("TrashLid", (0.40, 0.36, 0.10), (-1.45, -1.82, 0.86), m_sky, bevel=0.02)

    normalize_and_export("bldg_angel24_convenience.glb")


# ---------------------------------------------------------------------------
# 2. bldg_corner_dessert_cafe.glb - Street-Corner French/Japanese Dessert Cafe
# ---------------------------------------------------------------------------
def build_corner_dessert_cafe():
    clear_scene()
    m_pave = make_material("CafePave", 0xD8CFC4, roughness=0.90)
    m_cream = make_material("CafeStucco", 0xFAF0DC, roughness=0.84)
    m_brick = make_material("CafeTerracotta", 0xD48A6A, roughness=0.86)
    m_roof = make_material("CafeRoofSlate", 0x56687A, roughness=0.78)
    m_wood = make_material("CafeTimber", 0x8F5E3C, roughness=0.80)
    m_coral = make_material("AwningCoral", 0xEB7C75, roughness=0.86)
    m_white = make_material("AwningCream", 0xFFF9F0, roughness=0.86)
    m_glass = make_material("CafeWarmGlass", 0xFFEBC2, roughness=0.22, emission_strength=0.45)
    m_brass = make_material("CafeBrass", 0xDFB86B, roughness=0.36, metallic=0.65)
    m_leaf = make_material("CafeLeaf", 0x62A86C, roughness=0.82)
    m_flw1 = make_material("FlwPink", 0xF7A3BE, roughness=0.82)
    m_flw2 = make_material("FlwButter", 0xFBE086, roughness=0.82)
    m_chalk = make_material("ChalkBoard", 0x2C353C, roughness=0.85)

    # Crisp "CAFE" signboard texture
    w, h = 192, 64
    buf = make_canvas(w, h, (88, 56, 38, 255))
    fill_rect(buf, w, h, 6, 6, w - 6, h - 6, (250, 240, 220, 255))
    fill_rect(buf, w, h, 10, 10, w - 10, h - 10, (235, 124, 117, 255))
    draw_text(buf, w, h, "CAFE", 48, 18, 4, (255, 250, 240, 255))
    img_cafe = make_packed_image_from_buf("CornerCafeSignTex", w, h, buf)
    m_cafe_sign = make_textured_material("CornerCafeSignMat", img_cafe, roughness=0.55)

    # Corner stone terrace plinth (total height ~5.8m)
    box("TerraceBase", (6.00, 5.40, 0.18), (0.0, -0.30, 0.09), m_pave, bevel=0.04)

    # Ground floor (warm brick base + timber bay storefront)
    box("GroundBody", (4.80, 3.80, 2.55), (-0.20, 0.40, 1.45), m_brick, bevel=0.04)
    # Second floor (butter-cream stucco + corner pilasters)
    box("UpperBody", (4.86, 3.86, 2.25), (-0.20, 0.40, 3.75), m_cream, bevel=0.04)
    box("CorniceMid", (5.12, 4.10, 0.18), (-0.20, 0.40, 2.72), m_white, bevel=0.03)
    box("CorniceTop", (5.20, 4.16, 0.18), (-0.20, 0.40, 4.88), m_white, bevel=0.03)

    # Mansard-style cozy pitched slate roof + charming front dormer window
    gable_prism("MainRoof", 5.36, 4.30, 1.05, (-0.20, 0.40, 4.92), m_roof)
    box("DormerBody", (1.25, 0.90, 0.80), (-0.20, -1.10, 5.30), m_cream, bevel=0.025)
    gable_prism("DormerRoof", 1.45, 1.08, 0.42, (-0.20, -1.10, 5.68), m_roof)
    add_mullioned_window("DormerWin", (-0.20, -1.52, 5.28), 0.72, 0.56, m_wood, m_glass, m_white, cols=2, rows=1)

    # Arched wooden entrance door (front-left) + large cafe pastry bay window (front-right)
    dx = -1.45
    box("DoorFrame", (1.22, 0.18, 2.08), (dx, -1.48, 1.22), m_wood, bevel=0.02)
    cyl("DoorArch", 0.60, 0.60, 0.18, (dx, -1.48, 2.22), m_wood, seg=24, rot=(math.pi / 2, 0, 0))
    box("DoorGlass", (0.86, 0.06, 1.35), (dx, -1.53, 1.56), m_glass, bevel=0.008)
    sphere("DoorKnob", (0.045, 0.045, 0.045), (dx + 0.36, -1.60, 1.15), m_brass)
    add_mullioned_window("BayWinFront", (0.72, -1.48, 1.45), 2.10, 1.45, m_wood, m_glass, m_white, cols=3, rows=2)
    add_flower_box("BayFlowers", (0.72, -1.64, 0.62), 2.10, m_wood, m_leaf, [m_flw1, m_flw2])

    # Scalloped Coral & Cream Striped Awning across the storefront!
    add_striped_awning("CafeAwning", (-0.20, -1.96, 2.52), 4.70, 1.05, m_coral, m_white, stripes=11)
    # Cafe wooden sign above awning
    panel("CafeSignBoard", 1.85, 0.62, 0.08, (-0.20, -1.58, 3.04), m_cafe_sign)

    # Second floor windows with flower boxes & side bay window
    add_mullioned_window("UpWinL", (-1.35, -1.50, 3.92), 1.10, 1.18, m_wood, m_glass, m_white, cols=2, rows=2)
    add_mullioned_window("UpWinR", (0.95, -1.50, 3.92), 1.10, 1.18, m_wood, m_glass, m_white, cols=2, rows=2)
    add_flower_box("UpFlwL", (-1.35, -1.65, 3.24), 1.18, m_wood, m_leaf, [m_flw2, m_flw1])
    add_flower_box("UpFlwR", (0.95, -1.65, 3.24), 1.18, m_wood, m_leaf, [m_flw1, m_flw2])
    add_mullioned_window("SideWin1", (2.22, 0.35, 1.48), 1.45, 1.35, m_wood, m_glass, m_white, cols=2, rows=2, facing="+X")
    add_mullioned_window("SideWin2", (2.22, 0.35, 3.92), 1.25, 1.18, m_wood, m_glass, m_white, cols=2, rows=2, facing="+X")

    # Outdoor Patio Bistro Table + Striped Sun Parasol + 2 Chairs (front-right corner!)
    tx, ty = 1.92, -2.18
    cyl("PatioFoot", 0.24, 0.20, 0.05, (tx, ty, 0.205), m_wood)
    cyl("PatioLeg", 0.045, 0.045, 0.72, (tx, ty, 0.56), m_wood)
    cyl("PatioTop", 0.52, 0.52, 0.045, (tx, ty, 0.93), m_white, bevel_caps=0.01)
    cyl("ParasolPole", 0.028, 0.028, 1.65, (tx, ty, 1.75), m_wood)
    cyl("ParasolCone", 1.02, 0.06, 0.42, (tx, ty, 2.52), m_coral, seg=12)
    cyl("ParasolTrim", 1.03, 0.98, 0.08, (tx, ty, 2.30), m_white, seg=12)
    for cx_off in (-0.72, 0.72):
        cyl(f"BistroSeat_{cx_off:+.2f}", 0.22, 0.22, 0.04, (tx + cx_off, ty, 0.62), m_wood, bevel_caps=0.008)
        cyl(f"BistroLeg_{cx_off:+.2f}", 0.04, 0.16, 0.44, (tx + cx_off, ty, 0.40), m_brass)
        box(f"BistroBack_{cx_off:+.2f}", (0.04, 0.34, 0.42), (tx + cx_off + (0.20 if cx_off > 0 else -0.20), ty, 0.84), m_wood, bevel=0.01)

    # Hand-written Chalkboard Menu A-Stand near front-left entrance
    box("ChalkFront", (0.56, 0.04, 0.86), (-2.38, -2.20, 0.60), m_chalk, bevel=0.01, rot=(0.18, 0, 0.25))
    box("ChalkFrame", (0.62, 0.05, 0.92), (-2.38, -2.18, 0.60), m_wood, bevel=0.012, rot=(0.18, 0, 0.25))
    box("ChalkBack", (0.58, 0.04, 0.88), (-2.26, -1.96, 0.60), m_wood, bevel=0.012, rot=(-0.18, 0, 0.25))

    normalize_and_export("bldg_corner_dessert_cafe.glb")


# ---------------------------------------------------------------------------
# 3. bldg_academy_clubhouse.glb - Kivotos Modern Academy Classroom & Club Building
# ---------------------------------------------------------------------------
def build_academy_clubhouse():
    clear_scene()
    m_base = make_material("AcadPlaza", 0xDCE1E8, roughness=0.88)
    m_white = make_material("AcadWhite", 0xF5F8FC, roughness=0.78)
    m_sky = make_material("AcadSky", 0x56A5E8, roughness=0.65)
    m_navy = make_material("AcadNavy", 0x35537A, roughness=0.72)
    m_glass = make_material("AcadGlass", 0xB8E4FF, roughness=0.18, emission_strength=0.30)
    m_steel = make_material("AcadSteel", 0xB8C5D4, roughness=0.38, metallic=0.65)
    m_leaf = make_material("AcadHedge", 0x5EA870, roughness=0.84)

    # Crisp golden-rimmed Academy Clock Face texture!
    w, h = 128, 128
    buf = make_canvas(w, h, (250, 252, 255, 255))
    cx, cy = 64, 64
    for y in range(h):
        for x in range(w):
            d = math.hypot(x - cx, y - cy)
            idx = (y * w + x) * 4
            if 54 <= d <= 63:
                buf[idx : idx + 4] = bytes((53, 83, 122, 255))
            elif 48 <= d < 54:
                buf[idx : idx + 4] = bytes((228, 192, 108, 255))
    # Hour ticks + 10:10 clock hands
    for k in range(12):
        a = k * math.pi / 6.0
        tx = int(cx + 42 * math.cos(a))
        ty = int(cy + 42 * math.sin(a))
        fill_rect(buf, w, h, tx - 2, ty - 2, tx + 3, ty + 3, (53, 83, 122, 255))
    for t in range(32):
        # Minute hand (~2 o'clock)
        px = int(cx + t * 0.85)
        py = int(cy + t * 0.50)
        fill_rect(buf, w, h, px - 2, py - 2, px + 2, py + 2, (40, 58, 86, 255))
    for t in range(22):
        # Hour hand (~10 o'clock)
        px = int(cx - t * 0.80)
        py = int(cy + t * 0.55)
        fill_rect(buf, w, h, px - 2, py - 2, px + 3, py + 3, (40, 58, 86, 255))
    fill_rect(buf, w, h, cx - 4, cy - 4, cx + 4, cy + 4, (228, 192, 108, 255))
    img_clk = make_packed_image_from_buf("AcademyClockTex", w, h, buf)
    m_clk = make_textured_material("AcademyClockMat", img_clk, roughness=0.35)

    # Courtyard base plinth + entrance steps (two-story ~6.65m tall)
    box("CourtyardBase", (7.40, 4.80, 0.18), (0.0, -0.10, 0.09), m_base, bevel=0.04)
    box("Step1", (2.60, 0.65, 0.12), (0.0, -1.95, 0.24), m_base, bevel=0.02)
    box("Step2", (2.20, 0.42, 0.12), (0.0, -1.80, 0.36), m_white, bevel=0.02)

    # Clean white & sky-blue modern 2-story academic volume
    box("MainBuilding", (6.60, 3.40, 5.20), (0.0, 0.25, 2.78), m_white, bevel=0.04)
    box("LowerBand", (6.68, 3.46, 0.72), (0.0, 0.25, 0.54), m_navy, bevel=0.02)
    box("MidSkyStripe", (6.72, 3.50, 0.26), (0.0, 0.25, 2.92), m_sky, bevel=0.02)
    box("TopParapet", (6.80, 3.56, 0.32), (0.0, 0.25, 5.44), m_white, bevel=0.03)
    box("TopBlueTrim", (6.84, 3.60, 0.14), (0.0, 0.25, 5.60), m_sky, bevel=0.02)

    # Central protruding glass entrance bay + cantilevered entrance canopy
    box("CenterTower", (2.20, 0.45, 5.45), (0.0, -1.48, 2.90), m_white, bevel=0.03)
    box("EntryDoorFrame", (1.65, 0.16, 2.25), (0.0, -1.68, 1.48), m_navy, bevel=0.02)
    box("EntryGlassL", (0.72, 0.06, 2.08), (-0.38, -1.72, 1.46), m_glass, bevel=0.005)
    box("EntryGlassR", (0.72, 0.06, 2.08), (0.38, -1.72, 1.46), m_glass, bevel=0.005)
    box("CanopySlab", (2.40, 1.15, 0.14), (0.0, -2.18, 2.68), m_sky, bevel=0.02)
    cyl("CanopyPostL", 0.06, 0.06, 2.45, (-1.05, -2.62, 1.42), m_steel)
    cyl("CanopyPostR", 0.06, 0.06, 2.45, (1.05, -2.62, 1.42), m_steel)
    # 2nd-floor central tall stairwell window
    add_mullioned_window("CenterStairWin", (0.0, -1.68, 4.18), 1.45, 1.65, m_navy, m_glass, m_white, cols=3, rows=2)

    # Rhythmic bright classroom windows (left & right wings, both floors)
    for wx in (-2.25, 2.25):
        add_mullioned_window(f"ClassWin1_{wx:+.1f}", (wx, -1.44, 1.72), 1.68, 1.32, m_navy, m_glass, m_white, cols=3, rows=2)
        add_mullioned_window(f"ClassWin2_{wx:+.1f}", (wx, -1.44, 4.22), 1.68, 1.32, m_navy, m_glass, m_white, cols=3, rows=2)
        # Architectural vertical sun-shading louvers beside windows
        for lx in (-0.96, 0.96):
            box(f"Louver_{wx:+.1f}_{lx:+.1f}", (0.09, 0.18, 4.40), (wx + lx, -1.52, 3.05), m_sky, bevel=0.01)

    # Iconic Rooftop Clock Tower Pediment + Clock Face!
    box("ClockPediment", (1.90, 1.10, 1.18), (0.0, -1.15, 6.08), m_white, bevel=0.03)
    box("ClockCap", (2.06, 1.24, 0.14), (0.0, -1.15, 6.70), m_sky, bevel=0.025)
    panel("ClockFacePanel", 0.92, 0.92, 0.05, (0.0, -1.72, 6.08), m_clk)

    # Rooftop safety fence posts & top rail (classic anime school rooftop!)
    for i in range(13):
        rx = -3.15 + i * 0.525
        if abs(rx) > 1.05:
            cyl(f"RoofPostF_{i}", 0.022, 0.022, 0.72, (rx, -1.42, 5.95), m_steel)
        cyl(f"RoofPostB_{i}", 0.022, 0.022, 0.72, (rx, 1.88, 5.95), m_steel)
    box("RoofRailFL", (2.15, 0.035, 0.035), (-2.12, -1.42, 6.30), m_steel, bevel=0.005)
    box("RoofRailFR", (2.15, 0.035, 0.035), (2.12, -1.42, 6.30), m_steel, bevel=0.005)
    box("RoofRailB", (6.35, 0.035, 0.035), (0.0, 1.88, 6.30), m_steel, bevel=0.005)

    # Front courtyard low hedges flanking the steps
    for hx in (-2.45, 2.45):
        box(f"PlanterCurb_{hx:+.1f}", (1.85, 0.58, 0.26), (hx, -1.96, 0.30), m_white, bevel=0.02)
        box(f"Hedge_{hx:+.1f}", (1.68, 0.44, 0.42), (hx, -1.96, 0.58), m_leaf, bevel=0.14, seg=3)

    normalize_and_export("bldg_academy_clubhouse.glb")


# ---------------------------------------------------------------------------
# 4. bldg_suburban_villa.glb - Cozy Two-Story Residential House + Balcony & Mailbox
# ---------------------------------------------------------------------------
def build_suburban_villa():
    clear_scene()
    m_lawn = make_material("VillaLawn", 0x98CB82, roughness=0.90)
    m_stone = make_material("VillaStone", 0xD7D1C6, roughness=0.88)
    m_cream = make_material("VillaStucco", 0xFAF3E6, roughness=0.84)
    m_cedar = make_material("VillaCedar", 0xC89364, roughness=0.80)
    m_tile = make_material("VillaRoofTile", 0xC9674F, roughness=0.80)
    m_roof_trim = make_material("VillaTrimWhite", 0xFFFBF5, roughness=0.80)
    m_glass = make_material("VillaWarmWin", 0xFFE9B8, roughness=0.22, emission_strength=0.45)
    m_shutter = make_material("VillaShutterMint", 0x7EB7AC, roughness=0.82)
    m_mail = make_material("MailboxRed", 0xE25D5D, roughness=0.58)
    m_leaf = make_material("VillaBush", 0x5EA369, roughness=0.84)
    m_flw1 = make_material("VillaFlwPink", 0xF59BB6, roughness=0.82)
    m_flw2 = make_material("VillaFlwGold", 0xFBD974, roughness=0.82)

    # Subtle terracotta tile roof texture
    w, h = 64, 64
    buf = make_canvas(w, h, (201, 103, 79, 255))
    for y in range(0, h, 8):
        fill_rect(buf, w, h, 0, y, w, y + 2, (165, 76, 56, 255))
        for x in range((y // 8 % 2) * 8, w, 16):
            fill_rect(buf, w, h, x, y, x + 2, y + 8, (172, 82, 62, 255))
    img_tile = make_packed_image_from_buf("VillaRoofTileTex", w, h, buf)
    m_tile_tex = make_textured_material("VillaRoofTileMat", img_tile, roughness=0.78)

    # Garden lawn & stepping stone path base (~6.15m tall)
    box("GardenBase", (6.20, 5.40, 0.16), (0.0, -0.20, 0.08), m_lawn, bevel=0.04)
    box("HouseFoundation", (4.90, 4.00, 0.24), (0.0, 0.35, 0.26), m_stone, bevel=0.03)
    box("FrontStep", (1.60, 0.72, 0.16), (-1.15, -1.85, 0.22), m_stone, bevel=0.025)
    box("WalkStone1", (0.72, 0.42, 0.06), (-1.15, -2.42, 0.17), m_stone, bevel=0.015)

    # Main 2-story house body
    box("HouseBody", (4.76, 3.84, 4.20), (0.0, 0.35, 2.48), m_cream, bevel=0.04)
    # Warm cedar lower wainscoting band
    box("CedarBand", (4.82, 3.90, 0.95), (0.0, 0.35, 0.85), m_cedar, bevel=0.03)

    # Sloped terracotta gable roof with deep eaves + cozy brick chimney!
    gable_prism("MainRoof", 5.46, 4.56, 1.58, (0.0, 0.35, 4.52), m_tile_tex)
    box("RoofRidgeCap", (5.52, 0.22, 0.16), (0.0, 0.35, 6.08), m_roof_trim, bevel=0.03)
    box("Chimney", (0.62, 0.62, 1.45), (1.55, 1.15, 5.45), m_tile, bevel=0.03)
    box("ChimneyCap", (0.76, 0.76, 0.12), (1.55, 1.15, 6.20), m_stone, bevel=0.02)

    # Natural oak front door + pitched porch canopy (front-left)
    dx = -1.15
    box("PorchDoorFrame", (1.12, 0.16, 2.02), (dx, -1.56, 1.38), m_roof_trim, bevel=0.02)
    box("PorchDoor", (0.96, 0.10, 1.92), (dx, -1.58, 1.36), m_cedar, bevel=0.018)
    box("DoorWindow", (0.42, 0.12, 0.54), (dx, -1.59, 1.78), m_glass, bevel=0.008)
    gable_prism("PorchCanopy", 1.76, 0.95, 0.45, (dx, -2.02, 2.48), m_tile_tex)
    cyl("PorchPostL", 0.055, 0.055, 2.18, (dx - 0.72, -2.35, 1.38), m_roof_trim)
    cyl("PorchPostR", 0.055, 0.055, 2.18, (dx + 0.72, -2.35, 1.38), m_roof_trim)

    # Ground-floor living room window with mint shutters (front-right)
    add_mullioned_window("LivingWin", (1.10, -1.56, 1.54), 1.36, 1.14, m_roof_trim, m_glass, m_roof_trim, cols=2, rows=2)
    box("ShutterL", (0.30, 0.08, 1.22), (0.24, -1.60, 1.54), m_shutter, bevel=0.012)
    box("ShutterR", (0.30, 0.08, 1.22), (1.96, -1.60, 1.54), m_shutter, bevel=0.012)

    # Second-floor balcony with white timber railing & flower trough (front-right) + bedroom window (front-left)
    bx, by, bz = 1.10, -1.96, 2.74
    box("BalconyFloor", (2.10, 0.88, 0.14), (bx, by, bz), m_cedar, bevel=0.02)
    box("BalconyRailTop", (2.10, 0.08, 0.08), (bx, by - 0.40, bz + 0.74), m_roof_trim, bevel=0.015)
    box("BalconyRailL", (0.08, 0.86, 0.08), (bx - 1.01, by, bz + 0.74), m_roof_trim, bevel=0.015)
    box("BalconyRailR", (0.08, 0.86, 0.08), (bx + 1.01, by, bz + 0.74), m_roof_trim, bevel=0.015)
    for k in range(9):
        px = bx - 0.96 + k * 0.24
        box(f"BalPost_{k}", (0.055, 0.055, 0.72), (px, by - 0.40, bz + 0.38), m_roof_trim, bevel=0.008)
    add_flower_box("BalconyFlowers", (bx, by - 0.46, bz + 0.56), 1.52, m_cedar, m_leaf, [m_flw1, m_flw2])
    add_mullioned_window("BalconyDoor", (bx, -1.56, 3.55), 1.32, 1.48, m_roof_trim, m_glass, m_roof_trim, cols=2, rows=2)
    add_mullioned_window("UpBedWin", (-1.15, -1.56, 3.68), 1.12, 1.08, m_roof_trim, m_glass, m_roof_trim, cols=2, rows=2)
    add_mullioned_window("SideWin1", (2.38, 0.35, 1.54), 1.15, 1.05, m_roof_trim, m_glass, m_roof_trim, cols=2, rows=2, facing="+X")
    add_mullioned_window("SideWin2", (2.38, 0.35, 3.65), 1.15, 1.05, m_roof_trim, m_glass, m_roof_trim, cols=2, rows=2, facing="+X")

    # Cute standalone red mailbox + garden shrubs in front yard!
    cyl("MailPost", 0.045, 0.045, 0.92, (-2.38, -2.35, 0.62), m_cedar)
    box("MailBox", (0.34, 0.24, 0.24), (-2.38, -2.35, 1.15), m_mail, bevel=0.04)
    sphere("YardBush1", (0.42, 0.38, 0.34), (2.25, -2.05, 0.44), m_leaf)
    sphere("YardBush2", (0.30, 0.28, 0.26), (1.72, -2.18, 0.36), m_leaf)
    sphere("YardBush3", (0.34, 0.32, 0.28), (-2.42, -1.65, 0.38), m_leaf)

    normalize_and_export("bldg_suburban_villa.glb")


# ---------------------------------------------------------------------------
# 5. bldg_bakery_bookshop.glb - Shopping Street Bakery & Bookshop Twin Facade
# ---------------------------------------------------------------------------
def build_bakery_bookshop():
    clear_scene()
    m_pave = make_material("ShopPave", 0xD6D3CE, roughness=0.88)
    m_cream = make_material("ShopPlaster", 0xF7EFE1, roughness=0.84)
    m_sage = make_material("ShopSage", 0x6F9E84, roughness=0.80)
    m_wood = make_material("ShopOak", 0x9B6A42, roughness=0.80)
    m_roof = make_material("ShopRoofTeal", 0x4A6B6E, roughness=0.78)
    m_white = make_material("ShopCream", 0xFFF9EE, roughness=0.84)
    m_glass = make_material("ShopWarmGlass", 0xFFEBC0, roughness=0.18, alpha=0.42)
    m_int = make_material("ShopInterior", 0xFFF3D4, roughness=0.85, emission_strength=0.42)
    m_bread = make_material("BreadGolden", 0xD9964B, roughness=0.82)
    m_book1 = make_material("BkBlue", 0x5B9BD5, roughness=0.82)
    m_book2 = make_material("BkRose", 0xE57A8C, roughness=0.82)
    m_book3 = make_material("BkMint", 0x6EC4A4, roughness=0.82)
    m_brass = make_material("LampGold", 0xE2BA64, roughness=0.35, metallic=0.65)
    m_glow = make_material("LanternGlow", 0xFFF0BE, roughness=0.30, emission_strength=0.95)
    m_ac = make_material("ShopAC", 0xE3E7EC, roughness=0.75)
    m_dark = make_material("ShopDark", 0x323A44, roughness=0.55)
    m_leaf = make_material("ShopLeaf", 0x5FA46A, roughness=0.82)
    m_flw = make_material("ShopFlower", 0xF6B36B, roughness=0.82)

    # Crisp "BOOKS & BAKERY" wooden fascia sign texture
    w, h = 256, 64
    buf = make_canvas(w, h, (132, 86, 52, 255))
    fill_rect(buf, w, h, 6, 6, w - 6, h - 6, (111, 158, 132, 255))
    draw_text(buf, w, h, "BOOKS &", 16, 36, 3, (255, 249, 238, 255))
    draw_text(buf, w, h, "BAKERY", 112, 10, 3, (255, 238, 185, 255))
    img_shop = make_packed_image_from_buf("BakeryBookshopSignTex", w, h, buf)
    m_shop_sign = make_textured_material("BakeryBookshopSignMat", img_shop, roughness=0.62)

    # Sidewalk plinth + 2-story Japanese/European shopping street building (~5.8m tall)
    box("Sidewalk", (5.80, 4.80, 0.16), (0.0, -0.20, 0.08), m_pave, bevel=0.04)
    box("GroundBody", (5.10, 3.60, 2.55), (0.0, 0.35, 1.44), m_wood, bevel=0.03)
    box("UpperBody", (5.14, 3.64, 2.15), (0.0, 0.35, 3.75), m_cream, bevel=0.04)
    box("DividerCornice", (5.32, 3.84, 0.16), (0.0, 0.35, 2.72), m_sage, bevel=0.025)
    gable_prism("RoofMain", 5.56, 4.10, 1.05, (0.0, 0.35, 4.80), m_roof)

    # Ground floor recessed display bays (Left: Bookshop window with colorful books; Right: Bakery with loaves!)
    box("IntGlowL", (1.65, 0.40, 1.45), (-1.45, -1.25, 1.38), m_int, bevel=0.01)
    box("IntGlowR", (1.65, 0.40, 1.45), (1.45, -1.25, 1.38), m_int, bevel=0.01)
    # Visible colorful books inside left display window
    for i in range(7):
        bm = [m_book1, m_book2, m_book3][i % 3]
        box(f"WinBook_{i}", (0.14, 0.18, 0.36 + (i % 2) * 0.08), (-2.05 + i * 0.20, -1.35, 0.98), bm, bevel=0.01)
    # Visible warm artisan bread loaves inside right display window
    for i in range(4):
        sphere(f"BreadLoaf_{i}", (0.17, 0.11, 0.09), (0.85 + i * 0.38, -1.34, 0.94), m_bread)
        sphere(f"BreadTop_{i}", (0.14, 0.10, 0.08), (0.85 + i * 0.38, -1.34, 1.24), m_bread)
    box("WinGlassL", (1.66, 0.04, 1.48), (-1.45, -1.46, 1.40), m_glass, bevel=0.005)
    box("WinGlassR", (1.66, 0.04, 1.48), (1.45, -1.46, 1.40), m_glass, bevel=0.005)
    # Center timber shop door
    box("ShopDoor", (0.96, 0.12, 2.02), (0.0, -1.46, 1.18), m_sage, bevel=0.02)
    box("ShopDoorGlass", (0.66, 0.14, 0.96), (0.0, -1.47, 1.56), m_glass, bevel=0.008)

    # Sage & Cream Striped Awning + Shop Signboard (cleanly centered between awning & upper flower boxes)
    add_striped_awning("ShopAwning", (0.0, -1.88, 2.48), 5.00, 0.92, m_sage, m_white, stripes=11)
    panel("ShopSignPanel", 2.45, 0.48, 0.08, (0.0, -1.56, 2.94), m_shop_sign)

    # Hanging side bracket signboard + glowing vintage wall lantern
    box("SignBracket", (0.72, 0.05, 0.05), (2.82, -1.25, 2.55), m_dark, bevel=0.008)
    box("HangSign", (0.58, 0.07, 0.44), (2.85, -1.25, 2.24), m_wood, bevel=0.015)
    sphere("WallLantern", (0.11, 0.11, 0.14), (-0.72, -1.62, 2.15), m_glow)
    cyl("LanternCap", 0.14, 0.04, 0.10, (-0.72, -1.62, 2.28), m_brass)

    # Second floor bay windows + flower boxes + outdoor side AC unit
    add_mullioned_window("UpBayL", (-1.45, -1.46, 4.10), 1.24, 1.02, m_wood, m_glass, m_white, cols=2, rows=2)
    add_mullioned_window("UpBayR", (1.45, -1.46, 4.10), 1.24, 1.02, m_wood, m_glass, m_white, cols=2, rows=2)
    add_flower_box("UpBoxL", (-1.45, -1.62, 3.48), 1.26, m_wood, m_leaf, [m_flw, m_book2])
    add_flower_box("UpBoxR", (1.45, -1.62, 3.48), 1.26, m_wood, m_leaf, [m_flw, m_book2])
    add_ac_unit("SideAC", (2.72, 0.55, 0.20), m_ac, m_dark, rot_z=math.pi / 2)

    normalize_and_export("bldg_bakery_bookshop.glb")


# ---------------------------------------------------------------------------
# 6. bldg_park_gazebo_plaza.glb - Town Mini Park Gazebo, Benches & Blossom Trees
# ---------------------------------------------------------------------------
def build_park_gazebo_plaza():
    clear_scene()
    m_grass = make_material("ParkGrass", 0x8BC47A, roughness=0.90)
    m_stone = make_material("ParkStone", 0xDDD6CA, roughness=0.88)
    m_cream = make_material("GazeboCream", 0xFAF4E8, roughness=0.80)
    m_copper = make_material("GazeboCopper", 0x5CA99C, roughness=0.52, metallic=0.28)
    m_gold = make_material("GazeboFinial", 0xE5C16A, roughness=0.32, metallic=0.72)
    m_wood = make_material("BenchWood", 0xB88252, roughness=0.82)
    m_iron = make_material("ParkIron", 0x35404D, roughness=0.48, metallic=0.55)
    m_glow = make_material("LampGlobe", 0xFFF2C6, roughness=0.25, emission_strength=0.95)
    m_trunk = make_material("TreeTrunk", 0x7A543B, roughness=0.88)
    m_sakura = make_material("SakuraPink", 0xF7B8CC, roughness=0.86)
    m_sakura_lt = make_material("SakuraLight", 0xFCE0EA, roughness=0.86)
    m_bush = make_material("ParkBush", 0x5EA868, roughness=0.85)

    # Cobblestone pattern texture for the central circular plaza
    w, h = 96, 96
    buf = make_canvas(w, h, (218, 211, 198, 255))
    for y in range(h):
        for x in range(w):
            dx, dy = x - w * 0.5, y - h * 0.5
            r = math.hypot(dx, dy)
            ang = math.atan2(dy, dx)
            if int(r) % 12 < 2 or abs(math.sin(ang * 12)) < 0.07:
                idx = (y * w + x) * 4
                buf[idx : idx + 4] = bytes((184, 176, 164, 255))
    img_cobble = make_packed_image_from_buf("ParkCobbleTex", w, h, buf)
    m_cobble = make_textured_material("ParkCobbleMat", img_cobble, roughness=0.86)

    # Park green base lawn + circular cobblestone plaza (~3.7m tall)
    box("ParkBase", (6.20, 5.40, 0.16), (0.0, 0.0, 0.08), m_grass, bevel=0.05)
    cyl("CobblePlaza", 2.35, 2.35, 0.06, (0.0, 0.05, 0.19), m_cobble, seg=32, bevel_caps=0.015)

    # Octagonal Cream & Verdigris-Copper Roofed Gazebo (center-back)
    gx, gy = -0.35, 0.35
    cyl("GazeboStep1", 1.52, 1.52, 0.14, (gx, gy, 0.25), m_stone, seg=8, bevel_caps=0.02)
    cyl("GazeboStep2", 1.38, 1.38, 0.14, (gx, gy, 0.39), m_cream, seg=8, bevel_caps=0.02)
    # 8 turned columns + decorative railings (leave front -Y bay open as entrance!)
    col_r = 1.22
    for k in range(8):
        ang = (k + 0.5) * (math.pi / 4.0)
        px = gx + col_r * math.cos(ang)
        py = gy + col_r * math.sin(ang)
        cyl(f"GazCol_{k}", 0.065, 0.055, 2.02, (px, py, 1.46), m_cream, seg=16, bevel_caps=0.01)
        cyl(f"GazCap_{k}", 0.095, 0.095, 0.08, (px, py, 2.48), m_cream, seg=16)
        # Connect rail to next column unless it's the front entrance opening
        ang_next = (k + 1.5) * (math.pi / 4.0)
        mid_ang = 0.5 * (ang + ang_next)
        if not (-2.0 < mid_ang < -1.1 or 4.3 < mid_ang < 5.2):  # keep -Y entry open
            mx = gx + col_r * math.cos(mid_ang)
            my = gy + col_r * math.sin(mid_ang)
            box(f"GazRailT_{k}", (0.92, 0.06, 0.07), (mx, my, 1.15), m_cream, bevel=0.012, rot=(0, 0, mid_ang + math.pi / 2))
            box(f"GazRailB_{k}", (0.92, 0.05, 0.06), (mx, my, 0.62), m_cream, bevel=0.01, rot=(0, 0, mid_ang + math.pi / 2))
            for b in (-0.28, 0.0, 0.28):
                bx = mx + b * (-math.sin(mid_ang))
                by = my + b * math.cos(mid_ang)
                cyl(f"GazBal_{k}_{b:+.2f}", 0.025, 0.025, 0.50, (bx, by, 0.88), m_cream, seg=10)

    # Octagonal cupola roof + golden finial
    cyl("GazeboFascia", 1.42, 1.42, 0.16, (gx, gy, 2.54), m_cream, seg=8, bevel_caps=0.02)
    cyl("GazeboRoofLower", 1.66, 0.58, 0.72, (gx, gy, 2.94), m_copper, seg=8)
    cyl("GazeboRoofUpper", 0.58, 0.06, 0.36, (gx, gy, 3.44), m_copper, seg=8)
    sphere("GazeboFinial", (0.09, 0.09, 0.13), (gx, gy, 3.68), m_gold)

    # Two Slatted Wooden Park Benches around the plaza
    for idx, (bx, by, rotz) in enumerate(((1.65, -1.10, -0.55), (-1.95, -1.35, 0.50))):
        box(f"BenchSeat_{idx}", (1.18, 0.42, 0.06), (bx, by, 0.56), m_wood, bevel=0.015, rot=(0, 0, rotz))
        box(f"BenchBack_{idx}", (1.18, 0.06, 0.36), (bx - 0.18 * math.sin(rotz), by + 0.18 * math.cos(rotz), 0.82), m_wood, bevel=0.015, rot=(-0.18, 0, rotz))
        for lx in (-0.46, 0.46):
            px = bx + lx * math.cos(rotz)
            py = by + lx * math.sin(rotz)
            box(f"BenchLeg_{idx}_{lx:+.2f}", (0.06, 0.38, 0.38), (px, py, 0.36), m_iron, bevel=0.01, rot=(0, 0, rotz))

    # Vintage Iron Streetlamp with Warm Glowing Globe
    lx, ly = 1.98, 0.45
    cyl("LampBase", 0.16, 0.11, 0.35, (lx, ly, 0.34), m_iron, bevel_caps=0.015)
    cyl("LampPole", 0.055, 0.038, 2.35, (lx, ly, 1.65), m_iron)
    sphere("LampGlobe", (0.20, 0.20, 0.22), (lx, ly, 2.96), m_glow)
    cyl("LampHat", 0.24, 0.04, 0.14, (lx, ly, 3.16), m_iron)

    # Lush Sculpted Cherry Blossom (Sakura) Tree on right & ornamental shrubs on left!
    tx, ty = 2.02, 1.55
    cyl("SakuraTrunk", 0.18, 0.11, 1.55, (tx, ty, 0.92), m_trunk)
    sphere("SakuraCanopy1", (0.95, 0.88, 0.72), (tx, ty, 2.25), m_sakura)
    sphere("SakuraCanopy2", (0.68, 0.65, 0.56), (tx - 0.55, ty - 0.25, 2.02), m_sakura_lt)
    sphere("SakuraCanopy3", (0.62, 0.58, 0.52), (tx + 0.48, ty + 0.20, 2.52), m_sakura_lt)
    sphere("SakuraCanopy4", (0.55, 0.52, 0.48), (tx - 0.10, ty + 0.45, 2.65), m_sakura)

    # Left garden corner shrubs
    sphere("ParkShrub1", (0.52, 0.48, 0.42), (-2.35, 1.75, 0.48), m_bush)
    sphere("ParkShrub2", (0.38, 0.36, 0.34), (-2.10, 1.15, 0.40), m_bush)
    sphere("ParkShrub3", (0.36, 0.34, 0.30), (-2.42, -0.35, 0.38), m_bush)

    normalize_and_export("bldg_park_gazebo_plaza.glb")


def main():
    build_angel24_convenience()
    build_corner_dessert_cafe()
    build_academy_clubhouse()
    build_suburban_villa()
    build_bakery_bookshop()
    build_park_gazebo_plaza()
    print("=== All 6 bespoke Kivotos town building GLBs generated ===")


if __name__ == "__main__":
    main()

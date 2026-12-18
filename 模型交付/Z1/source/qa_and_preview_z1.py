"""Independent QA Verifier & Studio Preview Renderer for Group Z1 (M1).

Usage:
  1. Pure-Python QA audit (bounds, 4-way rotation, entrance clearance, tris, materials, SHA-256):
     python3 qa_and_preview_z1.py --qa
  2. Render all required previews & 96px thumbnails in Blender EEVEE:
     blender --background --factory-startup --python qa_and_preview_z1.py -- --render-all
"""

import hashlib
import json
import math
import os
import struct
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
Z1_DIR = os.path.join(ROOT, "模型交付", "Z1")
PREVIEW_DIR = os.path.join(Z1_DIR, "preview")

SPECS = {
    "bakery.glb": {
        "limit": (3.84, 4.10, 3.34),
        "lot_m": (4.00, 3.50),
        "door_z": 0.94,
        "tris_range": (1000, 8000),
    },
    "flower_shop.glb": {
        "limit": (3.34, 3.60, 3.34),
        "lot_m": (3.50, 3.50),
        "door_z": 0.68,
        "tris_range": (1000, 8000),
    },
}


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_glb(path):
    data = open(path, "rb").read()
    magic, ver, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or ver != 2 or length != len(data):
        raise ValueError(f"Invalid GLB 2.0 container: {path}")
    jlen, jtype = struct.unpack_from("<II", data, 12)
    if jtype != 0x4E4F534A:
        raise ValueError(f"Missing JSON chunk: {path}")
    doc = json.loads(data[20 : 20 + jlen].decode("utf-8"))
    bin_off = 20 + jlen
    blen, btype = struct.unpack_from("<II", data, bin_off)
    buf = data[bin_off + 8 : bin_off + 8 + blen]
    return doc, buf, len(data)


def read_vec3(doc, buf, acc_idx):
    acc = doc["accessors"][acc_idx]
    bv = doc["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride", 12) or 12
    return [struct.unpack_from("<fff", buf, base + i * stride) for i in range(acc["count"])]


def inspect_asset(path):
    doc, buf, fsize = parse_glb(path)
    nodes = doc.get("nodes", [])
    mats = [m.get("name", "") for m in doc.get("materials", [])]
    ext_uris = []
    for sec in ("buffers", "images"):
        for item in doc.get(sec, []):
            uri = item.get("uri")
            if uri and not str(uri).startswith("data:"):
                ext_uris.append(uri)

    root_ok = (
        len(nodes) == 1
        and "translation" not in nodes[0]
        and "rotation" not in nodes[0]
        and "scale" not in nodes[0]
        and "matrix" not in nodes[0]
    )
    has_forbidden = bool(
        doc.get("animations")
        or doc.get("cameras")
        or "KHR_lights_punctual" in doc.get("extensionsUsed", [])
    )

    tris = 0
    all_pts = []
    prim_summary = []
    missing_pigment_color = False
    missing_normals = False
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            mi = prim.get("material", 0)
            mname = mats[mi] if mi < len(mats) else ""
            if mname == "Pigment" and "COLOR_0" not in attrs:
                missing_pigment_color = True
            if "NORMAL" not in attrs:
                missing_normals = True
            idx_acc = prim.get("indices")
            ptris = (
                doc["accessors"][idx_acc]["count"] // 3
                if idx_acc is not None
                else doc["accessors"][attrs["POSITION"]]["count"] // 3
            )
            tris += ptris
            pts = read_vec3(doc, buf, attrs["POSITION"])
            all_pts.extend(pts)
            prim_summary.append((mname, ptris, sorted(attrs.keys())))

    xs = [p[0] for p in all_pts]
    ys = [p[1] for p in all_pts]
    zs = [p[2] for p in all_pts]
    bounds = (min(xs), min(ys), min(zs), max(xs), max(ys), max(zs))
    dims = (bounds[3] - bounds[0], bounds[4] - bounds[1], bounds[5] - bounds[2])
    return {
        "file": os.path.basename(path),
        "size_bytes": fsize,
        "sha256": sha256_file(path),
        "tris": tris,
        "mats": mats,
        "prim_summary": prim_summary,
        "bounds": bounds,
        "dims": dims,
        "pts": all_pts,
        "root_ok": root_ok,
        "ext_uris": ext_uris,
        "has_forbidden": has_forbidden,
        "missing_pigment_color": missing_pigment_color,
        "missing_normals": missing_normals,
        "images_count": len(doc.get("images", [])),
    }


def run_qa():
    failures = []
    print("=== Starhaven Z1 (M1) Independent GLB QA ===")
    for fname, spec in SPECS.items():
        path = os.path.join(Z1_DIR, fname)
        if not os.path.exists(path):
            failures.append(f"MISSING: {fname}")
            continue
        info = inspect_asset(path)
        b = info["bounds"]
        d = info["dims"]
        lim = spec["limit"]
        lot_w, lot_d = spec["lot_m"]

        print(f"\n[{fname}] ({info['size_bytes']:,} bytes, sha256={info['sha256'][:16]}...)")
        print(f"  min=({b[0]:+.4f}, {b[1]:+.4f}, {b[2]:+.4f})  max=({b[3]:+.4f}, {b[4]:+.4f}, {b[5]:+.4f})")
        print(f"  dims=({d[0]:.4f} x {d[1]:.4f} x {d[2]:.4f}) m  limit=({lim[0]:.2f} x {lim[1]:.2f} x {lim[2]:.2f}) m")
        print(f"  fill=({d[0]/lim[0]*100:.1f}%, {d[1]/lim[1]*100:.1f}%, {d[2]/lim[2]*100:.1f}%)  tris={info['tris']}")
        print(f"  materials={info['mats']}  images={info['images_count']}")
        for mn, pt, at in info["prim_summary"]:
            print(f"    prim {mn:15s} tris={pt:5d} attrs={at}")

        if not info["root_ok"]:
            failures.append(f"{fname}: non-identity root transform")
        if info["ext_uris"]:
            failures.append(f"{fname}: external URIs {info['ext_uris']}")
        if info["has_forbidden"]:
            failures.append(f"{fname}: contains forbidden camera/animation/light")
        if info["missing_pigment_color"]:
            failures.append(f"{fname}: Pigment missing COLOR_0")
        if info["missing_normals"]:
            failures.append(f"{fname}: primitive missing NORMAL")
        if abs(b[1]) > 0.010:
            failures.append(f"{fname}: minY={b[1]:.4f} outside +-0.01 m")
        if d[0] > lim[0] + 0.001 or d[1] > lim[1] + 0.001 or d[2] > lim[2] + 0.001:
            failures.append(f"{fname}: dims {d} exceed limit {lim}")
        if max(abs(b[0]), abs(b[3])) > lim[0] * 0.5 + 0.005:
            failures.append(f"{fname}: X bounds ({b[0]:.3f}, {b[3]:.3f}) exceed centered half-width {lim[0]*0.5:.3f}")
        if max(abs(b[2]), abs(b[5])) > lim[2] * 0.5 + 0.005:
            failures.append(f"{fname}: Z bounds ({b[2]:.3f}, {b[5]:.3f}) exceed centered half-depth {lim[2]*0.5:.3f}")

        # 4-way rotation check against 0.5m grid lot
        for turn in range(4):
            half_lx = (lot_d if turn % 2 else lot_w) * 0.5
            half_lz = (lot_w if turn % 2 else lot_d) * 0.5
            rx_max = max(abs(b[2]), abs(b[5])) if turn % 2 else max(abs(b[0]), abs(b[3]))
            rz_max = max(abs(b[0]), abs(b[3])) if turn % 2 else max(abs(b[2]), abs(b[5]))
            if rx_max > half_lx or rz_max > half_lz:
                failures.append(f"{fname}: turn={turn} overhangs lot ({rx_max:.3f}>{half_lx:.3f} or {rz_max:.3f}>{half_lz:.3f})")

        # Triangle budget check
        lo_t, hi_t = spec["tris_range"]
        if not (lo_t <= info["tris"] <= hi_t):
            failures.append(f"{fname}: tris={info['tris']} outside recommended [{lo_t}, {hi_t}]")

        # Required night-lighting & core materials
        for req_m in ("Pigment", "TownGlass", "Lantern", "StarBrass"):
            if req_m not in info["mats"]:
                failures.append(f"{fname}: missing material {req_m}")

        # Front +Z center 1.0m zero-step walk-in passage check (X in [-0.46, +0.46], Y in [0.03, 1.48], Z > door_z + 0.14)
        # Note: allow small hanging bell at Y >= 1.50 and flush ground apron Y <= 0.025
        door_z = spec["door_z"]
        intrusions = [
            p for p in info["pts"]
            if abs(p[0]) < 0.46 and 0.030 < p[1] < 1.48 and p[2] > door_z + 0.12
        ]
        print(f"  entrance_passage_intrusions (|X|<0.46, 0.03<Y<1.48, Z>{door_z+0.12:.2f}): {len(intrusions)}")
        if intrusions:
            failures.append(f"{fname}: {len(intrusions)} vertices intrude into front 1m walk-in passage (sample: {intrusions[0]})")

    if failures:
        print("\n[QA FAILURES]")
        for f in failures:
            print("  -", f)
        sys.exit(1)
    print("\n[ALL Z1 QA CHECKS PASSED]")


# ---------------------------------------------------------------------------
# Blender EEVEE Preview & 96px Thumbnail Renderer
# ---------------------------------------------------------------------------

def _setup_world(dusk=False, transparent=False):
    import bpy
    s = bpy.context.scene
    s.render.engine = "BLENDER_EEVEE"
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    s.render.film_transparent = transparent
    if hasattr(s, "eevee"):
        s.eevee.taa_render_samples = 24
    if s.world is None:
        s.world = bpy.data.worlds.new("Z1World")
    w = s.world
    if w.node_tree is None:
        w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if dusk:
        bg.inputs["Color"].default_value = (0.12, 0.17, 0.30, 1.0)
        bg.inputs["Strength"].default_value = 0.65
    else:
        bg.inputs["Color"].default_value = (0.80, 0.88, 0.94, 1.0)
        bg.inputs["Strength"].default_value = 0.92


def _add_lights(dusk=False):
    import bpy
    from mathutils import Euler
    ld = bpy.data.lights.new("KeySun", type="SUN")
    ld.energy = 1.0 if dusk else 2.9
    ld.color = (1.0, 0.72, 0.52) if dusk else (1.0, 0.96, 0.88)
    lo = bpy.data.objects.new("KeySun", ld)
    bpy.context.collection.objects.link(lo)
    lo.rotation_euler = Euler((math.radians(46), math.radians(14), math.radians(-34)), "XYZ")

    fd = bpy.data.lights.new("FillSun", type="SUN")
    fd.energy = 0.48 if dusk else 0.92
    fd.color = (0.52, 0.68, 1.0) if dusk else (0.78, 0.90, 1.0)
    fo = bpy.data.objects.new("FillSun", fd)
    bpy.context.collection.objects.link(fo)
    fo.rotation_euler = Euler((math.radians(52), math.radians(-12), math.radians(142)), "XYZ")

    bd = bpy.data.lights.new("RimSun", type="SUN")
    bd.energy = 0.35 if dusk else 0.55
    bd.color = (0.85, 0.82, 1.0) if dusk else (1.0, 0.95, 0.90)
    bo = bpy.data.objects.new("RimSun", bd)
    bpy.context.collection.objects.link(bo)
    bo.rotation_euler = Euler((math.radians(32), math.radians(0), math.radians(165)), "XYZ")


def _add_ground_plane(size=24.0, dusk=False):
    import bpy
    import bmesh
    gm = bpy.data.meshes.new("Ground")
    go = bpy.data.objects.new("Ground", gm)
    bpy.context.collection.objects.link(go)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=size)
    for v in bm.verts:
        v.co.z = -0.004
    bm.to_mesh(gm)
    bm.free()
    mat = bpy.data.materials.new("GroundMat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.20, 0.27, 0.22, 1.0) if dusk else (0.56, 0.69, 0.45, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.96
    gm.materials.append(mat)


def _import_glb(path, loc_g=(0, 0, 0), rot_g=(0, 0, 0), scale=1.0, dusk=False):
    import bpy
    from mathutils import Vector, Euler
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    added = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in added if o.parent is None]
    rx, ry, rz = rot_g
    eul = Euler((rx, -rz, ry), "XYZ")
    loc = Vector((loc_g[0], -loc_g[2], loc_g[1]))
    for r in roots:
        r.location = loc
        r.rotation_euler = eul
        r.scale = (scale, scale, scale)
    if dusk:
        for o in added:
            if o.type != "MESH":
                continue
            for slot in o.material_slots:
                m = slot.material
                if not m or not m.node_tree:
                    continue
                bsdf = m.node_tree.nodes.get("Principled BSDF")
                if not bsdf:
                    continue
                if m.name.startswith("TownGlass"):
                    bsdf.inputs["Emission Color"].default_value = (1.0, 0.68, 0.29, 1.0)
                    bsdf.inputs["Emission Strength"].default_value = 1.65
                elif m.name.startswith("Lantern"):
                    bsdf.inputs["Emission Color"].default_value = (1.0, 0.74, 0.38, 1.0)
                    bsdf.inputs["Emission Strength"].default_value = 3.60
    return added


def _bounds_b(objs):
    import bpy
    from mathutils import Vector
    bpy.context.view_layer.update()
    xs, ys, zs = [], [], []
    for o in objs:
        if o.type != "MESH":
            continue
        mw = o.matrix_world
        for v in o.data.vertices:
            w = mw @ v.co
            xs.append(w.x)
            ys.append(w.y)
            zs.append(w.z)
    center = Vector(((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, (min(zs) + max(zs)) * 0.5))
    span = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    return center, span


def _render_panel_strip(out_png, center_b, views, panel_w=640, panel_h=640):
    import bpy
    import numpy as np
    s = bpy.context.scene
    s.render.resolution_x = panel_w
    s.render.resolution_y = panel_h

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.clip_start = 0.1
    cam_d.clip_end = 200.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    s.camera = cam_o

    tmp_dir = "/tmp/z1_preview_tmp"
    os.makedirs(tmp_dir, exist_ok=True)
    pid = os.getpid()
    n = len(views)
    strip = np.zeros((panel_h, panel_w * n, 4), dtype=np.float32)

    for idx, (direction, ortho_s) in enumerate(views):
        cam_o.location = center_b + direction.normalized() * 32.0
        cam_o.rotation_euler = (center_b - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        cam_d.ortho_scale = ortho_s
        tmp_png = os.path.join(tmp_dir, f"z1_{pid}_{idx}.png")
        s.render.filepath = tmp_png
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp_png)
        px = np.array(img.pixels[:], dtype=np.float32).reshape((panel_h, panel_w, 4))
        strip[:, idx * panel_w : (idx + 1) * panel_w, :] = px
        bpy.data.images.remove(img)
        os.remove(tmp_png)

    for k in range(1, n):
        strip[:, k * panel_w - 1 : k * panel_w + 1, :] = (0.16, 0.18, 0.22, 1.0)

    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    out = bpy.data.images.new("Strip", width=panel_w * n, height=panel_h, alpha=False)
    out.pixels.foreach_set(strip.ravel())
    out.filepath_raw = out_png
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    print(f"[PREVIEW] Saved {out_png}")


def render_single_views(glb_name, out_name):
    """3-panel strip: Front (+Z), ~45 deg Oblique Overhead, Back (-Z)."""
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=False, transparent=False)
    _add_lights(dusk=False)
    _add_ground_plane(size=18.0, dusk=False)
    added = _import_glb(os.path.join(Z1_DIR, glb_name))
    center_b, span = _bounds_b(added)
    # Godot directions mapped to Blender (x, -z, y):
    # Front (+Z): Godot (0, 0.16, 1) -> Blender (0, -1, 0.16)
    # 45 deg overhead: Godot (-0.42, 0.90, 0.85) -> ~45 deg elevation -> Blender (-0.42, -0.85, 0.90)
    # Back (-Z): Godot (0, 0.18, -1) -> Blender (0, 1, 0.18)
    views = [
        (Vector((0.0, -1.0, 0.14)), span * 1.26),
        (Vector((-0.42, -0.85, 0.95)), span * 1.38),
        (Vector((0.0, 1.0, 0.16)), span * 1.26),
    ]
    _render_panel_strip(os.path.join(PREVIEW_DIR, out_name), center_b, views, 640, 640)


def render_dusk_preview():
    """Side-by-side dusk/night check proving Lantern & TownGlass glow cleanly without embedded lights."""
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=True, transparent=False)
    _add_lights(dusk=True)
    _add_ground_plane(size=24.0, dusk=True)
    _import_glb(os.path.join(Z1_DIR, "bakery.glb"), (-2.25, 0, 0), dusk=True)
    _import_glb(os.path.join(Z1_DIR, "flower_shop.glb"), (2.15, 0, 0), dusk=True)

    s = bpy.context.scene
    s.render.resolution_x = 1280
    s.render.resolution_y = 640
    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 9.4
    cam_d.clip_end = 200.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    s.camera = cam_o
    center_b = Vector((-0.05, 0.0, 1.75))
    cam_o.location = center_b + Vector((-0.24, -0.86, 0.48)).normalized() * 34.0
    cam_o.rotation_euler = (center_b - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    out_png = os.path.join(PREVIEW_DIR, "z1_dusk_glow.png")
    s.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"[PREVIEW] Saved {out_png}")


def render_scale_lineup():
    """Side-by-side scale comparison: commons_park (0.616), bookshop (0.64), bakery (1.0), flower_shop (1.0)."""
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=False, transparent=False)
    _add_lights(dusk=False)
    _add_ground_plane(size=36.0, dusk=False)

    lineup = [
        (os.path.join(ROOT, "assets/library/buildings/bldg_park_gazebo_plaza.glb"), 0.616, -6.6),
        (os.path.join(ROOT, "assets/library/buildings/bldg_bakery_bookshop.glb"), 0.64, -2.2),
        (os.path.join(Z1_DIR, "bakery.glb"), 1.0, 2.2),
        (os.path.join(Z1_DIR, "flower_shop.glb"), 1.0, 6.2),
    ]
    for path, sc, xpos in lineup:
        _import_glb(path, (xpos, 0.0, 0.0), scale=sc)

    s = bpy.context.scene
    s.render.resolution_x = 1600
    s.render.resolution_y = 640
    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 18.2
    cam_d.clip_end = 200.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    s.camera = cam_o
    center_b = Vector((-0.2, 0.0, 1.75))

    for suffix, dvec, oscale in [
        ("z1_scale_lineup_front.png", Vector((0.0, -1.0, 0.11)), 17.6),
        ("z1_scale_lineup_iso45.png", Vector((-0.26, -0.74, 0.72)), 18.8),
    ]:
        cam_o.location = center_b + dvec.normalized() * 40.0
        cam_o.rotation_euler = (center_b - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        cam_d.ortho_scale = oscale
        out_png = os.path.join(PREVIEW_DIR, suffix)
        s.render.filepath = out_png
        bpy.ops.render.render(write_still=True)
        print(f"[PREVIEW] Saved {out_png}")


def render_thumbnail_96(glb_name, out_name):
    """Renders exact 96x96 px transparent RGBA thumbnail using Miniatures.gd's exact camera direction (-0.39, 0.52, 1.0)."""
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=False, transparent=True)
    _add_lights(dusk=False)
    added = _import_glb(os.path.join(Z1_DIR, glb_name))

    s = bpy.context.scene
    s.render.resolution_x = 96
    s.render.resolution_y = 96

    cam_d = bpy.data.cameras.new("ThumbCam")
    cam_d.type = "ORTHO"
    cam_d.clip_start = 0.1
    cam_d.clip_end = 150.0
    cam_o = bpy.data.objects.new("ThumbCam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    s.camera = cam_o

    # Miniatures.gd Godot direction: Vector3(-0.39, 0.52, 1.0) -> Blender (-0.39, -1.0, 0.52)
    dvec = Vector((-0.39, -1.0, 0.52)).normalized()
    cam_o.location = dvec * 36.0
    cam_o.rotation_euler = (-dvec).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()

    # Exact camera-space bounding fit (matching Miniatures.gd lines 120-128!)
    inv_cam = cam_o.matrix_world.inverted()
    cxs, cys = [], []
    for o in added:
        if o.type != "MESH":
            continue
        mw = o.matrix_world
        for v in o.data.vertices:
            p_cam = inv_cam @ (mw @ v.co)
            cxs.append(p_cam.x)
            cys.append(p_cam.y)
    min_cx, max_cx = min(cxs), max(cxs)
    min_cy, max_cy = min(cys), max(cys)
    cam_d.ortho_scale = max(max_cx - min_cx, max_cy - min_cy) * 1.08
    mid_cx = (min_cx + max_cx) * 0.5
    mid_cy = (min_cy + max_cy) * 0.5
    # Shift camera in its local XY plane to perfectly center the silhouette
    cam_basis = cam_o.matrix_world.to_3x3()
    cam_o.location += cam_basis @ Vector((mid_cx, mid_cy, 0.0))

    os.makedirs(PREVIEW_DIR, exist_ok=True)
    out_png = os.path.join(PREVIEW_DIR, out_name)
    s.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"[THUMB 96px] Saved {out_png}")


def render_all():
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    render_single_views("bakery.glb", "bakery_views.png")
    render_single_views("flower_shop.glb", "flower_shop_views.png")
    render_dusk_preview()
    render_scale_lineup()
    render_thumbnail_96("bakery.glb", "bakery_96.png")
    render_thumbnail_96("flower_shop.glb", "flower_shop_96.png")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    if "--qa" in args:
        run_qa()
    elif "--render-all" in args:
        render_all()
    else:
        print("Usage: --qa | --render-all")
        sys.exit(2)

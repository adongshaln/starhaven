"""Independent QA Verifier & Studio Preview Renderer for Group Z2 (M2).

All paths are derived relative to this script directory (no machine-specific paths).

Usage:
  1. Pure-Python QA audit (bounds, 4-way rotation, entrance & noren clearance,
     SteamSocket, Lantern/TownGlass bounds, tris, materials, SHA-256):
     python3 qa_and_preview_z2.py --qa
  2. Render all required previews & 96px thumbnails in Blender EEVEE:
     blender --background --factory-startup --python qa_and_preview_z2.py -- --render-all
"""

import hashlib
import json
import math
import os
import struct
import sys
import tempfile

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "../../.."))
Z2_DIR = os.path.join(ROOT, "模型交付", "Z2")
Z1_DIR = os.path.join(ROOT, "模型交付", "Z1")
PREVIEW_DIR = os.path.join(Z2_DIR, "preview")

SPECS = {
    "infirmary.glb": {
        "limit": (3.84, 4.00, 3.84),
        "lot_m": (4.00, 4.00),
        "door_z": 0.76,
        "passage_max_y": 1.56,
        "tris_range": (1000, 8000),
        "required_mats": ("Pigment", "TownGlass", "Lantern", "StarBrass"),
        "expected_socket": None,
    },
    "bathhouse.glb": {
        "limit": (4.84, 4.55, 3.84),
        "lot_m": (5.00, 4.00),
        "door_z": 0.96,
        "passage_max_y": 1.58,
        "tris_range": (1000, 8000),
        "required_mats": ("Pigment", "TownGlass", "Lantern", "AgedCopper", "StarBrass"),
        "expected_socket": ("SteamSocket", (2.060, 4.440, -0.820)),
    },
}


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, ver, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or ver != 2 or length != len(data):
        raise ValueError(f"Invalid GLB 2.0 container: {path}")
    jlen, jtype = struct.unpack_from("<II", data, 12)
    if jtype != 0x4E4F534A:
        raise ValueError(f"Missing JSON chunk: {path}")
    doc = json.loads(data[20 : 20 + jlen].decode("utf-8"))
    bin_off = 20 + jlen
    blen, _ = struct.unpack_from("<II", data, bin_off)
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
    scenes = doc.get("scenes", [])
    scene_roots = scenes[0].get("nodes", []) if scenes else []
    mats = [m.get("name", "") for m in doc.get("materials", [])]
    ext_uris = []
    for sec in ("buffers", "images"):
        for item in doc.get(sec, []):
            uri = item.get("uri")
            if uri and not str(uri).startswith("data:"):
                ext_uris.append(uri)

    root_ok = False
    if len(scene_roots) == 1:
        rn = nodes[scene_roots[0]]
        root_ok = (
            "translation" not in rn
            and "rotation" not in rn
            and "scale" not in rn
            and "matrix" not in rn
        )

    sockets = {}
    for nd in nodes:
        if "mesh" not in nd and "camera" not in nd:
            sockets[nd.get("name", "")] = tuple(nd.get("translation", [0.0, 0.0, 0.0]))

    has_forbidden = bool(
        doc.get("animations")
        or doc.get("cameras")
        or "KHR_lights_punctual" in doc.get("extensionsUsed", [])
    )

    tris = 0
    all_pts = []
    mat_pts = {}
    prim_summary = []
    mat_prim_counts = {}
    missing_pigment_color = False
    missing_normals = False
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            mi = prim.get("material", 0)
            mname = mats[mi] if mi < len(mats) else ""
            mat_prim_counts[mname] = mat_prim_counts.get(mname, 0) + 1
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
            mat_pts.setdefault(mname, []).extend(pts)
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
        "mat_prim_counts": mat_prim_counts,
        "prim_summary": prim_summary,
        "bounds": bounds,
        "dims": dims,
        "pts": all_pts,
        "mat_pts": mat_pts,
        "nodes": nodes,
        "sockets": sockets,
        "root_ok": root_ok,
        "ext_uris": ext_uris,
        "has_forbidden": has_forbidden,
        "missing_pigment_color": missing_pigment_color,
        "missing_normals": missing_normals,
        "images_count": len(doc.get("images", [])),
        "textures_count": len(doc.get("textures", [])),
    }


def _pts_bounds(pts):
    if not pts:
        return None
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    zs = [p[2] for p in pts]
    return (min(xs), min(ys), min(zs), max(xs), max(ys), max(zs))


def run_qa():
    failures = []
    print("=== Starhaven Z2 (M2) Independent GLB QA ===")
    for fname, spec in SPECS.items():
        path = os.path.join(Z2_DIR, fname)
        if not os.path.exists(path):
            failures.append(f"MISSING: {fname}")
            continue
        info = inspect_asset(path)
        b = info["bounds"]
        d = info["dims"]
        lim = spec["limit"]
        lot_w, lot_d = spec["lot_m"]

        print(f"\n[{fname}] ({info['size_bytes']:,} bytes, sha256={info['sha256']})")
        print(f"  min=({b[0]:+.4f}, {b[1]:+.4f}, {b[2]:+.4f})  max=({b[3]:+.4f}, {b[4]:+.4f}, {b[5]:+.4f})")
        print(f"  dims=({d[0]:.4f} x {d[1]:.4f} x {d[2]:.4f}) m  limit=({lim[0]:.2f} x {lim[1]:.2f} x {lim[2]:.2f}) m")
        print(f"  fill=({d[0]/lim[0]*100:.1f}%, {d[1]/lim[1]*100:.1f}%, {d[2]/lim[2]*100:.1f}%)  tris={info['tris']}")
        print(f"  materials={info['mats']}  images={info['images_count']}  textures={info['textures_count']}")
        print(f"  nodes={len(info['nodes'])}  sockets={info['sockets']}")
        for mn, pt, at in info["prim_summary"]:
            print(f"    prim {mn:15s} tris={pt:5d} attrs={at}")

        # Same-material batching check
        dup_batches = [m for m, cnt in info["mat_prim_counts"].items() if cnt > 1]
        if dup_batches:
            failures.append(f"{fname}: materials not batched into 1 primitive: {dup_batches}")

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
        rot_notes = []
        for turn in range(4):
            deg = turn * 90
            half_lx = (lot_d if turn % 2 else lot_w) * 0.5
            half_lz = (lot_w if turn % 2 else lot_d) * 0.5
            rx_max = max(abs(b[2]), abs(b[5])) if turn % 2 else max(abs(b[0]), abs(b[3]))
            rz_max = max(abs(b[0]), abs(b[3])) if turn % 2 else max(abs(b[2]), abs(b[5]))
            mx = half_lx - rx_max
            mz = half_lz - rz_max
            rot_notes.append(f"{deg}deg(margin X={mx:+.3f}m Z={mz:+.3f}m)")
            if mx < 0.0 or mz < 0.0:
                failures.append(f"{fname}: turn={deg}deg overhangs lot ({rx_max:.3f}>{half_lx:.3f} or {rz_max:.3f}>{half_lz:.3f})")
        print(f"  4-way_lot_check ({lot_w:.2f}x{lot_d:.2f}m): " + ", ".join(rot_notes))

        # Triangle budget check
        lo_t, hi_t = spec["tris_range"]
        if not (lo_t <= info["tris"] <= hi_t):
            failures.append(f"{fname}: tris={info['tris']} outside recommended [{lo_t}, {hi_t}]")

        # Required materials & Lantern bounds check
        for req_m in spec["required_mats"]:
            if req_m not in info["mats"]:
                failures.append(f"{fname}: missing material {req_m}")
        lb = _pts_bounds(info["mat_pts"].get("Lantern", []))
        if lb:
            print(f"  Lantern bounds: X[{lb[0]:+.3f},{lb[3]:+.3f}] Y[{lb[1]:+.3f},{lb[4]:+.3f}] Z[{lb[2]:+.3f},{lb[5]:+.3f}]")
            if max(abs(lb[0]), abs(lb[3])) > lim[0] * 0.5 or max(abs(lb[2]), abs(lb[5])) > lim[2] * 0.5:
                failures.append(f"{fname}: Lantern exceeds lot envelope!")

        # Front +Z center >=1.0m zero-step walk-in passage check (also verifies bathhouse noren clearance!)
        door_z = spec["door_z"]
        max_y = spec["passage_max_y"]
        intrusions = [
            p for p in info["pts"]
            if abs(p[0]) < 0.48 and 0.030 < p[1] < max_y and p[2] > door_z + 0.12
        ]
        print(f"  entrance_passage_intrusions (|X|<0.48, 0.03<Y<{max_y:.2f}, Z>{door_z+0.12:.2f}): {len(intrusions)}")
        if intrusions:
            failures.append(f"{fname}: {len(intrusions)} vertices intrude into front 1m walk-in passage (sample: {intrusions[0]})")

        # Socket check (for bathhouse SteamSocket)
        exp_sock = spec["expected_socket"]
        if exp_sock is not None:
            sname, spos = exp_sock
            if sname not in info["sockets"]:
                failures.append(f"{fname}: missing expected empty socket node '{sname}'")
            else:
                got = info["sockets"][sname]
                err = math.sqrt(sum((got[i] - spos[i]) ** 2 for i in range(3)))
                print(f"  socket '{sname}': got=({got[0]:+.4f}, {got[1]:+.4f}, {got[2]:+.4f}) expected={spos} err={err:.5f}m")
                if err > 0.002:
                    failures.append(f"{fname}: socket '{sname}' position mismatch: {got} vs {spos}")
                if abs(got[0]) > lim[0] * 0.5 or got[1] > lim[1] or abs(got[2]) > lim[2] * 0.5:
                    failures.append(f"{fname}: socket '{sname}' outside envelope {lim}")

    if failures:
        print("\n[QA FAILURES]")
        for f in failures:
            print("  -", f)
        sys.exit(1)
    print("\n[ALL Z2 QA CHECKS PASSED]")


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
        s.world = bpy.data.worlds.new("Z2World")
    w = s.world
    if w.node_tree is None:
        w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if dusk:
        bg.inputs["Color"].default_value = (0.11, 0.16, 0.29, 1.0)
        bg.inputs["Strength"].default_value = 0.62
    else:
        bg.inputs["Color"].default_value = (0.80, 0.88, 0.94, 1.0)
        bg.inputs["Strength"].default_value = 0.92


def _add_lights(dusk=False):
    import bpy
    from mathutils import Euler
    ld = bpy.data.lights.new("KeySun", type="SUN")
    ld.energy = 0.95 if dusk else 2.85
    ld.color = (1.0, 0.72, 0.52) if dusk else (1.0, 0.96, 0.88)
    lo = bpy.data.objects.new("KeySun", ld)
    bpy.context.collection.objects.link(lo)
    lo.rotation_euler = Euler((math.radians(46), math.radians(14), math.radians(-34)), "XYZ")

    fd = bpy.data.lights.new("FillSun", type="SUN")
    fd.energy = 0.45 if dusk else 0.92
    fd.color = (0.52, 0.68, 1.0) if dusk else (0.78, 0.90, 1.0)
    fo = bpy.data.objects.new("FillSun", fd)
    bpy.context.collection.objects.link(fo)
    fo.rotation_euler = Euler((math.radians(52), math.radians(-12), math.radians(142)), "XYZ")

    bd = bpy.data.lights.new("RimSun", type="SUN")
    bd.energy = 0.32 if dusk else 0.55
    bd.color = (0.85, 0.82, 1.0) if dusk else (1.0, 0.95, 0.90)
    bo = bpy.data.objects.new("RimSun", bd)
    bpy.context.collection.objects.link(bo)
    bo.rotation_euler = Euler((math.radians(32), math.radians(0), math.radians(165)), "XYZ")


def _add_ground_plane(size=28.0, dusk=False):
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
    bsdf.inputs["Base Color"].default_value = (0.19, 0.26, 0.21, 1.0) if dusk else (0.56, 0.69, 0.45, 1.0)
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
        r.rotation_mode = "XYZ"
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


def _render_panel_strip(out_png, center_b, views, panel_w=560, panel_h=560):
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

    tmp_dir = tempfile.mkdtemp(prefix="z2_preview_")
    n = len(views)
    strip = np.zeros((panel_h, panel_w * n, 4), dtype=np.float32)

    for idx, (direction, ortho_s) in enumerate(views):
        cam_o.location = center_b + direction.normalized() * 34.0
        cam_o.rotation_euler = (center_b - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        cam_d.ortho_scale = ortho_s
        tmp_png = os.path.join(tmp_dir, f"panel_{idx}.png")
        s.render.filepath = tmp_png
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp_png)
        px = np.array(img.pixels[:], dtype=np.float32).reshape((panel_h, panel_w, 4))
        strip[:, idx * panel_w : (idx + 1) * panel_w, :] = px
        bpy.data.images.remove(img)
        os.remove(tmp_png)

    try:
        os.rmdir(tmp_dir)
    except OSError:
        pass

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
    """4-panel strip: Front (+Z), Turned Side/3/4 (+X), Back (-Z), ~45 deg Oblique Overhead."""
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=False, transparent=False)
    _add_lights(dusk=False)
    _add_ground_plane(size=22.0, dusk=False)
    added = _import_glb(os.path.join(Z2_DIR, glb_name))
    center_b, span = _bounds_b(added)
    # Godot (x, y, z) -> Blender (x, -z, y):
    # 1) Front (+Z):           Blender (0.0, -1.0, 0.14)
    # 2) Turned (+90/+65 deg): Blender (0.92, -0.38, 0.26)
    # 3) Back (-Z):            Blender (0.0, +1.0, 0.16)
    # 4) Oblique Overhead:     Blender (-0.42, -0.82, 0.96)
    views = [
        (Vector((0.0, -1.0, 0.14)), span * 1.24),
        (Vector((0.92, -0.38, 0.26)), span * 1.32),
        (Vector((0.0, 1.0, 0.16)), span * 1.24),
        (Vector((-0.42, -0.82, 0.96)), span * 1.34),
    ]
    _render_panel_strip(os.path.join(PREVIEW_DIR, out_name), center_b, views, 560, 560)


def render_dusk_preview():
    """Side-by-side dusk/night render verifying Lantern & TownGlass warm glow with 0 embedded lights."""
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=True, transparent=False)
    _add_lights(dusk=True)
    _add_ground_plane(size=28.0, dusk=True)
    _import_glb(os.path.join(Z2_DIR, "infirmary.glb"), (-2.55, 0, 0), dusk=True)
    _import_glb(os.path.join(Z2_DIR, "bathhouse.glb"), (2.55, 0, 0), dusk=True)

    s = bpy.context.scene
    s.render.resolution_x = 1400
    s.render.resolution_y = 660
    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 12.6
    cam_d.clip_end = 200.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    s.camera = cam_o
    center_b = Vector((0.05, 0.0, 2.22))
    cam_o.location = center_b + Vector((-0.22, -0.86, 0.46)).normalized() * 36.0
    cam_o.rotation_euler = (center_b - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    out_png = os.path.join(PREVIEW_DIR, "z2_dusk_glow.png")
    s.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"[PREVIEW] Saved {out_png}")


def render_silhouette_lineup():
    """Side-by-side silhouette & scale comparison vs existing Cafe & Z1 Flower Shop:
       cafe (0.65), flower_shop (1.0), infirmary (1.0), bathhouse (1.0).
    """
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=False, transparent=False)
    _add_lights(dusk=False)
    _add_ground_plane(size=42.0, dusk=False)

    lineup = [
        (os.path.join(ROOT, "assets/library/buildings/bldg_corner_dessert_cafe.glb"), 0.65, -7.2),
        (os.path.join(Z1_DIR, "flower_shop.glb"), 1.0, -2.7),
        (os.path.join(Z2_DIR, "infirmary.glb"), 1.0, 1.6),
        (os.path.join(Z2_DIR, "bathhouse.glb"), 1.0, 6.5),
    ]
    for path, sc, xpos in lineup:
        if os.path.exists(path):
            _import_glb(path, (xpos, 0.0, 0.0), scale=sc)

    s = bpy.context.scene
    s.render.resolution_x = 1680
    s.render.resolution_y = 660
    cam_d = bpy.data.cameras.new("Cam")
    cam_d.type = "ORTHO"
    cam_d.clip_end = 200.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    s.camera = cam_o
    center_b = Vector((-0.25, 0.0, 2.12))

    for suffix, dvec, oscale in [
        ("z2_silhouette_lineup_front.png", Vector((0.0, -1.0, 0.10)), 20.0),
        ("z2_silhouette_lineup_iso45.png", Vector((-0.24, -0.74, 0.72)), 21.8),
    ]:
        cam_o.location = center_b + dvec.normalized() * 44.0
        cam_o.rotation_euler = (center_b - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        cam_d.ortho_scale = oscale
        out_png = os.path.join(PREVIEW_DIR, suffix)
        s.render.filepath = out_png
        bpy.ops.render.render(write_still=True)
        print(f"[PREVIEW] Saved {out_png}")


def _add_lot_frame(cx, cz, w, d, color_rgba, line_w=0.045, y_h=0.025):
    import bpy
    import bmesh
    bm = bmesh.new()
    hw, hd = w * 0.5, d * 0.5
    strips = [
        ((w, line_w, 0.008), (cx, -cz - hd, y_h)),
        ((w, line_w, 0.008), (cx, -cz + hd, y_h)),
        ((line_w, d, 0.008), (cx - hw, -cz, y_h)),
        ((line_w, d, 0.008), (cx + hw, -cz, y_h)),
    ]
    for (sx, sy, sz), (px, py, pz) in strips:
        m = bmesh.ops.create_cube(bm, size=1.0)
        for v in m["verts"]:
            v.co.x = v.co.x * sx + px
            v.co.y = v.co.y * sy + py
            v.co.z = v.co.z * sz + pz
    mesh = bpy.data.meshes.new("LotFrame")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("LotFrame", mesh)
    bpy.context.collection.objects.link(obj)
    mat = bpy.data.materials.new("LotFrameMat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color_rgba
    bsdf.inputs["Roughness"].default_value = 0.8
    mesh.materials.append(mat)


def render_lot_4way_check():
    """Top-down visual audit proving both buildings stay strictly within 8x8 / 10x8 lot & 90deg turn."""
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=False, transparent=False)
    _add_lights(dusk=False)
    _add_ground_plane(size=36.0, dusk=False)

    # Row: infirmary 0deg, infirmary 90deg, bathhouse 0deg, bathhouse 90deg
    placements = [
        ("infirmary.glb", -7.4, 0.0, 4.0, 4.0, 3.84, 3.84),
        ("infirmary.glb", -2.8, math.pi * 0.5, 4.0, 4.0, 3.84, 3.84),
        ("bathhouse.glb", 2.3, 0.0, 5.0, 4.0, 4.84, 3.84),
        ("bathhouse.glb", 7.4, math.pi * 0.5, 4.0, 5.0, 3.84, 4.84),
    ]
    for glb, cx, yaw, lw, ld, ew, ed in placements:
        _import_glb(os.path.join(Z2_DIR, glb), (cx, 0.0, 0.0), rot_g=(0.0, yaw, 0.0))
        _add_lot_frame(cx, 0.0, lw, ld, (0.92, 0.22, 0.22, 1.0), line_w=0.05, y_h=0.024)
        _add_lot_frame(cx, 0.0, ew, ed, (0.98, 0.80, 0.22, 1.0), line_w=0.032, y_h=0.028)

    s = bpy.context.scene
    s.render.resolution_x = 1680
    s.render.resolution_y = 600
    cam_d = bpy.data.cameras.new("TopCam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 20.6
    cam_d.clip_end = 200.0
    cam_o = bpy.data.objects.new("TopCam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    s.camera = cam_o
    center_b = Vector((0.0, 0.0, 0.5))
    cam_o.location = center_b + Vector((0.0, -0.02, 34.0))
    cam_o.rotation_euler = (center_b - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    out_png = os.path.join(PREVIEW_DIR, "z2_lot_4way_check.png")
    s.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"[PREVIEW] Saved {out_png}")


def render_thumbnail_96(glb_name, out_name):
    """Exact 96x96 px transparent RGBA thumbnail aligned with Miniatures.gd camera (-0.39, 0.52, 1.0)."""
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _setup_world(dusk=False, transparent=True)
    _add_lights(dusk=False)
    added = _import_glb(os.path.join(Z2_DIR, glb_name))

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

    dvec = Vector((-0.39, -1.0, 0.52)).normalized()
    cam_o.location = dvec * 36.0
    cam_o.rotation_euler = (-dvec).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()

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
    cam_d.ortho_scale = max(max_cx - min_cx, max_cy - min_cy) * 1.06
    mid_cx = (min_cx + max_cx) * 0.5
    mid_cy = (min_cy + max_cy) * 0.5
    cam_basis = cam_o.matrix_world.to_3x3()
    cam_o.location += cam_basis @ Vector((mid_cx, mid_cy, 0.0))

    os.makedirs(PREVIEW_DIR, exist_ok=True)
    out_png = os.path.join(PREVIEW_DIR, out_name)
    s.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"[THUMB 96px] Saved {out_png}")


def render_all():
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    render_single_views("infirmary.glb", "infirmary_views.png")
    render_single_views("bathhouse.glb", "bathhouse_views.png")
    render_dusk_preview()
    render_silhouette_lineup()
    render_lot_4way_check()
    render_thumbnail_96("infirmary.glb", "infirmary_96.png")
    render_thumbnail_96("bathhouse.glb", "bathhouse_96.png")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    if "--qa" in args:
        run_qa()
    elif "--render-all" in args:
        render_all()
    else:
        print("Usage: --qa | --render-all")
        sys.exit(2)

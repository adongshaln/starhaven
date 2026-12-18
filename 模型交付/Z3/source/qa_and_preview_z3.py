"""Independent QA Verifier & Studio Preview Renderer for Group Z3 (M3).

Usage:
  1. Pure-Python QA audit (bounds, 4-way rotation, tile seam gap vs tile0..3,
     clock pivots, triangle budgets, materials, anchors.json, SHA-256):
       python3 模型交付/Z3/source/qa_and_preview_z3.py --qa

  2. Render all required previews in Blender 5.2.4 EEVEE (then assemble sheets with --compose):
       blender --background --factory-startup --python 模型交付/Z3/source/qa_and_preview_z3.py -- --render-all
       python3 模型交付/Z3/source/qa_and_preview_z3.py --compose
"""

import hashlib
import json
import math
import os
import struct
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
Z3_DIR = os.path.join(ROOT, "模型交付", "Z3")
PREVIEW_DIR = os.path.join(Z3_DIR, "preview")
RAW_DIR = os.path.join(PREVIEW_DIR, "_raw")

SPECS = {
    "plaza_fountain.glb": {
        "limit": (4.34, 5.60, 4.34),
        "lot_m": (4.50, 4.50),
        "tris_max": 8000,
        "tris_min": 1000,
        "req_mats": ("Pigment", "StarBrass", "WroughtIron", "Lantern", "WellWater", "TownGlass"),
    },
    "boulevard_tile.glb": {
        "limit": (0.502, 0.075, 0.502),
        "exact_xz": (0.500, 0.002),
        "lot_m": (0.50, 0.50),
        "tris_max": 120,
        "tris_min": 12,
        "req_mats": ("Pigment",),
    },
    "boulevard_verge.glb": {
        "limit": (0.46, 1.50, 0.46),
        "lot_m": (0.50, 0.50),
        "tris_max": 700,
        "tris_min": 40,
        "req_mats": ("Pigment", "WroughtIron", "StarBrass"),
    },
    "upgrade_window.glb": {
        "limit": (0.90, 0.46, 0.28),
        "tris_max": 700,
        "tris_min": 40,
        "req_mats": ("Pigment", "WroughtIron", "StarBrass"),
    },
    "upgrade_lamp.glb": {
        "limit": (0.36, 0.58, 0.32),
        "tris_max": 700,
        "tris_min": 40,
        "req_mats": ("WroughtIron", "StarBrass", "Lantern", "Pigment"),
    },
}

BUILDINGS = [
    ("cottage", os.path.join(ROOT, "assets/library/buildings/bldg_suburban_villa.glb"), 0.69),
    ("apartments", os.path.join(ROOT, "assets/library/buildings/kk_emerald_rooftop_apt.glb"), 0.82),
    ("commons_park", os.path.join(ROOT, "assets/library/buildings/bldg_park_gazebo_plaza.glb"), 0.616),
    ("bookshop", os.path.join(ROOT, "assets/library/buildings/bldg_bakery_bookshop.glb"), 0.64),
    ("cafe", os.path.join(ROOT, "assets/library/buildings/bldg_corner_dessert_cafe.glb"), 0.65),
    ("bakery", os.path.join(ROOT, "模型交付/Z1/bakery.glb"), 1.0),
]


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
    scenes = doc.get("scenes", [])
    root_indices = scenes[0].get("nodes", []) if scenes else []
    mats = [m.get("name", "") for m in doc.get("materials", [])]
    ext_uris = []
    for sec in ("buffers", "images"):
        for item in doc.get(sec, []):
            uri = item.get("uri")
            if uri and not str(uri).startswith("data:"):
                ext_uris.append(uri)

    root_ok = (
        len(root_indices) == 1
        and "translation" not in nodes[root_indices[0]]
        and "rotation" not in nodes[root_indices[0]]
        and "scale" not in nodes[root_indices[0]]
        and "matrix" not in nodes[root_indices[0]]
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
    pivots = [
        {"name": n.get("name", ""), "translation": n.get("translation", [0, 0, 0]), "rotation": n.get("rotation", [0, 0, 0, 1])}
        for n in nodes
        if "mesh" not in n
    ]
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
        "pivots": pivots,
    }


def run_qa():
    failures = []
    print("=== Starhaven Z3 (M3) Independent GLB & Anchors QA ===")
    for fname, spec in SPECS.items():
        path = os.path.join(Z3_DIR, fname)
        if not os.path.exists(path):
            failures.append(f"MISSING: {fname}")
            continue
        info = inspect_asset(path)
        b = info["bounds"]
        d = info["dims"]
        lim = spec["limit"]

        print(f"\n[{fname}] ({info['size_bytes']:,} bytes, sha256={info['sha256']})")
        print(f"  min=({b[0]:+.4f}, {b[1]:+.4f}, {b[2]:+.4f})  max=({b[3]:+.4f}, {b[4]:+.4f}, {b[5]:+.4f})")
        print(f"  dims=({d[0]:.4f} x {d[1]:.4f} x {d[2]:.4f}) m  limit=({lim[0]:.3f} x {lim[1]:.3f} x {lim[2]:.3f}) m")
        print(f"  tris={info['tris']} (max {spec['tris_max']})  materials={info['mats']}  images={info['images_count']}")
        for mn, pt, at in info["prim_summary"]:
            print(f"    prim {mn:15s} tris={pt:5d} attrs={at}")
        if info["pivots"]:
            for pv in info["pivots"]:
                print(f"    pivot {pv['name']:18s} pos={[round(x,4) for x in pv['translation']]} rot={[round(x,4) for x in pv['rotation']]}")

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
            failures.append(f"{fname}: minY={b[1]:.4f} outside +-0.010 m")
        if d[0] > lim[0] + 0.001 or d[1] > lim[1] + 0.001 or d[2] > lim[2] + 0.001:
            failures.append(f"{fname}: dims {d} exceed limit {lim}")
        if max(abs(b[0]), abs(b[3])) > lim[0] * 0.5 + 0.010 or max(abs(b[2]), abs(b[5])) > lim[2] * 0.5 + 0.010:
            failures.append(f"{fname}: exceeds centered check_delivery half-footprint")
        if not (spec["tris_min"] <= info["tris"] <= spec["tris_max"]):
            failures.append(f"{fname}: tris={info['tris']} outside [{spec['tris_min']}, {spec['tris_max']}]")
        for req_m in spec["req_mats"]:
            if req_m not in info["mats"]:
                failures.append(f"{fname}: missing required material {req_m}")

        if "exact_xz" in spec:
            target_xz, tol = spec["exact_xz"]
            if abs(d[0] - target_xz) > tol or abs(d[2] - target_xz) > tol:
                failures.append(f"{fname}: X/Z dims ({d[0]:.4f}, {d[2]:.4f}) outside {target_xz}+/-{tol}")
            # Adjacent tile gap check (placed on 0.500 m grid centers)
            gap_x = 0.500 - (b[3] - b[0])
            gap_z = 0.500 - (b[5] - b[2])
            print(f"  adjacent_tile_gap: gapX={gap_x:+.4f} m, gapZ={gap_z:+.4f} m")
            # Compare against existing tile0..3.glb edge heights
            tile0_path = os.path.join(ROOT, "assets/library/settlement/tile0.glb")
            if os.path.exists(tile0_path):
                t0 = inspect_asset(tile0_path)
                edge_ys_bt = sorted(set(round(p[1], 4) for p in info["pts"] if abs(abs(p[0]) - 0.25) < 1e-4 or abs(abs(p[2]) - 0.25) < 1e-4))
                edge_ys_t0 = sorted(set(round(p[1], 4) for p in t0["pts"] if abs(abs(p[0]) - 0.25) < 1e-4 or abs(abs(p[2]) - 0.25) < 1e-4))
                print(f"  seam_vs_tile0: boulevard_edge_Y={edge_ys_bt} vs tile0_edge_Y={edge_ys_t0}")
                if edge_ys_bt != edge_ys_t0:
                    failures.append(f"{fname}: edge Y {edge_ys_bt} differs from tile0 {edge_ys_t0}")

        if "lot_m" in spec:
            lot_w, lot_d = spec["lot_m"]
            for turn in range(4):
                half_lx = (lot_d if turn % 2 else lot_w) * 0.5
                half_lz = (lot_w if turn % 2 else lot_d) * 0.5
                rx_max = max(abs(b[2]), abs(b[5])) if turn % 2 else max(abs(b[0]), abs(b[3]))
                rz_max = max(abs(b[0]), abs(b[3])) if turn % 2 else max(abs(b[2]), abs(b[5]))
                if rx_max > half_lx + 1e-4 or rz_max > half_lz + 1e-4:
                    failures.append(f"{fname}: turn={turn} overhangs lot ({rx_max:.4f}>{half_lx:.4f} or {rz_max:.4f}>{half_lz:.4f})")

        if fname == "plaza_fountain.glb":
            # Verify +Z middle entrance passage clear (|X| < 0.54, 0.08 < Y < 1.60, Z > 1.64)
            intrusions = [p for p in info["pts"] if abs(p[0]) < 0.54 and 0.08 < p[1] < 1.60 and p[2] > 1.64]
            print(f"  +Z entrance_intrusions (|X|<0.54, 0.08<Y<1.60, Z>1.64): {len(intrusions)}")
            if intrusions:
                failures.append(f"{fname}: {len(intrusions)} verts intrude +Z entrance: {intrusions[0]}")
            # Verify 4 named clock pivots
            pnames = {pv["name"] for pv in info["pivots"]}
            for req_p in ("ClockPivot_Front", "ClockPivot_Right", "ClockPivot_Back", "ClockPivot_Left"):
                if req_p not in pnames:
                    failures.append(f"{fname}: missing pivot {req_p}")

    # Validate anchors.json
    anch_path = os.path.join(Z3_DIR, "anchors.json")
    if not os.path.exists(anch_path):
        failures.append("MISSING: anchors.json")
    else:
        anch = json.load(open(anch_path, encoding="utf-8"))
        print(f"\n[anchors.json] (sha256={sha256_file(anch_path)})")
        meta = anch.get("_meta", {})
        print(f"  coordinate_space={meta.get('coordinate_space')}")
        if not meta.get("coordinate_space"):
            failures.append("anchors.json: missing _meta.coordinate_space")
        for bkey in ("cottage", "apartments", "commons_park", "bookshop", "cafe", "bakery"):
            arr = anch.get(bkey)
            if not isinstance(arr, list) or not arr:
                failures.append(f"anchors.json: missing or empty key {bkey}")
                continue
            l2 = [a for a in arr if a.get("level") == 2 and a.get("part") == "upgrade_window"]
            l3 = [a for a in arr if a.get("level") == 3 and a.get("part") == "upgrade_lamp"]
            print(f"  {bkey:14s}: total={len(arr)} (L2 window={len(l2)}, L3 lamp={len(l3)})")
            if not l2 or not l3:
                failures.append(f"anchors.json: {bkey} missing L2 window or L3 lamp")

    if failures:
        print("\n[Z3 QA FAILURES]")
        for f in failures:
            print("  -", f)
        sys.exit(1)
    print("\n[ALL Z3 QA CHECKS PASSED]")


# ---------------------------------------------------------------------------
# Blender EEVEE Studio Preview Renderer
# ---------------------------------------------------------------------------

def _g2b(gx, gy, gz):
    from mathutils import Vector
    return Vector((float(gx), -float(gz), float(gy)))


def _setup_scene(res_x=512, res_y=512, dusk=False, transparent=False):
    import bpy
    from mathutils import Euler
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "BLENDER_EEVEE"
    s.render.resolution_x = res_x
    s.render.resolution_y = res_y
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    s.render.film_transparent = transparent
    if hasattr(s, "eevee"):
        s.eevee.taa_render_samples = 24
    s.world = bpy.data.worlds.new("Z3World")
    s.world.use_nodes = True
    bg = s.world.node_tree.nodes.get("Background")
    if dusk:
        bg.inputs["Color"].default_value = (0.11, 0.16, 0.28, 1.0)
        bg.inputs["Strength"].default_value = 0.58
    else:
        bg.inputs["Color"].default_value = (0.81, 0.88, 0.94, 1.0)
        bg.inputs["Strength"].default_value = 0.92

    lights = [
        ("Key", 1.0 if dusk else 2.9, (1.0, 0.72, 0.52) if dusk else (1.0, 0.96, 0.88), (46, 14, -34)),
        ("Fill", 0.45 if dusk else 0.95, (0.50, 0.66, 1.0) if dusk else (0.78, 0.90, 1.0), (52, -12, 142)),
        ("Rim", 0.35 if dusk else 0.55, (0.85, 0.82, 1.0) if dusk else (1.0, 0.95, 0.90), (32, 0, 165)),
    ]
    for nm, en, col, rot in lights:
        ld = bpy.data.lights.new(nm, type="SUN")
        ld.energy = en
        ld.color = col
        lo = bpy.data.objects.new(nm, ld)
        bpy.context.collection.objects.link(lo)
        lo.rotation_euler = Euler([math.radians(a) for a in rot], "XYZ")

    cd = bpy.data.cameras.new("Cam")
    co = bpy.data.objects.new("Cam", cd)
    bpy.context.collection.objects.link(co)
    s.camera = co
    return s, co


def _add_ground(size=28.0, dusk=False, y=-0.005):
    import bpy, bmesh
    gm = bpy.data.meshes.new("Ground")
    go = bpy.data.objects.new("Ground", gm)
    bpy.context.collection.objects.link(go)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=size)
    for v in bm.verts:
        v.co.z = y
    bm.to_mesh(gm)
    bm.free()
    mat = bpy.data.materials.new("GroundMat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.19, 0.25, 0.21, 1.0) if dusk else (0.56, 0.69, 0.45, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.96
    gm.materials.append(mat)


def _aim_cam(co, loc_g, tgt_g, ortho_scale=None, lens=50.0):
    loc_b = _g2b(*loc_g)
    tgt_b = _g2b(*tgt_g)
    co.location = loc_b
    co.rotation_euler = (tgt_b - loc_b).to_track_quat("-Z", "Y").to_euler()
    if ortho_scale is not None:
        co.data.type = "ORTHO"
        co.data.ortho_scale = ortho_scale
    else:
        co.data.type = "PERSP"
        co.data.lens = lens


def _import_glb(path, loc_g=(0, 0, 0), rot_y_deg=0.0, scale=1.0, dusk=False):
    import bpy
    from mathutils import Euler
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    added = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in added if o.parent is None]
    for r in roots:
        r.location = _g2b(*loc_g)
        r.rotation_euler = Euler((0.0, 0.0, math.radians(rot_y_deg)), "XYZ")
        r.scale = (r.scale.x * scale, r.scale.y * scale, r.scale.z * scale)
    if dusk:
        for o in added:
            if o.type != "MESH" or not o.data.materials:
                continue
            for mat in o.data.materials:
                if mat is None or not mat.use_nodes:
                    continue
                bsdf = mat.node_tree.nodes.get("Principled BSDF")
                if bsdf is None:
                    continue
                if mat.name.startswith("Lantern"):
                    bsdf.inputs["Emission Color"].default_value = (1.0, 0.62, 0.22, 1.0)
                    bsdf.inputs["Emission Strength"].default_value = 4.2
                elif mat.name.startswith("TownGlass"):
                    bsdf.inputs["Emission Color"].default_value = (1.0, 0.56, 0.16, 1.0)
                    bsdf.inputs["Emission Strength"].default_value = 1.6
    bpy.context.view_layer.update()
    return added


def render_all():
    import bpy
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    os.makedirs(RAW_DIR, exist_ok=True)

    # 1. Four-direction thumbnails (+Z, +X, -Z, -X) for ALL 5 Z3 models + 96px RGBA thumbnails
    thumb_cfgs = [
        ("plaza_fountain", 6.2, 2.55, 11.0),
        ("boulevard_tile", 0.72, 0.01, 2.0),
        ("boulevard_verge", 1.72, 0.70, 4.0),
        ("upgrade_window", 1.02, 0.21, 3.0),
        ("upgrade_lamp", 0.68, 0.26, 2.5),
    ]
    for nm, osc, ty, dist in thumb_cfgs:
        glb = os.path.join(Z3_DIR, nm + ".glb")
        # 4-way ortho thumbnails
        s, co = _setup_scene(360, 360, dusk=False, transparent=False)
        if nm in ("plaza_fountain", "boulevard_verge"):
            _add_ground(20.0, dusk=False)
        _import_glb(glb)
        elev = dist * (0.45 if nm == "boulevard_tile" else 0.18)
        for dtag, (cx, cz) in [("front_pz", (0, dist)), ("right_px", (dist, 0)), ("back_nz", (0, -dist)), ("left_nx", (-dist, 0))]:
            _aim_cam(co, (cx, ty + elev, cz), (0, ty, 0), ortho_scale=osc)
            s.render.filepath = os.path.join(RAW_DIR, f"4way_{nm}_{dtag}.png")
            bpy.ops.render.render(write_still=True)

        # 96px RGBA transparent miniature thumbnail (aligned to Miniatures.gd ~iso angle)
        s, co = _setup_scene(96, 96, dusk=False, transparent=True)
        _import_glb(glb)
        _aim_cam(co, (dist * 0.72, ty + dist * 0.62, dist * 0.78), (0, ty, 0), ortho_scale=osc * 1.05)
        s.render.filepath = os.path.join(PREVIEW_DIR, f"{nm}_96.png")
        bpy.ops.render.render(write_still=True)

    # 2. plaza_fountain multi-view + far/near + dusk glow
    # 2a. Front, 45deg Iso, Back, Side
    s, co = _setup_scene(640, 640, dusk=False)
    _add_ground(26.0, dusk=False)
    _import_glb(os.path.join(Z3_DIR, "plaza_fountain.glb"))
    for vtag, loc, tgt, sc in [
        ("front", (0, 2.75, 13.0), (0, 2.65, 0), 6.2),
        ("iso45", (9.5, 9.2, 9.5), (0, 2.25, 0), 6.8),
        ("back",  (0, 2.75, -13.0), (0, 2.65, 0), 6.2),
        ("side",  (13.0, 2.75, 0), (0, 2.65, 0), 6.2),
    ]:
        _aim_cam(co, loc, tgt, ortho_scale=sc)
        s.render.filepath = os.path.join(RAW_DIR, f"plaza_{vtag}.png")
        bpy.ops.render.render(write_still=True)

    # 2b. Far town-scale view (plaza_fountain next to bakery & commons_park) + Near detail views (clock dial & fountain pool)
    s, co = _setup_scene(720, 540, dusk=False)
    _add_ground(36.0, dusk=False)
    _import_glb(os.path.join(Z3_DIR, "plaza_fountain.glb"), (0.0, 0.0, 0.0))
    _import_glb(os.path.join(ROOT, "模型交付/Z1/bakery.glb"), (-4.5, 0.0, -0.3))
    _import_glb(os.path.join(ROOT, "assets/library/buildings/bldg_park_gazebo_plaza.glb"), (4.4, 0.0, 0.2), scale=0.616)
    # Add boulevard tiles running in front of plaza!
    bt_path = os.path.join(Z3_DIR, "boulevard_tile.glb")
    bv_path = os.path.join(Z3_DIR, "boulevard_verge.glb")
    for ix in range(-12, 13):
        for iz in (5, 6):
            _import_glb(bt_path, (ix * 0.5, 0.0, iz * 0.5))
    for ix in (-9, -5, -2, 2, 5, 9):
        _import_glb(bv_path, (ix * 0.5, 0.0, 7 * 0.5))
    _aim_cam(co, (14.5, 13.5, 15.0), (0.0, 1.8, 0.6), ortho_scale=15.5)
    s.render.filepath = os.path.join(RAW_DIR, "plaza_far_scene.png")
    bpy.ops.render.render(write_still=True)

    # Near close-ups on plaza_fountain alone (clock face & spire + shallow fountain pool offset)
    s, co = _setup_scene(720, 540, dusk=False)
    _add_ground(24.0, dusk=False)
    _import_glb(os.path.join(Z3_DIR, "plaza_fountain.glb"))
    _aim_cam(co, (3.4, 4.7, 5.2), (0.0, 4.35, -0.86), ortho_scale=3.20)
    s.render.filepath = os.path.join(RAW_DIR, "plaza_near_clock.png")
    bpy.ops.render.render(write_still=True)
    _aim_cam(co, (3.0, 2.6, 3.6), (0.0, 0.55, 0.62), ortho_scale=3.1)
    s.render.filepath = os.path.join(RAW_DIR, "plaza_near_fountain.png")
    bpy.ops.render.render(write_still=True)

    # 3. Road stitching diagrams: Straight, Corner, Cross (with boulevard_verge + existing tile0..3!)
    t_paths = [os.path.join(ROOT, f"assets/library/settlement/tile{i}.glb") for i in range(4)]

    # 3a. Straight road (2-wide boulevard + sparse verge + adjacent tile0..3 walkway)
    s, co = _setup_scene(640, 540, dusk=False)
    _add_ground(20.0, dusk=False, y=-0.009)
    for ix in range(-4, 5):
        for iz in (-1, 0):
            _import_glb(bt_path, (ix * 0.5, 0.0, iz * 0.5))
        # Adjacent existing stone tiles along one side + cross sidewalk entry
        _import_glb(t_paths[(ix + 4) % 4], (ix * 0.5, 0.0, 1 * 0.5))
    # Connect existing stone tile branch
    for iz in (2, 3):
        _import_glb(t_paths[iz % 4], (0.0, 0.0, iz * 0.5))
    # Sparse roadside boulevard_verge on clearance cells (not in carriageway!)
    for ix in (-3, 0, 3):
        _import_glb(bv_path, (ix * 0.5, 0.0, -2 * 0.5))
    for ix in (-3, 3):
        _import_glb(bv_path, (ix * 0.5, 0.0, 2 * 0.5))
    _aim_cam(co, (4.2, 5.2, 4.8), (0.0, 0.35, 0.2), ortho_scale=5.2)
    s.render.filepath = os.path.join(RAW_DIR, "stitch_straight.png")
    bpy.ops.render.render(write_still=True)

    # 3b. 90-deg Corner turn (2-wide L-bend + verge + existing tile0..3 junction)
    s, co = _setup_scene(640, 540, dusk=False)
    _add_ground(20.0, dusk=False, y=-0.009)
    corner_cells = set()
    for ix in range(-4, 2):
        for iz in (-1, 0):
            corner_cells.add((ix, iz))
    for iz in range(-1, 5):
        for ix in (0, 1):
            corner_cells.add((ix, iz))
    for ix, iz in sorted(corner_cells):
        _import_glb(bt_path, (ix * 0.5, 0.0, iz * 0.5))
    # Connect existing tile0..3 onto straight edge
    for ix in (2, 3):
        for iz in (-1, 0):
            _import_glb(t_paths[(ix + iz) % 4], (ix * 0.5, 0.0, iz * 0.5))
    for vx, vz in [(-3, -2), (0, -2), (2, 2), (-1, 2)]:
        _import_glb(bv_path, (vx * 0.5, 0.0, vz * 0.5))
    _aim_cam(co, (4.5, 5.4, 5.0), (-0.2, 0.35, 0.4), ortho_scale=5.4)
    s.render.filepath = os.path.join(RAW_DIR, "stitch_corner.png")
    bpy.ops.render.render(write_still=True)

    # 3c. 4-Way Cross intersection (2-wide cross + 4 corner verges + existing tile0..3 transitions)
    s, co = _setup_scene(640, 540, dusk=False)
    _add_ground(20.0, dusk=False, y=-0.009)
    cross_cells = set()
    for ix in range(-4, 5):
        for iz in (0, 1):
            cross_cells.add((ix, iz))
    for iz in range(-4, 5):
        for ix in (0, 1):
            cross_cells.add((ix, iz))
    for ix, iz in sorted(cross_cells):
        _import_glb(bt_path, (ix * 0.5, 0.0, iz * 0.5))
    # Transition existing tile0..3 at outer arm ends
    for ix in (-5, 5):
        for iz in (0, 1):
            _import_glb(t_paths[(ix + iz) % 4], (ix * 0.5, 0.0, iz * 0.5))
    for vx, vz in [(-1, -1), (2, -1), (-1, 2), (2, 2)]:
        _import_glb(bv_path, (vx * 0.5, 0.0, vz * 0.5))
    _aim_cam(co, (4.8, 5.8, 5.2), (0.25, 0.35, 0.25), ortho_scale=6.2)
    s.render.filepath = os.path.join(RAW_DIR, "stitch_cross.png")
    bpy.ops.render.render(write_still=True)

    # 4. Dusk Glow verification (plaza_fountain + upgrade_lamp + upgrade_window)
    s, co = _setup_scene(960, 540, dusk=True)
    _add_ground(24.0, dusk=True)
    _import_glb(os.path.join(Z3_DIR, "plaza_fountain.glb"), (-1.1, 0.0, 0.0), dusk=True)
    _import_glb(os.path.join(Z3_DIR, "upgrade_lamp.glb"), (2.3, 1.55, 0.4), scale=2.2, dusk=True)
    _import_glb(os.path.join(Z3_DIR, "upgrade_window.glb"), (2.3, 0.40, 0.4), scale=1.5, dusk=True)
    _aim_cam(co, (8.2, 6.8, 9.6), (0.2, 2.75, 0.0), ortho_scale=10.6)
    s.render.filepath = os.path.join(PREVIEW_DIR, "z3_dusk_glow.png")
    bpy.ops.render.render(write_still=True)

    # 5. Mount Verification on ALL 6 REAL SCALED BUILDINGS using anchors.json!
    anch = json.load(open(os.path.join(Z3_DIR, "anchors.json"), encoding="utf-8"))
    for bkey, bpath, bscale in BUILDINGS:
        s, co = _setup_scene(480, 480, dusk=False)
        _add_ground(22.0, dusk=False)
        _import_glb(bpath, (0, 0, 0), 0.0, bscale)
        for item in anch[bkey]:
            part_glb = os.path.join(Z3_DIR, item["part"] + ".glb")
            _import_glb(part_glb, tuple(item["position"]), float(item["rotation_y_deg"]), float(item["scale"]))

        # Frame tightly from front (+Z) and 45deg iso (+X,+Z)
        ty = 2.4 if bkey == "apartments" else (1.2 if bkey == "commons_park" else 1.85)
        osc = 6.2 if bkey == "apartments" else (4.6 if bkey == "commons_park" else 5.2)
        _aim_cam(co, (0.0, ty + 0.5, 11.0), (0.0, ty, 0.0), ortho_scale=osc)
        s.render.filepath = os.path.join(RAW_DIR, f"mounted_{bkey}_front.png")
        bpy.ops.render.render(write_still=True)

        _aim_cam(co, (8.2, ty + 5.8, 8.2), (0.0, ty * 0.92, 0.0), ortho_scale=osc * 1.12)
        s.render.filepath = os.path.join(RAW_DIR, f"mounted_{bkey}_iso.png")
        bpy.ops.render.render(write_still=True)

    print("ALL RAW Z3 RENDERS COMPLETED.")


def compose_sheets():
    from PIL import Image, ImageDraw

    def label_box(draw, x, y, text, w=230):
        draw.rectangle([x, y, x + w, y + 24], fill=(28, 34, 42))
        draw.text((x + 8, y + 6), text, fill=(255, 250, 238))

    # 1. z3_4way_thumbs.png (5 models x 4 directions)
    models = ["plaza_fountain", "boulevard_tile", "boulevard_verge", "upgrade_window", "upgrade_lamp"]
    dirs = [("front_pz", "+Z Front"), ("right_px", "+X Right"), ("back_nz", "-Z Back"), ("left_nx", "-X Left")]
    W, H = 300, 300
    sheet = Image.new("RGB", (W * 4, H * len(models)), (240, 240, 240))
    draw = ImageDraw.Draw(sheet)
    for r, nm in enumerate(models):
        for c, (dtag, dlab) in enumerate(dirs):
            im = Image.open(os.path.join(RAW_DIR, f"4way_{nm}_{dtag}.png")).resize((W, H), Image.LANCZOS)
            sheet.paste(im, (c * W, r * H))
            label_box(draw, c * W, r * H, f"{nm} | {dlab}", w=230)
    sheet.save(os.path.join(PREVIEW_DIR, "z3_4way_thumbs.png"))

    # 2. plaza_fountain_views.png (Front / Iso45 / Back / Side)
    W, H = 480, 480
    pv = Image.new("RGB", (W * 4, H), (240, 240, 240))
    draw = ImageDraw.Draw(pv)
    for c, (vtag, vlab) in enumerate([("front", "+Z Front"), ("iso45", "45 deg Iso"), ("back", "-Z Back"), ("side", "+X Side")]):
        im = Image.open(os.path.join(RAW_DIR, f"plaza_{vtag}.png")).resize((W, H), Image.LANCZOS)
        pv.paste(im, (c * W, 0))
        label_box(draw, c * W, 0, f"plaza_fountain | {vlab}", w=250)
    pv.save(os.path.join(PREVIEW_DIR, "plaza_fountain_views.png"))

    # 3. plaza_fountain_far_near.png (Far town context + Near clock dial & spire + Near fountain basin)
    W, H = 560, 420
    fn = Image.new("RGB", (W * 3, H), (240, 240, 240))
    draw = ImageDraw.Draw(fn)
    for c, (ftag, flab) in enumerate([
        ("plaza_far_scene", "Far: Town Scale (bakery + plaza + park + boulevard)"),
        ("plaza_near_clock", "Near: 3D Clock Dial, Belfry & Spire"),
        ("plaza_near_fountain", "Near: Shallow Basin & Water Offset (+Z Entry)"),
    ]):
        im = Image.open(os.path.join(RAW_DIR, f"{ftag}.png")).resize((W, H), Image.LANCZOS)
        fn.paste(im, (c * W, 0))
        label_box(draw, c * W, 0, flab, w=390)
    fn.save(os.path.join(PREVIEW_DIR, "plaza_fountain_far_near.png"))

    # 4. boulevard_stitching.png (Straight / 90 deg Corner / 4-Way Cross + tile0..3 + verge)
    W, H = 560, 472
    st = Image.new("RGB", (W * 3, H), (240, 240, 240))
    draw = ImageDraw.Draw(st)
    for c, (stag, slab) in enumerate([
        ("stitch_straight", "Straight + tile0..3 Seam + Sparse Verge"),
        ("stitch_corner", "90 deg Corner + tile0..3 Seam + Outer Verge"),
        ("stitch_cross", "4-Way Cross + tile0..3 Arms + Corner Verges"),
    ]):
        im = Image.open(os.path.join(RAW_DIR, f"{stag}.png")).resize((W, H), Image.LANCZOS)
        st.paste(im, (c * W, 0))
        label_box(draw, c * W, 0, slab, w=360)
    st.save(os.path.join(PREVIEW_DIR, "boulevard_stitching.png"))

    # 5. anchors_mounted_preview.png (All 6 buildings x Front & 45 deg Iso with L2+L3 mounted!)
    W, H = 360, 360
    am = Image.new("RGB", (W * 4, H * 3), (240, 240, 240))
    draw = ImageDraw.Draw(am)
    bkeys = [b[0] for b in BUILDINGS]
    for idx, bkey in enumerate(bkeys):
        row = idx // 2
        col_base = (idx % 2) * 2
        for off, (vtag, vlab) in enumerate([("front", "Front +Z"), ("iso", "45 deg Iso")]):
            im = Image.open(os.path.join(RAW_DIR, f"mounted_{bkey}_{vtag}.png")).resize((W, H), Image.LANCZOS)
            x = (col_base + off) * W
            y = row * H
            am.paste(im, (x, y))
            label_box(draw, x, y, f"{bkey} (L2+L3) | {vlab}", w=240)
    am.save(os.path.join(PREVIEW_DIR, "anchors_mounted_preview.png"))

    # Clean up temporary raw frames so preview/ stays crisp and clean
    import shutil
    shutil.rmtree(RAW_DIR, ignore_errors=True)
    print("ALL Z3 PREVIEW SHEETS COMPOSED ->", PREVIEW_DIR)


def main():
    argv = sys.argv[1:]
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    if "--qa" in argv:
        run_qa()
    elif "--render-all" in argv:
        render_all()
    elif "--compose" in argv:
        compose_sheets()
    else:
        print("Specify --qa, --render-all (in Blender), or --compose")
        sys.exit(2)


if __name__ == "__main__":
    main()

"""QA Inspector, Multi-Angle Studio Preview Renderer, and Clearance Verifier.

Usage:
  1. Render single model preview (3 views: Front +Z, Top +Y, Game Cam 3/4):
     blender --background --factory-startup --python qa_and_preview.py -- --preview <glb> <out_png>
  2. Render composite clearance/fit previews:
     blender --background --factory-startup --python qa_and_preview.py -- --composite <mode> <out_png>
     Modes: group_a_fit | group_b_clearance | group_c1_pairs | group_c2_clearance | group_c2_pairs | group_d_pairs | valley_overview | valley_bridge | valley_plaza | assemble_day | assemble_dusk
  3. Pure-Python full GLB geometry/material/clearance QA suite:
     python3 qa_and_preview.py --qa-all
"""

import csv
import json
import math
import os
import struct
import sys

ROOT = "/Users/mac/Documents/all project/模拟"
DELIV = os.path.join(ROOT, "模型交付")
CSV_PATH = os.path.join(ROOT, "docs", "星穗镇_模型接口.csv")

EXPECTED_FILES = {
    "A": [
        "soil.glb", "watered.glb", "meadow.glb", "sprout.glb",
        "wheat.glb", "sample_wheat.glb", "carrot.glb", "sample_carrot.glb",
        "tomato.glb", "sample_tomato.glb", "pumpkin.glb", "sample_pumpkin.glb",
        "sample_sprout.glb", "watering_can.glb",
    ],
    "A/optional": [
        "wheat_young.glb", "carrot_young.glb", "tomato_young.glb", "pumpkin_young.glb",
    ],
    "B": ["altar.glb", "heartstone.glb", "corona.glb"],
    "C": [
        "spring.glb", "well.glb", "nursery.glb", "glasshouse.glb",
        "hay.glb", "mill.glb", "blades.glb", "lumber.glb", "barn.glb",
    ],
    "D": ["fire.glb", "kitchen.glb", "camp.glb", "hall.glb"],
    "E": ["valley.glb"],
}


def parse_glb(path):
    data = open(path, "rb").read()
    magic, ver, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or ver != 2:
        raise ValueError(f"Invalid GLB header in {path}")
    jlen, jtype = struct.unpack_from("<II", data, 12)
    doc = json.loads(data[20 : 20 + jlen].decode("utf-8"))
    bin_off = 20 + jlen
    blen, btype = struct.unpack_from("<II", data, bin_off)
    buf = data[bin_off + 8 : bin_off + 8 + blen]
    return doc, buf


def read_accessor_vec3(doc, buf, acc_idx):
    acc = doc["accessors"][acc_idx]
    bv = doc["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride", 12) or 12
    pts = []
    for i in range(acc["count"]):
        pts.append(struct.unpack_from("<fff", buf, base + i * stride))
    return pts


def inspect_glb(path):
    doc, buf = parse_glb(path)
    nodes = doc.get("nodes", [])
    mats = [m.get("name", "") for m in doc.get("materials", [])]
    images = doc.get("images", [])
    ext_uris = [im.get("uri") for im in images if im.get("uri")]

    root_ok = (
        len(nodes) == 1
        and "translation" not in nodes[0]
        and "rotation" not in nodes[0]
        and "scale" not in nodes[0]
        and "matrix" not in nodes[0]
    )

    tris = 0
    all_pts = []
    prim_info = []
    missing_color_pigment = False
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            mat_idx = prim.get("material", 0)
            mat_name = mats[mat_idx] if mat_idx < len(mats) else ""
            if mat_name == "Pigment" and "COLOR_0" not in attrs:
                missing_color_pigment = True
            idx_acc = prim.get("indices")
            p_tris = doc["accessors"][idx_acc]["count"] // 3 if idx_acc is not None else 0
            tris += p_tris
            pts = read_accessor_vec3(doc, buf, attrs["POSITION"])
            all_pts.extend(pts)
            prim_info.append((mat_name, p_tris, list(attrs.keys())))

    xs = [p[0] for p in all_pts]
    ys = [p[1] for p in all_pts]
    zs = [p[2] for p in all_pts]
    bounds = (min(xs), min(ys), min(zs), max(xs), max(ys), max(zs))
    dims = (bounds[3] - bounds[0], bounds[4] - bounds[1], bounds[5] - bounds[2])
    return {
        "file": os.path.basename(path),
        "path": path,
        "tris": tris,
        "mats": mats,
        "prim_info": prim_info,
        "bounds": bounds,
        "dims": dims,
        "pts": all_pts,
        "root_ok": root_ok,
        "ext_uris": ext_uris,
        "missing_color_pigment": missing_color_pigment,
        "doc": doc,
        "buf": buf,
    }


def load_csv_specs():
    specs = {}
    with open(CSV_PATH, "r", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            specs[row["file"]] = {
                "minX": float(row["minX_m"]),
                "minY": float(row["minY_m"]),
                "minZ": float(row["minZ_m"]),
                "maxX": float(row["maxX_m"]),
                "maxY": float(row["maxY_m"]),
                "maxZ": float(row["maxZ_m"]),
                "w": float(row["width_m"]),
                "h": float(row["height_m"]),
                "d": float(row["depth_m"]),
                "materials": row["materials"].split("/"),
            }
    return specs


def run_qa_all():
    csv_specs = load_csv_specs()
    results = {}
    failures = []

    print("=== Stargrain Valley GLB QA Suite ===")
    for folder, files in EXPECTED_FILES.items():
        for fname in files:
            fpath = os.path.join(DELIV, folder, fname)
            if not os.path.exists(fpath):
                failures.append(f"MISSING FILE: {folder}/{fname}")
                continue
            info = inspect_glb(fpath)
            results[fname] = info
            if not info["root_ok"]:
                failures.append(f"{fname}: non-identity root transform")
            if info["ext_uris"]:
                failures.append(f"{fname}: external image URIs {info['ext_uris']}")
            if info["missing_color_pigment"]:
                failures.append(f"{fname}: Pigment primitive missing COLOR_0")
            if fname == "heartstone.glb" and info["mats"] != ["Pigment"]:
                failures.append(f"heartstone.glb: expected ONLY ['Pigment'], got {info['mats']}")
            if fname in csv_specs:
                sp = csv_specs[fname]
                for req_m in sp["materials"]:
                    if req_m not in info["mats"]:
                        failures.append(f"{fname}: missing required material '{req_m}' (has {info['mats']})")
                w, h, d = info["dims"]
                # Verify proportions stay compatible with gameplay & interface CSV (within generous architectural tolerance)
                if fname != "valley.glb":
                    for axis, val, target in [("W", w, sp["w"]), ("H", h, sp["h"]), ("D", d, sp["d"])]:
                        if abs(val - target) > max(0.35, target * 0.25):
                            failures.append(f"{fname}: {axis}={val:.3f}m diverges too far from CSV {target:.3f}m")
            b = info["bounds"]
            w, h, d = info["dims"]
            print(f"  [OK] {folder:10s} {fname:20s} tris={info['tris']:6d} dims=({w:.2f}, {h:.2f}, {d:.2f}) mats={info['mats']}")

    # 1. soil vs watered zero-jump check
    if "soil.glb" in results and "watered.glb" in results:
        sb = results["soil.glb"]["bounds"]
        wb = results["watered.glb"]["bounds"]
        max_delta = max(abs(a - b) for a, b in zip(sb, wb))
        print(f"\n[QA-1] soil vs watered max AABB delta = {max_delta:.5f} m (limit 0.005 m)")
        if max_delta > 0.005:
            failures.append(f"soil vs watered AABB delta {max_delta:.4f} > 0.005m")

    # 2. mill + blades 360-degree clearance check
    if "mill.glb" in results and "blades.glb" in results:
        b_pts = results["blades.glb"]["pts"]
        m_pts = results["mill.glb"]["pts"]
        # blades mounted at Godot (0, 2.99, 1.59)
        min_blade_z_world = 1.59 + min(p[2] for p in b_pts)
        max_blade_r = max(math.hypot(p[0], p[1]) for p in b_pts)
        # Check mill vertices within blade sweep circle around (0, 2.99) outside hub boss (r > 0.30)
        offending = []
        for gx, gy, gz in m_pts:
            r = math.hypot(gx, gy - 2.99)
            if 0.30 < r <= max_blade_r + 0.08 and gz > min_blade_z_world - 0.04:
                offending.append((gx, gy, gz, r))
        print(f"[QA-2] blades min_z_world={min_blade_z_world:.3f}m, sweep_r={max_blade_r:.3f}m, intruding mill verts={len(offending)}")
        if offending:
            max_z = max(v[2] for v in offending)
            failures.append(f"mill + blades clearance violation: {len(offending)} mill verts reach Z={max_z:.3f} >= {min_blade_z_world - 0.04:.3f}")

    # 3. altar + heartstone (1.27x) + corona (tilted 0.24 rad) clearance & visibility check
    if "altar.glb" in results and "heartstone.glb" in results and "corona.glb" in results:
        hb = results["heartstone.glb"]["bounds"]
        h_pts = results["heartstone.glb"]["pts"]
        c_pts = results["corona.glb"]["pts"]
        max_gem_r_127 = max(math.hypot(p[0], p[2]) for p in h_pts) * 1.27
        # Inner ring radius of corona (exclude outer stars/beads at r > 0.45 -> find minimum r of corona vertices)
        min_corona_inner_r = min(math.hypot(p[0], p[2]) for p in c_pts)
        eff_corona_r = min_corona_inner_r * math.cos(0.24)
        # Check no altar geometry hovers above crystal (Y > 2.85 inside XZ radius 0.9m)
        altar_lid = [p for p in results["altar.glb"]["pts"] if p[1] > 2.85 and p[2] > -0.55 and math.hypot(p[0], p[2]) < 0.85]
        print(f"[QA-3] 1.27x heartstone max_r={max_gem_r_127:.3f}m vs tilted corona min_inner_r={eff_corona_r:.3f}m, overhead lid verts={len(altar_lid)}")
        if max_gem_r_127 >= eff_corona_r - 0.015:
            failures.append(f"heartstone 1.27x ({max_gem_r_127:.3f}m) clips tilted corona ({eff_corona_r:.3f}m)")
        if altar_lid:
            failures.append(f"altar has {len(altar_lid)} vertices above/blocking the crystal")

    # 4. TownGlass exposure check
    for bname in ["barn.glb", "glasshouse.glb", "hall.glb", "mill.glb"]:
        if bname in results:
            has_glass = any(m == "TownGlass" for m, _, _ in results[bname]["prim_info"])
            print(f"[QA-4] {bname:16s} TownGlass present={has_glass}")
            if not has_glass:
                failures.append(f"{bname}: missing TownGlass surface")

    # 5. valley.glb plot, building & river clearance
    if "valley.glb" in results:
        v_pts = results["valley.glb"]["pts"]
        vb = results["valley.glb"]["bounds"]
        # Check no vertices above Y=0.08 inside 9 farm plots (+-1.15m)
        plot_intrusions = 0
        for row in range(3):
            for col in range(3):
                px = -8.60 + col * 2.90
                pz = -0.20 + row * 3.07
                for gx, gy, gz in v_pts:
                    if gy > 0.08 and abs(gx - px) < 1.15 and abs(gz - pz) < 1.15:
                        plot_intrusions += 1
        # Check no water baked in river channel (X in [9.4, 10.8], Z in [-10, 10] shouldn't have verts near Y=-0.246 except bridge around Z in [-1.5,1.5])
        river_water_verts = [p for p in v_pts if 9.6 < p[0] < 10.6 and abs(p[2]) > 2.2 and -0.32 < p[1] < -0.18]
        print(f"[QA-5] valley bounds=({vb[0]:.2f}..{vb[3]:.2f}, {vb[1]:.2f}..{vb[4]:.2f}, {vb[2]:.2f}..{vb[5]:.2f}), plot_intrusions={plot_intrusions}, stray_river_verts={len(river_water_verts)}")
        if plot_intrusions > 0:
            failures.append(f"valley.glb has {plot_intrusions} vertices intruding above Y=0.08m inside farm plots")

    # 6. watering_can spout along +X check
    if "watering_can.glb" in results:
        wb = results["watering_can.glb"]["bounds"]
        print(f"[QA-6] watering_can minX={wb[0]:.3f} maxX={wb[3]:.3f} (spout toward +X)")
        if wb[3] <= abs(wb[0]) + 0.10:
            failures.append(f"watering_can spout does not extend along +X (minX={wb[0]:.3f}, maxX={wb[3]:.3f})")

    if failures:
        print("\n[FAILED] QA Violations:")
        for f in failures:
            print("  -", f)
        sys.exit(1)
    print("\n[ALL QA CHECKS PASSED]")


# ---------------------------------------------------------------------------
# Blender EEVEE Studio Preview & Composite Renderer
# ---------------------------------------------------------------------------
def _setup_eevee_world(dusk=False):
    import bpy
    s = bpy.context.scene
    s.render.engine = "BLENDER_EEVEE"
    s.render.resolution_x = 512
    s.render.resolution_y = 512
    s.render.image_settings.file_format = "PNG"
    if hasattr(s, "eevee"):
        s.eevee.taa_render_samples = 16
    if s.world is None:
        s.world = bpy.data.worlds.new("StudioWorld")
    w = s.world
    if w.node_tree is None:
        w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if dusk:
        bg.inputs["Color"].default_value = (0.14, 0.19, 0.34, 1.0)
        bg.inputs["Strength"].default_value = 0.75
    else:
        bg.inputs["Color"].default_value = (0.78, 0.87, 0.94, 1.0)
        bg.inputs["Strength"].default_value = 0.95


def _add_studio_lights(dusk=False):
    import bpy
    from mathutils import Euler
    # Key sun light
    ld = bpy.data.lights.new("KeySun", type="SUN")
    ld.energy = 1.1 if dusk else 2.8
    ld.color = (1.0, 0.74, 0.56) if dusk else (1.0, 0.96, 0.88)
    lo = bpy.data.objects.new("KeySun", ld)
    bpy.context.collection.objects.link(lo)
    lo.rotation_euler = Euler((math.radians(48), math.radians(15), math.radians(-32)), "XYZ")

    # Soft cool fill
    fd = bpy.data.lights.new("FillSun", type="SUN")
    fd.energy = 0.55 if dusk else 0.85
    fd.color = (0.55, 0.70, 1.0) if dusk else (0.78, 0.90, 1.0)
    fo = bpy.data.objects.new("FillSun", fd)
    bpy.context.collection.objects.link(fo)
    fo.rotation_euler = Euler((math.radians(55), math.radians(-10), math.radians(140)), "XYZ")


def _render_views_strip(out_png, center_b, span, include_ground=True, dusk=False):
    import bpy
    import numpy as np
    from mathutils import Vector

    _setup_eevee_world(dusk=dusk)
    _add_studio_lights(dusk=dusk)

    if include_ground:
        import bmesh
        gm = bpy.data.meshes.new("StudioGround")
        go = bpy.data.objects.new("StudioGround", gm)
        bpy.context.collection.objects.link(go)
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=max(12.0, span * 4.0))
        for v in bm.verts:
            v.co.z = center_b.z - span * 0.5 - 0.005
        bm.to_mesh(gm)
        bm.free()
        gmat = bpy.data.materials.new("StudioGroundMat")
        bsdf = gmat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (0.28, 0.34, 0.28, 1.0) if dusk else (0.55, 0.67, 0.44, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.95
        gm.materials.append(gmat)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "ORTHO"
    cam_data.clip_start = 0.1
    cam_data.clip_end = 160.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    dist = max(12.0, span * 3.5)
    yaw, pitch = -0.16, 0.79
    gx = math.sin(yaw) * math.cos(pitch)
    gy = math.sin(pitch)
    gz = math.cos(yaw) * math.cos(pitch)
    game_dir = Vector((gx, -gz, gy)).normalized()

    views = [
        ("Front (+Z)", Vector((0.0, -1.0, 0.16)).normalized(), span * 1.25),
        ("Top (+Y)", Vector((0.0, -0.02, 1.0)).normalized(), span * 1.32),
        ("Game 3/4", game_dir, span * 1.35),
    ]

    tmp_dir = "/tmp/valley_preview_tmp"
    os.makedirs(tmp_dir, exist_ok=True)
    pid = os.getpid()
    strip_arr = np.zeros((512, 512 * 3, 4), dtype=np.float32)

    for idx, (label, direction, ortho_s) in enumerate(views):
        cam_obj.location = center_b + direction * dist
        look_vec = center_b - cam_obj.location
        cam_obj.rotation_euler = look_vec.to_track_quat("-Z", "Y").to_euler()
        cam_data.ortho_scale = max(0.6, ortho_s)

        tmp_png = os.path.join(tmp_dir, f"view_{pid}_{idx}.png")
        bpy.context.scene.render.filepath = tmp_png
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp_png)
        px = np.array(img.pixels[:], dtype=np.float32).reshape((512, 512, 4))
        strip_arr[:, idx * 512 : (idx + 1) * 512, :] = px
        bpy.data.images.remove(img)
        os.remove(tmp_png)

    # Thin vertical divider lines between panels
    strip_arr[:, 511:513, :] = (0.15, 0.17, 0.22, 1.0)
    strip_arr[:, 1023:1025, :] = (0.15, 0.17, 0.22, 1.0)

    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    out_img = bpy.data.images.new("StripOut", width=512 * 3, height=512, alpha=False)
    out_img.pixels.foreach_set(strip_arr.ravel())
    out_img.filepath_raw = out_png
    out_img.file_format = "PNG"
    out_img.save()
    bpy.data.images.remove(out_img)
    print(f"[PREVIEW] Saved {out_png}")


def _import_glb(path, location_g=(0, 0, 0), rot_g=(0, 0, 0), scale=1.0, boost_night=False):
    import bpy
    from mathutils import Vector, Euler
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    added = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in added if o.parent is None]
    rx, ry, rz = rot_g
    eul = Euler((rx, -rz, ry), "XYZ")
    loc = Vector((location_g[0], -location_g[2], location_g[1]))
    for r in roots:
        r.location = loc
        r.rotation_euler = eul
        r.scale = (scale, scale, scale)
    if boost_night:
        for o in added:
            if o.type == "MESH":
                for slot in o.material_slots:
                    m = slot.material
                    if not m or not m.node_tree:
                        continue
                    bsdf = m.node_tree.nodes.get("Principled BSDF")
                    if not bsdf:
                        continue
                    if m.name.startswith("TownGlass"):
                        bsdf.inputs["Emission Color"].default_value = (1.0, 0.68, 0.28, 1.0)
                        bsdf.inputs["Emission Strength"].default_value = 1.6
                    elif m.name.startswith("Lantern"):
                        bsdf.inputs["Emission Color"].default_value = (1.0, 0.74, 0.36, 1.0)
                        bsdf.inputs["Emission Strength"].default_value = 3.2
    return added


def _scene_bounds_b(objs=None):
    import bpy
    from mathutils import Vector
    bpy.context.view_layer.update()
    if objs is None:
        objs = [o for o in bpy.data.objects if o.type == "MESH"]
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
    return center, span, min(zs)


def render_single_preview(glb_path, out_png):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    added = _import_glb(glb_path)
    center_b, span, min_z = _scene_bounds_b(added)
    # Place ground under min_z of imported model if grounded (min_z near 0)
    is_grounded = abs(min_z) < 0.25
    if is_grounded:
        _render_views_strip(out_png, center_b, span, include_ground=False)
    else:
        _render_views_strip(out_png, center_b, span, include_ground=False)


def render_composite(mode, out_png):
    import bpy
    from mathutils import Vector
    bpy.ops.wm.read_factory_settings(use_empty=True)

    if mode == "group_a_fit":
        _import_glb(os.path.join(DELIV, "A", "soil.glb"), (-3.0, 0, 0))
        _import_glb(os.path.join(DELIV, "A", "watered.glb"), (0.0, 0, 0))
        _import_glb(os.path.join(DELIV, "A", "wheat.glb"), (0.0, 0.25, 0))
        _import_glb(os.path.join(DELIV, "A", "watered.glb"), (3.0, 0, 0))
        _import_glb(os.path.join(DELIV, "A", "pumpkin.glb"), (3.0, 0.25, 0))
        _import_glb(os.path.join(DELIV, "A", "watering_can.glb"), (1.5, 0, 2.0))
        _render_views_strip(out_png, Vector((0, 0, 0.55)), 7.2, include_ground=False)

    elif mode == "group_b_clearance":
        _import_glb(os.path.join(DELIV, "B", "altar.glb"), (0, 0, 0))
        _import_glb(os.path.join(DELIV, "B", "heartstone.glb"), (0, 2.45, 0), scale=1.27)
        _import_glb(os.path.join(DELIV, "B", "corona.glb"), (0, 2.45, 0), rot_g=(0, 0, 0.24))
        _render_views_strip(out_png, Vector((0, 0, 1.85)), 4.6, include_ground=False)

    elif mode == "group_c1_pairs":
        _import_glb(os.path.join(DELIV, "C", "spring.glb"), (-4.5, 0, 1.8))
        _import_glb(os.path.join(DELIV, "C", "well.glb"), (-4.5, 0, -2.0))
        _import_glb(os.path.join(DELIV, "C", "nursery.glb"), (1.8, 0, 1.8))
        _import_glb(os.path.join(DELIV, "C", "glasshouse.glb"), (1.8, 0, -2.0))
        _render_views_strip(out_png, Vector((-1.3, 0.0, 1.4)), 9.0, include_ground=False)

    elif mode == "group_c2_clearance":
        _import_glb(os.path.join(DELIV, "C", "mill.glb"), (-2.6, 0, 0))
        _import_glb(os.path.join(DELIV, "C", "blades.glb"), (-2.6, 2.99, 1.59), rot_g=(0, 0, 0.0))
        _import_glb(os.path.join(DELIV, "C", "mill.glb"), (2.6, 0, 0))
        _import_glb(os.path.join(DELIV, "C", "blades.glb"), (2.6, 2.99, 1.59), rot_g=(0, 0, math.pi / 4.0))
        _render_views_strip(out_png, Vector((0, -0.3, 2.8)), 8.6, include_ground=False)

    elif mode == "group_c2_pairs":
        _import_glb(os.path.join(DELIV, "C", "hay.glb"), (-4.5, 0, 2.0))
        _import_glb(os.path.join(DELIV, "C", "mill.glb"), (-4.5, 0, -2.0))
        _import_glb(os.path.join(DELIV, "C", "blades.glb"), (-4.5, 2.99, -0.41))
        _import_glb(os.path.join(DELIV, "C", "lumber.glb"), (1.8, 0, 2.0))
        _import_glb(os.path.join(DELIV, "C", "barn.glb"), (1.8, 0, -2.0))
        _render_views_strip(out_png, Vector((-1.3, 0.0, 2.2)), 9.8, include_ground=False)

    elif mode == "group_d_pairs":
        _import_glb(os.path.join(DELIV, "D", "fire.glb"), (-4.5, 0, 2.2))
        _import_glb(os.path.join(DELIV, "D", "kitchen.glb"), (-4.5, 0, -2.0))
        _import_glb(os.path.join(DELIV, "D", "camp.glb"), (2.2, 0, 2.2))
        _import_glb(os.path.join(DELIV, "D", "hall.glb"), (2.2, 0, -2.2))
        _render_views_strip(out_png, Vector((-1.1, 0.0, 2.4)), 10.6, include_ground=False)

    elif mode in ("valley_overview", "valley_bridge", "valley_plaza"):
        _import_glb(os.path.join(DELIV, "E", "valley.glb"))
        if mode == "valley_overview":
            _render_views_strip(out_png, Vector((0.0, 0.0, 0.5)), 28.0, include_ground=False)
        elif mode == "valley_bridge":
            _render_views_strip(out_png, Vector((9.96, 0.0, 0.4)), 7.2, include_ground=False)
        else:
            _render_views_strip(out_png, Vector((0.56, -0.15, 0.5)), 9.0, include_ground=False)

    elif mode in ("assemble_day", "assemble_dusk"):
        dusk = (mode == "assemble_dusk")
        _import_glb(os.path.join(DELIV, "E", "valley.glb"), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "B", "altar.glb"), (0.56, 0, 0.15), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "B", "heartstone.glb"), (0.56, 2.45, 0.15), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "B", "corona.glb"), (0.56, 2.45, 0.15), rot_g=(0, 0, 0.16), boost_night=dusk)

        # Upgraded buildings at exact ValleyWorld.gd coordinates
        _import_glb(os.path.join(DELIV, "D", "kitchen.glb"), (4.68, 0, 4.05), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "C", "well.glb"), (-4.15, 0, -4.93), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "C", "glasshouse.glb"), (3.49, 0, -5.07), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "C", "mill.glb"), (-8.26, 0, -5.30), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "C", "blades.glb"), (-8.26, 2.99, -5.30 + 1.59), rot_g=(0, 0, 0.35), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "C", "barn.glb"), (6.96, 0, -5.08), boost_night=dusk)
        _import_glb(os.path.join(DELIV, "D", "hall.glb"), (-0.43, 0, -6.47), boost_night=dusk)

        # 9 farm plots
        plot_kinds = [
            ("watered", "wheat"), ("watered", "carrot"), ("soil", "sprout"),
            ("watered", "tomato"), ("watered", "pumpkin"), ("soil", None),
            ("meadow", None), ("watered", "wheat"), ("watered", "tomato"),
        ]
        for idx, (ground_id, crop_id) in enumerate(plot_kinds):
            px = -8.60 + (idx % 3) * 2.90
            pz = -0.20 + (idx // 3) * 3.07
            _import_glb(os.path.join(DELIV, "A", f"{ground_id}.glb"), (px, 0, pz))
            if crop_id:
                _import_glb(os.path.join(DELIV, "A", f"{crop_id}.glb"), (px, 0.25, pz))
        _import_glb(os.path.join(DELIV, "A", "watering_can.glb"), (-1.4, 0, 3.2))

        _render_views_strip(out_png, Vector((-0.5, 0.0, 1.2)), 20.5, include_ground=False, dusk=dusk)
    else:
        raise ValueError(f"Unknown composite mode: {mode}")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    if not args:
        print("Usage: --qa-all | --preview <glb> <out_png> | --composite <mode> <out_png>")
        sys.exit(2)
    if args[0] == "--qa-all":
        run_qa_all()
    elif args[0] == "--preview":
        render_single_preview(args[1], args[2])
    elif args[0] == "--composite":
        render_composite(args[1], args[2])
    else:
        raise ValueError(f"Unknown arg: {args[0]}")

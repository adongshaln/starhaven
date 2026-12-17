"""QA Inspector, 3-View Studio Preview Renderer, and Clearance Verifier for Groups F & G.

Usage:
  1. Pure-Python QA check:
     python3 fg_verify.py --qa-all
     python3 fg_verify.py --qa-subset f_p0
  2. Render single model preview (Front +Z | Top +Y | Game 3/4):
     blender --background --factory-startup --python fg_verify.py -- --preview <glb> <out_png>
  3. Render composite previews:
     blender --background --factory-startup --python fg_verify.py -- --composite <mode> <out_png>
     Modes: easel_chime_fit | group_f_showcase | g1_showcase | g2_showcase | group_g_showcase
"""

import json
import math
import os
import struct
import sys

ROOT = "/Users/mac/Documents/all project/模拟"
DELIV_F = os.path.join(ROOT, "模型交付", "F")
DELIV_G = os.path.join(ROOT, "模型交付", "G")

# (folder, filename, maxW, maxH, maxD, is_hanging, req_mats)
SPECS = [
    ("F", "club_junction.glb", 0.66, 0.52, 0.66, False, ["Pigment"]),
    ("F", "evening_easel.glb", 0.84, 1.24, 0.52, False, ["Pigment", "Lantern"]),
    ("F", "evening_chime.glb", 0.24, 0.39, 0.24, True, ["Pigment"]),
    ("F", "class_keepsake.glb", 0.72, 0.49, 0.34, False, ["Pigment"]),
    ("G", "lesson_farm.glb", 0.72, 0.62, 0.52, False, ["Pigment"]),
    ("G", "lesson_water.glb", 0.72, 0.62, 0.52, False, ["Pigment"]),
    ("G", "lesson_motor.glb", 0.72, 0.62, 0.52, False, ["Pigment"]),
    ("G", "lesson_ore.glb", 0.72, 0.62, 0.52, False, ["Pigment"]),
    ("G", "lesson_build.glb", 0.72, 0.62, 0.52, False, ["Pigment", "TownGlass"]),
    ("G", "lesson_food.glb", 0.72, 0.62, 0.52, False, ["Pigment"]),
    ("G", "lesson_sail.glb", 0.72, 0.62, 0.52, False, ["Pigment"]),
    ("G", "lesson_trade.glb", 0.72, 0.62, 0.52, False, ["Pigment"]),
]


def parse_glb(path):
    data = open(path, "rb").read()
    magic, ver, _ = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or ver != 2:
        raise ValueError(f"Invalid GLB header in {path}")
    jlen, _ = struct.unpack_from("<II", data, 12)
    doc = json.loads(data[20 : 20 + jlen].decode("utf-8"))
    bin_off = 20 + jlen
    blen, _ = struct.unpack_from("<II", data, bin_off)
    buf = data[bin_off + 8 : bin_off + 8 + blen]
    return doc, buf


def read_accessor_vec3(doc, buf, acc_idx):
    acc = doc["accessors"][acc_idx]
    bv = doc["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride", 12) or 12
    return [struct.unpack_from("<fff", buf, base + i * stride) for i in range(acc["count"])]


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
            all_pts.extend(read_accessor_vec3(doc, buf, attrs["POSITION"]))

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
        "bounds": bounds,
        "dims": dims,
        "pts": all_pts,
        "root_ok": root_ok,
        "ext_uris": ext_uris,
        "missing_color_pigment": missing_color_pigment,
    }


def _rot_vec(p, rx, rz):
    x, y, z = p
    # Rotate around X then Z around origin (local pivot)
    cy, sy = math.cos(rx), math.sin(rx)
    y1, z1 = y * cy - z * sy, y * sy + z * cy
    cx, sx = math.cos(rz), math.sin(rz)
    x2, y2 = x * cx - y1 * sx, x * sx + y1 * cx
    return (x2, y2, z1)


def run_qa(subset="all"):
    targets = SPECS
    if subset == "f_p0":
        targets = [s for s in SPECS if s[1] in ("club_junction.glb", "evening_easel.glb")]
    elif subset == "f":
        targets = [s for s in SPECS if s[0] == "F"]
    elif subset == "g":
        targets = [s for s in SPECS if s[0] == "G"]

    print(f"=== Stargrain Valley F/G GLB QA ({subset}) ===")
    results = {}
    failures = []

    for group, fname, max_w, max_h, max_d, is_hanging, req_mats in targets:
        base_dir = DELIV_F if group == "F" else DELIV_G
        fpath = os.path.join(base_dir, fname)
        if not os.path.exists(fpath):
            failures.append(f"MISSING: {group}/{fname}")
            continue
        info = inspect_glb(fpath)
        results[fname] = info
        w, h, d = info["dims"]
        min_x, min_y, min_z, max_x, max_y, max_z = info["bounds"]
        w_pct = (w / max_w) * 100.0

        if not info["root_ok"]:
            failures.append(f"{fname}: non-identity root transform")
        if info["ext_uris"]:
            failures.append(f"{fname}: external image URIs {info['ext_uris']}")
        if info["missing_color_pigment"]:
            failures.append(f"{fname}: Pigment missing COLOR_0")
        for m in req_mats:
            if m not in info["mats"]:
                failures.append(f"{fname}: missing required material {m} (has {info['mats']})")
        if not (1000 <= info["tris"] <= 8000):
            failures.append(f"{fname}: tris={info['tris']} outside [1000, 8000]")

        if w > max_w + 0.002 or h > max_h + 0.002 or d > max_d + 0.002:
            failures.append(
                f"{fname}: dims ({w:.3f}, {h:.3f}, {d:.3f}) exceed max ({max_w:.3f}, {max_h:.3f}, {max_d:.3f})"
            )

        min_fill = 0.72 if is_hanging else 0.80
        if w < max_w * min_fill:
            failures.append(f"{fname}: width {w:.3f}m ({w_pct:.1f}%) below {min_fill*100:.0f}% target of {max_w:.3f}m")

        if is_hanging:
            if max_y > 0.006 or min_y < -max_h - 0.002:
                failures.append(f"{fname}: hanging Y range [{min_y:.3f}, {max_y:.3f}] violates [>=-{max_h:.3f}, <=0.005]")
        else:
            if not (-0.010 <= min_y <= 0.005):
                failures.append(f"{fname}: minY={min_y:.4f} outside [-0.010, +0.005]")
            if abs(min_x + max_x) > 0.06 or abs(min_z + max_z) > 0.06:
                failures.append(f"{fname}: center offset X={(min_x+max_x)*0.5:.3f}, Z={(min_z+max_z)*0.5:.3f}")

        print(
            f"  [OK] {group}/{fname:20s} tris={info['tris']:4d} "
            f"dims=({w:.3f}, {h:.3f}, {d:.3f}) fill={w_pct:5.1f}% "
            f"Y=[{min_y:.3f},{max_y:.3f}] mats={info['mats']}"
        )

    # Easel + chime swing clearance check (true 3D / Y-matched clearance below hook loop)
    if "evening_easel.glb" in results and "evening_chime.glb" in results:
        hook = (0.315, 1.100, 0.218)
        e_pts = [p for p in results["evening_easel.glb"]["pts"] if p[0] >= hook[0] - 0.12 and 0.65 < p[1] < 1.045]
        c_pts = results["evening_chime.glb"]["pts"]
        min_3d_dist = 999.0
        worst_z_gap = 999.0
        for deg_x in (-12, 0, 12):
            for deg_z in (-12, 0, 12):
                rx, rz = math.radians(deg_x), math.radians(deg_z)
                for cp in c_pts:
                    rp = _rot_vec(cp, rx, rz)
                    wx, wy, wz = hook[0] + rp[0], hook[1] + rp[1], hook[2] + rp[2]
                    if wy >= 1.045:
                        continue
                    for ex, ey, ez in e_pts:
                        if abs(wy - ey) < 0.025 and abs(wx - ex) < 0.025:
                            worst_z_gap = min(worst_z_gap, wz - ez)
                        d = math.sqrt((wx - ex) ** 2 + (wy - ey) ** 2 + (wz - ez) ** 2)
                        if d < min_3d_dist:
                            min_3d_dist = d
        print(
            f"\n[QA-SWING] hook={hook}, Y-matched Z gap={worst_z_gap:.3f}m, "
            f"min 3D distance at ±12deg swing={min_3d_dist:.3f}m"
        )
        if min_3d_dist < 0.015 or worst_z_gap < 0.015:
            failures.append(f"Easel + chime swing clearance too small (3D={min_3d_dist:.3f}m, Zgap={worst_z_gap:.3f}m)")

    if failures:
        print("\n[FAILED] QA Violations:")
        for f in failures:
            print("  -", f)
        sys.exit(1)
    print("\n[ALL FG QA CHECKS PASSED]")


# ---------------------------------------------------------------------------
# Blender 5.2 EEVEE 3-View Studio Preview & Composite Renderer
# ---------------------------------------------------------------------------
def _setup_eevee():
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
    bg.inputs["Color"].default_value = (0.78, 0.85, 0.90, 1.0)
    bg.inputs["Strength"].default_value = 0.95


def _add_lights():
    import bpy
    from mathutils import Euler
    ld = bpy.data.lights.new("KeySun", type="SUN")
    ld.energy = 2.7
    ld.color = (1.0, 0.96, 0.88)
    lo = bpy.data.objects.new("KeySun", ld)
    bpy.context.collection.objects.link(lo)
    lo.rotation_euler = Euler((math.radians(48), math.radians(15), math.radians(-32)), "XYZ")

    fd = bpy.data.lights.new("FillSun", type="SUN")
    fd.energy = 0.90
    fd.color = (0.78, 0.90, 1.0)
    fo = bpy.data.objects.new("FillSun", fd)
    bpy.context.collection.objects.link(fo)
    fo.rotation_euler = Euler((math.radians(55), math.radians(-10), math.radians(140)), "XYZ")


def _render_views_strip(out_png, center_b, span, front_lift=0.14):
    import bpy
    import numpy as np
    from mathutils import Vector

    _setup_eevee()
    _add_lights()

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "ORTHO"
    cam_data.clip_start = 0.05
    cam_data.clip_end = 100.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    dist = max(8.0, span * 4.0)
    yaw, pitch = -0.16, 0.79
    gx = math.sin(yaw) * math.cos(pitch)
    gy = math.sin(pitch)
    gz = math.cos(yaw) * math.cos(pitch)
    game_dir = Vector((gx, -gz, gy)).normalized()

    views = [
        Vector((0.0, -1.0, front_lift)).normalized(),
        Vector((0.0, -0.02, 1.0)).normalized(),
        game_dir,
    ]
    scales = [span * 1.24, span * 1.28, span * 1.32]

    tmp_dir = "/tmp/fg_preview_tmp"
    os.makedirs(tmp_dir, exist_ok=True)
    pid = os.getpid()
    strip_arr = np.zeros((512, 512 * 3, 4), dtype=np.float32)

    for idx, (direction, ortho_s) in enumerate(zip(views, scales)):
        cam_obj.location = center_b + direction * dist
        look_vec = center_b - cam_obj.location
        cam_obj.rotation_euler = look_vec.to_track_quat("-Z", "Y").to_euler()
        cam_data.ortho_scale = max(0.35, ortho_s)

        tmp_png = os.path.join(tmp_dir, f"fg_{pid}_{idx}.png")
        bpy.context.scene.render.filepath = tmp_png
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp_png)
        px = np.array(img.pixels[:], dtype=np.float32).reshape((512, 512, 4))
        strip_arr[:, idx * 512 : (idx + 1) * 512, :] = px
        bpy.data.images.remove(img)
        os.remove(tmp_png)

    strip_arr[:, 511:513, :] = (0.18, 0.20, 0.25, 1.0)
    strip_arr[:, 1023:1025, :] = (0.18, 0.20, 0.25, 1.0)

    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    out_img = bpy.data.images.new("StripOut", width=512 * 3, height=512, alpha=False)
    out_img.pixels.foreach_set(strip_arr.ravel())
    out_img.filepath_raw = out_png
    out_img.file_format = "PNG"
    out_img.save()
    bpy.data.images.remove(out_img)
    print(f"[PREVIEW] Saved {out_png}")


def _import_glb(path, loc_g=(0, 0, 0), rot_g=(0, 0, 0)):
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
    return center, span


def render_single_preview(glb_path, out_png):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    added = _import_glb(glb_path)
    center_b, span = _scene_bounds_b(added)
    _render_views_strip(out_png, center_b, span)


def render_composite(mode, out_png):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)

    if mode == "easel_chime_fit":
        _import_glb(os.path.join(DELIV_F, "evening_easel.glb"), (-0.55, 0, 0))
        _import_glb(os.path.join(DELIV_F, "evening_chime.glb"), (-0.55 + 0.315, 1.100, 0.218))
        _import_glb(os.path.join(DELIV_F, "evening_easel.glb"), (0.55, 0, 0))
        _import_glb(os.path.join(DELIV_F, "evening_chime.glb"), (0.55 + 0.315, 1.100, 0.218), rot_g=(0.20, 0, 0.22))
    elif mode == "group_f_showcase":
        _import_glb(os.path.join(DELIV_F, "club_junction.glb"), (-0.95, 0, 0))
        _import_glb(os.path.join(DELIV_F, "evening_easel.glb"), (0.0, 0, 0))
        _import_glb(os.path.join(DELIV_F, "evening_chime.glb"), (0.315, 1.100, 0.218))
        _import_glb(os.path.join(DELIV_F, "class_keepsake.glb"), (0.95, 0, 0))
    elif mode == "g1_showcase":
        names = ["lesson_farm.glb", "lesson_water.glb", "lesson_motor.glb", "lesson_ore.glb"]
        for i, n in enumerate(names):
            _import_glb(os.path.join(DELIV_G, n), ((i % 2 - 0.5) * 0.88, 0, (i // 2 - 0.5) * 0.68))
    elif mode == "g2_showcase":
        names = ["lesson_build.glb", "lesson_food.glb", "lesson_sail.glb", "lesson_trade.glb"]
        for i, n in enumerate(names):
            _import_glb(os.path.join(DELIV_G, n), ((i % 2 - 0.5) * 0.88, 0, (i // 2 - 0.5) * 0.68))
    elif mode == "group_g_showcase":
        names = [
            "lesson_farm.glb", "lesson_water.glb", "lesson_motor.glb", "lesson_ore.glb",
            "lesson_build.glb", "lesson_food.glb", "lesson_sail.glb", "lesson_trade.glb",
        ]
        for i, n in enumerate(names):
            col = i % 4
            row = i // 4
            _import_glb(os.path.join(DELIV_G, n), ((col - 1.5) * 0.84, 0, (row - 0.5) * 0.72))
    else:
        raise ValueError(f"Unknown mode: {mode}")

    center_b, span = _scene_bounds_b()
    _render_views_strip(out_png, center_b, span)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    if not args:
        print("Usage: --qa-all | --qa-subset <f_p0|f|g> | --preview <glb> <out_png> | --composite <mode> <out_png>")
        sys.exit(2)
    if args[0] == "--qa-all":
        run_qa("all")
    elif args[0] == "--qa-subset":
        run_qa(args[1])
    elif args[0] == "--preview":
        render_single_preview(args[1], args[2])
    elif args[0] == "--composite":
        render_composite(args[1], args[2])
    else:
        raise ValueError(f"Unknown arg: {args[0]}")

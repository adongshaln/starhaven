"""QA Inspector and 48px + HD Preview Renderer for Group H (16 3D UI Icons).

Camera viewpoint: (0, 0.30, 1.0) looking toward (0, 0.44, 0) in Godot coordinates.

Usage:
  python3 h_verify.py --qa-all
  python3 h_verify.py --qa-subset batch1
  blender --background --factory-startup --python h_verify.py -- --preview-batch batch1 <out_png>
  blender --background --factory-startup --python h_verify.py -- --gallery <out_hd_png> <out_48px_png>
"""

import json
import math
import os
import struct
import sys

ROOT = "/Users/mac/Documents/all project/模拟"
DELIV_H = os.path.join(ROOT, "模型交付", "H")

BATCHES = {
    "batch1": ["ui_satchel.glb", "ui_letter.glb", "ui_atlas.glb", "ui_register.glb"],
    "batch2": ["ui_hammer.glb", "ui_supper.glb", "ui_moon.glb", "ui_camera.glb"],
    "batch3": ["ui_gear.glb", "ui_coin.glb", "ui_rosette.glb", "ui_cottage.glb"],
    "batch4": ["ui_glove.glb", "ui_seeds.glb", "ui_lens.glb", "ui_almanac.glb"],
}

ALL_ICONS = [f for b in ("batch1", "batch2", "batch3", "batch4") for f in BATCHES[b]]


def parse_glb(path):
    data = open(path, "rb").read()
    magic, ver, _ = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or ver != 2:
        raise ValueError(f"Invalid GLB: {path}")
    jlen, _ = struct.unpack_from("<II", data, 12)
    doc = json.loads(data[20 : 20 + jlen].decode("utf-8"))
    bin_off = 20 + jlen
    blen, _ = struct.unpack_from("<II", data, bin_off)
    buf = data[bin_off + 8 : bin_off + 8 + blen]
    return doc, buf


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
            tris += doc["accessors"][idx_acc]["count"] // 3 if idx_acc is not None else 0
            acc = doc["accessors"][attrs["POSITION"]]
            bv = doc["bufferViews"][acc["bufferView"]]
            base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
            stride = bv.get("byteStride", 12) or 12
            for i in range(acc["count"]):
                all_pts.append(struct.unpack_from("<fff", buf, base + i * stride))

    xs = [p[0] for p in all_pts]
    ys = [p[1] for p in all_pts]
    zs = [p[2] for p in all_pts]
    bounds = (min(xs), min(ys), min(zs), max(xs), max(ys), max(zs))
    dims = (bounds[3] - bounds[0], bounds[4] - bounds[1], bounds[5] - bounds[2])
    return {
        "file": os.path.basename(path),
        "tris": tris,
        "mats": mats,
        "bounds": bounds,
        "dims": dims,
        "root_ok": root_ok,
        "ext_uris": ext_uris,
        "missing_color_pigment": missing_color_pigment,
    }


def run_qa(subset="all"):
    targets = ALL_ICONS if subset == "all" else BATCHES[subset]
    print(f"=== Group H GLB QA ({subset}) ===")
    failures = []
    for fname in targets:
        fpath = os.path.join(DELIV_H, fname)
        if not os.path.exists(fpath):
            failures.append(f"MISSING: {fname}")
            continue
        info = inspect_glb(fpath)
        min_x, min_y, min_z, max_x, max_y, max_z = info["bounds"]
        w, h, d = info["dims"]
        longest = max(w, h, d)

        if not info["root_ok"]:
            failures.append(f"{fname}: non-identity root transform")
        if info["ext_uris"]:
            failures.append(f"{fname}: external image URIs {info['ext_uris']}")
        if info["missing_color_pigment"]:
            failures.append(f"{fname}: Pigment missing COLOR_0")
        if "Pigment" not in info["mats"]:
            failures.append(f"{fname}: missing Pigment material")
        if not (1000 <= info["tris"] <= 7000):
            failures.append(f"{fname}: tris={info['tris']} outside [1000, 7000]")
        if min_x < -0.501 or max_x > 0.501 or min_z < -0.501 or max_z > 0.501:
            failures.append(f"{fname}: X/Z bounds exceed +-0.50m ({min_x:.3f}..{max_x:.3f}, {min_z:.3f}..{max_z:.3f})")
        if min_y < -0.005 or max_y > 1.001:
            failures.append(f"{fname}: Y bounds outside [0, 1] ({min_y:.3f}..{max_y:.3f})")
        if not (0.850 <= longest <= 1.000):
            failures.append(f"{fname}: longest span {longest:.3f}m outside [0.85, 1.00]")

        print(
            f"  [OK] {fname:16s} tris={info['tris']:4d} span={longest:.3f}m "
            f"dims=({w:.3f}, {h:.3f}, {d:.3f}) Y=[{min_y:.3f},{max_y:.3f}] mats={info['mats']}"
        )

    if failures:
        print("\n[FAILED] QA Violations:")
        for f in failures:
            print("  -", f)
        sys.exit(1)
    print("\n[ALL H QA CHECKS PASSED]")


# ---------------------------------------------------------------------------
# Blender 5.2 EEVEE Hero (0, 0.30, 1) Renderer + 48x48 Downsampled Checker
# ---------------------------------------------------------------------------
def _render_icon_cell(glb_path, res=256):
    import bpy
    import numpy as np
    from mathutils import Vector, Euler

    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "BLENDER_EEVEE"
    s.render.resolution_x = res
    s.render.resolution_y = res
    s.render.image_settings.file_format = "PNG"
    if hasattr(s, "eevee"):
        s.eevee.taa_render_samples = 16
    if s.world is None:
        s.world = bpy.data.worlds.new("IconWorld")
    w = s.world
    if w.node_tree is None:
        w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.84, 0.90, 0.95, 1.0)
    bg.inputs["Strength"].default_value = 1.05

    # Studio 3-point sun + gentle rim
    ld = bpy.data.lights.new("KeySun", type="SUN")
    ld.energy = 2.6
    ld.color = (1.0, 0.97, 0.91)
    lo = bpy.data.objects.new("KeySun", ld)
    bpy.context.collection.objects.link(lo)
    lo.rotation_euler = Euler((math.radians(42), math.radians(16), math.radians(-26)), "XYZ")

    fd = bpy.data.lights.new("FillSun", type="SUN")
    fd.energy = 1.15
    fd.color = (0.80, 0.91, 1.0)
    fo = bpy.data.objects.new("FillSun", fd)
    bpy.context.collection.objects.link(fo)
    fo.rotation_euler = Euler((math.radians(52), math.radians(-14), math.radians(145)), "XYZ")

    bpy.ops.import_scene.gltf(filepath=glb_path)
    bpy.context.view_layer.update()

    # Exact viewpoint direction from (0, 0.30, 1.0) in Godot -> Blender (0, -1.0, 0.30)
    # Looking at vertical midpoint of icon (~(0, 0, 0.44))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    zs = []
    for o in meshes:
        for v in o.data.vertices:
            zs.append((o.matrix_world @ v.co).z)
    mid_z = 0.5 * (min(zs) + max(zs))
    target_b = Vector((0.0, 0.0, mid_z))

    cam_data = bpy.data.cameras.new("IconCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 1.16
    cam_data.clip_start = 0.05
    cam_data.clip_end = 50.0
    cam_obj = bpy.data.objects.new("IconCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    s.camera = cam_obj

    # Camera offset vector matching (0, 0.30, 1) relative to icon center
    cam_dir_b = Vector((0.0, -1.0, 0.30)).normalized()
    cam_obj.location = target_b + cam_dir_b * 4.0
    cam_obj.rotation_euler = (target_b - cam_obj.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs("/tmp/h_preview_tmp", exist_ok=True)
    tmp_png = f"/tmp/h_preview_tmp/icon_{os.getpid()}.png"
    s.render.filepath = tmp_png
    bpy.ops.render.render(write_still=True)

    img = bpy.data.images.load(tmp_png)
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((res, res, 4))
    bpy.data.images.remove(img)
    os.remove(tmp_png)
    return arr


def _downsample_box(arr, target=48):
    import numpy as np
    h, w, c = arr.shape
    # Crop or resize via bilinear/area average using PIL if available? In Blender python use block resample:
    # First ensure divisible by target or use scipy/numpy indexing:
    # Simple nearest/box via numpy coordinate sampling for crisp preview:
    ys = np.linspace(0, h - 1, target).astype(int)
    xs = np.linspace(0, w - 1, target).astype(int)
    # 3x3 average around sample for clean anti-aliased 48x48 downscale
    out = np.zeros((target, target, c), dtype=np.float32)
    step = max(1, h // target)
    for ty in range(target):
        y0 = int(ty * h / target)
        y1 = min(h, max(y0 + 1, int((ty + 1) * h / target)))
        for tx in range(target):
            x0 = int(tx * w / target)
            x1 = min(w, max(x0 + 1, int((tx + 1) * w / target)))
            out[ty, tx] = arr[y0:y1, x0:x1].mean(axis=(0, 1))
    return out


def _save_np_png(arr, out_png):
    import bpy
    h, w, _ = arr.shape
    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    img = bpy.data.images.new("OutPng", width=w, height=h, alpha=False)
    img.pixels.foreach_set(arr.ravel())
    img.filepath_raw = out_png
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print(f"[PREVIEW H] Saved {out_png}")


def render_batch(batch_name, out_png):
    import numpy as np
    files = BATCHES[batch_name]
    hd_cells = [_render_icon_cell(os.path.join(DELIV_H, f), res=240) for f in files]
    # Top row (in Blender bottom-up image coordinates, row 1 is top!): HD 240x240 each -> 960x240
    # Bottom row: 48x48 downsampled nearest-enlarged 5x -> 240x240 each so user sees real 48px pixel resolution!
    small_cells = []
    for c in hd_cells:
        s48 = _downsample_box(c, 48)
        s240 = np.repeat(np.repeat(s48, 5, axis=0), 5, axis=1)
        small_cells.append(s240)

    canvas = np.zeros((480, 960, 4), dtype=np.float32)
    for i in range(4):
        canvas[240:480, i * 240 : (i + 1) * 240, :] = hd_cells[i]
        canvas[0:240, i * 240 : (i + 1) * 240, :] = small_cells[i]
    # Subtle divider lines
    canvas[239:241, :, :] = (0.20, 0.25, 0.35, 1.0)
    for i in range(1, 4):
        canvas[:, i * 240 - 1 : i * 240 + 1, :] = (0.20, 0.25, 0.35, 1.0)
    _save_np_png(canvas, out_png)


def render_gallery(out_hd_png, out_48_png):
    import numpy as np
    hd_list = [_render_icon_cell(os.path.join(DELIV_H, f), res=240) for f in ALL_ICONS]
    canvas_hd = np.zeros((960, 960, 4), dtype=np.float32)
    canvas_48 = np.zeros((192, 192, 4), dtype=np.float32)

    for idx, hd in enumerate(hd_list):
        col = idx % 4
        # row 0 at top in Blender image coords (y = 720..960)
        row_from_top = idx // 4
        y0 = (3 - row_from_top) * 240
        x0 = col * 240
        canvas_hd[y0 : y0 + 240, x0 : x0 + 240, :] = hd

        s48 = _downsample_box(hd, 48)
        sy0 = (3 - row_from_top) * 48
        sx0 = col * 48
        canvas_48[sy0 : sy0 + 48, sx0 : sx0 + 48, :] = s48

    for k in range(1, 4):
        canvas_hd[k * 240 - 1 : k * 240 + 1, :, :] = (0.22, 0.27, 0.36, 1.0)
        canvas_hd[:, k * 240 - 1 : k * 240 + 1, :] = (0.22, 0.27, 0.36, 1.0)

    _save_np_png(canvas_hd, out_hd_png)
    # Also save 4x nearest-upscaled 48px grid (768x768) so 48px pixel crispness is easy to inspect visually!
    canvas_48_vis = np.repeat(np.repeat(canvas_48, 4, axis=0), 4, axis=1)
    for k in range(1, 4):
        canvas_48_vis[k * 192 - 1 : k * 192 + 1, :, :] = (0.22, 0.27, 0.36, 1.0)
        canvas_48_vis[:, k * 192 - 1 : k * 192 + 1, :] = (0.22, 0.27, 0.36, 1.0)
    _save_np_png(canvas_48_vis, out_48_png)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    if not args:
        print("Usage: --qa-all | --qa-subset <batch> | --preview-batch <batch> <out_png> | --gallery <hd_png> <48px_png>")
        sys.exit(2)
    if args[0] == "--qa-all":
        run_qa("all")
    elif args[0] == "--qa-subset":
        run_qa(args[1])
    elif args[0] == "--preview-batch":
        render_batch(args[1], args[2])
    elif args[0] == "--gallery":
        render_gallery(args[1], args[2])
    else:
        raise ValueError(f"Unknown arg: {args[0]}")

"""QA Inspector and Context Swing Preview Renderer for Group O (2 Gate Leaves).

Usage:
  python3 o_verify.py --qa
  blender --background --factory-startup --python o_verify.py -- --previews
"""

import json
import math
import os
import struct
import sys

ROOT = "/Users/mac/Documents/all project/模拟"
DELIV_O = os.path.join(ROOT, "模型交付", "O")
REF_FENCE = os.path.join(ROOT, "assets", "library", "settlement", "fence.glb")

MODELS = ("field_gate.glb", "field_hurdle.glb")


def parse_glb(path):
    data = open(path, "rb").read()
    magic, ver, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or ver != 2 or length != len(data):
        raise ValueError(f"Invalid GLB header: {path}")
    jlen, jtype = struct.unpack_from("<II", data, 12)
    if jtype != 0x4E4F534A:
        raise ValueError(f"Invalid JSON chunk: {path}")
    doc = json.loads(data[20 : 20 + jlen].decode("utf-8"))
    bin_off = 20 + jlen
    blen, _ = struct.unpack_from("<II", data, bin_off)
    buf = data[bin_off + 8 : bin_off + 8 + blen]
    return doc, buf


def inspect_glb(path):
    doc, buf = parse_glb(path)
    nodes = doc.get("nodes", [])
    raw_mats = doc.get("materials", [])
    mats = [m.get("name", "") for m in raw_mats]
    has_blend = any(m.get("alphaMode") == "BLEND" for m in raw_mats)
    images = doc.get("images", [])
    ext_uris = [im.get("uri") for im in images if im.get("uri") and not str(im.get("uri")).startswith("data:")]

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
        "has_blend": has_blend,
        "bounds": bounds,
        "dims": dims,
        "root_ok": root_ok,
        "ext_uris": ext_uris,
        "missing_color_pigment": missing_color_pigment,
        "has_cams": bool(doc.get("cameras")),
        "has_anims": bool(doc.get("animations")),
        "has_lights": "KHR_lights_punctual" in doc.get("extensionsUsed", []),
    }


def run_qa():
    print("=== Group O GLB QA ===")
    failures = []
    for fname in MODELS:
        fpath = os.path.join(DELIV_O, fname)
        if not os.path.exists(fpath):
            failures.append(f"MISSING: {fname}")
            continue
        info = inspect_glb(fpath)
        min_x, min_y, min_z, max_x, max_y, max_z = info["bounds"]
        w, h, d = info["dims"]

        if not info["root_ok"]:
            failures.append(f"{fname}: non-identity root transform")
        if info["ext_uris"]:
            failures.append(f"{fname}: external URIs {info['ext_uris']}")
        if info["has_cams"] or info["has_anims"] or info["has_lights"]:
            failures.append(f"{fname}: forbidden cameras/animations/lights")
        if info["has_blend"]:
            failures.append(f"{fname}: forbidden alpha BLEND transparency")
        if info["missing_color_pigment"] or "Pigment" not in info["mats"]:
            failures.append(f"{fname}: missing Pigment or COLOR_0")
        if not (1 <= info["tris"] <= 900):
            failures.append(f"{fname}: tris={info['tris']} exceeds 900 cap")
        if min_x < -0.493 or max_x > 0.493 or abs(w - 0.980) > 0.008:
            failures.append(f"{fname}: X bounds/width invalid ({min_x:.4f}..{max_x:.4f}, w={w:.4f})")
        if min_x > -0.485:
            failures.append(f"{fname}: left hinge minX={min_x:.4f} pulled too far from -0.49")
        if min_y < -0.010 or abs(min_y) > 0.010 or max_y > 0.722:
            failures.append(f"{fname}: Y bounds invalid ({min_y:.4f}..{max_y:.4f}, max allowed 0.72)")
        if min_z < -0.071 or max_z > 0.071 or d > 0.141:
            failures.append(f"{fname}: Z bounds/thickness invalid ({min_z:.4f}..{max_z:.4f}, d={d:.4f})")

        print(
            f"  [OK] {fname:16s} tris={info['tris']:3d}/900 dims=({w:.4f}, {h:.4f}, {d:.4f}) "
            f"X=[{min_x:.4f},{max_x:.4f}] Y=[{min_y:.4f},{max_y:.4f}] Z=[{min_z:.4f},{max_z:.4f}] mats={info['mats']}"
        )

    if failures:
        print("\n[FAILED] Group O QA Violations:")
        for f in failures:
            print("  -", f)
        sys.exit(1)
    print("\n[ALL O QA CHECKS PASSED]")


# ---------------------------------------------------------------------------
# Blender 5.2 EEVEE Renderers (Front/Back Showcase + In-Context Fence Swing)
# ---------------------------------------------------------------------------
def _setup_scene(res_x, res_y, bg_col=(0.86, 0.91, 0.95, 1.0)):
    import bpy
    from mathutils import Euler

    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "BLENDER_EEVEE"
    s.render.resolution_x = res_x
    s.render.resolution_y = res_y
    s.render.image_settings.file_format = "PNG"
    if hasattr(s, "eevee"):
        s.eevee.taa_render_samples = 16
    if s.world is None:
        s.world = bpy.data.worlds.new("OWorld")
    w = s.world
    if w.node_tree is None:
        w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = bg_col
    bg.inputs["Strength"].default_value = 1.05

    ld = bpy.data.lights.new("KeySun", type="SUN")
    ld.energy = 2.7
    ld.color = (1.0, 0.97, 0.91)
    lo = bpy.data.objects.new("KeySun", ld)
    bpy.context.collection.objects.link(lo)
    lo.rotation_euler = Euler((math.radians(42), math.radians(16), math.radians(-28)), "XYZ")

    fd = bpy.data.lights.new("FillSun", type="SUN")
    fd.energy = 1.15
    fd.color = (0.80, 0.91, 1.0)
    fo = bpy.data.objects.new("FillSun", fd)
    bpy.context.collection.objects.link(fo)
    fo.rotation_euler = Euler((math.radians(52), math.radians(-14), math.radians(145)), "XYZ")
    return s


def _render_to_np(scene, res_x, res_y, tag):
    import bpy
    import numpy as np

    os.makedirs("/tmp/o_preview_tmp", exist_ok=True)
    tmp_png = f"/tmp/o_preview_tmp/{tag}_{os.getpid()}.png"
    scene.render.filepath = tmp_png
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(tmp_png)
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((res_y, res_x, 4))
    bpy.data.images.remove(img)
    os.remove(tmp_png)
    return arr


def _save_np_png(arr, out_png):
    import bpy

    h, w, _ = arr.shape
    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    img = bpy.data.images.new("OutOPng", width=w, height=h, alpha=False)
    img.pixels.foreach_set(arr.ravel())
    img.filepath_raw = out_png
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print(f"[PREVIEW O] Saved {out_png}")


def _import_root(glb_path):
    import bpy

    bpy.ops.import_scene.gltf(filepath=glb_path)
    roots = [o for o in bpy.context.selected_objects if o.parent is None]
    return roots[0] if roots else bpy.context.active_object


def render_previews():
    import bpy
    import numpy as np
    from mathutils import Vector

    # 1. Front (+Z) and Back (-Z) 2x2 showcase of field_gate and field_hurdle
    def render_single(fname, dir_b):
        sc = _setup_scene(480, 400)
        _import_root(os.path.join(DELIV_O, fname))
        tgt = Vector((0.0, 0.0, 0.34))
        cd = bpy.data.cameras.new("Cam")
        cd.type = "ORTHO"
        cd.ortho_scale = 1.25
        co = bpy.data.objects.new("Cam", cd)
        bpy.context.collection.objects.link(co)
        sc.camera = co
        co.location = tgt + dir_b.normalized() * 4.0
        co.rotation_euler = (tgt - co.location).to_track_quat("-Z", "Y").to_euler()
        return _render_to_np(sc, 480, 400, fname.replace(".glb", ""))

    g_front = render_single("field_gate.glb", Vector((0.28, -1.0, 0.32)))
    g_back = render_single("field_gate.glb", Vector((-0.28, 1.0, 0.32)))
    h_front = render_single("field_hurdle.glb", Vector((0.28, -1.0, 0.32)))
    h_back = render_single("field_hurdle.glb", Vector((-0.28, 1.0, 0.32)))

    fb = np.zeros((800, 960, 4), dtype=np.float32)
    fb[400:800, 0:480, :] = g_front
    fb[400:800, 480:960, :] = g_back
    fb[0:400, 0:480, :] = h_front
    fb[0:400, 480:960, :] = h_back
    fb[399:401, :, :] = (0.20, 0.25, 0.35, 1.0)
    fb[:, 479:481, :] = (0.20, 0.25, 0.35, 1.0)
    _save_np_png(fb, os.path.join(DELIV_O, "preview", "group_o_front_back.png"))

    # 2. Context Swing Check with real assets/library/settlement/fence.glb
    # Top row: Closed (0 deg); Bottom row: Swung open 78 deg around runtime hinge x = -0.50!
    def render_context(fname, open_deg):
        sc = _setup_scene(540, 400, bg_col=(0.82, 0.89, 0.85, 1.0))
        # Soft meadow ground plane at Z=0
        bpy.ops.mesh.primitive_plane_add(size=4.5, location=(0.0, 0.0, 0.0))
        gnd = bpy.context.active_object
        gm = bpy.data.materials.new("Meadow")
        if gm.node_tree is None:
            gm.use_nodes = True
        gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.28, 0.56, 0.26, 1.0)
        gnd.data.materials.append(gm)

        if os.path.exists(REF_FENCE):
            f_left = _import_root(REF_FENCE)
            f_left.location = (-0.755, 0.0, 0.0)
            f_right = _import_root(REF_FENCE)
            f_right.location = (0.755, 0.0, 0.0)

        # Create runtime hinge pivot empty at x = -0.500 (matches Godot pivot x = -0.5)
        pivot = bpy.data.objects.new("HingePivot", None)
        bpy.context.collection.objects.link(pivot)
        pivot.location = (-0.500, 0.0, 0.0)

        gate = _import_root(os.path.join(DELIV_O, fname))
        gate.parent = pivot
        gate.location = (0.500, 0.0, 0.0)
        pivot.rotation_euler = (0.0, 0.0, math.radians(-open_deg))

        tgt = Vector((0.0, 0.0, 0.30))
        cd = bpy.data.cameras.new("CtxCam")
        cd.lens = 36
        co = bpy.data.objects.new("CtxCam", cd)
        bpy.context.collection.objects.link(co)
        sc.camera = co
        co.location = Vector((0.45, -2.25, 1.25))
        co.rotation_euler = (tgt - co.location).to_track_quat("-Z", "Y").to_euler()
        return _render_to_np(sc, 540, 400, f"ctx_{fname}_{open_deg}")

    cg0 = render_context("field_gate.glb", 0.0)
    ch0 = render_context("field_hurdle.glb", 0.0)
    cg78 = render_context("field_gate.glb", 78.0)
    ch78 = render_context("field_hurdle.glb", 78.0)

    ctx = np.zeros((800, 1080, 4), dtype=np.float32)
    ctx[400:800, 0:540, :] = cg0
    ctx[400:800, 540:1080, :] = ch0
    ctx[0:400, 0:540, :] = cg78
    ctx[0:400, 540:1080, :] = ch78
    ctx[399:401, :, :] = (0.20, 0.25, 0.35, 1.0)
    ctx[:, 539:541, :] = (0.20, 0.25, 0.35, 1.0)
    _save_np_png(ctx, os.path.join(DELIV_O, "preview", "gate_in_context.png"))

    if os.path.isdir("/tmp/o_preview_tmp"):
        try:
            os.rmdir("/tmp/o_preview_tmp")
        except OSError:
            pass


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    if not args or args[0] == "--qa":
        run_qa()
    elif args[0] == "--previews":
        render_previews()
    else:
        raise ValueError(f"Unknown arg: {args}")

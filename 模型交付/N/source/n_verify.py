"""QA Inspector and Tiling / 64px Preview Renderer for Group N (4 GLBs).

Usage:
  python3 n_verify.py --qa
  blender --background --factory-startup --python n_verify.py -- --previews
"""

import json
import math
import os
import struct
import sys

ROOT = "/Users/mac/Documents/all project/模拟"
DELIV_N = os.path.join(ROOT, "模型交付", "N")

EXPECTED = {
    "field_dry.glb": {"limit": (3.000, 0.250, 2.500), "field": True},
    "field_wet.glb": {"limit": (3.000, 0.250, 2.500), "field": True},
    "ui_loam.glb": {"limit": (1.000, 1.000, 1.000), "field": False},
    "ui_cropland.glb": {"limit": (1.000, 1.000, 1.000), "field": False},
}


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
    mats = [m.get("name", "") for m in doc.get("materials", [])]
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
    missing_color_wet = False
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            mat_idx = prim.get("material", 0)
            mat_name = mats[mat_idx] if mat_idx < len(mats) else ""
            if mat_name == "Pigment" and "COLOR_0" not in attrs:
                missing_color_pigment = True
            if mat_name == "WetLoam" and "COLOR_0" not in attrs:
                missing_color_wet = True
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
        "verts": len(all_pts),
        "pts": all_pts,
        "mats": mats,
        "bounds": bounds,
        "dims": dims,
        "root_ok": root_ok,
        "ext_uris": ext_uris,
        "missing_color_pigment": missing_color_pigment,
        "missing_color_wet": missing_color_wet,
        "has_cams": bool(doc.get("cameras")),
        "has_anims": bool(doc.get("animations")),
        "has_lights": "KHR_lights_punctual" in doc.get("extensionsUsed", []),
    }


def _edge_seam_error(pts, x_limit=1.500, z_limit=1.250):
    """Verifies periodic seam alignment between opposite borders (-X/+X and -Z/+Z)."""
    eps = 1e-4
    left = sorted([(round(z, 4), y) for (x, y, z) in pts if abs(x + x_limit) < eps])
    right = sorted([(round(z, 4), y) for (x, y, z) in pts if abs(x - x_limit) < eps])
    back = sorted([(round(x, 4), y) for (x, y, z) in pts if abs(z + z_limit) < eps])
    front = sorted([(round(x, 4), y) for (x, y, z) in pts if abs(z - z_limit) < eps])

    if not left or not right or not back or not front:
        return 999.0, 999.0
    # Match distinct (z, y) top boundary profiles (highest y per boundary coord)
    def top_profile(arr):
        d = {}
        for k, y in arr:
            d[k] = max(d.get(k, -999.0), y)
        return d

    dl, dr = top_profile(left), top_profile(right)
    db, df = top_profile(back), top_profile(front)
    err_x = max([abs(dl[k] - dr[k]) for k in dl if k in dr] or [999.0])
    err_z = max([abs(db[k] - df[k]) for k in db if k in df] or [999.0])
    if len(dl) != len(dr) or len(db) != len(df):
        err_x = max(err_x, 1.0)
    return err_x, err_z


def run_qa():
    print("=== Group N GLB QA ===")
    failures = []
    infos = {}
    for fname, spec in EXPECTED.items():
        fpath = os.path.join(DELIV_N, fname)
        if not os.path.exists(fpath):
            failures.append(f"MISSING: {fname}")
            continue
        info = inspect_glb(fpath)
        infos[fname] = info
        min_x, min_y, min_z, max_x, max_y, max_z = info["bounds"]
        w, h, d = info["dims"]
        lim = spec["limit"]

        if not info["root_ok"]:
            failures.append(f"{fname}: non-identity root transform")
        if info["ext_uris"]:
            failures.append(f"{fname}: external URIs {info['ext_uris']}")
        if info["has_cams"] or info["has_anims"] or info["has_lights"]:
            failures.append(f"{fname}: contains forbidden cameras/animations/lights")
        if info["missing_color_pigment"]:
            failures.append(f"{fname}: Pigment missing COLOR_0")
        if info["missing_color_wet"]:
            failures.append(f"{fname}: WetLoam missing COLOR_0")
        if "Pigment" not in info["mats"]:
            failures.append(f"{fname}: missing Pigment material")
        if not (1000 <= info["tris"] <= 8000):
            failures.append(f"{fname}: tris={info['tris']} outside [1000, 8000]")

        if spec["field"]:
            if abs(w - lim[0]) > 0.003 or abs(d - lim[2]) > 0.003:
                failures.append(f"{fname}: size X/Z=({w:.4f},{d:.4f}) expected (3.000,2.500)")
            if abs(min_x + 1.5) > 0.003 or abs(max_x - 1.5) > 0.003 or abs(min_z + 1.25) > 0.003 or abs(max_z - 1.25) > 0.003:
                failures.append(f"{fname}: X/Z bounds mismatch ({min_x:.4f}..{max_x:.4f}, {min_z:.4f}..{max_z:.4f})")
            if min_y < -0.010 or abs(min_y) > 0.014:
                failures.append(f"{fname}: minY={min_y:.4f} out of allowed [-0.010, +0.014]")
            if max_y > 0.250 or max_y < 0.225:
                failures.append(f"{fname}: maxY={max_y:.4f} expected ~0.24 <= 0.250")
            ex, ez = _edge_seam_error(info["pts"])
            if ex > 1e-4 or ez > 1e-4:
                failures.append(f"{fname}: periodic boundary seam error X={ex:.6f}, Z={ez:.6f}")
        else:
            longest = max(w, h, d)
            if min_x < -0.501 or max_x > 0.501 or min_z < -0.501 or max_z > 0.501:
                failures.append(f"{fname}: X/Z exceeds +-0.50m ({min_x:.3f}..{max_x:.3f}, {min_z:.3f}..{max_z:.3f})")
            if min_y < -0.005 or max_y > 1.001:
                failures.append(f"{fname}: Y outside [0, 1] ({min_y:.3f}..{max_y:.3f})")
            if not (0.850 <= longest <= 1.000):
                failures.append(f"{fname}: longest span {longest:.3f}m outside [0.85, 1.00]")

        print(
            f"  [OK] {fname:16s} tris={info['tris']:4d} dims=({w:.4f}, {h:.4f}, {d:.4f}) "
            f"X=[{min_x:.4f},{max_x:.4f}] Y=[{min_y:.4f},{max_y:.4f}] Z=[{min_z:.4f},{max_z:.4f}] mats={info['mats']}"
        )

    # Verify dry/wet identical outer geometry and ui_cropland front-lower-than-back
    if "field_dry.glb" in infos and "field_wet.glb" in infos:
        d, w = infos["field_dry.glb"], infos["field_wet.glb"]
        bdiff = max(abs(a - b) for a, b in zip(d["bounds"], w["bounds"]))
        if d["tris"] != w["tris"] or bdiff > 1e-5:
            failures.append(f"field_dry vs field_wet geometry mismatch: tris=({d['tris']},{w['tris']}), bdiff={bdiff}")
        else:
            print(f"  [OK] dry/wet parity verified: tris={d['tris']}, bounds_diff={bdiff:.6f}m")

    if "ui_cropland.glb" in infos:
        pts = infos["ui_cropland.glb"]["pts"]
        back_y = max(y for (x, y, z) in pts if z < -0.10)
        front_y = max(y for (x, y, z) in pts if z > 0.10)
        print(f"  [OK] ui_cropland slope: back_maxY={back_y:.3f}m > front_maxY={front_y:.3f}m")
        if back_y <= front_y + 0.10:
            failures.append(f"ui_cropland front is not clearly lower than back ({front_y:.3f} vs {back_y:.3f})")

    if failures:
        print("\n[FAILED] Group N QA Violations:")
        for f in failures:
            print("  -", f)
        sys.exit(1)
    print("\n[ALL N QA CHECKS PASSED]")


# ---------------------------------------------------------------------------
# Blender 5.2 EEVEE Renderers (Tiling Checker + Hero 2x2 + UI 64px/48px)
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
        s.world = bpy.data.worlds.new("NWorld")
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

    os.makedirs("/tmp/n_preview_tmp", exist_ok=True)
    tmp_png = f"/tmp/n_preview_tmp/{tag}_{os.getpid()}.png"
    scene.render.filepath = tmp_png
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(tmp_png)
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((res_y, res_x, 4))
    bpy.data.images.remove(img)
    os.remove(tmp_png)
    return arr


def _downsample_box(arr, target):
    import numpy as np

    h, w, c = arr.shape
    out = np.zeros((target, target, c), dtype=np.float32)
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
    img = bpy.data.images.new("OutNPng", width=w, height=h, alpha=False)
    img.pixels.foreach_set(arr.ravel())
    img.filepath_raw = out_png
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    print(f"[PREVIEW N] Saved {out_png}")


def render_previews():
    import bpy
    import numpy as np
    from mathutils import Vector

    # 1. Tiling check: 2x2 dry/wet checkerboard over bright green grass plane at Y=0.001
    s = _setup_scene(640, 480, bg_col=(0.68, 0.85, 0.72, 1.0))
    # Bright green grass test backdrop slightly above Y=0 so any seam gap immediately shows green!
    bpy.ops.mesh.primitive_plane_add(size=10.0, location=(0.0, 0.0, 0.001))
    grass = bpy.context.active_object
    gm = bpy.data.materials.new("TestGrass")
    if gm.node_tree is None:
        gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.12, 0.68, 0.16, 1.0)
    grass.data.materials.append(gm)

    # Place 2x2 checkerboard: dry at (-1.5,-1.25) & (+1.5,+1.25), wet at (+1.5,-1.25) & (-1.5,+1.25)
    placements = [
        ("field_dry.glb", (-1.50, 1.25, 0.0)),   # Godot (-1.5, 0, -1.25) -> Blender (-1.5, +1.25, 0)
        ("field_wet.glb", (1.50, 1.25, 0.0)),
        ("field_wet.glb", (-1.50, -1.25, 0.0)),
        ("field_dry.glb", (1.50, -1.25, 0.0)),
    ]
    for fname, loc_b in placements:
        bpy.ops.import_scene.gltf(filepath=os.path.join(DELIV_N, fname))
        for obj in bpy.context.selected_objects:
            if obj.parent is None:
                obj.location = loc_b

    cam_d = bpy.data.cameras.new("TileCam")
    cam_d.lens = 35
    cam_o = bpy.data.objects.new("TileCam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    s.camera = cam_o

    # Left: 3/4 wide view of entire 2x2 6m x 5m patch
    target_w = Vector((0.0, 0.0, 0.18))
    cam_o.location = Vector((2.8, -5.2, 4.4))
    cam_o.rotation_euler = (target_w - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    left_arr = _render_to_np(s, 640, 480, "tile_wide")

    # Right: close-up zoom onto the central 4-way dry/wet cross seam
    target_c = Vector((0.0, 0.0, 0.22))
    cam_o.location = Vector((0.85, -1.65, 1.25))
    cam_o.rotation_euler = (target_c - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    right_arr = _render_to_np(s, 640, 480, "tile_close")

    tiling_img = np.zeros((480, 1280, 4), dtype=np.float32)
    tiling_img[:, 0:640, :] = left_arr
    tiling_img[:, 640:1280, :] = right_arr
    tiling_img[:, 639:641, :] = (0.18, 0.24, 0.32, 1.0)
    _save_np_png(tiling_img, os.path.join(DELIV_N, "preview", "field_tiling_check.png"))

    # 2. Hero 2x2 Studio Renders (field_dry, field_wet, ui_loam, ui_cropland)
    def render_single(fname, res, ortho_scale, cam_dir_b):
        sc = _setup_scene(res, res)
        bpy.ops.import_scene.gltf(filepath=os.path.join(DELIV_N, fname))
        bpy.context.view_layer.update()
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        zs = [((o.matrix_world @ v.co).z) for o in meshes for v in o.data.vertices]
        mid_z = 0.5 * (min(zs) + max(zs))
        tgt = Vector((0.0, 0.0, mid_z))
        cd = bpy.data.cameras.new("Cam")
        cd.type = "ORTHO"
        cd.ortho_scale = ortho_scale
        co = bpy.data.objects.new("Cam", cd)
        bpy.context.collection.objects.link(co)
        sc.camera = co
        co.location = tgt + cam_dir_b.normalized() * 6.0
        co.rotation_euler = (tgt - co.location).to_track_quat("-Z", "Y").to_euler()
        return _render_to_np(sc, res, res, fname.replace(".glb", ""))

    c_dry = render_single("field_dry.glb", 420, 3.65, Vector((0.55, -0.85, 0.62)))
    c_wet = render_single("field_wet.glb", 420, 3.65, Vector((0.55, -0.85, 0.62)))
    c_loam = render_single("ui_loam.glb", 420, 1.14, Vector((0.0, -1.0, 0.30)))
    c_crop = render_single("ui_cropland.glb", 420, 1.14, Vector((0.0, -1.0, 0.32)))

    hero = np.zeros((840, 840, 4), dtype=np.float32)
    # Top row in Blender numpy (row index 420..840 is visual TOP!)
    hero[420:840, 0:420, :] = c_dry
    hero[420:840, 420:840, :] = c_wet
    hero[0:420, 0:420, :] = c_loam
    hero[0:420, 420:840, :] = c_crop
    hero[419:421, :, :] = (0.20, 0.25, 0.35, 1.0)
    hero[:, 419:421, :] = (0.20, 0.25, 0.35, 1.0)
    _save_np_png(hero, os.path.join(DELIV_N, "preview", "group_n_hero.png"))

    # 3. UI 64x64 + 48x48 Pixel Readability Strip for ui_loam & ui_cropland
    # Columns: ui_loam | ui_cropland; Rows (top->bot): HD 256, 64px (x4), 48px (x4->cropped/padded 256)
    l256 = render_single("ui_loam.glb", 256, 1.14, Vector((0.0, -1.0, 0.30)))
    c256 = render_single("ui_cropland.glb", 256, 1.14, Vector((0.0, -1.0, 0.32)))
    l64 = np.repeat(np.repeat(_downsample_box(l256, 64), 4, axis=0), 4, axis=1)
    c64 = np.repeat(np.repeat(_downsample_box(c256, 64), 4, axis=0), 4, axis=1)
    l48 = np.repeat(np.repeat(_downsample_box(l256, 48), 5, axis=0), 5, axis=1)
    c48 = np.repeat(np.repeat(_downsample_box(c256, 48), 5, axis=0), 5, axis=1)

    strip = np.full((768, 512, 4), (0.86, 0.91, 0.95, 1.0), dtype=np.float32)
    strip[512:768, 0:256, :] = l256
    strip[512:768, 256:512, :] = c256
    strip[256:512, 0:256, :] = l64
    strip[256:512, 256:512, :] = c64
    strip[8:248, 8:248, :] = l48
    strip[8:248, 264:504, :] = c48
    strip[255:257, :, :] = (0.20, 0.25, 0.35, 1.0)
    strip[511:513, :, :] = (0.20, 0.25, 0.35, 1.0)
    strip[:, 255:257, :] = (0.20, 0.25, 0.35, 1.0)
    _save_np_png(strip, os.path.join(DELIV_N, "preview", "group_n_ui_64px.png"))

    if os.path.isdir("/tmp/n_preview_tmp"):
        try:
            os.rmdir("/tmp/n_preview_tmp")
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

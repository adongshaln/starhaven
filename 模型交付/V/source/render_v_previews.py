"""Render studio showroom & 4-colorway comparison previews for V-Group ACNH-style furniture."""
import os
import bpy
from mathutils import Vector

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
V_DIR = os.path.join(PROJECT_ROOT, "模型交付", "V")
PREV_DIR = os.path.join(V_DIR, "preview")
os.makedirs(PREV_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_studio(bg_col=(0.94, 0.91, 0.86, 1.0), floor_col=(0.88, 0.85, 0.79, 1.0)):
    scene = bpy.context.scene
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "CYCLES"):
        try:
            scene.render.engine = eng
            break
        except Exception:
            continue
    if hasattr(scene, "eevee") and hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 24
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 900

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = bg_col
        bg.inputs[1].default_value = 0.95

    for name, rot, energy, col in [
        ("KeySun", (0.68, 0.14, 0.52), 2.5, (1.0, 0.96, 0.89)),
        ("FillSun", (0.95, 0.0, -2.30), 1.1, (0.87, 0.93, 1.0)),
    ]:
        ldata = bpy.data.lights.new(name, type="SUN")
        ldata.energy = energy
        ldata.color = col
        lobj = bpy.data.objects.new(name, ldata)
        lobj.rotation_euler = rot
        bpy.context.collection.objects.link(lobj)

    bpy.ops.mesh.primitive_plane_add(size=80.0, location=(0, 0, -0.002))
    floor = bpy.context.active_object
    fmat = bpy.data.materials.new("StudioFloor")
    fmat.use_nodes = True
    bsdf = fmat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = floor_col
        bsdf.inputs["Roughness"].default_value = 0.94
    floor.data.materials.append(fmat)

    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 42.0
    cam_obj = bpy.data.objects.new("Cam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return cam_obj


def point_camera(cam, eye, target):
    cam.location = Vector(eye)
    direction = Vector(target) - Vector(eye)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def place_glb(path, loc, rot_z=0.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    added = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in added if o.parent is None]
    wrap = bpy.data.objects.new("Wrap_" + os.path.basename(path), None)
    bpy.context.collection.objects.link(wrap)
    for r in roots:
        r.parent = wrap
    wrap.location = Vector(loc)
    wrap.rotation_euler = (0.0, 0.0, rot_z)
    return wrap


def render_sheet(entries, out_png, eye, target):
    clear_scene()
    cam = setup_studio()
    for path, loc, rz in entries:
        place_glb(path, loc, rot_z=rz)
    point_camera(cam, eye, target)
    bpy.context.scene.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"[Rendered] {out_png}")


def main():
    colors = ["natural", "ivory", "walnut", "sky"]

    # 1. Per-colorway 8-piece full showroom sheets (4 PNGs)
    for c in colors:
        entries = [
            # Back row (tall pieces: wardrobe, cupboard, vanity, desk)
            (f"{V_DIR}/ac_cottage_wardrobe_{c}.glb", (-3.15, 1.85, 0), 0.16),
            (f"{V_DIR}/ac_cottage_cupboard_{c}.glb", (-1.15, 1.90, 0), 0.06),
            (f"{V_DIR}/ac_cottage_vanity_{c}.glb", (0.95, 1.90, 0), -0.06),
            (f"{V_DIR}/ac_cottage_desk_{c}.glb", (2.95, 1.85, 0), -0.18),
            # Front row (wide/low pieces: bed, sofa, low_table, tea_set)
            (f"{V_DIR}/ac_cottage_bed_{c}.glb", (-3.25, -1.25, 0), 0.14),
            (f"{V_DIR}/ac_cottage_sofa_{c}.glb", (-0.90, -1.30, 0), 0.05),
            (f"{V_DIR}/ac_cottage_low_table_{c}.glb", (1.25, -1.35, 0), -0.04),
            (f"{V_DIR}/ac_cottage_tea_set_{c}.glb", (3.35, -1.25, 0), -0.16),
        ]
        render_sheet(
            entries,
            f"{PREV_DIR}/v_series_{c}.png",
            eye=(0.05, -10.8, 5.1),
            target=(0.05, 0.25, 0.72),
        )

    # 2. Side-by-side 4-colorway comparison matrices (showing ACNH "同类四色" customization!)
    # Matrix A: Back row = Cupboard (x4), Front row = Sofa (x4)
    entries_a = []
    xs = [-3.30, -1.10, 1.10, 3.30]
    for i, c in enumerate(colors):
        entries_a.append((f"{V_DIR}/ac_cottage_cupboard_{c}.glb", (xs[i], 1.55, 0), 0.10 - i * 0.06))
        entries_a.append((f"{V_DIR}/ac_cottage_sofa_{c}.glb", (xs[i], -1.25, 0), 0.12 - i * 0.08))
    render_sheet(
        entries_a,
        f"{PREV_DIR}/v_colorways_matrix_a.png",
        eye=(0.0, -10.2, 4.4),
        target=(0.0, 0.15, 0.78),
    )

    # Matrix B: Back row = Vanity (x4), Front row = Bed (x4)
    entries_b = []
    for i, c in enumerate(colors):
        entries_b.append((f"{V_DIR}/ac_cottage_vanity_{c}.glb", (xs[i], 1.75, 0), 0.10 - i * 0.06))
        entries_b.append((f"{V_DIR}/ac_cottage_bed_{c}.glb", (xs[i], -1.30, 0), 0.10 - i * 0.06))
    render_sheet(
        entries_b,
        f"{PREV_DIR}/v_colorways_matrix_b.png",
        eye=(0.0, -11.0, 4.9),
        target=(0.0, 0.20, 0.68),
    )


if __name__ == "__main__":
    main()

"""
Headless Blender 5.2.4 standardization pipeline for S-Group CC0 Wildlife & Aquatic Assets:
  - 1 TinyTreats songbird (static)               -> assets/library/wildlife/tt_park_bird.glb
  - 4 Quaternius animated land animals (rigged)  -> assets/library/wildlife/qt_*.glb
  - 6 Quaternius animated cute fish (rigged)     -> assets/library/wildlife/qt_fish_*.glb

All sources are CC0 1.0 Universal (Public Domain):
  - TinyTreats Pretty Park: https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Pretty-Park-1.0
  - Quaternius: https://quaternius.com (via https://github.com/trebeljahr/quaternius-showcase)

Notes:
  - Land animals are grounded with feet at Y=0 (Godot) / Z=0 (Blender) and scaled to
    match Stargrain Valley's ~1.28m chibi student scale.
  - Rigged animations are preserved by scaling the root object cleanly without baking
    translation fcurves.
  - Swimming fish are centered around geometric origin (0,0,0) for water/crate placement.
"""

import os
import bpy
from mathutils import Vector

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
WILD_OUT = os.path.join(PROJECT_ROOT, "assets", "library", "wildlife")
os.makedirs(WILD_OUT, exist_ok=True)

STAGE = "/tmp/starhaven_cc0_staging"
TT_PARK = f"{STAGE}/Tiny-Treats-Pretty-Park-1.0/addons/tiny_treats_pretty_park_set/Assets/gltf"
QT_ANIMALS = f"{STAGE}/quaternius-showcase/public/glb/animals_pack"
QT_FISH = f"{STAGE}/quaternius-showcase/public/glb/cute_fish_pack"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for col in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.actions, bpy.data.armatures):
        for item in list(col):
            try:
                col.remove(item, do_unlink=True)
            except Exception:
                pass


def tune_materials_and_pack(prefix="WildMat"):
    for idx, mat in enumerate(bpy.data.materials):
        if mat.name == "Pigment":
            mat.name = f"{prefix}_{idx}"
        if mat.use_nodes and mat.node_tree:
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                if "Roughness" in bsdf.inputs and not bsdf.inputs["Roughness"].is_linked:
                    bsdf.inputs["Roughness"].default_value = max(0.76, bsdf.inputs["Roughness"].default_value)
                if "Metallic" in bsdf.inputs and not bsdf.inputs["Metallic"].is_linked:
                    bsdf.inputs["Metallic"].default_value = min(0.12, bsdf.inputs["Metallic"].default_value)
    for img in bpy.data.images:
        if img.name in ("Render Result", "Viewer Node"):
            continue
        if img.packed_file is None:
            try:
                img.pack()
            except Exception as e:
                print(f"[WARN] Could not pack {img.name}: {e}")


def measure_evaluated_bounds():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    xs, ys, zs = [], [], []
    tris = 0
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        eval_obj = obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh()
        mw = eval_obj.matrix_world
        tris += sum(len(p.vertices) - 2 for p in mesh.polygons)
        for v in mesh.vertices:
            w = mw @ v.co
            xs.append(w.x)
            ys.append(w.y)
            zs.append(w.z)
        eval_obj.to_mesh_clear()
    return min(xs), max(xs), min(ys), max(ys), min(zs), max(zs), tris


def convert_static(src, out_name, target_height_m):
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=src)
    for o in list(bpy.data.objects):
        if o.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.context.view_layer.update()

    x0, x1, y0, y1, z0, z1, _ = measure_evaluated_bounds()
    s = target_height_m / max(1e-5, z1 - z0)
    for r in [o for o in bpy.data.objects if o.parent is None]:
        r.location *= s
        r.scale *= s
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    x0, x1, y0, y1, z0, z1, tris = measure_evaluated_bounds()
    shift = Vector((-0.5 * (x0 + x1), -0.5 * (y0 + y1), -z0))
    for r in [o for o in bpy.data.objects if o.parent is None]:
        r.location += shift
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)

    tune_materials_and_pack(os.path.splitext(out_name)[0])
    out_path = os.path.join(WILD_OUT, out_name)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_animations=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    x0, x1, y0, y1, z0, z1, tris = measure_evaluated_bounds()
    print(f"[Converted S-Static] {out_name:26s} tris={tris:4d} godot_XYZ=({x1-x0:.3f}, {z1-z0:.3f}, {y1-y0:.3f})m minY={z0:+.4f}")


def convert_rigged(src, out_name, target_dim_m, axis="height", ground=True):
    """Scales rigged animated GLB cleanly via root node transform, preserving all skeletal actions."""
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=src)
    for o in list(bpy.data.objects):
        if o.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.update()

    # Reset frame to 0 (rest/idle pose) before measuring bounds
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()
    x0, x1, y0, y1, z0, z1, _ = measure_evaluated_bounds()
    raw_h = z1 - z0
    raw_len = max(x1 - x0, y1 - y0)
    ref = raw_h if axis == "height" else raw_len
    s = target_dim_m / max(1e-5, ref)

    roots = [o for o in bpy.data.objects if o.parent is None]
    # Wrap roots under a clean root empty so scale & grounding don't fight animated root bone transforms
    wrapper = bpy.data.objects.new(os.path.splitext(out_name)[0] + "_Root", None)
    bpy.context.collection.objects.link(wrapper)
    for r in roots:
        r.parent = wrapper
    wrapper.scale = Vector((s, s, s))
    bpy.context.view_layer.update()

    x0, x1, y0, y1, z0, z1, tris = measure_evaluated_bounds()
    cx = 0.5 * (x0 + x1)
    cy = 0.5 * (y0 + y1)
    cz = z0 if ground else 0.5 * (z0 + z1)
    wrapper.location = Vector((-cx, -cy, -cz))
    bpy.context.view_layer.update()

    tune_materials_and_pack(os.path.splitext(out_name)[0])
    out_path = os.path.join(WILD_OUT, out_name)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_animations=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    x0, x1, y0, y1, z0, z1, tris = measure_evaluated_bounds()
    acts = len(bpy.data.actions)
    print(f"[Converted S-Rigged] {out_name:26s} tris={tris:4d} acts={acts:2d} godot_XYZ=({x1-x0:.3f}, {z1-z0:.3f}, {y1-y0:.3f})m minY={z0:+.4f}")


def main():
    print("=== Converting S-Group CC0 Wildlife & Aquatic Assets ===")
    # 1. Static cute park songbird
    convert_static(f"{TT_PARK}/bird.gltf", "tt_park_bird.glb", target_height_m=0.22)

    # 2. Rigged & animated land wildlife (calibrated to ~1.28m student height)
    convert_rigged(f"{QT_ANIMALS}/Deer.glb", "qt_wild_deer.glb", target_dim_m=1.26, axis="height", ground=True)
    convert_rigged(f"{QT_ANIMALS}/Fox.glb", "qt_wild_fox.glb", target_dim_m=0.56, axis="height", ground=True)
    convert_rigged(f"{QT_ANIMALS}/ShibaInu.glb", "qt_town_shiba.glb", target_dim_m=0.52, axis="height", ground=True)
    convert_rigged(f"{QT_ANIMALS}/Alpaca.glb", "qt_farm_alpaca.glb", target_dim_m=1.28, axis="height", ground=True)

    # 3. Rigged & animated cute river/sea fish (centered at origin for water swimming)
    fish_specs = [
        ("Koi.glb", "qt_fish_koi.glb", 0.46),
        ("Goldfish.glb", "qt_fish_goldfish.glb", 0.36),
        ("Clownfish.glb", "qt_fish_clownfish.glb", 0.34),
        ("MandarinFish.glb", "qt_fish_mandarin.glb", 0.38),
        ("ButterflyFish.glb", "qt_fish_butterfly.glb", 0.40),
        ("RedSnapper.glb", "qt_fish_red_snapper.glb", 0.48),
    ]
    for src_name, out_name, length_m in fish_specs:
        convert_rigged(f"{QT_FISH}/{src_name}", out_name, target_dim_m=length_m, axis="length", ground=False)

    print("=== Done S-Group Wildlife Conversion ===")


if __name__ == "__main__":
    main()

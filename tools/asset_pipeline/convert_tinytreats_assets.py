"""
Headless Blender 5.2.4 standardization & packing pipeline for P-Group CC0 furniture:
  - 7 curated TinyTreats cozy interior/kitchen/bakery/picnic/bath/bench sets -> assets/library/furniture/tt_*.glb
  - 3 curated Quaternius + TinyTreats cozy room furniture sets               -> assets/library/furniture/qt_*.glb

All sources are CC0 1.0 Universal (Public Domain):
  - TinyTreats (Isa Lousberg): https://github.com/TinyTreats-Game-Assets
  - Quaternius: https://quaternius.com (via https://github.com/trebeljahr/quaternius-showcase)

For each asset:
  1. Imports glTF/GLB parts and strips any embedded cameras/lights/animations.
  2. Composes coherent diorama sets calibrated to Stargrain Valley (星穗镇) Q-chibi room zones.
  3. Uniformly scales and strictly aligns world bounding box to bottom-center (X=0, Y=0, min_z=0.0).
  4. Tunes matte PBR roughness (>= 0.78), metallic (<= 0.15), avoids reserved "Pigment" name, packs all textures.
  5. Exports self-contained Y-up GLB 2.0 (+Z front in Godot == -Y front in Blender).
"""

import math
import os
import bpy
from mathutils import Vector, Euler

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
FURN_OUT = os.path.join(PROJECT_ROOT, "assets", "library", "furniture")
os.makedirs(FURN_OUT, exist_ok=True)

STAGE = "/tmp/starhaven_cc0_staging"
TT_KITCHEN = f"{STAGE}/Tiny-Treats-Charming-Kitchen-1.0/addons/tiny_treats_charming_kitchen_set/Assets/gltf"
TT_BAKERY = f"{STAGE}/Tiny-Treats-Baked-Goods-1.0/addons/tiny_treats_baked_goods_set/Assets/gltf"
TT_PICNIC = f"{STAGE}/Tiny-Treats-Pleasant-Picnic-1.0/addons/tiny_treats_pleasant_picnic_set/Assets/gltf"
TT_HOUSE = f"{STAGE}/Tiny-Treats-Homely-House-1.0/addons/tiny_treats_homely_house_set/Assets/gltf"
TT_BATH = f"{STAGE}/Tiny-Treats-Bubbly-Bathroom-1.0/addons/tiny_treats_bubbly_bathroom_set/Assets/gltf"
TT_PARK = f"{STAGE}/Tiny-Treats-Pretty-Park-1.0/addons/tiny_treats_pretty_park_set/Assets/gltf"
QT_HOME = f"{STAGE}/quaternius-showcase/public/glb/house_interior_pack"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for col in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.actions):
        for item in list(col):
            try:
                col.remove(item, do_unlink=True)
            except Exception:
                pass


def import_part(filepath, offset=(0.0, 0.0, 0.0), rot_xyz=(0.0, 0.0, 0.0), local_scale=1.0):
    """Imports a glTF/GLB asset, bakes native import transforms, then places via clean XYZ Euler + scale + offset."""
    if not os.path.exists(filepath):
        raise FileNotFoundError(f"Missing source asset: {filepath}")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=filepath)
    added = [o for o in bpy.data.objects if o not in before]

    # Drop cameras / lights if any
    for o in list(added):
        if o.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(o, do_unlink=True)
            added.remove(o)

    # Clear animations (static furniture)
    for o in added:
        if o.animation_data:
            o.animation_data_clear()

    # Apply native import rotation/scale so world axes (+Z up, -Y front) are clean identity
    bpy.ops.object.select_all(action="DESELECT")
    for o in added:
        o.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    roots = [o for o in added if o.parent is None]
    for r in roots:
        r.rotation_mode = "XYZ"
        r.scale = Vector((local_scale, local_scale, local_scale))
        r.rotation_euler = Euler(rot_xyz, "XYZ")
        r.location = r.location * local_scale + Vector(offset)
    return added


def tune_materials_and_pack(prefix="CC0Mat", recolor_gray_to_oak=False):
    for idx, mat in enumerate(bpy.data.materials):
        if mat.name == "Pigment":
            mat.name = f"{prefix}_Mat_{idx}"
        if mat.use_nodes and mat.node_tree:
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                if "Roughness" in bsdf.inputs and not bsdf.inputs["Roughness"].is_linked:
                    bsdf.inputs["Roughness"].default_value = max(0.78, bsdf.inputs["Roughness"].default_value)
                if "Metallic" in bsdf.inputs and not bsdf.inputs["Metallic"].is_linked:
                    bsdf.inputs["Metallic"].default_value = min(0.15, bsdf.inputs["Metallic"].default_value)
                if recolor_gray_to_oak and "Base Color" in bsdf.inputs and not bsdf.inputs["Base Color"].is_linked:
                    col = bsdf.inputs["Base Color"].default_value
                    # Warm neutral grey shelves into Stargrain honey-oak wood
                    if abs(col[0] - col[1]) < 0.06 and abs(col[1] - col[2]) < 0.06 and 0.15 < col[0] < 0.85:
                        bsdf.inputs["Base Color"].default_value = (0.56, 0.30, 0.11, 1.0)
    for img in bpy.data.images:
        if img.name in ("Render Result", "Viewer Node"):
            continue
        if img.packed_file is None:
            try:
                img.pack()
            except Exception as e:
                print(f"[WARN] Could not pack image {img.name}: {e}")


def finalize_and_export(out_path, uniform_scale, extra_rot_z=0.0, recolor_gray_to_oak=False):
    """Applies uniform scale, optional overall Z rotation, aligns bottom-center to (0,0,0), exports GLB."""
    bpy.context.view_layer.update()

    # Apply per-part transforms first
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    # Optional overall Z rotation + uniform scale
    roots = [o for o in bpy.data.objects if o.parent is None]
    if abs(extra_rot_z) > 1e-6:
        rot_m = Euler((0.0, 0.0, extra_rot_z), "XYZ").to_matrix().to_4x4()
        for r in roots:
            r.matrix_world = rot_m @ r.matrix_world
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bpy.context.view_layer.update()

    for r in roots:
        r.location *= uniform_scale
        r.scale *= uniform_scale

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    xs, ys, zs = [], [], []
    for m in meshes:
        mw = m.matrix_world
        for v in m.data.vertices:
            w = mw @ v.co
            xs.append(w.x)
            ys.append(w.y)
            zs.append(w.z)

    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    min_z = min(zs)
    shift = Vector((-cx, -cy, -min_z))
    for o in bpy.data.objects:
        if o.parent is None:
            o.location += shift

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    # Remove actions before export
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)

    tune_materials_and_pack(
        prefix=os.path.splitext(os.path.basename(out_path))[0],
        recolor_gray_to_oak=recolor_gray_to_oak,
    )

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

    w = max(xs) - min(xs)
    d = max(ys) - min(ys)
    h = max(zs) - min(zs)
    tris = sum(sum(len(p.vertices) - 2 for p in m.data.polygons) for m in meshes)
    packed = sum(1 for img in bpy.data.images if img.packed_file is not None)
    print(f"[Converted P] {os.path.basename(out_path):32s} tris={tris:5d} imgs={packed} godot_XYZ=({w:.3f}, {h:.3f}, {d:.3f})m")


# ---------------------------------------------------------------------------
# 10 Curated P-Group Cozy Furniture Compositions
# Format: (filename, uniform_scale, extra_rot_z, [(src, offset, rot_xyz, local_scale), ...])
# ---------------------------------------------------------------------------
FURNITURE_SPECS = [
    # 1. Cozy kitchen sink counter with dishrack, kettle, cutting board, mug & canisters
    (
        "tt_charming_kitchen_sink.glb",
        0.68,
        0.0,
        False,
        [
            (f"{TT_KITCHEN}/countertop_sink.gltf", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{TT_KITCHEN}/dishrack_plates.gltf", (0.64, 0.22, 1.00), (0, 0, 0.06), 0.70),
            (f"{TT_KITCHEN}/kettle.gltf", (-0.66, 0.06, 1.00), (0, 0, -0.35), 0.58),
            (f"{TT_KITCHEN}/mug_yellow.gltf", (-0.34, -0.52, 1.00), (0, 0, 0.40), 0.56),
            (f"{TT_KITCHEN}/container_kitchen_A_red.gltf", (-0.78, 0.46, 1.00), (0, 0, 0.0), 0.68),
            (f"{TT_KITCHEN}/container_kitchen_B_white.gltf", (-0.42, 0.48, 1.00), (0, 0, 0.15), 0.68),
            (f"{TT_KITCHEN}/cuttingboard.gltf", (-0.68, -0.42, 1.00), (0, 0, 0.10), 0.54),
        ],
    ),
    # 2. Cozy kitchen stove station with stew pot, skillet, kettle, utensils & spice jars
    (
        "tt_charming_hearth_stove.glb",
        0.68,
        0.0,
        False,
        [
            (f"{TT_KITCHEN}/stove.gltf", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{TT_KITCHEN}/pot.gltf", (-0.40, 0.22, 1.00), (0, 0, 0.15), 0.74),
            (f"{TT_KITCHEN}/pan.gltf", (0.40, -0.24, 1.00), (0, 0, -0.38), 0.70),
            (f"{TT_KITCHEN}/kettle.gltf", (0.44, 0.30, 1.00), (0, 0, 0.35), 0.54),
            (f"{TT_KITCHEN}/utensils_cup.gltf", (-0.78, 0.44, 1.00), (0, 0, 0.0), 0.68),
            (f"{TT_KITCHEN}/container_kitchen_A_blue.gltf", (-0.76, -0.24, 1.00), (0, 0, 0.0), 0.64),
            (f"{TT_KITCHEN}/oven_glove.gltf", (0.80, -0.44, 1.00), (0, 0, 0.40), 0.62),
        ],
    ),
    # 3. Artisan bakery & pastry display counter (strawberry cake, apple pie, croissants, waffles, donuts, baguette)
    (
        "tt_bakery_display_table.glb",
        0.68,
        0.0,
        False,
        [
            (f"{TT_KITCHEN}/countertop_straight_A.gltf", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{TT_PICNIC}/serving_tray_round.gltf", (-0.54, 0.24, 1.00), (0, 0, 0.0), 0.70),
            (f"{TT_BAKERY}/cake_strawberry.gltf", (-0.54, 0.24, 1.06), (0, 0, 0.25), 0.46),
            (f"{TT_PICNIC}/serving_tray_square_A.gltf", (0.40, 0.24, 1.00), (0, 0, 0.04), 0.64),
            (f"{TT_BAKERY}/pie_apple.gltf", (0.40, 0.24, 1.05), (0, 0, -0.20), 0.46),
            (f"{TT_BAKERY}/waffle_stacked.gltf", (-0.68, -0.42, 1.00), (0, 0, 0.18), 0.52),
            (f"{TT_BAKERY}/croissant.gltf", (-0.08, -0.22, 1.00), (0, 0, 0.22), 0.52),
            (f"{TT_BAKERY}/croissant.gltf", (0.30, -0.34, 1.00), (0, 0, -0.30), 0.50),
            (f"{TT_BAKERY}/donut_pink.gltf", (0.68, -0.22, 1.00), (0, 0, 0.0), 0.68),
            (f"{TT_BAKERY}/donut_chocolate.gltf", (0.72, -0.50, 1.00), (0, 0, 0.20), 0.68),
            (f"{TT_BAKERY}/cupcake.gltf", (-0.02, 0.42, 1.00), (0, 0, 0.0), 0.64),
            (f"{TT_BAKERY}/baguette.gltf", (-0.16, -0.54, 1.00), (0, 0, 1.52), 0.52),
            (f"{TT_PICNIC}/teapot.gltf", (0.78, 0.48, 1.00), (0, 0, -0.45), 0.48),
        ],
    ),
    # 4. Sunroom indoor picnic tea lounge mat with cushions, basket, tea & fruit
    (
        "tt_picnic_lounge_set.glb",
        0.56,
        0.0,
        False,
        [
            (f"{TT_PICNIC}/picnic_blanket_red.gltf", (0.0, 0.0, 0.06), (0, 0, 0), 0.50),
            (f"{TT_PICNIC}/picnic_basket_square.gltf", (0.0, 0.56, 0.06), (0, 0, 0.06), 0.56),
            (f"{TT_PICNIC}/serving_tray_round.gltf", (0.0, -0.06, 0.06), (0, 0, 0.0), 0.64),
            (f"{TT_PICNIC}/teapot.gltf", (-0.12, -0.02, 0.11), (0, 0, -0.35), 0.46),
            (f"{TT_PICNIC}/grapes_bowl.gltf", (0.16, -0.14, 0.11), (0, 0, 0.20), 0.76),
            (f"{TT_PICNIC}/sandwich.gltf", (0.14, 0.08, 0.11), (0, 0, 0.45), 0.44),
            (f"{TT_PICNIC}/radio.gltf", (0.74, 0.52, 0.06), (0, 0, -0.48), 0.44),
            (f"{TT_PICNIC}/pillow_large_red.gltf", (-0.82, -0.08, 0.17), (math.pi * 0.5, 0, 0.15), 0.60),
            (f"{TT_PICNIC}/pillow_large_green.gltf", (0.82, -0.08, 0.17), (math.pi * 0.5, 0, -0.15), 0.60),
        ],
    ),
    # 5. Cozy wooden porch/sunroom bench nook with folded plaid blanket, parcel, rainboots & doormat
    (
        "tt_homely_bench_nook.glb",
        0.58,
        0.0,
        False,
        [
            (f"{TT_HOUSE}/bench_A.gltf", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{TT_HOUSE}/doormat.gltf", (0.0, -0.78, 0.0), (0, 0, 0), 0.84),
            (f"{TT_HOUSE}/boots.gltf", (1.20, -0.22, 0.0), (0, 0, -0.28), 0.68),
            (f"{TT_HOUSE}/package.gltf", (-1.18, -0.04, 0.0), (0, 0, 0.20), 0.64),
            (f"{TT_PICNIC}/picnic_blanket_green_folded.gltf", (0.48, -0.02, 0.62), (0, 0, -0.15), 0.54),
        ],
    ),
    # 6. Cozy bubbling bathroom vanity with mirror, towels, candle, rubber ducky & houseplant
    (
        "tt_bubbly_bath_vanity.glb",
        0.54,
        0.0,
        False,
        [
            (f"{TT_BATH}/cabinet_bathroom.gltf", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{TT_BATH}/mirror.gltf", (0.0, 0.58, 2.38), (0, 0, 0), 0.85),
            (f"{TT_BATH}/toothbrush_cup_decorated.gltf", (-0.76, 0.16, 1.00), (0, 0, 0.25), 0.65),
            (f"{TT_BATH}/candle.gltf", (0.76, 0.22, 1.00), (0, 0, 0.0), 0.72),
            (f"{TT_BATH}/ducky.gltf", (0.74, -0.32, 1.00), (0, 0, -0.45), 0.62),
            (f"{TT_BATH}/towel_stacked.gltf", (-1.34, 0.08, 0.0), (0, 0, 0.12), 0.75),
            (f"{TT_BATH}/plant.gltf", (1.36, 0.10, 0.0), (0, 0, 0.0), 0.90),
            (f"{TT_BATH}/mat.gltf", (0.0, -1.04, 0.0), (0, 0, 0), 0.70),
        ],
    ),
    # 7. Cozy park wood bench with a cute perched songbird & potted greenery
    (
        "tt_park_bird_bench.glb",
        0.58,
        0.0,
        False,
        [
            (f"{TT_PARK}/bench.gltf", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{TT_PARK}/bird.gltf", (0.72, 0.46, 1.38), (0, 0, -0.35), 0.62),
            (f"{TT_BATH}/plant.gltf", (-1.38, 0.08, 0.0), (0, 0, 0.20), 0.84),
            (f"{TT_PARK}/flower_A.gltf", (1.28, -0.10, 0.0), (0, 0, 0.0), 0.72),
        ],
    ),
    # 8. Quaternius warm wooden double bed + cozy potted plant
    (
        "qt_cozy_wood_bed.glb",
        0.48,
        0.0,
        False,
        [
            (f"{QT_HOME}/Bed_King.glb", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{QT_HOME}/Houseplant_1.glb", (1.88, -1.35, 0.0), (0, 0, 0.30), 1.15),
        ],
    ),
    # 9. Honey-oak display shelf populated with radio, tea mugs, cozy jars, candle & tall potted plant
    (
        "qt_cozy_bookshelf_nook.glb",
        0.34,
        0.0,
        True,
        [
            (f"{QT_HOME}/Bookshelf.glb", (-0.42, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{QT_HOME}/Houseplant_4.glb", (1.32, -0.05, 0.0), (0, 0, 0.25), 2.15),
            # Top tier (z=4.42)
            (f"{TT_PICNIC}/radio.gltf", (-0.82, -0.02, 4.42), (0, 0, 0.16), 0.72),
            (f"{TT_KITCHEN}/mug_yellow.gltf", (0.14, -0.05, 4.42), (0, 0, -0.40), 0.88),
            # Populated mid shelves (Bookshelf tiers at ~3.78, 3.16, 2.54, 1.92, 1.30)
            (f"{TT_PICNIC}/teapot.gltf", (-0.75, -0.02, 3.80), (0, 0, -0.25), 0.62),
            (f"{TT_KITCHEN}/container_kitchen_A_red.gltf", (0.12, -0.02, 3.80), (0, 0, 0.0), 0.78),
            (f"{TT_BATH}/candle.gltf", (-0.85, -0.04, 3.18), (0, 0, 0.0), 0.90),
            (f"{TT_KITCHEN}/container_kitchen_B_white.gltf", (-0.20, -0.02, 3.18), (0, 0, 0.12), 0.82),
            (f"{TT_BATH}/ducky.gltf", (0.34, -0.06, 3.18), (0, 0, -0.35), 0.82),
            (f"{TT_KITCHEN}/container_kitchen_A_blue.gltf", (-0.72, -0.02, 2.55), (0, 0, 0.0), 0.82),
            (f"{TT_KITCHEN}/mug_red.gltf", (-0.12, -0.04, 2.55), (0, 0, 0.28), 0.85),
            (f"{TT_BATH}/towel_stacked.gltf", (-0.52, -0.02, 1.30), (0, 0, 0.08), 0.78),
            (f"{TT_HOUSE}/package.gltf", (0.18, -0.02, 0.68), (0, 0, -0.15), 0.62),
        ],
    ),
    # 10. Cozy round study/reading table + wooden chair + desk lamp + warm mug + tabletop potted plant
    (
        "qt_cozy_study_table.glb",
        0.44,
        0.0,
        True,
        [
            (f"{QT_HOME}/Table_RoundLarge.glb", (0.0, 0.0, 0.0), (0, 0, 0), 0.88),
            (f"{QT_HOME}/Chair_1.glb", (0.0, -1.35, 0.0), (0, 0, math.pi), 0.96),
            (f"{QT_HOME}/Light_Desk.glb", (-0.56, 0.36, 1.24), (0, 0, -0.45), 1.00),
            (f"{TT_KITCHEN}/mug_red.gltf", (0.38, -0.24, 1.24), (0, 0, 0.35), 0.62),
            (f"{TT_BATH}/plant.gltf", (0.72, 0.30, 1.24), (0, 0, 0.20), 0.72),
        ],
    ),
]


def main():
    print("=== Converting 10 P-Group CC0 Cozy Furniture Assets ===")
    for fname, scale, rot_z, recolor_oak, parts in FURNITURE_SPECS:
        clear_scene()
        for src, off, rxyz, ls in parts:
            import_part(src, offset=off, rot_xyz=rxyz, local_scale=ls)
        finalize_and_export(os.path.join(FURN_OUT, fname), scale, extra_rot_z=rot_z, recolor_gray_to_oak=recolor_oak)
    print("=== Done P-Group Furniture Conversion ===")


if __name__ == "__main__":
    main()

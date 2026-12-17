"""
Headless Blender 5.2.4 standardization & packing pipeline for CC0 KayKit assets:
  - 15 curated interior/cafe/kitchen furniture GLBs -> assets/library/furniture/kk_*.glb
  - 6 curated stylized town building GLBs           -> assets/library/buildings/kk_*.glb

For each asset:
  1. Imports one or more KayKit .gltf source files (packing all external PNG textures).
  2. Composes coherent sets (e.g., dining table + 4 chairs, cafe bistro + 2 chairs) in raw KayKit space.
  3. Uniformly scales to calibrated 1.0m Q-chibi / diorama proportions.
  4. Aligns world bounding box strictly to bottom-center origin (X=0, Y=0, min_z=0.0).
  5. Applies transforms, sets pleasant matte PBR roughness (~0.80), exports self-contained Y-up GLB.
"""

import math
import os
import bpy
from mathutils import Vector, Euler

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
FURN_OUT = os.path.join(PROJECT_ROOT, "assets", "library", "furniture")
BLDG_OUT = os.path.join(PROJECT_ROOT, "assets", "library", "buildings")
os.makedirs(FURN_OUT, exist_ok=True)
os.makedirs(BLDG_OUT, exist_ok=True)

KK_FURN = "/tmp/ba_sim_asset_staging/KayKit-Furniture-Bits-1.0/addons/kaykit_furniture_bits/Assets/gltf"
KK_REST = "/tmp/ba_sim_asset_staging/KayKit-Restaurant-Bits-1.0/addons/kaykit_restaurant_bits/Assets/gltf"
KK_CITY = "/tmp/ba_sim_asset_staging/KayKit-City-Builder-Bits-1.0/addons/kaykit_city_builder_bits/Assets/gltf"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_part(filepath, offset=(0.0, 0.0, 0.0), rot_z=0.0, local_scale=1.0):
    """Imports a glTF asset, bakes its native glTF rotation, then applies clean world Z rotation, scale & offset."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=filepath)
    added = [o for o in bpy.data.objects if o not in before]
    # Bake native glTF import transforms so world axes (+Z up, -Y front) are clean identity
    bpy.ops.object.select_all(action="DESELECT")
    for o in added:
        o.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    roots = [o for o in added if o.parent is None]
    for r in roots:
        r.rotation_mode = "XYZ"
        r.scale = Vector((local_scale, local_scale, local_scale))
        r.rotation_euler = Euler((0.0, 0.0, rot_z), "XYZ")
        r.location = r.location * local_scale + Vector(offset)
    return added


def tune_materials_and_pack():
    for mat in bpy.data.materials:
        if mat.use_nodes and mat.node_tree:
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                if "Roughness" in bsdf.inputs and not bsdf.inputs["Roughness"].is_linked:
                    bsdf.inputs["Roughness"].default_value = max(0.76, bsdf.inputs["Roughness"].default_value)
                if "Metallic" in bsdf.inputs and not bsdf.inputs["Metallic"].is_linked:
                    bsdf.inputs["Metallic"].default_value = min(0.15, bsdf.inputs["Metallic"].default_value)
    for img in bpy.data.images:
        if img.packed_file is None:
            try:
                img.pack()
            except Exception as e:
                print(f"[WARN] Could not pack image {img.name}: {e}")


def finalize_and_export(out_path, uniform_scale):
    """Applies scale, aligns bottom-center strictly to (0,0,0), packs textures, exports single-file GLB."""
    bpy.context.view_layer.update()
    # Apply uniform scale via temporary root parent so relative offsets scale together cleanly
    roots = [o for o in bpy.data.objects if o.parent is None]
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

    tune_materials_and_pack()

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    w = max(xs) - min(xs)
    d = max(ys) - min(ys)
    h = max(zs) - min(zs)
    tris = sum(sum(len(p.vertices) - 2 for p in m.data.polygons) for m in meshes)
    packed = sum(1 for img in bpy.data.images if img.packed_file is not None)
    print(f"[Converted KK] {os.path.basename(out_path):34s} tris={tris:5d} imgs={packed} dims=({w:.2f}, {d:.2f}, {h:.2f})m")


# ---------------------------------------------------------------------------
# 15 Curated KayKit Furniture & Cafe/Kitchen Pieces
# ---------------------------------------------------------------------------
FURNITURE_SPECS = [
    (
        "kk_plush_sofa.glb",
        0.64,
        [(f"{KK_FURN}/couch_pillows.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        "kk_cozy_armchair.glb",
        0.64,
        [(f"{KK_FURN}/armchair_pillows.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        "kk_double_bed.glb",
        0.64,
        [(f"{KK_FURN}/bed_double_B.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        "kk_dresser_cabinet.glb",
        0.74,
        [(f"{KK_FURN}/cabinet_medium_decorated.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        "kk_nightstand_lamp.glb",
        0.68,
        [(f"{KK_FURN}/cabinet_small_decorated.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        # Long wooden dining table (3.0x2.0x1.0) + 4 upholstered blue chairs facing inward
        # Note: chair_A has backrest at +Y, facing -Y.
        "kk_dining_table_set.glb",
        0.74,
        [
            (f"{KK_FURN}/table_medium_long.gltf", (0.0, 0.0, 0.0), 0.0, 1.0),
            (f"{KK_FURN}/chair_A.gltf", (-0.70, 1.32, 0.0), 0.0, 1.0),
            (f"{KK_FURN}/chair_A.gltf", (0.70, 1.32, 0.0), 0.0, 1.0),
            (f"{KK_FURN}/chair_A.gltf", (-0.70, -1.32, 0.0), math.pi, 1.0),
            (f"{KK_FURN}/chair_A.gltf", (0.70, -1.32, 0.0), math.pi, 1.0),
        ],
    ),
    (
        # Small round decorated cafe bistro table (1.5x1.5) + 2 cafe chairs facing inward
        # chair_A backrest at +Y -> rot_z=+pi/2 puts backrest at -X (faces +X); rot_z=-pi/2 puts backrest at +X (faces -X)
        "kk_cafe_bistro_table.glb",
        0.74,
        [
            (f"{KK_REST}/table_round_A_small_decorated.gltf", (0.0, 0.0, 0.0), 0.0, 1.0),
            (f"{KK_REST}/chair_A.gltf", (-1.08, 0.0, 0.0), math.pi / 2.0, 1.0),
            (f"{KK_REST}/chair_A.gltf", (1.08, 0.0, 0.0), -math.pi / 2.0, 1.0),
        ],
    ),
    (
        # Richly decorated round feast cafe table + 4 round cafe stools
        "kk_cafe_feast_table.glb",
        0.72,
        [
            (f"{KK_REST}/table_round_A_decorated.gltf", (0.0, 0.0, 0.0), 0.0, 1.0),
            (f"{KK_REST}/chair_stool.gltf", (-1.65, 0.0, 0.0), 0.0, 1.0),
            (f"{KK_REST}/chair_stool.gltf", (1.65, 0.0, 0.0), 0.0, 1.0),
            (f"{KK_REST}/chair_stool.gltf", (0.0, -1.65, 0.0), 0.0, 1.0),
            (f"{KK_REST}/chair_stool.gltf", (0.0, 1.65, 0.0), 0.0, 1.0),
        ],
    ),
    (
        # Low wooden coffee table (top at z=0.50) + stacked books + potted mini succulent
        "kk_low_coffee_table.glb",
        0.74,
        [
            (f"{KK_FURN}/table_low.gltf", (0.0, 0.0, 0.0), 0.0, 1.0),
            (f"{KK_FURN}/book_set.gltf", (-0.42, 0.05, 0.75), 0.25, 0.95),
            (f"{KK_FURN}/cactus_small_A.gltf", (0.55, -0.10, 0.50), 0.0, 0.95),
        ],
    ),
    (
        "kk_floor_lamp.glb",
        0.64,
        [(f"{KK_FURN}/lamp_standing.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        # Full kitchen sink counter station with dish rack & utensils
        "kk_kitchen_sink_counter.glb",
        0.68,
        [(f"{KK_REST}/kitchentable_sink_large_decorated.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        # Multi-burner kitchen stove with stew pot + overhead range hood (extractorhood raw minz=2.0)
        "kk_kitchen_stove_unit.glb",
        0.68,
        [
            (f"{KK_REST}/stove_multi_decorated.gltf", (0, 0, 0), 0.0, 1.0),
            (f"{KK_REST}/extractorhood.gltf", (0, 0.22, 0.72), 0.0, 0.62),
        ],
    ),
    (
        # Kitchen prep island with cutting board, knife & chopped veggies
        "kk_kitchen_prep_island.glb",
        0.68,
        [(f"{KK_REST}/kitchentable_A_large_decorated.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        # Retro mint double-door decorated fridge
        "kk_retro_mint_fridge.glb",
        0.65,
        [(f"{KK_REST}/fridge_A_decorated.gltf", (0, 0, 0), 0.0, 1.0)],
    ),
    (
        # Striped woven rug + cozy floor pillows + medium terracotta potted plant
        "kk_woven_rug_lounge.glb",
        0.74,
        [
            (f"{KK_FURN}/rug_rectangle_stripes_A.gltf", (0.0, 0.0, 0.0), 0.0, 1.0),
            (f"{KK_FURN}/pillow_A.gltf", (-0.55, 0.20, 0.20), 0.35, 1.0),
            (f"{KK_FURN}/pillow_B.gltf", (-0.10, -0.25, 0.20), -0.45, 1.0),
            (f"{KK_FURN}/cactus_medium_A.gltf", (1.05, 0.55, 0.10), 0.0, 1.0),
        ],
    ),
]

# ---------------------------------------------------------------------------
# 6 Curated KayKit City Builder Stylized Town Buildings
# (Scaled cleanly for miniature diorama scale: 2-story ~4.0m, 3-4 story ~5.6-7.0m)
# ---------------------------------------------------------------------------
BUILDING_SPECS = [
    ("kk_corner_awning_shop.glb", 2.40, f"{KK_CITY}/building_A.gltf"),
    ("kk_two_story_townhouse.glb", 2.40, f"{KK_CITY}/building_B.gltf"),
    ("kk_redbrick_corner_apt.glb", 2.25, f"{KK_CITY}/building_C.gltf"),
    ("kk_emerald_rooftop_apt.glb", 2.25, f"{KK_CITY}/building_D.gltf"),
    ("kk_brick_striped_store.glb", 2.45, f"{KK_CITY}/building_E.gltf"),
    ("kk_twin_plaza_arcade.glb", 2.30, f"{KK_CITY}/building_G.gltf"),
]


def main():
    print("=== Converting 15 KayKit Furniture & Cafe Assets ===")
    for fname, scale, parts in FURNITURE_SPECS:
        clear_scene()
        for src, off, rz, ls in parts:
            import_part(src, offset=off, rot_z=rz, local_scale=ls)
        finalize_and_export(os.path.join(FURN_OUT, fname), scale)

    print("=== Converting 6 KayKit City Builder Buildings ===")
    for fname, scale, src in BUILDING_SPECS:
        clear_scene()
        import_part(src)
        finalize_and_export(os.path.join(BLDG_OUT, fname), scale)

    print("=== All 21 KayKit assets converted & standardized ===")


if __name__ == "__main__":
    main()

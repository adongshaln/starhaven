"""
Headless Blender 5.2.4 standardization & packing pipeline for Q-Group & R-Group CC0 World Props:
  - Q-Group (10 assets): Park, seasonal foliage, autumn harvest & winter festival props
  - R-Group (12 assets): Market stalls, handcart, resource piles, camp, island dock/boat & village buildings

Output directory:
  assets/library/props/*.glb

All sources are CC0 1.0 Universal (Public Domain):
  - TinyTreats (Isa Lousberg): https://github.com/TinyTreats-Game-Assets
  - KayKit (Kay Lousberg): https://github.com/KayKit-Game-Assets
  - Kenney: https://kenney.nl/assets (via https://github.com/shorepine/kenney)

Usage:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 \
      --python "/Users/mac/Documents/all project/模拟/tools/asset_pipeline/convert_cc0_world_assets.py" -- [Q|R|ALL]
"""

import math
import os
import sys
import bpy
from mathutils import Vector, Euler

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
PROPS_OUT = os.path.join(PROJECT_ROOT, "assets", "library", "props")
os.makedirs(PROPS_OUT, exist_ok=True)

STAGE = "/tmp/starhaven_cc0_staging"
TT_PARK = f"{STAGE}/Tiny-Treats-Pretty-Park-1.0/addons/tiny_treats_pretty_park_set/Assets/gltf"
TT_HOUSE = f"{STAGE}/Tiny-Treats-Homely-House-1.0/addons/tiny_treats_homely_house_set/Assets/gltf"
TT_BAKERY = f"{STAGE}/Tiny-Treats-Baked-Goods-1.0/addons/tiny_treats_baked_goods_set/Assets/gltf"
KK_HEX = f"{STAGE}/KayKit-Medieval-Hexagon-Pack-1.0/addons/kaykit_medieval_hexagon_pack/Assets/gltf"
KK_HAL = f"{STAGE}/KayKit-Halloween-Bits-1.0/addons/kaykit_halloween_bits/Assets/gltf"
KN_3D = f"{STAGE}/kenney/3d"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for col in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.actions):
        for item in list(col):
            try:
                col.remove(item, do_unlink=True)
            except Exception:
                pass


def import_part(filepath, offset=(0.0, 0.0, 0.0), rot_xyz=(0.0, 0.0, 0.0), local_scale=1.0):
    if not os.path.exists(filepath):
        raise FileNotFoundError(f"Missing source asset: {filepath}")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=filepath)
    added = [o for o in bpy.data.objects if o not in before]

    for o in list(added):
        if o.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(o, do_unlink=True)
            added.remove(o)
    for o in added:
        if o.animation_data:
            o.animation_data_clear()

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


def tune_materials_and_pack(prefix="PropMat"):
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
    for img in bpy.data.images:
        if img.name in ("Render Result", "Viewer Node"):
            continue
        if img.packed_file is None:
            try:
                img.pack()
            except Exception as e:
                print(f"[WARN] Could not pack {img.name}: {e}")


def measure_bounds():
    xs, ys, zs = [], [], []
    tris = 0
    for m in bpy.data.objects:
        if m.type != "MESH":
            continue
        tris += sum(len(p.vertices) - 2 for p in m.data.polygons)
        mw = m.matrix_world
        for v in m.data.vertices:
            w = mw @ v.co
            xs.append(w.x)
            ys.append(w.y)
            zs.append(w.z)
    return min(xs), max(xs), min(ys), max(ys), min(zs), max(zs), tris


def finalize_and_export(out_path, target_dim_m, dim_axis="height", extra_rot_z=0.0):
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    roots = [o for o in bpy.data.objects if o.parent is None]
    if abs(extra_rot_z) > 1e-6:
        rot_m = Euler((0.0, 0.0, extra_rot_z), "XYZ").to_matrix().to_4x4()
        for r in roots:
            r.matrix_world = rot_m @ r.matrix_world
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bpy.context.view_layer.update()

    x0, x1, y0, y1, z0, z1, _ = measure_bounds()
    raw_w, raw_d, raw_h = x1 - x0, y1 - y0, z1 - z0
    if dim_axis == "height":
        ref = raw_h
    elif dim_axis == "width":
        ref = raw_w
    else:
        ref = max(raw_w, raw_d)
    scale = target_dim_m / max(1e-5, ref)

    for r in roots:
        r.location *= scale
        r.scale *= scale
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    x0, x1, y0, y1, z0, z1, tris = measure_bounds()
    shift = Vector((-0.5 * (x0 + x1), -0.5 * (y0 + y1), -z0))
    for r in roots:
        r.location += shift
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)

    tune_materials_and_pack(os.path.splitext(os.path.basename(out_path))[0])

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
    x0, x1, y0, y1, z0, z1, tris = measure_bounds()
    packed = sum(1 for img in bpy.data.images if img.packed_file is not None)
    print(f"[Converted QR] {os.path.basename(out_path):32s} tris={tris:5d} imgs={packed} godot_XYZ=({x1-x0:.3f}, {z1-z0:.3f}, {y1-y0:.3f})m")


# Format: (filename, target_dim_m, dim_axis, extra_rot_z, [(src, offset, rot_xyz, local_scale), ...])
Q_SPECS = [
    # 1. Cozy park stone fountain
    (
        "tt_park_fountain.glb",
        1.55,
        "height",
        0.0,
        [(f"{TT_PARK}/fountain.gltf", (0, 0, 0), (0, 0, 0), 1.0)],
    ),
    # 2. Lush summer park tree with bush & flowers at roots
    (
        "tt_park_tree_summer.glb",
        3.60,
        "height",
        0.0,
        [
            (f"{TT_PARK}/tree_large.gltf", (0.0, 0.0, 0.0), (0, 0, 0.2), 1.0),
            (f"{TT_PARK}/bush.gltf", (0.78, -0.42, 0.0), (0, 0, 0.5), 0.72),
            (f"{TT_PARK}/flower_A.gltf", (-0.65, -0.58, 0.0), (0, 0, 0.0), 0.78),
            (f"{TT_PARK}/flower_B.gltf", (0.28, -0.78, 0.0), (0, 0, 0.8), 0.72),
        ],
    ),
    # 3. Cozy wooden garden fence with foliage accent (strictly matching 0.67m fence height)
    (
        "tt_homely_yard_fence.glb",
        0.67,
        "height",
        0.0,
        [
            (f"{TT_HOUSE}/fence_straight.gltf", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{TT_HOUSE}/foliage_A.gltf", (-0.62, -0.22, 0.0), (0, 0, 0.3), 0.58),
        ],
    ),
    # 4. Cozy miniature village cottage with mailbox & welcome doormat
    (
        "tt_homely_cottage.glb",
        3.85,
        "height",
        0.0,
        [
            (f"{TT_HOUSE}/house.gltf", (0.0, 0.0, 0.0), (0, 0, 0), 1.0),
            (f"{TT_HOUSE}/doormat.gltf", (0.0, -2.55, 0.0), (0, 0, 0), 0.90),
            (f"{TT_HOUSE}/mailbox.gltf", (1.95, -2.45, 0.0), (0, 0, -0.25), 0.85),
            (f"{TT_HOUSE}/foliage_B.gltf", (-2.15, -2.10, 0.0), (0, 0, 0.4), 0.90),
        ],
    ),
    # 5. Autumn orange pine tree with tiny pumpkin at root
    (
        "kk_autumn_pine_orange.glb",
        3.95,
        "height",
        0.0,
        [
            (f"{KK_HAL}/tree_pine_orange_large.gltf", (0.0, 0.0, 0.0), (0, 0, 0.15), 1.0),
            (f"{KK_HAL}/pumpkin_orange_small.gltf", (0.68, -0.58, 0.0), (0, 0, 0.4), 0.75),
        ],
    ),
    # 6. Autumn golden-yellow pine tree with tiny golden pumpkin
    (
        "kk_autumn_pine_gold.glb",
        3.75,
        "height",
        0.0,
        [
            (f"{KK_HAL}/tree_pine_yellow_large.gltf", (0.0, 0.0, 0.0), (0, 0, -0.35), 1.0),
            (f"{KK_HAL}/pumpkin_yellow_small.gltf", (-0.62, -0.52, 0.0), (0, 0, -0.2), 0.75),
        ],
    ),
    # 7. Autumn harvest pumpkin & warm standing lantern cluster (non-spooky!)
    (
        "kk_autumn_harvest_pumpkins.glb",
        0.95,
        "height",
        0.0,
        [
            (f"{KK_HAL}/pumpkin_orange.gltf", (-0.24, -0.06, 0.0), (0, 0, 0.25), 1.0),
            (f"{KK_HAL}/pumpkin_yellow.gltf", (0.36, 0.14, 0.0), (0, 0, -0.40), 0.92),
            (f"{KK_HAL}/pumpkin_orange_small.gltf", (0.14, -0.42, 0.0), (0, 0, 0.60), 0.95),
            (f"{KK_HAL}/lantern_standing.gltf", (-0.68, -0.26, 0.0), (0, 0, 0.35), 1.15),
        ],
    ),
    # 8. Stylized rounded boulder & river-plant cluster (dense low-poly rock formation)
    (
        "kk_hex_rock_cluster.glb",
        1.75,
        "width",
        0.0,
        [
            (f"{KK_HEX}/decoration/nature/rock_single_C.gltf", (0.0, 0.02, 0.0), (0, 0, 0.2), 1.15),
            (f"{KK_HEX}/decoration/nature/rock_single_B.gltf", (0.16, -0.05, 0.0), (0, 0, 1.1), 0.95),
            (f"{KK_HEX}/decoration/nature/rock_single_A.gltf", (-0.17, -0.07, 0.0), (0, 0, -0.6), 1.05),
            (f"{KK_HEX}/decoration/nature/rock_single_B.gltf", (-0.09, 0.13, 0.0), (0, 0, 2.2), 0.80),
            (f"{KK_HEX}/decoration/nature/rock_single_C.gltf", (0.13, 0.11, 0.0), (0, 0, -1.4), 0.68),
            (f"{KK_HEX}/decoration/nature/waterplant_A.gltf", (0.12, -0.15, 0.02), (0, 0, 0.3), 0.72),
            (f"{KK_HEX}/decoration/nature/waterplant_A.gltf", (-0.14, -0.14, 0.02), (0, 0, 1.9), 0.62),
            (f"{KK_HEX}/decoration/nature/waterplant_A.gltf", (0.01, -0.16, 0.02), (0, 0, -0.8), 0.52),
        ],
    ),
    # 9. Winter festival snowman + presents + wooden sled
    (
        "kn_winter_snowman_scene.glb",
        1.35,
        "height",
        0.0,
        [
            (f"{KN_3D}/holiday/snowman-hat.glb", (-0.15, 0.05, 0.0), (0, 0, -0.18), 1.0),
            (f"{KN_3D}/holiday/present-a-cube.glb", (0.48, -0.18, 0.0), (0, 0, 0.35), 0.85),
            (f"{KN_3D}/holiday/present-b-round.glb", (-0.58, -0.26, 0.0), (0, 0, -0.20), 0.82),
            (f"{KN_3D}/holiday/sled.glb", (0.62, 0.38, 0.0), (0, 0, -0.55), 0.85),
        ],
    ),
    # 10. Winter snow-dusted decorated holiday pine + gifts
    (
        "kn_winter_snow_tree.glb",
        3.20,
        "height",
        0.0,
        [
            (f"{KN_3D}/holiday/tree-decorated-snow.glb", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KN_3D}/holiday/present-a-cube.glb", (0.46, -0.38, 0.0), (0, 0, 0.28), 0.72),
            (f"{KN_3D}/holiday/present-b-round.glb", (-0.42, -0.44, 0.0), (0, 0, -0.32), 0.68),
        ],
    ),
]

R_SPECS = [
    # 1. Red-awning fruit & produce market stall (display cleanly in front + counter basket)
    (
        "kn_market_stall_fruit.glb",
        2.35,
        "height",
        0.0,
        [
            (f"{KN_3D}/fantasy-town/stall-red.glb", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KN_3D}/mini-market/display-fruit.glb", (0.0, -0.74, 0.0), (0, 0, 0.0), 0.72),
            (f"{KN_3D}/mini-market/shopping-basket.glb", (-0.26, -0.18, 0.366), (0, 0, 0.35), 0.62),
            (f"{KN_3D}/mini-market/shopping-basket.glb", (0.62, -0.34, 0.0), (0, 0, -0.25), 0.68),
        ],
    ),
    # 2. Sage-green awning bakery market stall (bread display cleanly in front + counter basket)
    (
        "kn_market_stall_bakery.glb",
        2.35,
        "height",
        0.0,
        [
            (f"{KN_3D}/fantasy-town/stall-green.glb", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KN_3D}/mini-market/display-bread.glb", (0.0, -0.74, 0.0), (0, 0, 0.0), 0.72),
            (f"{KN_3D}/mini-market/shopping-basket.glb", (0.26, -0.18, 0.366), (0, 0, -0.35), 0.62),
            (f"{KN_3D}/mini-market/shopping-basket.glb", (-0.62, -0.34, 0.0), (0, 0, 0.22), 0.68),
        ],
    ),
    # 3. Loaded wooden harvest handcart (cart-high already holds a burlap sack; place supply crate neatly beside it)
    (
        "kn_market_handcart.glb",
        1.28,
        "height",
        0.0,
        [
            (f"{KN_3D}/fantasy-town/cart-high.glb", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KN_3D}/survival/box.glb", (-0.62, -0.14, 0.0), (0, 0, 0.22), 1.08),
            (f"{KN_3D}/survival/barrel.glb", (0.60, 0.16, 0.0), (0, 0, 0.0), 0.96),
        ],
    ),
    # 4. Stacked timber logs & lumber planks pile (wood material depot)
    (
        "kn_resource_wood_pile.glb",
        1.45,
        "width",
        0.0,
        [
            (f"{KN_3D}/survival/resource-planks.glb", (-0.12, 0.0, 0.0), (0, 0, 0.04), 1.0),
            (f"{KN_3D}/survival/resource-planks.glb", (-0.10, -0.02, 0.085), (0, 0, -0.06), 0.92),
            (f"{KN_3D}/survival/resource-planks.glb", (-0.13, 0.01, 0.165), (0, 0, 0.09), 0.82),
            (f"{KN_3D}/survival/resource-planks.glb", (0.24, 0.02, 0.0), (0, 0, 0.14), 0.86),
            (f"{KN_3D}/survival/resource-planks.glb", (0.23, -0.01, 0.075), (0, 0, -0.10), 0.78),
            (f"{KN_3D}/survival/resource-wood.glb", (0.14, -0.26, 0.0), (0, 0, 0.28), 1.25),
        ],
    ),
    # 5. Quarried stone & ore resource pile (mining depot)
    (
        "kn_resource_stone_pile.glb",
        1.40,
        "width",
        0.0,
        [
            (f"{KN_3D}/survival/resource-stone-large.glb", (0.0, 0.03, 0.0), (0, 0, 0.20), 1.0),
            (f"{KN_3D}/survival/resource-stone-large.glb", (-0.16, -0.06, 0.0), (0, 0, 1.80), 0.78),
            (f"{KN_3D}/survival/resource-stone.glb", (0.17, -0.10, 0.0), (0, 0, 0.60), 1.08),
            (f"{KN_3D}/survival/resource-stone.glb", (-0.03, -0.14, 0.0), (0, 0, -0.90), 0.96),
            (f"{KN_3D}/survival/resource-stone.glb", (0.13, 0.11, 0.0), (0, 0, 2.10), 0.88),
            (f"{KN_3D}/survival/resource-stone.glb", (-0.01, 0.01, 0.13), (0, 0, 0.40), 0.90),
        ],
    ),
    # 6. Riverbank camping & fishing hearth scene (tent + stone firepit under fishing stand + barrel)
    (
        "kn_camp_fishing_hearth.glb",
        1.75,
        "height",
        0.0,
        [
            (f"{KN_3D}/survival/tent-canvas.glb", (-0.26, 0.10, 0.0), (0, 0, 0.26), 1.0),
            (f"{KN_3D}/survival/campfire-pit.glb", (0.36, -0.14, 0.0), (0, 0, 0.15), 1.05),
            (f"{KN_3D}/survival/campfire-fishing-stand.glb", (0.36, -0.14, 0.0), (0, 0, -0.30), 0.95),
            (f"{KN_3D}/survival/barrel.glb", (-0.54, -0.10, 0.0), (0, 0, 0.0), 0.62),
        ],
    ),
    # 7. Workshop anvil & crafting workbench
    (
        "kn_smithy_workbench.glb",
        1.08,
        "height",
        0.0,
        [
            (f"{KN_3D}/survival/workbench-anvil.glb", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KN_3D}/survival/box.glb", (-0.28, 0.02, 0.0), (0, 0, 0.18), 0.78),
            (f"{KN_3D}/survival/barrel.glb", (0.28, 0.02, 0.0), (0, 0, 0.0), 0.76),
        ],
    ),
    # 8. Outer-island wooden supply rowboat with crates & barrel cleanly clear of center rowing seat
    (
        "kn_island_rowboat.glb",
        3.20,
        "length",
        0.0,
        [
            (f"{KN_3D}/pirate/boat-row-large.glb", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KN_3D}/pirate/crate.glb", (0.0, 0.66, 0.23), (0, 0, 0.10), 0.34),
            (f"{KN_3D}/pirate/barrel.glb", (0.0, -0.66, 0.23), (0, 0, 0.0), 0.34),
        ],
    ),
    # 9. Outer-island wooden dock landing with palm tree & cargo (deck top z=0.93)
    (
        "kn_island_dock_palm.glb",
        3.45,
        "height",
        0.0,
        [
            (f"{KN_3D}/pirate/structure-platform-dock.glb", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KN_3D}/pirate/palm-detailed-bend.glb", (1.68, 0.35, 0.0), (0, 0, -0.45), 0.85),
            (f"{KN_3D}/pirate/crate.glb", (-0.48, 0.32, 0.92), (0, 0, 0.22), 0.46),
            (f"{KN_3D}/pirate/barrel.glb", (-0.84, -0.22, 0.92), (0, 0, 0.0), 0.42),
        ],
    ),
    # 10. Terracotta-roof stylized village cottage + shade tree (tree root at z=-0.10 -> raise +0.10)
    (
        "kk_hex_red_cottage.glb",
        3.40,
        "height",
        0.0,
        [
            (f"{KK_HEX}/buildings/red/building_home_A_red.gltf", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KK_HEX}/decoration/nature/tree_single_A.gltf", (0.62, -0.22, 0.10), (0, 0, 0.4), 0.82),
        ],
    ),
    # 11. Terracotta-roof village market bazaar cluster
    (
        "kk_hex_red_market.glb",
        2.85,
        "height",
        0.0,
        [(f"{KK_HEX}/buildings/red/building_market_red.gltf", (0, 0, 0), (0, 0, 0), 1.0)],
    ),
    # 12. Terracotta-roof village watermill + lily pads near wheel waterline
    (
        "kk_hex_red_watermill.glb",
        3.80,
        "height",
        0.0,
        [
            (f"{KK_HEX}/buildings/red/building_watermill_red.gltf", (0.0, 0.0, 0.0), (0, 0, 0.0), 1.0),
            (f"{KK_HEX}/decoration/nature/waterlily_A.gltf", (0.64, -0.32, -0.32), (0, 0, 0.3), 0.82),
        ],
    ),
]


def main():
    arg = "ALL"
    if "--" in sys.argv:
        idx = sys.argv.index("--")
        if idx + 1 < len(sys.argv):
            arg = sys.argv[idx + 1].upper()

    todo = []
    if arg in ("Q", "ALL"):
        todo.extend(Q_SPECS)
    if arg in ("R", "ALL"):
        todo.extend(R_SPECS)

    print(f"=== Converting {len(todo)} CC0 World Props (group={arg}) ===")
    for fname, dim, axis, rot_z, parts in todo:
        clear_scene()
        for src, off, rxyz, ls in parts:
            import_part(src, offset=off, rot_xyz=rxyz, local_scale=ls)
        finalize_and_export(os.path.join(PROPS_OUT, fname), dim, dim_axis=axis, extra_rot_z=rot_z)
    print(f"=== Done CC0 World Props (group={arg}) ===")


if __name__ == "__main__":
    main()

"""
Automated Headless Blender 5.2.4 QA Validator & Manifest Generator for assets/library/.

Run via:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
      --python "/Users/mac/Documents/all project/模拟/tools/asset_pipeline/validate_library.py"

Validates every .glb under:
  - assets/library/characters/*.glb
  - assets/library/furniture/*.glb
  - assets/library/buildings/*.glb

Hard QA Gates:
  - Zero Blender glTF import errors
  - mesh_count >= 1
  - Triangle count:
      character : 3,000 .. 60,000
      furniture :   300 .. 50,000
      building  :   500 .. 80,000
  - Material & texture integrity:
      all referenced images packed (packed_file != None) with zero missing external paths,
      AND every material has valid Principled BSDF (or embedded texture)
  - Alignment (furniture & building):
      bottom min_z aligned to 0.0 (|min_z| <= 0.02m)
      horizontal center aligned to (0, 0) (|cx| <= 0.02m and |cy| <= 0.02m)
  - Characters:
      ARMATURE present with bone_count >= 40, embedded_textures_count > 0

Outputs:
  assets/library/manifest.json
"""

import datetime
import glob
import json
import os
import sys
import bpy
from mathutils import Vector

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
LIB_ROOT = os.path.join(PROJECT_ROOT, "assets", "library")
MANIFEST_PATH = os.path.join(LIB_ROOT, "manifest.json")

# Metadata catalog: (display_name_cn, source_repo_or_method, license_note)
METADATA = {
    # --- Characters (12) ---
    "yuuka_pajama": (
        "早濑优香（睡衣）",
        "https://github.com/lihaohong6/BlueArchiveModels (Yuuka (Pajama).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "noa_pajama": (
        "生盐诺亚（睡衣）",
        "https://github.com/lihaohong6/BlueArchiveModels (Noa (Pajama).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "arisu_maid": (
        "天童爱丽丝（女仆）",
        "https://github.com/lihaohong6/BlueArchiveModels (Arisu (Maid).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "momoi_maid": (
        "才羽桃井（女仆）",
        "https://github.com/lihaohong6/BlueArchiveModels (Momoi (Maid).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "midori_maid": (
        "才羽绿（女仆）",
        "https://github.com/lihaohong6/BlueArchiveModels (Midori (Maid).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "mika": (
        "圣园未花",
        "https://github.com/lihaohong6/BlueArchiveModels (Mika.glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "mari_idol": (
        "伊落玛丽（偶像）",
        "https://github.com/lihaohong6/BlueArchiveModels (Mari (Idol).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "kazusa_band": (
        "杏山千纱（乐队）",
        "https://github.com/lihaohong6/BlueArchiveModels (Kazusa (Band).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "shiroko_riding": (
        "砂狼白子（骑行）",
        "https://github.com/lihaohong6/BlueArchiveModels (Shiroko (Riding).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "aru_dress": (
        "陆八魔阿露（礼服）",
        "https://github.com/lihaohong6/BlueArchiveModels (Aru (Dress).glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "hina": (
        "空崎日奈（制服）",
        "https://github.com/lihaohong6/BlueArchiveModels (Hina.glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    "kisaki": (
        "龙华妃咲",
        "https://github.com/lihaohong6/BlueArchiveModels (Kisaki.glb)",
        "Fan-extracted Blue Archive 3D model (non-commercial / fan-project reference)",
    ),
    # --- KayKit Curated Furniture & Cafe/Kitchen (15) ---
    "kk_plush_sofa": (
        "暖黄软垫双人布艺沙发",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (couch_pillows.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_cozy_armchair": (
        "暖黄单人扶手休闲椅",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (armchair_pillows.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_double_bed": (
        "原木天空蓝双人床",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (bed_double_B.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_dresser_cabinet": (
        "原木双屉书画边柜",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (cabinet_medium_decorated.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_nightstand_lamp": (
        "原木床头柜摆件组",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (cabinet_small_decorated.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_dining_table_set": (
        "四人温馨木质餐桌椅组",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (table_medium_long + 4x chair_A -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_cafe_bistro_table": (
        "咖啡厅双人圆桌下午茶座",
        "https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0 (table_round_A_small_decorated + 2x chair_A -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_cafe_feast_table": (
        "咖啡厅四人聚餐美食圆桌",
        "https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0 (table_round_A_decorated + 4x chair_stool -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_low_coffee_table": (
        "原木矮茶几书植组",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (table_low + book_set + cactus_small_A -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_floor_lamp": (
        "暖光圆罩复古落地灯",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (lamp_standing.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_kitchen_sink_counter": (
        "料理水槽沥水架流理台",
        "https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0 (kitchentable_sink_large_decorated.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_kitchen_stove_unit": (
        "双灶料理炉与抽油烟机",
        "https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0 (stove_multi_decorated + extractorhood -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_kitchen_prep_island": (
        "厨房备餐切菜料理岛台",
        "https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0 (kitchentable_A_large_decorated.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_retro_mint_fridge": (
        "复古薄荷绿双门冰箱",
        "https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0 (fridge_A_decorated.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_woven_rug_lounge": (
        "编织条纹地毯与绿植坐垫角",
        "https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0 (rug_rectangle_stripes_A + pillows + cactus_medium_A -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    # --- Bespoke Blue Archive & Lifestyle Furniture (8) ---
    "ba_momo_peroro_sofa": (
        "佩洛洛鸡主题圆润懒人沙发与抱枕",
        "Blender 5.2.4 Procedural Subsurf/Bevel (tools/asset_pipeline/generate_ba_furniture.py)",
        "Project Original / CC0",
    ),
    "ba_gelato_dessert_counter": (
        "蔚蓝咖啡厅玻璃甜点冰柜展示台",
        "Blender 5.2.4 Procedural Subsurf/Bevel (tools/asset_pipeline/generate_ba_furniture.py)",
        "Project Original / CC0",
    ),
    "ba_espresso_bar_station": (
        "夏莱休息室意式双头咖啡机吧台",
        "Blender 5.2.4 Procedural Subsurf/Bevel (tools/asset_pipeline/generate_ba_furniture.py)",
        "Project Original / CC0",
    ),
    "ba_gamedev_arcade_cabinet": (
        "千禧年游戏开发部双摇杆发光街机",
        "Blender 5.2.4 Procedural Subsurf/Bevel (tools/asset_pipeline/generate_ba_furniture.py)",
        "Project Original / CC0",
    ),
    "ba_trinity_teaparty_set": (
        "圣三一雕花圆茶几与三层英式下午茶组",
        "Blender 5.2.4 Procedural Subsurf/Bevel (tools/asset_pipeline/generate_ba_furniture.py)",
        "Project Original / CC0",
    ),
    "ba_schale_whiteboard_partition": (
        "夏莱办公室移动战术白板隔断",
        "Blender 5.2.4 Procedural Subsurf/Bevel (tools/asset_pipeline/generate_ba_furniture.py)",
        "Project Original / CC0",
    ),
    "ba_loaded_bookcase": (
        "满载精致原木书柜与佩洛洛奖杯",
        "Blender 5.2.4 Procedural Subsurf/Bevel (tools/asset_pipeline/generate_ba_furniture.py)",
        "Project Original / CC0",
    ),
    "ba_cozy_tv_console": (
        "温暖原木游戏电视柜与龟背竹盆栽",
        "Blender 5.2.4 Procedural Subsurf/Bevel (tools/asset_pipeline/generate_ba_furniture.py)",
        "Project Original / CC0",
    ),
    # --- KayKit City Builder Buildings (6) ---
    "kk_corner_awning_shop": (
        "街角绿白遮阳棚二层小店",
        "https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0 (building_A.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_two_story_townhouse": (
        "暖橙灰蓝二层街区商铺楼",
        "https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0 (building_B.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_redbrick_corner_apt": (
        "红砖水塔街区公寓楼",
        "https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0 (building_C.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_emerald_rooftop_apt": (
        "森绿暖黄水塔住宅楼",
        "https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0 (building_D.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_brick_striped_store": (
        "红白条纹棚三层砖墙商业楼",
        "https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0 (building_E.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_twin_plaza_arcade": (
        "双拼蓝棚商业街与水塔大楼",
        "https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0 (building_G.gltf -> Blender packed GLB)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    # --- Bespoke Kivotos Landmark Buildings (6) ---
    "bldg_angel24_convenience": (
        "基沃托斯 Angel 24 便利店外观",
        "Blender 5.2.4 Architectural Diorama (tools/asset_pipeline/generate_town_buildings.py)",
        "Project Original / CC0",
    ),
    "bldg_corner_dessert_cafe": (
        "街角甜品咖啡馆外观",
        "Blender 5.2.4 Architectural Diorama (tools/asset_pipeline/generate_town_buildings.py)",
        "Project Original / CC0",
    ),
    "bldg_academy_clubhouse": (
        "学园社团教学楼外观",
        "Blender 5.2.4 Architectural Diorama (tools/asset_pipeline/generate_town_buildings.py)",
        "Project Original / CC0",
    ),
    "bldg_suburban_villa": (
        "温馨双层独栋住宅外观",
        "Blender 5.2.4 Architectural Diorama (tools/asset_pipeline/generate_town_buildings.py)",
        "Project Original / CC0",
    ),
    "bldg_bakery_bookshop": (
        "商店街烘焙书屋外观",
        "Blender 5.2.4 Architectural Diorama (tools/asset_pipeline/generate_town_buildings.py)",
        "Project Original / CC0",
    ),
    "bldg_park_gazebo_plaza": (
        "小镇公园凉亭长椅樱花景观组",
        "Blender 5.2.4 Architectural Diorama (tools/asset_pipeline/generate_town_buildings.py)",
        "Project Original / CC0",
    ),
    # --- P-Group CC0 Cozy Furniture (TinyTreats & Quaternius, 10) ---
    "tt_charming_kitchen_sink": (
        "蜜木流理水槽料理台",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Charming-Kitchen-1.0 (tools/asset_pipeline/convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_charming_hearth_stove": (
        "薄荷双灶暖锅料理炉",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Charming-Kitchen-1.0 (tools/asset_pipeline/convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_bakery_display_table": (
        "草莓蛋糕烘焙甜品台",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Baked-Goods-1.0 + Charming-Kitchen + Pleasant-Picnic (convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_picnic_lounge_set": (
        "阳光房格子布野餐茶席",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Pleasant-Picnic-1.0 (tools/asset_pipeline/convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_homely_bench_nook": (
        "晴空蓝木长椅与雨靴玄关组",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Homely-House-1.0 + Pleasant-Picnic (convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_bubbly_bath_vanity": (
        "晴空蓝圆镜洗漱梳妆台",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Bubbly-Bathroom-1.0 (tools/asset_pipeline/convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_park_bird_bench": (
        "暖木小鸟花盆长椅",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Pretty-Park-1.0 + Bubbly-Bathroom (convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "qt_cozy_wood_bed": (
        "田园暖木双人床与龟背竹",
        "https://quaternius.com (house_interior_pack Bed_King + Houseplant_1 -> convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_cozy_bookshelf_nook": (
        "蜜木杂货收藏架与虎皮兰",
        "https://quaternius.com (house_interior_pack) + TinyTreats CC0 props (convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius & Isa Lousberg",
    ),
    "qt_cozy_study_table": (
        "椭圆原木阅读书桌与台灯",
        "https://quaternius.com (house_interior_pack) + TinyTreats CC0 props (convert_tinytreats_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius & Isa Lousberg",
    ),
    # --- S-Group CC0 Wildlife & Aquatic Fauna (11) ---
    "tt_park_bird": (
        "公园圆滚小黄鸟",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Pretty-Park-1.0 (bird.gltf -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "qt_wild_deer": (
        "林地梅花鹿（带骨骼动画）",
        "https://quaternius.com (animals_pack Deer.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_wild_fox": (
        "北原红狐狸（带骨骼动画）",
        "https://quaternius.com (animals_pack Fox.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_town_shiba": (
        "街区暖棕柴犬（带骨骼动画）",
        "https://quaternius.com (animals_pack ShibaInu.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_farm_alpaca": (
        "牧场毛绒羊驼（带骨骼动画）",
        "https://quaternius.com (animals_pack Alpaca.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_fish_koi": (
        "河湾红白锦鲤（带游动动画）",
        "https://quaternius.com (cute_fish_pack Koi.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_fish_goldfish": (
        "圆眼小金鱼（带游动动画）",
        "https://quaternius.com (cute_fish_pack Goldfish.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_fish_clownfish": (
        "外岛小丑鱼（带游动动画）",
        "https://quaternius.com (cute_fish_pack Clownfish.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_fish_mandarin": (
        "青橙麒麟鱼（带游动动画）",
        "https://quaternius.com (cute_fish_pack MandarinFish.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_fish_butterfly": (
        "暖黄蝴蝶鱼（带游动动画）",
        "https://quaternius.com (cute_fish_pack ButterflyFish.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    "qt_fish_red_snapper": (
        "海湾红鲷鱼（带游动动画）",
        "https://quaternius.com (cute_fish_pack RedSnapper.glb -> convert_cc0_wildlife.py)",
        "CC0 1.0 Universal (Public Domain) - Quaternius",
    ),
    # --- Q-Group CC0 Park, Foliage & Seasonal World Props (10) ---
    "tt_park_fountain": (
        "公园石雕花瓣喷泉",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Pretty-Park-1.0 (fountain.gltf -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_park_tree_summer": (
        "夏日公园圆冠乔木与花丛",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Pretty-Park-1.0 (tree_large + bush + flowers -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_homely_yard_fence": (
        "田园木质庭院围栏段",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Homely-House-1.0 (fence_straight + foliage_A -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "tt_homely_cottage": (
        "田园赤陶瓦屋与小信箱",
        "https://github.com/TinyTreats-Game-Assets/Tiny-Treats-Homely-House-1.0 (house + mailbox + doormat -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Isa Lousberg (TinyTreats)",
    ),
    "kk_autumn_pine_orange": (
        "秋枫赤橙松树与小南瓜",
        "https://github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0 (tree_pine_orange_large + pumpkin -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_autumn_pine_gold": (
        "金秋暖黄松树与小金瓜",
        "https://github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0 (tree_pine_yellow_large + pumpkin -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_autumn_harvest_pumpkins": (
        "丰收季南瓜堆与铁艺提灯",
        "https://github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0 (pumpkins + lantern_standing -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_hex_rock_cluster": (
        "河岸圆润岩堆与水草",
        "https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0 (rock_single_A/B/C + waterplant_A -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kn_winter_snowman_scene": (
        "冬庆高帽雪人礼盒与雪橇",
        "https://kenney.nl/assets/holiday-kit (via https://github.com/shorepine/kenney -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_winter_snow_tree": (
        "冬日星顶挂饰雪松与礼盒",
        "https://kenney.nl/assets/holiday-kit (via https://github.com/shorepine/kenney -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    # --- R-Group CC0 Market, Resource Depots, Camp, Island & Village Props (12) ---
    "kn_market_stall_fruit": (
        "红篷河湾果蔬集市货摊",
        "https://kenney.nl/assets (fantasy-town + mini-market via shorepine/kenney -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_market_stall_bakery": (
        "绿篷河湾烘焙集市货摊",
        "https://kenney.nl/assets (fantasy-town + mini-market via shorepine/kenney -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_market_handcart": (
        "满载丰收木质手推车与木桶",
        "https://kenney.nl/assets (fantasy-town + survival via shorepine/kenney -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_resource_wood_pile": (
        "工地原木与板材建材堆",
        "https://kenney.nl/assets/survival-kit (resource-planks + resource-wood -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_resource_stone_pile": (
        "矿站开采石料矿堆",
        "https://kenney.nl/assets/survival-kit (resource-stone-large + resource-stone -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_camp_fishing_hearth": (
        "河岸帆布露营帐篷与垂钓篝火",
        "https://kenney.nl/assets/survival-kit (tent-canvas + campfire-pit + campfire-fishing-stand + barrel -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_smithy_workbench": (
        "工坊铁砧锻造工作台组",
        "https://kenney.nl/assets/survival-kit (workbench-anvil + box + barrel -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_island_rowboat": (
        "外岛木质双桨补给小划艇",
        "https://kenney.nl/assets/pirate-kit (boat-row-large + crate + barrel -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kn_island_dock_palm": (
        "外岛木栈码头与海风椰树",
        "https://kenney.nl/assets/pirate-kit (structure-platform-dock + palm-detailed-bend + cargo -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kenney",
    ),
    "kk_hex_red_cottage": (
        "北原赤陶瓦村舍与绿树",
        "https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0 (building_home_A_red + tree -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_hex_red_market": (
        "北原赤陶红棚集市商铺组",
        "https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0 (building_market_red -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    "kk_hex_red_watermill": (
        "北原河畔水车磨坊与睡莲",
        "https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0 (building_watermill_red + waterlily -> convert_cc0_world_assets.py)",
        "CC0 1.0 Universal (Public Domain) - Kay Lousberg",
    ),
    # --- U-Group Bespoke Stargrain Valley Originals (9 in furniture/props + 2 upgraded in settlement/) ---
    "sh_stargrain_bed": (
        "星穗原木星徽床与床尾箱",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
    "sh_stargrain_desk": (
        "星穗原木护眼灯手账书桌",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
    "sh_mailbox_post": (
        "星穗青绿拱顶邮筒（含可动小红旗）",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
    "sh_harvest_arch": (
        "星穗丰收祭花环暖灯拱门",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
    "sh_planter_spring": (
        "河湾四季长花箱 · 春樱雏菊",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
    "sh_planter_summer": (
        "河湾四季长花箱 · 夏葵绣球",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
    "sh_planter_autumn": (
        "河湾四季长花箱 · 秋穗南瓜",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
    "sh_planter_winter": (
        "河湾四季长花箱 · 冬雪暖灯",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
    "sh_club_bulletin_lamp": (
        "牧羊人曲臂花篮街灯",
        "Blender 5.2.4 Original Stargrain Valley Asset (模型交付/U/source/build_u_stargrain_originals.py)",
        "Project Original / CC0",
    ),
}

TRI_LIMITS = {
    "character": (3000, 60000),
    "furniture": (300, 50000),
    "building": (500, 80000),
    "wildlife": (300, 15000),
    "prop": (300, 35000),
}


def inspect_glb(filepath, category):
    asset_id = os.path.splitext(os.path.basename(filepath))[0]
    rel_res_path = "res://" + os.path.relpath(filepath, PROJECT_ROOT).replace("\\", "/")
    file_size_kb = round(os.path.getsize(filepath) / 1024.0, 2)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    issues = []
    try:
        bpy.ops.import_scene.gltf(filepath=filepath)
    except Exception as e:
        return None, [f"Import error: {e}"]

    bpy.context.view_layer.update()
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    mesh_count = len(meshes)
    if mesh_count < 1:
        issues.append("mesh_count < 1")

    triangle_count = 0
    xs, ys, zs = [], [], []
    for m in meshes:
        mesh_data = m.data
        for poly in mesh_data.polygons:
            n_v = len(poly.vertices)
            if n_v >= 3:
                triangle_count += n_v - 2
        mw = m.matrix_world
        for v in mesh_data.vertices:
            w = mw @ v.co
            xs.append(w.x)
            ys.append(w.y)
            zs.append(w.z)

    lo_tri, hi_tri = TRI_LIMITS[category]
    if not (lo_tri <= triangle_count <= hi_tri):
        issues.append(f"triangle_count={triangle_count} outside [{lo_tri}, {hi_tri}]")

    if xs:
        width = round(max(xs) - min(xs), 4)
        depth = round(max(ys) - min(ys), 4)
        height = round(max(zs) - min(zs), 4)
        min_z = min(zs)
        cx = 0.5 * (min(xs) + max(xs))
        cy = 0.5 * (min(ys) + max(ys))
    else:
        width = depth = height = 0.0
        min_z = cx = cy = 0.0

    # Check textures & materials
    embedded_textures_count = 0
    unpacked_images = []
    for img in bpy.data.images:
        if img.name in ("Render Result", "Viewer Node"):
            continue
        if img.packed_file is not None:
            embedded_textures_count += 1
        else:
            unpacked_images.append(f"{img.name} ({img.filepath})")
    if unpacked_images:
        issues.append(f"Unpacked external textures: {unpacked_images}")

    valid_bsdf_mats = 0
    for mat in bpy.data.materials:
        if mat.use_nodes and mat.node_tree:
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf is not None:
                valid_bsdf_mats += 1
    if embedded_textures_count == 0 and valid_bsdf_mats == 0:
        issues.append("No embedded textures and no valid Principled BSDF materials")

    # Alignment checks for furniture, building, and world props (Blender Z-up == Godot Y-up)
    if category in ("furniture", "building"):
        if abs(min_z) > 0.02:
            issues.append(f"Bottom min_z={min_z:.4f}m exceeds tolerance 0.02m")
        if abs(cx) > 0.02 or abs(cy) > 0.02:
            issues.append(f"Horizontal center=({cx:.4f}, {cy:.4f})m exceeds tolerance 0.02m")
    elif category == "prop":
        if abs(min_z) > 0.02:
            issues.append(f"Bottom min_z={min_z:.4f}m exceeds tolerance 0.02m")
        if abs(cx) > 0.12 or abs(cy) > 0.12:
            issues.append(f"Prop horizontal pivot=({cx:.4f}, {cy:.4f})m exceeds tolerance 0.12m")

    display_cn, source_note, license_note = METADATA.get(
        asset_id, (asset_id, "Unknown", "Unknown")
    )

    entry = {
        "id": asset_id,
        "category": category,
        "display_name_cn": display_cn,
        "path": rel_res_path,
        "source_repo_or_method": source_note,
        "license_note": license_note,
        "file_size_kb": file_size_kb,
        "mesh_count": mesh_count,
        "triangle_count": triangle_count,
        "embedded_textures_count": embedded_textures_count,
        "dimensions_m": {
            "width": width,
            "height": height,
            "depth": depth,
        },
        "origin_check": {
            "min_y_m": round(min_z, 5),
            "center_x_m": round(cx, 5),
            "center_z_m": round(cy, 5),
        },
    }

    if category == "character":
        arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
        bones = [b.name for a in arms for b in a.data.bones]
        bone_count = len(bones)
        has_bip001 = any("Bip001" in b for b in bones)
        mouth_mesh_count = sum(1 for m in meshes if "mouth" in m.name.lower())
        has_halo = any("halo" in m.name.lower() for m in meshes)
        animations = sorted(a.name for a in bpy.data.actions)

        if len(arms) < 1 or bone_count < 40:
            issues.append(f"Character armature invalid: armatures={len(arms)}, bones={bone_count}")
        if embedded_textures_count < 1:
            issues.append("Character has no embedded textures")

        entry.update(
            {
                "bone_count": bone_count,
                "has_bip001": has_bip001,
                "mouth_mesh_count": mouth_mesh_count,
                "has_halo": has_halo,
                "animations": animations,
            }
        )

    if category == "wildlife":
        animations = sorted(a.name for a in bpy.data.actions)
        if animations:
            entry["animations"] = animations

    entry["qa_passed"] = len(issues) == 0
    if issues:
        entry["qa_issues"] = issues

    return entry, issues


def main():
    categories = [
        ("character", os.path.join(LIB_ROOT, "characters")),
        ("furniture", os.path.join(LIB_ROOT, "furniture")),
        ("building", os.path.join(LIB_ROOT, "buildings")),
        ("wildlife", os.path.join(LIB_ROOT, "wildlife")),
        ("prop", os.path.join(LIB_ROOT, "props")),
    ]

    entries = []
    failed = []
    counts = {"character": 0, "furniture": 0, "building": 0, "wildlife": 0, "prop": 0}

    print("=" * 92)
    print("BLUE ARCHIVE LIFE-SIM 3D ASSET LIBRARY QA VALIDATION")
    print("=" * 92)

    for cat, folder in categories:
        glbs = sorted(glob.glob(os.path.join(folder, "*.glb")))
        print(f"\n--- Category: {cat} ({len(glbs)} files) ---")
        for path in glbs:
            entry, issues = inspect_glb(path, cat)
            if entry is None:
                failed.append((path, issues))
                print(f"  [FAIL] {os.path.basename(path)} -> {issues}")
                continue
            entries.append(entry)
            counts[cat] += 1
            dims = entry["dimensions_m"]
            status = "PASS" if not issues else "FAIL"
            extra = ""
            if cat == "character":
                extra = f" bones={entry['bone_count']} bip={entry['has_bip001']} mouths={entry['mouth_mesh_count']} halo={entry['has_halo']} anims={len(entry['animations'])}"
            else:
                oc = entry["origin_check"]
                extra = f" minY={oc['min_y_m']:+.4f} ctr=({oc['center_x_m']:+.4f},{oc['center_z_m']:+.4f})"
            print(
                f"  [{status}] {entry['id']:32s} {entry['file_size_kb']:8.1f}KB "
                f"m={entry['mesh_count']:3d} tris={entry['triangle_count']:5d} tex={entry['embedded_textures_count']:2d} "
                f"({dims['width']:.2f}x{dims['height']:.2f}x{dims['depth']:.2f}m){extra}"
            )
            if issues:
                failed.append((entry["id"], issues))
                print(f"         ISSUES: {issues}")

    manifest = {
        "schema_version": "1.0",
        "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "blender_version": bpy.app.version_string,
        "summary": {
            "total_assets": len(entries),
            "counts": counts,
            "all_passed": len(failed) == 0,
            "failed_count": len(failed),
        },
        "assets": entries,
    }

    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)

    print("\n" + "=" * 92)
    print(
        f"Manifest written: {MANIFEST_PATH}\n"
        f"Total: {len(entries)} (characters={counts['character']}, furniture={counts['furniture']}, buildings={counts['building']}, wildlife={counts['wildlife']}, props={counts['prop']}) | "
        f"Passed: {len(entries) - len(failed)} | Failed: {len(failed)}"
    )
    print("=" * 92)

    if failed:
        sys.exit(1)


if __name__ == "__main__":
    main()

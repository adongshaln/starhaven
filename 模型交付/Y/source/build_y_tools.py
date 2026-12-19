"""
Y-Group: Animal-Crossing-Inspired Tools & DIY Crafting Workbench (同类四色 · 32 GLBs)
8 iconic ACNH lifestyle tools & crafting station x 4 tool colorways (classic/sakura/mint/star):
  1. ac_tool_watering_can_<color>.glb   Chunky gardening watering can w/ brass rose sprinkler & crest
  2. ac_tool_bug_net_<color>.glb        Circular hoop butterfly net w/ billowing GreenhousePane mesh
  3. ac_tool_fishing_rod_<color>.glb    Multi-section fishing pole w/ brass reel, guides, line & bobber
  4. ac_tool_shovel_<color>.glb         D-grip gardening round spade w/ wrapped shaft & scooped blade
  5. ac_tool_axe_<color>.glb            S-curved camp hatchet w/ beveled head & painted cheek accent
  6. ac_tool_slingshot_<color>.glb      Y-forked carved slingshot w/ twin elastic bands & pouch
  7. ac_tool_ladder_<color>.glb         Rope-lashed 5-rung portable cliff climbing wooden ladder
  8. ac_tool_diy_workbench_<color>.glb  Carpenter DIY crafting bench w/ vise, pegboard, tools & Lantern lamp

4 ACNH-Style Tool Colorways ("同类四色"):
  - classic : 经典原木 (Honey Wood / Forest & Terracotta Enamel / WroughtIron / StarBrass)
  - sakura  : 樱粉甜心 (Cream Wood / Sakura Pink Enamel / Berry Wrap / Pearl Steel / StarBrass)
  - mint    : 晴空薄荷 (Birch Wood / Stargrain Mint Enamel / Sunshine Wrap / WroughtIron / StarBrass)
  - star    : 星耀黄金 (Indigo-Walnut Grip / Deluxe StarBrass Gold Tool Heads / Lantern Star Accents)

Outputs:
  模型交付/Y/ac_tool_<piece>_<color>.glb
"""

import math
import os
import sys
import bpy

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
COMMON_DIR = os.path.join(PROJECT_ROOT, "模型交付", "common")
V_SRC_DIR = os.path.join(PROJECT_ROOT, "模型交付", "V", "source")
W_SRC_DIR = os.path.join(PROJECT_ROOT, "模型交付", "W", "source")
OUT_DIR = os.path.join(PROJECT_ROOT, "模型交付", "Y")
os.makedirs(OUT_DIR, exist_ok=True)
sys.path.insert(0, COMMON_DIR)
sys.path.insert(0, V_SRC_DIR)
sys.path.insert(0, W_SRC_DIR)

import valley_kit as vk
from build_v_acnh_series import CozyBuilder
from build_w_furniture import export_glb


TOOL_COLORWAYS = {
    "classic": {
        "cn": "经典原木",
        "wood_main": "D69B56",     # Honey wood handle/bench
        "wood_trim": "A46535",     # Oak trim & grip ends
        "wood_light": "E8BE82",    # Planed workbench top
        "body": "699D5C",          # Classic garden sage-green enamel
        "accent": "DF6844",        # Warm terracotta strap/bobber/wrap
        "wrap": "C8553D",          # Handle grip tape / rope lashing
        "blade": "WroughtIron",    # Forged steel tool head
        "blade_edge": "C8CED4",    # Polished bevel edge
        "fabric_main": "FAF0CE",   # Blueprint paper / bobber half
        "fabric_alt": "699D5C",
        "fabric_accent": "DF6844",
        "ceramic_a": "78BDB5",
        "ceramic_b": "F5E5BF",
        "wicker": "C69252",
        "leaf": "5E9954",
        "blossom": "F49EB2",
        "metal": "StarBrass",
    },
    "sakura": {
        "cn": "樱粉甜心",
        "wood_main": "F0E4D4",     # Milky cream birch
        "wood_trim": "D9C0A2",     # Pale warm oak
        "wood_light": "FAF4EB",    # Bright cream bench top
        "body": "F4A0B6",          # Sweet sakura pink enamel
        "accent": "D65C7E",        # Berry rose accent
        "wrap": "F6CC68",          # Soft lemon-cream ribbon wrap
        "blade": "B6BDC8",         # Soft satin silver blade
        "blade_edge": "E4EAF0",    # Bright silver edge
        "fabric_main": "FFF8EE",
        "fabric_alt": "F4A0B6",
        "fabric_accent": "D65C7E",
        "ceramic_a": "F6BFA2",
        "ceramic_b": "FCE2E8",
        "wicker": "D6B284",
        "leaf": "6EA66B",
        "blossom": "F6D06B",
        "metal": "StarBrass",
    },
    "mint": {
        "cn": "晴空薄荷",
        "wood_main": "DFC294",     # Sunlit drifted oak
        "wood_trim": "B48E5E",     # Warm caramel wood
        "wood_light": "EFE0C0",    # Pale sand bench top
        "body": "48BFB6",          # Stargrain turquoise-mint enamel
        "accent": "F2C249",        # Sunshine yellow accents
        "wrap": "357E94",          # Deep ocean cord wrap
        "blade": "WroughtIron",
        "blade_edge": "CFD8DC",
        "fabric_main": "FBF6E8",
        "fabric_alt": "48BFB6",
        "fabric_accent": "F2C249",
        "ceramic_a": "79B8D8",
        "ceramic_b": "FBF0D2",
        "wicker": "CCAA74",
        "leaf": "589C74",
        "blossom": "F7988A",
        "metal": "StarBrass",
    },
    "star": {
        "cn": "星耀黄金",
        "wood_main": "354D6B",     # Royal night-indigo painted wood
        "wood_trim": "253750",     # Deep midnight trim
        "wood_light": "526E90",    # Starlit slate wood
        "body": "StarBrass",       # Iconic ACNH Golden Tool gleam!
        "accent": "Lantern",       # Warm glowing star accent
        "wrap": "E09D38",          # Golden ochre leather wrap
        "blade": "StarBrass",      # Solid golden forged tool head!
        "blade_edge": "FFF0B8",    # Gleaming gold edge
        "fabric_main": "FFF6DC",
        "fabric_alt": "354D6B",
        "fabric_accent": "E6B54C",
        "ceramic_a": "StarBrass",
        "ceramic_b": "F5E5BF",
        "wicker": "C8984C",
        "leaf": "4E8E72",
        "blossom": "FFE28A",
        "metal": "StarBrass",
    },
}


# =============================================================================
# 1. ac_tool_watering_can_<color>.glb (~0.48 x 0.30 x 0.24m)
# =============================================================================
def build_tool_watering_can(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ToolWateringCan_{color_key}", theme)

    # Plump rounded conical watering can vessel (centered slightly -X so spout extends +X)
    cx = -0.05
    b.add_cyl((cx, 0.115, 0.0), 0.112, 0.095, 0.22, "body", segs=20)
    b.add_torus_ring((cx, 0.022, 0.0), 0.110, 0.014, "metal", segs_u=20, segs_v=8)
    b.add_torus_ring((cx, 0.220, 0.0), 0.095, 0.015, "metal", segs_u=20, segs_v=8)
    # Recessed water fill top with half-shield baffle & accent stripe band around belly
    b.add_cyl((cx, 0.212, 0.0), 0.086, 0.086, 0.014, "WellWater", segs=18)
    b.add_box((cx + 0.042, 0.226, 0.0), (0.085, 0.018, 0.165), "body", bevel=0.006, segs=2)
    b.add_torus_ring((cx, 0.115, 0.0), 0.105, 0.012, "accent", segs_u=20, segs_v=6)

    # Side miniature emblem medallion on both sides (+Z and -Z)
    for sz in (-0.106, 0.106):
        b.add_sphere((cx, 0.12, sz), (0.030, 0.030, 0.012), "metal", u=12, v=6)

    # Continuous smooth sweeping top & rear loop handle
    handle_pts = [
        (cx + 0.055, 0.222, 0.0),
        (cx + 0.025, 0.282, 0.0),
        (cx - 0.045, 0.300, 0.0),
        (cx - 0.125, 0.285, 0.0),
        (cx - 0.182, 0.228, 0.0),
        (cx - 0.205, 0.155, 0.0),
        (cx - 0.185, 0.085, 0.0),
        (cx - 0.105, 0.058, 0.0),
    ]
    b.add_tube(handle_pts, 0.016, "wood_main", segs=10)

    # Tapered diagonal pouring spout extending +X with decorative brass sprinkler rose head!
    spout_pts = [
        (cx + 0.08, 0.065, 0.0),
        (cx + 0.17, 0.135, 0.0),
        (cx + 0.24, 0.215, 0.0),
        (cx + 0.27, 0.248, 0.0),
    ]
    b.add_tube(spout_pts, [0.032, 0.024, 0.018, 0.016], "body", segs=12)
    # Sprinkler rose cone tilted at ~42 deg
    b.add_cyl((cx + 0.295, 0.270, 0.0), 0.018, 0.048, 0.056, "metal", segs=14, rot=(0, 0, -0.78))
    b.add_sphere((cx + 0.315, 0.288, 0.0), (0.042, 0.016, 0.042), "accent", u=12, v=6, rot=(0, 0, -0.78))

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_tool_watering_can_{color_key}.glb", obj)


# =============================================================================
# 2. ac_tool_bug_net_<color>.glb (~0.40 x 1.08 x 0.36m)
# =============================================================================
def build_tool_bug_net(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ToolBugNet_{color_key}", theme)

    # Turned wooden shaft standing vertically (Y=0..0.72m) w/ grip wrap & end charm
    b.add_sphere((0.0, 0.025, 0.0), (0.026, 0.026, 0.026), "metal", u=10, v=8)
    b.add_cyl((0.0, 0.36, 0.0), 0.020, 0.017, 0.68, "wood_main", segs=12)
    # Colorful cushioned handle grip section (Y=0.05..0.24m)
    b.add_cyl((0.0, 0.145, 0.0), 0.024, 0.024, 0.19, "wrap", segs=12)
    for ry in (0.055, 0.235, 0.685):
        b.add_torus_ring((0.0, ry, 0.0), 0.023, 0.007, "metal", segs_u=14, segs_v=6)

    # Circular rim hoop rising above collar (center Y=0.88m, radius 0.18m, facing +Z)
    b.add_torus_ring((0.0, 0.88, 0.0), 0.182, 0.016, "body", segs_u=28, segs_v=10, rot=(math.pi * 0.5, 0, 0))
    # Joint ferrule binding hoop to handle
    b.add_cyl((0.0, 0.70, 0.0), 0.024, 0.028, 0.055, "metal", segs=12)

    # Softly billowing translucent net bag draping gently backward (-Z) from the hoop!
    net_pts = [
        (0.0, 0.88, -0.01),
        (0.0, 0.86, -0.12),
        (0.0, 0.81, -0.24),
        (0.0, 0.75, -0.34),
        (0.0, 0.72, -0.39),
    ]
    net_radii = [0.178, 0.165, 0.135, 0.088, 0.028]
    b.add_tube(net_pts, net_radii, "GreenhousePane", segs=20, cap=True)
    # Decorative colored stitched fabric rim band & cute pom-pom at net tail tip!
    b.add_torus_ring((0.0, 0.875, -0.045), 0.174, 0.012, "accent", segs_u=24, segs_v=6, rot=(math.pi * 0.5, 0, 0))
    b.add_sphere((0.0, 0.715, -0.405), (0.032, 0.032, 0.032), "accent", u=10, v=8)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_tool_bug_net_{color_key}.glb", obj)


# =============================================================================
# 3. ac_tool_fishing_rod_<color>.glb (~0.18 x 1.24 x 0.44m)
# =============================================================================
def build_tool_fishing_rod(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ToolFishingRod_{color_key}", theme)

    # Gently flexed multi-section fishing pole rising from bottom grip (0,0,0) and arching slightly +Z!
    rod_pts = [
        (0.0, 0.02, -0.10),
        (0.0, 0.28, -0.09),
        (0.0, 0.58, -0.06),
        (0.0, 0.88, 0.00),
        (0.0, 1.12, 0.11),
        (0.0, 1.23, 0.24),
    ]
    rod_r = [0.020, 0.017, 0.014, 0.011, 0.008, 0.006]
    b.add_tube(rod_pts, rod_r, "body", segs=12)

    # Chunky cork/wood handle grip + metal end cap & collar rings
    b.add_cyl((0.0, 0.14, -0.096), 0.025, 0.023, 0.24, "wood_main", segs=12)
    b.add_cyl((0.0, 0.02, -0.10), 0.025, 0.025, 0.024, "metal", segs=12)
    for ry, rz in [(0.26, -0.09), (0.58, -0.06), (0.88, 0.00)]:
        b.add_torus_ring((0.0, ry, rz), 0.018, 0.006, "wrap", segs_u=12, segs_v=6)

    # Spinning brass reel mounted cleanly at front of handle (Y=0.29, Z=-0.03)
    b.add_box((0.0, 0.29, -0.06), (0.022, 0.026, 0.055), "metal", bevel=0.004, segs=1)
    b.add_cyl((0.0, 0.29, -0.015), 0.042, 0.042, 0.052, "metal", segs=14, rot=(0, 0, math.pi * 0.5))
    b.add_cyl((0.0, 0.29, -0.015), 0.032, 0.032, 0.058, "accent", segs=14, rot=(0, 0, math.pi * 0.5))
    # Tiny crank arm on right of reel
    b.add_tube([(0.030, 0.29, -0.015), (0.058, 0.29, -0.015), (0.062, 0.34, 0.01)], 0.007, "metal", segs=6)
    b.add_sphere((0.072, 0.34, 0.01), (0.014, 0.014, 0.014), "wood_trim", u=8, v=6)

    # 3 tiny metal line-guide eyelets along front of pole
    for gy, gz in [(0.62, -0.038), (0.90, 0.022), (1.13, 0.128)]:
        b.add_torus_ring((0.0, gy, gz), 0.015, 0.004, "metal", segs_u=10, segs_v=6)

    # Fishing line dropping cleanly from rod tip down to iconic 2-tone round bobber float & hook!
    b.add_tube([(0.0, 1.23, 0.24), (0.0, 0.72, 0.24)], 0.0035, "fabric_main", segs=6)
    # Classic two-tone red/accent + ivory fishing bobber at Y=0.68, Z=0.24!
    b.add_sphere((0.0, 0.695, 0.24), (0.044, 0.038, 0.044), "accent", u=14, v=8)
    b.add_sphere((0.0, 0.665, 0.24), (0.042, 0.034, 0.042), "fabric_main", u=14, v=8)
    b.add_torus_ring((0.0, 0.680, 0.24), 0.044, 0.005, "metal", segs_u=16, segs_v=6)
    # Short leader line & curved brass J-hook below bobber
    b.add_tube([(0.0, 0.635, 0.24), (0.0, 0.50, 0.24), (0.0, 0.46, 0.265), (0.0, 0.49, 0.295)], 0.005, "metal", segs=6)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_tool_fishing_rod_{color_key}.glb", obj)


# =============================================================================
# 4. ac_tool_shovel_<color>.glb (~0.24 x 0.98 x 0.12m)
# =============================================================================
def build_tool_shovel(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ToolShovel_{color_key}", theme)

    # Classic ACNH chunky flat-scooped rounded spade blade at bottom (Y=0..0.30m)
    b.add_box((0.0, 0.215, 0.0), (0.21, 0.155, 0.024), "blade", bevel=0.009, segs=2)
    # Sleek flattened rounded-point spade tip (thin Z=0.020m so side & front silhouettes are crisp!)
    b.add_sphere((0.0, 0.135, 0.0), (0.106, 0.135, 0.014), "blade_edge", u=16, v=10)
    # Slight scoop rim & top foot-step flange
    b.add_box((0.0, 0.290, 0.012), (0.22, 0.024, 0.042), "blade", bevel=0.007, segs=2)
    # Decorative painted accent emblem on spade face
    b.add_sphere((0.0, 0.205, 0.015), (0.036, 0.036, 0.010), "accent", u=10, v=6)

    # Brass socket collar connecting blade to turned wood shaft (Y=0.28..0.82m)
    b.add_cyl((0.0, 0.34, 0.0), 0.032, 0.026, 0.12, "metal", segs=12)
    b.add_cyl((0.0, 0.59, 0.0), 0.023, 0.022, 0.44, "wood_main", segs=12)
    # Colorful painted decorative band rings on shaft
    b.add_cyl((0.0, 0.56, 0.0), 0.025, 0.025, 0.12, "body", segs=12)
    for ry in (0.50, 0.62):
        b.add_torus_ring((0.0, ry, 0.0), 0.025, 0.006, "metal", segs_u=14, segs_v=6)

    # Iconic ACNH chunky wooden D-grip handle at top (Y=0.80..0.98m)!
    b.add_cyl((0.0, 0.82, 0.0), 0.028, 0.028, 0.05, "metal", segs=12)
    for sx in (-1, 1):
        arm = [(0.0, 0.82, 0.0), (sx * 0.078, 0.86, 0.0), (sx * 0.088, 0.945, 0.0)]
        b.add_tube(arm, 0.017, "wood_trim", segs=10)
    b.add_cyl((0.0, 0.955, 0.0), 0.022, 0.022, 0.19, "wrap", segs=12, rot=(0, 0, math.pi * 0.5))
    for sx in (-0.092, 0.092):
        b.add_sphere((sx, 0.955, 0.0), (0.024, 0.024, 0.024), "metal", u=10, v=8)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_tool_shovel_{color_key}.glb", obj)


# =============================================================================
# 5. ac_tool_axe_<color>.glb (~0.34 x 0.86 x 0.10m)
# =============================================================================
def build_tool_axe(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ToolAxe_{color_key}", theme)

    # Ergonomic S-curved hardwood axe handle rising from Y=0.02 to Y=0.84m
    handle_pts = [
        (-0.02, 0.03, 0.0),
        (0.01, 0.22, 0.0),
        (-0.015, 0.48, 0.0),
        (0.01, 0.72, 0.0),
        (0.00, 0.84, 0.0),
    ]
    b.add_tube(handle_pts, [0.030, 0.024, 0.022, 0.025, 0.026], "wood_main", segs=12)
    # Colorful wrapped leather grip near bottom + brass lanyard ring
    b.add_tube([(-0.015, 0.07, 0.0), (0.008, 0.24, 0.0)], [0.029, 0.027], "wrap", segs=12)
    b.add_torus_ring((-0.02, 0.02, 0.0), 0.024, 0.007, "metal", segs_u=12, segs_v=6, rot=(math.pi * 0.5, 0, 0))
    # Brass pommel wedge cap at top of handle
    b.add_cyl((0.0, 0.845, 0.0), 0.027, 0.024, 0.024, "metal", segs=12)

    # Chunky beveled single-bit camp axe head extending toward +X (Y=0.64..0.82m)!
    # Eye poll wrapping around handle
    b.add_box((-0.02, 0.74, 0.0), (0.11, 0.125, 0.072), "blade", bevel=0.016, segs=2)
    # Flared axe cheek & curved cutting bit
    b.add_box((0.095, 0.735, 0.0), (0.145, 0.165, 0.048), "blade", rot=(0, 0, -0.06), bevel=0.014, segs=2)
    # Gleaming sharpened edge bevel on front (+X)
    b.add_box((0.170, 0.730, 0.0), (0.045, 0.185, 0.020), "blade_edge", rot=(0, 0, -0.06), bevel=0.008, segs=2)
    # Cute painted stripe & brass rivet pins on axe cheek!
    b.add_box((0.065, 0.74, 0.0), (0.055, 0.135, 0.056), "body", bevel=0.008, segs=2)
    for sz in (-0.036, 0.036):
        b.add_sphere((-0.02, 0.74, sz), (0.016, 0.016, 0.009), "metal", u=8, v=6)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_tool_axe_{color_key}.glb", obj)


# =============================================================================
# 6. ac_tool_slingshot_<color>.glb (~0.24 x 0.36 x 0.12m)
# =============================================================================
def build_tool_slingshot(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ToolSlingshot_{color_key}", theme)

    # Chunky carved wooden slingshot handle & Y-fork arms (H=0.35m)
    b.add_cyl((0.0, 0.095, 0.0), 0.026, 0.028, 0.17, "wood_main", segs=12)
    b.add_sphere((0.0, 0.016, 0.0), (0.027, 0.020, 0.027), "metal", u=10, v=6)
    b.add_cyl((0.0, 0.09, 0.0), 0.030, 0.030, 0.105, "wrap", segs=12)
    for ry in (0.04, 0.14):
        b.add_torus_ring((0.0, ry, 0.0), 0.030, 0.006, "metal", segs_u=14, segs_v=6)

    # Flared Y-fork arms left & right
    for sx in (-1, 1):
        arm = [
            (0.0, 0.17, 0.0),
            (sx * 0.052, 0.23, 0.0),
            (sx * 0.095, 0.31, 0.0),
            (sx * 0.102, 0.345, 0.0),
        ]
        b.add_tube(arm, [0.025, 0.022, 0.020, 0.019], "wood_main", segs=10)
        b.add_torus_ring((sx * 0.100, 0.335, 0.0), 0.022, 0.007, "metal", segs_u=12, segs_v=6)
        # Elastic band sweeping gracefully back (-Z) to center pouch!
        band = [
            (sx * 0.100, 0.335, -0.008),
            (sx * 0.068, 0.320, -0.052),
            (sx * 0.028, 0.312, -0.088),
        ]
        b.add_tube(band, 0.009, "body", segs=8)

    # Stitched soft leather/colored pouch at center of bands + decorative star badge on fork center!
    b.add_box((0.0, 0.312, -0.095), (0.072, 0.056, 0.024), "accent", bevel=0.010, segs=2)
    b.add_sphere((0.0, 0.185, 0.024), (0.022, 0.022, 0.010), "metal", u=10, v=6)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_tool_slingshot_{color_key}.glb", obj)


# =============================================================================
# 7. ac_tool_ladder_<color>.glb (~0.46 x 1.18 x 0.12m)
# =============================================================================
def build_tool_ladder(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ToolLadder_{color_key}", theme)

    # Twin sturdy rounded timber side rails (slightly leaning 4 deg for natural prop silhouette)
    for sx in (-0.19, 0.19):
        b.add_tube([(sx, 0.02, 0.025), (sx, 1.16, -0.025)], [0.032, 0.029], "wood_main", segs=12)
        b.add_sphere((sx, 1.165, -0.025), (0.031, 0.026, 0.031), "metal", u=10, v=6)
        b.add_cyl((sx, 0.025, 0.025), 0.034, 0.032, 0.045, "wood_trim", segs=12)

    # 5 chunky wooden rungs with criss-cross colored hemp/rope lashings at every joint!
    for i in range(5):
        t = (i + 0.55) / 5.1
        ry = 0.04 + t * 1.08
        rz = 0.025 - t * 0.050
        b.add_cyl((0.0, ry, rz + 0.022), 0.022, 0.022, 0.44, "wood_light", segs=12, rot=(0, 0, math.pi * 0.5))
        # Rope lashings binding rung to both rails
        for sx in (-0.19, 0.19):
            b.add_torus_ring((sx, ry, rz + 0.010), 0.035, 0.011, "wrap", segs_u=14, segs_v=6, rot=(0.65, 0, 0.65))
            b.add_torus_ring((sx, ry, rz + 0.010), 0.035, 0.011, "accent", segs_u=14, segs_v=6, rot=(-0.65, 0, -0.65))

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_tool_ladder_{color_key}.glb", obj)


# =============================================================================
# 8. ac_tool_diy_workbench_<color>.glb (~1.38 x 1.24 x 0.74m, desk/feature)
# =============================================================================
def build_tool_diy_workbench(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_ToolDIYWorkbench_{color_key}", theme)

    # Heavy carpenter workbench legs & pegged side stretchers (W=1.34, counter Y=0.76, pegboard H=1.24m)
    for sx in (-0.58, 0.58):
        for sz in (-0.28, 0.28):
            b.add_box((sx, 0.37, sz), (0.088, 0.74, 0.088), "wood_trim", bevel=0.014, segs=2)
        b.add_box((sx, 0.20, 0.0), (0.064, 0.068, 0.58), "wood_main", bevel=0.010, segs=2)
    # Lower storage shelf (Y=0.20m) holding stacked lumber planks & paint cans!
    b.add_box((0.0, 0.20, 0.0), (1.18, 0.042, 0.56), "wood_main", bevel=0.010, segs=2)
    # Stacked lumber planks on left lower shelf
    for k in range(3):
        b.add_box((-0.26, 0.242 + k * 0.042, 0.02), (0.52, 0.036, 0.24), "wood_light", rot=(0, 0.06 * (k - 1), 0), bevel=0.008, segs=1)
    # Paint cans & wooden toolbox on right lower shelf!
    for px, pz, pc in [(0.26, 0.08, "body"), (0.42, -0.06, "accent")]:
        b.add_cyl((px, 0.31, pz), 0.068, 0.068, 0.17, pc, segs=14)
        b.add_cyl((px, 0.398, pz), 0.070, 0.070, 0.018, "metal", segs=14)
    # Under-counter tool drawer centered
    b.add_box((0.0, 0.62, 0.0), (1.16, 0.16, 0.58), "wood_main", bevel=0.014, segs=2)
    b.add_box((0.18, 0.62, 0.295), (0.54, 0.12, 0.028), "body", bevel=0.008, segs=2)
    b.add_box((0.18, 0.62, 0.318), (0.14, 0.028, 0.022), "metal", bevel=0.006, segs=1)

    # Thick butcher-block work surface (Y = 0.76m)
    b.add_box((0.0, 0.755, 0.0), (1.36, 0.074, 0.68), "wood_light", bevel=0.020, segs=3)

    # Iconic front-left carpenter's wood vise clamp with twin guide rods & brass T-bar handle!
    b.add_box((-0.40, 0.70, 0.365), (0.34, 0.11, 0.055), "wood_trim", bevel=0.012, segs=2)
    for vx in (-0.49, -0.31):
        b.add_cyl((vx, 0.70, 0.35), 0.012, 0.012, 0.10, "metal", segs=8, rot=(math.pi * 0.5, 0, 0))
    b.add_cyl((-0.40, 0.70, 0.415), 0.022, 0.022, 0.05, "metal", segs=12, rot=(math.pi * 0.5, 0, 0))
    b.add_cyl((-0.40, 0.70, 0.435), 0.012, 0.012, 0.22, "metal", segs=10, rot=(0, 0, math.pi * 0.5))
    for vx in (-0.51, -0.29):
        b.add_sphere((vx, 0.70, 0.435), (0.018, 0.018, 0.018), "accent", u=8, v=6)

    # Rear wooden pegboard tool wall (Z = -0.30, rising to Y = 1.24m) with top shelf & hanging tools!
    peg_col = "wood_light" if color_key == "star" else "body"
    b.add_box((0.0, 1.00, -0.30), (1.30, 0.48, 0.044), "wood_main", bevel=0.014, segs=2)
    b.add_box((0.0, 1.00, -0.275), (1.20, 0.38, 0.018), peg_col, bevel=0.008, segs=1)
    b.add_box((0.0, 1.24, -0.26), (1.34, 0.042, 0.15), "wood_light", bevel=0.012, segs=2)
    # Hanging wrench, saw & wood mallet silhouettes mounted on pegboard (Z=-0.25)
    # 1) Wrench left
    b.add_box((-0.40, 1.01, -0.252), (0.032, 0.22, 0.016), "blade", bevel=0.005, segs=1)
    b.add_torus_ring((-0.40, 1.12, -0.252), 0.034, 0.010, "blade", segs_u=12, segs_v=6, rot=(math.pi * 0.5, 0, 0))
    # 2) Hand saw center-left
    b.add_box((-0.14, 1.00, -0.252), (0.28, 0.075, 0.012), "blade_edge", rot=(0, 0, 0.12), bevel=0.003, segs=1)
    b.add_box((-0.27, 0.99, -0.248), (0.09, 0.11, 0.024), "accent", bevel=0.008, segs=2)
    # 3) Carpenter square ruler center-right
    b.add_box((0.20, 1.08, -0.252), (0.20, 0.028, 0.012), "metal", bevel=0.003, segs=1)
    b.add_box((0.115, 0.99, -0.252), (0.028, 0.20, 0.012), "metal", bevel=0.003, segs=1)
    # 4) Warm articulated DIY Lantern work lamp mounted on right pegboard corner!
    lamp_arm = [(0.50, 1.25, -0.24), (0.52, 1.38, -0.18), (0.44, 1.32, -0.02)]
    b.add_tube(lamp_arm, 0.012, "metal", segs=8)
    b.add_cyl((0.42, 1.24, 0.01), 0.095, 0.042, 0.11, "body", segs=14, rot=(0.22, 0, 0.18))
    b.add_sphere((0.41, 1.21, 0.02), (0.055, 0.042, 0.055), "Lantern", u=10, v=8)

    # Tabletop crafting clutter (Y = 0.792m):
    # 1) Unrolled DIY blueprint scroll with brass paperweight!
    b.add_box((-0.02, 0.798, 0.04), (0.44, 0.012, 0.32), "fabric_main", bevel=0.003, segs=1)
    b.add_cyl((-0.24, 0.812, 0.04), 0.020, 0.020, 0.33, "fabric_main", segs=12, rot=(math.pi * 0.5, 0, 0))
    b.add_cyl((0.20, 0.812, 0.04), 0.020, 0.020, 0.33, "fabric_main", segs=12, rot=(math.pi * 0.5, 0, 0))
    # 2) Wooden carpenter hammer lying on left of workbench
    b.add_cyl((-0.44, 0.812, 0.06), 0.016, 0.015, 0.28, "wood_main", segs=10, rot=(math.pi * 0.5, 0.45, 0))
    b.add_box((-0.38, 0.822, -0.06), (0.11, 0.054, 0.054), "blade", rot=(0, 0.45, 0), bevel=0.010, segs=2)
    # 3) Tin of nails & wooden glue bottle on right of workbench
    b.add_cyl((0.44, 0.845, 0.08), 0.054, 0.054, 0.105, "accent", segs=14)
    b.add_cyl((0.55, 0.855, -0.06), 0.036, 0.028, 0.125, "ceramic_b", segs=12)
    b.add_cyl((0.55, 0.935, -0.06), 0.018, 0.006, 0.045, "accent", segs=10)
    # Top pegboard shelf jars
    for sx, sc in [(-0.46, "ceramic_a"), (-0.34, "accent"), (0.18, "ceramic_b")]:
        b.add_cyl((sx, 1.315, -0.25), 0.038, 0.038, 0.11, sc, segs=12)
        b.add_cyl((sx, 1.375, -0.25), 0.034, 0.034, 0.018, "metal", segs=12)

    obj = b.build_object()
    return export_glb(OUT_DIR, f"ac_tool_diy_workbench_{color_key}.glb", obj)


Y_BUILDERS = [
    ("ac_tool_watering_can", "园艺浇水壶", build_tool_watering_can),
    ("ac_tool_bug_net", "手作捕虫网", build_tool_bug_net),
    ("ac_tool_fishing_rod", "手作钓竿与浮标", build_tool_fishing_rod),
    ("ac_tool_shovel", "园艺圆头铁铲", build_tool_shovel),
    ("ac_tool_axe", "露营短柄斧", build_tool_axe),
    ("ac_tool_slingshot", "星芒木弹弓", build_tool_slingshot),
    ("ac_tool_ladder", "便携攀岩木梯", build_tool_ladder),
    ("ac_tool_diy_workbench", "手作 DIY 工具台", build_tool_diy_workbench),
]


def main():
    print("=== Building Y-Group ACNH Tools & DIY Workbench (8 x 4 = 32 GLBs) ===")
    total = 0
    for base, cn, fn in Y_BUILDERS:
        for ckey, theme in TOOL_COLORWAYS.items():
            w, h, d, miny, tris, mats = fn(ckey, theme)
            total += 1
            if ckey == "classic":
                print(f"[Built Y] {base:24s} (x4) | XYZ=({w:.3f}x{h:.3f}x{d:.3f})m | tris={tris:4d} | mats={','.join(mats)}")
    print(f"=== Done Y-Group: {total} GLBs ===")


if __name__ == "__main__":
    main()

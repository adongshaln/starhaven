"""Group O Modeler for Stargrain Valley (星穗镇) — 田埂门两扇可动木田门.

Delivers 2 self-contained GLB 2.0 gate leaves into `/Users/mac/Documents/all project/模拟/模型交付/O/`:
  1. field_gate.glb   (主入口单扇, X in [-0.49, +0.49], Y in [0, <=0.72], Z in [-0.07, +0.07], <=900 tris)
  2. field_hurdle.glb (简洁原木侧门扇, X in [-0.49, +0.49], Y in [0, <=0.72], Z in [-0.07, +0.07], <=900 tris)

Reference: `assets/library/settlement/fence.glb` (height 0.668m, rails around Y=0.205m & Y=0.480m).
Runtime rotates each gate leaf around local x = -0.50 (left hinge). Neither model includes posts, ground,
text, transparency, cameras, lights, or animations.

Usage:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/O/source/build_group_o.py"
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector, Matrix

ROOT = "/Users/mac/Documents/all project/模拟"
COMMON_DIR = os.path.join(ROOT, "模型交付", "common")
OUT_O = os.path.join(ROOT, "模型交付", "O")
OUT_SRC = os.path.join(OUT_O, "source")

if COMMON_DIR not in sys.path:
    sys.path.insert(0, COMMON_DIR)

import valley_kit as vk  # noqa: E402

# Align rail centers directly to assets/library/settlement/fence.glb (minY=0, rail1~0.205, rail2~0.480)
RAIL_BOT_Y = 0.205
RAIL_TOP_Y = 0.480


def _add_chamfer_box(size_g, center_g, color_or_mat, rot_g=(0, 0, 0), bevel=0.006):
    """Low-poly crisp chamfered wooden bar (bevel_seg=1 -> only ~44 tris per board)."""
    return vk.add_box(size_g, center_g, color_or_mat, rot_g=rot_g, bevel=bevel, bevel_seg=1, smooth=False)


def _add_diag_brace(p0_g, p1_g, thickness_y, depth_z, color_or_mat, bevel=0.005):
    """Builds a crisp diagonal wooden strut spanning from p0 to p1 in XY plane."""
    x0, y0, z0 = p0_g
    x1, y1, z1 = p1_g
    cx = 0.5 * (x0 + x1)
    cy = 0.5 * (y0 + y1)
    cz = 0.5 * (z0 + z1)
    dx = x1 - x0
    dy = y1 - y0
    length = math.hypot(dx, dy)
    ang_z = math.atan2(dy, dx)
    return _add_chamfer_box((length, thickness_y, depth_z), (cx, cy, cz), color_or_mat, rot_g=(0, 0, ang_z), bevel=bevel)


def build_field_gate():
    """field_gate.glb: Main entrance swing gate leaf with slats, diagonal brace, brass hinges, and sea-teal latch/badge."""
    vk.clear_scene()

    # 1. Left & right outer vertical stiles grounded at Y = 0.000 (keeps bottom strictly >= 0)
    # Hinge stile slightly recessed on -X so brass hinge knuckle hits exact -0.490 without overhang
    _add_chamfer_box((0.064, 0.640, 0.056), (-0.436, 0.320, 0.0), "oak", bevel=0.006)
    _add_chamfer_box((0.064, 0.640, 0.056), (0.436, 0.320, 0.0), "oak", bevel=0.006)
    # Warm bark end-grain caps at stile tops (<= 0.654m)
    _add_chamfer_box((0.054, 0.014, 0.048), (-0.436, 0.647, 0.0), "bark", bevel=0.0)
    _add_chamfer_box((0.054, 0.014, 0.048), (0.436, 0.647, 0.0), "bark", bevel=0.0)

    # 2. Horizontal top & bottom rails (aligned with fence.glb rails at 0.205 & 0.480)
    _add_chamfer_box((0.920, 0.072, 0.044), (0.0, RAIL_BOT_Y, 0.0), "honey_wood", bevel=0.006)
    _add_chamfer_box((0.920, 0.072, 0.044), (0.0, RAIL_TOP_Y, 0.0), "honey_wood", bevel=0.006)

    # 3. Diagonal brace on back side (-Z) rising from lower-left hinge corner toward upper-right latch
    _add_diag_brace((-0.405, 0.220, -0.020), (0.405, 0.468, -0.020), 0.058, 0.032, "cedar", bevel=0.004)

    # 4. Three arched vertical slats/pickets on front (+Z) giving distinct crafted silhouette (peak <= 0.706m)
    for sx, h_top, col in (
        (-0.220, 0.672, "honey_wood"),
        (0.000, 0.706, "DCA15D"),
        (0.220, 0.672, "honey_wood"),
    ):
        y_bot = 0.068
        h = h_top - y_bot
        _add_chamfer_box((0.098, h, 0.032), (sx, y_bot + h * 0.5, 0.028), col, bevel=0.006)

    # 5. Blue-green recognition accent on upper center slat (both +Z & -Z so visible from either side)
    _add_chamfer_box((0.106, 0.058, 0.096), (0.0, 0.605, 0.006), "3CA69C", bevel=0.005)
    _add_chamfer_box((0.052, 0.052, 0.102), (0.0, 0.605, 0.006), "56CFC4", rot_g=(0, 0, math.pi * 0.25), bevel=0.004)

    # 6. Small StarBrass hinges on LEFT (-X edge strictly hitting X = -0.490)
    for hy in (RAIL_BOT_Y, RAIL_TOP_Y):
        # Vertical hinge knuckle barrel at (-0.476 .. -0.490 -> radius 0.014 centered at x = -0.476)
        vk.add_cyl(0.014, 0.014, 0.076, (-0.476, hy, 0.0), "StarBrass", seg=6, bevel_caps=0.0, smooth=True)
        # Front & back brass strap arms hugging the rail
        _add_chamfer_box((0.132, 0.034, 0.064), (-0.412, hy, 0.0), "StarBrass", bevel=0.003)

    # 7. Brass latch plate + blue-green latch bar & handle catch on RIGHT (+X reaching exact +0.490)
    _add_chamfer_box((0.090, 0.056, 0.074), (0.434, RAIL_TOP_Y, 0.0), "StarBrass", bevel=0.004)
    # Sea-teal sliding latch bolt extending out to +0.490
    _add_chamfer_box((0.120, 0.030, 0.090), (0.430, RAIL_TOP_Y, 0.0), "329E95", bevel=0.004)
    # Rounded blue-green pull knob on front & back of latch
    _add_chamfer_box((0.036, 0.048, 0.124), (0.382, RAIL_TOP_Y + 0.014, 0.0), "4CC8BD", bevel=0.006)

    # 2 top corner dowel pegs (clean low-poly wood joinery accent)
    for px in (-0.436, 0.436):
        _add_chamfer_box((0.022, 0.022, 0.068), (px, RAIL_TOP_Y, 0.0), "bark", bevel=0.0)

    return vk.finalize_and_export(
        "field_gate",
        os.path.join(OUT_O, "field_gate.glb"),
        os.path.join(OUT_SRC, "field_gate.blend"),
    )


def build_field_hurdle():
    """field_hurdle.glb: Clean timber side gate/hurdle matching fence.glb (2 rails + 1 brace, <=900 tris)."""
    vk.clear_scene()

    # 1. Left & right slim vertical timber frame stiles grounded at Y = 0.000
    # Leftmost hinge stile at x=-0.456 (outer edge -0.488), right stile at x=+0.456 (outer edge +0.488)
    _add_chamfer_box((0.064, 0.652, 0.056), (-0.456, 0.326, 0.0), "oak", bevel=0.007)
    _add_chamfer_box((0.064, 0.652, 0.056), (0.456, 0.326, 0.0), "oak", bevel=0.007)
    _add_chamfer_box((0.054, 0.014, 0.048), (-0.456, 0.659, 0.0), "bark", bevel=0.003)
    _add_chamfer_box((0.054, 0.014, 0.048), (0.456, 0.659, 0.0), "bark", bevel=0.003)

    # 2. Two horizontal timber planks spanning full gate width X = -0.490 .. +0.490
    # Exact rail Y centers 0.205m and 0.480m matching fence.glb
    _add_chamfer_box((0.980, 0.084, 0.050), (0.0, RAIL_BOT_Y, 0.0), "honey_wood", bevel=0.007)
    _add_chamfer_box((0.980, 0.084, 0.050), (0.0, RAIL_TOP_Y, 0.0), "honey_wood", bevel=0.007)

    # Subtle center vertical batten for crisp agrarian hurdle rhythm without obscuring simplicity
    _add_chamfer_box((0.064, 0.500, 0.038), (0.0, 0.340, 0.014), "DCA15D", bevel=0.006)

    # 3. One clean diagonal timber brace from lower-left to upper-right on opposite side (-Z)
    _add_diag_brace((-0.428, 0.218, -0.020), (0.428, 0.468, -0.020), 0.058, 0.034, "cedar", bevel=0.005)

    # 4. Left hinge iron/wood collars keeping visual hinge edge pinned neatly near X = -0.490
    for hy in (RAIL_BOT_Y, RAIL_TOP_Y):
        _add_chamfer_box((0.072, 0.046, 0.070), (-0.454, hy, 0.0), "iron", bevel=0.004)
        _add_chamfer_box((0.022, 0.022, 0.068), (0.456, hy, 0.0), "bark", bevel=0.003)

    return vk.finalize_and_export(
        "field_hurdle",
        os.path.join(OUT_O, "field_hurdle.glb"),
        os.path.join(OUT_SRC, "field_hurdle.blend"),
    )


if __name__ == "__main__":
    build_field_gate()
    build_field_hurdle()
    print("[GROUP O BUILD COMPLETE]")

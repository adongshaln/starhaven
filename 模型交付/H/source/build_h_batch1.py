"""Group H Batch 1 (Priority): ui_satchel, ui_letter, ui_atlas, ui_register.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/H/source/build_h_batch1.py"
"""

import math
import os
import sys
from mathutils import Vector

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/H/source")
import h_kit as hk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/H"


def build_ui_satchel():
    """ui_satchel: 珊瑚橘双扣学生书包加四角星挂饰."""
    hk.clear_scene()

    # Main rounded satchel pouch body (coral orange #FF8061)
    hk.add_box((0.76, 0.56, 0.34), (0, 0.29, 0), "coral", bevel=0.075, bevel_seg=3)
    # Recessed lower gusset & side depth seam
    hk.add_box((0.72, 0.14, 0.36), (0, 0.10, 0), "E6684C", bevel=0.04, bevel_seg=2)

    # Overlapping upper curved flap (coral + ivory stitched trim edge)
    hk.add_box((0.79, 0.34, 0.39), (0, 0.45, 0.02), "coral", rot_g=(0.06, 0, 0), bevel=0.065, bevel_seg=3)
    hk.add_box((0.74, 0.045, 0.03), (0, 0.30, 0.205), "ivory", bevel=0.014, bevel_seg=2)

    # Deep navy top carry handle arch curving UP (+Y) above satchel
    hk.add_torus(0.15, 0.042, (0, 0.62, 0.01), "deep_navy", major_seg=18, minor_seg=10, rot_g=(-math.pi * 0.5, 0, 0), arc_rad=math.pi)
    for sx in (-1, 1):
        hk.add_cyl(0.036, 0.040, 0.07, (sx * 0.15, 0.61, 0.01), "BrassMetal", seg=10, bevel_caps=0.008)

    # Twin honey-yellow front straps & gleaming brass buckles
    for sx in (-1, 1):
        x = sx * 0.19
        hk.add_box((0.088, 0.36, 0.042), (x, 0.34, 0.212), "honey", bevel=0.015, bevel_seg=2)
        # Brass buckle frame + pin bar
        hk.add_box((0.115, 0.085, 0.056), (x, 0.25, 0.220), "BrassMetal", bevel=0.012, bevel_seg=2)
        hk.add_box((0.064, 0.042, 0.064), (x, 0.25, 0.222), "coral", bevel=0.006, bevel_seg=1)
        hk.add_box((0.115, 0.018, 0.066), (x, 0.25, 0.224), "BrassMetal", bevel=0.004, bevel_seg=1)

    # Side D-rings + prominent 4-point golden star charm dangling on right (+X)
    for sx in (-1, 1):
        hk.add_torus(0.045, 0.014, (sx * 0.40, 0.44, 0.03), "deep_navy", major_seg=14, minor_seg=8, rot_g=(0, math.pi * 0.5, 0))
    # Charm strap & 4-point chunky star on +X front-right
    hk.add_cyl(0.015, 0.015, 0.10, (0.41, 0.35, 0.09), "ivory", seg=8, rot_g=(0.25, 0, -0.15), bevel_caps=0.004)
    hk.add_star_3d((0.42, 0.23, 0.14), 0.135, 0.058, 0.065, 4, "honey", rot_g=(0.05, -0.25, 0.12))
    hk.add_sphere((0.042, 0.042, 0.042), (0.42, 0.23, 0.14), "BrassMetal", seg=10, rings=6)

    hk.finalize_ui_icon("ui_satchel", OUT_DIR, target_span=0.92)


def build_ui_letter():
    """ui_letter: 白蓝空邮信封配红封蜡."""
    hk.clear_scene()

    # Tilted plump ivory airmail envelope standing cleanly toward (0, 0.30, 1)
    tilt = (math.radians(-10), math.radians(10), math.radians(12))
    # Envelope thick rounded body
    hk.add_box((0.76, 0.52, 0.14), (0, 0.36, 0), "ivory", rot_g=tilt, bevel=0.038, bevel_seg=3)

    # Bold 3D beveled airmail border bars (alternating periwinkle & coral) along top and bottom edges
    rm = hk.g2b_rot(tilt).to_matrix()

    def env_pt(lx, ly, lz):
        # Convert Godot local (lx, ly, lz) -> rotated by tilt
        vb = hk.g2b(lx, ly, lz)
        wb = rm @ vb
        return (wb.x, 0.36 + wb.z, -wb.y)

    for row_y in (-0.215, 0.215):
        for i in range(6):
            lx = -0.30 + i * 0.12
            col = "periwinkle" if i % 2 == 0 else "coral"
            z_off = 0.095 if row_y > 0 else 0.072
            hk.add_box((0.085, 0.036, 0.024), env_pt(lx, row_y, z_off), col, rot_g=tilt, bevel=0.008, bevel_seg=1)

    # Sculpted overlapping front triangular flap (slightly raised ivory + crisp blue trim)
    flap_pts = [(-0.35, 0.22), (0.35, 0.22), (0.0, -0.04)]
    hk.add_extruded_poly(flap_pts, 0.045, env_pt(0, 0, 0.070), "white", rot_g=tilt, bevel=0.014, bevel_seg=2)
    for sx in (-1, 1):
        ang = sx * 0.64
        hk.add_box((0.36, 0.028, 0.022), env_pt(sx * 0.165, 0.085, 0.082), "periwinkle", rot_g=(tilt[0], tilt[1], tilt[2] + ang), bevel=0.005, bevel_seg=1)

    # Chunky tomato-red wax seal with raised golden-ivory star right at flap tip!
    seal_p = env_pt(0.0, -0.045, 0.105)
    hk.add_cyl(0.118, 0.108, 0.055, seal_p, "tomato", seg=18, rot_g=(math.pi * 0.5 + tilt[0], tilt[1], tilt[2]), bevel_caps=0.018)
    # Wax drip collar ring
    hk.add_torus(0.108, 0.024, seal_p, "tomato", major_seg=18, minor_seg=8, rot_g=(math.pi * 0.5 + tilt[0], tilt[1], tilt[2]))
    # Embossed 4-point honey-gold star in center of seal
    star_p = env_pt(0.0, -0.045, 0.132)
    hk.add_star_3d(star_p, 0.068, 0.030, 0.026, 4, "honey", rot_g=tilt)

    hk.finalize_ui_icon("ui_letter", OUT_DIR, target_span=0.92)


def build_ui_atlas():
    """ui_atlas: 蓝绿色折叠地形图配黄铜指南针."""
    hk.clear_scene()

    # 3-panel accordion-folded thick topographic map standing slightly tilted back
    panel_w = 0.28
    panel_h = 0.62
    panel_d = 0.048
    angles = (-0.34, 0.26, -0.30)
    # Compute hinged centers
    pts_x = [-0.24, 0.0, 0.24]
    pts_z = [0.02, -0.03, 0.02]
    for i, (px, pz, yaw) in enumerate(zip(pts_x, pts_z, angles)):
        # Crisp ivory border frame + sea-teal map face
        hk.add_box((panel_w, panel_h, panel_d), (px, 0.34, pz), "ivory", rot_g=(-0.14, yaw, 0), bevel=0.018, bevel_seg=2)
        hk.add_box((panel_w - 0.045, panel_h - 0.055, panel_d + 0.010), (px, 0.34, pz + 0.004), "sea_teal", rot_g=(-0.14, yaw, 0), bevel=0.010, bevel_seg=1)

    # Sculpted 3D contour terrain mounds & blue river ribbon across map faces
    hk.add_sphere((0.11, 0.13, 0.065), (-0.19, 0.42, 0.075), "mint", seg=12, rings=8)
    hk.add_sphere((0.08, 0.10, 0.055), (-0.17, 0.45, 0.095), "honey", seg=10, rings=7)
    hk.add_sphere((0.10, 0.11, 0.055), (0.03, 0.48, 0.045), "leaf", seg=12, rings=8)
    # Winding periwinkle river path
    hk.add_tube_path(
        [(-0.26, 0.20, 0.075), (-0.06, 0.34, 0.032), (0.10, 0.44, 0.045), (0.26, 0.50, 0.075)],
        [0.026, 0.024, 0.024, 0.022],
        "periwinkle",
        seg=8,
    )

    # Bold round brass pocket compass nestled cleanly in front-right (+X, +Z)
    cx, cy, cz = 0.21, 0.20, 0.16
    c_rot = (math.radians(52), math.radians(-18), 0.0)
    hk.add_cyl(0.165, 0.165, 0.065, (cx, cy, cz), "BrassMetal", seg=22, rot_g=c_rot, bevel_caps=0.012)
    hk.add_cyl(0.135, 0.135, 0.072, (cx, cy, cz), "deep_navy", seg=20, rot_g=c_rot, bevel_caps=0.006)
    # Top hanging compass ring
    hk.add_torus(0.045, 0.014, (cx - 0.03, cy + 0.145, cz - 0.06), "BrassMetal", major_seg=14, minor_seg=8, rot_g=(math.radians(52), math.radians(-18), 0))
    # Coral & ivory compass needle + center brass pin
    hk.add_box((0.038, 0.018, 0.18), (cx, cy + 0.018, cz + 0.022), "coral", rot_g=(math.radians(-38), math.radians(-18), math.radians(22)), bevel=0.006, bevel_seg=1)
    hk.add_sphere((0.026, 0.026, 0.026), (cx, cy + 0.020, cz + 0.024), "BrassMetal", seg=10, rings=6)

    hk.finalize_ui_icon("ui_atlas", OUT_DIR, target_span=0.92)


def build_ui_register():
    """ui_register: 蓝紫色活页排班簿配铅笔."""
    hk.clear_scene()

    tilt = (math.radians(-16), math.radians(-10), math.radians(6))
    # Thick periwinkle binder cover + layered ivory paper block
    hk.add_box((0.56, 0.72, 0.12), (0, 0.38, 0), "periwinkle", rot_g=tilt, bevel=0.030, bevel_seg=2)
    hk.add_box((0.49, 0.65, 0.14), (0.015, 0.38, 0.012), "ivory", rot_g=tilt, bevel=0.018, bevel_seg=2)
    # Front soft cover flap slightly open / proud
    hk.add_box((0.52, 0.68, 0.045), (-0.01, 0.39, 0.075), "periwinkle", rot_g=tilt, bevel=0.022, bevel_seg=2)
    # Crisp ivory badge frame & ruled accent bars on cover (zero text)
    hk.add_box((0.30, 0.16, 0.022), (-0.01, 0.48, 0.105), "ivory", rot_g=tilt, bevel=0.008, bevel_seg=1)
    hk.add_box((0.22, 0.040, 0.020), (-0.01, 0.31, 0.115), "sea_teal", rot_g=tilt, bevel=0.006, bevel_seg=1)

    # 5 gleaming BrassMetal spiral binder rings along left spine
    for i in range(5):
        ry = 0.14 + i * 0.12
        hk.add_torus(0.055, 0.016, (-0.27, ry, 0.03 + (ry - 0.38) * 0.25), "BrassMetal", major_seg=14, minor_seg=8, rot_g=(0, math.pi * 0.5, 0.15))

    # 3 colorful 3D index tabs along right edge (+X)
    for ry, col in ((0.54, "coral"), (0.39, "honey"), (0.24, "sea_teal")):
        hk.add_box((0.095, 0.095, 0.034), (0.29, ry, 0.01 + (ry - 0.38) * 0.25), col, rot_g=tilt, bevel=0.014, bevel_seg=2)

    # Chunky hexagonal honey-yellow pencil resting diagonally across front (+Z)
    p_rot = (math.radians(-16), math.radians(-10), math.radians(-34))
    hk.add_cyl(0.042, 0.042, 0.54, (0.06, 0.34, 0.14), "honey", seg=6, rot_g=p_rot, bevel_caps=0.004)
    # Wood cone + deep-navy graphite tip (top-left end)
    # Compute axis direction of rotated cylinder (local Y axis)
    rm = hk.g2b_rot(p_rot).to_matrix()
    axis_b = rm @ Vector((0, 0, 1)) if False else None
    dir_b = hk.g2b_rot(p_rot).to_matrix() @ Vector((0, 0, 1))
    # Godot vector from Blender dir_b: (dir_b.x, dir_b.z, -dir_b.y)
    dx, dy, dz = dir_b.x, dir_b.z, -dir_b.y
    hk.add_cyl(0.042, 0.014, 0.085, (0.06 + dx * 0.31, 0.34 + dy * 0.31, 0.14 + dz * 0.31), "warm_wood", seg=6, rot_g=p_rot, bevel_caps=0.002)
    hk.add_cyl(0.014, 0.003, 0.038, (0.06 + dx * 0.365, 0.34 + dy * 0.365, 0.14 + dz * 0.365), "deep_navy", seg=6, rot_g=p_rot, bevel_caps=0.001)
    # Brass ferrule + coral eraser (bottom-right end)
    hk.add_cyl(0.043, 0.043, 0.055, (0.06 - dx * 0.29, 0.34 - dy * 0.29, 0.14 - dz * 0.29), "BrassMetal", seg=12, rot_g=p_rot, bevel_caps=0.004)
    hk.add_cyl(0.040, 0.038, 0.055, (0.06 - dx * 0.34, 0.34 - dy * 0.34, 0.14 - dz * 0.34), "coral", seg=12, rot_g=p_rot, bevel_caps=0.010)

    hk.finalize_ui_icon("ui_register", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_satchel()
    build_ui_letter()
    build_ui_atlas()
    build_ui_register()

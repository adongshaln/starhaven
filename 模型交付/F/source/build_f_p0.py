"""Build Group F P0 Models: club_junction.glb and evening_easel.glb.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/F/source/build_f_p0.py"
"""

import math
import os
import sys

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/common")
import valley_kit as vk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/F"
SRC_DIR = os.path.join(OUT_DIR, "source")


def build_club_junction():
    """River-bend irrigation display piece (max 0.66 x 0.52 x 0.66 m)."""
    vk.clear_scene()

    # 1. Warm honey-oak & dressed-stone display plinth (0.60 x 0.064 x 0.60 m)
    vk.add_box((0.60, 0.036, 0.60), (0, 0.018, 0), "oak", bevel=0.010, bevel_seg=2)
    vk.add_box((0.575, 0.032, 0.575), (0, 0.048, 0), "stone", bevel=0.008, bevel_seg=1)
    # Brass corner brackets on wooden base
    for sx in (-1, 1):
        for sz in (-1, 1):
            vk.add_box((0.042, 0.032, 0.042), (sx * 0.282, 0.020, sz * 0.282), "StarBrass", bevel=0.004, bevel_seg=1)

    # 2. Four elevated cyan-green mini farm terrace islands separated by the 3 canal arms (+Z, +X, -X)
    #    and a unified back terrace spanning -Z
    BASE_Y = 0.064
    TURF_H = 0.072
    TURF_TOP = BASE_Y + TURF_H  # 0.136 m

    # Back half-terrace (-Z side, Z in [-0.275, -0.045])
    vk.add_box((0.55, TURF_H, 0.23), (0.0, BASE_Y + TURF_H * 0.5, -0.16), "pine", bevel=0.008, bevel_seg=1)
    vk.add_box((0.535, 0.016, 0.215), (0.0, TURF_TOP + 0.004, -0.16), "338A78", bevel=0.005, bevel_seg=1)

    # Front-left & front-right corner terrace blocks (Z in [0.045, 0.275], X outside canal)
    for sx in (-1, 1):
        vk.add_box((0.225, TURF_H, 0.225), (sx * 0.162, BASE_Y + TURF_H * 0.5, 0.162), "pine", bevel=0.008, bevel_seg=1)
        vk.add_box((0.210, 0.016, 0.210), (sx * 0.162, TURF_TOP + 0.004, 0.162), "338A78", bevel=0.005, bevel_seg=1)
        # Miniature dark wet soil furrow beds inside front terraces
        for r in range(2):
            vk.add_box((0.145, 0.018, 0.048), (sx * 0.162, TURF_TOP + 0.014, 0.125 + r * 0.074), "WetLoam", bevel=0.006, bevel_seg=1)

    # 3. Recessed dark stone channel beds (Y=0.064..0.098) along +Z, +X, -X
    vk.add_box((0.110, 0.032, 0.280), (0.0, BASE_Y + 0.016, 0.145), "stone_dark", bevel=0.004, bevel_seg=1)
    vk.add_box((0.560, 0.032, 0.106), (0.0, BASE_Y + 0.016, 0.0), "stone_dark", bevel=0.004, bevel_seg=1)

    # 4. Bright blue-cyan flowing water (WellWater) in center + 3 branching channels (+Z, +X, -X)
    WATER_Y = BASE_Y + 0.044  # 0.108 m
    # +Z canal water + 3D ripple ridges
    vk.add_box((0.086, 0.024, 0.270), (0.0, WATER_Y, 0.145), "WellWater", bevel=0.005, bevel_seg=1)
    for k in range(3):
        vk.add_cyl(0.032, 0.018, 0.014, (0.0, WATER_Y + 0.012, 0.13 + k * 0.055), "5EE6F2", seg=10, scale_xz=(1.1, 0.35), bevel_caps=0.003)
    # +X & -X canal water + ripples
    for sx in (-1, 1):
        vk.add_box((0.215, 0.024, 0.084), (sx * 0.172, WATER_Y, 0.0), "WellWater", bevel=0.005, bevel_seg=1)
        for k in range(3):
            vk.add_cyl(0.028, 0.016, 0.014, (sx * (0.12 + k * 0.06), WATER_Y + 0.012, 0.0), "5EE6F2", seg=10, scale_xz=(0.35, 1.1), bevel_caps=0.003)

    # 5. Raised stone canal curbs (渠沿) framing all 3 outflow branches
    # +Z left & right curbs
    for sx in (-1, 1):
        vk.add_box((0.026, 0.044, 0.185), (sx * 0.052, TURF_TOP + 0.004, 0.185), "stone", bevel=0.005, bevel_seg=1)
    # +X and -X front & back curbs
    for sx in (-1, 1):
        for sz in (-1, 1):
            vk.add_box((0.185, 0.044, 0.026), (sx * 0.188, TURF_TOP + 0.004, sz * 0.052), "stone", bevel=0.005, bevel_seg=1)
        # Wooden sluice gate posts near well exits
        for sz in (-1, 1):
            vk.add_cyl(0.011, 0.011, 0.075, (sx * 0.125, TURF_TOP + 0.022, sz * 0.050), "cedar", seg=8, bevel_caps=0.002)
        vk.add_box((0.014, 0.016, 0.112), (sx * 0.125, TURF_TOP + 0.046, 0.0), "oak", bevel=0.003, bevel_seg=1)

    # Tiny arched timber plank footbridge spanning the +X canal
    for p_i in range(4):
        px = 0.175 + p_i * 0.024
        vk.add_box((0.020, 0.014, 0.125), (px, TURF_TOP + 0.032, 0.0), "honey_wood", bevel=0.003, bevel_seg=1)
    for sz in (-1, 1):
        vk.add_box((0.105, 0.012, 0.016), (0.211, TURF_TOP + 0.024, sz * 0.056), "cedar", bevel=0.003, bevel_seg=1)

    # 6. Central low stone well (r_out = 0.126 m, rim top Y = 0.275 m, clear top opening!)
    WELL_BASE = BASE_Y + 0.020
    # Lower octagonal stone ring with 3 sluice notches (+Z, +X, -X) -> build 8 curved stone piers/segments
    # Back & diagonal curb segments (keeping +Z, +X, -X open at bottom for water outflow)
    for i in range(12):
        ang = i * (2.0 * math.pi / 12.0)
        # Godot +X: ang=0, Godot +Z: ang=pi/2, Godot -X: ang=pi
        cx = math.cos(ang) * 0.108
        cz = math.sin(ang) * 0.108
        # Leave low sluice channel openings at +X (i=0), +Z (i=3), -X (i=6)
        is_sluice = i in (0, 3, 6)
        if is_sluice:
            # Raised stone arch lintel over sluice exit
            vk.add_box((0.050, 0.036, 0.050), (cx, WELL_BASE + 0.135, cz), "stone", rot_g=(0, -ang, 0), bevel=0.006, bevel_seg=1)
        else:
            vk.add_box((0.048, 0.155, 0.058), (cx, WELL_BASE + 0.077, cz), "stone_mid", rot_g=(0, -ang, 0), bevel=0.007, bevel_seg=1)

    # Ivory beveled coping crown ring (open top ring made of 12 beveled blocks so inside is 100% open!)
    for i in range(12):
        ang = i * (2.0 * math.pi / 12.0)
        cx = math.cos(ang) * 0.108
        cz = math.sin(ang) * 0.108
        vk.add_box((0.052, 0.028, 0.068), (cx, WELL_BASE + 0.172, cz), "ivory", rot_g=(0, -ang, 0), bevel=0.006, bevel_seg=1)

    # Bright pool inside the central well + crisp top-readable 8-point StarBrass emblem!
    vk.add_cyl(0.088, 0.088, 0.055, (0.0, WELL_BASE + 0.088, 0.0), "WellWater", seg=16, bevel_caps=0.003)
    vk.add_cyl(0.068, 0.068, 0.014, (0.0, WELL_BASE + 0.120, 0.0), "5EE6F2", seg=16, bevel_caps=0.003)
    # 8-point golden star horizontal in XZ plane inside well core (clearly readable from above!)
    vk.add_star_3d((0.0, WELL_BASE + 0.138, 0.0), 0.068, 0.028, 0.026, 8, "StarBrass", rot_g=(math.pi * 0.5, 0, 0))
    vk.add_sphere((0.016, 0.014, 0.016), (0.0, WELL_BASE + 0.152, 0.0), "cyan_glow", seg=10, rings=6)

    # 7. Back-left lush wheat sprout cluster at (-0.175, TURF_TOP, -0.175)
    wx, wy, wz = -0.175, TURF_TOP + 0.008, -0.175
    vk.add_cyl(0.072, 0.054, 0.026, (wx, wy + 0.010, wz), "soil_dry", seg=12, bevel_caps=0.006)
    # 5 arched wheat stalks + golden wheat heads + cupped leaves
    for k in range(5):
        a = k * (2.0 * math.pi / 5.0) + 0.3
        dx = math.cos(a) * 0.028
        dz = math.sin(a) * 0.028
        tip_x = wx + math.cos(a) * 0.068
        tip_z = wz + math.sin(a) * 0.068
        h = 0.21 + (k % 2) * 0.035
        vk.add_tube_path(
            [(wx + dx * 0.4, wy + 0.015, wz + dz * 0.4),
             (wx + dx * 1.1, wy + h * 0.55, wz + dz * 1.1),
             (tip_x, wy + h, tip_z)],
            [0.009, 0.007, 0.005],
            "meadow" if k % 2 == 0 else "D9B236",
            seg=6,
        )
        # Golden layered wheat ear at tip
        for e_i in range(3):
            u = e_i * 0.28
            ex = wx + dx * 1.1 + (tip_x - (wx + dx * 1.1)) * (0.65 + u * 0.35)
            ez = wz + dz * 1.1 + (tip_z - (wz + dz * 1.1)) * (0.65 + u * 0.35)
            ey = wy + h * (0.84 + u * 0.22)
            vk.add_sphere((0.014, 0.024, 0.014), (ex, ey, ez), "wheat_gold" if e_i % 2 == 0 else "wheat_warm", seg=7, rings=5)
        # Arching green ribbon leaf at base
        vk.add_leaf_3d((wx + dx * 0.3, wy + 0.025, wz + dz * 0.3), -a, 0.55, 0.115, 0.034, 0.008, 0.18, "sage" if k % 2 else "meadow", seg_len=4)

    # Balancing stones & tiny wildflower tuft on back-right (-Z, +X)
    vk.add_sphere((0.036, 0.024, 0.030), (0.165, TURF_TOP + 0.018, -0.175), "stone_mid", seg=10, rings=6, noise=0.12, seed=3)
    vk.add_sphere((0.024, 0.018, 0.022), (0.205, TURF_TOP + 0.014, -0.145), "stone", seg=8, rings=5, noise=0.10, seed=5)
    vk.add_flower_clump((0.155, TURF_TOP + 0.008, -0.140), radius=0.085, tone=0, seed=11)

    vk.finalize_and_export("club_junction", os.path.join(OUT_DIR, "club_junction.glb"), os.path.join(SRC_DIR, "club_junction.blend"))


def build_evening_easel():
    """Freestanding low wooden invitation easel (max 0.84 x 1.24 x 0.52 m).
    Exact anchors:
      - Right-top chime hook apex: (0.300, 1.100, 0.160)
      - Top lantern wick center:   (0.000, 1.085, 0.165)
      - Clean cork display face:   0.56 x 0.42 m (zero text)
    """
    vk.clear_scene()

    # Easel geometry: front frame leans backward by tilt = 8 deg (0.1396 rad) around X
    tilt = math.radians(-8.0)  # top leans toward -Z
    # Pivot helper around front foot line (Y=0, Z=+0.155)
    def fpos(lx, ly, lz_off=0.0):
        # Local frame coords: lx, ly along post, lz_off perpendicular front (+Z)
        z0 = 0.155
        # Rotate (0, ly, lz_off) by tilt around X:
        # Wait: negative pitch around Godot X moves +Y toward -Z?
        # Let's compute explicitly in Godot coords:
        # Tilting top (+Y) back (-Z) by alpha=8 deg:
        a = math.radians(8.0)
        gy = ly * math.cos(a) + lz_off * math.sin(a)
        gz = z0 - ly * math.sin(a) + lz_off * math.cos(a)
        return (lx, gy, gz)

    post_len = 1.085
    # Two front wooden legs / posts (splaying slightly outward at bottom)
    for sx in (-1, 1):
        p_bot = (sx * 0.335, 0.0, 0.155)
        p_top = (sx * 0.285, post_len * math.cos(math.radians(8.0)), 0.155 - post_len * math.sin(math.radians(8.0)))
        vk.add_tube_path([p_bot, p_top], [0.022, 0.020], "honey_wood", seg=8)
        # Grounded brass foot ferrule at Y=0..0.028
        vk.add_cyl(0.024, 0.022, 0.028, (sx * 0.335, 0.014, 0.155), "StarBrass", seg=10, bevel_caps=0.003)

    # Top horizontal crest rail & lower crossbar connecting the two front posts
    top_y_frame = 1.045 * math.cos(math.radians(8.0))
    top_z_frame = 0.155 - 1.045 * math.sin(math.radians(8.0))
    vk.add_box((0.640, 0.044, 0.042), (0.0, top_y_frame, top_z_frame), "oak", rot_g=(math.radians(-8.0), 0, 0), bevel=0.008, bevel_seg=1)

    low_y_frame = 0.310 * math.cos(math.radians(8.0))
    low_z_frame = 0.155 - 0.310 * math.sin(math.radians(8.0))
    vk.add_box((0.650, 0.038, 0.038), (0.0, low_y_frame, low_z_frame), "oak", rot_g=(math.radians(-8.0), 0, 0), bevel=0.007, bevel_seg=1)

    # Rear A-frame hinged support leg + tie spreader (stays inside Z >= -0.22)
    rear_top = (0.0, top_y_frame - 0.03, top_z_frame - 0.025)
    rear_bot = (0.0, 0.0, -0.205)
    vk.add_tube_path([rear_bot, rear_top], [0.022, 0.019], "oak", seg=8)
    vk.add_cyl(0.024, 0.022, 0.028, (0.0, 0.014, -0.205), "StarBrass", seg=10, bevel_caps=0.003)
    # Brass hinge block at rear top
    vk.add_box((0.068, 0.040, 0.044), (0.0, top_y_frame - 0.025, top_z_frame - 0.028), "StarBrass", bevel=0.005, bevel_seg=1)
    # Side spreader stays connecting front posts to rear leg at Y~0.26m
    for sx in (-1, 1):
        vk.add_tube_path([(sx * 0.315, 0.255, 0.118), (0.0, 0.255, -0.145)], [0.010, 0.010], "WroughtIron", seg=6)

    # 2. Thick-rimmed corkboard with 0.56 x 0.42 m clean display face (centered at ly = 0.695)
    board_center = fpos(0.0, 0.695, 0.026)
    a_tilt = math.radians(-8.0)
    # Outer cedar frame (0.640 x 0.500 x 0.050 m)
    vk.add_box((0.640, 0.500, 0.046), board_center, "cedar", rot_g=(a_tilt, 0, 0), bevel=0.010, bevel_seg=2)
    # Recessed warm cork surface (0.560 x 0.420 m, proud of back frame so clean front face!)
    cork_center = fpos(0.0, 0.695, 0.042)
    vk.add_box((0.560, 0.420, 0.022), cork_center, "E3B47C", rot_g=(a_tilt, 0, 0), bevel=0.004, bevel_seg=1)
    # Inner chamfered ivory trim border framing the 0.56 x 0.42 m display zone
    for sy in (-1, 1):
        p = fpos(0.0, 0.695 + sy * 0.228, 0.049)
        vk.add_box((0.625, 0.036, 0.022), p, "ivory", rot_g=(a_tilt, 0, 0), bevel=0.005, bevel_seg=1)
    for sx in (-1, 1):
        p = fpos(sx * 0.298, 0.695, 0.049)
        vk.add_box((0.036, 0.490, 0.022), p, "ivory", rot_g=(a_tilt, 0, 0), bevel=0.005, bevel_seg=1)

    # Lower chalk/card ledge tray beneath board
    ledge_p = fpos(0.0, 0.432, 0.064)
    vk.add_box((0.660, 0.030, 0.068), ledge_p, "honey_wood", rot_g=(a_tilt, 0, 0), bevel=0.006, bevel_seg=1)

    # Two horizontal taut hemp twine cords + 4 wooden clips + 4 brass corner tacks (no text!)
    for row_y, clips_x in ((0.795, (-0.17, 0.16)), (0.605, (-0.14, 0.18))):
        p_l = fpos(-0.275, row_y, 0.058)
        p_r = fpos(0.275, row_y, 0.058)
        vk.add_tube_path([p_l, p_r], 0.0045, "D9BC8C", seg=6)
        for sx in (-1, 1):
            vk.add_sphere((0.009, 0.009, 0.009), fpos(sx * 0.268, row_y, 0.056), "StarBrass", seg=8, rings=5)
        for cx_clip in clips_x:
            cp = fpos(cx_clip, row_y + 0.008, 0.063)
            vk.add_box((0.018, 0.042, 0.014), cp, "oak", rot_g=(a_tilt, 0, 0), bevel=0.003, bevel_seg=1)
            vk.add_box((0.014, 0.010, 0.018), fpos(cx_clip, row_y + 0.006, 0.066), "StarBrass", rot_g=(a_tilt, 0, 0), bevel=0.002, bevel_seg=1)

    # 3. Top amber hanging lantern over center (wick exact at (0.000, 1.085, 0.165))
    WICK = (0.000, 1.085, 0.165)
    # Gooseneck wrought-iron bracket rising from top crest rail (0, top_y_frame, top_z_frame) to (0, 1.205, 0.165)
    vk.add_tube_path(
        [
            (0.0, top_y_frame + 0.01, top_z_frame),
            (0.0, 1.155, top_z_frame + 0.005),
            (0.0, 1.210, 0.070),
            (0.0, 1.195, 0.165),
            (0.0, 1.160, 0.165),
        ],
        [0.012, 0.011, 0.010, 0.009, 0.008],
        "WroughtIron",
        seg=8,
    )
    # Hanging chain link + lantern cap + glowing amber Lantern bulb + brass base at WICK
    vk.add_cyl(0.004, 0.004, 0.036, (WICK[0], WICK[1] + 0.062, WICK[2]), "StarBrass", seg=6)
    vk.add_cyl(0.056, 0.016, 0.040, (WICK[0], WICK[1] + 0.036, WICK[2]), "WroughtIron", seg=6, bevel_caps=0.003)
    vk.add_cyl(0.038, 0.044, 0.068, WICK, "Lantern", seg=6, bevel_caps=0.004)
    vk.add_cyl(0.048, 0.044, 0.018, (WICK[0], WICK[1] - 0.040, WICK[2]), "StarBrass", seg=6, bevel_caps=0.003)
    for k in range(4):
        ang = k * math.pi * 0.5 + math.pi * 0.25
        vk.add_box((0.008, 0.068, 0.008), (WICK[0] + math.cos(ang) * 0.042, WICK[1], WICK[2] + math.sin(ang) * 0.042), "WroughtIron", bevel=0.002, bevel_seg=1)

    # 4. Right-top chime hook arm reaching exact apex (0.315, 1.100, 0.218)
    HOOK = (0.315, 1.100, 0.218)
    arm_base = (0.285, top_y_frame + 0.005, top_z_frame)
    vk.add_tube_path(
        [
            arm_base,
            (0.300, 1.105, top_z_frame + 0.042),
            (0.312, 1.125, 0.135),
            (0.315, 1.116, 0.214),
            (0.315, 1.096, 0.226),
            (0.315, 1.106, 0.238),
        ],
        [0.011, 0.010, 0.009, 0.008, 0.007, 0.006],
        "StarBrass",
        seg=8,
    )
    # Mounting collar bracket where arm joins right post
    vk.add_box((0.050, 0.048, 0.048), (0.285, top_y_frame + 0.004, top_z_frame), "WroughtIron", bevel=0.005, bevel_seg=1)

    vk.finalize_and_export("evening_easel", os.path.join(OUT_DIR, "evening_easel.glb"), os.path.join(SRC_DIR, "evening_easel.blend"))


if __name__ == "__main__":
    build_club_junction()
    build_evening_easel()

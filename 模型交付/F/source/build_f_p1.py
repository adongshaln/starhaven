"""Build Group F P1 Models: evening_chime.glb and class_keepsake.glb.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/F/source/build_f_p1.py"
"""

import math
import os
import sys

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/common")
import valley_kit as vk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/F"
SRC_DIR = os.path.join(OUT_DIR, "source")


def build_evening_chime():
    """Hanging lotus-star wind chime (max 0.24 x 0.39 x 0.24 m, top-cord pivot at (0,0,0))."""
    vk.clear_scene()

    # 1. Top brass eyelet ring & braided hanging cord centered at (0, -0.015, 0)
    #    Ring lies in XY plane (axis along Z) so it threads cleanly onto the easel's Z-directed hook.
    #    Major radius 0.012 + tube radius 0.003 => top apex touches Y = 0.000.
    ring_pts = []
    n_ring = 14
    for i in range(n_ring + 1):
        ang = (i / n_ring) * 2.0 * math.pi - math.pi * 0.5
        rx = math.cos(ang) * 0.012
        ry = -0.015 + math.sin(ang) * 0.012
        ring_pts.append((rx, ry, 0.0))
    vk.add_tube_path(ring_pts, 0.0030, "StarBrass", seg=6, cap_ends=True)

    # Braided cord loop & knotted collar connecting ring (Y=-0.027) to bell crown (Y=-0.046)
    vk.add_tube_path(
        [(0.0, -0.025, 0.0), (0.0, -0.036, 0.0), (0.0, -0.047, 0.0)],
        [0.0050, 0.0065, 0.0055],
        "D9BC8C",
        seg=6,
    )
    vk.add_sphere((0.009, 0.007, 0.009), (0.0, -0.034, 0.0), "terracotta", seg=8, rings=5)
    vk.add_cyl(0.018, 0.013, 0.012, (0.0, -0.045, 0.0), "AgedCopper", seg=14, bevel_caps=0.003)

    # 2. Sculpted fluted StarBrass lotus/star-rimmed dome bell (Y = -0.045..-0.158, r = 0.075..0.085 m)
    #    add_lathe expects (y_local, radius) pairs. Hollow double-walled profile so underside reads cleanly.
    bell_profile = [
        (-0.058, 0.001),
        (-0.060, 0.024),
        (-0.082, 0.048),
        (-0.110, 0.065),
        (-0.138, 0.071),
        (-0.154, 0.074),
        (-0.158, 0.081),
        (-0.156, 0.085),
        (-0.134, 0.080),
        (-0.108, 0.075),
        (-0.082, 0.066),
        (-0.060, 0.046),
        (-0.048, 0.028),
        (-0.045, 0.016),
    ]
    vk.add_lathe(bell_profile, (0.0, 0.0, 0.0), "StarBrass", seg=20, smooth=True)

    # Decorative equatorial ridges around crown & waist (proud of bell surface to prevent z-fighting)
    vk.add_cyl(0.061, 0.057, 0.008, (0.0, -0.070, 0.0), "AgedCopper", seg=20, bevel_caps=0.002)
    vk.add_cyl(0.085, 0.083, 0.008, (0.0, -0.126, 0.0), "AgedCopper", seg=20, bevel_caps=0.002)

    # 8 sculpted lotus ribs & scalloped rim star-lobes (reaching r = 0.091 m <= 0.105 m)
    for k in range(8):
        ang = k * (math.pi / 4.0)
        ca, sa = math.cos(ang), math.sin(ang)
        rib_pts = [
            (ca * 0.028, -0.050, sa * 0.028),
            (ca * 0.061, -0.074, sa * 0.061),
            (ca * 0.078, -0.110, sa * 0.078),
            (ca * 0.086, -0.155, sa * 0.086),
        ]
        vk.add_tube_path(rib_pts, [0.0038, 0.0046, 0.0046, 0.0052], "StarBrass", seg=5)
        # Fluted lotus rim lobe bead at bell skirt
        vk.add_sphere(
            (0.010, 0.008, 0.010),
            (ca * 0.083, -0.156, sa * 0.083),
            "StarBrass" if k % 2 == 0 else "AgedCopper",
            seg=6,
            rings=4,
        )

    # 3. Internal clapper ball (Y = -0.168) & central suspension cord
    vk.add_tube_path(
        [(0.0, -0.058, 0.0), (0.0, -0.168, 0.0), (0.0, -0.226, 0.0)],
        [0.0032, 0.0032, 0.0030],
        "D9BC8C",
        seg=5,
    )
    vk.add_sphere((0.017, 0.017, 0.017), (0.0, -0.168, 0.0), "StarBrass", seg=10, rings=6)
    vk.add_cyl(0.011, 0.011, 0.006, (0.0, -0.151, 0.0), "AgedCopper", seg=8, bevel_caps=0.002)

    # 4. Four slender StarBrass / AgedCopper chime tubes around collar (r = 0.062 m, Y = -0.150..-0.242)
    #    Offset by 0.62 rad so all 4 tubes read distinctly in Front (+Z) view without overlapping.
    tube_lengths = [0.082, 0.090, 0.085, 0.088]
    for k in range(4):
        ang = k * (math.pi * 0.5) + 0.62
        tx = math.cos(ang) * 0.062
        tz = math.sin(ang) * 0.062
        t_len = tube_lengths[k]
        mat_tube = "StarBrass" if k % 2 == 0 else "AgedCopper"
        mat_cap = "AgedCopper" if k % 2 == 0 else "StarBrass"
        # Thin suspension wire from inside bell dome to tube top
        vk.add_cyl(0.0022, 0.0022, 0.024, (tx, -0.142, tz), "D9BC8C", seg=5, bevel_caps=0.001)
        # Tube cap collar
        vk.add_cyl(0.0078, 0.0072, 0.008, (tx, -0.152, tz), mat_cap, seg=8, bevel_caps=0.002)
        # Slender chime tube
        vk.add_cyl(0.0060, 0.0060, t_len, (tx, -0.150 - t_len * 0.5, tz), mat_tube, seg=8, bevel_caps=0.002)

    # 5. Faceted turquoise-and-gold star bead (Y = -0.205)
    vk.add_cyl(0.016, 0.016, 0.014, (0.0, -0.205, 0.0), "turquoise", seg=8, bevel_caps=0.003, smooth=False)
    vk.add_star_3d((0.0, -0.205, 0.0), 0.021, 0.011, 0.008, 8, "StarBrass", rot_g=(math.pi * 0.5, 0, 0))
    for sy in (-1, 1):
        vk.add_cyl(0.011, 0.007, 0.006, (0.0, -0.205 + sy * 0.009, 0.0), "StarBrass", seg=8, bevel_caps=0.002)

    # 6. Thick beveled 3D ivory-and-terracotta wind-catcher tag (Y = -0.225..-0.325, zero text)
    #    Outer terracotta frame + inner raised ivory tablet + raised 3D golden star emblem front & back
    vk.add_box((0.062, 0.098, 0.010), (0.0, -0.275, 0.0), "terracotta", bevel=0.004, bevel_seg=1)
    vk.add_box((0.050, 0.084, 0.014), (0.0, -0.275, 0.0), "ivory", bevel=0.003, bevel_seg=1)
    # Top & bottom brass tag ferrules
    vk.add_box((0.024, 0.010, 0.016), (0.0, -0.226, 0.0), "StarBrass", bevel=0.002, bevel_seg=1)
    vk.add_box((0.024, 0.010, 0.016), (0.0, -0.324, 0.0), "StarBrass", bevel=0.002, bevel_seg=1)
    # Raised 3D golden star emblems on front (+Z) and back (-Z)
    for sz in (-1, 1):
        vk.add_star_3d((0.0, -0.275, sz * 0.0075), 0.019, 0.0085, 0.005, 8, "StarBrass")
        vk.add_sphere((0.005, 0.005, 0.004), (0.0, -0.275, sz * 0.0105), "turquoise", seg=6, rings=4)

    # 7. Bundled silk tassel cords ending cleanly at Y = -0.365 m
    vk.add_cyl(0.010, 0.008, 0.010, (0.0, -0.331, 0.0), "StarBrass", seg=8, bevel_caps=0.002)
    # Center tassel strand straight down to -0.365
    vk.add_tube_path(
        [(0.0, -0.332, 0.0), (0.0, -0.349, 0.0), (0.0, -0.364, 0.0)],
        [0.0045, 0.0040, 0.0032],
        "terracotta_dark",
        seg=5,
    )
    # 6 outer bundled tassel cords flaring slightly and ending at Y = -0.364..-0.365
    for k in range(6):
        ang = k * (math.pi / 3.0)
        ca, sa = math.cos(ang), math.sin(ang)
        t_mat = "terracotta" if k % 2 == 0 else "apricot"
        vk.add_tube_path(
            [
                (ca * 0.004, -0.332, sa * 0.004),
                (ca * 0.009, -0.349, sa * 0.009),
                (ca * 0.013, -0.364, sa * 0.013),
            ],
            [0.0038, 0.0034, 0.0026],
            t_mat,
            seg=5,
        )

    vk.finalize_and_export(
        "evening_chime",
        os.path.join(OUT_DIR, "evening_chime.glb"),
        os.path.join(SRC_DIR, "evening_chime.blend"),
    )


def _build_central_crest():
    """Stepped stone-and-brass trophy pedestal + 8-point StarBrass star + turquoise crescent ring."""
    # Pedestal centered at (0, 0.054, -0.02)
    cx, cz = 0.0, -0.020
    # Tier 1: dressed stone plinth
    vk.add_box((0.156, 0.036, 0.126), (cx, 0.054 + 0.018, cz), "stone", bevel=0.007, bevel_seg=2)
    # Tier 2: StarBrass trim collar
    vk.add_box((0.132, 0.014, 0.104), (cx, 0.097, cz), "StarBrass", bevel=0.004, bevel_seg=1)
    # Tier 3: stepped stone_mid column
    vk.add_box((0.112, 0.048, 0.090), (cx, 0.128, cz), "stone_mid", bevel=0.006, bevel_seg=2)
    # Tier 4: StarBrass capital & stem
    vk.add_box((0.122, 0.016, 0.098), (cx, 0.160, cz), "StarBrass", bevel=0.004, bevel_seg=1)
    vk.add_cyl(0.016, 0.012, 0.058, (cx, 0.195, cz), "StarBrass", seg=12, bevel_caps=0.003)

    # Faceted 8-point StarBrass star centered at (0, 0.302, -0.02)
    star_y = 0.302
    vk.add_star_3d((cx, star_y, cz), 0.094, 0.042, 0.030, 8, "StarBrass")
    # Turquoise cabochon jewel on front & back of star hub
    for sz in (-1, 1):
        vk.add_sphere((0.020, 0.020, 0.010), (cx, star_y, cz + sz * 0.015), "turquoise", seg=12, rings=6)
        vk.add_cyl(0.024, 0.022, 0.006, (cx, star_y, cz + sz * 0.014), "AgedCopper", seg=12, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.002)

    # Subtle turquoise crescent ring framing the star (reaching Y = 0.415 m)
    # Sweeps from upper-left horn (-138 deg from bottom) around bottom to upper-right horn (+138 deg)
    # Wait: let's sweep from 38 deg (upper-right) down around bottom (-90 deg) to 142 deg (upper-left)
    # Actually, let's make it an asymmetric/cradle crescent tilted slightly or full C-crescent reaching Y=0.415!
    # Angle measured from +Y: theta=0 is top (+Y), theta=pi is bottom (-Y).
    # Sweep from +28 deg (near top-right, Y = 0.302 + 0.118*cos(28) = 0.406) around bottom (180 deg) to -48 deg (upper-left)
    # Or symmetric cradle from +24 deg around bottom to -24 deg? Wait: a gap at top-left or top shows a true crescent!
    # Let's make an open-top crescent sweeping from +32 deg (right horn, Y~0.402) through bottom (180 deg) to -32 deg (left horn, Y~0.402)
    # With an outer brass accent tip on each horn reaching Y ~ 0.414!
    cres_pts = []
    cres_radii = []
    n_cres = 26
    ang_start = math.radians(32)
    ang_end = math.radians(328)  # 360 - 32
    r_arc = 0.114
    for i in range(n_cres + 1):
        u = i / n_cres
        a = ang_start + u * (ang_end - ang_start)
        # a=0 is top (+Y), a=pi is bottom (-Y)
        px = cx + math.sin(a) * r_arc
        py = star_y + math.cos(a) * r_arc
        cres_pts.append((px, py, cz))
        # Thickest at bottom (u=0.5), tapering cleanly to tips (u=0, 1)
        thick = 0.0042 + 0.0072 * math.sin(u * math.pi)
        cres_radii.append(thick)
    vk.add_tube_path(cres_pts, cres_radii, "turquoise", seg=10)
    # Tiny StarBrass horn finials at top tips (Y ~ 0.405..0.415)
    for sx in (-1, 1):
        hx = cx + sx * math.sin(math.radians(28)) * r_arc
        hy = star_y + math.cos(math.radians(28)) * r_arc
        vk.add_sphere((0.008, 0.011, 0.008), (hx, hy + 0.004, cz), "StarBrass", seg=8, rings=6)


def _build_open_book():
    """Left-front memento: open miniature book on angled oak cradle (X~-0.205, Z~+0.055)."""
    bx, by, bz = -0.205, 0.054, 0.056
    tilt_x = math.radians(24.0)  # Tilt toward +Z so open pages read cleanly from front & top

    def bpos(lx, ly, lz):
        # Local coords: lx left/right, ly thickness/up off cradle, lz page height
        cy, sy = math.cos(tilt_x), math.sin(tilt_x)
        # Tilting top (-Z) up (+Y) and bottom (+Z) down:
        # Rotate around X by +tilt_x moves +Y toward +Z and +Z toward -Y
        wy = by + ly * cy - lz * sy
        wz = bz + ly * sy + lz * cy
        return (bx + lx, wy, wz)

    # Angled oak book-cradle
    vk.add_box((0.132, 0.022, 0.104), bpos(0.0, 0.014, 0.0), "oak", rot_g=(tilt_x, 0, 0), bevel=0.005, bevel_seg=1)
    # Front lip stop on cradle
    vk.add_box((0.132, 0.016, 0.014), bpos(0.0, 0.024, 0.048), "cedar", rot_g=(tilt_x, 0, 0), bevel=0.003, bevel_seg=1)

    # Spine hinge cylinder
    vk.add_cyl(0.009, 0.009, 0.096, bpos(0.0, 0.030, 0.0), "terracotta_dark", seg=10, rot_g=(math.pi * 0.5 + tilt_x, 0, 0), bevel_caps=0.002)

    # Left & right splayed terracotta covers & curved layered ivory pages
    for sx in (-1, 1):
        splay = sx * math.radians(-16.0)
        # Terracotta cover wing
        vk.add_box(
            (0.068, 0.008, 0.096),
            bpos(sx * 0.036, 0.036, 0.0),
            "terracotta",
            rot_g=(tilt_x, 0, splay),
            bevel=0.003,
            bevel_seg=1,
        )
        # Outer cream page block
        vk.add_box(
            (0.060, 0.010, 0.088),
            bpos(sx * 0.033, 0.044, 0.0),
            "cream",
            rot_g=(tilt_x, 0, splay * 0.85),
            bevel=0.003,
            bevel_seg=1,
        )
        # Inner arched ivory page layer (slight gull-wing curve)
        vk.add_box(
            (0.034, 0.008, 0.085),
            bpos(sx * 0.020, 0.051, 0.0),
            "ivory",
            rot_g=(tilt_x, 0, sx * math.radians(6.0)),
            bevel=0.0025,
            bevel_seg=1,
        )
        vk.add_box(
            (0.028, 0.007, 0.085),
            bpos(sx * 0.044, 0.048, 0.0),
            "ivory",
            rot_g=(tilt_x, 0, sx * math.radians(-22.0)),
            bevel=0.0025,
            bevel_seg=1,
        )

    # Tiny bookmark ribbon draping down over front-right page edge
    vk.add_tube_path(
        [
            bpos(0.012, 0.054, -0.028),
            bpos(0.016, 0.056, 0.015),
            bpos(0.020, 0.048, 0.048),
            bpos(0.022, 0.025, 0.058),
        ],
        [0.0035, 0.0035, 0.0035, 0.0040],
        "turquoise",
        seg=6,
    )


def _build_three_petal_blossom():
    """Back-left memento: three-petaled sakura-apricot-ivory bloom (X~-0.205, Z~-0.076)."""
    fx, fy, fz = -0.205, 0.054, -0.076

    # Low stone-and-moss planter mound anchoring the stem
    vk.add_cyl(0.044, 0.036, 0.016, (fx, fy + 0.008, fz), "stone_mid", seg=12, bevel_caps=0.004)
    vk.add_sphere((0.034, 0.014, 0.032), (fx, fy + 0.016, fz), "pine", seg=10, rings=6)

    # Curved sage stem rising and leaning slightly toward +Z so bloom faces front-top
    stem_pts = [
        (fx, fy + 0.018, fz),
        (fx - 0.010, fy + 0.072, fz + 0.004),
        (fx + 0.006, fy + 0.128, fz + 0.014),
        (fx + 0.002, fy + 0.165, fz + 0.026),
    ]
    vk.add_tube_path(stem_pts, [0.0085, 0.0072, 0.0062, 0.0055], "sage", seg=8)

    # Two cupped 3D leaves fanning left and right along the stem
    vk.add_leaf_3d((fx - 0.005, fy + 0.058, fz + 0.004), 2.55, 0.35, 0.078, 0.036, 0.007, 0.16, "sage", seg_len=5)
    vk.add_leaf_3d((fx + 0.002, fy + 0.088, fz + 0.010), 0.45, 0.30, 0.074, 0.034, 0.007, 0.15, "meadow", seg_len=5)

    # Flower receptacle / calyx at stem tip
    bx, by, bz = fx + 0.002, fy + 0.168, fz + 0.030
    vk.add_cyl(0.012, 0.006, 0.012, (bx, by - 0.004, bz), "sage", seg=8, rot_g=(math.radians(38), 0, 0), bevel_caps=0.002)

    # Bloom frame tilted forward (+Z by 40 deg around X) so 3 petals read cleanly in Front & Top views
    bloom_pitch = math.radians(42.0)
    cp, sp = math.cos(bloom_pitch), math.sin(bloom_pitch)

    def fpos(lx, ly, lz):
        # Local flower coords: (lx, lz) in petal plane, ly normal out of flower face
        wy = by + ly * cp - lz * sp
        wz = bz + ly * sp + lz * cp
        return (bx + lx, wy, wz)

    # Prominent plump 3-petal sakura-apricot-ivory bloom (120 deg apart)
    petal_mats = ["sakura", "apricot", "ivory"]
    for k in range(3):
        ang = k * (2.0 * math.pi / 3.0) + math.pi * 0.5  # One petal up, two lower-sides
        ca, sa = math.cos(ang), math.sin(ang)
        # Outer plump petal body
        px, py, pz = fpos(ca * 0.032, 0.006, -sa * 0.032)
        vk.add_sphere(
            (0.030, 0.013, 0.025),
            (px, py, pz),
            petal_mats[k],
            seg=12,
            rings=8,
            rot_g=(bloom_pitch, -ang, 0),
        )
        # Soft inner plump highlight lobe (ivory/cream) for layered botanical look
        ix, iy, iz = fpos(ca * 0.020, 0.013, -sa * 0.020)
        vk.add_sphere(
            (0.018, 0.009, 0.015),
            (ix, iy, iz),
            "ivory" if k != 2 else "sakura",
            seg=10,
            rings=6,
            rot_g=(bloom_pitch, -ang, 0),
        )

    # Golden stamen center (wheat_gold / StarBrass)
    vk.add_sphere((0.015, 0.013, 0.015), fpos(0.0, 0.018, 0.0), "wheat_gold", seg=10, rings=6)
    for k in range(5):
        a = k * (2.0 * math.pi / 5.0)
        vk.add_sphere(
            (0.005, 0.005, 0.005),
            fpos(math.cos(a) * 0.014, 0.022, math.sin(a) * 0.014),
            "StarBrass",
            seg=6,
            rings=4,
        )


def _build_water_trough():
    """Right-front memento: chamfered cedar-and-stone miniature water trough (X~+0.205, Z~+0.055)."""
    tx, ty, tz = 0.205, 0.054, 0.056

    # Stone foundation cradle
    vk.add_box((0.156, 0.018, 0.094), (tx, ty + 0.009, tz), "stone", bevel=0.005, bevel_seg=1)
    # Two stone support blocks under trough ends
    for sx in (-1, 1):
        vk.add_box((0.024, 0.014, 0.084), (tx + sx * 0.054, ty + 0.022, tz), "stone_mid", bevel=0.003, bevel_seg=1)

    # Hollow cedar plank trough body (Y = 0.080..0.126)
    t_bot_y = ty + 0.028  # 0.082
    vk.add_box((0.144, 0.012, 0.082), (tx, t_bot_y + 0.006, tz), "cedar", bevel=0.003, bevel_seg=1)
    # Front & back walls
    for sz in (-1, 1):
        vk.add_box((0.146, 0.038, 0.014), (tx, t_bot_y + 0.026, tz + sz * 0.035), "cedar", bevel=0.003, bevel_seg=1)
    # Left & right end walls
    for sx in (-1, 1):
        vk.add_box((0.014, 0.038, 0.082), (tx + sx * 0.066, t_bot_y + 0.026, tz), "cedar", bevel=0.003, bevel_seg=1)

    # AgedCopper binding straps around trough
    for sx in (-1, 1):
        vk.add_box((0.010, 0.044, 0.088), (tx + sx * 0.042, t_bot_y + 0.025, tz), "AgedCopper", bevel=0.002, bevel_seg=1)

    # Glossy WellWater fill inside trough + crisp ripple ridges
    water_y = t_bot_y + 0.032  # 0.114
    vk.add_box((0.116, 0.016, 0.054), (tx, water_y, tz), "WellWater", bevel=0.003, bevel_seg=1)
    for k in range(3):
        vk.add_cyl(
            0.016,
            0.010,
            0.006,
            (tx - 0.030 + k * 0.030, water_y + 0.008, tz),
            "5EE6F2",
            seg=8,
            scale_xz=(0.55, 1.1),
            bevel_caps=0.002,
        )

    # Tiny StarBrass spout on front wall (+Z) + stone drip cup below it
    vk.add_cyl(0.009, 0.009, 0.006, (tx, water_y + 0.002, tz + 0.043), "AgedCopper", seg=8, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.002)
    vk.add_tube_path(
        [
            (tx, water_y + 0.002, tz + 0.042),
            (tx, water_y + 0.002, tz + 0.058),
            (tx, water_y - 0.008, tz + 0.064),
        ],
        [0.0055, 0.0045, 0.0038],
        "StarBrass",
        seg=8,
    )


def _build_drumsticks():
    """Right-back memento: two crossed turned honey-oak drumsticks with ivory/brass tips & terracotta ribbon."""
    dx, dy, dz = 0.205, 0.054, -0.064

    # Stepped oak display stand holding sticks angled upward (~24 deg) so they read clearly above trough
    vk.add_box((0.138, 0.018, 0.078), (dx, dy + 0.009, dz), "stone_mid", bevel=0.004, bevel_seg=1)
    # Rear upright cradle & front lower cradle
    vk.add_box((0.110, 0.052, 0.016), (dx, dy + 0.040, dz - 0.024), "cedar", bevel=0.003, bevel_seg=1)
    vk.add_box((0.110, 0.024, 0.016), (dx, dy + 0.026, dz + 0.024), "cedar", bevel=0.003, bevel_seg=1)

    # Cross center elevated at Y = 0.140, Z = -0.064
    cross_c = (dx, dy + 0.088, dz)

    # Two turned honey_wood drumsticks crossed in an X (angled forward-down & upward-back)
    # Stick profile along local Y from butt (-0.095) to neck (+0.075) to rounded tip (+0.095)
    stick_profile = [
        (0.000, -0.096),
        (0.0075, -0.094),
        (0.0085, -0.040),
        (0.0068, 0.025),
        (0.0048, 0.072),
        (0.000, 0.074),
    ]
    for s_idx, (yaw, pitch, z_off) in enumerate((
        (math.radians(38), math.radians(-22), -0.006),
        (math.radians(-38), math.radians(-22), 0.006),
    )):
        # Lathe axis is local Y; tilt around X by (90 - 22 = 68 deg) so butt is front-low, tip is back-high!
        # Wait: let's make tips point upward-left / upward-right toward back (-Z, +Y) or forward-up (+Z, +Y)?
        # Using rot_g=(pitch_from_vert, yaw, 0):
        # Let's compute exact stick direction vector and use add_lathe + tip spheres at exact tip coords!
        # If local Y is rotated by rot_g=(math.radians(66), 0, yaw_z) -> wait: g2b_rot uses Euler XYZ!
        # Easier & 100% exact: compute stick endpoints directly in Godot coords and build turned stick + tip!
        sign = 1 if s_idx == 0 else -1
        # Tip points upward and slightly outward in X, backward in -Z (or forward in +Z? Tips pointing UP-OUT!)
        # From cross_c, vector along stick: u = (sign * 0.72, 0.56, -0.40) normalized
        vx, vy, vz = sign * 0.72, 0.56, -0.40
        vlen = math.sqrt(vx * vx + vy * vy + vz * vz)
        ux, uy, uz = vx / vlen, vy / vlen, vz / vlen

        c_pt = (cross_c[0], cross_c[1] + s_idx * 0.007, cross_c[2] + z_off)
        p_butt = (c_pt[0] - ux * 0.088, c_pt[1] - uy * 0.088, c_pt[2] - uz * 0.088)
        p_mid1 = (c_pt[0] - ux * 0.025, c_pt[1] - uy * 0.025, c_pt[2] - uz * 0.025)
        p_mid2 = (c_pt[0] + ux * 0.040, c_pt[1] + uy * 0.040, c_pt[2] + uz * 0.040)
        p_neck = (c_pt[0] + ux * 0.084, c_pt[1] + uy * 0.084, c_pt[2] + uz * 0.084)
        p_tip = (c_pt[0] + ux * 0.095, c_pt[1] + uy * 0.095, c_pt[2] + uz * 0.095)

        vk.add_tube_path(
            [p_butt, p_mid1, p_mid2, p_neck],
            [0.0080, 0.0076, 0.0064, 0.0046],
            "honey_wood",
            seg=10,
        )
        # Brass ferrule collar at butt & neck
        vk.add_sphere((0.0085, 0.0085, 0.0085), p_butt, "StarBrass", seg=8, rings=5)
        # Rounded ivory drumstick tip (with StarBrass collar ring)
        vk.add_sphere((0.0095, 0.0095, 0.0095), p_tip, "ivory", seg=10, rings=7)
        vk.add_sphere((0.0062, 0.0062, 0.0062), p_neck, "StarBrass", seg=8, rings=5)

    # Terracotta tie ribbon & bow knot binding the crossing
    tie_c = (cross_c[0], cross_c[1] + 0.006, cross_c[2])
    vk.add_cyl(0.015, 0.015, 0.014, tie_c, "terracotta", seg=10, rot_g=(math.pi * 0.5, 0, 0), bevel_caps=0.003)
    for sx in (-1, 1):
        vk.add_sphere((0.013, 0.009, 0.007), (tie_c[0] + sx * 0.013, tie_c[1] + 0.006, tie_c[2] + 0.008), "terracotta", seg=8, rings=5, rot_g=(0, 0, sx * 0.35))
        vk.add_tube_path(
            [
                (tie_c[0] + sx * 0.004, tie_c[1], tie_c[2] + 0.008),
                (tie_c[0] + sx * 0.014, tie_c[1] - 0.018, tie_c[2] + 0.014),
                (tie_c[0] + sx * 0.020, tie_c[1] - 0.034, tie_c[2] + 0.018),
            ],
            [0.004, 0.0035, 0.0025],
            "terracotta_light",
            seg=6,
        )


def build_class_keepsake():
    """Commemorative wooden keepsake tray with 4 mementos and central star crest (max 0.72 x 0.49 x 0.34 m)."""
    vk.clear_scene()

    # 1. Warm chamfered honey-oak display plinth (0.64 x 0.054 x 0.29 m, Y = 0..0.054)
    vk.add_box((0.640, 0.054, 0.290), (0.0, 0.027, 0.0), "honey_wood", bevel=0.009, bevel_seg=2)
    # Recessed cream/ivory felt inlay pad on top surface (Y = 0.052..0.056)
    vk.add_box((0.596, 0.008, 0.246), (0.0, 0.052, 0.0), "oak", bevel=0.003, bevel_seg=1)

    # Thin StarBrass perimeter trim strip wrapping around plinth sides (W = 0.648, D = 0.298)
    for sz in (-1, 1):
        vk.add_box((0.648, 0.010, 0.008), (0.0, 0.036, sz * 0.145), "StarBrass", bevel=0.002, bevel_seg=1)
    for sx in (-1, 1):
        vk.add_box((0.008, 0.010, 0.298), (sx * 0.320, 0.036, 0.0), "StarBrass", bevel=0.002, bevel_seg=1)
        for sz in (-1, 1):
            vk.add_box((0.026, 0.022, 0.026), (sx * 0.312, 0.014, sz * 0.137), "StarBrass", bevel=0.003, bevel_seg=1)

    # 2. Central elevated star crest (Y = 0.054..0.415 m)
    _build_central_crest()

    # 3. Four clearly distinct mementos around the crest
    _build_open_book()
    _build_three_petal_blossom()
    _build_water_trough()
    _build_drumsticks()

    vk.finalize_and_export(
        "class_keepsake",
        os.path.join(OUT_DIR, "class_keepsake.glb"),
        os.path.join(SRC_DIR, "class_keepsake.blend"),
    )


if __name__ == "__main__":
    build_evening_chime()
    build_class_keepsake()

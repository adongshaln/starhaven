"""Group H Batch 3: ui_gear, ui_coin, ui_rosette, ui_cottage.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/H/source/build_h_batch3.py"
"""

import math
import os
import sys
import bmesh
from mathutils import Vector

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/H/source")
import h_kit as hk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/H"


def _local_pt(origin_g, rot_g, lx, ly, lz):
    """Transforms a Godot-local point (lx, ly, lz) by rot_g around origin_g."""
    rm = hk.g2b_rot(rot_g).to_matrix()
    wb = rm @ hk.g2b(lx, ly, lz)
    return (origin_g[0] + wb.x, origin_g[1] + wb.z, origin_g[2] - wb.y)


def _add_gear_ring(
    n_teeth,
    outer_r,
    root_r,
    inner_r,
    depth,
    center_g,
    color_or_mat,
    rot_g=(0, 0, 0),
    bevel=0.012,
    tooth_half_frac=0.22,
    flank_frac=0.09,
    phase=0.0,
):
    """Builds a clean quad-topology beveled gear ring in Godot XY plane (extruded along Z)."""
    bm = bmesh.new()
    hd = depth * 0.5
    front_out, front_in = [], []
    back_out, back_in = [], []

    # 4 angular stations per tooth period: flank-up start, top start, top end, flank-down end
    stations = []
    for k in range(n_teeth):
        base = phase + 2.0 * math.pi * k / n_teeth
        step = 2.0 * math.pi / n_teeth
        a0 = base - (tooth_half_frac + flank_frac) * step
        a1 = base - tooth_half_frac * step
        a2 = base + tooth_half_frac * step
        a3 = base + (tooth_half_frac + flank_frac) * step
        stations.extend([
            (a0, root_r),
            (a1, outer_r),
            (a2, outer_r),
            (a3, root_r),
        ])

    for ang, r_out in stations:
        ca, sa = math.cos(ang), math.sin(ang)
        front_out.append(bm.verts.new((r_out * ca, -hd, r_out * sa)))
        front_in.append(bm.verts.new((inner_r * ca, -hd, inner_r * sa)))
        back_out.append(bm.verts.new((r_out * ca, hd, r_out * sa)))
        back_in.append(bm.verts.new((inner_r * ca, hd, inner_r * sa)))

    n = len(stations)
    cap_edges = []
    for i in range(n):
        ni = (i + 1) % n
        # Front annulus quad
        bm.faces.new((front_in[i], front_out[i], front_out[ni], front_in[ni]))
        # Back annulus quad
        bm.faces.new((back_out[i], back_in[i], back_in[ni], back_out[ni]))
        # Outer rim quad
        bm.faces.new((front_out[i], back_out[i], back_out[ni], front_out[ni]))
        # Inner hole quad
        bm.faces.new((back_in[i], front_in[i], front_in[ni], back_in[ni]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0.0:
        cap_edges = [
            e for e in bm.edges
            if abs(abs(e.verts[0].co.y) - hd) < 1e-4 and abs(abs(e.verts[1].co.y) - hd) < 1e-4
        ]
        bw = min(bevel, depth * 0.28, (root_r - inner_r) * 0.28)
        if cap_edges and bw > 1e-4:
            bmesh.ops.bevel(bm, geom=cap_edges, offset=bw, segments=2, affect="EDGES", clamp_overlap=True)
    return hk._commit_bmesh("HGear", bm, center_g, rot_g, color_or_mat, smooth=True)


def _add_heart_3d(width, height, depth, center_g, color_or_mat, rot_g=(0, 0, 0), seg=28):
    """Builds a plump pillowy 3D heart centered near origin in Godot XY plane."""
    bm = bmesh.new()
    pts = []
    for i in range(seg):
        t = 2.0 * math.pi * i / seg
        x = 16.0 * (math.sin(t) ** 3)
        y = 13.0 * math.cos(t) - 5.0 * math.cos(2.0 * t) - 2.0 * math.cos(3.0 * t) - math.cos(4.0 * t)
        pts.append((x, y))

    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    sx = width / (max(xs) - min(xs))
    sy = height / (max(ys) - min(ys))
    cy_mid = 0.5 * (min(ys) + max(ys))
    norm_pts = [(x * sx, (y - cy_mid) * sy) for x, y in pts]

    # Build 2 concentric pillow rings + center front/back apexes for smooth domed volume
    hd = depth * 0.5
    outer_ring = [bm.verts.new((px, 0.0, py)) for px, py in norm_pts]
    mid_f = [bm.verts.new((px * 0.62, -hd * 0.72, py * 0.62 + height * 0.02)) for px, py in norm_pts]
    mid_b = [bm.verts.new((px * 0.62, hd * 0.72, py * 0.62 + height * 0.02)) for px, py in norm_pts]
    edge_f = [bm.verts.new((px * 0.94, -hd * 0.34, py * 0.94)) for px, py in norm_pts]
    edge_b = [bm.verts.new((px * 0.94, hd * 0.34, py * 0.94)) for px, py in norm_pts]

    apex_f = bm.verts.new((0.0, -hd, height * 0.04))
    apex_b = bm.verts.new((0.0, hd, height * 0.04))

    for i in range(seg):
        ni = (i + 1) % seg
        bm.faces.new((outer_ring[i], edge_f[i], edge_f[ni], outer_ring[ni]))
        bm.faces.new((edge_f[i], mid_f[i], mid_f[ni], edge_f[ni]))
        bm.faces.new((mid_f[i], apex_f, mid_f[ni]))

        bm.faces.new((edge_b[i], outer_ring[i], outer_ring[ni], edge_b[ni]))
        bm.faces.new((mid_b[i], edge_b[i], edge_b[ni], mid_b[ni]))
        bm.faces.new((apex_b, mid_b[i], mid_b[ni]))

    return hk._commit_bmesh("HHeart", bm, center_g, rot_g, color_or_mat, smooth=True)


def _add_pleated_rosette(n_petals, outer_r, valley_r, inner_r, depth, center_g, color_or_mat, rot_g=(0, 0, 0), sub_per_petal=6):
    """Builds a 12-petal 3D pleated scalloped rosette skirt with sculpted ridges & valleys."""
    bm = bmesh.new()
    n_ang = n_petals * sub_per_petal
    hd = depth * 0.5

    # Radial rings from inner_r -> mid_r -> outer_r on front and back
    f_in, f_mid, f_out = [], [], []
    b_in, b_mid, b_out = [], [], []

    for i in range(n_ang):
        ang = 2.0 * math.pi * i / n_ang
        u = n_petals * ang
        # Broad rounded scalloped petal lobes with crisp pinched valleys
        scallop = abs(math.cos(0.5 * u)) ** 0.55
        r_outer = valley_r + (outer_r - valley_r) * scallop
        r_mid = inner_r + (r_outer - inner_r) * 0.56

        # Crisp 3D pleat fold along Z (front/back wave)
        pleat = math.cos(u) * 0.018
        thick_outer = hd * (0.50 + 0.36 * scallop)
        thick_mid = hd * (0.86 + 0.18 * math.cos(u))

        ca, sa = math.cos(ang), math.sin(ang)
        f_in.append(bm.verts.new((inner_r * ca, -hd * 0.85, inner_r * sa)))
        b_in.append(bm.verts.new((inner_r * ca, hd * 0.85, inner_r * sa)))

        f_mid.append(bm.verts.new((r_mid * ca, -thick_mid + pleat * 0.65, r_mid * sa)))
        b_mid.append(bm.verts.new((r_mid * ca, thick_mid + pleat * 0.65, r_mid * sa)))

        f_out.append(bm.verts.new((r_outer * ca, -thick_outer + pleat, r_outer * sa)))
        b_out.append(bm.verts.new((r_outer * ca, thick_outer + pleat, r_outer * sa)))

    for i in range(n_ang):
        ni = (i + 1) % n_ang
        bm.faces.new((f_in[i], f_mid[i], f_mid[ni], f_in[ni]))
        bm.faces.new((f_mid[i], f_out[i], f_out[ni], f_mid[ni]))
        bm.faces.new((b_mid[i], b_in[i], b_in[ni], b_mid[ni]))
        bm.faces.new((b_out[i], b_mid[i], b_mid[ni], b_out[ni]))
        bm.faces.new((f_out[i], b_out[i], b_out[ni], f_out[ni]))
        bm.faces.new((b_in[i], f_in[i], f_in[ni], b_in[ni]))

    return hk._commit_bmesh("HPleat", bm, center_g, rot_g, color_or_mat, smooth=True)


def _add_arched_door(width, height, depth, center_g, color_or_mat, rot_g=(0, 0, 0), arch_seg=12, bevel=0.008):
    """Builds a chunky rounded-arch door in Godot XY plane."""
    hw = width * 0.5
    rect_h = max(0.02, height - hw)
    y_bot = -height * 0.5
    y_spring = y_bot + rect_h
    pts = [(-hw, y_bot), (hw, y_bot)]
    for i in range(arch_seg + 1):
        ang = math.pi * i / arch_seg
        pts.append((hw * math.cos(ang), y_spring + hw * math.sin(ang)))
    return hk.add_extruded_poly(pts, depth, center_g, color_or_mat, rot_g=rot_g, bevel=bevel, bevel_seg=2)


def build_ui_gear():
    """ui_gear: 蓝紫色8齿齿轮配黄铜轴心与右下小金齿轮."""
    hk.clear_scene()

    origin = (-0.075, 0.45, 0.0)
    tilt = (math.radians(-6), math.radians(12), math.radians(4))

    # Main chunky 8-tooth periwinkle gear ring
    _add_gear_ring(
        n_teeth=8,
        outer_r=0.38,
        root_r=0.285,
        inner_r=0.185,
        depth=0.125,
        center_g=origin,
        color_or_mat="periwinkle",
        rot_g=tilt,
        bevel=0.014,
        tooth_half_frac=0.19,
        flank_frac=0.09,
        phase=math.pi / 8.0,
    )

    # Crisp ivory inner ring accents (front & back proud collars) framing the recessed spoke cutout
    ring_rot = (tilt[0] + math.pi * 0.5, tilt[1], tilt[2])
    for sz in (-0.056, 0.056):
        hk.add_torus(
            0.200,
            0.021,
            _local_pt(origin, tilt, 0.0, 0.0, sz),
            "ivory",
            major_seg=24,
            minor_seg=8,
            rot_g=ring_rot,
        )

    # Deep navy recessed backing plate inside the cutout for high 48px contrast
    hk.add_cyl(
        0.192,
        0.192,
        0.052,
        origin,
        "deep_navy",
        seg=22,
        rot_g=ring_rot,
        bevel_caps=0.006,
    )

    # 4 chunky periwinkle spokes at 45°, 135°, 225°, 315°
    for k in range(4):
        ang = math.radians(45 + 90 * k)
        spoke_rot = (tilt[0], tilt[1], tilt[2] + ang)
        hk.add_box((0.056, 0.36, 0.088), origin, "periwinkle", rot_g=spoke_rot, bevel=0.012, bevel_seg=2)

    # Prominent gleaming BrassMetal central hub collar, hex boss & center axle pin
    brass_rot = ring_rot
    hk.add_cyl(0.114, 0.114, 0.150, origin, "BrassMetal", seg=18, rot_g=brass_rot, bevel_caps=0.014)
    hk.add_cyl(0.074, 0.070, 0.200, origin, "BrassMetal", seg=6, rot_g=brass_rot, bevel_caps=0.010)
    hk.add_cyl(0.035, 0.033, 0.236, origin, "BrassMetal", seg=12, rot_g=brass_rot, bevel_caps=0.008)

    # Smaller meshing honey-gold 6-tooth pinion gear tucked cleanly at lower-right
    # Placed in the same tilted plane along -42° so teeth interlock cleanly
    mesh_ang = math.radians(-42)
    dist = 0.455
    pinion_pos = _local_pt(origin, tilt, dist * math.cos(mesh_ang), dist * math.sin(mesh_ang), 0.008)
    _add_gear_ring(
        n_teeth=6,
        outer_r=0.195,
        root_r=0.138,
        inner_r=0.058,
        depth=0.110,
        center_g=pinion_pos,
        color_or_mat="honey",
        rot_g=tilt,
        bevel=0.011,
        tooth_half_frac=0.18,
        flank_frac=0.09,
        phase=math.radians(12),
    )
    for sz in (-0.048, 0.048):
        hk.add_torus(
            0.076,
            0.016,
            _local_pt(pinion_pos, tilt, 0.0, 0.0, sz),
            "ivory",
            major_seg=16,
            minor_seg=7,
            rot_g=ring_rot,
        )
    hk.add_cyl(0.056, 0.054, 0.155, pinion_pos, "BrassMetal", seg=6, rot_g=brass_rot, bevel_caps=0.010)

    hk.finalize_ui_icon("ui_gear", OUT_DIR, target_span=0.92)


def build_ui_coin():
    """ui_coin: 堆叠金星硬币配立体四角星浮雕."""
    hk.clear_scene()

    # Two thick beveled BrassMetal/honey coins stacked at bottom-left
    stack_specs = [
        ((-0.21, 0.05, 0.04), (math.radians(6), math.radians(4), math.radians(4)), "BrassMetal", "honey"),
        ((-0.16, 0.155, -0.02), (math.radians(5), math.radians(-5), math.radians(-4)), "honey", "BrassMetal"),
    ]
    for pos, rot, rim_mat, face_mat in stack_specs:
        # Outer coin disc
        hk.add_cyl(0.245, 0.245, 0.092, pos, rim_mat, seg=28, rot_g=rot, bevel_caps=0.014)
        # Contrasting top/bottom inner face & rim band
        hk.add_cyl(0.200, 0.200, 0.100, pos, face_mat, seg=24, rot_g=rot, bevel_caps=0.008)
        hk.add_torus(0.240, 0.022, pos, "BrassMetal", major_seg=26, minor_seg=8, rot_g=rot)

    # Large hero honey-gold star coin leaning boldly upright/angled toward (0, 0.30, 1)
    hero_pos = (0.11, 0.39, 0.04)
    hero_tilt = (math.radians(-10), math.radians(-14), math.radians(-8))
    hero_cyl_rot = (hero_tilt[0] + math.pi * 0.5, hero_tilt[1], hero_tilt[2])

    # Thick BrassMetal beveled outer rim + honey coin body
    hk.add_cyl(0.352, 0.352, 0.104, hero_pos, "honey", seg=32, rot_g=hero_cyl_rot, bevel_caps=0.016)
    hk.add_torus(0.338, 0.042, hero_pos, "BrassMetal", major_seg=32, minor_seg=10, rot_g=hero_cyl_rot)

    # Smooth ivory-tinted gold center face (recessed slightly inside proud brass rim)
    hk.add_cyl(0.266, 0.266, 0.114, hero_pos, "FFF4D4", seg=28, rot_g=hero_cyl_rot, bevel_caps=0.008)

    # Warm honey inner bezel ring framing the ivory-gold center face
    for sz in (-0.052, 0.052):
        hk.add_torus(0.268, 0.018, _local_pt(hero_pos, hero_tilt, 0.0, 0.0, sz), "honey", major_seg=28, minor_seg=8, rot_g=hero_cyl_rot)

    # Crisp raised 3D 4-point BrassMetal star emblem on front and back
    star_front = _local_pt(hero_pos, hero_tilt, 0.0, 0.0, 0.064)
    star_back = _local_pt(hero_pos, hero_tilt, 0.0, 0.0, -0.064)
    hk.add_star_3d(star_front, 0.215, 0.088, 0.068, 4, "BrassMetal", rot_g=hero_tilt)
    hk.add_star_3d(star_back, 0.215, 0.088, 0.068, 4, "BrassMetal", rot_g=hero_tilt)
    # Center honey dome accent on the star hub
    hk.add_sphere((0.048, 0.048, 0.048), _local_pt(hero_pos, hero_tilt, 0.0, 0.0, 0.076), "honey", seg=12, rings=8)

    hk.finalize_ui_icon("ui_coin", OUT_DIR, target_span=0.92)


def build_ui_rosette():
    """ui_rosette: 粉珊瑚褶皱奖章配燕尾飘带与立体红心."""
    hk.clear_scene()

    badge_pos = (0.0, 0.56, 0.02)
    tilt = (math.radians(-6), math.radians(8), 0.0)

    # Twin notched swallowtail ribbon tails draping down cleanly from behind badge
    for sx in (-1, 1):
        yaw_tail = math.radians(sx * 17)
        tail_rot = (tilt[0] + math.radians(4), tilt[1], tilt[2] + yaw_tail)
        tail_origin = _local_pt(badge_pos, tilt, sx * 0.085, -0.28, -0.052)

        # Swallowtail polygon in local XY: top straight, bottom V-notch at y=-0.25
        tail_pts = [
            (-0.088, 0.22),
            (0.088, 0.22),
            (0.088, -0.25),
            (0.0, -0.150),
            (-0.088, -0.25),
        ]
        hk.add_extruded_poly(tail_pts, 0.036, tail_origin, "coral", rot_g=tail_rot, bevel=0.008, bevel_seg=2)

        # Crisp honey vertical trim stripe down each tail
        trim_pts = [
            (-0.028, 0.20),
            (0.028, 0.20),
            (0.028, -0.184),
            (0.0, -0.146),
            (-0.028, -0.184),
        ]
        trim_origin = _local_pt(tail_origin, tail_rot, 0.0, 0.0, 0.015)
        hk.add_extruded_poly(trim_pts, 0.022, trim_origin, "honey", rot_g=tail_rot, bevel=0.004, bevel_seg=1)

    # 12-petal scalloped 3D pleated pink-coral rim
    _add_pleated_rosette(
        n_petals=12,
        outer_r=0.355,
        valley_r=0.285,
        inner_r=0.195,
        depth=0.082,
        center_g=badge_pos,
        color_or_mat="coral",
        rot_g=tilt,
        sub_per_petal=6,
    )

    # Secondary warm rose inner scalloped backing layer cleanly behind the ivory ring
    _add_pleated_rosette(
        n_petals=12,
        outer_r=0.285,
        valley_r=0.238,
        inner_r=0.165,
        depth=0.064,
        center_g=_local_pt(badge_pos, tilt, 0.0, 0.0, 0.012),
        color_or_mat="rose",
        rot_g=(tilt[0], tilt[1], tilt[2] + math.pi / 12.0),
        sub_per_petal=5,
    )

    # Crisp ivory inner ring + bright ivory medallion center disk strictly proud of rose layer
    ring_rot = (tilt[0] + math.pi * 0.5, tilt[1], tilt[2])
    hk.add_cyl(0.200, 0.200, 0.098, _local_pt(badge_pos, tilt, 0.0, 0.0, 0.014), "ivory", seg=26, rot_g=ring_rot, bevel_caps=0.010)
    hk.add_torus(0.206, 0.030, _local_pt(badge_pos, tilt, 0.0, 0.0, 0.044), "ivory", major_seg=28, minor_seg=10, rot_g=ring_rot)

    # Plump glossy raised 3D berry/coral sculpted heart right in the center!
    heart_pos = _local_pt(badge_pos, tilt, 0.0, -0.005, 0.086)
    _add_heart_3d(0.245, 0.225, 0.112, heart_pos, "berry", rot_g=tilt, seg=28)

    hk.finalize_ui_icon("ui_rosette", OUT_DIR, target_span=0.92)


def build_ui_cottage():
    """ui_cottage: Q版蓝瓦尖顶小屋配珊瑚红烟囱与海青窗."""
    hk.clear_scene()

    # Rotate 26° around Y so front gable (with arched door) + side wall (with window) both read cleanly
    origin = (0.0, 0.0, 0.0)
    yaw = (0.0, math.radians(-26), 0.0)

    def c_pt(lx, ly, lz):
        return _local_pt(origin, yaw, lx, ly, lz)

    # Chunky cream-shadow stone foundation plinth
    hk.add_box((0.58, 0.08, 0.52), c_pt(0.0, 0.04, 0.0), "cream_shadow", rot_g=yaw, bevel=0.018, bevel_seg=2)

    # Plump ivory cottage lower walls
    hk.add_box((0.54, 0.36, 0.48), c_pt(0.0, 0.25, 0.0), "ivory", rot_g=yaw, bevel=0.024, bevel_seg=2)

    # Gable triangle wall fill (extruded along local Z)
    gable_pts = [(-0.265, 0.0), (0.265, 0.0), (0.0, 0.34)]
    hk.add_extruded_poly(gable_pts, 0.46, c_pt(0.0, 0.41, 0.0), "ivory", rot_g=yaw, bevel=0.012, bevel_seg=2)

    # Steep overhanging periwinkle/deep_navy shingled gable roof
    # Peak at local y=0.78, eaves around y=0.39, width half=0.365
    slope_ang = math.atan2(0.39, 0.365)  # ~46.9°
    slope_len = math.hypot(0.365, 0.39) + 0.04
    for sx in (-1, 1):
        r_rot = (0.0, yaw[1], -sx * slope_ang)
        mid_x = sx * 0.182
        mid_y = 0.585
        # Main periwinkle roof slab
        hk.add_box((slope_len, 0.068, 0.59), c_pt(mid_x, mid_y, 0.0), "periwinkle", rot_g=r_rot, bevel=0.018, bevel_seg=2)
        # 3 stepped 3D roof shingle tiers (predominantly periwinkle with subtle darker blue & deep_navy eaves/ridge)
        for u, col in ((0.22, "deep_navy"), (0.50, "5365C7"), (0.78, "periwinkle")):
            rx_loc = sx * (0.36 * (1.0 - u))
            ry_loc = 0.40 + 0.38 * u + 0.025
            hk.add_box((0.165, 0.036, 0.605), c_pt(rx_loc, ry_loc, 0.0), col, rot_g=r_rot, bevel=0.010, bevel_seg=2)

    # Deep navy roof ridge cap beam along top peak
    hk.add_box((0.095, 0.088, 0.650), c_pt(0.0, 0.788, 0.0), "deep_navy", rot_g=yaw, bevel=0.022, bevel_seg=2)

    # Thick ivory bargeboards framing the front (+Z) and back (-Z) gable eaves cleanly proud of roof slabs
    barge_len = math.hypot(0.365, 0.39) + 0.045
    for sz in (-1, 1):
        for sx in (-1, 1):
            b_rot = (0.0, yaw[1], -sx * slope_ang)
            hk.add_box((barge_len, 0.064, 0.056), c_pt(sx * 0.184, 0.586, sz * 0.312), "ivory", rot_g=b_rot, bevel=0.014, bevel_seg=2)
    # Peak finial block
    hk.add_sphere((0.044, 0.044, 0.044), c_pt(0.0, 0.812, 0.320), "BrassMetal", seg=10, rings=6)

    # Cute coral brick chimney with ivory cap & dark flue on right-back roof slope (+X, -Z)
    chim_pos = c_pt(0.20, 0.72, -0.11)
    hk.add_box((0.135, 0.25, 0.135), chim_pos, "coral", rot_g=yaw, bevel=0.016, bevel_seg=2)
    hk.add_box((0.170, 0.055, 0.170), c_pt(0.20, 0.845, -0.11), "ivory", rot_g=yaw, bevel=0.014, bevel_seg=2)
    hk.add_box((0.090, 0.024, 0.090), c_pt(0.20, 0.868, -0.11), "deep_navy", rot_g=yaw, bevel=0.004, bevel_seg=1)

    # Arched honey wooden front door with BrassMetal knob on front gable wall (+Z)
    _add_arched_door(0.22, 0.30, 0.050, c_pt(-0.07, 0.21, 0.242), "warm_wood", rot_g=yaw, bevel=0.010)
    _add_arched_door(0.175, 0.265, 0.058, c_pt(-0.07, 0.20, 0.248), "honey", rot_g=yaw, bevel=0.010)
    # Vertical plank groove accent & BrassMetal doorknob
    hk.add_box((0.014, 0.18, 0.015), c_pt(-0.07, 0.19, 0.276), "amber", rot_g=yaw, bevel=0.003, bevel_seg=1)
    hk.add_sphere((0.026, 0.026, 0.026), c_pt(-0.015, 0.19, 0.285), "BrassMetal", seg=10, rings=6)
    # Front stone doorstep
    hk.add_box((0.24, 0.055, 0.12), c_pt(-0.07, 0.03, 0.285), "cream_shadow", rot_g=yaw, bevel=0.012, bevel_seg=2)

    # Small round sea_teal attic window in front gable peak (+Z)
    attic_rot = (math.pi * 0.5, yaw[1], 0.0)
    hk.add_cyl(0.068, 0.068, 0.045, c_pt(0.0, 0.51, 0.235), "ivory", seg=16, rot_g=attic_rot, bevel_caps=0.008)
    hk.add_cyl(0.046, 0.046, 0.054, c_pt(0.0, 0.51, 0.238), "sea_teal", seg=16, rot_g=attic_rot, bevel_caps=0.005)

    # Bright sea_teal framed window on the visible right side wall (+X) AND small side window on front-right
    side_rot = (0.0, yaw[1] + math.pi * 0.5, 0.0)
    # Main side wall window (+X face, clearly visible at -26° yaw!)
    hk.add_box((0.23, 0.22, 0.045), c_pt(0.272, 0.24, 0.04), "ivory", rot_g=side_rot, bevel=0.012, bevel_seg=2)
    hk.add_box((0.175, 0.165, 0.056), c_pt(0.276, 0.24, 0.04), "sea_teal", rot_g=side_rot, bevel=0.006, bevel_seg=1)
    # Cross muntin bars & coral window box sill
    hk.add_box((0.022, 0.17, 0.064), c_pt(0.279, 0.24, 0.04), "ivory", rot_g=side_rot, bevel=0.004, bevel_seg=1)
    hk.add_box((0.18, 0.022, 0.064), c_pt(0.279, 0.24, 0.04), "ivory", rot_g=side_rot, bevel=0.004, bevel_seg=1)
    hk.add_box((0.25, 0.055, 0.085), c_pt(0.285, 0.125, 0.04), "coral", rot_g=side_rot, bevel=0.012, bevel_seg=2)

    # Cute secondary sea_teal window on front wall to right of door (+X, +Z)
    hk.add_box((0.145, 0.155, 0.042), c_pt(0.145, 0.24, 0.242), "ivory", rot_g=yaw, bevel=0.010, bevel_seg=2)
    hk.add_box((0.105, 0.115, 0.052), c_pt(0.145, 0.24, 0.246), "sea_teal", rot_g=yaw, bevel=0.005, bevel_seg=1)
    hk.add_box((0.018, 0.12, 0.058), c_pt(0.145, 0.24, 0.248), "ivory", rot_g=yaw, bevel=0.003, bevel_seg=1)

    hk.finalize_ui_icon("ui_cottage", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_gear()
    build_ui_coin()
    build_ui_rosette()
    build_ui_cottage()

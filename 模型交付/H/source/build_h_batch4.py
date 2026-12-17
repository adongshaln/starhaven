"""Group H Batch 4: ui_glove, ui_seeds, ui_lens, ui_almanac.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/H/source/build_h_batch4.py"
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/H/source")
import h_kit as hk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/H"


def _make_xform(pivot_g, rot_g):
    """Returns helpers to place points & orientations in a tilted local Godot frame."""
    rm_b = hk.g2b_rot(rot_g).to_matrix()
    piv_b = hk.g2b(*pivot_g)

    def pt(lx, ly, lz):
        wb = piv_b + rm_b @ hk.g2b(lx, ly, lz)
        return (wb.x, wb.z, -wb.y)

    def rot(local_rot=(0.0, 0.0, 0.0)):
        r_total = (rm_b @ hk.g2b_rot(local_rot).to_matrix()).to_euler("XYZ")
        # Convert Blender XYZ euler back to Godot rot_g (rx, ry, rz) -> Blender (rx, -rz, ry)
        return (r_total.x, r_total.z, -r_total.y)

    return pt, rot


def _add_finger_lathe(p0_g, p1_g, r_base, r_mid, r_tip, color_or_mat, seg=14, rings=5):
    """Builds a seamless tapered capsule with flared root and hemispherical tip."""
    v0 = Vector(p0_g)
    v1 = Vector(p1_g)
    delta = v1 - v0
    length = delta.length
    mid = (v0 + v1) * 0.5
    d_b = hk.g2b(*delta).normalized()
    q = Vector((0, 0, 1)).rotation_difference(d_b)
    e = q.to_euler("XYZ")
    rot_g = (e.x, e.z, -e.y)

    prof = []
    # Smoothly rounded root tucked deep inside palm
    for i in range(3):
        a = -math.pi * 0.5 + (math.pi * 0.5) * (i / 3.0)
        prof.append((-length * 0.5 + r_base * 0.7 * math.sin(a), max(0.004, r_base * math.cos(a))))
    # Gentle knuckle transition along finger shaft
    prof.append((-length * 0.28, r_base * 0.94))
    prof.append((0.0, r_mid))
    prof.append((length * 0.26, (r_mid + r_tip) * 0.51))
    # Smooth hemispherical fingertip
    for i in range(rings + 1):
        a = (math.pi * 0.5) * (i / rings)
        prof.append((length * 0.5 + r_tip * math.sin(a), max(0.004, r_tip * math.cos(a))))

    return hk.add_lathe(prof, (mid.x, mid.y, mid.z), color_or_mat, seg=seg, rot_g=rot_g)


def build_ui_glove():
    """ui_glove: 蜜黄色园艺手套配海蓝绿翻折袖口与珊瑚色花朵纽扣."""
    hk.clear_scene()

    # Friendly upright pose tilted subtly for a lively toy silhouette
    pt, rot = _make_xform((0.0, 0.42, 0.0), (math.radians(-7), math.radians(10), math.radians(-11)))

    # Flared sea_teal cuff (y from -0.41 to -0.16 in local coords)
    cuff_prof = [
        (-0.415, 0.242),
        (-0.390, 0.252),
        (-0.335, 0.228),
        (-0.255, 0.198),
        (-0.180, 0.186),
        (-0.155, 0.170),
    ]
    hk.add_lathe(cuff_prof, pt(0, 0, 0), "sea_teal", seg=24, scale_xz=(1.0, 0.56), rot_g=rot())
    # Rounded bottom cuff lip
    hk.add_torus(
        0.238, 0.025, pt(0, -0.395, 0), "sea_teal",
        major_seg=24, minor_seg=8, rot_g=rot(), scale_xyz=(1.0, 1.0, 0.56)
    )
    # Crisp ivory trim band separating cuff from palm
    hk.add_torus(
        0.194, 0.028, pt(0, -0.182, 0), "ivory",
        major_seg=24, minor_seg=8, rot_g=rot(), scale_xyz=(1.0, 1.05, 0.58)
    )

    # Cute coral 5-petal flower button on the wrist (+Z front)
    btn_c = (0.045, -0.275, 0.125)
    for i in range(5):
        ang = math.pi * 0.5 + 2.0 * math.pi * i / 5.0
        px = btn_c[0] + 0.046 * math.cos(ang)
        py = btn_c[1] + 0.046 * math.sin(ang)
        hk.add_sphere((0.034, 0.034, 0.024), pt(px, py, btn_c[2]), "coral", seg=10, rings=6, rot_g=rot())
    hk.add_sphere((0.028, 0.028, 0.028), pt(btn_c[0], btn_c[1], btn_c[2] + 0.012), "ivory", seg=10, rings=6, rot_g=rot())

    # Plump rounded yellow palm (continuous cushion blending cleanly into finger roots)
    hk.add_sphere((0.235, 0.215, 0.122), pt(0.0, 0.005, 0.0), "honey", seg=24, rings=14, rot_g=rot())
    hk.add_box((0.37, 0.115, 0.155), pt(0.0, 0.110, 0.006), "honey", rot_g=rot(), bevel=0.050, bevel_seg=3)

    # 4 individually separated puffy fingers rooted seamlessly inside the palm (no pinch spheres)
    fingers = [
        (-0.165, 0.110, -0.218, 0.378, 0.026, 0.054, 0.047, 0.043),  # Index
        (-0.056, 0.120, -0.070, 0.440, 0.032, 0.056, 0.049, 0.045),  # Middle
        ( 0.058, 0.115,  0.082, 0.408, 0.026, 0.054, 0.047, 0.043),  # Ring
        ( 0.162, 0.095,  0.228, 0.315, 0.018, 0.050, 0.043, 0.039),  # Pinky
    ]
    for xb, yb, xt, yt, zt, rb, rm_f, rt in fingers:
        _add_finger_lathe(pt(xb, yb, 0.0), pt(xt, yt, zt), rb, rm_f, rt, "honey", seg=14, rings=5)

    # Seamless angled plump thumb starting deep inside the palm (-X side)
    _add_finger_lathe(pt(-0.145, -0.085, 0.010), pt(-0.365, 0.150, 0.060), 0.078, 0.062, 0.052, "honey", seg=14, rings=5)

    hk.finalize_ui_icon("ui_glove", OUT_DIR, target_span=0.92)


def _add_ruffled_collar(center_g, y_bot, y_top, r_bot, r_top, wall, waves, amp, color_or_mat, seg=36):
    """Creates a thick-walled scalloped/ruffled cloth pouch collar."""
    bm = bmesh.new()
    rows = 5
    outer_rings = []
    inner_rings = []
    for ri in range(rows):
        t = ri / (rows - 1)
        y_base = y_bot + (y_top - y_bot) * (t ** 0.85)
        r_base = r_bot + (r_top - r_bot) * (t ** 1.15)
        o_ring, i_ring = [], []
        for si in range(seg):
            ang = 2.0 * math.pi * si / seg
            w = math.sin(waves * ang + 0.4)
            r_o = r_base + amp * (t ** 1.2) * w
            r_i = max(0.01, r_o - wall)
            y_w = y_base + amp * 0.62 * (t ** 1.3) * math.cos(waves * ang + 0.4)
            ca, sa = math.cos(ang), -math.sin(ang)
            o_ring.append(bm.verts.new((r_o * ca, r_o * sa, y_w)))
            i_ring.append(bm.verts.new((r_i * ca, r_i * sa, y_w)))
        outer_rings.append(o_ring)
        inner_rings.append(i_ring)

    for ri in range(rows - 1):
        o0, o1 = outer_rings[ri], outer_rings[ri + 1]
        i0, i1 = inner_rings[ri], inner_rings[ri + 1]
        for si in range(seg):
            ns = (si + 1) % seg
            bm.faces.new((o0[si], o0[ns], o1[ns], o1[si]))
            bm.faces.new((i0[ns], i0[si], i1[si], i1[ns]))

    ot, it = outer_rings[-1], inner_rings[-1]
    ob, ib = outer_rings[0], inner_rings[0]
    for si in range(seg):
        ns = (si + 1) % seg
        bm.faces.new((ot[si], ot[ns], it[ns], it[si]))
        bm.faces.new((ib[si], ib[ns], ob[ns], ob[si]))

    return hk._commit_bmesh("HCollar", bm, center_g, (0, 0, 0), color_or_mat, smooth=True)


def build_ui_seeds():
    """ui_seeds: 束口白蓝花种子袋配珊瑚红蝴蝶结与金色麦穗."""
    hk.clear_scene()

    # Dipped periwinkle lower sack base (plump pouch silhouette)
    base_prof = [
        (0.000, 0.165),
        (0.025, 0.250),
        (0.085, 0.305),
        (0.165, 0.322),
        (0.240, 0.312),
    ]
    hk.add_lathe(base_prof, (0, 0, 0), "periwinkle", seg=24, scale_xz=(1.0, 0.88))

    # Ivory plump upper sack body rising to cinched neck
    upper_prof = [
        (0.222, 0.306),
        (0.252, 0.314),
        (0.325, 0.282),
        (0.395, 0.205),
        (0.452, 0.140),
        (0.482, 0.140),
    ]
    hk.add_lathe(upper_prof, (0, 0, 0), "ivory", seg=24, scale_xz=(1.0, 0.88))

    # Cloth gather pleats radiating down from the cinched neck
    for i in range(8):
        ang = (i + 0.35) * (2.0 * math.pi / 8.0)
        gx = math.cos(ang) * 0.165
        gz = math.sin(ang) * 0.165 * 0.88
        hk.add_tube_path(
            [(gx * 1.48, 0.335, gz * 1.48), (gx * 0.90, 0.455, gz * 0.90)],
            [0.026, 0.020],
            "ivory",
            seg=8,
        )

    # Dark inner pouch mouth plug
    hk.add_cyl(0.125, 0.138, 0.08, (0, 0.50, 0), "deep_navy", seg=16, scale_xz=(1.0, 0.88), bevel_caps=0.006)

    # Ruffled flared ivory pouch collar at top (7 organic cloth waves)
    _add_ruffled_collar(
        (0, 0, 0), y_bot=0.455, y_top=0.605, r_bot=0.140, r_top=0.238,
        wall=0.026, waves=7, amp=0.028, color_or_mat="ivory", seg=35
    )

    # Chunky coral tie cord around cinched neck
    hk.add_torus(
        0.148, 0.030, (0, 0.456, 0), "coral",
        major_seg=24, minor_seg=10, scale_xyz=(1.0, 1.0, 0.88)
    )
    hk.add_sphere((0.048, 0.044, 0.044), (0, 0.452, 0.142), "coral", seg=12, rings=8)

    # Two sculpted hanging bow loops (perky upper ears + hanging tails)
    for sx in (-1, 1):
        loop_pts = [
            (sx * 0.020, 0.454, 0.155),
            (sx * 0.120, 0.505, 0.195),
            (sx * 0.165, 0.455, 0.185),
            (sx * 0.105, 0.410, 0.175),
            (sx * 0.020, 0.448, 0.155),
        ]
        hk.add_tube_path(loop_pts, [0.022, 0.028, 0.030, 0.026, 0.020], "coral", seg=10)
        tail_pts = [
            (sx * 0.016, 0.445, 0.160),
            (sx * 0.058, 0.362, 0.245),
            (sx * 0.082, 0.278, 0.280),
        ]
        hk.add_tube_path(tail_pts, [0.022, 0.024, 0.020], "coral", seg=8)

    # Bold sculpted 3D honey wheat-ear sprig leaning gently for a crisp wheat silhouette
    stem_pts = [
        (-0.010, 0.48, 0.0),
        (0.018, 0.62, 0.005),
        (0.068, 0.78, 0.0),
        (0.112, 0.90, -0.005),
    ]
    hk.add_tube_path(stem_pts, [0.024, 0.020, 0.016, 0.012], "leaf", seg=10)

    # Two lush sprout leaves framing the pouch collar
    hk.add_leaf_3d((-0.02, 0.545, 0.01), dir_yaw=math.radians(152), pitch=math.radians(24), length=0.26, width=0.130, thickness=0.030, curl=0.24, color_or_mat="leaf", seg_len=5)
    hk.add_leaf_3d((0.02, 0.535, 0.015), dir_yaw=math.radians(20), pitch=math.radians(18), length=0.24, width=0.120, thickness=0.028, curl=0.22, color_or_mat="leaf", seg_len=5)

    # Alternating plump honey wheat kernels splayed clearly so individual kernels silhouette at 48px
    grain_rows = [
        (0.035, 0.675, 0.004),
        (0.060, 0.750, 0.002),
        (0.086, 0.825, -0.002),
    ]
    for idx, (gx, gy, gz) in enumerate(grain_rows):
        sc = 1.0 - idx * 0.08
        for sx in (-1, 1):
            tilt_z = sx * -0.68 - 0.18
            hk.add_sphere(
                (0.036 * sc, 0.072 * sc, 0.036 * sc),
                (gx + sx * 0.056 * sc, gy + (0.016 if sx > 0 else 0.0), gz),
                "honey",
                seg=12,
                rings=8,
                rot_g=(0.06 * sx, 0.0, tilt_z),
            )
    # Top wheat crown grain + short golden awn tip
    hk.add_sphere((0.036, 0.072, 0.036), (0.112, 0.900, -0.005), "honey", seg=12, rings=8, rot_g=(0.0, 0.0, -0.22))
    hk.add_tube_path([(0.120, 0.94, -0.005), (0.145, 0.99, -0.006)], [0.013, 0.006], "honey", seg=6)

    hk.finalize_ui_icon("ui_seeds", OUT_DIR, target_span=0.92)


def build_ui_lens():
    """ui_lens: 琥珀木柄黄铜海蓝绿框放大镜带透明镜片与高光弧."""
    hk.clear_scene()

    pose_rot = (math.radians(-10), math.radians(14), math.radians(38))
    pt, rot = _make_xform((0.0, 0.44, 0.0), pose_rot)

    lc = (0.0, 0.155, 0.0)
    face_rot = rot((math.pi * 0.5, 0.0, 0.0))

    # Sea-teal outer rim & gleaming BrassMetal inner lens bezel
    hk.add_torus(0.285, 0.042, pt(*lc), "sea_teal", major_seg=28, minor_seg=12, rot_g=face_rot)
    hk.add_torus(0.242, 0.046, pt(*lc), "BrassMetal", major_seg=28, minor_seg=12, rot_g=face_rot)

    # Glossy domed ClearLens glass disc inside bezel
    hk.add_sphere((0.228, 0.228, 0.044), pt(*lc), "ClearLens", seg=24, rings=10, rot_g=rot())

    # Crisp curved ivory specular glint highlight arc + dot on the front glass surface
    glint_rot = rot((math.pi * 0.5, 0.0, math.radians(108)))
    hk.add_torus(
        0.142, 0.022, pt(lc[0], lc[1], lc[2] + 0.040), "ivory",
        major_seg=12, minor_seg=8, rot_g=glint_rot, arc_rad=math.radians(70)
    )
    hk.add_sphere((0.022, 0.022, 0.016), pt(lc[0] - 0.128, lc[1] + 0.050, lc[2] + 0.042), "ivory", seg=10, rings=6, rot_g=rot())

    # Gleaming BrassMetal neck ferrule
    ferrule_prof = [
        (-0.265, 0.070),
        (-0.250, 0.078),
        (-0.232, 0.064),
        (-0.175, 0.056),
        (-0.145, 0.064),
        (-0.120, 0.058),
    ]
    hk.add_lathe(ferrule_prof, pt(0, 0, 0), "BrassMetal", seg=18, rot_g=rot())

    # Chunky turned amber wooden handle with honey accent ring & end pommel
    handle_prof = [
        (-0.565, 0.048),
        (-0.540, 0.068),
        (-0.485, 0.080),
        (-0.405, 0.074),
        (-0.330, 0.060),
        (-0.275, 0.066),
        (-0.262, 0.062),
    ]
    hk.add_lathe(handle_prof, pt(0, 0, 0), "amber", seg=18, rot_g=rot())
    hk.add_torus(0.064, 0.019, pt(0, -0.318, 0), "honey", major_seg=18, minor_seg=8, rot_g=rot())
    hk.add_sphere((0.060, 0.050, 0.060), pt(0, -0.570, 0), "honey", seg=14, rings=8, rot_g=rot())

    hk.finalize_ui_icon("ui_lens", OUT_DIR, target_span=0.92)


def _add_curled_page(center_g, width, height, thickness, rot_g, color_or_mat):
    """Creates a thick subdivided page whose bottom-right corner curls forward (+Z) and up (+Y)."""
    bm = bmesh.new()
    nx, ny = 10, 10
    hw, hh = width * 0.5, height * 0.5
    ht = thickness * 0.5
    front_grid = []
    back_grid = []

    for iy in range(ny + 1):
        v = iy / ny
        row_f, row_b = [], []
        for ix in range(nx + 1):
            u = ix / nx
            lx = -hw + width * u
            ly = -hh + height * v
            d = max(0.0, (u - 0.40) / 0.60) * max(0.0, (0.60 - v) / 0.60)
            curl = (d ** 1.30)
            cx = lx - curl * 0.060
            cy = ly + curl * 0.082
            cz = curl * 0.120
            row_f.append(bm.verts.new((cx, -cz - ht, cy)))
            row_b.append(bm.verts.new((cx, -cz + ht, cy)))
        front_grid.append(row_f)
        back_grid.append(row_b)

    for iy in range(ny):
        for ix in range(nx):
            f00, f10 = front_grid[iy][ix], front_grid[iy][ix + 1]
            f01, f11 = front_grid[iy + 1][ix], front_grid[iy + 1][ix + 1]
            bm.faces.new((f00, f10, f11, f01))

            b00, b10 = back_grid[iy][ix], back_grid[iy][ix + 1]
            b01, b11 = back_grid[iy + 1][ix], back_grid[iy + 1][ix + 1]
            bm.faces.new((b00, b01, b11, b10))

    for ix in range(nx):
        bm.faces.new((back_grid[0][ix], back_grid[0][ix + 1], front_grid[0][ix + 1], front_grid[0][ix]))
        bm.faces.new((front_grid[ny][ix], front_grid[ny][ix + 1], back_grid[ny][ix + 1], back_grid[ny][ix]))
    for iy in range(ny):
        bm.faces.new((front_grid[iy][0], front_grid[iy + 1][0], back_grid[iy + 1][0], back_grid[iy][0]))
        bm.faces.new((back_grid[iy][nx], back_grid[iy + 1][nx], front_grid[iy + 1][nx], front_grid[iy][nx]))

    return hk._commit_bmesh("HCurledPage", bm, center_g, rot_g, color_or_mat, smooth=True)


def build_ui_almanac():
    """ui_almanac: 红色翻页台历配双黄铜环与立体金色太阳."""
    hk.clear_scene()

    # Subtle yaw so both the front sun page and A-frame side profile read cleanly
    yaw = math.radians(-11)
    tilt_f = math.radians(-14)
    tilt_b = math.radians(15)

    pt_f, rot_f = _make_xform((0.0, 0.36, 0.06), (tilt_f, yaw, 0.0))
    pt_b, rot_b = _make_xform((0.0, 0.36, -0.09), (tilt_b, yaw, 0.0))

    # Deep navy A-frame backing stand
    hk.add_box((0.68, 0.70, 0.052), pt_f(0, 0.0, 0), "deep_navy", rot_g=rot_f(), bevel=0.022, bevel_seg=2)
    hk.add_box((0.64, 0.67, 0.044), pt_b(0, -0.01, 0), "deep_navy", rot_g=rot_b(), bevel=0.018, bevel_seg=2)
    pt_y, rot_y = _make_xform((0.0, 0.04, -0.015), (0.0, yaw, 0.0))
    hk.add_box((0.60, 0.052, 0.28), pt_y(0, 0, 0), "deep_navy", rot_g=rot_y(), bevel=0.016, bevel_seg=2)

    # Thick stacked flip pages (stepped cream_shadow layers + curled ivory hero page)
    hk.add_box((0.60, 0.49, 0.055), pt_f(0, -0.072, 0.045), "cream_shadow", rot_g=rot_f(), bevel=0.014, bevel_seg=2)
    hk.add_box((0.585, 0.475, 0.028), pt_f(0, -0.070, 0.074), "ivory", rot_g=rot_f(), bevel=0.010, bevel_seg=1)

    # Front hero ivory page with gently curled bottom-right corner
    _add_curled_page(pt_f(0, -0.066, 0.096), 0.585, 0.475, 0.022, rot_f(), "ivory")

    # Glossy tomato-red top header bar
    hk.add_box((0.64, 0.160, 0.092), pt_f(0, 0.252, 0.062), "tomato", rot_g=rot_f(), bevel=0.028, bevel_seg=3)

    # Twin gleaming BrassMetal binding rings arching vertically (rz = pi/2!) over the red header
    for sx in (-1, 1):
        hk.add_torus(
            0.074, 0.022, pt_f(sx * 0.175, 0.305, 0.052), "BrassMetal",
            major_seg=18, minor_seg=10, rot_g=rot_f((0.0, 0.0, math.pi * 0.5))
        )

    # Cheerful protruding 3D honey sun with 8 chunky rounded rays centered on the page
    sun_c = (0.0, -0.066, 0.114)
    hk.add_sphere((0.112, 0.112, 0.050), pt_f(*sun_c), "honey", seg=20, rings=10, rot_g=rot_f())
    for i in range(8):
        ang = 2.0 * math.pi * i / 8.0
        rx = math.cos(ang) * 0.148
        ry = math.sin(ang) * 0.148
        hk.add_sphere(
            (0.055, 0.034, 0.032),
            pt_f(sun_c[0] + rx, sun_c[1] + ry, sun_c[2] + 0.004),
            "honey",
            seg=12,
            rings=8,
            rot_g=rot_f((0.0, 0.0, ang)),
        )

    hk.finalize_ui_icon("ui_almanac", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_glove()
    build_ui_seeds()
    build_ui_lens()
    build_ui_almanac()

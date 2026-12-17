"""Group H Batch 2: ui_hammer, ui_supper, ui_moon, ui_camera.

Run via:
  blender --background --factory-startup --python "/Users/mac/Documents/all project/模拟/模型交付/H/source/build_h_batch2.py"
"""

import math
import os
import sys
import bmesh
from mathutils import Vector, Matrix

sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/H/source")
import h_kit as hk

OUT_DIR = "/Users/mac/Documents/all project/模拟/模型交付/H"


def _godot_dir_from_rot(rot_g):
    """Returns unit Godot vector (dx, dy, dz) of local cylinder +Y axis after rot_g."""
    rm = hk.g2b_rot(rot_g).to_matrix()
    db = rm @ Vector((0.0, 0.0, 1.0))
    return (db.x, db.z, -db.y)


def _offset_along(origin_g, dir_g, dist):
    return (
        origin_g[0] + dir_g[0] * dist,
        origin_g[1] + dir_g[1] * dist,
        origin_g[2] + dir_g[2] * dist,
    )


def build_ui_hammer():
    """ui_hammer: Honey-yellow craft mallet crossed in front of deep-navy blueprint scroll."""
    hk.clear_scene()

    # 1. Blueprint scroll (behind at -Z, tilted top-left to bottom-right ~-40 deg)
    s_center = (-0.02, 0.38, -0.10)
    s_rot = (math.radians(18), math.radians(-10), math.radians(42))
    s_dir = _godot_dir_from_rot(s_rot)

    # Outer deep-navy rolled blueprint sleeve
    hk.add_cyl(0.138, 0.138, 0.68, s_center, "deep_navy", seg=22, rot_g=s_rot, bevel_caps=0.014)
    # Rolled paper edge lip along outer wrap for scroll silhouette cue
    hk.add_box((0.036, 0.65, 0.06), _offset_along(s_center, (0.11, 0.06, 0.07), 0.0), "deep_navy", rot_g=s_rot, bevel=0.012, bevel_seg=2)

    # Peeking ivory paper scroll ends (both ends) + recessed dark inner core on visible top-left end
    hk.add_cyl(0.112, 0.112, 0.80, s_center, "ivory", seg=20, rot_g=s_rot, bevel_caps=0.010)
    hk.add_cyl(0.056, 0.056, 0.812, s_center, "cream_shadow", seg=14, rot_g=s_rot, bevel_caps=0.004)
    hk.add_cyl(0.032, 0.032, 0.818, s_center, "deep_navy", seg=12, rot_g=s_rot, bevel_caps=0.002)

    # Periwinkle blueprint accent band near top-left end
    hk.add_cyl(0.144, 0.144, 0.13, _offset_along(s_center, s_dir, 0.21), "periwinkle", seg=22, rot_g=s_rot, bevel_caps=0.008)

    # Plump coral ribbon band + protruding bow loops clearly visible on front-right of scroll
    rib_p = _offset_along(s_center, s_dir, -0.16)
    hk.add_cyl(0.148, 0.148, 0.078, rib_p, "coral", seg=22, rot_g=s_rot, bevel_caps=0.012)
    bow_base = (rib_p[0] + 0.125, rib_p[1] + 0.045, rib_p[2] + 0.105)
    hk.add_sphere((0.068, 0.042, 0.038), (bow_base[0] + 0.025, bow_base[1] + 0.050, bow_base[2]), "coral", seg=12, rings=8, rot_g=(0, 0, -0.45))
    hk.add_sphere((0.068, 0.042, 0.038), (bow_base[0] + 0.045, bow_base[1] - 0.042, bow_base[2]), "coral", seg=12, rings=8, rot_g=(0, 0, 0.45))
    hk.add_sphere((0.038, 0.038, 0.038), bow_base, "coral", seg=10, rings=8)

    # 2. Chubby honey-yellow craft mallet (in front at +Z, handle angled +36 deg to upper-right)
    h_rot = (math.radians(-6), math.radians(6), math.radians(-36))
    h_dir = _godot_dir_from_rot(h_rot)
    h_center = (-0.01, 0.34, 0.14)

    # Warm wood handle with flared pommel base
    handle_profile = [
        (-0.35, 0.054),
        (-0.31, 0.064),
        (-0.27, 0.048),
        (-0.10, 0.042),
        (0.12, 0.045),
        (0.26, 0.050),
    ]
    hk.add_lathe(handle_profile, h_center, "warm_wood", seg=16, rot_g=h_rot)

    # Mallet head centered near top-right of handle, angled slightly so both BrassMetal rings read clearly!
    head_pos = _offset_along(h_center, h_dir, 0.22)
    hk.add_cyl(0.060, 0.055, 0.048, _offset_along(h_center, h_dir, 0.095), "BrassMetal", seg=16, rot_g=h_rot, bevel_caps=0.008)
    hk.add_cyl(0.044, 0.042, 0.058, _offset_along(h_center, h_dir, 0.355), "warm_wood", seg=14, rot_g=h_rot, bevel_caps=0.008)

    head_rot = (math.radians(-14), math.radians(-6), math.radians(54))
    head_dir = _godot_dir_from_rot(head_rot)

    # Chubby barrel-shaped honey mallet head
    barrel_profile = [
        (-0.175, 0.122),
        (-0.140, 0.145),
        (-0.065, 0.156),
        (0.000, 0.158),
        (0.065, 0.156),
        (0.140, 0.145),
        (0.175, 0.122),
    ]
    hk.add_lathe(barrel_profile, head_pos, "honey", seg=22, rot_g=head_rot)

    # Gleaming BrassMetal end rings (slightly proud step so both bands read crisply at 48px) & warm_wood strike faces
    for side in (-1.0, 1.0):
        ring_p = _offset_along(head_pos, head_dir, side * 0.132)
        hk.add_cyl(0.156, 0.150, 0.046, ring_p, "BrassMetal", seg=22, rot_g=head_rot, bevel_caps=0.009)
        face_p = _offset_along(head_pos, head_dir, side * 0.170)
        hk.add_cyl(0.122, 0.112, 0.024, face_p, "warm_wood", seg=20, rot_g=head_rot, bevel_caps=0.006)

    hk.finalize_ui_icon("ui_hammer", OUT_DIR, target_span=0.92)


def build_ui_supper():
    """ui_supper: Tomato-red Dutch oven pot with ivory rim, tilted lid, golden broth & 2 steam puffs."""
    hk.clear_scene()

    # Plump glossy tomato-red Dutch oven body
    pot_profile = [
        (0.000, 0.185),
        (0.022, 0.235),
        (0.075, 0.305),
        (0.175, 0.345),
        (0.285, 0.340),
        (0.365, 0.328),
        (0.395, 0.326),
    ]
    hk.add_lathe(pot_profile, (0, 0.0, 0), "tomato", seg=26)

    # Subtle cream foot ring underneath for crisp grounding
    hk.add_torus(0.19, 0.018, (0, 0.018, 0), "ivory", major_seg=22, minor_seg=8)

    # Thick rounded ivory-lined rim collar
    hk.add_torus(0.326, 0.038, (0, 0.405, 0), "ivory", major_seg=26, minor_seg=12)

    # Twin sculpted side ear handles (tomato red)
    for sx in (-1, 1):
        # Bracket pads + thick loop handle
        hk.add_torus(
            0.078,
            0.028,
            (sx * 0.345, 0.315, 0.0),
            "tomato",
            major_seg=16,
            minor_seg=10,
            rot_g=(0, 0, sx * math.radians(-18)),
            scale_xyz=(1.15, 0.85, 0.95),
        )

    # Rich simmering golden-honey broth visible cleanly inside the rim
    hk.add_cyl(0.308, 0.308, 0.058, (0, 0.388, 0), "honey", seg=24, bevel_caps=0.010)
    # Broth simmer swirl ring
    hk.add_torus(0.14, 0.016, (0.04, 0.415, 0.05), "amber", major_seg=18, minor_seg=8, arc_rad=math.pi * 1.3)

    # Chunky coral carrot slices & bright leaf herb leaves floating on broth (front-right where open)
    carrots = [
        ((0.10, 0.422, 0.12), (0.24, 0.0, -0.18)),
        ((-0.02, 0.420, 0.18), (-0.22, 0.12, 0.15)),
        ((0.18, 0.420, -0.01), (0.14, -0.22, -0.20)),
    ]
    for pos, rot in carrots:
        hk.add_cyl(0.062, 0.062, 0.036, pos, "coral", seg=14, rot_g=rot, bevel_caps=0.009)
        hk.add_cyl(0.025, 0.025, 0.040, pos, "amber", seg=10, rot_g=rot, bevel_caps=0.003)

    # Sculpted 3D green herb leaves
    hk.add_leaf_3d((0.01, 0.425, 0.07), -0.45, 0.28, 0.148, 0.080, 0.018, 0.12, "leaf", seg_len=4)
    hk.add_leaf_3d((0.09, 0.425, 0.02), 0.75, 0.25, 0.132, 0.072, 0.016, 0.10, "leaf", seg_len=4)
    hk.add_leaf_3d((-0.11, 0.422, 0.11), -1.8, 0.22, 0.120, 0.065, 0.015, 0.10, "leaf", seg_len=4)

    # Tilted tomato-red lid resting slightly open (hinged back-left, lifted higher on front-right)
    lid_center = (-0.11, 0.515, -0.09)
    lid_rot = (math.radians(-26), math.radians(12), math.radians(31))
    lid_profile = [
        (0.000, 0.340),
        (0.024, 0.335),
        (0.055, 0.285),
        (0.092, 0.190),
        (0.112, 0.095),
        (0.118, 0.045),
    ]
    hk.add_lathe(lid_profile, lid_center, "tomato", seg=26, rot_g=lid_rot)
    # Lid rim bead
    hk.add_torus(0.332, 0.020, lid_center, "tomato", major_seg=24, minor_seg=8, rot_g=lid_rot)

    # Gleaming BrassMetal top knob on lid
    l_dir = _godot_dir_from_rot(lid_rot)
    knob_base = _offset_along(lid_center, l_dir, 0.125)
    knob_top = _offset_along(lid_center, l_dir, 0.165)
    hk.add_cyl(0.036, 0.030, 0.045, knob_base, "BrassMetal", seg=14, rot_g=lid_rot, bevel_caps=0.006)
    hk.add_sphere((0.068, 0.044, 0.068), knob_top, "BrassMetal", seg=16, rings=10, rot_g=lid_rot)

    # 2 puffy cloud-like ivory 3D steam puffs floating gently clear above the open pot
    puff1 = [
        ((0.22, 0.63, 0.09), 0.072),
        ((0.28, 0.64, 0.08), 0.056),
        ((0.16, 0.65, 0.08), 0.052),
        ((0.22, 0.68, 0.09), 0.058),
    ]
    puff2 = [
        ((0.28, 0.78, 0.05), 0.056),
        ((0.33, 0.79, 0.04), 0.042),
        ((0.23, 0.79, 0.05), 0.042),
        ((0.28, 0.82, 0.05), 0.045),
    ]
    for c, r in puff1 + puff2:
        hk.add_sphere((r, r * 0.90, r * 0.88), c, "ivory", seg=12, rings=8)

    hk.finalize_ui_icon("ui_supper", OUT_DIR, target_span=0.92)


def _add_crescent_pillow(center_g, major_r, arc_deg, max_r, z_squash, n_steps, seg, color_or_mat, rot_g=(0, 0, 0)):
    """Builds a seamless tapering cushioned crescent pillow mesh via bmesh sweep."""
    bm = bmesh.new()
    rings = []
    start_ang = math.radians(180.0 - arc_deg * 0.5)
    end_ang = math.radians(180.0 + arc_deg * 0.5)

    for i in range(n_steps + 1):
        t = i / n_steps
        ang = start_ang + (end_ang - start_ang) * t
        # Smooth plump crescent taper: full belly in middle, rounded pillow tips
        sin_t = math.sin(math.pi * t)
        rad = max(0.012, max_r * (sin_t ** 0.58))
        # Centerline in Godot XY (left-belly C-shape opening to +X)
        cx = major_r * math.cos(ang)
        cz = major_r * math.sin(ang)  # Blender Z = Godot Y

        # Tangent in XY plane
        tx = -math.sin(ang)
        tz = math.cos(ang)
        # Radial outward normal in XY plane
        nx = math.cos(ang)
        nz = math.sin(ang)

        ring = []
        for j in range(seg):
            v = 2.0 * math.pi * j / seg
            cv, sv = math.cos(v), math.sin(v)
            # Elliptical cushion cross-section (thicker in XY, softly squashed in depth)
            px = cx + nx * rad * cv
            py = -rad * z_squash * sv
            pz = cz + nz * rad * cv
            ring.append(bm.verts.new((px, py, pz)))
        rings.append(ring)

    for i in range(n_steps):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(seg):
            nj = (j + 1) % seg
            bm.faces.new((r0[j], r1[j], r1[nj], r0[nj]))

    # Rounded tip domes at both ends
    for tip_idx, flip in ((0, -1), (n_steps, 1)):
        t_ang = start_ang if tip_idx == 0 else end_ang
        cx = major_r * math.cos(t_ang)
        cz = major_r * math.sin(t_ang)
        tx = -math.sin(t_ang) * flip
        tz = math.cos(t_ang) * flip
        tip_v = bm.verts.new((cx + tx * 0.014, 0.0, cz + tz * 0.014))
        ring = rings[tip_idx]
        for j in range(seg):
            nj = (j + 1) % seg
            if flip < 0:
                bm.faces.new((tip_v, ring[nj], ring[j]))
            else:
                bm.faces.new((tip_v, ring[j], ring[nj]))

    return hk._commit_bmesh("HCrescent", bm, center_g, rot_g, color_or_mat, smooth=True)


def build_ui_moon():
    """ui_moon: Puffy cushioned honey crescent moon pillow with ivory piping seam + stars."""
    hk.clear_scene()

    moon_center = (0.04, 0.42, 0.0)
    moon_rot = (math.radians(-6), math.radians(10), math.radians(-10))
    rm = hk.g2b_rot(moon_rot).to_matrix()

    def moon_pt(lx, ly, lz):
        vb = hk.g2b(lx, ly, lz)
        wb = rm @ vb
        return (moon_center[0] + wb.x, moon_center[1] + wb.z, moon_center[2] - wb.y)

    # Seamless plump cushioned honey crescent pillow
    major_r = 0.255
    arc_deg = 246.0
    max_r = 0.152
    _add_crescent_pillow(moon_center, major_r, arc_deg, max_r, z_squash=0.82, n_steps=28, seg=16, color_or_mat="honey", rot_g=moon_rot)

    # Ivory stitched piping seam nestled cleanly along the front-outer bevel (smooth silhouette!)
    start_ang = math.radians(180.0 - arc_deg * 0.5)
    end_ang = math.radians(180.0 + arc_deg * 0.5)
    pipe_pts = []
    pipe_rads = []
    n_pipe = 28
    for i in range(n_pipe + 1):
        t = i / n_pipe
        ang = start_ang + (end_ang - start_ang) * t
        sin_t = math.sin(math.pi * t)
        rad = max(0.012, max_r * (sin_t ** 0.58))
        ox = (major_r + rad * 0.76) * math.cos(ang)
        oy = (major_r + rad * 0.76) * math.sin(ang)
        oz = rad * 0.56
        pipe_pts.append(moon_pt(ox, oy, oz))
        pipe_rads.append(0.013 + 0.005 * sin_t)
    hk.add_tube_path(pipe_pts, pipe_rads, "ivory", seg=10)

    # Cute chubby faceted 5-point BrassMetal + ivory star tucked warmly inside the crescent hollow
    star_pos = moon_pt(0.145, -0.02, 0.03)
    star_rot = (moon_rot[0] + math.radians(-4), moon_rot[1] + math.radians(-8), moon_rot[2] + math.radians(14))
    hk.add_star_3d(star_pos, 0.172, 0.088, 0.115, 5, "BrassMetal", rot_g=star_rot, smooth=False)
    hk.add_star_3d((star_pos[0], star_pos[1], star_pos[2] + 0.014), 0.115, 0.060, 0.110, 5, "ivory", rot_g=star_rot, smooth=False)

    # Tiny periwinkle mini-star accent near upper crescent horn
    mini_pos = moon_pt(0.24, 0.24, 0.05)
    hk.add_star_3d(mini_pos, 0.075, 0.036, 0.058, 5, "periwinkle", rot_g=(0.05, -0.1, -0.35), smooth=False)

    hk.finalize_ui_icon("ui_moon", OUT_DIR, target_span=0.92)


def build_ui_camera():
    """ui_camera: Retro chunky mint film camera with ivory leatherette, navy top plate & ClearLens."""
    hk.clear_scene()

    tilt = (0.0, math.radians(-12), 0.0)
    rm = hk.g2b_rot(tilt).to_matrix()
    center = (0.0, 0.30, 0.0)

    def cam_pt(lx, ly, lz):
        vb = hk.g2b(lx, ly, lz)
        wb = rm @ vb
        return (center[0] + wb.x, center[1] + wb.z, center[2] - wb.y)

    # Rounded mint upper body + sea_teal side accent grip (cleanly above ivory wrap)
    hk.add_box((0.76, 0.44, 0.29), cam_pt(0, 0.02, 0), "mint", rot_g=tilt, bevel=0.062, bevel_seg=3)
    hk.add_box((0.17, 0.20, 0.302), cam_pt(-0.295, 0.11, 0.005), "sea_teal", rot_g=tilt, bevel=0.038, bevel_seg=2)

    # Warm ivory lower leatherette wrap band
    hk.add_box((0.775, 0.23, 0.305), cam_pt(0, -0.095, 0), "ivory", rot_g=tilt, bevel=0.048, bevel_seg=3)
    # Sea-teal trim belt dividing mint and ivory
    hk.add_box((0.780, 0.032, 0.310), cam_pt(0, 0.015, 0), "sea_teal", rot_g=tilt, bevel=0.010, bevel_seg=1)

    # Deep navy top plate + raised prism viewfinder hump
    hk.add_box((0.72, 0.088, 0.265), cam_pt(0, 0.245, 0), "deep_navy", rot_g=tilt, bevel=0.028, bevel_seg=2)
    hk.add_box((0.26, 0.075, 0.230), cam_pt(-0.02, 0.300, -0.005), "deep_navy", rot_g=tilt, bevel=0.024, bevel_seg=2)
    hk.add_box((0.20, 0.024, 0.190), cam_pt(-0.02, 0.336, -0.005), "mint", rot_g=tilt, bevel=0.008, bevel_seg=1)

    # Large protruding stepped BrassMetal & deep_navy lens barrel (front +Z)
    lens_rot = (math.pi * 0.5 + tilt[0], tilt[1], tilt[2])
    # Outer BrassMetal mounting flange
    hk.add_cyl(0.228, 0.222, 0.065, cam_pt(0.03, -0.015, 0.165), "BrassMetal", seg=26, rot_g=lens_rot, bevel_caps=0.012)
    # Stepped deep_navy focus barrel
    hk.add_cyl(0.198, 0.192, 0.105, cam_pt(0.03, -0.015, 0.220), "deep_navy", seg=26, rot_g=lens_rot, bevel_caps=0.012)
    # Mid BrassMetal accent ring
    hk.add_cyl(0.204, 0.204, 0.026, cam_pt(0.03, -0.015, 0.215), "BrassMetal", seg=26, rot_g=lens_rot, bevel_caps=0.006)
    # Front BrassMetal inner bezel (torus ring so center stays open!)
    hk.add_torus(0.156, 0.022, cam_pt(0.03, -0.015, 0.280), "BrassMetal", major_seg=26, minor_seg=10, rot_g=lens_rot)
    # Dark interior optical chamber + aperture ring behind glass
    hk.add_cyl(0.148, 0.148, 0.045, cam_pt(0.03, -0.015, 0.278), "deep_navy", seg=22, rot_g=lens_rot, bevel_caps=0.004)
    # Crisp sky inner reflection ring + tiny white catchlight inside lens
    hk.add_torus(0.114, 0.018, cam_pt(0.03, -0.015, 0.300), "sky", major_seg=22, minor_seg=8, rot_g=lens_rot)
    hk.add_sphere((0.028, 0.018, 0.012), cam_pt(0.075, 0.035, 0.304), "white", seg=10, rings=6, rot_g=tilt)
    # Glossy ClearLens front glass element
    hk.add_sphere((0.142, 0.142, 0.028), cam_pt(0.03, -0.015, 0.312), "ClearLens", seg=22, rings=10, rot_g=tilt)

    # Ivory viewfinder window (front upper-left)
    hk.add_box((0.135, 0.095, 0.045), cam_pt(-0.22, 0.165, 0.148), "deep_navy", rot_g=tilt, bevel=0.014, bevel_seg=2)
    hk.add_box((0.096, 0.064, 0.052), cam_pt(-0.22, 0.165, 0.155), "ivory", rot_g=tilt, bevel=0.010, bevel_seg=1)

    # Small coral indicator jewel on front upper-right
    hk.add_cyl(0.034, 0.034, 0.030, cam_pt(0.27, 0.165, 0.148), "coral", seg=14, rot_g=lens_rot, bevel_caps=0.008)

    # Chunky coral shutter button on top-right + BrassMetal collar & film rewind dial on top-left
    hk.add_cyl(0.068, 0.064, 0.032, cam_pt(0.23, 0.295, 0.02), "BrassMetal", seg=16, rot_g=tilt, bevel_caps=0.006)
    hk.add_cyl(0.052, 0.048, 0.062, cam_pt(0.23, 0.330, 0.02), "coral", seg=16, rot_g=tilt, bevel_caps=0.014)
    hk.add_cyl(0.072, 0.068, 0.064, cam_pt(-0.23, 0.315, 0.0), "BrassMetal", seg=16, rot_g=tilt, bevel_caps=0.010)

    # Twin BrassMetal strap lugs + rings on left/right sides
    for sx in (-1, 1):
        hk.add_cyl(0.030, 0.030, 0.065, cam_pt(sx * 0.39, 0.15, 0.0), "BrassMetal", seg=12, rot_g=(0, tilt[1], math.pi * 0.5), bevel_caps=0.006)
        hk.add_torus(0.042, 0.014, cam_pt(sx * 0.425, 0.15, 0.0), "BrassMetal", major_seg=14, minor_seg=8, rot_g=(0, tilt[1] + math.pi * 0.5, 0))

    hk.finalize_ui_icon("ui_camera", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_hammer()
    build_ui_supper()
    build_ui_moon()
    build_ui_camera()

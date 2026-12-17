"""
T-Group Original Stargrain Valley (星穗镇) Q-Chibi Street Cats Generator.
Creates 3 bespoke, figurine-quality original sitting cats inspired by tactile cozy
diorama proportions (rounded soft silhouettes, 1:1.6 chibi head-body ratio, warm matte
vertex colors + StarBrass collar charms) without referencing any copyrighted meshes:

  1. cat_naitang.glb  (奶糖) - Cream & apricot-ear plush kitten, turquoise collar + brass bell
  2. cat_zhima.glb    (芝麻) - Slate-blue tuxedo cat with white socks, terracotta collar + brass star
  3. cat_xiaoju.glb   (小橘) - Chonky ginger tabby with cream belly, sage scarf + brass wheat medallion

Node hierarchy (exact match for scripts/world/StreetLife.gd):
  - Body (at origin 0,0,0, bottom flush at Y=0 in Godot)
  - Head (origin at neck pivot, rotates smoothly in Y and X)
  - Tail (origin at tail base, swings smoothly around Z)

Outputs:
  - 模型交付/T/cat_naitang.glb
  - 模型交付/T/cat_zhima.glb
  - 模型交付/T/cat_xiaoju.glb
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
COMMON_DIR = os.path.join(PROJECT_ROOT, "模型交付", "common")
OUT_DIR = os.path.join(PROJECT_ROOT, "模型交付", "T")
os.makedirs(OUT_DIR, exist_ok=True)
sys.path.insert(0, COMMON_DIR)

import valley_kit as vk


def lerp_hex(h1, h2, t):
    t = max(0.0, min(1.0, t))
    c1 = vk.hex_to_linear(h1)
    c2 = vk.hex_to_linear(h2)
    return (
        c1[0] + (c2[0] - c1[0]) * t,
        c1[1] + (c2[1] - c1[1]) * t,
        c1[2] + (c2[2] - c1[2]) * t,
        1.0,
    )


def build_uv_sphere(bm, center, rx, ry, rz, u_segs=18, v_segs=12, rot_euler=(0, 0, 0), flatten_bottom_z=None, cheek_puff=0.0):
    """Adds a smooth sculpted ellipsoid/organic blob into bm, returning newly created faces."""
    prev_faces = set(bm.faces)
    rot_m = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    res = bmesh.ops.create_uvsphere(bm, u_segments=u_segs, v_segments=v_segs, radius=1.0)
    verts = res["verts"]
    cx, cy, cz = center
    for v in verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        # Optional cute chibi cheek puff on lower third (z in [-0.6, 0.1])
        if cheek_puff > 0.0:
            puff = cheek_puff * math.exp(-((z + 0.25) / 0.36) ** 2)
            x *= 1.0 + puff
            if y < 0.0:
                y *= 1.0 + puff * 0.45
        p = Vector((x * rx, y * ry, z * rz))
        p = (rot_m @ p) + Vector((cx, cy, cz))
        if flatten_bottom_z is not None and p.z < flatten_bottom_z:
            p.z = flatten_bottom_z + (p.z - flatten_bottom_z) * 0.12
        v.co = p
    new_faces = [f for f in bm.faces if f not in prev_faces]
    for f in new_faces:
        f.smooth = True
    return new_faces, verts


def build_lofted_tube(bm, points, radii, segs=12, cap_start=True, cap_end=True):
    """Builds a smooth tapered curved tube along 3D spline points."""
    prev_faces = set(bm.faces)
    rings = []
    n = len(points)
    for i, pt in enumerate(points):
        p = Vector(pt)
        if i == 0:
            tangent = (Vector(points[1]) - p).normalized()
        elif i == n - 1:
            tangent = (p - Vector(points[i - 1])).normalized()
        else:
            tangent = (Vector(points[i + 1]) - Vector(points[i - 1])).normalized()
        # Parallel transport frame: constant +X reference avoids any flip along a YZ-plane tail curve
        ref = Vector((1, 0, 0)) if abs(tangent.x) < 0.9 else Vector((0, 0, 1))
        side = tangent.cross(ref).normalized()
        binorm = side.cross(tangent).normalized()
        r = radii[i]
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            offset = (side * math.cos(ang) + binorm * math.sin(ang)) * r
            ring.append(bm.verts.new(p + offset))
        rings.append(ring)

    for i in range(n - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))

    if cap_start:
        c0 = bm.verts.new(Vector(points[0]))
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings[0][sn], rings[0][s], c0))
    if cap_end:
        c1 = bm.verts.new(Vector(points[-1]) + (Vector(points[-1]) - Vector(points[-2])).normalized() * radii[-1] * 0.45)
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings[-1][s], rings[-1][sn], c1))

    new_faces = [f for f in bm.faces if f not in prev_faces]
    for f in new_faces:
        f.smooth = True
    return new_faces


def build_sculpted_ear(bm, side, base_pos, height=0.115, width=0.068, depth=0.052, tilt_y=0.34, tilt_x=0.10):
    """Builds a soft rounded triangular cat ear (outer shell) + inner ear recess."""
    # Stacked rounded cross-sections tapering cleanly to a soft rounded tip
    levels = [
        (0.00, 1.00, 1.00, 0.00),
        (0.32, 0.88, 0.86, -0.004),
        (0.65, 0.56, 0.58, -0.006),
        (0.90, 0.24, 0.28, -0.003),
        (1.00, 0.06, 0.08, 0.00),
    ]
    segs = 12
    rot_m = Euler((tilt_x, side * tilt_y, side * -0.18), "XYZ").to_matrix()
    base = Vector(base_pos)

    def make_shell(scale_xy, y_shift, h_scale, y_flatten=1.0):
        prev_f = set(bm.faces)
        rings = []
        for h_t, sx, sy, y_off in levels:
            ring = []
            for s in range(segs):
                ang = 2.0 * math.pi * s / segs
                lx = math.cos(ang) * width * sx * scale_xy
                ly = math.sin(ang) * depth * sy * scale_xy
                if ly < 0:  # front face gently flatter
                    ly *= 0.65 * y_flatten
                ly += y_off + y_shift
                lz = h_t * height * h_scale
                p = base + (rot_m @ Vector((lx, ly, lz)))
                ring.append(bm.verts.new(p))
            rings.append(ring)
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(segs):
                sn = (s + 1) % segs
                bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
        # Cap tip
        tip_v = bm.verts.new(base + (rot_m @ Vector((0, y_shift, height * h_scale * 1.03))))
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings[-1][s], rings[-1][sn], tip_v))
        # Cap base
        bot_v = bm.verts.new(base + (rot_m @ Vector((0, y_shift, -0.01))))
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings[0][sn], rings[0][s], bot_v))
        nf = [f for f in bm.faces if f not in prev_f]
        for f in nf:
            f.smooth = True
        return nf

    outer_faces = make_shell(1.0, 0.0, 1.0, 1.0)
    inner_faces = make_shell(0.62, -depth * 0.42, 0.72, 0.45)
    return outer_faces, inner_faces


def build_collar_torus(bm, center, major_r, minor_r, maj_segs=24, min_segs=10, tilt_x=0.14):
    """Builds a snug plush collar ring around the cat's neck."""
    prev_f = set(bm.faces)
    rot_m = Euler((tilt_x, 0.0, 0.0), "XYZ").to_matrix()
    c = Vector(center)
    rings = []
    for i in range(maj_segs):
        phi = 2.0 * math.pi * i / maj_segs
        radial = Vector((math.cos(phi), math.sin(phi), 0.0))
        ring_center = radial * major_r
        ring = []
        for j in range(min_segs):
            theta = 2.0 * math.pi * j / min_segs
            local = ring_center + radial * (math.cos(theta) * minor_r) + Vector((0, 0, math.sin(theta) * minor_r * 1.15))
            ring.append(bm.verts.new(c + (rot_m @ local)))
        rings.append(ring)
    for i in range(maj_segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % maj_segs]
        for j in range(min_segs):
            jn = (j + 1) % min_segs
            bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
    nf = [f for f in bm.faces if f not in prev_f]
    for f in nf:
        f.smooth = True
    return nf


def build_charm(bm, kind, center):
    """Builds a sculpted StarBrass charm hanging from the front of the collar."""
    cx, cy, cz = center
    if kind == "bell":
        # Classic round brass cat bell + equator groove ring + tiny eyelet
        f1, _ = build_uv_sphere(bm, (cx, cy, cz), 0.029, 0.029, 0.028, u_segs=14, v_segs=10)
        f2 = build_collar_torus(bm, (cx, cy, cz - 0.002), 0.028, 0.0045, maj_segs=14, min_segs=6, tilt_x=0.0)
        f3 = build_collar_torus(bm, (cx, cy, cz + 0.029), 0.008, 0.003, maj_segs=10, min_segs=6, tilt_x=math.pi * 0.5)
        return f1 + f2 + f3
    elif kind == "star":
        # 5-point plump star medallion
        prev_f = set(bm.faces)
        n_pts = 10
        r_out, r_in, thick = 0.036, 0.017, 0.011
        front_c = bm.verts.new((cx, cy - thick, cz))
        back_c = bm.verts.new((cx, cy + thick, cz))
        ring_f, ring_b = [], []
        for i in range(n_pts):
            ang = math.pi * 0.5 + 2.0 * math.pi * i / n_pts
            r = r_out if i % 2 == 0 else r_in
            px = cx + math.cos(ang) * r
            pz = cz + math.sin(ang) * r
            ring_f.append(bm.verts.new((px, cy - thick * 0.45, pz)))
            ring_b.append(bm.verts.new((px, cy + thick * 0.45, pz)))
        for i in range(n_pts):
            ni = (i + 1) % n_pts
            bm.faces.new((front_c, ring_f[i], ring_f[ni]))
            bm.faces.new((back_c, ring_b[ni], ring_b[i]))
            bm.faces.new((ring_f[i], ring_b[i], ring_b[ni], ring_f[ni]))
        nf = [f for f in bm.faces if f not in prev_f]
        for f in nf:
            f.smooth = True
        f_ring = build_collar_torus(bm, (cx, cy, cz + 0.034), 0.008, 0.003, maj_segs=10, min_segs=6, tilt_x=math.pi * 0.5)
        return nf + f_ring
    else:
        # Rounded wheat-medallion pendant (Stargrain Valley emblem)
        f1, _ = build_uv_sphere(bm, (cx, cy, cz), 0.030, 0.010, 0.034, u_segs=14, v_segs=10)
        f2, _ = build_uv_sphere(bm, (cx, cy - 0.009, cz + 0.008), 0.008, 0.005, 0.014, u_segs=8, v_segs=6, rot_euler=(0, 0.35, 0))
        f3, _ = build_uv_sphere(bm, (cx, cy - 0.009, cz - 0.006), 0.008, 0.005, 0.014, u_segs=8, v_segs=6, rot_euler=(0, -0.35, 0))
        f4 = build_collar_torus(bm, (cx, cy, cz + 0.034), 0.008, 0.003, maj_segs=10, min_segs=6, tilt_x=math.pi * 0.5)
        return f1 + f2 + f3 + f4


def finalize_mesh_object(name, bm, face_colors, pivot_world=(0, 0, 0), brass_faces=None):
    """Creates a clean Blender Mesh Object with Pigment (COLOR_0) + optional StarBrass material."""
    brass_set = set(brass_faces or [])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    # Shift all vertices into local space relative to pivot_world so node origin sits at pivot_world
    px, py, pz = pivot_world
    if abs(px) > 1e-6 or abs(py) > 1e-6 or abs(pz) > 1e-6:
        for v in bm.verts:
            v.co -= Vector((px, py, pz))

    # Material slot assignment: 0 = Pigment, 1 = StarBrass (if used)
    has_brass = len(brass_set) > 0
    for f in bm.faces:
        f.material_index = 1 if f in brass_set else 0

    uv_layer = bm.loops.layers.uv.verify()
    color_layer = bm.loops.layers.color.new("Color")

    # Compute local z bounds for gentle vertical AO gradient on Pigment faces
    zs = [v.co.z for v in bm.verts]
    zmin, zmax = min(zs), max(zs)
    zspan = max(1e-4, zmax - zmin)

    for f in bm.faces:
        col_fn = face_colors.get(f)
        for loop in f.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.z * 0.5 + 0.5)
            if f in brass_set:
                loop[color_layer] = (1.0, 1.0, 1.0, 1.0)
            else:
                # Pass world-space point back to color function for seamless patterns
                wco = co + Vector((px, py, pz))
                rgba = col_fn(wco) if callable(col_fn) else col_fn
                # Subtle soft top-to-bottom shading for toy figurine depth
                t = (co.z - zmin) / zspan
                shade = 0.87 + 0.17 * t
                loop[color_layer] = (
                    min(1.0, rgba[0] * shade),
                    min(1.0, rgba[1] * shade),
                    min(1.0, rgba[2] * shade),
                    1.0,
                )

    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    mesh.materials.append(vk.get_material("Pigment"))
    if has_brass:
        mesh.materials.append(vk.get_material("StarBrass"))

    obj = bpy.data.objects.new(name, mesh)
    obj.location = Vector((px, py, pz))
    bpy.context.collection.objects.link(obj)
    return obj


def build_cat(spec):
    vk.clear_scene()
    fur = spec["fur"]
    fur_accent = spec["fur_accent"]
    belly = spec["belly"]
    paw_col = spec["paw"]
    ear_inner = spec["ear_inner"]
    eye_col = spec["eye"]
    nose_col = spec["nose"]
    cheek_col = spec["cheek"]
    collar_col = spec["collar"]
    tail_tip = spec["tail_tip"]
    charm_kind = spec["charm"]
    chonk = spec.get("chonk", 1.0)
    tabby = spec.get("tabby", False)
    tuxedo = spec.get("tuxedo", False)

    # Color evaluators
    def body_fur_color(wco):
        # Soft belly/chest patch on front (-Y)
        if wco.y < -0.06 and abs(wco.x) < 0.085 * chonk and 0.05 < wco.z < 0.29:
            blend = max(0.0, min(1.0, (-wco.y - 0.06) / 0.06))
            if tuxedo:
                return vk.hex_to_linear(belly) if (-wco.y > 0.095 and abs(wco.x) < 0.07) else vk.hex_to_linear(fur)
            return lerp_hex(fur, belly, blend * 0.92)
        if tabby:
            # Warm subtle horizontal tabby stripes along the back
            stripe = 0.5 + 0.5 * math.sin(wco.z * 48.0 + abs(wco.x) * 8.0)
            if stripe > 0.72 and wco.y > -0.04:
                return lerp_hex(fur, fur_accent, 0.70)
        return vk.hex_to_linear(fur)

    def head_fur_color(wco):
        if tabby:
            # Cute forehead tabby crown marks (upper front + top of head)
            if wco.z > 0.44 and wco.y < -0.02 and abs(wco.x) < 0.09:
                stripe = 0.5 + 0.5 * math.cos(wco.x * 75.0)
                if stripe > 0.65:
                    return lerp_hex(fur, fur_accent, 0.75)
        elif spec.get("apricot_cap"):
            # Naitang soft cream-caramel patch over right forehead/crown
            if wco.z > 0.45 and wco.x > -0.02:
                t = max(0.0, min(1.0, (wco.z - 0.45) / 0.06))
                return lerp_hex(fur, fur_accent, t * 0.55)
        return vk.hex_to_linear(fur)

    def tail_fur_color(wco):
        # Tail rises from z~0.12 to z~0.44
        if wco.z > 0.34:
            return vk.hex_to_linear(tail_tip)
        if tabby:
            ring = 0.5 + 0.5 * math.sin(wco.z * 58.0)
            if ring > 0.68:
                return lerp_hex(fur, fur_accent, 0.78)
        return vk.hex_to_linear(fur)

    # =========================================================================
    # 1. BODY (origin at 0,0,0 -> ground sits cleanly on Z=0)
    # =========================================================================
    bm_body = bmesh.new()
    fc_body = {}
    brass_body = []

    # Pear-shaped sitting torso (slightly wider bottom, cozy rounded posture)
    f_torso, _ = build_uv_sphere(
        bm_body, (0.0, 0.015, 0.165), 0.145 * chonk, 0.165 * chonk, 0.168,
        u_segs=20, v_segs=14, rot_euler=(0.14, 0, 0), flatten_bottom_z=0.0, cheek_puff=0.14
    )
    for f in f_torso:
        fc_body[f] = body_fur_color

    # Soft chest fluff tuft at front
    f_chest, _ = build_uv_sphere(
        bm_body, (0.0, -0.115 * chonk, 0.215), 0.068 * chonk, 0.055, 0.072,
        u_segs=12, v_segs=8
    )
    for f in f_chest:
        fc_body[f] = vk.hex_to_linear(belly)

    # Seated side haunches (left & right)
    for side in (-1, 1):
        f_hip, _ = build_uv_sphere(
            bm_body, (side * 0.112 * chonk, 0.045, 0.092), 0.075 * chonk, 0.105, 0.095,
            u_segs=14, v_segs=10, rot_euler=(0.10, 0, side * -0.18), flatten_bottom_z=0.0
        )
        for f in f_hip:
            fc_body[f] = body_fur_color

        # Rear tucked paw pad
        f_rpaw, _ = build_uv_sphere(
            bm_body, (side * 0.118 * chonk, -0.055, 0.032), 0.042, 0.060, 0.033,
            u_segs=10, v_segs=8, flatten_bottom_z=0.0
        )
        for f in f_rpaw:
            fc_body[f] = vk.hex_to_linear(paw_col)

        # Front seated leg column + chubby paw
        f_fleg, _ = build_uv_sphere(
            bm_body, (side * 0.062 * chonk, -0.105 * chonk, 0.105), 0.042, 0.046, 0.095,
            u_segs=12, v_segs=8, rot_euler=(-0.10, 0, 0), flatten_bottom_z=0.0
        )
        for f in f_fleg:
            fc_body[f] = lambda wco, sc=fur, pc=paw_col: vk.hex_to_linear(pc) if wco.z < 0.065 else vk.hex_to_linear(sc)

        f_fpaw, _ = build_uv_sphere(
            bm_body, (side * 0.064 * chonk, -0.132 * chonk, 0.030), 0.044, 0.056, 0.032,
            u_segs=12, v_segs=8, flatten_bottom_z=0.0
        )
        for f in f_fpaw:
            fc_body[f] = vk.hex_to_linear(paw_col)

    # Cozy collar torus + front StarBrass charm
    f_collar = build_collar_torus(bm_body, (0.0, -0.032, 0.292), 0.112 * chonk, 0.022, maj_segs=24, min_segs=10, tilt_x=0.20)
    for f in f_collar:
        fc_body[f] = vk.hex_to_linear(collar_col)

    # Small side bow / scarf knot on collar
    for side in (-1, 1):
        f_knot, _ = build_uv_sphere(
            bm_body, (side * 0.028, -0.145 * chonk, 0.275), 0.026, 0.015, 0.018,
            u_segs=8, v_segs=6, rot_euler=(0, side * 0.35, 0)
        )
        for f in f_knot:
            fc_body[f] = vk.hex_to_linear(collar_col)

    f_charm = build_charm(bm_body, charm_kind, (0.0, -0.168 * chonk, 0.242))
    brass_body.extend(f_charm)

    body_obj = finalize_mesh_object("Body", bm_body, fc_body, pivot_world=(0.0, 0.0, 0.0), brass_faces=brass_body)

    # =========================================================================
    # 2. HEAD (origin at neck pivot so StreetLife.gd rotates Head smoothly!)
    # =========================================================================
    neck_pivot = (0.0, -0.048, 0.315)
    bm_head = bmesh.new()
    fc_head = {}

    # Plush chibi head with adorable full lower cheeks (Animal Crossing / vinyl toy ratio)
    head_center = (0.0, -0.062, 0.422)
    f_skull, _ = build_uv_sphere(
        bm_head, head_center, 0.168 * (0.96 + 0.06 * chonk), 0.148, 0.142,
        u_segs=22, v_segs=16, cheek_puff=0.14
    )
    for f in f_skull:
        fc_head[f] = head_fur_color

    # Sculpted rounded cat ears + pink recessed inner shells
    for side in (-1, 1):
        ear_base = (side * 0.106, -0.056, 0.518)
        f_eout, f_ein = build_sculpted_ear(bm_head, side, ear_base, height=0.112, width=0.062, depth=0.046, tilt_y=0.36, tilt_x=0.12)
        for f in f_eout:
            if spec.get("apricot_cap"):
                fc_head[f] = lambda wco: lerp_hex(fur, fur_accent, max(0.0, min(1.0, (wco.z - 0.54) / 0.07)))
            else:
                fc_head[f] = vk.hex_to_linear(fur)
        for f in f_ein:
            fc_head[f] = vk.hex_to_linear(ear_inner)

    # Sculpted puffy ":3" muzzle cushions
    for side in (-1, 1):
        f_muz, _ = build_uv_sphere(
            bm_head, (side * 0.032, -0.196, 0.382), 0.042, 0.034, 0.030,
            u_segs=12, v_segs=8
        )
        for f in f_muz:
            fc_head[f] = vk.hex_to_linear(belly)

    # Tiny chin puff
    f_chin, _ = build_uv_sphere(bm_head, (0.0, -0.188, 0.362), 0.032, 0.024, 0.020, u_segs=10, v_segs=6)
    for f in f_chin:
        fc_head[f] = vk.hex_to_linear(belly)

    # Cute pink triangular-oval nose
    f_nose, _ = build_uv_sphere(bm_head, (0.0, -0.222, 0.402), 0.020, 0.015, 0.014, u_segs=10, v_segs=8)
    for f in f_nose:
        fc_head[f] = vk.hex_to_linear(nose_col)

    # Big expressive cartoon eyes + bright catchlight sparkles + soft rosy cheeks
    for side in (-1, 1):
        # Eye iris/ball
        f_eye, _ = build_uv_sphere(
            bm_head, (side * 0.068, -0.194, 0.432), 0.025, 0.017, 0.030,
            u_segs=12, v_segs=10, rot_euler=(0.0, 0.0, side * -0.18)
        )
        for f in f_eye:
            fc_head[f] = vk.hex_to_linear(eye_col)

        # Dark pupil center (for colored eyes)
        if eye_col != "2A1F2D":
            f_pup, _ = build_uv_sphere(
                bm_head, (side * 0.069, -0.206, 0.432), 0.015, 0.010, 0.020,
                u_segs=10, v_segs=8, rot_euler=(0.0, 0.0, side * -0.18)
            )
            for f in f_pup:
                fc_head[f] = vk.hex_to_linear("241B29")

        # Cute white eye highlight dot (upper-outer)
        f_hl, _ = build_uv_sphere(
            bm_head, (side * 0.075, -0.212, 0.443), 0.008, 0.006, 0.009,
            u_segs=8, v_segs=6
        )
        for f in f_hl:
            fc_head[f] = vk.hex_to_linear("FFFFFF")

        # Rosy cheek blush oval
        f_chk, _ = build_uv_sphere(
            bm_head, (side * 0.112, -0.175, 0.394), 0.028, 0.012, 0.016,
            u_segs=10, v_segs=6, rot_euler=(0, 0, side * -0.45)
        )
        for f in f_chk:
            fc_head[f] = vk.hex_to_linear(cheek_col)

    head_obj = finalize_mesh_object("Head", bm_head, fc_head, pivot_world=neck_pivot)

    # =========================================================================
    # 3. TAIL (origin at tail base so StreetLife.gd swings Tail around Z!)
    # =========================================================================
    tail_pivot = (0.042, 0.150, 0.115)
    bm_tail = bmesh.new()
    fc_tail = {}
    # Graceful upright curled S-curve tail with smooth rounded plush tip
    tail_pts = [
        (0.036, 0.145, 0.115),
        (0.042, 0.176, 0.152),
        (0.044, 0.204, 0.205),
        (0.042, 0.218, 0.268),
        (0.035, 0.216, 0.332),
        (0.026, 0.200, 0.388),
        (0.020, 0.175, 0.422),
    ]
    tail_rads = [0.030, 0.033, 0.035, 0.036, 0.036, 0.033, 0.026]
    f_tail = build_lofted_tube(bm_tail, tail_pts, tail_rads, segs=14, cap_start=True, cap_end=False)
    f_tip, _ = build_uv_sphere(bm_tail, tail_pts[-1], 0.028, 0.028, 0.028, u_segs=14, v_segs=10)
    for f in f_tail + f_tip:
        fc_tail[f] = tail_fur_color

    tail_obj = finalize_mesh_object("Tail", bm_tail, fc_tail, pivot_world=tail_pivot)

    # =========================================================================
    # EXPORT SELF-CONTAINED GLB
    # =========================================================================
    out_path = os.path.join(OUT_DIR, spec["file"])
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,  # preserve Head & Tail local pivot origins!
        export_animations=False,
        export_materials="EXPORT",
    )

    # Measure total world bounds & tris
    xs, ys, zs = [], [], []
    tris = 0
    for o in (body_obj, head_obj, tail_obj):
        tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
        mw = o.matrix_world
        for v in o.data.vertices:
            w = mw @ v.co
            xs.append(w.x)
            ys.append(w.y)
            zs.append(w.z)
    print(
        f"[Built T-Cat] {spec['file']:20s} ({spec['cn']}) tris={tris:4d} "
        f"godot_XYZ=({max(xs)-min(xs):.3f}, {max(zs)-min(zs):.3f}, {max(ys)-min(ys):.3f})m "
        f"minY={min(zs):+.4f}"
    )


CAT_SPECS = [
    {
        "file": "cat_naitang.glb",
        "cn": "奶糖",
        "fur": "FFF2DE",
        "fur_accent": "E8A66B",
        "belly": "FFFBF2",
        "paw": "FFFBF2",
        "ear_inner": "F4B2AC",
        "eye": "2A1F2D",
        "nose": "E08280",
        "cheek": "F4A6A0",
        "collar": "25C7BB",  # Stargrain turquoise ribbon
        "tail_tip": "E8A66B",
        "charm": "bell",
        "chonk": 1.00,
        "apricot_cap": True,
    },
    {
        "file": "cat_zhima.glb",
        "cn": "芝麻",
        "fur": "535E73",
        "fur_accent": "3E4758",
        "belly": "FAF3E4",
        "paw": "FAF3E4",
        "ear_inner": "DBA0A6",
        "eye": "E8AF45",  # warm amber-gold eyes
        "nose": "D98A8D",
        "cheek": "D99499",
        "collar": "C44D36",  # terracotta collar
        "tail_tip": "FAF3E4",
        "charm": "star",
        "chonk": 0.96,
        "tuxedo": True,
    },
    {
        "file": "cat_xiaoju.glb",
        "cn": "小橘",
        "fur": "EC934B",
        "fur_accent": "BF6228",
        "belly": "FFF1D4",
        "paw": "FFF1D4",
        "ear_inner": "F2B2A2",
        "eye": "4A7D50",  # warm sage-green eyes
        "nose": "DC7E72",
        "cheek": "F29B8A",
        "collar": "5C9654",  # sage scarf collar
        "tail_tip": "FFF1D4",
        "charm": "wheat",
        "chonk": 1.10,
        "tabby": True,
    },
]


def main():
    print("=== Building T-Group Original Street Cats ===")
    for spec in CAT_SPECS:
        build_cat(spec)
    print("=== Done T-Group Street Cats ===")


if __name__ == "__main__":
    main()

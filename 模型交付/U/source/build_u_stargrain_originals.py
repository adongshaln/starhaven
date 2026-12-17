"""
U-Group Original Stargrain Valley (星穗镇) Signature Cozy Diorama Models Generator.
Creates 11 bespoke original Blender models inspired by tactile toy-like miniature
proportions (soft bevels, rounded profiles, layered silhouettes, Stargrain Valley
signature wheat/star/brass/turquoise motifs) — 100% original geometry & vertex colors:

  1.  sh_mailbox_post.glb       - Turquoise & honey-wood village mailbox + movable Flag child node
  2.  sh_reading_swing_v2.glb   - Drop-in upgrade for hanging reading_swing.glb (top pivot Y=0)
  3.  sh_photo_stand_v2.glb     - Drop-in upgrade for photo_stand.glb (roofed wooden photo easel)
  4.  sh_stargrain_bed.glb      - Signature Stargrain oak & wheat-crest cozy bed (FurnitureCatalog bed)
  5.  sh_stargrain_desk.glb     - Signature Stargrain study desk w/ brass Lantern lamp (FurnitureCatalog desk)
  6.  sh_harvest_arch.glb       - Harvest Festival wheat-garland arch w/ 5 Lantern globes
  7.  sh_planter_spring.glb     - Spring sakura & daisy copper-banded planter
  8.  sh_planter_summer.glb     - Summer sunflower & hydrangea copper-banded planter
  9.  sh_planter_autumn.glb     - Autumn mini-pumpkins & wheat copper-banded planter
  10. sh_planter_winter.glb     - Winter snow-pine, holly berries & mini Lantern planter
  11. sh_club_bulletin_lamp.glb - Curved wrought-iron street lamp w/ Lantern & hanging flower basket

Outputs:
  模型交付/U/*.glb
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

PROJECT_ROOT = "/Users/mac/Documents/all project/模拟"
COMMON_DIR = os.path.join(PROJECT_ROOT, "模型交付", "common")
OUT_DIR = os.path.join(PROJECT_ROOT, "模型交付", "U")
os.makedirs(OUT_DIR, exist_ok=True)
sys.path.insert(0, COMMON_DIR)

import valley_kit as vk


class DioramaBuilder:
    """Clean bmesh builder outputting Pigment (COLOR_0) + engine-named materials (StarBrass, Lantern, TownGlass, etc.)."""

    def __init__(self, name="Mesh"):
        self.name = name
        self.bm = bmesh.new()
        self.face_colors = {}   # face -> (r,g,b,a) linear
        self.face_mats = {}     # face -> mat_name (default "Pigment")

    def _tag(self, faces, color_or_mat, shade_bias=1.0):
        special = {"StarBrass", "AgedCopper", "WroughtIron", "TownGlass", "Lantern", "WetLoam"}
        if color_or_mat in special:
            for f in faces:
                self.face_mats[f] = color_or_mat
                self.face_colors[f] = (1.0, 1.0, 1.0, 1.0)
        else:
            hex_c = vk.PALETTE.get(color_or_mat, color_or_mat)
            c = vk.hex_to_linear(hex_c)
            c = (min(1.0, c[0] * shade_bias), min(1.0, c[1] * shade_bias), min(1.0, c[2] * shade_bias), 1.0)
            for f in faces:
                self.face_mats[f] = "Pigment"
                self.face_colors[f] = c

    def add_box(self, center, size, color_or_mat, rot=(0, 0, 0), bevel=0.012, segs=2, smooth=True):
        """center & size in Godot coords (gx, gy, gz) and (w, h, d)."""
        bc = vk.g2b(*center)
        bw, bd, bh = vk.g2b_size(*size)
        prev = set(self.bm.faces)
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        for v in verts:
            v.co.x *= bw
            v.co.y *= bd
            v.co.z *= bh
        if bevel > 0.0:
            max_b = min(bw, bd, bh) * 0.38
            b_amt = min(bevel, max_b)
            edges = list({e for v in verts for e in v.link_edges})
            bmesh.ops.bevel(self.bm, geom=edges, offset=b_amt, segments=segs, affect="EDGES", clamp_overlap=True)
        rot_m = vk.g2b_rot(rot).to_matrix().to_4x4()
        new_faces = [f for f in self.bm.faces if f not in prev]
        moved = {v for f in new_faces for v in f.verts}
        for v in moved:
            v.co = (rot_m @ v.co) + bc
        for f in new_faces:
            f.smooth = smooth
        self._tag(new_faces, color_or_mat)
        return new_faces

    def add_cyl(self, center, r_bot, r_top, height, color_or_mat, segs=14, rot=(0, 0, 0), smooth=True):
        """Vertical cylinder in Godot coords centered at center (gx, gy, gz)."""
        bc = vk.g2b(*center)
        prev = set(self.bm.faces)
        bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=segs,
            radius1=r_bot, radius2=r_top, depth=height
        )
        new_faces = [f for f in self.bm.faces if f not in prev]
        rot_m = vk.g2b_rot(rot).to_matrix().to_4x4()
        moved = {v for f in new_faces for v in f.verts}
        for v in moved:
            v.co = (rot_m @ v.co) + bc
        for f in new_faces:
            f.smooth = smooth
        self._tag(new_faces, color_or_mat)
        return new_faces

    def add_sphere(self, center, radii, color_or_mat, u=14, v=10, rot=(0, 0, 0), smooth=True):
        """Ellipsoid in Godot coords: radii = (rx_g, ry_g, rz_g)."""
        bc = vk.g2b(*center)
        rx, ry_b, rz_b = radii[0], radii[2], radii[1]
        prev = set(self.bm.faces)
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=u, v_segments=v, radius=1.0)
        new_faces = [f for f in self.bm.faces if f not in prev]
        rot_m = vk.g2b_rot(rot).to_matrix().to_4x4()
        for vert in res["verts"]:
            p = Vector((vert.co.x * rx, vert.co.y * ry_b, vert.co.z * rz_b))
            vert.co = (rot_m @ p) + bc
        for f in new_faces:
            f.smooth = smooth
        self._tag(new_faces, color_or_mat)
        return new_faces

    def add_tube(self, godot_points, radii, color_or_mat, segs=12, cap=True):
        """Smooth curved tube along Godot 3D spline points."""
        pts = [vk.g2b(*p) for p in godot_points]
        prev = set(self.bm.faces)
        rings = []
        n = len(pts)
        for i, p in enumerate(pts):
            if i == 0:
                t = (pts[1] - p).normalized()
            elif i == n - 1:
                t = (p - pts[i - 1]).normalized()
            else:
                t = (pts[i + 1] - pts[i - 1]).normalized()
            ref = Vector((0, 1, 0)) if abs(t.y) < 0.88 else Vector((1, 0, 0))
            side = t.cross(ref).normalized()
            bi = side.cross(t).normalized()
            r = radii[i] if isinstance(radii, (list, tuple)) else radii
            ring = [
                self.bm.verts.new(p + (side * math.cos(2 * math.pi * s / segs) + bi * math.sin(2 * math.pi * s / segs)) * r)
                for s in range(segs)
            ]
            rings.append(ring)
        for i in range(n - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(segs):
                sn = (s + 1) % segs
                self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
        if cap:
            c0 = self.bm.verts.new(pts[0])
            c1 = self.bm.verts.new(pts[-1])
            for s in range(segs):
                sn = (s + 1) % segs
                self.bm.faces.new((rings[0][sn], rings[0][s], c0))
                self.bm.faces.new((rings[-1][s], rings[-1][sn], c1))
        new_faces = [f for f in self.bm.faces if f not in prev]
        for f in new_faces:
            f.smooth = True
        self._tag(new_faces, color_or_mat)
        return new_faces

    def add_star(self, center, r_out, r_in, thick, color_or_mat, rot=(0, 0, 0)):
        """5-point plump star emblem facing Godot +Z (Blender -Y)."""
        bc = vk.g2b(*center)
        rot_m = vk.g2b_rot(rot).to_matrix().to_4x4()
        prev = set(self.bm.faces)
        n_pts = 10
        fc = self.bm.verts.new(bc + rot_m @ Vector((0, -thick, 0)))
        bk = self.bm.verts.new(bc + rot_m @ Vector((0, thick, 0)))
        rf, rb = [], []
        for i in range(n_pts):
            ang = math.pi * 0.5 + 2.0 * math.pi * i / n_pts
            r = r_out if i % 2 == 0 else r_in
            px, pz = math.cos(ang) * r, math.sin(ang) * r
            rf.append(self.bm.verts.new(bc + rot_m @ Vector((px, -thick * 0.45, pz))))
            rb.append(self.bm.verts.new(bc + rot_m @ Vector((px, thick * 0.45, pz))))
        for i in range(n_pts):
            ni = (i + 1) % n_pts
            self.bm.faces.new((fc, rf[i], rf[ni]))
            self.bm.faces.new((bk, rb[ni], rb[i]))
            self.bm.faces.new((rf[i], rb[i], rb[ni], rf[ni]))
        new_faces = [f for f in self.bm.faces if f not in prev]
        for f in new_faces:
            f.smooth = True
        self._tag(new_faces, color_or_mat)
        return new_faces

    def add_flower(self, center, petal_col, center_col="wheat_gold", scale=1.0, rot=(0, 0, 0)):
        """Cute 5-petal 3D blossom."""
        gx, gy, gz = center
        self.add_sphere((gx, gy, gz), (0.024 * scale, 0.018 * scale, 0.024 * scale), center_col, u=8, v=6, rot=rot)
        rot_m = vk.g2b_rot(rot).to_matrix()
        bc = vk.g2b(*center)
        for i in range(5):
            ang = 2 * math.pi * i / 5.0
            local = Vector((math.cos(ang) * 0.036 * scale, math.sin(ang) * 0.036 * scale, 0.0))
            w = bc + rot_m @ local
            g_pos = (w.x, w.z, -w.y)
            self.add_sphere(g_pos, (0.025 * scale, 0.014 * scale, 0.025 * scale), petal_col, u=8, v=6, rot=rot)

    def add_pumpkin(self, center, r_xy, r_h, body_col="pumpkin_orange"):
        """Ribbed 3D autumn pumpkin with twisted green stem."""
        gx, gy, gz = center
        for i in range(7):
            ang = 2 * math.pi * i / 7.0
            ox = math.cos(ang) * r_xy * 0.24
            oz = math.sin(ang) * r_xy * 0.24
            self.add_sphere((gx + ox, gy, gz + oz), (r_xy * 0.78, r_h, r_xy * 0.78), body_col, u=10, v=8)
        self.add_tube(
            [(gx, gy + r_h * 0.80, gz), (gx + r_xy * 0.08, gy + r_h * 1.18, gz + r_xy * 0.05), (gx + r_xy * 0.22, gy + r_h * 1.32, gz + r_xy * 0.12)],
            [r_xy * 0.14, r_xy * 0.10, r_xy * 0.07],
            "pine", segs=8,
        )

    def add_wheat_stalk(self, base, height=0.32, lean_x=0.04, lean_z=0.02):
        gx, gy, gz = base
        pts = [
            (gx, gy, gz),
            (gx + lean_x * 0.4, gy + height * 0.45, gz + lean_z * 0.4),
            (gx + lean_x, gy + height * 0.82, gz + lean_z),
            (gx + lean_x * 1.4, gy + height, gz + lean_z * 1.4),
        ]
        self.add_tube(pts, [0.008, 0.007, 0.006, 0.005], "wheat_warm", segs=6)
        # Golden grain head clusters
        for k in range(4):
            t = 0.65 + 0.10 * k
            px = gx + lean_x * (t * 1.25)
            py = gy + height * t
            pz = gz + lean_z * (t * 1.25)
            side = 1 if k % 2 == 0 else -1
            self.add_sphere((px + side * 0.015, py, pz), (0.014, 0.028, 0.014), "wheat_gold", u=8, v=6, rot=(0, 0, side * 0.35))

    def build_object(self, pivot_godot=(0, 0, 0)):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        pb = vk.g2b(*pivot_godot)
        if pb.length > 1e-6:
            for v in self.bm.verts:
                v.co -= pb

        # Assign unique materials in stable order
        mat_names = []
        mat_idx = {}
        for f in self.bm.faces:
            mn = self.face_mats.get(f, "Pigment")
            if mn not in mat_idx:
                mat_idx[mn] = len(mat_names)
                mat_names.append(mn)
            f.material_index = mat_idx[mn]

        uv_layer = self.bm.loops.layers.uv.verify()
        col_layer = self.bm.loops.layers.color.new("Color")

        zs = [v.co.z for v in self.bm.verts] or [0.0]
        zmin, zmax = min(zs), max(zs)
        zspan = max(1e-4, zmax - zmin)

        for f in self.bm.faces:
            c = self.face_colors.get(f, (1.0, 1.0, 1.0, 1.0))
            is_pig = (self.face_mats.get(f, "Pigment") == "Pigment")
            for loop in f.loops:
                co = loop.vert.co
                loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.z * 0.5 + 0.5)
                if is_pig:
                    t = (co.z - zmin) / zspan
                    shade = 0.85 + 0.19 * t
                    loop[col_layer] = (min(1.0, c[0] * shade), min(1.0, c[1] * shade), min(1.0, c[2] * shade), 1.0)
                else:
                    loop[col_layer] = (1.0, 1.0, 1.0, 1.0)

        mesh = bpy.data.meshes.new(self.name + "_Mesh")
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mn in mat_names:
            mesh.materials.append(vk.get_material(mn))

        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = pb
        bpy.context.collection.objects.link(obj)
        return obj


def export_u_glb(filename, objs, preserve_pivots=False):
    out_path = os.path.join(OUT_DIR, filename)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=not preserve_pivots,
        export_animations=False,
        export_materials="EXPORT",
    )
    xs, ys, zs = [], [], []
    tris = 0
    mats = set()
    for o in objs:
        tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
        for m in o.data.materials:
            mats.add(m.name)
        mw = o.matrix_world
        for v in o.data.vertices:
            w = mw @ v.co
            xs.append(w.x); ys.append(w.y); zs.append(w.z)
    print(
        f"[Built U] {filename:26s} tris={tris:5d} "
        f"godot_XYZ=({max(xs)-min(xs):.3f}, {max(zs)-min(zs):.3f}, {max(ys)-min(ys):.3f})m "
        f"minY={min(zs):+.4f} mats={','.join(sorted(mats))}"
    )


# =============================================================================
# 1. sh_mailbox_post.glb (with independent movable Flag child node!)
# =============================================================================
def build_mailbox_post():
    vk.clear_scene()
    b = DioramaBuilder("MailboxBody")
    # Stepped warm stone plinth
    b.add_box((0, 0.055, 0), (0.42, 0.11, 0.38), "stone", bevel=0.025)
    b.add_box((0, 0.135, 0), (0.30, 0.06, 0.28), "stone_mid", bevel=0.018)
    # Chunky honey-wood post + angled support bracket
    b.add_box((0, 0.54, 0), (0.12, 0.78, 0.12), "honey_wood", bevel=0.016)
    b.add_box((0, 0.89, 0.02), (0.30, 0.06, 0.44), "oak", bevel=0.012)
    b.add_box((0, 0.78, 0.13), (0.07, 0.22, 0.07), "oak", rot=(0.68, 0, 0), bevel=0.01)
    # Rounded turquoise arch mailbox body (box base + half-cyl vault)
    b.add_box((0, 1.03, 0.02), (0.34, 0.22, 0.46), "turquoise", bevel=0.016)
    b.add_cyl((0, 1.13, 0.02), 0.17, 0.17, 0.46, "turquoise", segs=18, rot=(math.pi * 0.5, 0, 0))
    # Copper trim rims front & back
    b.add_cyl((0, 1.13, 0.245), 0.176, 0.176, 0.028, "AgedCopper", segs=18, rot=(math.pi * 0.5, 0, 0))
    b.add_cyl((0, 1.13, -0.205), 0.176, 0.176, 0.028, "AgedCopper", segs=18, rot=(math.pi * 0.5, 0, 0))
    # Cream front hinged flap + brass handle + Stargrain star emblem
    b.add_box((0, 1.04, 0.258), (0.28, 0.19, 0.025), "ivory", bevel=0.008)
    b.add_cyl((0, 1.13, 0.258), 0.14, 0.14, 0.024, "ivory", segs=16, rot=(math.pi * 0.5, 0, 0))
    b.add_box((0, 1.16, 0.280), (0.09, 0.022, 0.022), "StarBrass", bevel=0.006)
    b.add_star((0, 1.04, 0.278), 0.068, 0.032, 0.014, "StarBrass")
    # Cute brass topper finial & tiny wildflowers at stone base
    b.add_sphere((0, 1.305, 0.02), (0.024, 0.024, 0.024), "StarBrass", u=10, v=8)
    for sx, sz, col in [(-0.18, 0.16, "sakura"), (0.19, 0.15, "wheat_gold"), (-0.15, -0.14, "ivory")]:
        b.add_sphere((sx, 0.06, sz), (0.055, 0.048, 0.055), "sage", u=8, v=6)
        b.add_flower((sx, 0.115, sz), col, scale=0.85, rot=(0.25, 0, 0))
    body_obj = b.build_object((0, 0, 0))

    # Independent movable Flag node pivoted at right side of mailbox (0.185, 1.03, 0.04)
    flag_pivot = (0.185, 1.03, 0.04)
    fb = DioramaBuilder("Flag")
    fb.add_cyl(flag_pivot, 0.022, 0.022, 0.032, "StarBrass", segs=10, rot=(0, 0, math.pi * 0.5))
    fb.add_box((0.205, 1.15, 0.04), (0.016, 0.24, 0.022), "StarBrass", bevel=0.004)
    fb.add_box((0.205, 1.24, 0.095), (0.018, 0.088, 0.115), "terracotta", bevel=0.006)
    flag_obj = fb.build_object(flag_pivot)

    export_u_glb("sh_mailbox_post.glb", [body_obj, flag_obj], preserve_pivots=True)


# =============================================================================
# 2. sh_reading_swing_v2.glb (Drop-in upgrade for hanging reading_swing.glb, pivot Y=0!)
# =============================================================================
def build_reading_swing_v2():
    vk.clear_scene()
    b = DioramaBuilder("ReadingSwing")
    # Hanging top pivot is strictly at Y = 0.0; hangs down to Y = -1.40m (X in ±0.49m, Z in ±0.27m)
    for side in (-1, 1):
        rx = side * 0.37
        # Top brass mounting collar & ring at Y=0
        b.add_cyl((rx, -0.015, 0), 0.032, 0.032, 0.036, "StarBrass", segs=12, rot=(math.pi * 0.5, 0, 0))
        # Twin braided hemp ropes looping slightly down to front & back of seat
        b.add_tube(
            [(rx, -0.02, 0.0), (rx, -0.58, 0.04), (rx, -1.08, 0.12), (rx, -1.28, 0.14)],
            [0.017, 0.016, 0.016, 0.018], "cream", segs=8,
        )
        b.add_tube(
            [(rx, -0.02, 0.0), (rx, -0.58, -0.04), (rx, -1.08, -0.12), (rx, -1.28, -0.14)],
            [0.017, 0.016, 0.016, 0.018], "cream", segs=8,
        )
        # Decorative brass knot rings where rope meets seat
        b.add_cyl((rx, -1.24, 0.14), 0.026, 0.026, 0.036, "StarBrass", segs=10)
        b.add_cyl((rx, -1.24, -0.14), 0.026, 0.026, 0.036, "StarBrass", segs=10)
        # Copper end-cap brackets on seat plank
        b.add_box((side * 0.455, -1.32, 0.0), (0.045, 0.088, 0.45), "AgedCopper", bevel=0.012)
        # Little sage-leaf & blossom vine accent wrapped halfway up rope
        b.add_sphere((rx, -0.45, 0.04), (0.036, 0.028, 0.032), "sage", u=8, v=6)
        b.add_flower((rx + side * 0.01, -0.44, 0.068), "sakura" if side < 0 else "ivory", scale=0.72, rot=(math.pi * 0.5, 0, 0))

    # Thick carved honey-wood seat plank (Y = -1.32m, bottom at -1.365m)
    b.add_box((0.0, -1.32, 0.0), (0.92, 0.082, 0.44), "honey_wood", bevel=0.022)
    # Cozy rounded backrest bar behind the seat
    b.add_box((0.0, -0.98, -0.15), (0.86, 0.14, 0.055), "oak", bevel=0.018)
    # Plush cream seat cushion + terracotta corner throw pillow
    b.add_box((-0.04, -1.255, 0.01), (0.64, 0.062, 0.35), "ivory", bevel=0.026)
    b.add_sphere((-0.24, -1.14, -0.07), (0.14, 0.12, 0.08), "terracotta_light", u=12, v=8, rot=(-0.22, 0.18, 0.15))
    # Tiny dangling brass star charm under center of seat (bottom ~ -1.41m)
    b.add_star((0.0, -1.385, 0.18), 0.032, 0.015, 0.008, "StarBrass")

    obj = b.build_object((0, 0, 0))
    export_u_glb("sh_reading_swing_v2.glb", [obj], preserve_pivots=True)


# =============================================================================
# 3. sh_photo_stand_v2.glb (Drop-in upgrade for photo_stand.glb, 1.44 x 1.24 x 0.66m)
# =============================================================================
def build_photo_stand_v2():
    vk.clear_scene()
    b = DioramaBuilder("PhotoStand")
    # Twin A-frame warm wood side legs + lower tray shelf
    for side in (-1, 1):
        lx = side * 0.56
        b.add_box((lx, 0.50, 0.11), (0.075, 1.02, 0.075), "honey_wood", rot=(-0.18, 0, 0), bevel=0.014)
        b.add_box((lx, 0.50, -0.11), (0.075, 1.02, 0.075), "honey_wood", rot=(0.18, 0, 0), bevel=0.014)
        b.add_box((lx, 0.18, 0.0), (0.065, 0.06, 0.42), "oak", bevel=0.01)
        b.add_box((lx, 0.03, 0.21), (0.10, 0.06, 0.12), "stone", bevel=0.014)
        b.add_box((lx, 0.03, -0.21), (0.10, 0.06, 0.12), "stone", bevel=0.014)

    # Bottom wooden display tray
    b.add_box((0.0, 0.22, 0.0), (1.18, 0.05, 0.36), "oak", bevel=0.012)
    # Framed corkboard display panel (both sides clean & rich)
    b.add_box((0.0, 0.72, 0.0), (1.20, 0.68, 0.08), "oak", bevel=0.016)
    b.add_box((0.0, 0.72, 0.0), (1.06, 0.56, 0.095), "apricot", bevel=0.008)
    # Brass corner tacks on frame
    for sx in (-0.54, 0.54):
        for sy in (0.43, 1.01):
            b.add_sphere((sx, sy, 0.048), (0.016, 0.016, 0.010), "StarBrass", u=8, v=6)

    # 4 Polaroid-style raised matte photo cards + tiny wooden clips (front + back readable)
    cards = [(-0.34, 0.80, 0.06, "turquoise"), (-0.02, 0.78, -0.05, "meadow"), (0.31, 0.81, 0.08, "sakura"), (0.14, 0.57, -0.04, "wheat_gold")]
    for cx, cy, rz, tint in cards:
        b.add_box((cx, cy, 0.056), (0.24, 0.24, 0.016), "ivory", rot=(0, 0, rz), bevel=0.004)
        b.add_box((cx, cy + 0.018, 0.063), (0.19, 0.16, 0.008), tint, rot=(0, 0, rz), bevel=0.002)
        b.add_box((cx, cy + 0.118, 0.066), (0.032, 0.042, 0.022), "honey_wood", rot=(0, 0, rz), bevel=0.004)

    # Cute pitched terracotta shingle roof eaves protecting the photo board
    b.add_box((0.0, 1.13, 0.14), (1.42, 0.065, 0.36), "terracotta", rot=(0.48, 0, 0), bevel=0.016)
    b.add_box((0.0, 1.13, -0.14), (1.42, 0.065, 0.36), "terracotta", rot=(-0.48, 0, 0), bevel=0.016)
    b.add_cyl((0.0, 1.215, 0.0), 0.036, 0.036, 1.44, "terracotta_dark", segs=10, rot=(0, 0, math.pi * 0.5))
    b.add_star((0.0, 1.18, 0.05), 0.048, 0.022, 0.012, "StarBrass")

    # Small terracotta flower pot + golden wheat sprig resting on lower tray
    b.add_cyl((-0.36, 0.31, 0.04), 0.062, 0.082, 0.14, "terracotta_light", segs=12)
    b.add_sphere((-0.36, 0.40, 0.04), (0.088, 0.065, 0.088), "sage", u=10, v=8)
    b.add_flower((-0.34, 0.46, 0.08), "ivory", scale=0.85, rot=(0.35, 0, 0))
    for k in range(3):
        b.add_wheat_stalk((0.32 + k * 0.04, 0.25, 0.02), height=0.22, lean_x=0.02 * (k - 1), lean_z=0.02)

    obj = b.build_object((0, 0, 0))
    export_u_glb("sh_photo_stand_v2.glb", [obj])


# =============================================================================
# 4. sh_stargrain_bed.glb (FurnitureCatalog bed zone <= 2.00 x 1.10 x 2.08m)
# =============================================================================
def build_stargrain_bed():
    vk.clear_scene()
    b = DioramaBuilder("StargrainBed")
    # 4 turned honey-wood corner posts + StarBrass spherical finials (X in ±0.66, Z in ±0.92)
    for sx in (-0.64, 0.64):
        # Head posts taller (0.94m), foot posts (0.58m)
        b.add_cyl((sx, 0.47, -0.90), 0.058, 0.052, 0.94, "honey_wood", segs=12)
        b.add_sphere((sx, 0.97, -0.90), (0.056, 0.056, 0.056), "StarBrass", u=12, v=8)
        b.add_cyl((sx, 0.29, 0.88), 0.056, 0.050, 0.58, "honey_wood", segs=12)
        b.add_sphere((sx, 0.60, 0.88), (0.048, 0.048, 0.048), "StarBrass", u=12, v=8)

    # Chunky rounded bedframe & curved arched headboard
    b.add_box((0.0, 0.23, -0.01), (1.32, 0.22, 1.82), "oak", bevel=0.024)
    b.add_box((0.0, 0.65, -0.90), (1.26, 0.48, 0.09), "honey_wood", bevel=0.022)
    b.add_cyl((0.0, 0.86, -0.90), 0.14, 0.14, 0.085, "honey_wood", segs=16, rot=(math.pi * 0.5, 0, 0))
    # Stargrain Valley star crest & flanking golden wheat sprigs on headboard!
    b.add_star((0.0, 0.78, -0.845), 0.085, 0.040, 0.016, "StarBrass")
    for side in (-1, 1):
        b.add_box((side * 0.28, 0.72, -0.848), (0.22, 0.032, 0.016), "StarBrass", rot=(0, 0, side * 0.22), bevel=0.005)
    # Footboard panel
    b.add_box((0.0, 0.37, 0.88), (1.26, 0.30, 0.08), "honey_wood", bevel=0.020)

    # Plush ivory mattress + turned-down cream sheet + puffy sage-green quilt + terracotta accent trim
    b.add_box((0.0, 0.38, -0.02), (1.22, 0.20, 1.72), "ivory", bevel=0.042, segs=3)
    b.add_box((0.0, 0.42, 0.16), (1.28, 0.19, 1.24), "sage", bevel=0.055, segs=3)
    b.add_box((0.0, 0.47, -0.34), (1.27, 0.09, 0.24), "cream", bevel=0.035, segs=3)
    b.add_box((0.0, 0.45, 0.56), (1.29, 0.12, 0.22), "terracotta_light", bevel=0.035, segs=2)

    # Two soft rounded pillows tucked at headboard
    for sx in (-0.30, 0.30):
        b.add_sphere((sx, 0.52, -0.64), (0.28, 0.11, 0.20), "ivory", u=14, v=10, rot=(0.24, 0, sx * -0.12))

    # Low oak blanket chest tucked at foot of bed (total depth <= 2.02m)
    b.add_box((0.0, 0.15, 0.96), (0.94, 0.28, 0.24), "oak", bevel=0.018)
    b.add_box((0.0, 0.295, 0.96), (0.98, 0.05, 0.27), "honey_wood", bevel=0.012)
    b.add_box((0.0, 0.22, 1.08), (0.12, 0.05, 0.025), "StarBrass", bevel=0.005)

    obj = b.build_object((0, 0, 0))
    # Ensure strict horizontal centering on X/Z for FurnitureCatalog & validate_library.py
    bpy.context.view_layer.update()
    xs = [(obj.matrix_world @ v.co).x for v in obj.data.vertices]
    ys = [(obj.matrix_world @ v.co).y for v in obj.data.vertices]
    zs = [(obj.matrix_world @ v.co).z for v in obj.data.vertices]
    obj.location.x -= 0.5 * (min(xs) + max(xs))
    obj.location.y -= 0.5 * (min(ys) + max(ys))
    obj.location.z -= min(zs)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    export_u_glb("sh_stargrain_bed.glb", [obj])


# =============================================================================
# 5. sh_stargrain_desk.glb (FurnitureCatalog desk zone <= 1.55 x 1.60 x 1.15m)
# =============================================================================
def build_stargrain_desk():
    vk.clear_scene()
    b = DioramaBuilder("StargrainDesk")
    # Desk body positioned slightly back (z = -0.14) so chair fits neatly in front (+Z)
    dz = -0.14
    # Tabletop (height ~0.68m, width 1.42m, depth 0.72m)
    b.add_box((0.0, 0.67, dz), (1.42, 0.07, 0.72), "honey_wood", bevel=0.018)
    b.add_box((0.0, 0.60, dz - 0.31), (1.32, 0.16, 0.05), "oak", bevel=0.010)
    # Left & right drawer pedestals with brass handles
    for side in (-1, 1):
        px = side * 0.49
        b.add_box((px, 0.33, dz), (0.36, 0.62, 0.62), "oak", bevel=0.018)
        for dy in (0.18, 0.44):
            b.add_box((px, dy, dz + 0.315), (0.30, 0.20, 0.025), "honey_wood", bevel=0.008)
            b.add_box((px, dy, dz + 0.338), (0.10, 0.025, 0.024), "StarBrass", bevel=0.005)

    # Articulated StarBrass reading lamp with glowing Lantern dome shade on left!
    lx, lz = -0.48, dz - 0.14
    b.add_cyl((lx, 0.72, lz), 0.095, 0.082, 0.036, "StarBrass", segs=14)
    b.add_tube([(lx, 0.73, lz), (lx - 0.04, 0.96, lz - 0.02), (lx + 0.08, 1.12, lz + 0.08)], [0.014, 0.012, 0.011], "StarBrass", segs=8)
    b.add_cyl((lx + 0.11, 1.07, lz + 0.11), 0.115, 0.048, 0.11, "Lantern", segs=14, rot=(0.25, 0, -0.35))
    b.add_sphere((lx + 0.11, 1.125, lz + 0.11), (0.042, 0.032, 0.042), "StarBrass", u=10, v=8)

    # Open cream almanac journal + brass star paperweight + quill cup in center
    b.add_box((0.02, 0.718, dz + 0.06), (0.42, 0.026, 0.28), "ivory", rot=(0, 0.08, 0), bevel=0.006)
    b.add_box((0.02, 0.712, dz + 0.06), (0.45, 0.016, 0.30), "terracotta", rot=(0, 0.08, 0), bevel=0.004)
    b.add_star((0.28, 0.725, dz - 0.12), 0.042, 0.020, 0.012, "StarBrass", rot=(math.pi * 0.5, 0.3, 0))
    # Small potted succulent on right corner
    b.add_cyl((0.50, 0.77, dz - 0.12), 0.062, 0.078, 0.13, "terracotta_light", segs=12)
    b.add_sphere((0.50, 0.86, dz - 0.12), (0.085, 0.075, 0.085), "sage", u=10, v=8)
    b.add_flower((0.50, 0.925, dz - 0.10), "wheat_gold", scale=0.80)

    # Matching rounded study chair tucked in front (Z ~ +0.34, total depth <= 1.04m)
    cz = 0.28
    b.add_box((0.0, 0.39, cz), (0.44, 0.06, 0.42), "honey_wood", bevel=0.018)
    b.add_box((0.0, 0.43, cz), (0.38, 0.04, 0.36), "turquoise", bevel=0.016)
    for sx in (-0.17, 0.17):
        for sz in (-0.16, 0.16):
            b.add_cyl((sx, 0.195, cz + sz), 0.026, 0.030, 0.39, "oak", segs=8)
        b.add_cyl((sx, 0.58, cz + 0.17), 0.025, 0.025, 0.38, "oak", segs=8)
    b.add_box((0.0, 0.74, cz + 0.17), (0.44, 0.14, 0.05), "honey_wood", bevel=0.018)

    obj = b.build_object((0, 0, 0))
    # Re-center horizontal X/Z cleanly around (0,0) while keeping Z=0 floor
    bpy.context.view_layer.update()
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    shift = Vector((-0.5 * (min(xs) + max(xs)), -0.5 * (min(ys) + max(ys)), -min(zs)))
    for v in obj.data.vertices:
        v.co += shift
    export_u_glb("sh_stargrain_desk.glb", [obj])


# =============================================================================
# 6. sh_harvest_arch.glb (Harvest Festival Wheat Arch <= 3.60 x 3.35 x 1.15m)
# =============================================================================
def build_harvest_arch():
    vk.clear_scene()
    b = DioramaBuilder("HarvestArch")
    # Twin stepped stone plinths & chunky timber columns (clear walkway width >= 2.55m!)
    for side in (-1, 1):
        px = side * 1.48
        b.add_box((px, 0.18, 0), (0.56, 0.36, 0.56), "stone", bevel=0.032)
        b.add_box((px, 0.42, 0), (0.44, 0.14, 0.44), "stone_mid", bevel=0.024)
        b.add_box((px, 1.32, 0), (0.28, 1.72, 0.28), "honey_wood", bevel=0.028)
        # Copper bands wrapping each column
        for by in (0.68, 1.92):
            b.add_box((px, by, 0), (0.31, 0.065, 0.31), "AgedCopper", bevel=0.012)
        # Festive mini pumpkin & wheat sheaf at each column foot
        b.add_pumpkin((px - side * 0.34, 0.14, 0.26), 0.15, 0.12, "pumpkin_orange" if side < 0 else "wheat_gold")
        b.add_sphere((px + side * 0.12, 0.20, 0.32), (0.14, 0.12, 0.12), "sage", u=10, v=8)

    # Graceful laminated timber arch curve spanning from (-1.48, 2.08) over (0, 3.10) to (+1.48, 2.08)
    arch_pts = []
    n_arch = 17
    for i in range(n_arch):
        t = i / (n_arch - 1)
        ang = math.pi * (1.0 - t)
        ax = math.cos(ang) * 1.48
        ay = 2.05 + math.sin(ang) * 0.98
        arch_pts.append((ax, ay, 0.0))
    b.add_tube(arch_pts, 0.135, "oak", segs=12, cap=True)
    # Top terracotta mini shingled cap accents along upper arch
    for i in range(2, n_arch - 2, 2):
        ax, ay, _ = arch_pts[i]
        ang = math.atan2(arch_pts[i + 1][1] - arch_pts[i - 1][1], arch_pts[i + 1][0] - arch_pts[i - 1][0])
        b.add_box((ax, ay + 0.13, 0), (0.36, 0.075, 0.44), "terracotta", rot=(0, 0, ang), bevel=0.016)

    # Lush sage vine leaves, golden wheat bundles & terracotta berries along arch!
    for i in range(1, n_arch - 1):
        ax, ay, _ = arch_pts[i]
        for z_side in (-0.15, 0.15):
            b.add_sphere((ax, ay + 0.04, z_side), (0.14, 0.11, 0.11), "sage" if i % 2 == 0 else "meadow", u=8, v=6)
        if i % 2 == 1:
            b.add_sphere((ax, ay + 0.10, 0.17), (0.065, 0.065, 0.065), "terracotta_light", u=8, v=6)
            b.add_sphere((ax, ay + 0.10, -0.17), (0.065, 0.065, 0.065), "wheat_gold", u=8, v=6)

    # Central sculpted Stargrain brass medallion at apex (0, 3.08, ±0.16)
    b.add_cyl((0, 3.05, 0), 0.24, 0.24, 0.34, "ivory", segs=18, rot=(math.pi * 0.5, 0, 0))
    b.add_star((0, 3.05, 0.185), 0.19, 0.088, 0.025, "StarBrass")
    b.add_star((0, 3.05, -0.185), 0.19, 0.088, 0.025, "StarBrass", rot=(0, math.pi, 0))

    # 5 warm hanging Lantern globes draped along underside of arch!
    for idx in (3, 5, 8, 11, 13):
        ax, ay, _ = arch_pts[idx]
        drop = 0.24 if idx == 8 else 0.19
        b.add_cyl((ax, ay - drop * 0.5, 0), 0.012, 0.012, drop, "WroughtIron", segs=6)
        b.add_sphere((ax, ay - drop - 0.075, 0), (0.095, 0.105, 0.095), "Lantern", u=12, v=8)
        b.add_cyl((ax, ay - drop + 0.01, 0), 0.048, 0.032, 0.035, "StarBrass", segs=10)

    obj = b.build_object((0, 0, 0))
    export_u_glb("sh_harvest_arch.glb", [obj])


# =============================================================================
# 7-10. sh_planter_{spring,summer,autumn,winter}.glb (<= 0.92 x 0.72 x 0.48m)
# =============================================================================
def build_seasonal_planter(season):
    vk.clear_scene()
    b = DioramaBuilder(f"Planter_{season}")
    # Shared signature honey-wood & copper-banded trough box (0.86 x 0.32 x 0.42m)
    b.add_box((0.0, 0.17, 0.0), (0.84, 0.30, 0.40), "honey_wood", bevel=0.022)
    b.add_box((0.0, 0.32, 0.0), (0.90, 0.055, 0.46), "oak", bevel=0.014)
    # 4 sturdy corner feet
    for sx in (-0.34, 0.34):
        for sz in (-0.14, 0.14):
            b.add_box((sx, 0.035, sz), (0.10, 0.07, 0.10), "cedar", bevel=0.010)
    # Twin horizontal AgedCopper straps + brass corner rivets
    for by in (0.11, 0.24):
        b.add_box((0.0, by, 0.0), (0.87, 0.032, 0.43), "AgedCopper", bevel=0.006)
        for sx in (-0.32, 0.0, 0.32):
            b.add_sphere((sx, by, 0.220), (0.014, 0.014, 0.009), "StarBrass", u=8, v=6)
    # Rich soil mound inside trough
    b.add_box((0.0, 0.34, 0.0), (0.78, 0.06, 0.34), "soil_dry_dark", bevel=0.020)

    if season == "spring":
        # Lush spring foliage + sakura branch + pastel daisy blossoms
        for sx, sz, r in [(-0.24, 0.02, 0.15), (0.0, -0.02, 0.17), (0.24, 0.03, 0.15)]:
            b.add_sphere((sx, 0.42, sz), (r, r * 0.72, r * 0.85), "meadow", u=10, v=8)
        b.add_tube([(-0.18, 0.36, -0.04), (-0.04, 0.54, 0.0), (0.18, 0.64, 0.04)], [0.022, 0.018, 0.012], "bark", segs=8)
        for sx, sy, sz, sc in [(-0.08, 0.58, 0.02, 1.2), (0.06, 0.65, -0.02, 1.3), (0.20, 0.64, 0.05, 1.1), (0.14, 0.56, 0.09, 1.0)]:
            b.add_sphere((sx, sy, sz), (0.072 * sc, 0.062 * sc, 0.072 * sc), "sakura", u=10, v=8)
        for sx, sz in [(-0.28, 0.09), (-0.12, 0.11), (0.25, 0.10)]:
            b.add_flower((sx, 0.51, sz), "ivory", "wheat_gold", scale=1.05, rot=(0.30, 0, 0))

    elif season == "summer":
        # 3 cheerful 3D sunflowers + turquoise-blue hydrangea clusters
        for sx, sz in [(-0.26, 0.05), (0.26, 0.04)]:
            b.add_sphere((sx, 0.44, sz), (0.14, 0.11, 0.13), "sage", u=10, v=8)
            for k in range(4):
                ang = k * math.pi * 0.5 + 0.4
                b.add_sphere((sx + math.cos(ang) * 0.055, 0.51, sz + math.sin(ang) * 0.055), (0.052, 0.048, 0.052), "cyan_glow", u=8, v=6)
        for sx, sy, lean in [(-0.14, 0.64, -0.04), (0.02, 0.68, 0.0), (0.16, 0.62, 0.04)]:
            b.add_tube([(sx, 0.35, -0.02), (sx + lean, sy, 0.02)], [0.016, 0.013], "sage", segs=8)
            # Brown center + ring of golden petals facing +Z
            b.add_sphere((sx + lean, sy, 0.045), (0.052, 0.052, 0.026), "bark", u=10, v=8)
            for p in range(9):
                ang = 2 * math.pi * p / 9.0
                b.add_sphere(
                    (sx + lean + math.cos(ang) * 0.072, sy + math.sin(ang) * 0.072, 0.036),
                    (0.028, 0.028, 0.014), "wheat_gold", u=8, v=6,
                )

    elif season == "autumn":
        # Trio of ribbed autumn mini pumpkins + golden wheat stalks + maple foliage
        for sx, sz in [(-0.26, -0.05), (0.0, -0.06), (0.26, -0.04)]:
            b.add_sphere((sx, 0.42, sz), (0.14, 0.09, 0.11), "apricot" if sx < 0 else "terracotta_light", u=10, v=8)
        b.add_pumpkin((-0.20, 0.45, 0.05), 0.125, 0.095, "pumpkin_orange")
        b.add_pumpkin((0.06, 0.46, 0.04), 0.140, 0.105, "wheat_gold")
        b.add_pumpkin((0.26, 0.43, 0.07), 0.095, 0.075, "terracotta_light")
        for k in range(5):
            b.add_wheat_stalk((-0.26 + k * 0.13, 0.36, -0.08), height=0.33, lean_x=(k - 2) * 0.025, lean_z=-0.02)

    else:  # winter
        # Layered snow-dusted pine boughs + crimson holly berries + warm mini brass Lantern
        for sx, sz, h in [(-0.24, 0.0, 0.24), (0.24, 0.0, 0.22)]:
            b.add_cyl((sx, 0.44, sz), 0.15, 0.02, h, "pine", segs=10)
            b.add_cyl((sx, 0.52, sz), 0.11, 0.015, h * 0.68, "ivory", segs=10)
        for sx, sy, sz in [(-0.18, 0.42, 0.11), (-0.13, 0.44, 0.12), (0.18, 0.43, 0.11), (0.22, 0.41, 0.12)]:
            b.add_sphere((sx, sy, sz), (0.026, 0.026, 0.026), "tomato_red", u=8, v=6)
        # Cozy mini copper/brass lantern nestled in center
        b.add_cyl((0.0, 0.39, 0.02), 0.082, 0.074, 0.04, "StarBrass", segs=10)
        b.add_cyl((0.0, 0.49, 0.02), 0.068, 0.068, 0.16, "Lantern", segs=10)
        b.add_cyl((0.0, 0.60, 0.02), 0.095, 0.022, 0.075, "StarBrass", segs=10)
        b.add_sphere((0.0, 0.65, 0.02), (0.022, 0.022, 0.022), "StarBrass", u=8, v=6)

    obj = b.build_object((0, 0, 0))
    export_u_glb(f"sh_planter_{season}.glb", [obj])


# =============================================================================
# 11. sh_club_bulletin_lamp.glb (Curved street lamp w/ flower basket, <= 0.56 x 2.55 x 0.62m)
# =============================================================================
def build_bulletin_lamp():
    vk.clear_scene()
    b = DioramaBuilder("BulletinLamp")
    # Stepped warm stone base + fluted WroughtIron post + StarBrass collars
    b.add_cyl((0, 0.08, 0), 0.22, 0.18, 0.16, "stone", segs=12)
    b.add_cyl((0, 0.22, 0), 0.13, 0.10, 0.14, "WroughtIron", segs=12)
    b.add_cyl((0, 1.15, 0), 0.056, 0.044, 1.78, "WroughtIron", segs=12)
    for cy in (0.30, 1.10, 1.98):
        b.add_cyl((0, cy, 0), 0.072, 0.072, 0.055, "StarBrass", segs=12)

    # Graceful curved shepherd's-crook lantern arm curving forward (+Z)
    arm_pts = [
        (0, 1.98, 0.0),
        (0, 2.26, 0.03),
        (0, 2.44, 0.12),
        (0, 2.48, 0.22),
        (0, 2.38, 0.26),
    ]
    b.add_tube(arm_pts, [0.034, 0.028, 0.024, 0.022, 0.018], "WroughtIron", segs=10)
    # Hexagonal beveled lantern housing hanging at (0, 2.16, 0.26)
    b.add_cyl((0, 2.32, 0.26), 0.145, 0.035, 0.095, "WroughtIron", segs=6)
    b.add_cyl((0, 2.18, 0.26), 0.105, 0.125, 0.20, "TownGlass", segs=6)
    b.add_sphere((0, 2.18, 0.26), (0.068, 0.085, 0.068), "Lantern", u=10, v=8)
    b.add_cyl((0, 2.06, 0.26), 0.042, 0.108, 0.055, "WroughtIron", segs=6)
    b.add_sphere((0, 2.02, 0.26), (0.024, 0.024, 0.024), "StarBrass", u=8, v=6)

    # Charming side-hanging terracotta flower basket on opposite side (-Z) at Y = 1.62m!
    b.add_tube([(0, 1.72, 0.0), (0, 1.78, -0.14), (0, 1.70, -0.20)], 0.016, "WroughtIron", segs=8)
    b.add_cyl((0, 1.54, -0.20), 0.075, 0.125, 0.13, "terracotta_light", segs=12)
    b.add_cyl((0, 1.61, -0.20), 0.132, 0.132, 0.022, "StarBrass", segs=12)
    b.add_sphere((0, 1.65, -0.20), (0.14, 0.09, 0.14), "sage", u=10, v=8)
    for sx, sz, col in [(-0.07, -0.24, "sakura"), (0.06, -0.25, "wheat_gold"), (0.0, -0.14, "ivory")]:
        b.add_flower((sx, 1.71, sz), col, scale=0.85)

    obj = b.build_object((0, 0, 0))
    export_u_glb("sh_club_bulletin_lamp.glb", [obj])


def main():
    print("=== Building 11 U-Group Original Stargrain Valley Models ===")
    build_mailbox_post()
    build_reading_swing_v2()
    build_photo_stand_v2()
    build_stargrain_bed()
    build_stargrain_desk()
    build_harvest_arch()
    for season in ("spring", "summer", "autumn", "winter"):
        build_seasonal_planter(season)
    build_bulletin_lamp()
    print("=== Done U-Group Original Stargrain Valley Models ===")


if __name__ == "__main__":
    main()

"""
V-Group: Animal-Crossing-Inspired "Same-Type Multi-Colorway" Original Furniture Series
(星穗田园手作家具系列 · 同类四色原创交付)

Generates 8 cohesive cozy furniture archetypes x 4 coordinated ACNH-style colorways = 32 GLBs.
100% original Blender 5.2.4 geometry & vertex colors (Pigment COLOR_0 + StarBrass/AgedCopper/
TownGlass/Lantern), strictly conforming to Stargrain Valley room-zone envelopes & conventions.

8 Furniture Archetypes (covering all 6 room zones):
  1. ac_cottage_bed_<color>.glb       (bed zone)     Arched headboard bed + patchwork quilt + bedside lamp stand
  2. ac_cottage_sofa_<color>.glb      (sofa zone)    Chunky wood-frame plush sofa + throw pillows + draped blanket
  3. ac_cottage_desk_<color>.glb      (desk zone)    Beveled study desk + curved chair + pleated Lantern lamp & desk props
  4. ac_cottage_cupboard_<color>.glb  (fridge zone)  Glass-door kitchen hutch + teapot + glass cake dome + stacked dishes
  5. ac_cottage_wardrobe_<color>.glb  (decor zone)   Arched-crown paneled wardrobe + wicker top basket + folded towels & ivy
  6. ac_cottage_tea_set_<color>.glb   (feature zone) Turned pedestal round tea table + 2 café chairs + dessert tier & vase
  7. ac_cottage_low_table_<color>.glb (feature zone) Braided oval rug + low coffee table + 2 tufted floor poufs + tea tray
  8. ac_cottage_vanity_<color>.glb    (decor/feat)   Arched mirror vanity + cushioned round stool + perfume & jewelry box

4 Coordinated Colorways ("同类四色"):
  - natural : 原木奶油 (Honey Wood / Ivory / Sage / Terracotta / Mint Ceramic / StarBrass)
  - ivory   : 奶白樱粉 (Cream Wood / Blush Sakura / Milk White / Berry Rose / Peach Ceramic / StarBrass)
  - walnut  : 胡桃松绿 (Deep Walnut / Pine Sage / Oatmeal / Mustard Gold / Terracotta Ceramic / AgedCopper)
  - sky     : 晴空薄荷 (Mist-Teal Painted Wood / Powder Sky / Linen / Buttercup / Turquoise Ceramic / StarBrass)

Outputs:
  模型交付/V/ac_cottage_<piece>_<color>.glb

Run via:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 \
      --python "模型交付/V/source/build_v_acnh_series.py"
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
COMMON_DIR = os.path.join(PROJECT_ROOT, "模型交付", "common")
OUT_DIR = os.path.join(PROJECT_ROOT, "模型交付", "V")
os.makedirs(OUT_DIR, exist_ok=True)
sys.path.insert(0, COMMON_DIR)

import valley_kit as vk


# =============================================================================
# 4 Curated ACNH-Style Multi-Colorway Themes ("同类四色")
# =============================================================================
COLORWAYS = {
    "natural": {
        "cn": "原木奶油",
        "wood_main": "D89E5A",     # Warm honey wood
        "wood_trim": "B4723C",     # Rich oak trim & shadow molding
        "wood_light": "E7BA7B",    # Sunlit birch tabletop / panels
        "fabric_main": "FAF0CE",   # Warm ivory upholstery / sheet
        "fabric_alt": "6CA062",    # Sage leaf quilt / runner
        "fabric_accent": "E0704E", # Terracotta piping / throw pillow
        "ceramic_a": "8CCAC0",     # Soft mint ceramic glaze
        "ceramic_b": "F7E5B8",     # Warm cream ceramic
        "wicker": "C89454",        # Woven rattan basket
        "leaf": "5E9954",          # Cozy house-plant green
        "blossom": "F49EB2",       # Pastel floral / dessert accent
        "book_a": "5C8FB8",        # Storybook blue
        "book_b": "E6A84C",        # Golden ochre book
        "metal": "StarBrass",
    },
    "ivory": {
        "cn": "奶白樱粉",
        "wood_main": "F3EBDF",     # Soft milky cream painted wood
        "wood_trim": "DECBB1",     # Pale birch chamfer & molding
        "wood_light": "FBF6EE",    # Bright ivory top panel
        "fabric_main": "FFF7EC",   # Whipped cream fabric
        "fabric_alt": "F4A5B8",    # Sakura blossom pink
        "fabric_accent": "D66984", # Berry rose trim & bow
        "ceramic_a": "F7C4A4",     # Pastel peach glaze
        "ceramic_b": "F8DCE2",     # Milk strawberry glaze
        "wicker": "D6B284",        # Bleached straw wicker
        "leaf": "6EA66B",          # Fresh spring mint leaf
        "blossom": "F6D06B",       # Buttercup daisy center / macaron
        "book_a": "E88DA4",        # Rose storybook
        "book_b": "9AC7C2",        # Mint storybook
        "metal": "StarBrass",
    },
    "walnut": {
        "cn": "胡桃松绿",
        "wood_main": "805038",     # Rich antique walnut (warm readable mid-dark)
        "wood_trim": "5E3826",     # Deep walnut molding
        "wood_light": "A66A48",    # Warm cedar inlay top
        "fabric_main": "EFE2C4",   # Oatmeal linen
        "fabric_alt": "46785D",    # Deep pine sage
        "fabric_accent": "E3A644", # Amber mustard throw / piping
        "ceramic_a": "CA6045",     # Warm terracotta pottery
        "ceramic_b": "E8D7B0",     # Stoneware cream
        "wicker": "B07D4A",        # Toasted rattan
        "leaf": "4D8256",          # Deep botanical green
        "blossom": "F09968",       # Warm apricot blossom
        "book_a": "B34D3E",        # Leather crimson book
        "book_b": "487368",        # Deep teal book
        "metal": "AgedCopper",
    },
    "sky": {
        "cn": "晴空薄荷",
        "wood_main": "7AB4B7",     # Coastal mist-teal painted wood
        "wood_trim": "558D93",     # Sea-glass teal trim
        "wood_light": "DFC7A0",    # Driftwood oak tabletop
        "fabric_main": "FBF5E6",   # Sunlit sea-salt linen
        "fabric_alt": "9BCBE2",    # Powder sky blue
        "fabric_accent": "F2C452", # Sunshine lemon-butter accent
        "ceramic_a": "47C2B8",     # Stargrain turquoise glaze
        "ceramic_b": "FBF0D2",     # Warm shell cream
        "wicker": "CEAC78",        # Sand-washed wicker
        "leaf": "589C74",          # Coastal sage-emerald
        "blossom": "F7988A",       # Coral blossom
        "book_a": "4D87A8",        # Ocean blue book
        "book_b": "EFA954",        # Honey marigold book
        "metal": "StarBrass",
    },
}


# =============================================================================
# Enhanced Tactile Furniture Builder (Pigment COLOR_0 + Soft AO Vertex Shading)
# =============================================================================
class CozyBuilder:
    """High-craft bmesh builder with soft bevels, turned profiles, cushions, and gentle AO shading."""

    SPECIAL_MATS = {
        "StarBrass", "AgedCopper", "WroughtIron", "TownGlass",
        "GreenhousePane", "Lantern", "WetLoam", "WellWater",
        "EnamelTeal", "EnamelCream",
    }

    def __init__(self, name, theme):
        self.name = name
        self.theme = theme
        self.bm = bmesh.new()
        self.face_colors = {}  # face -> linear RGBA
        self.face_mats = {}    # face -> mat_name

    def resolve(self, role_or_color):
        if role_or_color in self.SPECIAL_MATS:
            return role_or_color, None
        val = self.theme.get(role_or_color, role_or_color)
        if val in self.SPECIAL_MATS:
            return val, None
        hex_c = vk.PALETTE.get(val, val)
        return "Pigment", vk.hex_to_linear(hex_c)

    def _tag(self, faces, role_or_color, shade_bias=1.0):
        mat_name, col = self.resolve(role_or_color)
        if col is None:
            for f in faces:
                self.face_mats[f] = mat_name
                self.face_colors[f] = (1.0, 1.0, 1.0, 1.0)
        else:
            c = (
                min(1.0, col[0] * shade_bias),
                min(1.0, col[1] * shade_bias),
                min(1.0, col[2] * shade_bias),
                1.0,
            )
            for f in faces:
                self.face_mats[f] = "Pigment"
                self.face_colors[f] = c

    def add_box(self, center, size, role, rot=(0, 0, 0), bevel=0.014, segs=2, smooth=True, shade=1.0):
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
            max_b = min(bw, bd, bh) * 0.42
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
        self._tag(new_faces, role, shade_bias=shade)
        return new_faces

    def add_cushion(self, center, size, role, rot=(0, 0, 0), puff=0.048, segs=3, shade=1.0):
        """Plush pillow/cushion block with extra generous rounded bevels."""
        return self.add_box(center, size, role, rot=rot, bevel=puff, segs=segs, smooth=True, shade=shade)

    def add_cyl(self, center, r_bot, r_top, height, role, segs=16, rot=(0, 0, 0), smooth=True, shade=1.0):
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
        self._tag(new_faces, role, shade_bias=shade)
        return new_faces

    def add_turned_leg(self, base_gx, base_gz, height, r_bot, r_top, role="wood_trim", ferrule=True):
        """Classic ACNH stubby tapered turned wooden leg with optional metal foot ring."""
        y0 = 0.0
        if ferrule and height >= 0.14:
            fh = min(0.042, height * 0.24)
            self.add_cyl((base_gx, fh * 0.5, base_gz), r_bot * 0.92, r_bot * 1.02, fh, "metal", segs=12)
            y0 = fh * 0.85
        body_h = height - y0
        self.add_cyl((base_gx, y0 + body_h * 0.5, base_gz), r_bot, r_top, body_h, role, segs=12)
        if height >= 0.22:
            # Subtle decorative collar ring near top
            self.add_sphere((base_gx, height - 0.045, base_gz), (r_top * 1.15, 0.018, r_top * 1.15), role, u=12, v=6)

    def add_sphere(self, center, radii, role, u=14, v=10, rot=(0, 0, 0), smooth=True, shade=1.0):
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
        self._tag(new_faces, role, shade_bias=shade)
        return new_faces

    def add_torus_ring(self, center, r_major, r_minor, role, segs_u=24, segs_v=10, rot=(0, 0, 0), scale_xz=(1.0, 1.0), shade=1.0):
        """Horizontal ring / oval braided rug loop in Godot XZ plane."""
        bc = vk.g2b(*center)
        rot_m = vk.g2b_rot(rot).to_matrix().to_4x4()
        prev = set(self.bm.faces)
        rings = []
        sx, sz = scale_xz
        for i in range(segs_u):
            th = 2.0 * math.pi * i / segs_u
            cx = math.cos(th) * r_major * sx
            cy = math.sin(th) * r_major * sz
            nx = math.cos(th)
            ny = math.sin(th)
            ring = []
            for j in range(segs_v):
                ph = 2.0 * math.pi * j / segs_v
                px = cx + nx * math.cos(ph) * r_minor
                py = cy + ny * math.cos(ph) * r_minor
                pz = math.sin(ph) * r_minor
                ring.append(self.bm.verts.new(bc + rot_m @ Vector((px, py, pz))))
            rings.append(ring)
        for i in range(segs_u):
            ni = (i + 1) % segs_u
            for j in range(segs_v):
                nj = (j + 1) % segs_v
                self.bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))
        new_faces = [f for f in self.bm.faces if f not in prev]
        for f in new_faces:
            f.smooth = True
        self._tag(new_faces, role, shade_bias=shade)
        return new_faces

    def add_tube(self, godot_points, radii, role, segs=10, cap=True, shade=1.0):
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
            ref = Vector((0, 0, 1)) if abs(t.z) < 0.88 else Vector((1, 0, 0))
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
        self._tag(new_faces, role, shade_bias=shade)
        return new_faces

    def add_arch_crown(self, center, width, arch_h, thick, role, segs=14, rot=(0, 0, 0), shade=1.0):
        """Extruded soft arch panel (base at center.y, curving upward by arch_h) facing Godot +Z."""
        bc = vk.g2b(*center)
        rot_m = vk.g2b_rot(rot).to_matrix().to_4x4()
        prev = set(self.bm.faces)
        hw = width * 0.5
        ht = thick * 0.5
        front_ring = []
        back_ring = []
        for i in range(segs + 1):
            ang = math.pi * (1.0 - i / segs)  # pi -> 0
            px = math.cos(ang) * hw
            pz = math.sin(ang) * arch_h
            front_ring.append(self.bm.verts.new(bc + rot_m @ Vector((px, -ht, pz))))
            back_ring.append(self.bm.verts.new(bc + rot_m @ Vector((px, ht, pz))))
        # Front & back faces (convex fan)
        fc = self.bm.verts.new(bc + rot_m @ Vector((0.0, -ht, arch_h * 0.25)))
        bk = self.bm.verts.new(bc + rot_m @ Vector((0.0, ht, arch_h * 0.25)))
        for i in range(segs):
            self.bm.faces.new((fc, front_ring[i + 1], front_ring[i]))
            self.bm.faces.new((bk, back_ring[i], back_ring[i + 1]))
            self.bm.faces.new((front_ring[i], front_ring[i + 1], back_ring[i + 1], back_ring[i]))
        # Bottom edge cap
        self.bm.faces.new((fc, front_ring[0], front_ring[-1]))
        self.bm.faces.new((bk, back_ring[-1], back_ring[0]))
        self.bm.faces.new((front_ring[-1], front_ring[0], back_ring[0], back_ring[-1]))
        new_faces = [f for f in self.bm.faces if f not in prev]
        for f in new_faces:
            f.smooth = True
        self._tag(new_faces, role, shade_bias=shade)
        return new_faces

    def add_arched_panel(self, center, width, rect_h, arch_h, thick, role, segs=16, rot=(0, 0, 0), shade=1.0):
        """Single unified arched-top rectangle (bottom at center.y, rising rect_h + arch_h) with zero interior seam."""
        bc = vk.g2b(*center)
        rot_m = vk.g2b_rot(rot).to_matrix().to_4x4()
        prev = set(self.bm.faces)
        hw = width * 0.5
        ht = thick * 0.5
        # Outline vertices in XZ (Blender) going counter-clockwise: bottom-left, bottom-right, then arch right->left
        pts_2d = [(-hw, 0.0), (hw, 0.0)]
        for i in range(segs + 1):
            ang = math.pi * (i / segs)  # 0 -> pi
            pts_2d.append((math.cos(ang) * hw, rect_h + math.sin(ang) * arch_h))
        front_v = [self.bm.verts.new(bc + rot_m @ Vector((px, -ht, pz))) for px, pz in pts_2d]
        back_v = [self.bm.verts.new(bc + rot_m @ Vector((px, ht, pz))) for px, pz in pts_2d]
        fc = self.bm.verts.new(bc + rot_m @ Vector((0.0, -ht, (rect_h + arch_h) * 0.45)))
        bk = self.bm.verts.new(bc + rot_m @ Vector((0.0, ht, (rect_h + arch_h) * 0.45)))
        n = len(pts_2d)
        for i in range(n):
            ni = (i + 1) % n
            self.bm.faces.new((fc, front_v[i], front_v[ni]))
            self.bm.faces.new((bk, back_v[ni], back_v[i]))
            self.bm.faces.new((front_v[i], back_v[i], back_v[ni], front_v[ni]))
        new_faces = [f for f in self.bm.faces if f not in prev]
        for f in new_faces:
            f.smooth = False if role == "TownGlass" else True
        self._tag(new_faces, role, shade_bias=shade)
        return new_faces

    def add_knob(self, pos, r=0.018):
        self.add_sphere(pos, (r, r, r * 0.85), "metal", u=10, v=8)

    def add_book(self, center, size, cover_role, rot=(0, 0, 0)):
        """Cozy miniature hardcover book with ivory page block."""
        w, h, d = size
        self.add_box(center, (w, h, d), cover_role, rot=rot, bevel=0.004, segs=1)
        # Cream page edge slightly recessed
        gx, gy, gz = center
        self.add_box((gx, gy, gz + 0.002), (w * 0.90, h * 0.72, d * 0.94), "ivory", rot=rot, bevel=0.002, segs=1)

    def add_mug(self, base_pos, role="ceramic_a", scale=1.0, yaw=0.0):
        gx, gy, gz = base_pos
        r = 0.038 * scale
        h = 0.082 * scale
        self.add_cyl((gx, gy + h * 0.5, gz), r * 0.88, r, h, role, segs=12)
        self.add_cyl((gx, gy + h * 0.88, gz), r * 0.78, r * 0.78, 0.012 * scale, "bark", segs=10)
        # Curved handle rotated by yaw
        ca, sa = math.cos(yaw), math.sin(yaw)
        pts = [
            (gx + ca * r * 0.9, gy + h * 0.72, gz + sa * r * 0.9),
            (gx + ca * r * 1.55, gy + h * 0.52, gz + sa * r * 1.55),
            (gx + ca * r * 0.9, gy + h * 0.28, gz + sa * r * 0.9),
        ]
        self.add_tube(pts, 0.008 * scale, role, segs=6)

    def add_teapot(self, base_pos, role="ceramic_a", scale=1.0, yaw=0.0):
        gx, gy, gz = base_pos
        s = scale
        ca, sa = math.cos(yaw), math.sin(yaw)
        # Round belly + foot + lid + finial
        self.add_cyl((gx, gy + 0.012 * s, gz), 0.056 * s, 0.062 * s, 0.024 * s, role, segs=14)
        self.add_sphere((gx, gy + 0.088 * s, gz), (0.088 * s, 0.074 * s, 0.088 * s), role, u=14, v=10)
        self.add_cyl((gx, gy + 0.156 * s, gz), 0.052 * s, 0.044 * s, 0.024 * s, "ceramic_b", segs=14)
        self.add_sphere((gx, gy + 0.178 * s, gz), (0.019 * s, 0.019 * s, 0.019 * s), "metal", u=10, v=8)
        # Spout (+dir)
        spout = [
            (gx + ca * 0.072 * s, gy + 0.076 * s, gz + sa * 0.072 * s),
            (gx + ca * 0.125 * s, gy + 0.108 * s, gz + sa * 0.125 * s),
            (gx + ca * 0.148 * s, gy + 0.142 * s, gz + sa * 0.148 * s),
        ]
        self.add_tube(spout, [0.020 * s, 0.015 * s, 0.011 * s], role, segs=8)
        # Handle (-dir)
        handle = [
            (gx - ca * 0.075 * s, gy + 0.126 * s, gz - sa * 0.075 * s),
            (gx - ca * 0.138 * s, gy + 0.095 * s, gz - sa * 0.138 * s),
            (gx - ca * 0.128 * s, gy + 0.058 * s, gz - sa * 0.128 * s),
            (gx - ca * 0.072 * s, gy + 0.055 * s, gz - sa * 0.072 * s),
        ]
        self.add_tube(handle, 0.011 * s, role, segs=6)

    def add_potted_plant(self, base_pos, pot_role="ceramic_a", scale=1.0, flower=True):
        gx, gy, gz = base_pos
        s = scale
        self.add_cyl((gx, gy + 0.055 * s, gz), 0.052 * s, 0.070 * s, 0.11 * s, pot_role, segs=12)
        self.add_cyl((gx, gy + 0.108 * s, gz), 0.075 * s, 0.075 * s, 0.022 * s, pot_role, segs=12)
        self.add_cyl((gx, gy + 0.110 * s, gz), 0.062 * s, 0.062 * s, 0.016 * s, "soil_dry_dark", segs=10)
        # Plump rounded leaves cluster
        for i in range(5):
            ang = 2.0 * math.pi * i / 5.0
            ox = math.cos(ang) * 0.042 * s
            oz = math.sin(ang) * 0.042 * s
            self.add_sphere(
                (gx + ox, gy + 0.148 * s, gz + oz),
                (0.048 * s, 0.036 * s, 0.048 * s),
                "leaf", u=10, v=8,
            )
        self.add_sphere((gx, gy + 0.172 * s, gz), (0.044 * s, 0.040 * s, 0.044 * s), "leaf", u=10, v=8)
        if flower:
            self.add_flower((gx + 0.018 * s, gy + 0.212 * s, gz + 0.012 * s), "blossom", scale=0.85 * s)

    def add_flower(self, center, petal_role="blossom", center_role="wheat_gold", scale=1.0):
        gx, gy, gz = center
        self.add_sphere((gx, gy, gz), (0.020 * scale, 0.015 * scale, 0.020 * scale), center_role, u=8, v=6)
        for i in range(5):
            ang = 2.0 * math.pi * i / 5.0
            ox = math.cos(ang) * 0.030 * scale
            oz = math.sin(ang) * 0.030 * scale
            self.add_sphere((gx + ox, gy, gz + oz), (0.022 * scale, 0.012 * scale, 0.022 * scale), petal_role, u=8, v=6)

    def add_pleated_lamp(self, base_pos, scale=1.0):
        """Cute ACNH bedside / desk lamp with ceramic base, brass neck & glowing Lantern shade."""
        gx, gy, gz = base_pos
        s = scale
        self.add_cyl((gx, gy + 0.012 * s, gz), 0.064 * s, 0.056 * s, 0.024 * s, "metal", segs=14)
        self.add_sphere((gx, gy + 0.075 * s, gz), (0.058 * s, 0.062 * s, 0.058 * s), "ceramic_a", u=14, v=10)
        self.add_cyl((gx, gy + 0.155 * s, gz), 0.014 * s, 0.012 * s, 0.095 * s, "metal", segs=10)
        # Warm glowing pleated Lantern shade
        self.add_cyl((gx, gy + 0.255 * s, gz), 0.118 * s, 0.068 * s, 0.145 * s, "Lantern", segs=14)
        self.add_cyl((gx, gy + 0.330 * s, gz), 0.070 * s, 0.070 * s, 0.014 * s, "metal", segs=14)
        self.add_sphere((gx, gy + 0.348 * s, gz), (0.016 * s, 0.016 * s, 0.016 * s), "metal", u=10, v=6)

    def add_wicker_basket(self, base_pos, size=(0.36, 0.20, 0.28)):
        gx, gy, gz = base_pos
        w, h, d = size
        self.add_box((gx, gy + h * 0.5, gz), (w, h, d), "wicker", bevel=0.028, segs=2)
        # Rim trim + cute side handles
        self.add_box((gx, gy + h - 0.016, gz), (w + 0.024, 0.032, d + 0.024), "wicker", bevel=0.010, segs=2, shade=0.92)
        for sx in (-1, 1):
            self.add_tube(
                [(gx + sx * (w * 0.48), gy + h * 0.72, gz - 0.045),
                 (gx + sx * (w * 0.55), gy + h * 0.85, gz),
                 (gx + sx * (w * 0.48), gy + h * 0.72, gz + 0.045)],
                0.012, "wicker", segs=6,
            )
        # Folded cloth peeking over top
        self.add_cushion((gx - 0.03, gy + h + 0.015, gz), (w * 0.72, 0.055, d * 0.68), "fabric_alt", puff=0.020, segs=2)

    def add_cottage_chair(self, pos, yaw=0.0, scale=1.0):
        """Reusable curved-back cottage chair rotated around Godot +Y."""
        cx, cy, cz = pos
        ca, sa = math.cos(yaw), math.sin(yaw)

        def lp(lx, ly, lz):
            rx = lx * ca + lz * sa
            rz = -lx * sa + lz * ca
            return (cx + rx * scale, cy + ly * scale, cz + rz * scale)

        rot = (0.0, yaw, 0.0)
        # 4 turned legs
        for lx in (-0.175, 0.175):
            for lz in (-0.175, 0.175):
                px, _, pz = lp(lx, 0.0, lz)
                self.add_turned_leg(px, pz, 0.36 * scale, 0.018 * scale, 0.024 * scale, "wood_trim", ferrule=False)
        # Wooden seat base + plump cushion (seat top ~0.41m)
        self.add_box(lp(0.0, 0.365, 0.0), (0.42 * scale, 0.048 * scale, 0.41 * scale), "wood_main", rot=rot, bevel=0.016, segs=2)
        self.add_cushion(lp(0.0, 0.402, 0.01), (0.37 * scale, 0.055 * scale, 0.36 * scale), "fabric_alt", rot=rot, puff=0.022, segs=2)
        # 2 tall backrest stiles + curved arched top rail + 3 vertical spindles
        for lx in (-0.175, 0.175):
            self.add_cyl(lp(lx, 0.59, -0.185), 0.020 * scale, 0.018 * scale, 0.44 * scale, "wood_main", segs=10)
            self.add_sphere(lp(lx, 0.82, -0.185), (0.023 * scale, 0.023 * scale, 0.023 * scale), "metal", u=8, v=6)
        self.add_box(lp(0.0, 0.77, -0.185), (0.39 * scale, 0.075 * scale, 0.036 * scale), "wood_main", rot=rot, bevel=0.014, segs=2)
        self.add_box(lp(0.0, 0.56, -0.185), (0.35 * scale, 0.036 * scale, 0.026 * scale), "wood_trim", rot=rot, bevel=0.008, segs=1)
        for lx in (-0.09, 0.0, 0.09):
            self.add_cyl(lp(lx, 0.60, -0.185), 0.011 * scale, 0.011 * scale, 0.34 * scale, "wood_light", segs=8)

    def build_object(self, center_xz=True, ground_y=True):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)

        # Normalize origin strictly to bottom-center (0, 0, 0)
        xs = [v.co.x for v in self.bm.verts]
        ys = [v.co.y for v in self.bm.verts]
        zs = [v.co.z for v in self.bm.verts]
        dx = -0.5 * (min(xs) + max(xs)) if center_xz else 0.0
        dy = -0.5 * (min(ys) + max(ys)) if center_xz else 0.0
        dz = -min(zs) if ground_y else 0.0
        if abs(dx) > 1e-6 or abs(dy) > 1e-6 or abs(dz) > 1e-6:
            shift = Vector((dx, dy, dz))
            for v in self.bm.verts:
                v.co += shift

        mat_order = []
        for f in self.bm.faces:
            mn = self.face_mats.get(f, "Pigment")
            if mn not in mat_order:
                mat_order.append(mn)
        mat_idx = {mn: i for i, mn in enumerate(mat_order)}

        if not self.bm.loops.layers.uv:
            self.bm.loops.layers.uv.new("UVMap")
        uv_layer = self.bm.loops.layers.uv.verify()
        color_layer = self.bm.loops.layers.color.new("Color")

        max_z = max(0.05, max(v.co.z for v in self.bm.verts))
        for f in self.bm.faces:
            f.material_index = mat_idx[self.face_mats.get(f, "Pigment")]
            col = self.face_colors.get(f, (1.0, 1.0, 1.0, 1.0))
            # Soft ACNH-like directional top highlight + very subtle floor contact AO
            t_norm = max(0.0, min(1.0, (f.normal.z + 1.0) * 0.5))
            dir_shade = 0.87 + 0.16 * t_norm
            fc_z = f.calc_center_median().z
            ao = 0.94 + 0.06 * min(1.0, fc_z / min(0.35, max_z))
            shade = dir_shade * ao
            shaded = (
                min(1.0, col[0] * shade),
                min(1.0, col[1] * shade),
                min(1.0, col[2] * shade),
                1.0,
            )
            for loop in f.loops:
                co = loop.vert.co
                loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.y * 0.5 + 0.5)
                loop[color_layer] = shaded

        mesh = bpy.data.meshes.new(self.name + "_Mesh")
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mn in mat_order:
            mesh.materials.append(vk.get_material(mn))

        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def export_v_glb(filename, obj):
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_animations=False,
        export_materials="EXPORT",
        export_attributes=True,
    )
    bpy.context.view_layer.update()
    xs = [(obj.matrix_world @ v.co).x for v in obj.data.vertices]
    ys = [(obj.matrix_world @ v.co).y for v in obj.data.vertices]
    zs = [(obj.matrix_world @ v.co).z for v in obj.data.vertices]
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    mats = sorted(m.name for m in obj.data.materials)
    return (
        max(xs) - min(xs),
        max(zs) - min(zs),
        max(ys) - min(ys),
        min(zs),
        0.5 * (min(xs) + max(xs)),
        0.5 * (min(ys) + max(ys)),
        tris,
        mats,
    )


# =============================================================================
# 1. ac_cottage_bed_<color>.glb (bed zone <= 2.00 x 1.10 x 2.08m)
# =============================================================================
def build_cottage_bed(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_CottageBed_{color_key}", theme)

    # Bed centered around X=-0.24, matching nightstand at X=+0.66 -> total width ~1.84m
    bx = -0.22
    # 4 turned bed posts with brass finials (width 1.32m, depth 1.94m)
    for sx in (-0.64, 0.64):
        b.add_turned_leg(bx + sx, -0.92, 0.96, 0.044, 0.052, "wood_main", ferrule=True)
        b.add_sphere((bx + sx, 0.99, -0.92), (0.056, 0.056, 0.056), "metal", u=12, v=8)
        b.add_turned_leg(bx + sx, 0.92, 0.62, 0.044, 0.050, "wood_main", ferrule=True)
        b.add_sphere((bx + sx, 0.65, 0.92), (0.048, 0.048, 0.048), "metal", u=12, v=8)

    # Chunky beveled frame rails + headboard with arched crown & carved recessed panel
    b.add_box((bx, 0.24, 0.0), (1.32, 0.22, 1.88), "wood_trim", bevel=0.024, segs=3)
    b.add_box((bx, 0.64, -0.92), (1.24, 0.44, 0.08), "wood_main", bevel=0.020, segs=2)
    b.add_arch_crown((bx, 0.80, -0.92), 1.18, 0.20, 0.075, "wood_main", segs=16)
    b.add_box((bx, 0.67, -0.875), (1.02, 0.28, 0.026), "wood_light", bevel=0.010, segs=2)
    # Clover/petal decorative wood relief emblem on headboard
    for ang in (0, math.pi * 0.5, math.pi, math.pi * 1.5):
        b.add_sphere(
            (bx + math.cos(ang) * 0.036, 0.78 + math.sin(ang) * 0.036, -0.858),
            (0.028, 0.028, 0.014), "metal", u=8, v=6,
        )
    # Footboard panel with recessed inlay
    b.add_box((bx, 0.39, 0.92), (1.24, 0.32, 0.075), "wood_main", bevel=0.018, segs=2)
    b.add_box((bx, 0.41, 0.955), (1.02, 0.16, 0.022), "wood_light", bevel=0.008, segs=1)

    # Plush mattress + layered quilt + proud turned-down sheet + raised accent runner (strictly separated Y tops!)
    b.add_cushion((bx, 0.365, 0.0), (1.22, 0.19, 1.76), "fabric_main", puff=0.044, segs=3)      # top Y = 0.460
    b.add_cushion((bx, 0.415, 0.17), (1.28, 0.18, 1.32), "fabric_alt", puff=0.052, segs=3)      # top Y = 0.505
    b.add_cushion((bx, 0.483, -0.35), (1.27, 0.09, 0.25), "fabric_main", puff=0.032, segs=3)    # top Y = 0.528
    # Decorative raised knit throw blanket folded at bed foot (top Y = 0.534, cleanly clears quilt by 2.9cm!)
    b.add_cushion((bx, 0.474, 0.56), (1.31, 0.12, 0.30), "fabric_accent", puff=0.034, segs=3)   # top Y = 0.534

    # 2 plump pillows + 1 cute center bolster pillow
    for sx in (-0.30, 0.30):
        b.add_sphere((bx + sx, 0.53, -0.66), (0.28, 0.11, 0.19), "fabric_main", u=14, v=10, rot=(0.24, 0, sx * -0.10))
    b.add_cyl((bx, 0.54, -0.47), 0.078, 0.078, 0.42, "fabric_accent", segs=14, rot=(0, 0, math.pi * 0.5))

    # Matching Cottage Nightstand on the right (nx = +0.72, nz = -0.66)
    nx, nz = 0.70, -0.66
    for lx in (-0.18, 0.18):
        for lz in (-0.17, 0.17):
            b.add_turned_leg(nx + lx, nz + lz, 0.14, 0.020, 0.026, "wood_trim", ferrule=False)
    b.add_box((nx, 0.35, nz), (0.44, 0.42, 0.42), "wood_main", bevel=0.018, segs=2)
    b.add_box((nx, 0.57, nz), (0.48, 0.045, 0.46), "wood_light", bevel=0.015, segs=2)
    # 2 cozy paneled drawers
    for dy in (0.43, 0.25):
        b.add_box((nx, dy, nz + 0.205), (0.36, 0.14, 0.028), "wood_light", bevel=0.009, segs=2)
        b.add_knob((nx, dy, nz + 0.228), r=0.016)
    # Pleated glowing Lantern bedside lamp + tiny paperback book on nightstand top (Y=0.592)
    b.add_pleated_lamp((nx - 0.03, 0.592, nz - 0.03), scale=0.95)
    b.add_book((nx + 0.13, 0.610, nz + 0.10), (0.14, 0.032, 0.18), "book_a", rot=(0, 0.22, 0))

    obj = b.build_object()
    return export_v_glb(f"ac_cottage_bed_{color_key}.glb", obj)


# =============================================================================
# 2. ac_cottage_sofa_<color>.glb (sofa zone <= 1.95 x 0.95 x 1.05m)
# =============================================================================
def build_cottage_sofa(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_CottageSofa_{color_key}", theme)

    # 4 sturdy turned wooden legs
    for sx in (-0.74, 0.74):
        for sz in (-0.31, 0.31):
            b.add_turned_leg(sx, sz, 0.16, 0.026, 0.034, "wood_trim", ferrule=True)

    # Chunky wrap-around wooden cottage sofa base & curved armrests
    b.add_box((0.0, 0.22, 0.0), (1.68, 0.14, 0.78), "wood_main", bevel=0.024, segs=3)
    b.add_box((0.0, 0.54, -0.35), (1.68, 0.58, 0.12), "wood_main", bevel=0.026, segs=3)
    # Soft arched wooden crest on sofa backrest
    b.add_arch_crown((0.0, 0.76, -0.35), 1.48, 0.11, 0.095, "wood_light", segs=16)

    # Left & Right sculpted wooden armrests with padded caps
    for sx in (-0.80, 0.80):
        b.add_box((sx, 0.42, 0.02), (0.14, 0.34, 0.76), "wood_main", bevel=0.028, segs=3)
        b.add_cyl((sx, 0.58, 0.02), 0.072, 0.072, 0.76, "wood_light", segs=14, rot=(math.pi * 0.5, 0, 0))

    # 2 deep plump seat cushions (seat top ~0.39m)
    for sx in (-0.365, 0.365):
        b.add_cushion((sx, 0.335, 0.06), (0.71, 0.15, 0.66), "fabric_main", puff=0.048, segs=3)
        # Cute recessed tufted fabric button pair
        for bx in (-0.14, 0.14):
            b.add_sphere((sx + bx, 0.408, 0.05), (0.020, 0.009, 0.020), "fabric_accent", u=10, v=6)

    # 2 plump rounded back cushions
    for sx in (-0.365, 0.365):
        b.add_cushion((sx, 0.57, -0.20), (0.70, 0.37, 0.19), "fabric_main", rot=(-0.12, 0, 0), puff=0.055, segs=3)
        b.add_sphere((sx, 0.58, -0.105), (0.024, 0.024, 0.012), "fabric_accent", u=10, v=6)

    # 2 cheerful tilted accent throw pillows tucked into corners
    b.add_cushion((-0.57, 0.51, -0.02), (0.28, 0.27, 0.12), "fabric_alt", rot=(-0.22, 0.42, 0.16), puff=0.042, segs=3)
    b.add_cushion((0.56, 0.50, -0.01), (0.26, 0.25, 0.12), "fabric_accent", rot=(-0.20, -0.38, -0.14), puff=0.040, segs=3)

    # Cozy folded knit throw blanket draped smoothly over the right armrest (proud of wood cap)
    b.add_cushion((0.805, 0.625, 0.10), (0.20, 0.072, 0.38), "fabric_alt", puff=0.026, segs=3)
    b.add_cushion((0.885, 0.44, 0.10), (0.068, 0.35, 0.37), "fabric_alt", puff=0.022, segs=3)
    b.add_cushion((0.722, 0.48, 0.10), (0.064, 0.22, 0.37), "fabric_alt", puff=0.020, segs=3)
    # Contrasting stripe near bottom edge of draped throw
    b.add_box((0.905, 0.32, 0.10), (0.040, 0.048, 0.36), "fabric_accent", bevel=0.010, segs=2)

    obj = b.build_object()
    return export_v_glb(f"ac_cottage_sofa_{color_key}.glb", obj)


# =============================================================================
# 3. ac_cottage_desk_<color>.glb (desk zone <= 1.55 x 1.60 x 1.15m)
# =============================================================================
def build_cottage_desk(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_CottageDesk_{color_key}", theme)

    # Desk positioned toward -Z, curved cottage chair tucked toward +Z
    dz = -0.14
    # Left drawer pedestal (X = -0.49) & right open bookshelf pedestal (X = +0.49)
    for sx in (-0.64, -0.32, 0.32, 0.64):
        for lz in (-0.28, 0.28):
            b.add_turned_leg(sx, dz + lz, 0.12, 0.018, 0.024, "wood_trim", ferrule=False)

    # Left drawer cabinet
    b.add_box((-0.48, 0.38, dz), (0.38, 0.54, 0.60), "wood_main", bevel=0.016, segs=2)
    for dy in (0.51, 0.27):
        b.add_box((-0.48, dy, dz + 0.295), (0.31, 0.19, 0.028), "wood_light", bevel=0.009, segs=2)
        b.add_knob((-0.48, dy, dz + 0.318), r=0.016)

    # Right open cubby pedestal with 2 shelves + colorful leaning books!
    b.add_box((0.48, 0.38, dz - 0.28), (0.38, 0.54, 0.04), "wood_trim", bevel=0.008, segs=1)
    for sx in (0.31, 0.65):
        b.add_box((sx, 0.38, dz), (0.042, 0.54, 0.60), "wood_main", bevel=0.010, segs=2)
    for sy in (0.14, 0.39):
        b.add_box((0.48, sy, dz), (0.34, 0.036, 0.56), "wood_light", bevel=0.008, segs=1)
    # Stacked books on cubby shelves
    b.add_book((0.41, 0.24, dz + 0.04), (0.048, 0.17, 0.22), "book_a", rot=(0, 0, 0.04))
    b.add_book((0.47, 0.23, dz + 0.03), (0.044, 0.16, 0.21), "book_b", rot=(0, 0, 0.02))
    b.add_book((0.54, 0.22, dz + 0.04), (0.042, 0.15, 0.20), "fabric_accent", rot=(0, 0, -0.18))
    b.add_wicker_basket((0.48, 0.41, dz + 0.02), size=(0.26, 0.15, 0.28))

    # Wide center knee-well drawer & chunky beveled desktop (Y = 0.68m)
    b.add_box((0.0, 0.59, dz), (0.62, 0.11, 0.54), "wood_trim", bevel=0.012, segs=2)
    b.add_box((0.0, 0.59, dz + 0.275), (0.54, 0.085, 0.024), "wood_light", bevel=0.008, segs=2)
    b.add_knob((0.0, 0.59, dz + 0.298), r=0.015)
    b.add_box((0.0, 0.675, dz), (1.42, 0.060, 0.68), "wood_light", bevel=0.020, segs=3)
    # Cute low wooden rear rail + mini shelf riser along back edge
    b.add_box((0.0, 0.76, dz - 0.29), (1.36, 0.14, 0.045), "wood_main", bevel=0.012, segs=2)
    b.add_box((-0.02, 0.84, dz - 0.24), (0.64, 0.032, 0.16), "wood_light", bevel=0.010, segs=2)
    for sx in (-0.28, 0.24):
        b.add_box((sx, 0.76, dz - 0.24), (0.036, 0.14, 0.15), "wood_trim", bevel=0.008, segs=1)

    # Desktop ACNH storytelling props (surface Y = 0.705m):
    # 1) Warm pleated Lantern desk lamp on left
    b.add_pleated_lamp((-0.52, 0.705, dz - 0.10), scale=1.08)
    # 2) Open illustrated sketchbook & desk mat in center
    b.add_box((0.0, 0.710, dz + 0.08), (0.52, 0.012, 0.34), "fabric_alt", bevel=0.004, segs=1)
    b.add_box((-0.08, 0.722, dz + 0.08), (0.16, 0.018, 0.22), "ivory", rot=(0, 0.06, 0), bevel=0.004, segs=1)
    b.add_box((0.08, 0.722, dz + 0.08), (0.16, 0.018, 0.22), "ivory", rot=(0, -0.06, 0), bevel=0.004, segs=1)
    # 3) Ceramic mug + wooden pen cup with colored pencils
    b.add_mug((0.36, 0.705, dz + 0.14), role="ceramic_a", scale=1.0, yaw=0.6)
    b.add_cyl((0.34, 0.755, dz - 0.12), 0.036, 0.040, 0.10, "ceramic_b", segs=12)
    for px, pz, pr, pc in [(0.33, dz - 0.12, 0.18, "fabric_accent"), (0.35, dz - 0.11, -0.14, "book_a"), (0.34, dz - 0.13, 0.08, "book_b")]:
        b.add_cyl((px, 0.815, pz), 0.006, 0.005, 0.13, pc, segs=6, rot=(pr * 0.5, 0, pr))
    # 4) Potted plant on right corner + mini books on upper riser
    b.add_potted_plant((0.54, 0.705, dz - 0.08), pot_role="ceramic_a", scale=0.95, flower=True)
    b.add_book((-0.16, 0.92, dz - 0.24), (0.042, 0.14, 0.12), "book_a")
    b.add_book((-0.11, 0.91, dz - 0.24), (0.038, 0.13, 0.12), "book_b")
    b.add_book((0.12, 0.875, dz - 0.24), (0.16, 0.038, 0.12), "fabric_accent", rot=(0, 0.12, 0))

    # Matching cottage chair tucked nicely facing the desk (rot Y = pi so backrest is at +Z)
    b.add_cottage_chair((0.0, 0.0, dz + 0.42), yaw=math.pi + 0.08, scale=0.98)

    obj = b.build_object()
    return export_v_glb(f"ac_cottage_desk_{color_key}.glb", obj)


# =============================================================================
# 4. ac_cottage_cupboard_<color>.glb (fridge zone <= 1.72 x 1.75 x 1.25m)
# =============================================================================
def build_cottage_cupboard(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_CottageCupboard_{color_key}", theme)

    # 4 chunky feet + lower sideboard cabinet (width 1.44m, depth 0.68m, counter Y=0.76m)
    for sx in (-0.64, 0.64):
        for sz in (-0.27, 0.27):
            b.add_turned_leg(sx, sz, 0.10, 0.028, 0.034, "wood_trim", ferrule=False)

    b.add_box((0.0, 0.42, 0.0), (1.42, 0.64, 0.64), "wood_main", bevel=0.020, segs=2)
    # 2 upper drawers + 2 lower paneled cupboard doors
    for sx in (-0.33, 0.33):
        b.add_box((sx, 0.62, 0.318), (0.61, 0.14, 0.030), "wood_light", bevel=0.009, segs=2)
        b.add_knob((sx, 0.62, 0.342), r=0.017)
        b.add_box((sx, 0.32, 0.318), (0.61, 0.39, 0.030), "wood_light", bevel=0.010, segs=2)
        b.add_box((sx, 0.32, 0.334), (0.48, 0.27, 0.014), "wood_main", bevel=0.006, segs=1)
        b.add_knob((sx - (0.21 if sx > 0 else -0.21), 0.36, 0.348), r=0.016)

    # Thick overhanging counter slab (Y = 0.765m)
    b.add_box((0.0, 0.755, 0.01), (1.48, 0.056, 0.70), "wood_light", bevel=0.018, segs=3)

    # Upper recessed hutch (depth 0.38m sitting along rear Z=-0.15, rising to Y=1.64m)
    hz = -0.15
    # Backboard & side panels & interior shelves (so you see real dishes through glass!)
    b.add_box((0.0, 1.18, hz - 0.17), (1.34, 0.84, 0.04), "wood_trim", bevel=0.008, segs=1, shade=0.92)
    for sx in (-0.65, 0.65):
        b.add_box((sx, 1.18, hz), (0.055, 0.84, 0.38), "wood_main", bevel=0.012, segs=2)
    # Center divider & middle interior shelf
    b.add_box((0.0, 1.18, hz - 0.02), (0.042, 0.82, 0.32), "wood_main", bevel=0.008, segs=1)
    b.add_box((0.0, 1.18, hz - 0.02), (1.28, 0.036, 0.32), "wood_light", bevel=0.008, segs=1)
    # Stepped cornice crown & cute scalloped crest
    b.add_box((0.0, 1.60, hz + 0.01), (1.44, 0.068, 0.44), "wood_main", bevel=0.018, segs=2)
    b.add_arch_crown((0.0, 1.62, hz + 0.02), 0.74, 0.08, 0.06, "wood_light", segs=12)

    # Interior dishes inside upper hutch (2x2 cubbies!)
    # Top-left: stacked ceramic plates
    for k in range(4):
        b.add_cyl((-0.44, 1.22 + k * 0.024, hz - 0.02), 0.11, 0.13, 0.018, "ceramic_b" if k % 2 == 0 else "ceramic_a", segs=14)
    for k in range(3):
        b.add_cyl((-0.18, 1.22 + k * 0.032, hz - 0.02), 0.065, 0.088, 0.028, "ceramic_a", segs=12)
    # Top-right: colorful jam jars with brass lids
    for jx, jc in [(0.18, "fabric_accent"), (0.34, "blossom"), (0.50, "fabric_alt")]:
        b.add_cyl((jx, 1.28, hz - 0.02), 0.052, 0.052, 0.14, jc, segs=12)
        b.add_cyl((jx, 1.36, hz - 0.02), 0.046, 0.046, 0.024, "metal", segs=12)
    # Bottom-left: mugs on shelf
    b.add_mug((-0.46, 0.785, hz - 0.01), role="ceramic_a", scale=1.05, yaw=0.4)
    b.add_mug((-0.30, 0.785, hz - 0.01), role="ceramic_b", scale=1.05, yaw=-0.5)
    b.add_mug((-0.15, 0.785, hz - 0.01), role="ceramic_a", scale=1.05, yaw=0.2)
    # Bottom-right: wooden canister trio
    for cx, ch, cr in [(0.19, 0.15, "ceramic_b"), (0.35, 0.18, "ceramic_a"), (0.51, 0.13, "wicker")]:
        b.add_cyl((cx, 0.785 + ch * 0.5, hz - 0.02), 0.055, 0.055, ch, cr, segs=12)
        b.add_sphere((cx, 0.785 + ch + 0.012, hz - 0.02), (0.020, 0.016, 0.020), "wood_trim", u=8, v=6)

    # Framed translucent GreenhousePane upper cabinet doors so dishes & jam jars shine through!
    gz_door = hz + 0.182
    for side in (-1, 1):
        cx_d = side * 0.32
        # Clear translucent glass pane (standard valley_kit GreenhousePane material)
        b.add_box((cx_d, 1.18, gz_door - 0.004), (0.54, 0.72, 0.010), "GreenhousePane", bevel=0.0, segs=1, smooth=False)
        # Wooden door frame rails & stiles
        b.add_box((cx_d, 1.54, gz_door), (0.60, 0.048, 0.028), "wood_light", bevel=0.008, segs=1)
        b.add_box((cx_d, 0.82, gz_door), (0.60, 0.048, 0.028), "wood_light", bevel=0.008, segs=1)
        b.add_box((cx_d - 0.28, 1.18, gz_door), (0.048, 0.76, 0.028), "wood_light", bevel=0.008, segs=1)
        b.add_box((cx_d + 0.28, 1.18, gz_door), (0.048, 0.76, 0.028), "wood_light", bevel=0.008, segs=1)
        # Cross muntin bar
        b.add_box((cx_d, 1.18, gz_door + 0.004), (0.54, 0.024, 0.018), "wood_light", bevel=0.004, segs=1)
        b.add_knob((cx_d - side * 0.22, 1.12, gz_door + 0.024), r=0.015)

    # Countertop afternoon tea & translucent glass cake dome display (front shelf Y=0.783m, Z=+0.17m)
    b.add_teapot((-0.44, 0.783, 0.18), role="ceramic_a", scale=1.05, yaw=0.35)
    # 2 cups on saucers
    for tx in (-0.14, 0.04):
        b.add_cyl((tx, 0.790, 0.20), 0.056, 0.068, 0.014, "ceramic_b", segs=12)
        b.add_mug((tx, 0.796, 0.20), role="ceramic_b", scale=0.88, yaw=-0.4)
    # Cake stand with frosted layer cake & clear GreenhousePane dome on right!
    b.add_cyl((0.40, 0.815, 0.18), 0.055, 0.045, 0.064, "ceramic_b", segs=14)
    b.add_cyl((0.40, 0.855, 0.18), 0.155, 0.165, 0.022, "ceramic_b", segs=18)
    b.add_cyl((0.40, 0.915, 0.18), 0.115, 0.115, 0.10, "ivory", segs=16)
    b.add_cyl((0.40, 0.962, 0.18), 0.118, 0.112, 0.028, "blossom", segs=16)
    for k in range(5):
        ang = 2.0 * math.pi * k / 5.0
        b.add_sphere((0.40 + math.cos(ang) * 0.072, 0.985, 0.18 + math.sin(ang) * 0.072), (0.018, 0.018, 0.018), "fabric_accent", u=8, v=6)
    b.add_sphere((0.40, 0.96, 0.18), (0.142, 0.125, 0.142), "GreenhousePane", u=16, v=10)
    b.add_sphere((0.40, 1.092, 0.18), (0.020, 0.020, 0.020), "metal", u=10, v=8)

    obj = b.build_object()
    return export_v_glb(f"ac_cottage_cupboard_{color_key}.glb", obj)


# =============================================================================
# 5. ac_cottage_wardrobe_<color>.glb (decor zone <= 1.30 x 1.75 x 0.60m)
# =============================================================================
def build_cottage_wardrobe(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_CottageWardrobe_{color_key}", theme)

    # 4 turned feet + tall paneled wardrobe body (W=1.14m, D=0.52m, top=1.44m + basket -> 1.66m)
    for sx in (-0.48, 0.48):
        for sz in (-0.19, 0.19):
            b.add_turned_leg(sx, sz, 0.11, 0.026, 0.032, "wood_trim", ferrule=True)

    b.add_box((0.0, 0.76, 0.0), (1.12, 1.32, 0.48), "wood_main", bevel=0.020, segs=3)
    # Bottom wide storage drawer
    b.add_box((0.0, 0.25, 0.238), (0.98, 0.22, 0.032), "wood_light", bevel=0.010, segs=2)
    for sx in (-0.28, 0.28):
        b.add_knob((sx, 0.25, 0.264), r=0.018)

    # Double tall wardrobe doors with recessed molding panels & subtle brass handles
    for sx in (-0.255, 0.255):
        b.add_box((sx, 0.88, 0.238), (0.48, 0.96, 0.032), "wood_light", bevel=0.010, segs=2)
        # Upper & lower inset decorative panels
        b.add_box((sx, 1.12, 0.255), (0.35, 0.36, 0.014), "wood_main", bevel=0.006, segs=1)
        b.add_box((sx, 0.66, 0.255), (0.35, 0.38, 0.014), "wood_main", bevel=0.006, segs=1)
        # Cute brass diamond accent on upper door panel
        b.add_box((sx, 1.12, 0.266), (0.075, 0.075, 0.010), "metal", rot=(0, 0, math.pi * 0.25), bevel=0.003, segs=1)
        # Door handle near center
        b.add_cyl((sx - (0.19 if sx > 0 else -0.19), 0.88, 0.268), 0.012, 0.012, 0.11, "metal", segs=10)

    # Side decorative paneling so 3/4 view looks super rich
    for sx in (-0.562, 0.562):
        b.add_box((sx, 0.78, 0.0), (0.018, 1.06, 0.34), "wood_light", bevel=0.006, segs=1)

    # Crown cornice & top-mounted cozy cottage props (top Y=1.45m)
    b.add_box((0.0, 1.43, 0.01), (1.18, 0.064, 0.54), "wood_trim", bevel=0.018, segs=2)
    # 1) Woven rattan storage basket on left
    b.add_wicker_basket((-0.26, 1.46, 0.0), size=(0.40, 0.18, 0.32))
    # 2) Folded soft towel stack in middle-right
    b.add_cushion((0.15, 1.495, 0.02), (0.28, 0.070, 0.26), "fabric_main", puff=0.024, segs=2)
    b.add_cushion((0.15, 1.560, 0.01), (0.26, 0.065, 0.24), "fabric_accent", puff=0.022, segs=2)
    # 3) Mini potted trailing ivy spilling softly over right corner
    b.add_potted_plant((0.43, 1.46, 0.02), pot_role="ceramic_a", scale=0.88, flower=False)
    for k in range(5):
        vy = 1.56 - k * 0.065
        vx = 0.50 + math.sin(k * 0.9) * 0.025 + k * 0.018
        vz = 0.14 + k * 0.028
        b.add_sphere((vx, vy, vz), (0.032, 0.024, 0.028), "leaf", u=8, v=6)

    obj = b.build_object()
    return export_v_glb(f"ac_cottage_wardrobe_{color_key}.glb", obj)


# =============================================================================
# 6. ac_cottage_tea_set_<color>.glb (feature zone <= 1.95 x 1.65 x 1.20m)
# =============================================================================
def build_cottage_tea_set(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_CottageTeaSet_{color_key}", theme)

    # Turned pedestal round café table (R=0.48m, height=0.66m)
    b.add_cyl((0.0, 0.032, 0.0), 0.26, 0.20, 0.064, "wood_trim", segs=18)
    b.add_cyl((0.0, 0.34, 0.0), 0.072, 0.056, 0.58, "wood_main", segs=16)
    b.add_sphere((0.0, 0.26, 0.0), (0.092, 0.055, 0.092), "wood_light", u=14, v=8)
    b.add_sphere((0.0, 0.52, 0.0), (0.082, 0.045, 0.082), "metal", u=14, v=8)
    # Thick soft-beveled round tabletop + draped cloth runner with rounded drape folds
    b.add_cyl((0.0, 0.635, 0.0), 0.47, 0.48, 0.056, "wood_light", segs=24)
    b.add_torus_ring((0.0, 0.635, 0.0), 0.475, 0.024, "wood_main", segs_u=24, segs_v=8)
    b.add_box((0.0, 0.666, 0.0), (0.30, 0.014, 0.90), "fabric_alt", bevel=0.005, segs=2)
    # Smoothly rounded draped hanging runner flaps on front & back of table
    for sz in (-0.465, 0.465):
        b.add_cyl((0.0, 0.652, sz), 0.020, 0.020, 0.30, "fabric_alt", segs=10, rot=(0, 0, math.pi * 0.5))
        b.add_box((0.0, 0.568, sz + (0.016 if sz > 0 else -0.016)), (0.30, 0.16, 0.018), "fabric_alt", bevel=0.007, segs=2)
        b.add_box((0.0, 0.502, sz + (0.020 if sz > 0 else -0.020)), (0.30, 0.026, 0.016), "fabric_accent", bevel=0.005, segs=1)

    # Tabletop afternoon tea goodies (Y = 0.673m):
    # 1) 2-tier brass dessert stand with macarons & tarts in center-back
    b.add_cyl((0.0, 0.78, -0.04), 0.016, 0.012, 0.22, "metal", segs=10)
    b.add_cyl((0.0, 0.73, -0.04), 0.145, 0.155, 0.016, "ceramic_b", segs=16)
    b.add_cyl((0.0, 0.83, -0.04), 0.105, 0.112, 0.015, "ceramic_b", segs=16)
    b.add_sphere((0.0, 0.90, -0.04), (0.020, 0.020, 0.020), "metal", u=10, v=8)
    # Tiny pastries on both tiers
    for i, col in enumerate(["blossom", "fabric_accent", "ceramic_a", "wheat_gold"]):
        ang = i * math.pi * 0.5 + 0.3
        b.add_sphere((math.cos(ang) * 0.088, 0.758, -0.04 + math.sin(ang) * 0.088), (0.032, 0.022, 0.032), col, u=10, v=6)
    for i, col in enumerate(["fabric_accent", "blossom", "fabric_alt"]):
        ang = i * 2.0 * math.pi / 3.0
        b.add_sphere((math.cos(ang) * 0.052, 0.854, -0.04 + math.sin(ang) * 0.052), (0.026, 0.020, 0.026), col, u=10, v=6)

    # 2) Ceramic vase with 3 pastel blooms
    b.add_sphere((0.18, 0.74, -0.18), (0.052, 0.068, 0.052), "ceramic_a", u=12, v=8)
    b.add_cyl((0.18, 0.805, -0.18), 0.026, 0.034, 0.055, "ceramic_a", segs=12)
    for fx, fy, fz, fcol in [(0.15, 0.88, -0.20, "blossom"), (0.21, 0.90, -0.17, "fabric_main"), (0.18, 0.87, -0.14, "fabric_accent")]:
        b.add_tube([(0.18, 0.81, -0.18), (fx, fy, fz)], 0.007, "leaf", segs=6)
        b.add_flower((fx, fy + 0.01, fz), fcol, scale=0.82)

    # 3) Two cozy tea mugs + teapot
    b.add_teapot((-0.22, 0.673, -0.12), role="ceramic_a", scale=0.82, yaw=-0.5)
    b.add_mug((-0.26, 0.673, 0.14), role="ceramic_b", scale=0.92, yaw=-0.4)
    b.add_mug((0.26, 0.673, 0.14), role="ceramic_a", scale=0.92, yaw=2.6)

    # 2 curved-back café chairs flanking left & right angled slightly forward!
    b.add_cottage_chair((-0.66, 0.0, 0.08), yaw=math.pi * 0.5 - 0.30, scale=0.98)
    b.add_cottage_chair((0.66, 0.0, 0.08), yaw=-math.pi * 0.5 + 0.30, scale=0.98)

    obj = b.build_object()
    return export_v_glb(f"ac_cottage_tea_set_{color_key}.glb", obj)


# =============================================================================
# 7. ac_cottage_low_table_<color>.glb (feature zone <= 1.95 x 1.65 x 1.20m)
# =============================================================================
def build_cottage_low_table(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_CottageLowTable_{color_key}", theme)

    # Braided multi-ring oval cozy rug (1.68 x 1.12m, thickness 0.022m)
    b.add_sphere((0.0, 0.014, 0.0), (0.34, 0.014, 0.22), "fabric_main", u=24, v=8)
    for i, (rm, col) in enumerate([
        (0.24, "fabric_main"),
        (0.38, "fabric_alt"),
        (0.50, "fabric_main"),
        (0.60, "fabric_accent"),
        (0.68, "wicker"),
    ]):
        b.add_torus_ring((0.0, 0.018, 0.0), rm, 0.044 if i == 0 else 0.036, col, segs_u=32, segs_v=8, scale_xz=(1.22, 0.80))

    # Chunky low cottage coffee table (0.98 x 0.40 x 0.60m) with lower shelf
    for sx in (-0.39, 0.39):
        for sz in (-0.21, 0.21):
            b.add_turned_leg(sx, sz, 0.36, 0.022, 0.032, "wood_trim", ferrule=True)
    b.add_box((0.0, 0.16, 0.0), (0.86, 0.034, 0.48), "wood_main", bevel=0.012, segs=2)
    b.add_box((0.0, 0.38, 0.0), (0.98, 0.056, 0.60), "wood_light", bevel=0.024, segs=3)
    # Book tucked on lower shelf
    b.add_book((-0.18, 0.195, 0.04), (0.24, 0.036, 0.18), "book_a", rot=(0, 0.18, 0))
    b.add_book((0.16, 0.195, -0.02), (0.22, 0.032, 0.17), "book_b", rot=(0, -0.14, 0))

    # Tabletop wooden tea tray + teapot + cookies plate + open magazine (Y = 0.408m)
    b.add_box((-0.16, 0.420, -0.02), (0.44, 0.024, 0.34), "wood_main", bevel=0.008, segs=2)
    b.add_teapot((-0.24, 0.432, -0.04), role="ceramic_a", scale=0.86, yaw=0.25)
    b.add_mug((-0.04, 0.432, 0.05), role="ceramic_b", scale=0.85, yaw=-0.5)
    b.add_mug((-0.06, 0.432, -0.10), role="ceramic_a", scale=0.85, yaw=0.4)
    # Cookie plate + cookies + mini succulent on right side of table
    b.add_cyl((0.24, 0.416, 0.09), 0.088, 0.102, 0.016, "ceramic_b", segs=16)
    for ox, oz in [(-0.03, 0.02), (0.03, 0.01), (0.0, -0.03)]:
        b.add_cyl((0.24 + ox, 0.432, 0.09 + oz), 0.026, 0.024, 0.016, "wicker", segs=10)
    b.add_potted_plant((0.28, 0.408, -0.13), pot_role="ceramic_a", scale=0.72, flower=True)

    # 2 plump round tufted floor pouf cushions flanking front/left & right!
    for px, pz, pcol, trim in [(-0.62, 0.16, "fabric_alt", "fabric_accent"), (0.62, 0.16, "fabric_accent", "fabric_main")]:
        b.add_sphere((px, 0.125, pz), (0.22, 0.115, 0.22), pcol, u=16, v=10)
        b.add_torus_ring((px, 0.125, pz), 0.212, 0.018, trim, segs_u=20, segs_v=6)
        b.add_sphere((px, 0.236, pz), (0.026, 0.014, 0.026), trim, u=10, v=6)

    obj = b.build_object()
    return export_v_glb(f"ac_cottage_low_table_{color_key}.glb", obj)


# =============================================================================
# 8. ac_cottage_vanity_<color>.glb (decor/feature <= 1.30 x 1.75 x 0.60m)
# =============================================================================
def build_cottage_vanity(color_key, theme):
    vk.clear_scene()
    b = CozyBuilder(f"AC_CottageVanity_{color_key}", theme)

    # Dressing table along rear (Z=-0.05, width 1.10m, depth 0.44m, height 0.70m -> total depth <= 0.56m!)
    tz = -0.05
    for sx in (-0.47, 0.47):
        for sz in (-0.17, 0.17):
            b.add_turned_leg(sx, tz + sz, 0.67, 0.022, 0.032, "wood_main", ferrule=True)
    # Apron with 3 beveled drawers + knobs
    b.add_box((0.0, 0.60, tz), (1.02, 0.15, 0.40), "wood_main", bevel=0.016, segs=2)
    for sx, dw in [(-0.33, 0.28), (0.0, 0.32), (0.33, 0.28)]:
        b.add_box((sx, 0.60, tz + 0.198), (dw, 0.11, 0.024), "wood_light", bevel=0.008, segs=2)
        b.add_knob((sx, 0.60, tz + 0.218), r=0.015)
    # Soft beveled dressing tabletop (Y = 0.70m)
    b.add_box((0.0, 0.695, tz), (1.12, 0.052, 0.44), "wood_light", bevel=0.018, segs=3)

    # Arched tabletop vanity mirror resting on back edge (single seamless arched frame & mirror glass!)
    mz = tz - 0.15
    for sx in (-0.28, 0.28):
        b.add_cyl((sx, 0.80, mz), 0.024, 0.020, 0.18, "wood_trim", segs=10)
    b.add_arched_panel((0.0, 0.78, mz), 0.62, 0.42, 0.22, 0.052, "wood_main", segs=18)
    b.add_arched_panel((0.0, 0.83, mz + 0.024), 0.50, 0.35, 0.17, 0.016, "TownGlass", segs=18)
    # Cute brass ribbon crest at top of mirror arch
    b.add_sphere((0.0, 1.43, mz + 0.012), (0.042, 0.028, 0.022), "metal", u=12, v=8)
    for sx in (-0.048, 0.048):
        b.add_sphere((sx, 1.42, mz + 0.012), (0.032, 0.020, 0.016), "fabric_accent", u=10, v=6, rot=(0, 0, sx * -4.0))

    # Vanity tabletop miniature beauty & cozy props (Y = 0.721m):
    # 1) Ribbon jewelry box on left
    b.add_box((-0.38, 0.770, tz + 0.04), (0.18, 0.095, 0.14), "fabric_alt", bevel=0.012, segs=2)
    b.add_box((-0.38, 0.822, tz + 0.04), (0.19, 0.024, 0.15), "fabric_accent", bevel=0.008, segs=2)
    b.add_knob((-0.38, 0.780, tz + 0.115), r=0.013)
    # 2) Perfume bottle + glass atomizer bulb & lotion bottles on right
    b.add_sphere((0.33, 0.768, tz + 0.05), (0.044, 0.048, 0.044), "ceramic_a", u=12, v=8)
    b.add_cyl((0.33, 0.828, tz + 0.05), 0.016, 0.018, 0.034, "metal", segs=10)
    b.add_sphere((0.38, 0.835, tz + 0.05), (0.022, 0.018, 0.022), "blossom", u=10, v=6)
    b.add_cyl((0.44, 0.785, tz - 0.02), 0.028, 0.026, 0.13, "ceramic_b", segs=12)
    b.add_cyl((0.44, 0.858, tz - 0.02), 0.018, 0.018, 0.024, "metal", segs=10)
    # 3) Tiny single-stem ceramic bud vase near left-center
    b.add_sphere((-0.18, 0.765, tz - 0.04), (0.034, 0.044, 0.034), "ceramic_b", u=10, v=8)
    b.add_tube([(-0.18, 0.80, tz - 0.04), (-0.17, 0.89, tz - 0.03)], 0.006, "leaf", segs=6)
    b.add_flower((-0.17, 0.90, tz - 0.03), "blossom", scale=0.80)

    # Matching cushioned round wooden vanity stool tucked snugly into knee-well (total depth ~0.55m <= 0.60m!)
    sz_stool = tz + 0.15
    for i in range(4):
        ang = i * math.pi * 0.5 + math.pi * 0.25
        lx = math.cos(ang) * 0.125
        lz = math.sin(ang) * 0.125
        b.add_turned_leg(lx, sz_stool + lz, 0.36, 0.018, 0.024, "wood_trim", ferrule=False)
    b.add_cyl((0.0, 0.365, sz_stool), 0.170, 0.175, 0.045, "wood_main", segs=18)
    b.add_sphere((0.0, 0.402, sz_stool), (0.168, 0.048, 0.168), "fabric_alt", u=18, v=10)
    b.add_sphere((0.0, 0.448, sz_stool), (0.022, 0.010, 0.022), "fabric_accent", u=10, v=6)

    obj = b.build_object()
    return export_v_glb(f"ac_cottage_vanity_{color_key}.glb", obj)


BUILDERS = [
    ("ac_cottage_bed", "田园手作圆柱床与床头灯", "bed", build_cottage_bed),
    ("ac_cottage_sofa", "松软双人布艺木框沙发", "sofa", build_cottage_sofa),
    ("ac_cottage_desk", "手作双屉书桌与转椅组", "desk", build_cottage_desk),
    ("ac_cottage_cupboard", "玻璃橱门餐边备餐柜", "fridge", build_cottage_cupboard),
    ("ac_cottage_wardrobe", "圆顶雕花衣柜与藤篮组", "decor", build_cottage_wardrobe),
    ("ac_cottage_tea_set", "圆润下午茶圆桌与双椅组", "feature", build_cottage_tea_set),
    ("ac_cottage_low_table", "编织地毯矮茶几与坐垫组", "feature", build_cottage_low_table),
    ("ac_cottage_vanity", "拱形圆镜梳妆台与圆凳", "decor", build_cottage_vanity),
]


def main():
    print("=== Building V-Group ACNH-Style Multi-Colorway Furniture Series (8 x 4 = 32 GLBs) ===")
    total = 0
    for base_name, cn_name, zone, fn in BUILDERS:
        for color_key, theme in COLORWAYS.items():
            w, h, d, miny, cx, cz, tris, mats = fn(color_key, theme)
            total += 1
            if color_key == "natural":
                print(
                    f"[Built V] {base_name:22s} (x4 colors) | zone={zone:7s} | "
                    f"XYZ=({w:.3f}x{h:.3f}x{d:.3f})m | minY={miny:+.4f} ctr=({cx:+.4f},{cz:+.4f}) | "
                    f"tris={tris:5d} | mats={','.join(mats)}"
                )
    print(f"=== Done! Exported {total} GLBs to {OUT_DIR} ===")


if __name__ == "__main__":
    main()

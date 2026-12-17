"""Build the ten Phase 6 venue furniture models with Blender 5.2.

All measurements are in meters. The presentation side is Blender -Y / glTF +Z.
Seat empties mark the center of the usable cushion surface, with local -Y
pointing in the direction the seated character faces before glTF conversion.
"""

from dataclasses import dataclass
import json
from math import asin, atan2, cos, pi, sin, tau
from pathlib import Path
import random
import struct
from tempfile import TemporaryDirectory
import zlib

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


OUT_DIR = Path(__file__).resolve().parents[2] / "assets" / "library" / "furniture"
WHITE = 0xFFF9ED
INK = 0x25364C
BLUE = 0x258DCE
SKY = 0x7DD8F6
GOLD = 0xD5A254
PINK = 0xED92A5
GLASS = 0xCBF5FA

# 5 × 7 lettering designed for the printed props and pixel-art displays.
FONT = {
    "A": "0E11111F111111", "B": "1E11111E11111E", "C": "0E11101010110E",
    "D": "1E11111111111E", "E": "1F10101E10101F", "F": "1F10101E101010",
    "G": "0E11101711110F", "H": "1111111F111111", "I": "0E04040404040E",
    "J": "0702020212120C", "K": "11121418141211", "L": "1010101010101F",
    "M": "111B1515111111", "N": "11191513111111", "O": "0E11111111110E",
    "P": "1E11111E101010", "Q": "0E11111115120D", "R": "1E11111E141211",
    "S": "0F10100E01011E", "T": "1F040404040404", "U": "1111111111110E",
    "V": "11111111110A04", "W": "1111111515150A", "X": "11110A040A1111",
    "Y": "11110A04040404", "Z": "1F01020408101F", "0": "0E11131519110E",
    "1": "040C040404040E", "2": "0E11010204081F", "3": "1E01010601111E",
    "4": "02060A121F0202", "5": "1F10101E01011E", "6": "0608101E11110E",
    "7": "1F010204080808", "8": "0E11110E11110E", "9": "0E11110F01020C",
    "&": "0C12140C15120D", ".": "00000000000C0C", "-": "0000001F000000",
    "/": "01010204081010", ":": "000C0C000C0C00", "+": "0004041F040400",
    "#": "000A1F0A1F0A00", " ": "00000000000000",
}


class Raster:
    def __init__(self, width, height, color):
        self.width, self.height = width, height
        self.data = bytearray(self.rgb(color) * (width * height))

    @staticmethod
    def rgb(color):
        return color.to_bytes(3, "big")

    def pixel(self, x, y, color):
        if 0 <= x < self.width and 0 <= y < self.height:
            i = 3 * (y * self.width + x)
            self.data[i:i + 3] = self.rgb(color)

    def rect(self, x, y, w, h, color):
        left, right = max(x, 0), min(x + w, self.width)
        if left >= right:
            return
        row = self.rgb(color) * (right - left)
        for j in range(max(0, y), min(self.height, y + h)):
            i = 3 * (j * self.width + left)
            self.data[i:i + len(row)] = row

    def ellipse(self, x, y, rx, ry, color):
        for dy in range(-ry, ry + 1):
            dx = int(rx * max(0, 1 - (dy / ry) ** 2) ** .5)
            self.rect(x - dx, y + dy, dx * 2 + 1, 1, color)

    def line(self, a, b, color, width=1):
        steps = max(abs(b[0] - a[0]), abs(b[1] - a[1]), 1)
        for i in range(steps + 1):
            x, y = (round(u + (v - u) * i / steps) for u, v in zip(a, b))
            self.rect(x - width // 2, y - width // 2, width, width, color)

    def polygon(self, points, color):
        edges = list(zip(points, points[1:] + points[:1]))
        for y in range(min(p[1] for p in points), max(p[1] for p in points)):
            hits = sorted(x0 + (y - y0) * (x1 - x0) / (y1 - y0)
                          for (x0, y0), (x1, y1) in edges
                          if min(y0, y1) <= y < max(y0, y1))
            for left, right in zip(hits[::2], hits[1::2]):
                self.rect(round(left), y, round(right) - round(left) + 1, 1, color)

    def text(self, x, y, value, scale, color):
        for i, glyph in enumerate(value.upper()):
            rows = bytes.fromhex(FONT[glyph])
            for j, bits in enumerate(rows):
                for k in range(5):
                    if bits & (16 >> k):
                        self.rect(x + (i * 6 + k) * scale, y + j * scale,
                                  scale, scale, color)

    def frame(self, x, y, w, h, color, weight=1):
        self.rect(x, y, w, weight, color)
        self.rect(x, y + h - weight, w, weight, color)
        self.rect(x, y, weight, h, color)
        self.rect(x + w - weight, y, weight, h, color)

    def png(self):
        def chunk(tag, data):
            return (struct.pack(">I", len(data)) + tag + data
                    + struct.pack(">I", zlib.crc32(tag + data)))
        stride = 3 * self.width
        rows = b"".join(b"\0" + self.data[i:i + stride]
                        for i in range(0, len(self.data), stride))
        header = struct.pack(">2I5B", self.width, self.height, 8, 2, 0, 0, 0)
        return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                + chunk(b"IDAT", zlib.compress(rows, 8)) + chunk(b"IEND", b""))


def make_packed_image(name, raster):
    with TemporaryDirectory(prefix="ba_venue_png_") as directory:
        path = Path(directory) / f"{name}.png"
        path.write_bytes(raster.png())
        image = bpy.data.images.load(str(path), check_existing=False)
        image.pack()
        image.filepath = f"{name}.png"
    return image


def linear_color(color):
    def convert(channel):
        value = channel / 255
        return value / 12.92 if value <= .04045 else ((value + .055) / 1.055) ** 2.4
    return tuple(convert(c) for c in Raster.rgb(color)) + (1,)


def material(name, color, rough=.64, metal=0, alpha=1, glow=0, image=None):
    mat = bpy.data.materials.new(name)
    shader = mat.node_tree.nodes["Principled BSDF"]
    rgba = linear_color(color)
    mat.diffuse_color = (*rgba[:3], alpha)
    shader.inputs["Base Color"].default_value = rgba
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Alpha"].default_value = alpha
    if alpha < 1:
        mat.surface_render_method = "BLENDED"
        mat.use_backface_culling = True
    if glow:
        shader.inputs["Emission Color"].default_value = rgba
        shader.inputs["Emission Strength"].default_value = glow
    if image:
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.image = image
        texture.extension = "EXTEND"
        mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
        if glow:
            mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Emission Color"])
    return mat


def print_mat(name, raster, glow=0, rough=.57):
    return material(name, WHITE, rough=rough, glow=glow,
                    image=make_packed_image(name, raster))


def wood(name, light, dark):
    raster = Raster(256, 96, light)
    rng = random.Random(141)
    a, b = Raster.rgb(light), Raster.rgb(dark)
    for y in range(raster.height):
        for x in range(raster.width):
            drift = 2 * sin(x / 48 + y / 29) + .8 * sin(x / 17 + y / 14)
            grain = (.5 + .5 * sin((y + drift) * 2.25)) ** 8
            flow = .5 + .5 * sin((y + drift) * .59)
            weight = .40 * grain + .27 * flow + rng.random() * .07
            color = bytes(round(p + (q - p) * weight) for p, q in zip(a, b))
            i = (y * raster.width + x) * 3
            raster.data[i:i + 3] = color
    return print_mat(name, raster, rough=.71)


def marble(name, base, vein, size=256):
    raster = Raster(size, size, base)
    a, b = Raster.rgb(base), Raster.rgb(vein)
    for y in range(size):
        for x in range(size):
            flow = x * .57 + y + 18 * sin(x / 35 + y / 66) + 4 * sin((x + y) / 17)
            grain = abs(sin(flow / 13)) ** 25
            wisps = abs(sin(flow / 5.1 + cos(y / 20))) ** 12
            weight = grain * .40 + wisps * .10 + .05 * sin(flow / 9)
            i = (y * size + x) * 3
            raster.data[i:i + 3] = bytes(round(p + (q - p) * max(0, weight))
                                         for p, q in zip(a, b))
    return print_mat(name, raster, rough=.43)


def mesh_obj(name, vertices, faces, mat, *, smooth=False, center=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = center
    obj.data.materials.append(mat)
    if smooth:
        for face in mesh.polygons:
            face.use_smooth = True
    return obj


def box(name, size, center, mat, bevel=.012, steps=2, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = tuple(v.co[i] * size[i] for i in range(3))
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(size) * .44),
                        segments=steps, profile=.5, affect="EDGES", clamp_overlap=True)
    mesh = bpy.data.meshes.new(name)
    uv = bm.loops.layers.uv.new("UVMap")
    bm.normal_update()
    for face in bm.faces:
        axis = max(range(3), key=lambda i: abs(face.normal[i]))
        u, v = ((1, 2), (0, 2), (0, 1))[axis]
        for loop in face.loops:
            co = loop.vert.co
            loop[uv].uv = co[u] / size[u] + .5, co[v] / size[v] + .5
        # Keep the six large planes crisp and interpolate only their edge bands.
        face.smooth = max(abs(n) for n in face.normal) < .999
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = center
    obj.rotation_euler = rot
    mesh.materials.append(mat)
    return obj


def graphic(name, w, h, center, mat, rot=(0, 0, 0), crop=(0, 0, 1, 1)):
    obj = mesh_obj(name, [(-w/2, 0, -h/2), (w/2, 0, -h/2),
                          (w/2, 0, h/2), (-w/2, 0, h/2)],
                   [(0, 1, 2, 3)], mat, center=center)
    left, top, right, bottom = crop
    uv = obj.data.uv_layers.new()
    for i, coord in enumerate(((left, 1-bottom), (right, 1-bottom),
                               (right, 1-top), (left, 1-top))):
        uv.data[i].uv = coord
    obj.rotation_euler = rot
    return obj


def top_graphic(name, w, d, center, mat, angle=0, crop=(0, 0, 1, 1)):
    return graphic(name, w, d, center, mat, (-pi/2, 0, angle), crop)


def lathe(name, profile, center, mat, n=24, rot=(0, 0, 0), uv=False):
    vertices = []
    rings = []
    for radius, height in profile:
        rings.append(list(range(len(vertices), len(vertices) + (n if radius else 1))))
        vertices.extend((radius*cos(tau*i/n), radius*sin(tau*i/n), height)
                        for i in range(n if radius else 1))
    faces = []
    for low, high in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            if len(low) == 1:
                faces.append((low[0], high[j], high[i]))
            elif len(high) == 1:
                faces.append((low[i], low[j], high[0]))
            else:
                faces.append((low[i], low[j], high[j], high[i]))
    obj = mesh_obj(name, vertices, faces, mat, smooth=True, center=center)
    obj.rotation_euler = rot
    if uv:
        layer = obj.data.uv_layers.new()
        radius = max(r for r, z in profile)
        for loop in obj.data.loops:
            x, y, _ = vertices[loop.vertex_index]
            layer.data[loop.index].uv = x / (2*radius) + .5, y / (2*radius) + .5
    return obj


def disc(name, radius, depth, center, mat, n=24, taper=0, rot=(0, 0, 0), uv=False):
    r, d = radius, depth / 2
    b = min(d*.65, r*.15)
    return lathe(name, [(0, -d), (r-b, -d), (r, -d+b), (r+taper, d-b),
                        (r+taper-b, d), (0, d)], center, mat, n, rot, uv)


def orb(name, radii, center, mat, n=16, rings=8, rot=(0, 0, 0)):
    rx, ry, rz = radii
    profile = [(0, -rz)]
    profile.extend((sin(pi*i/rings)*rx, -cos(pi*i/rings)*rz)
                   for i in range(1, rings))
    profile.append((0, rz))
    obj = lathe(name, profile, center, mat, n, rot)
    for v in obj.data.vertices:
        v.co.y *= ry / rx
    return obj


def sculpted_orb(name, radii, center, mat):
    obj = orb(name, radii, center, mat, n=12, rings=6)
    modifier = obj.modifiers.new("Soft silhouette", "SUBSURF")
    modifier.levels = 1
    modifier.render_levels = 1
    return obj


def stroke_mesh(name, paths, mat, sides=8):
    vertices, faces = [], []
    for points, radius, closed in paths:
        start = len(vertices)
        points = [Vector(p) for p in points]
        count = len(points)
        for i, p in enumerate(points):
            prev = points[(i-1) % count] if closed or i > 0 else p
            following = points[(i+1) % count] if closed or i < count-1 else p
            tangent = (following - prev).normalized()
            guide = Vector((0, 0, 1)) if abs(tangent.z) < .95 else Vector((0, 1, 0))
            u = tangent.cross(guide).normalized()
            v = tangent.cross(u)
            vertices.extend(p + radius*(u*cos(tau*j/sides) + v*sin(tau*j/sides))
                            for j in range(sides))
        for i in range(count if closed else count - 1):
            a, b = start + i*sides, start + ((i+1) % count)*sides
            faces.extend((a+j, a+(j+1)%sides, b+(j+1)%sides, b+j)
                         for j in range(sides))
        if not closed:
            faces.append(tuple(start+j for j in reversed(range(sides))))
            end = start + (count-1)*sides
            faces.append(tuple(end+j for j in range(sides)))
    return mesh_obj(name, vertices, faces, mat, smooth=True)


def tube(name, points, radius, mat, sides=8, closed=False):
    return stroke_mesh(name, [(points, radius, closed)], mat, sides)


def ring(name, x, y, z, rx, ry, thickness, mat, n=24, sides=6):
    return tube(name, [(x + rx*cos(tau*i/n), y + ry*sin(tau*i/n), z)
                       for i in range(n)], thickness, mat, sides, closed=True)


def rod(name, a, b, radius, mat, n=10):
    a, b = Vector(a), Vector(b)
    delta = b - a
    obj = disc(name, radius, delta.length, (a+b)/2, mat, n,
               rot=delta.to_track_quat("Z", "Y").to_euler())
    if any(node.type == "TEX_IMAGE" for node in mat.node_tree.nodes):
        uv = obj.data.uv_layers.new(name="UVMap")
        for loop in obj.data.loops:
            v = obj.data.vertices[loop.vertex_index].co
            uv.data[loop.index].uv = (v.z/delta.length+.5, (atan2(v.y,v.x)/tau)%1)
    return obj


def turn_group(previous, pivot, yaw):
    transform = (Matrix.Translation(pivot) @ Matrix.Rotation(yaw, 4, "Z")
                 @ Matrix.Translation(-Vector(pivot)))
    bpy.context.view_layer.update()
    for obj in set(bpy.context.scene.objects) - previous:
        obj.matrix_world = transform @ obj.matrix_world


def seat(name, x, y, z, pose):
    marker = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(marker)
    marker.empty_display_type = "ARROWS"
    marker.empty_display_size = .06
    marker.location = (x, y, z)
    marker["interaction_pose"] = pose
    return marker


def badge(r, x, y, scale, base=0x372748, gold=0xEDD296):
    def points(coords):
        return [(x + i*scale, y + j*scale) for i, j in coords]
    r.polygon(points([(-12,-9),(12,-9),(11,3),(7,9),(0,13),(-7,9),(-11,3)]), gold)
    r.polygon(points([(-10,-7),(10,-7),(9,3),(5,8),(0,11),(-5,8),(-9,3)]), base)
    r.polygon(points([(-8,-4),(-3,-2),(0,5),(3,-2),(8,-4),(5,3),(0,8),(-5,3)]), gold)
    r.ellipse(x, y - 3*scale, scale, scale, gold)


def angel_label(name, text, sub, accent=BLUE, glow=.35):
    r = Raster(384, 96, 0xE9FAFF)
    r.rect(0, 0, 384, 8, accent)
    r.rect(0, 75, 384, 21, BLUE)
    for x in range(-20, 384, 22):
        r.polygon([(x,95),(x+9,95),(x+27,76),(x+18,76)], SKY)
    r.ellipse(45, 43, 26, 25, accent)
    r.ellipse(45, 33, 14, 6, WHITE)
    r.ellipse(45, 33, 10, 3, accent)
    r.polygon([(25,43),(42,47),(45,60),(48,47),(65,43),(56,54),(45,62),(34,54)], WHITE)
    r.text(80, 21, text, 3, INK)
    r.text(81, 52, sub, 2, accent)
    return print_mat(name, r, glow)


def shelf_tags(name, row):
    r = Raster(384, 24, 0xFBEC72)
    r.rect(0, 0, 384, 4, 0xE5AA35)
    for i in range(7):
        x = 4 + i*54
        r.rect(x, 6, 48, 15, 0xFFF8C2)
        r.text(x+4, 10, f"{120 + 20*((row+i)%6)}", 1, INK)
        for j in range(7):
            r.rect(x+28+j*2, 9, 1, 9-2*(j%3), INK)
    return print_mat(name, r)


def package_labels(name):
    r = Raster(384, 96, WHITE)
    colors = (0xFDC65B, 0xA6DFC4, 0xF49B9A, 0xB3B5ED, 0x78CAE9, 0xF4BE89)
    for i, (title, icon) in enumerate((("CHIPS", "SALT"), ("MATCHA", "CRISP"),
                                      ("BERRY", "CHEW"), ("TARO", "PUFF"),
                                      ("MILK", "FRESH"), ("BENTO", "DAILY"))):
        x = i*64
        r.rect(x, 0, 64, 96, colors[i])
        r.rect(x, 0, 64, 9, WHITE)
        r.rect(x+3, 70, 58, 18, WHITE)
        r.ellipse(x+32, 49, 19, 15, WHITE)
        r.ellipse(x+32, 50, 13, 8, colors[i])
        r.text(x+4, 16, title, 1, INK)
        r.text(x+8, 75, icon, 1, INK)
        for j in range(4):
            r.ellipse(x+15+j*11, 48+5*(j%2), 3, 3, INK if i == 5 else colors[(i+2)%6])
    return print_mat(name, r)


def swatch(i):
    return ((i*64+1)/384, .012, ((i+1)*64-1)/384, .988)


def pouch(name, x, y, z, w, h, mat, label, index):
    previous = set(bpy.context.scene.objects)
    d = .053
    box(name + " pillow pack", (w, d, h), (x, y, z+h/2), mat, .021)
    for end in (0, 1):
        box(name + " crimp", (w*.94, .022, .009), (x, y, z + .005 + end*(h-.01)),
            mat, .003, 1)
    graphic(name + " printed wrapper", w*.72, h*.68, (x, y-d/2-.001, z+h/2),
            label, crop=swatch(index))
    join_since(previous, name)


def cup(name, x, y, z, ceramic, drink, *, r=.045, h=.062, handle=True, gold=None):
    lathe(name + " fired cup", [(0,0),(.64*r,0),(.71*r,.08*h),(r,.91*h),
                               (r,h),(.89*r,h),(.86*r,.88*h),(.58*r,.13*h),(0,.13*h)],
          (x,y,z), ceramic, 20)
    disc(name + " beverage", .875*r, .004, (x,y,z+.89*h), drink, 20, uv=True)
    if handle:
        tube(name + " ear handle", [(x+r*.87 + r*.47*sin(pi*i/12), y,
                                    z+h*(.51+.34*cos(pi*i/12))) for i in range(13)],
             r*.12, ceramic, 7)
    if gold:
        ring(name + " gilt lip", x, y, z+h, r*.95, r*.95, .002, gold, 20)


def gable_carton(name, x, y, z, paper, label, flavor=4):
    w, d, h = .089, .076, .127
    box(name, (w,d,h), (x,y,z+h/2), paper, .006, 1)
    vertices = [(u*w/2, v*d/2, 0) for v in (-1,1) for u in (-1,1)]
    vertices += [(-w/2,0,.025),(w/2,0,.025)]
    mesh_obj(name+" folded gable", vertices, [(0,1,5,4),(2,4,5,3),(0,4,2),(1,3,5)],
             paper, center=(x,y,z+h-.002))
    graphic(name+" carton print", .073,.101,(x,y-d/2-.001,z+.067),label,crop=swatch(flavor))


def glass(name, alpha=.15):
    return material(name, GLASS, .17, alpha=alpha)


def arch_case(name, x, y, z, w, d, height, frame, glazing):
    # Section from the front sill through the rolled canopy to the rear header.
    section = [(-d/2, 0), (-d/2, height*.37)]
    section += [(-d/2 + d*.57*(1-cos(pi*i/20)),
                 height*.37 + height*.63*sin(pi*i/20)) for i in range(1,11)]
    section += [(d/2, height)]
    vertices = [(x+side*w/2, y+v, z+h) for v,h in section for side in (-1,1)]
    f = [(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(section)-1)]
    mesh_obj(name+" curved clear canopy", vertices, f, glazing, smooth=True)
    for side in (-1,1):
        edge_x = x+side*w/2
        points = [(edge_x,y+v,z+h) for v,h in section]
        pane = points + [(edge_x,y+d/2,z)]
        order = tuple(range(len(pane)))
        mesh_obj(name+" fitted side glass", pane, [order if side == -1 else order[::-1]], glazing)
        tube(name+" arched metal rim", points+[pane[-1],pane[0]], .009, frame)
    box(name+" rear header", (w+.024,.028,.023), (x,y+d/2,z+height), frame, .008)
    box(name+" front sill", (w+.026,.028,.022), (x,y-d/2,z+.008), frame, .007)


def till_screen(name, customer=False):
    r = Raster(240, 144, 0xEDF9F9)
    r.rect(0,0,240,29,0x176CA5)
    r.text(10,7,"ANGEL 24",2,WHITE)
    r.text(153,10,"POS 01",1,0xAFF0F7)
    if customer:
        r.text(15,43,"WELCOME",2,INK)
        r.text(15,71,"TOTAL",2,INK)
        r.text(114,69,"560",4,0x176CA5)
        r.rect(15,113,210,19,0xA7E7DE)
        r.text(24,119,"THANK YOU / OPEN 24H",1,INK)
    else:
        for i,(title,price) in enumerate((("STEAM BUN","180"),("MILK","140"),
                                          ("BENTO","240"))):
            y = 41 + i*19
            r.rect(8,y-4,224,17,(0xD4EEF3,WHITE)[i%2])
            r.text(16,y,title,1,INK)
            r.text(191,y,price,1,INK)
        r.rect(8,106,224,30,0xD0EBBA)
        r.text(15,113,"TOTAL",2,INK)
        r.text(183,113,"560",2,INK)
    return print_mat(name,r,.37)


def checkout():
    lacquer = material("Porcelain white powder coat",0xEFF8FA,.54)
    royal = material("Angel 24 blue enamel",BLUE,.51)
    cyan = material("Ice blue inset",SKY,.48)
    graphite = material("Blue charcoal ABS",INK,.53)
    steel = material("Satin aluminum",0xA2C0CE,.39,.47)
    warm = material("Bun warmer amber",0xFFE0A0,.53,glow=.44)
    dough = material("Steamed milk dough",0xFFF0D4,.82)
    folds = material("Steamed bun pleats",0xE7C99B,.86)
    bags = [material("Confection wrapper "+str(i),c,.52)
            for i,c in enumerate((0xFDC65B,0xA6DFC4,0xF49B9A,0xB3B5ED))]
    label = package_labels("AngelCheckout_WrapperPrints")
    band = angel_label("AngelCheckout_IlluminatedWordmark","ANGEL 24","DAILY MARKET / OPEN 24H")

    box("Continuous recessed toe kick",(1.81,.66,.091),(0,.012,.0455),graphite,.034,3)
    box("Swept porcelain casework",(1.92,.736,.70),(0,0,.416),lacquer,.083,4)
    box("Blue lower bumper",(1.932,.748,.117),(0,-.002,.143),royal,.049,3)
    box("Raised wraparound belt",(1.945,.76,.163),(0,-.008,.61),royal,.053,4)
    box("Icy luminous lightbox trim",(1.374,.036,.168),(-.104,-.375,.61),cyan,.017)
    graphic("Angel 24 illuminated front sign",1.30,.146,(-.104,-.394,.61),band)
    box("Solid-surface counter top",(1.95,.78,.081),(0,0,.7955),lacquer,.037,3)
    box("POS recessed cable slot",(.23,.091,.011),(-.429,.185,.836),graphite,.015)

    for i,(x,y,w,h,z) in enumerate(((-.56,.07,.316,.194,1.019),(-.29,-.12,.21,.124,.996))):
        angle = .11 if i == 0 else -.10
        box("Till foot",(.23,.146,.026),(x,y,.848),graphite,.013)
        rod("Till stalk",(x,y,.85),(x,y+.026,.961),.024,steel,12)
        box("Rounded POS bezel",(w,.052,h),(x,y,z),graphite,.017,3,(angle,0,0))
        shift = Euler((angle,0,0)).to_matrix() @ Vector((0,-.027,0))
        graphic("Itemized cashier display" if i == 0 else "Customer total display",
                w-.025,h-.021,Vector((x,y,z))+shift,
                till_screen("AngelPOS_Items" if i == 0 else "AngelPOS_Customer",i==1),(angle,0,0))
    box("Barcode scanner cradle",(.113,.116,.031),(-.165,-.229,.852),royal,.016)
    rod("Scanner hand grip",(-.17,-.226,.868),(-.143,-.206,.955),.020,graphite)
    box("Barcode scanner head",(.085,.055,.041),(-.142,-.222,.959),graphite,.013)
    box("Red scan lens",(.059,.009,.016),(-.142,-.251,.959),
        material("Red scanner lens",0xFC5265,.28,glow=.4),.004)

    x,y = .421,.056
    box("Steamer enamel base",(.77,.45,.047),(x,y,.8555),royal,.023)
    box("Steamer illuminated hot plate",(.69,.365,.018),(x,y,.883),warm,.008)
    arch_case("Steamed bun warmer",x,y,.89,.711,.403,.244,steel,glass("Bun warmer glass"))
    for j in range(2):
        for i in range(3):
            px,py = x + (i-1)*.196, y + (j-.5)*.166
            sculpted_orb("Hand-pleated steamed bun",(.078,.070,.055),(px,py,.931),dough)
            paths = []
            for k in range(7):
                a = tau*k/7
                points = [(px + .041*t*cos(a+.7*t), py + .039*t*sin(a+.7*t),
                           .978-.012*t*t) for t in (.18,.39,.61,.83,1)]
                paths.append((points,.0024,False))
            stroke_mesh("Dough pleat crown",paths,folds,5)
    disc("Steamer thermostat",.026,.013,(.699,-.173,.859),steel,16,rot=(pi/2,0,0))
    box("Confectionery tray",(.32,.162,.019),(.714,-.247,.844),royal,.008)
    box("Confectionery tray lip",(.32,.014,.034),(.714,-.324,.863),cyan,.005)
    for i in range(4):
        pouch("Register candy",.599+i*.076,-.25,.854,.067,.089,bags[i],label,i)

    # Open shopping basket: the rail and the cage share the same interior.
    bx,by = -.819,-.15
    box("Basket floor",(.235,.152,.014),(bx,by,.853),royal,.008)
    box("Basket rim front",(.246,.02,.02),(bx,by-.081,.966),cyan,.008)
    box("Basket rim rear",(.246,.02,.02),(bx,by+.081,.966),cyan,.008)
    for direction in (-1,1):
        box("Basket rim end",(.02,.164,.02),(bx+direction*.116,by,.966),cyan,.008)
    cage = []
    for j in range(7):
        for direction in (-1,1):
            ox = (j-3)*.033
            cage.append(([(bx+ox,by+direction*.063,.856),(bx+ox,by+direction*.08,.962)],
                         .004,False))
    for direction in (-1,1):
        for j in range(4):
            oy = (j-1.5)*.045
            cage.append(([(bx+direction*.109,by+oy,.857),(bx+direction*.118,by+oy,.964)],
                         .004,False))
    stroke_mesh("Basket molded slats",cage,royal,6)
    tube("Raised carry handle",[(bx+.117*cos(pi*i/14),by,.961+.079*sin(pi*i/14))
                               for i in range(15)],.007,graphite)


def gondola():
    white = material("Gloss-matte ivory steel",0xEDF7F7,.51)
    blue = material("Gondola Angel blue",BLUE,.45)
    sky = material("Cold section powder coat",0x90DAF0,.48)
    inner = material("Aqua refrigerator liner",0xB6D7E2,.66)
    cold = material("Refrigerator LED",0xD6FCFF,.39,glow=.8)
    ink = material("Kick plate and vents",0x394F60,.67)
    gold = material("Shelf ticket yellow",0xF8E371,.69)
    paper = material("Wrapped rice and milk",0xFFF4DE,.75)
    nori = material("Roasted nori",0x2C5547,.82)
    wraps = [material("Package color "+str(i),c,.48)
             for i,c in enumerate((0xFDC65B,0xA6DFC4,0xF49B9A,0xB3B5ED,0x71C5E5,0xE9A564))]
    labels = package_labels("Gondola_TwelveHourPackageArt")
    box("Full-length gondola floor plinth",(1.85,.68,.105),(0,0,.0525),ink,.026,3)
    box("Powder coat pegback",(1.253,.055,1.43),(-.292,.282,.794),white,.023)
    box("Sky-blue header carrier",(1.255,.25,.16),(-.29,.175,1.57),blue,.031,3)
    sign = angel_label("Gondola_SnacksAndBento","SNACKS & BENTO","ANGEL 24 / FRESH TODAY")
    graphic("Snack category sign",1.184,.136,(-.29,.049,1.571),sign)
    for x in (-.877,.293):
        box("Perforated white upright",(.069,.49,1.427),(x,.055,.778),white,.023)
    for row,z in enumerate((.161,.473,.789,1.109)):
        box("Shelf deck",(1.165,.54,.044),(-.292,.018,z),white,.016)
        box("Price ticket channel",(1.157,.038,.041),(-.291,-.254,z),gold,.009)
        graphic("Fluorescent printed price strip",1.122,.033,(-.291,-.274,z),
                shelf_tags("Angel_ShelfPrices_"+str(row+1),row))
        if row == 3:
            for i in range(6):
                pouch("Chip and puff bag",-.759+i*.179,-.092,z+.022,.154,
                      .205+.015*(i%2),wraps[i%4],labels,i%4)
            for i in range(4):
                pouch("Restocked chip bag",-.705+i*.261,.069,z+.022,.160,
                      .243+.011*(i%2),wraps[(i+1)%4],labels,(i+1)%4)
        elif row == 2:
            for i in range(5):
                x = -.74+i*.207
                points = [(-.078,0),(.078,0),(.013,.141),(-.006,.145)]
                v = [(a,s*.037,b) for s in (-1,1) for a,b in points]
                rice = mesh_obj("Triangle onigiri",v,[(0,1,2,3),(7,6,5,4),(4,5,1,0),
                                (5,6,2,1),(6,7,3,2),(7,4,0,3)],paper,center=(x,-.064,z+.025))
                bevel = rice.modifiers.new("Pressed rice corners","BEVEL")
                bevel.width,bevel.segments = .009,2
                box("Folded nori waistband",(.068,.081,.056),(x,-.065,z+.055),nori,.009)
                graphic("Onigiri flavor seal",.046,.036,(x,-.102,z+.119),labels,crop=swatch(i%4))
        elif row == 1:
            for i in range(5):
                x = -.743+i*.210
                box("Stacked bento tray",(.179,.182,.047),(x,-.063,z+.047),wraps[i],.014)
                box("Frosted bento lid",(.173,.178,.013),(x,-.063,z+.074),paper,.005,1)
                top_graphic("Bento printed band",.072,.158,(x,-.063,z+.081),labels,crop=swatch(5))
        else:
            for i in range(5):
                gable_carton("Milk carton",-.76+i*.191,-.075,z+.022,paper,labels,4 if i%2==0 else 1)
    box("Chiller rear wall",(.581,.045,1.47),(.615,.282,.824),white,.013)
    for x in (.355,.886):
        box("Cold cabinet upright",(.076,.548,1.44),(x,.014,.823),sky,.023)
    box("Refrigerator compressor fascia",(.512,.499,.166),(.621,.021,.213),sky,.018)
    for j in range(4):
        box("Compressor vent",(.28,.008,.009),(.62,-.233,.177+j*.023),ink,.003,1)
    box("Chiller crown enclosure",(.575,.557,.129),(.619,.016,1.526),blue,.024)
    cold_sign = angel_label("Gondola_ChilledDrinks","COLD","TAKE A BREAK",glow=.27)
    graphic("Cold drinks lightbox",.433,.102,(.621,-.264,1.527),cold_sign)
    for x in (.399,.843):
        box("Fridge vertical diffuser",(.016,.028,1.14),(x,-.173,.868),cold,.004,1)
    for row,z in enumerate((.331,.669,1.014)):
        box("Chilled glass shelf",(.457,.454,.027),(.620,.011,z),inner,.008)
        for i in range(3):
            previous = set(bpy.context.scene.objects)
            x = .463+i*.153
            h = (.173,.218,.193)[(i+row)%3]
            y = -.055+.04*((row+i)%2)
            r = .044
            lathe("Juice bottle",[(0,0),(.037,0),(r,.013),(r,h*.65),(.037,h*.76),
                                 (.021,h*.87),(.021,h),(0,h)],
                  (x,y,z+.014),wraps[(i+row)%6],16)
            disc("Bottle cap",.023,.024,(x,y,z+.019+h),white,14)
            graphic("Chilled bottle label",.054,.085,(x,y-.045,z+.093),labels,crop=swatch((i+row)%6))
            join_since(previous,"Labelled chilled drink")
    graphic("Clear refrigerator door",.449,1.123,(.621,-.258,.866),glass("Chiller clear glass"))
    for x in (.38,.863):
        box("Door extrusion",(.024,.035,1.179),(x,-.264,.868),white,.006)
    for z in (.288,1.45):
        box("Door rail",(.501,.035,.026),(.621,-.264,z),white,.006)
    tube("Chiller pull",[(.823,-.272,.686),(.823,-.304,.705),(.823,-.304,.861),(.823,-.272,.881)],
         .009,white)


def microwave_control():
    r = Raster(128,256,0xDCECF1)
    r.frame(5,5,118,246,0x85A2A9,2)
    r.text(13,16,"ANGEL",2,INK)
    r.rect(13,40,102,38,0x263C48)
    r.text(24,51,"0:45",3,0xA9F6C5)
    for i,command in enumerate(("BENTO","SOUP","START")):
        y = 94+i*36
        r.rect(13,y,102,28,(0xF9F6E9,0xF9F6E9,0x93D4F0)[i])
        r.text(22,y+7,command,2,INK)
    r.text(15,220,"800 W",2,INK)
    return print_mat("WindowBar_MicrowaveKeypad",r)


def bar_stool(x,y,blue,white,aluminum):
    disc("Stool anti-slip foot",.126,.030,(x,y,.015),white,24)
    disc("Stool blue pedestal flange",.110,.032,(x,y,.033),blue,24,taper=-.019)
    disc("Chrome height column",.025,.414,(x,y,.225),aluminum,16)
    ring("Circular chrome footrest",x,y,.169,.098,.098,.009,aluminum)
    for a in (0,tau/3,2*tau/3):
        rod("Footrest brace",(x,y,.162),(x+.092*cos(a),y+.092*sin(a),.169),.008,aluminum)
    disc("Stool enamel seat shell",.139,.033,(x,y,.439),white,28,taper=.005)
    lathe("Rounded blue stool pad",[(0,0),(.127,0),(.142,.006),(.142,.014),
                                   (.135,.021),(.116,.025),(0,.025)],(x,y,.455),blue,32)


def window_bar():
    maple = wood("AngelWindow_HoneyMaple",0xE8C793,0xA47549)
    steel = material("Ivory frame steel",0xEFF6F4,.51)
    blue = material("Stool blue vinyl",BLUE,.42)
    aluminum = material("Brushed aluminum stool parts",0xAFC9D0,.36,.51)
    ink = material("Appliance graphite",0x334A5A,.52)
    paper = material("Oden paper cup ivory",0xFFF5D9,.81)
    tissue = material("Translucent white tissue",0xFFFCF2,.96)
    soup = material("Amber dashi",0x986047,.35)
    oden = material("Oden radish and fish cake",0xF9D29A,.74)
    box("Solid maple window counter",(1.80,.361,.060),(0,.132,.790),maple,.022,3)
    box("Blue shadow-line apron",(1.718,.062,.052),(0,.249,.749),blue,.013)
    for x in (-.791,.791):
        for y in (.005,.255):
            box("Rounded square tubular leg",(.050,.052,.754),(x,y,.392),steel,.015)
            box("Nylon leveling glide",(.059,.061,.033),(x,y,.0165),ink,.007,1)
        box("Side frame spreader",(.050,.301,.044),(x,.133,.302),steel,.012)
    box("Rear frame crossbar",(1.64,.043,.052),(0,.253,.289),steel,.011)
    for i,x in enumerate((-.416,.416),1):
        bar_stool(x,-.172,blue,steel,aluminum)
        marker = seat(f"Seat_{i:02d}",x,-.172,.48,"sit_desk")
        marker.rotation_euler.z = pi

    x,y,z = -.52,.13,.932
    box("Rounded 800 watt microwave shell",(.51,.303,.219),(x,y,z),steel,.037,4)
    box("Microwave enamel front",(.482,.022,.188),(x,-.023,z),blue,.018,3)
    box("Microwave inset door",(.328,.027,.165),(x-.067,-.039,z),ink,.012,3)
    mesh_obj("Microwave inner amber liner",[(-.124,0,-.048),(.124,0,-.048),(.124,0,.048),(-.124,0,.048)],
             [(0,1,2,3)],material("Amber cavity",0xA7754B,.53),center=(x-.067,-.053,z))
    r = Raster(256,96,0x344953)
    r.frame(6,6,244,84,0x6C8C8E,3)
    for i in range(9,248,5):
        for j in range(9,87,5):
            r.rect(i,j,2,2,0x77888B)
    r.line((15,76),(106,11),0xA1B2AB,2)
    r.line((35,79),(118,18),0x82999B)
    graphic("Microwave perforated door screen",.264,.109,(x-.068,-.054,z),
            print_mat("WindowBar_DoorMesh",r))
    tube("Microwave rounded handle",[(x+.072,-.051,z-.067),(x+.072,-.077,z-.054),
                                     (x+.072,-.077,z+.053),(x+.072,-.051,z+.066)],.008,aluminum)
    graphic("Microwave keypad and countdown",.104,.168,(x+.169,-.035,z),microwave_control())
    vents = []
    for j in range(7):
        xx = x+.238-j*.017
        vents.append(([(xx,.21,1.042),(xx,.253,1.042)],.0025,False))
    stroke_mesh("Microwave cooling slots",vents,ink,5)

    box("Ivory tissue dispenser",(.233,.145,.074),(.005,.151,.857),steel,.018,3)
    box("Tissue dispenser blue base",(.228,.141,.024),(.005,.151,.832),blue,.008)
    box("Tissue dispenser opening",(.136,.021,.005),(.005,.151,.897),ink,.004)
    mesh_obj("Folded tissue tuft",[(-.066,-.006,0),(0,-.008,0),(.063,-.006,0),
              (-.064,.023,.038),(-.008,.038,.049),(.068,.009,.029),(0,.016,.020)],
             [(0,1,6,3),(1,2,5,6),(3,6,4),(6,5,4)],tissue,center=(.005,.151,.895))
    cup("Hot oden paper cup",.325,.083,.822,paper,soup,r=.064,h=.104,handle=False)
    small_sign = angel_label("AngelWindow_OdenCup","ODEN","ANGEL 24",glow=0)
    graphic("Oden printed cup label",.088,.031,(.325,.023,.881),small_sign,(.19,0,0))
    for i,(x,y) in enumerate(((.31,.064),(.346,.099),(.299,.11))):
        orb("Oden fish cakes and daikon",(.026,.022,.016),(x,y,.922+i*.005),oden,12,6)
        rod("Oden bamboo skewer",(x,y,.91),(x+.03,y-.012,1.013),.0029,maple,8)
    cup("Chopsticks crock",.584,.196,.822,blue,ink,r=.056,h=.10,handle=False)
    sticks = material("Uncoated bamboo",0xDFB27A,.81)
    for i in range(8):
        a = i*tau/8
        rod("Loose chopstick",(.584+.020*cos(a),.196+.020*sin(a),.855),
            (.584+.040*cos(a+.08),.196+.039*sin(a+.08),1.039+.012*sin(i*4)),.0034,sticks,8)


def strawberry(name,x,y,z,red,green,*,s=1,seeds=None):
    previous = set(bpy.context.scene.objects)
    berry = [(0,0),(.010,.003),(.020,.014),(.024,.026),(.019,.035),
             (.008,.037),(0,.036)]
    lathe(name,[(r*s,h*s) for r,h in berry],(x,y,z),red,12)
    leaves = []
    for i in range(5):
        a = tau*i/5
        leaves.append(([(x,y,z+.037*s),(x+.011*s*cos(a),y+.011*s*sin(a),z+.039*s),
                        (x+.018*s*cos(a),y+.018*s*sin(a),z+.034*s)], .0023*s,False))
    stroke_mesh(name+" leafy calyx",leaves,green,5)
    if seeds:
        dots = []
        for j,(radius,height) in enumerate(((.020,.017),(.023,.026))):
            for i in range(6):
                a = tau*(i+.31*j)/6
                xx,yy = x+s*radius*cos(a),y+s*radius*sin(a)
                dots.append(([(xx,yy,z+s*(height-.001)),
                              (xx+.001*s*cos(a),yy+.001*s*sin(a),z+s*(height+.0015))],
                             .0009*s,False))
        stroke_mesh(name+" inset achenes",dots,seeds,4)
    join_since(previous,name)


def pastry_labels():
    r = Raster(384,96,0xF4E6CE)
    for i,(title,second,amount) in enumerate((("BERRY","LAYER","540"),("MATCHA","ROLL","460"),
                                             ("SHELL","MACARON","220"))):
        x = i*128
        r.rect(x,0,128,96,0xFFFAED)
        r.frame(x+3,4,122,88,0xC49458,2)
        r.ellipse(x+16,20,5,5,PINK)
        r.text(x+27,12,title,2,0x744C50)
        r.text(x+10,39,second,2,INK)
        r.line((x+11,63),(x+117,63),0xCCAA78)
        r.text(x+31,71,amount,2,INK)
    return print_mat("Cafe_PastryPriceCards",r)


def corner_cafe_sign():
    r = Raster(320,114,0x4D614F)
    r.frame(4,4,312,106,0xE3C58B,2)
    r.frame(10,10,300,94,0x8B9A70)
    r.text(42,25,"CORNER CAFE",4,0xFFF2D1)
    r.text(53,75,"PATISSERIE / ESPRESSO",2,0xE8BB8A)
    for x in (20,300):
        r.ellipse(x,57,4,8,0xEF9C9F)
    return print_mat("Cafe_CornerPatissierEnamel",r)


def espresso_machine(x,y,z,gold,body,dark,steel,ceramic,coffee):
    box("Espresso raised drip chassis",(.640,.361,.052),(x,y,z+.026),dark,.018)
    box("Polished drip apron",(.604,.344,.032),(x,y-.007,z+.052),steel,.014)
    grooves = []
    for i in range(18):
        xx = x-.264+.031*i
        grooves.append(([(xx,y-.154,z+.070),(xx,y-.058,z+.070)],.0022,False))
    stroke_mesh("Recessed drip grate lines",grooves,dark,5)
    box("Double boiler rounded body",(.628,.237,.280),(x,y+.060,z+.202),body,.040,4)
    box("Brass wrap fascia",(.614,.052,.117),(x,y-.057,z+.251),gold,.022,3)
    box("Cup warming rail",(.616,.237,.028),(x,y+.060,z+.342),gold,.012)
    for i in (-1,1):
        xx = x+i*.159
        disc("Group head collar",.060,.033,(xx,y-.088,z+.191),steel,20)
        disc("Group head basket",.049,.027,(xx,y-.090,z+.167),gold,18)
        rod("Portafilter chromed stem",(xx,y-.098,z+.166),(xx+i*.026,y-.161,z+.152),.009,steel)
        box("Portafilter walnut handle",(.031,.07,.029),(xx+i*.034,y-.185,z+.146),
            dark,.013,3,(.17,0,-.37*i))
        disc("Steam control knob",.022,.022,(xx-i*.049,y-.092,z+.257),dark,16,rot=(pi/2,0,0))
    tube("Bent steam wand",[(x+.259,y-.079,z+.231),(x+.298,y-.097,z+.184),
         (x+.299,y-.134,z+.106),(x+.275,y-.164,z+.088)],.007,steel)
    disc("Pressure gauge bezel",.033,.016,(x,y-.089,z+.257),steel,22,rot=(pi/2,0,0))
    r = Raster(128,128,0xFFF6D9)
    r.ellipse(64,64,62,62,0x4E4133)
    r.ellipse(64,64,57,57,0xFFF6D9)
    for i in range(11):
        a = tau*(.1+.08*i)
        r.line((round(64+46*cos(a)),round(64+46*sin(a))),
               (round(64+52*cos(a)),round(64+52*sin(a))),INK,2)
    r.line((62,64),(94,41),0xBD404E,4)
    r.ellipse(64,64,5,5,INK)
    r.text(45,89,"BAR",2,INK)
    graphic("Analogue pressure dial",.047,.047,(x,y-.098,z+.257),print_mat("Cafe_BoilerPressure",r))
    for i in range(2):
        cup("Espresso porcelain",x+.146+i*.079,y+.091,z+.356,ceramic,coffee,r=.025,h=.037)


def service_counter():
    oak = wood("CornerCafe_HoneyedOak",0xBC8157,0x754537)
    cream = material("Dairy enamel paint",0xF2DDC5,.62)
    m = marble("CornerCafe_CounterCalacatta",0xFAF0E1,0xA99080)
    bronze = material("Brushed honey brass",0xD3A463,.38,.52)
    dark = material("Coffee-stained walnut",0x614338,.68)
    liner = material("Pastry plate ivory",0xFFF6E4,.54)
    milk = material("Whipped creme",0xFFF0DD,.66)
    jam = material("Wild strawberry layer",0xD86C84,.63)
    sponge = material("Sponge crumb golden",0xEBAE70,.77)
    matcha = material("Milled matcha sponge",0xA4BC70,.75)
    red = material("Strawberry scarlet",0xE75C6D,.52)
    leaf = material("Fresh berry leaf",0x619357,.69)
    chocolate = material("Espresso roast",0x663835,.60)
    steel = material("Satin silver fixtures",0xC1B9AC,.32,.62)
    crust = material("Macaron biscuit shells",0xF1A5BD,.70)
    sage = material("Cafe green appliance enamel",0x9FAD8E,.47)
    box("Recessed stained toe kick",(2.118,.736,.109),(0,0,.0545),dark,.027)
    box("Cream patisserie carcass",(2.198,.793,.721),(0,.008,.439),cream,.052,3)
    box("Lower oak skirt",(2.214,.804,.108),(0,-.004,.166),oak,.025,3)
    box("Framed full-width oak panel",(2.101,.036,.524),(0,-.383,.484),dark,.019)
    previous = set(bpy.context.scene.objects)
    for i in range(24):
        box("Radiused warm oak flute",(.062,.028,.467),(-1.002+i*.087,-.407,.482),oak,.011,2)
    join_since(previous,"Solid oak fluted counter front")
    for z in (.241,.721):
        box("Continuous brass pinrail",(2.148,.026,.025),(0,-.406,z),bronze,.007,2)
    box("Solid veined marble worktop",(2.25,.84,.079),(0,0,.8045),m,.027,3)
    box("Green enamel cafe nameplate",(.66,.027,.22),(.466,-.427,.479),bronze,.01)
    graphic("Corner Cafe enamel lettering",.626,.192,(.466,-.442,.479),corner_cafe_sign())

    cx,cy = -.571,-.005
    box("Display case plinth",(1.005,.665,.044),(cx,cy,.866),bronze,.019)
    box("Display case gold inlaid liner",(.942,.613,.022),(cx,cy,.889),dark,.009)
    arch_case("Patisserie vitrine",cx,cy,.90,.964,.611,.402,bronze,glass("Patisserie clear glass"))
    box("Warm canopy light bar",(.879,.021,.018),(cx,.069,1.261),
        material("Warm pastry case LED",0xFFE3A9,.42,glow=.65),.006)

    x,y = -.862,.053
    disc("Tall cake pedestal foot",.108,.018,(x,y,.907),liner,24)
    disc("Stem of cake pedestal",.029,.043,(x,y,.934),bronze,16,taper=.012)
    disc("Raised cake stand platter",.137,.02,(x,y,.961),liner,26)
    for i,part in enumerate((sponge,milk,jam,milk,sponge,milk)):
        disc("Strawberry shortcake distinct layer",.108+(i%2)*.004,.022,
             (x,y,.983+i*.022),part,24)
    for i in range(5):
        a = i*tau/5
        strawberry("Shortcake crown strawberry",x+.072*cos(a),y+.072*sin(a),1.104,red,leaf,s=.83)
    disc("Whipped creme rosette",.030,.026,(x,y,1.116),milk,16)

    x,y = -.509,.031
    box("Matcha roll porcelain tray",(.232,.159,.018),(x,y,.91),liner,.013)
    roll_z = .984
    disc("Rolled matcha sponge",.067,.139,(x,y+.012,roll_z),matcha,26,rot=(pi/2,0,0))
    disc("Vanilla creme cut face",.050,.004,(x,y-.058,roll_z),milk,24,rot=(pi/2,0,0))
    tube("Matcha spiral crumb",[(x+(.005+.042*i/38)*cos(tau*1.55*i/38),
          y-.061,roll_z+(.005+.042*i/38)*sin(tau*1.55*i/38)) for i in range(39)],.0035,matcha,7)

    box("Macaron tasting platter",(.255,.173,.02),(-.223,.033,.911),liner,.013)
    for i in range(6):
        x,y = -.299+(i%3)*.075,-.007+(i//3)*.078
        shell = (crust,matcha,sponge)[i%3]
        lathe("Macaron scallop sandwich",[(0,0),(.020,0),(.032,.007),(.032,.017),(.025,.023),(0,.024)],
              (x,y,.920),shell,16)
        ring("Macaron creme seam",x,y,.932,.031,.031,.0027,milk,16)
    tags = pastry_labels()
    for i,x in enumerate((-.871,-.526,-.232)):
        box("Brass tent card",(.118,.022,.078),(x,-.221,.933),bronze,.005,2,(.14,0,0))
        graphic("Printed pastry price",.104,.068,(x,-.233,.932),tags,(.14,0,0),
                crop=((128*i+1)/384,.015,(128*(i+1)-1)/384,.985))

    espresso_machine(.313,.052,.845,bronze,sage,dark,steel,liner,chocolate)
    x,y = .88,.137
    box("Coffee grinder pedestal",(.226,.238,.055),(x,y,.874),dark,.016)
    box("Coffee grinder case",(.154,.160,.202),(x,y,.978),sage,.024,3)
    lathe("Bean hopper",[(0,0),(.059,0),(.070,.041),(.094,.080),(.090,.089),(.081,.085),
                         (.055,.022),(0,.021)],(x,y,1.073),glass("Warm hopper glass"),22)
    disc("Roasted beans through hopper",.066,.050,(x,y,1.106),chocolate,20,taper=.013)
    disc("Grinder lid",.091,.016,(x,y,1.167),dark,22)
    cup("Latte art steel milk pitcher",.872,-.195,.844,steel,milk,r=.052,h=.101)
    for h in (.021,.034,.047):
        disc("Porcelain saucer stack",.066,.012,(.637,-.235,.845+h),liner,20)


def cane_pattern(name, width=160, height=208):
    r = Raster(width,height,0x795539)
    for y in range(-10,height+10,14):
        for x in range(-10,width+10,14):
            r.ellipse(x,y,6,6,0x815638)
            r.ellipse(x,y,4,4,0x5B3D2E)
    for y in range(5,height,14):
        r.rect(0,y,width,5,0xC89A5F)
        r.rect(0,y,width,1,0xE4C58B)
    for x in range(5,width,14):
        r.rect(x,0,5,height,0xBC8B56)
        for y in range(5,height,14):
            if (x//14+y//14)%2:
                r.rect(x-1,y,7,5,0xD3A86B)
    return print_mat(name,r,rough=.84)


def bentwood_chair(x,y,yaw,frame,cane,pad,gold):
    before = set(bpy.context.scene.objects)
    box("French dining chair rounded seat rail",(.375,.373,.055),(x,y,.404),frame,.068,4)
    box("Seat cushion in dusty rose",(.337,.345,.031),(x,y,.4345),pad,.031,3)
    points = [(x+.158*cos(tau*i/24),y+.157*sin(tau*i/24),.436) for i in range(24)]
    tube("Upholstery linen welt",points,.0035,gold,5,True)
    for sx in (-1,1):
        for sy in (-1,1):
            rod("Splayed café turned leg",(x+.166*sx,y+.151*sy,.022),
                (x+.125*sx,y+.129*sy,.398),.018,frame,10)
            disc("Brass sabot",.016,.035,(x+.166*sx,y+.151*sy,.0175),gold,10,taper=.003)
        tube("Steam-bent chair post",[(x+.143*sx,y+.144,.393),(x+.162*sx,y+.161,.528),
                (x+.160*sx,y+.184,.682),(x+.145*sx,y+.202,.748)],.021,frame)
    ring("Circular bentwood stretcher",x,y,.222,.156,.138,.011,frame,20)
    z = .757
    oval = [(x+.172*cos(tau*i/28),y+.204+.034*sin(tau*i/28),z+.173*sin(tau*i/28))
            for i in range(28)]
    tube("Bentwood medallion back hoop",oval,.022,frame,8,True)
    liner = [(x+(p[0]-x)*.915,p[1]-.013,z+(p[2]-z)*.915) for p in oval]
    obj = mesh_obj("Woven cane medallion",liner,[tuple(range(len(liner)))],cane)
    uv = obj.data.uv_layers.new()
    for loop in obj.data.loops:
        xx,yy,zz = liner[loop.vertex_index]
        uv.data[loop.index].uv = ((xx-x)/.32+.5,(zz-z)/.32+.5)
    tube("Binding around cane panel",liner,.007,gold,5,True)
    seat("Seat_01" if x<0 else "Seat_02",x,y,.45,"sit_desk")
    turn_group(before,(x,y,0),yaw)


def latte_art(name):
    r = Raster(128,128,0xB87545)
    r.ellipse(64,64,61,61,0xCC8D54)
    for i in range(5):
        rx = 9+6*i
        y = 82-9*i
        r.ellipse(64,y,rx,8,0xFFF1CB)
        r.ellipse(64,y-4,max(4,rx-5),6,0xCB8751)
    r.line((64,95),(64,45),0xFFF1CB,3)
    r.ellipse(60,31,10,8,0xFFF1CB)
    r.ellipse(69,31,10,8,0xFFF1CB)
    r.polygon([(52,29),(77,30),(64,48)],0xFFF1CB)
    return print_mat(name,r,rough=.38)


def bistro_booth():
    cream = material("Bone china",0xFFF3DC,.46)
    warm = material("Bentwood stained beech",0x98684E,.64)
    cinnamon = material("Turned wood pedestal",0x67453D,.68)
    rose = material("Dusty rose seat cushion",0xD88F99,.83)
    gold = material("Antiqued brass beading",0xC59861,.37,.52)
    cane = cane_pattern("Bistro_HandwovenCane")
    stone = marble("Bistro_RoseCreamMarble",0xF8E2D9,0xB88C88)
    pancake = material("Griddled pancake crust",0xCC7A3F,.71)
    batter = material("Pancake raised golden side",0xE6AE62,.76)
    glaze = material("Berry syrup",0xC95973,.39)
    berry = material("Ripe berries",0xE1526C,.53)
    green = material("Tulip and strawberry foliage",0x65875B,.73)
    pale = material("Strawberry seeds",0xF9CD8B,.74)
    petal = material("Pink tulip petals",0xEF99AD,.64)
    blush = material("Tulip petal inner tint",0xF6BEC3,.72)
    silver = material("Brushed silver flatware",0xD4CAC3,.35,.66)
    coffee = latte_art("Bistro_CremaRosetta")

    for i in range(4):
        a = i*tau/4+pi/4
        pts = [(r*cos(a),r*sin(a),z) for r,z in ((.045,.226),(.104,.195),(.166,.112),(.247,.051),(.308,.030))]
        tube("Carved cabriole pedestal foot",pts,.030,cinnamon,12)
        disc("Pedestal foot brass glide",.028,.021,(.308*cos(a),.308*sin(a),.0105),gold,12)
    lathe("Carved table baluster",[(0,.035),(.099,.035),(.108,.063),(.095,.103),(.102,.142),
          (.092,.179),(.063,.206),(.065,.336),(.093,.385),(.098,.434),
          (.074,.496),(.065,.602),(.111,.651),(0,.651)],(0,0,0),cinnamon,32)
    for z,r in ((.094,.098),(.193,.074),(.396,.094),(.644,.098)):
        ring("Pedestal gilt collar",0,0,z,r,r,.005,gold,19,5)
    disc("Round sculpted edge underlay",.426,.058,(0,0,.637),warm,44,taper=.008)
    ring("Table edge brass stringing",0,0,.666,.434,.434,.005,gold,36)
    disc("0.90m rose-veined marble tabletop",.45,.054,(0,0,.678),stone,48,uv=True)
    for x in (-.683,.683):
        bentwood_chair(x,0,pi/2 if x<0 else -pi/2,warm,cane,rose,gold)

    for side in (-1,1):
        x,y = .248*side,-.009
        lathe("Porcelain pastry plate",[(0,0),(.077,0),(.099,.008),(.113,.023),
              (.107,.025),(.078,.013),(0,.013)],(x,y,.707),cream,28)
        ring("Gilt porcelain plate rim",x,y,.729,.107,.107,.0019,gold,24)
        for i in range(3):
            radius = .065-.004*i
            tier = lathe("Pancake with bronzed griddle top",[(0,-.012),(radius-.005,-.012),
                         (radius,-.007),(radius,.006),(radius-.003,.012),(0,.012)],
                         (x,y,.733+i*.021),batter,20)
            tier.data.materials.append(pancake)
            for face in tier.data.polygons:
                if face.index >= 60:
                    face.material_index = 1
        lathe("Strawberry syrup pool",[(0,0),(.042,0),(.049,.006),(.042,.010),(0,.010)],
              (x,y,.786),glaze,20)
        for i in range(2):
            strawberry("Pancake strawberry",x+.030*(i-.5),y+.019*(i-.5),.793,berry,green,s=.79,seeds=pale)
        sx,sy = x+.012*side,-.207
        disc("Latte saucer",.067,.014,(sx,sy,.713),cream,24)
        cup("Rose café latte",sx,sy,.72,cream,coffee,r=.046,h=.061,gold=gold)
        fx,fy = x,-.124
        previous = set(bpy.context.scene.objects)
        box("Silver fork handle",(.092,.010,.006),(fx,fy,.714),silver,.002)
        box("Silver fork shoulder",(.022,.027,.007),(fx-.048*side,fy,.715),silver,.003)
        for j in range(4):
            box("Silver fork tine",(.024,.0033,.0036),(fx-.063*side,fy+(j-1.5)*.006,.716),silver,.001,1)
        join_since(previous,"Four-tined silver dessert fork")

    vx,vy = 0,.093
    lathe("Thrown ceramic tulip vase",[(0,0),(.041,0),(.055,.021),(.055,.046),
          (.035,.071),(.026,.098),(.029,.108),(.022,.11),(.017,.103),(.017,.077),
          (.037,.035),(0,.032)],(vx,vy,.705),cream,24)
    ring("Vase painted rim",vx,vy,.812,.026,.026,.0027,gold,24)
    for i,(dx,dy,dz) in enumerate(((-.055,.010,.155),(.014,.046,.178),(.051,-.020,.138))):
        x,y,z = vx+dx,vy+dy,.771+dz
        tube("Curved tulip stem",[(vx,vy,.78),(vx+dx*.29,vy+dy*.28,.834),
                                 (vx+dx*.73,vy+dy*.69,z-.031),(x,y,z)],
             .0044,green,7)
        orb("Pointed tulip leaf",(.012,.004,.044),(vx+dx*.80,vy+dy*.59,z-.051),green,12,6,
            (.23,-.61 if i==0 else .47,1.08*i))
        previous = set(bpy.context.scene.objects)
        for j in range(5):
            a = j*tau/5
            orb("Tulip curved petal",(.014,.009,.026),(x+.011*cos(a),y+.011*sin(a),z+.015),
                (petal,blush)[j%2],10,5,(.20*sin(a),.20*cos(a),a+pi/2))
        join_since(previous,"Layered pink tulip blossom")


def combine(name, objects):
    """Join the meshes of one product or trim assembly, retaining materials and UVs."""
    base = objects[0]
    with bpy.context.temp_override(active_object=base, selected_editable_objects=objects,
                                   selected_objects=objects):
        bpy.ops.object.join()
    base.name = name
    base.data.name = base.name
    return base


def join_since(previous, name):
    created = sorted(set(bpy.context.scene.objects)-previous, key=lambda obj: obj.name)
    return combine(name, created)


def bakery_tickets():
    r = Raster(512,128,0x452E29)
    goods = ("BAGUETTE","CROISSANT","CINNAMON","MELON PAN")
    rng = random.Random(49)
    for i,title in enumerate(goods):
        x = i*128
        r.rect(x+2,2,124,124,0xD9B786)
        r.frame(x+8,8,112,112,0x8D654A)
        for j in range(340):
            r.pixel(x+rng.randrange(10,118),rng.randrange(11,118),0xC5A275)
        for j,letter in enumerate(title):
            r.text(x+11+j*12,44+rng.randrange(-2,3),letter,2,0x4B3028)
        r.line((x+13,66),(x+113,64),0x8D4D3C,2)
        r.text(x+32,87,("280","320","340","260")[i],3,0x5C3930)
        r.ellipse(x+65,23,9,5,0xA77955)
        for j in range(3):
            r.line((x+60+j*4,25),(x+63+j*4,21),0xDDBD92)
    return print_mat("Bakery_KraftHandLetteredCatalog",r,rough=.84)


def transform_group(previous, transform):
    bpy.context.view_layer.update()
    for ob in set(bpy.context.scene.objects) - previous:
        ob.matrix_world = transform @ ob.matrix_world


def baguette(x,y,z,angle,crust,score):
    # A tapered oval cross section with a subtly bowed long axis.
    length = .307
    obj = orb("Baguette golden crust",(.037,.044,length/2),(x,y,z),crust,14,10,(0,pi/2,angle))
    cuts = []
    for i in range(5):
        xx = (i-2)*.047
        path = []
        for t in (-1,-.5,0,.5,1):
            u,v = xx+.013*t,.021*t
            zz = z+.036*(max(.04,1-(u/(length/2))**2-(v/.044)**2)**.5)+.0009
            path.append((x+u*cos(angle)-v*sin(angle),y+u*sin(angle)+v*cos(angle),zz))
        cuts.append((path,.0039,False))
    stroke_mesh("Baguette pale diagonal scoring",cuts,score,6)
    return obj


def croissant(x,y,z,yaw,crust,stripe):
    stations, sides = 15, 10
    points = []
    for i in range(stations):
        a = .1 + (pi-.2)*i/(stations-1)
        points.append((.077*cos(a),.050*sin(a),.013+.005*sin(a)))
    vertices = []
    for i,(px,py,pz) in enumerate(points):
        a = .1 + (pi-.2)*i/(stations-1)
        r = .007+.031*sin(a)**1.1 + .003*(i%2)*sin(a)
        for j in range(sides):
            t = j*tau/sides
            u,v = px+r*cos(t)*cos(a),py+r*cos(t)*sin(a)
            vertices.append((u*cos(yaw)-v*sin(yaw),u*sin(yaw)+v*cos(yaw),pz+r*.73*sin(t)))
    faces = [(sides*i+j,sides*(i+1)+j,sides*(i+1)+(j+1)%sides,sides*i+(j+1)%sides)
             for i in range(stations-1) for j in range(sides)]
    faces.extend([tuple(reversed(range(sides))),
                  tuple(sides*(stations-1)+j for j in range(sides))])
    ob = mesh_obj("Butter croissant curved laminations",vertices,faces,crust,smooth=True,
                  center=(x,y,z))
    ob.data.materials.append(stripe)
    for poly in ob.data.polygons:
        if 3 <= poly.index//sides < stations-3 and poly.index//sides%3==1:
            poly.material_index = 1


def bakery_rack():
    oak = wood("Bakehouse_SmokedOak",0x976246,0x51363A)
    dark = material("Burnished solid oak",0x583D36,.76)
    cane = cane_pattern("Bakery_WovenWillowBaskets",840,84)
    reed = material("Honey-colored willow",0xC99965,.79)
    steel = material("Bread tong stainless steel",0xC9BCAB,.36,.60)
    brass = material("Antique bakehouse brass",0xBD8C56,.39,.5)
    warm = material("Lamp ivory diffuser",0xFFE9B0,.41,glow=.68)
    bag = material("Kraft carry bags",0xCDA573,.9)
    bread = material("Baguette burnished crust",0xC8783D,.72)
    sesame = material("Baguette scored crumb",0xF5C990,.85)
    toasted = material("Baked buttery croissant",0xDD9851,.64)
    butter = material("Golden laminated edges",0xF3B86A,.74)
    roll = material("Cinnamon filling",0x995139,.72)
    melon = material("Golden cookie topping",0xEDBC72,.73)
    signs = bakery_tickets()
    box("Oak grounded storage plinth",(1.72,.603,.117),(0,.008,.0585),dark,.028,3)
    box("Lower kraft bag cubby",(1.653,.57,.055),(0,.013,.253),oak,.019)
    box("Recessed oak rear beadboard",(1.579,.050,1.404),(0,.244,.782),oak,.015)
    for x in (-.785,.785):
        box("Scalloped rack end post",(.122,.58,1.453),(x,.027,.801),oak,.036,4)
        box("Rack brass end shoe",(.130,.591,.039),(x,.025,.119),brass,.012)
    box("Oak crown molding",(1.704,.316,.072),(0,.146,1.614),oak,.025,3)
    box("Rounded cornice brass border",(1.548,.029,.029),(0,-.02,1.596),brass,.006)
    box("Menu hanging lintel", (1.501,.080,.19),(0,.019,1.479),dark,.018)
    for i,x in enumerate((-.517,-.173,.173,.517)):
        box("Hanging paper ticket backing",(.271,.016,.153),(x,-.028,1.48),bag,.005,1)
        graphic("Hand-lettered bread menu card",.254,.141,(x,-.037,1.48),signs,
                crop=((i*128+1)/512,.012,((i+1)*128-1)/512,.988))
        disc("Brass menu tack",.006,.006,(x,-.040,1.544),brass,10,rot=(pi/2,0,0))
    for x in (-.606,.606):
        tube("Gooseneck brass light arm",[(x,-.019,1.585),(x,-.102,1.61),(x,-.175,1.587),
                                         (x,-.185,1.546)],.012,brass)
        lathe("Fluted brass lamp shade",[(.073,-.041),(.069,-.028),(.049,.009),(.031,.027),
              (.017,.029),(.014,.021),(.039,.008),(.064,-.041),(.073,-.041)],
              (x,-.185,1.54),brass,28)
        disc("Warm recessed bulb",.042,.021,(x,-.185,1.51),warm,20)

    for i,zz in enumerate((.438,.753,1.068)):
        before = set(bpy.context.scene.objects)
        box("Inclined willow basket bottom",(1.415,.448,.027),(0,0,zz),reed,.016)
        box("Woven basket front panel",(1.43,.031,.093),(0,-.219,zz+.033),cane,.012)
        graphic("Front woven wicker fiber",1.389,.068,(0,-.235,zz+.033),cane)
        box("Woven basket rear panel",(1.43,.029,.116),(0,.219,zz+.046),cane,.011)
        for x in (-.697,.697):
            box("Willow basket side",(.031,.444,.104),(x,0,zz+.039),cane,.012)
        pts = [(-.686,-.226),(.686,-.226),(.711,-.204),(.711,.204),(.686,.226),
               (-.686,.226),(-.711,.204),(-.711,-.204)]
        tube("Basket braided willow binding",[(x,y,zz+.081) for x,y in pts],.012,reed,8,True)
        if i == 2:
            for j in range(7):
                baguette(-.581+j*.194,.035*(-1)**j,zz+.062,1.02+.11*(j%3),bread,sesame)
        elif i == 1:
            for j in range(6):
                croissant(-.555+j*.222,-.055+.031*(j%2),zz+.033,.20*(-1)**j,toasted,butter)
            for j in range(4):
                croissant(-.466+j*.310,.092+.013*(j%2),zz+.037,.31*(-1)**j,toasted,butter)
        else:
            for j in range(6):
                x,y = -.555+j*.222,-.045+.037*(j%2)
                if j%2 == 0:
                    disc("Puffy cinnamon bun",.075,.065,(x,y,zz+.048),toasted,22)
                    tube("Cinnamon coil",[(x+(r:=.004+.055*k/41)*cos(tau*2.02*k/41),
                          y+r*sin(tau*2.02*k/41),zz+.082) for k in range(42)],.0053,roll,6)
                else:
                    orb("Melon pan round crust",(.073,.067,.045),(x,y,zz+.038),melon,18,9)
                    paths = []
                    for dir in (-1,1):
                        for d in (-.029,0,.029):
                            coords = []
                            for t in (-.045,-.030,-.015,0,.015,.030,.045):
                                a,b = (t+d)*.707,dir*(t-d)*.707
                                c = .045*max(.04,1-(a/.073)**2-(b/.067)**2)**.5
                                coords.append((x+a,y+b,zz+.039+c))
                            paths.append((coords,.0025,False))
                    stroke_mesh("Melon pan scored lattice",paths,bread,5)
        transform_group(before,Matrix.Translation((0,-.055,zz))
                        @ Matrix.Rotation(.20,4,"X") @ Matrix.Translation((0,0,-zz)))
    for i in range(4):
        x = -.563+i*.204
        box("Kraft paper gusset bag",(.160,.104,.109),(x,-.191,.309),bag,.008)
        box("Folded kraft bag edge",(.157,.109,.023),(x,-.190,.362),reed,.004)
        tube("Paper bag handle",[(x+.049*cos(pi*j/12),-.205,.367+.026*sin(pi*j/12))
                                 for j in range(13)],.004,reed,6)
    tube("Stainless bread tongs",[(.36,-.212,.292),(.51,-.218,.292),(.62,-.181,.292),
             (.586,-.133,.296),(.49,-.149,.297),(.356,-.173,.297)],.008,steel)


def bound_spines(name):
    r = Raster(480,192,0x29263B)
    tones = (0x6F3745,0x3D545F,0x69806B,0x7C4E40,0x5D517D,0x4A6256,0x79704F,0x3A5169)
    titles = ("ATLAS","FLORA","TALES","CAFE","POEMS","BIRDS","ORBIT","LORE")
    for i,color in enumerate(tones):
        x = i*60
        r.rect(x,0,60,192,color)
        r.rect(x+2,4,4,184,0xAD8060)
        r.rect(x+55,4,2,184,0x29263B)
        r.frame(x+8,8,43,176,0xD0A671)
        for y in (14,24,144,159,173):
            r.rect(x+8,y,43,3,0xD8AB72)
        r.ellipse(x+29,43,8,7,0xD9B479)
        r.ellipse(x+29,43,5,4,color)
        for j,letter in enumerate(titles[i]):
            r.text(x+24,61+15*j,letter,2,0xEDC98B)
        r.text(x+23,163,str(i+1),1,0xF1D39D)
    return print_mat(name,r,rough=.78)


def book(name,x,y,z,w,d,h,cover,paper,spines,variant,tilt=0):
    body = box(name+" binding",(w,d,h),(x,y,z+h/2),cover,.004,1)
    block = box(name+" ivory page block",(w*.83,d*.87,h*.945),(x,y+.013,z+h/2),
                paper,.002,1)
    spine = graphic(name+" gold stamped spine",w*.94,h*.963,(x,y-d/2-.001,z+h/2),
                    spines,crop=((60*variant+1)/480,.011,(60*(variant+1)-1)/480,.989))
    assembly = combine(name,[body,block,spine])
    if tilt:
        assembly.rotation_euler.y = tilt
    return assembly


def open_book(x,y,z,paper,binding):
    book_w,book_d = .337,.236
    box("Open folio cloth cover",(book_w,book_d,.021),(x,y,z+.011),binding,.009,2,(0,0,.09))
    r = Raster(512,320,0xEEE1BF)
    r.rect(248,5,14,310,0xC4A882)
    r.rect(20,20,220,280,0xF5EACE)
    r.rect(273,20,219,280,0xF5EACE)
    r.frame(27,27,206,266,0xB59368,2)
    r.frame(280,27,205,266,0xB59368,2)
    r.text(56,44,"GARDEN ATLAS",2,0x53463F)
    r.text(296,44,"FIG. 08 / TEA",2,0x53463F)
    for i in range(8):
        r.rect(46,176+i*11,(162,171,143,159,123)[i%5],2,0x8A795F)
        r.rect(298,172+i*11,(166,159,148,131,160)[i%5],2,0x8A795F)
    for i,xx in enumerate((113,382)):
        r.ellipse(xx,124,61,53,0xE7D7AE)
        r.line((xx-16,158),(xx+14,89),0x517553,3)
        for j in range(4):
            r.ellipse(xx-3+(j%2)*23,109+j*11,13,6,0x6C8D59)
        r.ellipse(xx+15,92,8,8,(0xBE7790,0xE0B376)[i])
    figs = print_mat("Library_HandIllustratedOpenFolio",r,rough=.87)
    for i,sign in enumerate((-1,1)):
        xx = x + sign*.079
        box("Book inner page stack",(.158,.219,.020),(xx,y,z+.026),paper,.008,2,(0,0,.09))
        top_graphic("Illustrated reading page",.154,.214,(xx,y,z+.037),figs,.09,
                    crop=(i*.5+.004,.02,(i+1)*.5-.004,.98))


def bankers_lamp(x,y,z,brass,shade,light):
    disc("Banker lamp weighted foot",.079,.029,(x,y,z+.0145),brass,24)
    disc("Lamp base ring",.057,.022,(x,y,z+.034),brass,20,taper=-.008)
    tube("Banker lamp swan stand",[(x,y,z+.041),(x,y,z+.142),(x,y+.021,z+.220),
          (x,y+.025,z+.254),(x,y-.016,z+.275)],.009,brass)
    tube("Banker lamp brass swing yoke",[(x-.107,y-.031,z+.222),(x-.102,y+.011,z+.229),
          (x-.076,y+.019,z+.254),(x+.076,y+.019,z+.254),(x+.103,y+.010,z+.229),
          (x+.107,y-.031,z+.222)],.007,brass)
    box("Green opaline shade",(.220,.105,.076),(x,y-.047,z+.237),shade,.033,4,(-.15,0,0))
    box("Warm opaline shade underside",(.177,.064,.013),(x,y-.049,z+.202),light,.006,2)
    rod("Pull chain",(x+.080,y-.068,z+.218),(x+.082,y-.071,z+.139),.0025,brass,8)
    orb("Pull chain amber knob",(.006,.006,.009),(x+.082,y-.071,z+.136),brass,10,5)


def world_map():
    r = Raster(256,128,0x6BA4A8)
    for y in range(8,128,16):
        r.line((0,y),(255,y),0x88BAB8)
    for x in range(0,256,20):
        r.line((x,0),(x,127),0x88BAB8)
    for continent in (
        [(2,32),(30,17),(55,25),(76,20),(87,42),(68,48),(63,60),(78,72),(64,79),(54,66),(41,63),(22,48)],
        [(64,76),(85,71),(99,86),(94,101),(81,122),(73,113),(72,96)],
        [(112,39),(131,26),(170,24),(175,16),(235,31),(247,43),(228,53),(219,75),(205,65),(190,72),(175,50),(152,45),(148,58),(156,81),(138,102),(124,87),(122,70),(108,59)],
        [(197,93),(217,83),(238,91),(230,111),(206,110)],
    ):
        r.polygon(continent,0xDDC797)
    r.rect(0,0,256,6,0xC6DDCC)
    r.rect(0,120,256,8,0xC6DDCC)
    return print_mat("Library_IllustratedGlobeMap",r,rough=.67)


def library_wall():
    walnut = wood("Library_WarmWalnut",0x85604E,0x503638)
    dark = material("Library inset frame stain",0x533C37,.76)
    brass = material("Tarnished brass fittings",0xBF9358,.39,.57)
    green = material("Dark green lamp opaline",0x28715D,.35)
    light = material("Banker lamp illuminated underside",0xF9E6B5,.46,glow=.6)
    paper = material("Tea-dyed antique page edges",0xDBC198,.87)
    covers = [material("Cloth bound book "+str(i),color,.83) for i,color in enumerate(
        (0x6F3745,0x3D545F,0x69806B,0x7C4E40,0x5D517D,0x4A6256,0x79704F,0x3A5169))]
    spines = bound_spines("Library_HandTooledGiltBookSpines")

    box("Book wall grounded base",(2.15,.407,.112),(0,.105,.056),dark,.023,3)
    box("Walnut raised base cap",(2.115,.379,.040),(0,.111,.125),walnut,.013)
    box("Inlaid bookcase rear",(2.034,.058,1.796),(0,.261,1.013),dark,.018)
    for x in (-1.014,.352,1.012):
        box("Framed walnut pilaster",(.106,.367,1.805),(x,.101,1.019),walnut,.020,3)
        box("Pilaster raised detail",(.043,.020,1.481),(x,-.089,1.065),walnut,.009)
    box("Walnut upper cornice",(2.15,.413,.14),(0,.102,1.95),walnut,.029,3)
    box("Cornice inset brass bead",(2.072,.024,.022),(0,-.106,1.921),brass,.006)
    for row,z in enumerate((.183,.546,.905,1.257,1.603)):
        box("Library thick shelf",(1.277,.356,.047),(-.330,.101,z),walnut,.012)
        box("Library shelf carved front bead",(1.265,.018,.018),(-.329,-.081,z),dark,.005)
        x = -.926
        previous = set(bpy.context.scene.objects)
        for j in range(9):
            i = (row*3+j)%8
            w = .081+.025*((row+j)%4)
            h = .191+.029*((row+j*3)%4)
            if row==2 and j>=6:
                break
            book(f"Bay I shelf {row+1} volume {j+1}",x+w/2,.074,z+.024,w,.237,h,covers[i],
                 paper,spines,i,.085 if j==8 else 0)
            x += w + .012 + .009*(j%3==1)
        if row in (0, 1):
            join_since(previous,f"Curated library volumes shelf {row+1}")
        box("Antique bookend foot",(.14,.165,.016),(.208,.074,z+.033),brass,.004)
        if row in (1,3,4):
            rod("Slanted brass bookend upright",(.248,.07,z+.04),(.239,.07,z+.193),.013,brass)
    for row,z in enumerate((1.018,1.350,1.629)):
        box("Right pier high shelf",(.584,.352,.047),(.683,.105,z),walnut,.010)
        if row==0:
            continue
        for j in range(5):
            i = (row+j+2)%8
            w = .078+.010*(j%3)
            h = .204+.020*((row+j)%4)
            book(f"Bay II shelf {row} volume {j+1}",.444+j*.104,.101,z+.024,w,.225,h,
                 covers[i],paper,spines,i)

    # Small globe next to the top desk bay, with a vertical-reading UV on its equator.
    gx,gy,gz = .682,.068,1.183
    disc("Globe wooden pedestal",.093,.021,(gx,gy,1.052),walnut,24,uv=True)
    disc("Globe brass neck",.040,.037,(gx,gy,1.079),brass,18,taper=-.011)
    globe_texture = world_map()
    globe = orb("Hand-illustrated library globe",(.105,.105,.105),(gx,gy,gz),globe_texture,24,12)
    uv = globe.data.uv_layers.new()
    for face in globe.data.polygons:
        coords = []
        for index in face.loop_indices:
            v = globe.data.vertices[globe.data.loops[index].vertex_index].co
            coords.append((index,(atan2(v.y,v.x)/tau)%1,asin(max(-1,min(1,v.z/.105)))/pi+.5))
        seam = max(u for _,u,_ in coords)-min(u for _,u,_ in coords)>.5
        for index,u,v in coords:
            if seam and u<.5:
                u += 1
            point = globe.data.vertices[globe.data.loops[index].vertex_index].co
            if point.xy.length<1e-5:
                valid = [k+(1 if seam and k<.5 else 0) for j,k,_ in coords if j!=index]
                u = sum(valid)/len(valid)
            uv.data[index].uv = (u,v)
    tube("Globe angled brass meridian",[(gx+.121*sin(tau*i/36)*cos(.28)+.117*cos(tau*i/36)*sin(.28),
          gy-.024,gz+.117*cos(tau*i/36)*cos(.28)-.121*sin(tau*i/36)*sin(.28))
          for i in range(36)],.006,brass,8,True)

    box("Built-in reading table top",(.632,.592,.064),(.697,-.023,.766),walnut,.025,3)
    box("Reading desk drawer fascia",(.604,.062,.114),(.697,-.258,.682),dark,.014)
    rod("Reading desk drawer pull",(.624,-.296,.686),(.770,-.296,.686),.009,brass)
    for x in (.448,.942):
        box("Reading desk tapered front post",(.060,.064,.659),(x,-.248,.338),walnut,.012)
        box("Reading desk foot",(.068,.068,.037),(x,-.25,.0185),brass,.009)
    bankers_lamp(.851,-.130,.80,brass,green,light)
    open_book(.611,-.173,.800,paper,covers[0])

    # The two rails lean into the library wall and carry real round-ended treads.
    for x in (-.835,-.535):
        rod("Leaning ladder solid walnut rail",(x,-.345,.048),(x,-.080,1.785),.024,walnut,14)
        disc("Ladder brass foot",.029,.039,(x,-.345,.0195),brass,16)
        disc("Rail-mounted sliding ladder roller",.037,.028,(x,-.086,1.782),brass,18,rot=(0,pi/2,0))
    for j in range(7):
        z = .228+j*.222
        y = -.345 + (z-.048)*(.265/1.737)
        box("Sliding ladder rounded wooden step",(.317,.084,.032),(-.685,y-.014,z),walnut,.010)
    rod("Ladder guide rail",(-.956,-.109,1.792),(.269,-.109,1.792),.013,brass,12)


def dev_display(mode):
    r = Raster(384,224,0x202941)
    r.rect(0,0,384,24,0x111B33)
    for i,c in enumerate((0xFC8DAA,0xFAD081,0x8CE0C0)):
        r.ellipse(10+i*12,11,3,3,c)
    if mode == "LEVEL":
        r.text(59,8,"MILLENNIUM / TILE MAP",1,0xDAF3FF)
        r.rect(7,30,91,170,0x31435B)
        for i,item in enumerate(("MAP 04","RIVER","BRIDGE","GRASS","TREES","CHECK","PLAY")):
            r.rect(12,37+i*21,80,16,0x566883 if i==3 else 0x27364D)
            r.text(17,41+i*21,item,1,0xE4F7F6)
        terrain = (0x92BB75,0x89B670,0x9BC17C,0x83B067)
        rng = random.Random(31)
        for row in range(11):
            for col in range(18):
                x,y = 104+col*15,31+row*15
                r.rect(x,y,15,15,rng.choice(terrain))
                river = abs(col-(7+row//3))<=1
                road = row in (5,6)
                if river:
                    r.rect(x,y,15,15,0x538FB3)
                    r.rect(x+3,y+5,9,2,0x7CC8CF)
                if road:
                    r.rect(x,y,15,15,0xB58A64 if river else 0xDDD28C)
                    if river:
                        r.rect(x,y+12,15,2,0x815843)
                if (col*7+row*3)%11<4 and not river and not road:
                    r.rect(x+6,y+8,3,5,0x6F6448)
                    r.polygon([(x+1,y+9),(x+7,y+1),(x+13,y+9)],0x47856B)
                    r.rect(x+5,y+3,4,5,0x6CA980)
                r.line((x,y),(x+14,y),0x759D78)
                r.line((x,y),(x,y+14),0x759D78)
        r.frame(262,105,17,17,0xFFED97,2)
        r.rect(268,110,6,9,0xEB8D9C)
        r.text(108,209,"ROOM 04 / RIVERSIDE / 18 X 11",1,0xA7DBDB)
    elif mode == "DEBUG":
        r.text(54,8,"DEV CONSOLE / BUILD 042",1,0xDAF3FF)
        r.rect(8,33,72,132,0x33425A)
        r.text(16,38,"PROJECT",1,0x9CCED8)
        for i,item in enumerate(("MAIN.GD","PLAYER","TILES","NPC","UI","DATA")):
            r.text(16,57+i*16,item,1,0xD4E6E7)
        code = ("FUNC ON READY", "  LOAD STAGE 04", "  FOR ACTOR IN PARTY",
                "    ACTOR.SPAWN", "  SCENE.TEST PATH", "  DEBUG.SHOW GRID",
                "  HUD.SET READY", "  RETURN OK")
        for i,line in enumerate(code):
            y = 39+i*15
            if i==4:
                r.rect(88,y-3,286,14,0x394E68)
            color = (0xC6ACFA,0xF6D69C,0x92E0D1,0xD3EAFA)[i%4]
            r.text(93,y,f"{i+1:02}",1,0x7A9BAC)
            r.text(121,y,line,1,color)
        r.rect(8,169,368,46,0x142B3C)
        r.text(17,178,"2 CLIENTS CONNECTED",1,0x8BE2B1)
        r.text(17,195,"FRAME 016 / ALL CHECKS PASSED",1,0x9CDBE6)
        r.rect(300,175,64,31,0x27564D)
        r.text(319,183,"OK",2,0xD4FACB)
    else:
        r.text(60,8,"CHARACTER LAB / SET 03",1,0xDAF3FF)
        r.rect(9,32,255,178,0xA3BDCF)
        for yy in range(33,211,14):
            r.line((10,yy),(263,yy),0xACC8D8)
        r.ellipse(132,190,48,9,0x819CAE)
        r.ellipse(132,54,32,9,0xEAFAFB)
        r.ellipse(132,54,24,5,0xA3BDCF)
        # Original pixel-art chibi sprite drawn by silhouette layers.
        r.polygon([(87,123),(85,88),(105,68),(153,66),(174,87),(184,128),
                   (171,163),(98,164)],0x4A526F)
        r.polygon([(94,119),(96,89),(111,77),(147,73),(168,89),(175,124),
                   (163,152),(102,151)],0xB492CA)
        r.polygon([(105,103),(160,101),(165,120),(153,139),(113,138),(101,122)],0xF6CFBE)
        r.polygon([(94,118),(98,90),(125,79),(165,88),(169,106),(146,103),
                   (137,91),(129,108),(110,114)],0xCEACDD)
        r.rect(112,115,8,11,0x474A76)
        r.rect(149,114,8,11,0x474A76)
        r.rect(114,116,3,3,WHITE)
        r.rect(151,115,3,3,WHITE)
        r.rect(131,128,8,2,0xCC8294)
        r.polygon([(110,140),(148,139),(164,158),(152,176),(112,176),(100,159)],0xE6F2F3)
        r.polygon([(105,150),(118,144),(130,157),(145,145),(156,155),(144,164),(123,166)],
                  0x4A7FAF)
        r.rect(123,159,16,8,0xF3E6AA)
        for dx in (0,24):
            r.rect(115+dx,174,13,12,0x47577A)
        r.text(276,42,"UNIT 03",1,0xA7DEF1)
        r.text(276,60,"PORTRAIT",1,WHITE)
        for i,c in enumerate((0xB492CA,0x4A526F,0xF6CFBE,0x4A7FAF,0xF3E6AA)):
            r.rect(276,81+i*18,62,13,c)
        r.text(276,186,"EXPORT OK",1,0xB3F6D3)
    return print_mat("Millennium_Dev_"+mode,r,.63,rough=.35)


def monitor(name,x,y,z,w,h,yaw,frame,stand,ui):
    before = set(bpy.context.scene.objects)
    box(name+" wide bezel",(w,.064,h),(x,y,z),frame,.024,3)
    graphic(name+" live viewport",w-.047,h-.045,(x,y-.033,z+.006),ui)
    box(name+" lower chin",(w*.69,.014,.015),(x,y-.030,z-h*.45),stand,.005)
    foot_z = .824
    box(name+" stand foot",(.201,.142,.025),(x,y+.045,foot_z),stand,.011)
    rod(name+" monitor stand",(x,y+.046,foot_z),(x,y+.041,z-h*.23),.024,stand,14)
    turn_group(before,(x,y,0),yaw)


def workstation_keyboard(x,y,z,frame,cap,accent):
    box("Mechanical keyboard rounded case",(.335,.124,.021),(x,y,z+.010),frame,.009)
    vertices, faces, colors = [], [], []
    for row,count in enumerate((12,12,11,10,7)):
        xx = x-.144 + .004*row
        for i in range(count):
            width = .021 if row!=4 or i!=3 else .090
            px = xx+width/2
            yy = y+.047-.023*row
            k = len(vertices)
            for h,scale in ((.018,1),(.027,.81)):
                vertices.extend((px+dx*width*scale/2,yy+dy*.018*scale/2,z+h)
                                for dx,dy in ((-1,-1),(1,-1),(1,1),(-1,1)))
            faces.extend(tuple(k+n for n in f) for f in
                         ((0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)))
            colors.extend([int(i==0 or row==4)]*5)
            xx += width+.004
    obj = mesh_obj("Individually sculpted keyboard keycaps",vertices,faces,cap)
    obj.data.materials.append(accent)
    for face,col in zip(obj.data.polygons,colors):
        face.material_index = col


def wheel_base(x,y,foot,metal,seat_z):
    disc("Chair central hydraulic piston",.029,seat_z-.099,(x,y,(seat_z+.075)/2),metal,16)
    for i in range(5):
        previous = set(bpy.context.scene.objects)
        a = tau*i/5
        xx,yy = x+.153*cos(a),y+.153*sin(a)
        tube("Swept five-point caster arm",[(x,y,.099),(x+.068*cos(a),y+.068*sin(a),.089),
                                          (xx,yy,.052)],.016,foot)
        disc("Chair floor caster",.025,.031,(xx,yy,.025),foot,14,rot=(pi/2,0,a))
        disc("Chair caster hub",.014,.033,(xx,yy,.025),metal,12,rot=(pi/2,0,a))
        join_since(previous,"Chair caster and swept support")


def gaming_chair(x,y,i,white,navy,blue,steel):
    before = set(bpy.context.scene.objects)
    wheel_base(x,y,navy,steel,.45)
    box("White gaming seat shell",(.351,.307,.076),(x,y,.400),white,.038,3)
    box("Blue ergonomic cushion",(.306,.281,.035),(x,y,.4325),blue,.028,3)
    for side in (-1,1):
        box("Raised seat side bolster",(.052,.269,.052),(x+side*.140,y,.422),navy,.021,3)
        rod("Gaming armrest support",(x+side*.167,y+.009,.376),(x+side*.181,y+.024,.536),.013,steel)
        box("Blue padded adjustable armrest",(.047,.164,.033),(x+side*.181,y+.003,.548),blue,.012)
    box("Pale articulated chair back shell",(.330,.079,.441),(x,y+.170,.652),white,.038,4,(.14,0,0))
    box("Blue padded racing chair back",(.267,.057,.354),(x,y+.132,.644),blue,.025,3,(.14,0,0))
    for side in (-1,1):
        box("Racing side bolster",(.071,.047,.272),(x+side*.127,y+.121,.637),navy,.019,3,
            (.125,-side*.14,0))
    box("Dark blue lumbar cushion",(.200,.048,.092),(x,y+.103,.517),navy,.022,3)
    box("White headrest inset",(.168,.041,.078),(x,y+.116,.782),white,.017,3,(.14,0,0))
    vent = []
    for dx in (-.045,.045):
        vent.append(([(x+dx-.027,y+.084,.741),(x+dx+.020,y+.084,.741)],.005,False))
    stroke_mesh("Chair shoulder harness openings",vent,navy)
    seat(f"Seat_{i:02d}",x,y,.45,"sit_desk")
    turn_group(before,(x,y,0),pi)


def dev_cluster():
    white = material("Millennium pearl white composite",0xE9F4F7,.46)
    blue = material("Millennium sky blue composite",0x61C6F4,.49)
    cyan = material("Ice blue LED diffuser",0x9CEBFF,.30,glow=.53)
    navy = material("Millennium deep navy",0x354D70,.51)
    steel = material("Cool satin steel",0xA7BFCE,.35,.5)
    dark = material("Display and electronics graphite",0x24314B,.45)
    pink = material("Peach accent key switches",0xE8A4BE,.59)
    box("Dual-developer work surface",(2.10,.517,.064),(0,.118,.780),white,.026,3)
    box("Blue swept cable fascia",(2.019,.069,.087),(0,.273,.721),blue,.023,3)
    box("Rear rounded cable enclosure",(1.922,.088,.103),(0,.303,.690),navy,.025)
    for x in (-.949,.949):
        box("Blue tech bench floor runner",(.116,.491,.044),(x,.124,.022),blue,.017,3)
        box("Silver reinforced desktop leg",(.074,.091,.707),(x,.252,.379),white,.019,3)
        tube("Swept forward desk support",[(x,-.077,.038),(x,-.046,.211),
              (x,.041,.488),(x,.193,.719)],.028,white,10)
        box("Inset luminous frame strip",(.037,.031,.442),(x,.200,.402),cyan,.008)
    for x,w,mode,yaw in ((-.614,.554,"LEVEL",.19),(0,.632,"DEBUG",0),(.614,.554,"PORTRAIT",-.19)):
        monitor(mode.title()+" monitor",x,.254,1.197,w,.36 if mode=="DEBUG" else .321,
                yaw,navy,steel,dev_display(mode))
    for i,x in enumerate((-.572,.574),1):
        workstation_keyboard(x,-.052,.813,navy,white,blue if i==1 else pink)
        gaming_chair(x,-.211,i,white,navy,blue,steel)
    box("Pressure-sensitive art tablet",(.295,.161,.020),(.292,.083,.826),dark,.014,3,(0,0,-.08))
    box("Drawing tablet active area",(.230,.127,.005),(.305,.081,.838),navy,.004,2,(0,0,-.08))
    rod("Tablet stylus shaft",(.268,.107,.842),(.404,.061,.842),.0047,white,10)
    rod("Tablet stylus grip",(.374,.071,.842),(.404,.061,.842),.0055,blue,10)
    for j in range(3):
        disc("Tablet express key",.005,.005,(.166,.052+.021*j,.838),steel,12)
    box("Retro desktop game development kit",(.294,.210,.125),(-.295,.247,.876),navy,.026,3)
    box("Retro dev kit front panel",(.260,.032,.090),(-.296,.148,.875),dark,.009)
    for i in range(5):
        box("Dev console cooling vent",(.161,.010,.005),(-.291,.207+i*.019,.940),steel,.0017,1)
    for i in range(2):
        box("Developer USB socket",(.037,.009,.018),(-.363+.054*i,.128,.864),steel,.003)
    disc("Console luminous power switch",.012,.006,(-.215,.127,.881),cyan,14,rot=(pi/2,0,0))
    logo = Raster(192,64,0x235580)
    logo.frame(3,3,186,58,0x88DEEC,2)
    logo.text(20,13,"MILLENNIUM",2,0xD3F5FB)
    logo.text(28,39,"GAME DEV DEPT",1,0xB9ECED)
    graphic("Game development department desk plate",.334,.067,(0,-.143,.774),
            print_mat("Millennium_ClubFaceplate",logo,.24))
    r = Raster(96,144,0x4D93D1)
    r.polygon([(48,12),(20,79),(47,72),(35,127),(80,55),(53,61),(68,12)],0xECF597)
    r.text(18,122,"BOOST",2,WHITE)
    cans = print_mat("Millennium_BoostCanArtwork",r)
    for x,y in ((-.828,.044),(.873,.116)):
        disc("Energy drink aluminum can",.033,.119,(x,y,.872),blue,20)
        disc("Aluminum can top",.031,.008,(x,y,.933),steel,20)
        ring("Energy can pull tab",x,y,.938,.011,.007,.0018,steel,16)
        graphic("Energy can lightning label",.051,.093,(x,y-.034,.872),cans)


def prefect_emblem(name):
    r = Raster(288,128,0x3A294A)
    r.frame(3,3,282,122,0xBD8E56,2)
    r.frame(9,9,270,110,0x82647C)
    badge(r,63,62,3)
    r.text(111,33,"GEHENNA",3,0xF0D49A)
    r.text(112,63,"PREFECT TEAM",2,0xF4E4BD)
    r.text(113,86,"ORDER / SERVICE",1,0xCBABC9)
    return print_mat(name,r,rough=.66)


def patrol_map():
    r = Raster(384,224,0xE0D1AA)
    r.frame(3,3,378,218,0x784E56,2)
    r.rect(7,7,370,30,0x4B334D)
    r.text(18,15,"GEHENNA / EVENING PATROL",2,0xF4E2B9)
    rng = random.Random(38)
    for row in range(5):
        for col in range(8):
            x,y = 18+col*44,49+row*28
            r.rect(x,y,35,21,rng.choice((0xB8AA88,0xC6B68D,0xABA583,0xCEA98B)))
            if (row+col)%3:
                r.rect(x+3,y+2,16,9,0x8B7E70)
                r.rect(x+21,y+7,10,10,0xA28E7D)
            else:
                r.ellipse(x+16,y+10,11,8,0x90A382)
    route = [(32,175),(57,155),(57,100),(144,100),(144,128),(234,128),
             (234,72),(321,72),(346,100),(346,155)]
    for a,b in zip(route,route[1:]):
        r.line(a,b,0xAE4763,4)
    for i,(x,y) in enumerate(route[::2],1):
        r.ellipse(x,y,9,9,0x622B49)
        r.text(x-2,y-3,str(i),1,WHITE)
    r.text(17,199,"A / LANTERN WALK   B / WEST GATE   21:00",1,0x593B50)
    badge(r,354,202,1)
    return print_mat("Prefect_AnnotatedPatrolMap",r)


def reports():
    r = Raster(288,360,0xF2E6CC)
    r.frame(8,8,272,344,0xAD8A73,2)
    badge(r,62,58,2)
    r.text(103,29,"GEHENNA",3,0x594158)
    r.text(98,63,"PATROL REPORT",2,0x775260)
    r.line((15,94),(273,94),0xAD8A73,2)
    r.text(23,109,"CASE 024 / NIGHT SHIFT",1,0x483B4B)
    r.text(23,130,"WEST GATE - DISTRICT 04",1,0x483B4B)
    for i,w in enumerate((224,241,234,197,227,206,167,244,232,186)):
        r.rect(23,158+i*14,w,2,0xA2937F)
    r.ellipse(208,268,55,38,0xA84352)
    r.ellipse(208,268,51,34,0xF2E6CC)
    r.ellipse(208,268,46,29,0xA84352)
    r.ellipse(208,268,43,26,0xF2E6CC)
    r.text(173,263,"FILED",2,0x9F3D4F)
    r.text(26,321,"OFFICE COPY / SIGNED",1,0x594158)
    return print_mat("Prefect_RedSealedOfficialReport",r,rough=.86)


def desk_mat():
    r = Raster(384,192,0x392A39)
    rng = random.Random(112)
    for _ in range(5000):
        r.pixel(rng.randrange(384),rng.randrange(192),0x413140)
    r.frame(8,8,368,176,0x846452,3)
    r.frame(15,15,354,162,0xAA8464)
    for x in range(20,366,7):
        for y in (11,178):
            r.rect(x,y,4,1,0xE0B570)
    badge(r,192,95,3,0x392A39,0x947054)
    for x in (46,337):
        r.ellipse(x,45,15,14,0x6E4F4E)
        r.ellipse(x,45,12,11,0x392A39)
    return print_mat("Prefect_GiltTooledLeatherDeskMat",r,rough=.80)


def prefect_flag(x,y,z,brass):
    disc("Desk flag weighted foot",.055,.020,(x,y,z+.01),brass,20)
    rod("Desk flag brass finial post",(x,y,z+.01),(x,y,z+.285),.006,brass,12)
    orb("Flag mast finial",(.010,.010,.012),(x,y,z+.286),brass,12,6)
    flag = Raster(192,160,0x422F5C)
    flag.polygon([(5,6),(184,10),(9,145)],0xC89E65)
    flag.polygon([(14,16),(158,19),(16,124)],0x56366A)
    badge(flag,45,53,2,0x50335F,0xF2D290)
    flag.text(72,30,"G",3,0xF1D99D)
    flag.text(52,62,"04",2,0xECBF85)
    mat = print_mat("Prefect_PurpleGoldDeskPennant",flag)
    v = [(0,0,.252),(.090,-.006,.251),(.196,.004,.247),
         (.096,-.006,.170),(0,0,.087)]
    obj = mesh_obj("Purple gold triangular desk pennant",v,[(0,4,3,1),(1,3,2)],
                   mat,smooth=True,center=(x,y-.006,z))
    uv = obj.data.uv_layers.new()
    for loop in obj.data.loops:
        xx,_,zz = v[loop.vertex_index]
        uv.data[loop.index].uv = (xx/.203+.025,(zz-.072)/.191)
    tube("Pennant metallic gold piping",[(x,y-.008,z+.252),(x+.090,y-.012,z+.251),
          (x+.196,y-.002,z+.247),(x+.096,y-.012,z+.170),(x,y-.008,z+.087)],
          .0027,brass,6,True)


def command_desk():
    walnut = wood("Prefect_CommandBlackCherry",0x864E51,0x4A303C)
    dark = material("Oxblood lacquer",0x522E3C,.68)
    brass = material("Prefect antique gilt fittings",0xBC9063,.41,.55)
    leather = material("Dark aubergine leather",0x3D2E47,.6)
    seam = material("Purple-black leather piping",0x55415B,.58)
    purple = material("Purple bankers glass",0x785679,.41)
    warm = material("Warm shaded lamplight",0xFCE1BC,.49,glow=.54)
    ivory = material("Stacked office stationery",0xEFE0C2,.86)
    burgundy = material("Burgundy document folder",0x884251,.79)
    box("Hand-finished burgundy desktop",(2.05,.612,.075),(0,-.103,.7905),walnut,.027,3)
    box("Oxblood under-top molding",(1.99,.581,.055),(0,-.106,.750),dark,.016)
    box("Gold desktop front inlay",(1.840,.010,.017),(0,-.413,.791),brass,.004)
    box("Recessed carved modesty panel",(1.403,.078,.439),(0,-.356,.493),dark,.024)
    box("Recessed raised walnut panel",(1.268,.027,.339),(0,-.400,.493),walnut,.017)
    box("Shield crest frame",(.455,.036,.210),(0,-.421,.506),brass,.014)
    graphic("Gehanna Prefect Team enamel plaque",.422,.181,(0,-.441,.506),
            prefect_emblem("Prefect_CommandDesk_EnamelShield"))
    for side in (-1,1):
        x = side*.792
        box("Walnut drawer pedestal block",(.384,.552,.732),(x,-.107,.416),walnut,.033,3)
        box("Drawer pedestal plinth",(.437,.585,.097),(x,-.111,.0485),dark,.027,3)
        for i in range(3):
            z = .209+.187*i
            box("Inset drawer raised face",(.325,.039,.142),(x,.177,z),dark,.014)
            tube("Brass crescent drawer handle",[(x-.059,.202,z+.016),(x-.048,.225,z-.005),
                 (x+.048,.225,z-.005),(x+.059,.202,z+.016)],.007,brass)
        for j in range(3):
            box("Front column bevel beading",(.019,.018,.476),
                (x+(j-1)*.041,-.393,.445),brass if j==1 else dark,.005)
    box("Bound leather blotter",(.765,.369,.016),(.029,-.121,.836),leather,.007)
    top_graphic("Gold tooled executive desk mat",.74,.347,(.029,-.121,.845),desk_mat())
    papers = reports()
    for i in range(3):
        x,y = -.611+i*.024,-.086-i*.018
        a = .15-.09*i
        z = .836+i*.025
        box("Layered red patrol dossier",(.286,.224,.019),(x,y,z),burgundy,.007,2,(0,0,a))
        box("Bound report paper stack",(.256,.208,.011),(x+.006,y,z+.013),ivory,.003,1,(0,0,a))
        top_graphic("Red-stamped prefect report",.246,.193,(x+.005,y,z+.020),papers,a)
    bankers_lamp(-.773,-.244,.829,brass,purple,warm)
    prefect_flag(.743,-.281,.829,brass)
    rod("Fountain pen brass clip",(.281,-.073,.857),(.372,-.056,.857),.0032,brass)
    rod("Fountain pen dark shaft",(.237,-.080,.854),(.374,-.055,.854),.006,leather)
    x,y,z = .352,-.071,1.132
    angle = -.23
    box("Folding patrol map easel support",(.379,.048,.342),(x,y+.091,z-.130),dark,.013,3,(.55,0,0))
    box("Tactical map brass frame",(.486,.047,.348),(x,y,z),brass,.016,3,(angle,0,0))
    shift = Euler((angle,0,0)).to_matrix() @ Vector((0,-.025,0))
    graphic("Annotated Gehenna patrol map",.450,.300,Vector((x,y,z))+shift,patrol_map(),(angle,0,0))

    x,y = 0,.351
    wheel_base(x,y,leather,brass,.46)
    box("Executive chair turned wood seat shell",(.420,.341,.057),(x,y,.404),dark,.031,3)
    box("Executive purple-black leather seat",(.389,.316,.048),(x,y,.436),leather,.024,3)
    box("Executive tall channeled back shell",(.408,.086,.652),(x,y+.143,.762),dark,.041,4,
        (.107,0,0))
    for i in range(5):
        box("Soft vertical leather upholstery channel",(.069,.046,.557),((i-2)*.071,y+.097,.760),
            leather if i%2 else seam,.022,3,(.107,0,0))
    box("Padded rolled leather headrest",(.364,.086,.097),(x,y+.106,1.075),leather,.038,4,(.107,0,0))
    for side in (-1,1):
        xx = side*.209
        tube("Curved brass chair arm",[(xx,y+.111,.441),(xx,y+.111,.545),
             (xx,y+.061,.580),(xx,y-.082,.580),(xx,y-.11,.544)],.013,brass)
        box("Soft executive armrest",(.062,.192,.041),(xx,y+.001,.585),leather,.015,3)
    seat("Seat_01",x,y,.46,"sit_desk")


def archive_labels():
    r = Raster(512,192,0x242B43)
    for i in range(8):
        x = i*64
        r.rect(x,0,64,192,(0x533348,0x39475F,0x653D4D,0x36425D)[i%4])
        r.frame(x+6,5,52,182,0xAE8B68)
        r.rect(x+11,18,42,56,0xE6D1A9)
        r.text(x+19,27,"GP",2,0x653D4D)
        r.text(x+19,51,f"{i+1:02}",2,0x33334D)
        r.rect(x+11,90,42,29,0xB08E72)
        r.text(x+16,101,("FILE","LAW","DUTY","LOG")[i%4],1,INK)
        r.ellipse(x+32,150,12,13,0xB49174)
        r.ellipse(x+32,150,8,9,0x27283C)
        r.rect(x+10,174,44,3,0xB49174)
    return print_mat("Prefect_NumberedArchiveBoxLabels",r,rough=.81)


def teapot(x,y,z,obsidian,brass):
    lathe("Obsidian teapot belly",[(0,0),(.060,0),(.086,.012),(.112,.041),(.111,.069),
          (.097,.098),(.074,.112),(.058,.111),(.055,.101),(0,.090)],
          (x,y,z),obsidian,30)
    lathe("Domed teapot lid",[(0,0),(.065,0),(.064,.008),(.044,.023),(.019,.031),(0,.032)],
          (x,y,z+.104),obsidian,26)
    ring("Teapot lid gilt seam",x,y,z+.114,.064,.064,.0028,brass,28)
    orb("Gilt teapot lid finial",(.014,.014,.011),(x,y,z+.140),brass,14,7)
    tube("Curved obsidian teapot spout",[(x-.073,y,z+.061),(x-.106,y,z+.062),
          (x-.143,y-.008,z+.082),(x-.155,y-.016,z+.110),(x-.171,y-.023,z+.120)],
          .015,obsidian,12)
    tube("High loop teapot handle",[(x+.065,y,z+.093),(x+.118,y,z+.120),
          (x+.147,y,z+.105),(x+.157,y,z+.078),(x+.142,y,z+.049),(x+.099,y,z+.035)],
          .010,obsidian,10)


def archive_wall():
    cherry = wood("Prefect_ArchiveOxbloodTimber",0x81505A,0x482F3C)
    dark = material("Archive inlaid burgundy trim",0x553341,.71)
    brass = material("Antiqued gold archive hardware",0xBE9869,.39,.55)
    glass_mat = glass("Slight blue clear archival glazing",alpha=.10)
    paper = material("Antique parchment pages",0xD7BD9A,.85)
    obsidian = material("Obsidian black porcelain",0x3B333E,.38)
    tea = material("Black tea liquor",0x945744,.38)
    label = archive_labels()
    spines = bound_spines("Prefect_GiltStatuteBookSpines")
    binders = [material("Numbered archive binder "+str(i),c,.79)
               for i,c in enumerate((0x533348,0x39475F,0x653D4D,0x36425D))]
    sp_x = -.221
    box("Archive grounded base molding",(1.435,.482,.113),(sp_x,.004,.0565),dark,.026,3)
    box("Archive solid rear wall",(1.362,.050,1.636),(sp_x,.193,.903),dark,.017)
    for x in (-.878,.440):
        box("Archive turned vertical frame",(.102,.441,1.668),(x,.006,.929),cherry,.024,3)
        box("Archive narrow vertical inlay",(.034,.026,1.530),(x,-.221,.948),brass,.007)
    box("Cabinet lower raised panel",(1.289,.401,.170),(sp_x,-.005,.186),cherry,.020)
    box("Archive cornice shaped cap",(1.435,.479,.109),(sp_x,.004,1.8655),cherry,.025,3)
    box("Crest carved top gallery",(1.348,.373,.259),(sp_x,.024,1.718),cherry,.023)
    box("Dark gold gallery line",(1.291,.019,.018),(sp_x,-.165,1.811),brass,.005)
    box("Dark-gold prefect crest medallion",(.550,.034,.166),(sp_x,-.192,1.726),brass,.013)
    graphic("Archive Gehenna crest and seal",.520,.151,(sp_x,-.210,1.726),
            prefect_emblem("Prefect_Archive_Crest"))
    for bay_z in (.286,.605,.929,1.245):
        box("Archive strong recessed shelf",(1.283,.371,.039),(sp_x,.004,bay_z),cherry,.011)
        box("Archive gold shelf beading",(1.259,.013,.014),(sp_x,-.182,bay_z),brass,.004)
    for i,bay_z in enumerate((.306,.625,.949,1.264)):
        for j in range(9):
            x = -.777+j*.137
            h = .194+.016*((j+i)%3)
            if i==1 and j in (2,3,4,5,6):
                index = (j+i)%8
                book("Gilt Gehenna statutes",x,.061,bay_z,.105,.211,h,binders[index%4],
                     paper,spines,index,.08 if j==6 else 0)
            else:
                v = (j+2*i)%8
                body = box("Numbered document case",(.116,.244,h),(x,.037,bay_z+h/2),
                           binders[v%4],.007,1)
                art = graphic("Archive shelf index",.110,h-.010,(x,-.086,bay_z+h/2),label,
                              crop=((64*v+1)/512,.012,(64*(v+1)-1)/512,.988))
                combine(f"Shelf {i+1} numbered document case {j+1}",[body,art])
    for x in (-.545,.105):
        for xx in (x-.297,x+.297):
            box("Glazed door raised side stile",(.041,.046,1.308),(xx,-.198,.940),cherry,.009)
        for z in (.293,.604,.933,1.247,1.581):
            box("Glazed door slender transverse muntin",(.606,.046,.029),(x,-.199,z),cherry,.007)
        graphic("Archive clear glazed door panel",.572,1.266,(x,-.199,.938),glass_mat)
        side = 1 if x<0 else -1
        tube("Gold glass door drop handle",[(x+.256*side,-.225,.826),
             (x+.256*side,-.253,.846),(x+.256*side,-.253,.962),(x+.256*side,-.226,.980)],
             .0068,brass)
        for z in (.432,1.449):
            box("Archive exposed door hinge",(.034,.013,.055),(x-.286*side,-.227,z),brass,.005)
    x,y = .709,-.008
    box("Tea stand ash-trimmed base",(.462,.410,.077),(x,y,.0385),dark,.019,3)
    box("Tea station solid lower support",(.397,.350,.713),(x,y,.406),cherry,.020,3)
    box("Tea station raised drawer front",(.352,.025,.125),(x,-.194,.612),dark,.010)
    tube("Tea drawer small gold pull",[(x-.059,-.208,.627),(x-.055,-.231,.611),
                                    (x+.055,-.231,.611),(x+.059,-.208,.627)],.0065,brass)
    box("Tea station tray work surface",(.462,.429,.049),(x,y,.777),cherry,.023)
    box("Obsidian tea tray",(.421,.375,.024),(x,y,.809),obsidian,.013)
    for xx in (x-.197,x+.197):
        box("Gilded tea tray end trim",(.021,.361,.027),(xx,y,.823),brass,.008)
    teapot(x,.071,.824,obsidian,brass)
    for xx in (x-.092,x+.082):
        disc("Obsidian gilt tea saucer",.062,.012,(xx,-.098,.831),obsidian,24)
        cup("Tea tasting cup",xx,-.098,.838,obsidian,tea,r=.045,h=.057,gold=brass)


@dataclass(frozen=True)
class Model:
    name: str
    dimensions: tuple[float, float, float]
    build: object
    seats: tuple[float, ...] = ()

    @property
    def filename(self):
        return f"ba_{self.name}.glb"


MODELS = (
    Model("angel24_checkout", (1.95, 1.15, .78), checkout),
    Model("angel24_gondola", (1.85, 1.58, .68), gondola),
    Model("angel24_window_bar", (1.80, 1.05, .62), window_bar, (.48, .48)),
    Model("cafe_service_counter", (2.25, 1.32, .84), service_counter),
    Model("cafe_bistro_booth", (1.85, .96, .92), bistro_booth, (.45, .45)),
    Model("bookshop_bakery_rack", (1.72, 1.56, .64), bakery_rack),
    Model("bookshop_library_wall", (2.15, 2.02, .68), library_wall),
    Model("gamedev_dev_cluster", (2.10, 1.38, .86), dev_cluster, (.45, .45)),
    Model("prefect_command_desk", (2.05, 1.32, .95), command_desk, (.46,)),
    Model("prefect_archive_wall", (1.88, 1.92, .50), archive_wall),
)


def mesh_objects():
    return [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]


def bounds(points):
    coordinates = list(zip(*points))
    return tuple(map(min, coordinates)), tuple(map(max, coordinates))


def blender_bounds():
    bpy.context.view_layer.update()
    return bounds(obj.matrix_world @ vertex.co
                  for obj in mesh_objects() for vertex in obj.data.vertices)


def center_and_export(output):
    for obj in mesh_objects():
        bpy.context.view_layer.objects.active = obj
        for modifier in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=modifier.name)

    low, high = blender_bounds()
    cx, cy, z = (low[0]+high[0])/2, (low[1]+high[1])/2, low[2]
    for obj in bpy.context.scene.objects:
        world = obj.matrix_world.copy()
        if obj.type == "MESH":
            for vertex in obj.data.vertices:
                x, y, height = world @ vertex.co
                vertex.co = (x-cx,y-cy,height-z)
            obj.data.update()
            obj.matrix_world = Matrix.Identity(4)
        else:
            world.translation -= Vector((cx,cy,z))
            obj.matrix_world = world

    low, high = blender_bounds()
    assert low[2] == 0.0 and low[0] == -high[0] and low[1] == -high[1], (low, high)
    for image in bpy.data.images:
        assert image.packed_file is not None, image.name

    status = bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB",
                  export_yup=True, export_image_format="AUTO", export_materials="EXPORT",
                  export_apply=True, export_extras=True, export_animations=False)
    if status != {"FINISHED"}:
        raise RuntimeError(f"{output.name}: {status}")


def read_glb(path):
    data = path.read_bytes()
    assert len(data) > 28, f"{path.name} is empty or truncated"
    assert struct.unpack_from("<4sII",data) == (b"glTF",2,len(data)), path.name
    length, kind = struct.unpack_from("<I4s",data,12)
    assert kind == b"JSON" and length % 4 == 0, path.name
    doc = json.loads(data[20:20+length])
    bin_size, kind = struct.unpack_from("<I4s",data,20+length)
    payload = data[28+length:]
    assert kind == b"BIN\0" and bin_size == len(payload), path.name
    assert len(doc["buffers"]) == 1 and "uri" not in doc["buffers"][0], path.name
    png_count = 0
    for img in doc.get("images",[]):
        assert "uri" not in img and img["mimeType"] == "image/png", (path.name,img)
        view = doc["bufferViews"][img["bufferView"]]
        offset = view.get("byteOffset",0)
        assert view["buffer"] == 0 and offset + view["byteLength"] <= len(payload), img
        assert payload[offset:offset+8] == b"\x89PNG\r\n\x1a\n", img
        png_count += 1
    assert png_count, f"{path.name}: no embedded PNG"
    positions = {prim["attributes"]["POSITION"]
                 for geom in doc["meshes"] for prim in geom["primitives"]}
    low, high = zip(*[(doc["accessors"][i]["min"],doc["accessors"][i]["max"]) for i in positions])
    lo, hi = tuple(map(min,zip(*low))), tuple(map(max,zip(*high)))
    return png_count,lo,hi


def validate(model, path):
    png_count,raw_lo,raw_hi = read_glb(path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    result = bpy.ops.import_scene.gltf(filepath=str(path), import_pack_images=True)
    assert result == {"FINISHED"}, (model.name, result)
    meshes = mesh_objects()
    tris = 0
    for obj in meshes:
        obj.data.calc_loop_triangles()
        tris += len(obj.data.loop_triangles)
        for index, mat in enumerate(obj.data.materials):
            if not any(node.type == "TEX_IMAGE" for node in mat.node_tree.nodes):
                continue
            layer = obj.data.uv_layers.active
            assert layer is not None, (path.name, obj.name, mat.name)
            coords = [layer.data[i].uv for face in obj.data.polygons
                      if face.material_index == index for i in face.loop_indices]
            if coords:
                uv_low,uv_high = bounds(coords)
                assert all(b-a > .005 for a,b in zip(uv_low,uv_high)), (
                    path.name, obj.name, mat.name, "collapsed texture coordinates")
    assert 2000 <= tris <= 28000 and len(meshes) >= 20, (model.name, len(meshes), tris)
    assert 3500 <= tris <= 18000 and 25 <= len(meshes) <= 110, (
        model.name, "art budget", len(meshes), tris)
    assert sum(image.packed_file is not None for image in bpy.data.images) == png_count, model.name
    # Convert the imported Blender scene's bounds to glTF coordinates for the report.
    low, high = blender_bounds()
    lo, hi = (low[0],low[2],-high[1]), (high[0],high[2],-low[1])
    assert all(abs(a-b) < .00001 for a,b in zip(lo+hi,raw_lo+raw_hi)), (model.name, lo, hi)
    center_x, center_z = (lo[0]+hi[0])/2, (lo[2]+hi[2])/2
    assert abs(lo[1]) <= .003 and abs(center_x) <= .01 and abs(center_z) <= .01, (
        model.name, lo[1], center_x, center_z)
    dim = tuple(b-a for a,b in zip(lo,hi))
    assert all(abs(a/b-1) <= .15 for a,b in zip(dim,model.dimensions)), (model.name, dim)
    pose_objects = sorted((obj for obj in bpy.context.scene.objects
                           if obj.type=="EMPTY" and obj.get("interaction_pose")=="sit_desk"),
                          key=lambda obj: obj.name)
    assert len(pose_objects) == len(model.seats), model.name
    seats = []
    for locator, expected_height in zip(pose_objects, model.seats):
        x,y,z = locator.matrix_world.translation
        direction = locator.matrix_world.to_3x3() @ Vector((0,-1,0))
        assert abs(z-expected_height) < .001, (model.name, locator.name, z, expected_height)
        hit, point, *_ = bpy.context.scene.ray_cast(bpy.context.evaluated_depsgraph_get(),
                        Vector((x,y,z+.02)),Vector((0,0,-1)),distance=.025)
        assert hit and abs(point.z-z) < .001, (model.name, locator.name, "seat surface", point.z)
        seats.append((locator.name,(x,z,-y),(direction.x,direction.z,-direction.y)))
    return dim,len(meshes),tris,png_count,path.stat().st_size/1000,(lo[1],center_x,center_z),seats


def main():
    from shutil import copyfile

    bpy.app.debug_value = 1
    # Stage the complete wave so a failed verification never publishes a partial wave.
    with TemporaryDirectory(prefix="ba_venue_glb_") as directory:
        staging = Path(directory)
        for model in MODELS:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            model.build()
            print(f"\n=== Export {model.filename} ===",flush=True)
            center_and_export(staging / model.filename)
        report = []
        errors = []
        for model in MODELS:
            try:
                report.append((model,validate(model,staging/model.filename)))
            except (AssertionError, RuntimeError) as exc:
                errors.append(f"{model.filename}: {exc}")
        print("\nPhase 6 Wave 1 / glTF QA (sizes in decimal KB)",flush=True)
        print(f"{'GLB':39} {'Width x Height x Depth (m)':29} {'Meshes':>6} "
              f"{'Tris':>6} {'PNGs':>5} {'KB':>8} {'Origin':>8}")
        for model,(dim,meshes,tris,png,kb,origin,seats) in report:
            dimensions = " x ".join(f"{n:.5f}" for n in dim)
            print(f"{model.filename:39} {dimensions:29} {meshes:6} {tris:6} {png:5} {kb:8.2f} {'PASS':>8}")
        for error in errors:
            print(f"FAIL {error}")
        if errors:
            raise AssertionError(f"{len(errors)} model(s) failed QA")
        print("\nSeat anchors in glTF / Godot (X, Y, Z) and facing vector")
        for model,(_,_,_,_,_,_,seats) in report:
            for name,pos,facing in seats:
                location = ", ".join(f"{n:.5f}" for n in pos)
                direction = ", ".join(f"{0 if abs(n)<.0005 else n:+.3f}" for n in facing)
                print(f"{model.filename:39} {name}  ({location})  ({direction})")
        for model in MODELS:
            copyfile(staging/model.filename,OUT_DIR/model.filename)
        print(f"\nPublished {len(report)} verified GLBs in {OUT_DIR}",flush=True)


if __name__ == "__main__":
    main()

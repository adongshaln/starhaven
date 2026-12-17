"""Generate Phase 6 Wave 1 character furniture with Blender 5.2.4.

All geometry and illustrations are authored here. The thirteen GLBs are staged
and validated together before publication. +Z is up and -Y is front in Blender.
"""

import json
import math
import os
import random
import struct
import tempfile
import zlib
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector


OUT_DIR = Path(__file__).resolve().parents[2] / "assets/library/furniture"
TAU = math.tau
FRONT = (math.pi / 2, 0, 0)
WHITE = (255, 255, 255)


def rgb(color):
    return tuple(bytes.fromhex(color)) if isinstance(color, str) else color


def mix(a, b, weight):
    return tuple(round(x + (y - x) * weight) for x, y in zip(a, b))


class Art:
    """Small RGB raster canvas with top-left pixel coordinates."""

    def __init__(self, width, height, background):
        self.w = width
        self.h = height
        self.rows = [bytearray(bytes(rgb(background)) * width) for _ in range(height)]

    def rect(self, x0, y0, x1, y1, color):
        x0, x1 = max(0, round(x0)), min(self.w, round(x1))
        if x0 >= x1:
            return
        span = bytes(rgb(color)) * (x1 - x0)
        for y in range(max(0, round(y0)), min(self.h, round(y1))):
            self.rows[y][3 * x0:3 * x1] = span

    def oval(self, x, y, rx, ry, color):
        for row in range(max(0, math.ceil(y - ry)), min(self.h, math.floor(y + ry) + 1)):
            dx = rx * math.sqrt(max(0, 1 - ((row - y) / ry) ** 2))
            self.rect(x - dx, row, x + dx + 1, row + 1, color)

    def poly(self, points, color):
        edges = tuple(zip(points, points[1:] + points[:1]))
        for row in range(max(0, math.floor(min(y for x, y in points))),
                         min(self.h, math.ceil(max(y for x, y in points)))):
            y = row + 0.5
            crossings = sorted(x0 + (x1 - x0) * (y - y0) / (y1 - y0)
                               for (x0, y0), (x1, y1) in edges
                               if min(y0, y1) <= y < max(y0, y1))
            for left, right in zip(crossings[::2], crossings[1::2]):
                self.rect(left, row, right, row + 1, color)

    def line(self, points, color, width=1):
        radius = width / 2
        for (x0, y0), (x1, y1) in zip(points, points[1:]):
            length = max(1, math.hypot(x1 - x0, y1 - y0))
            nx, ny = (y1 - y0) * radius / length, (x0 - x1) * radius / length
            self.poly([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny),
                       (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)], color)
            self.oval(x1, y1, radius, radius, color)
        self.oval(*points[0], radius, radius, color)

    def frame(self, x0, y0, x1, y1, color, width=1):
        self.line([(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)], color, width)

    def star(self, x, y, r, color, rays=4):
        points = []
        for i in range(2 * rays):
            angle = i * math.pi / rays - math.pi / 2
            radius = r if i % 2 == 0 else r * 0.32
            points.append((x + radius * math.cos(angle), y + radius * math.sin(angle)))
        self.poly(points, color)

    def gradient(self, top, bottom):
        for y in range(self.h):
            self.rect(0, y, self.w, y + 1, mix(rgb(top), rgb(bottom), y / (self.h - 1)))

    def label(self, x, y, message, color, scale=2):
        for char in message:
            for j, row in enumerate(GLYPHS.get(char, ())):
                for i, bit in enumerate(row):
                    if bit == "1":
                        self.rect(x + i * scale, y + j * scale,
                                  x + (i + 1) * scale, y + (j + 1) * scale, color)
            x += 6 * scale


# Five-column bitmap lettering for texture plates, independent of installed fonts.
GLYPHS = {
    char: tuple(f"{int(row, 16):05b}" for row in pattern.split())
    for char, pattern in {
        "A": "0e 11 11 1f 11 11 11", "B": "1e 11 11 1e 11 11 1e",
        "C": "0e 11 10 10 10 11 0e", "D": "1e 11 11 11 11 11 1e",
        "E": "1f 10 10 1e 10 10 1f", "F": "1f 10 10 1e 10 10 10",
        "G": "0e 11 10 17 11 11 0e", "H": "11 11 11 1f 11 11 11",
        "I": "0e 04 04 04 04 04 0e", "J": "07 02 02 02 12 12 0c",
        "K": "11 12 14 18 14 12 11", "L": "10 10 10 10 10 10 1f",
        "M": "11 1b 15 15 11 11 11", "N": "11 19 15 13 11 11 11",
        "O": "0e 11 11 11 11 11 0e", "P": "1e 11 11 1e 10 10 10",
        "Q": "0e 11 11 11 15 12 0d", "R": "1e 11 11 1e 14 12 11",
        "S": "0f 10 10 0e 01 01 1e", "T": "1f 04 04 04 04 04 04",
        "U": "11 11 11 11 11 11 0e", "V": "11 11 11 11 11 0a 04",
        "W": "11 11 11 15 15 1b 11", "X": "11 11 0a 04 0a 11 11",
        "Y": "11 11 0a 04 04 04 04", "Z": "1f 01 02 04 08 10 1f",
        "0": "0e 11 13 15 19 11 0e", "1": "04 0c 04 04 04 04 0e",
        "2": "0e 11 01 02 04 08 1f", "3": "1e 01 01 0e 01 01 1e",
        "4": "02 06 0a 12 1f 02 02", "5": "1f 10 10 1e 01 01 1e",
        "6": "06 08 10 1e 11 11 0e", "7": "1f 01 02 04 08 08 08",
        "8": "0e 11 11 0e 11 11 0e", "9": "0e 11 11 0f 01 02 0c",
        "-": "00 00 00 1f 00 00 00",
    }.items()
}


def png_chunk(kind, data):
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))


def make_packed_image(name, art, staging):
    header = struct.pack(">IIBBBBB", art.w, art.h, 8, 2, 0, 0, 0)
    pixels = b"".join(b"\0" + row for row in art.rows)
    png = b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", header)
    png += png_chunk(b"IDAT", zlib.compress(pixels, 8)) + png_chunk(b"IEND", b"")
    path = staging / (name + ".png")
    path.write_bytes(png)
    image = bpy.data.images.load(str(path))
    image.name = name
    image.pack()
    require(image.packed_file is not None, f"Image packing failed: {name}")
    return image


def material(name, color, rough=0.68, metal=0.0, glow=0.0, alpha=1.0, image=None, pixel=False):
    def linear(c):
        c /= 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    mat = bpy.data.materials.new(name)
    tint = tuple(linear(channel) for channel in rgb(color)) + (alpha,)
    mat.diffuse_color = tint
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = tint
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Alpha"].default_value = alpha
    if alpha < 1.0:
        mat.surface_render_method = "BLENDED"
    if image is not None:
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = image
        tex.extension = "EXTEND"
        tex.interpolation = "Closest" if pixel else "Linear"
        links.new(tex.outputs["Color"], shader.inputs["Base Color"])
    if glow:
        shader.inputs["Emission Color"].default_value = tint
        shader.inputs["Emission Strength"].default_value = glow
        if image is not None:
            links.new(tex.outputs["Color"], shader.inputs["Emission Color"])
    return mat


def ink(name, art, staging, **kwargs):
    return material(name, "ffffff", image=make_packed_image(name, art, staging), **kwargs)


def palette(**colors):
    return {name: material(name.replace("_", " ").title(), color) for name, color in colors.items()}


def object_from_mesh(name, mesh, mat, at, rotation):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = at
    obj.rotation_euler = rotation
    mesh.materials.append(mat)
    return obj


def mesh_object(name, vertices, faces, mat, at=(0, 0, 0), rot=(0, 0, 0),
                smooth=False, uv=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    if uv is not None:
        layer = mesh.uv_layers.new(name="Artwork")
        for face in mesh.polygons:
            for local, loop_index in enumerate(face.loop_indices):
                layer.data[loop_index].uv = uv(face.index, local, mesh.loops[loop_index].vertex_index)
    if smooth:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    return object_from_mesh(name, mesh, mat, at, rot)


def bevel(obj, width, segments=2):
    mod = obj.modifiers.new("Rounded edges", "BEVEL")
    mod.width = width
    mod.segments = segments
    return obj


def box(name, size, at, mat, edge=0.012, rot=(0, 0, 0), segments=2):
    builder = bmesh.new()
    bmesh.ops.create_cube(builder, size=1.0)
    for vertex in builder.verts:
        for axis in range(3):
            vertex.co[axis] *= size[axis]
    if edge:
        bmesh.ops.bevel(builder, geom=list(builder.edges), affect="EDGES",
                        offset=min(edge, min(size) * 0.44), segments=segments)
    mesh = bpy.data.meshes.new(name)
    builder.to_mesh(mesh)
    builder.free()
    return object_from_mesh(name, mesh, mat, at, rot)


def picture(name, width, height, at, mat, rot=(0, 0, 0)):
    vertices = [(-width / 2, 0, -height / 2), (width / 2, 0, -height / 2),
                (width / 2, 0, height / 2), (-width / 2, 0, height / 2)]
    coords = [(0, 0), (1, 0), (1, 1), (0, 1)]
    return mesh_object(name, vertices, [(0, 1, 2, 3)], mat, at, rot,
                       uv=lambda face, loop, vertex: coords[vertex])


def slab(name, outline, depth, at, mat, edge=0.004, rot=(0, 0, 0), uv_box=None):
    """Extrude an ordered counterclockwise XZ outline toward the back."""
    count = len(outline)
    vertices = [(x, sign * depth / 2, z) for sign in (-1, 1) for x, z in outline]
    faces = [tuple(range(count)), tuple(reversed(range(count, 2 * count)))]
    faces += [(i, i + count, (i + 1) % count + count, (i + 1) % count) for i in range(count)]
    uv = None
    if uv_box is not None:
        width, height = uv_box
        def uv(face, loop, vertex):
            x, _, z = vertices[vertex]
            return x / width + 0.5, z / height + 0.5
    obj = mesh_object(name, vertices, faces, mat, at, rot, uv=uv)
    return bevel(obj, edge) if edge else obj


def oval_outline(rx, rz, count=48):
    return [(rx * math.cos(i * TAU / count), rz * math.sin(i * TAU / count)) for i in range(count)]


def sphere(name, radii, at, mat, rot=(0, 0, 0), segments=16, rings=10):
    builder = bmesh.new()
    bmesh.ops.create_uvsphere(builder, u_segments=segments, v_segments=rings, radius=1.0)
    for vertex in builder.verts:
        for axis in range(3):
            vertex.co[axis] *= radii[axis]
    for face in builder.faces:
        face.smooth = True
    mesh = bpy.data.meshes.new(name)
    builder.to_mesh(mesh)
    builder.free()
    return object_from_mesh(name, mesh, mat, at, rot)


def lathe(name, profile, at, mat, segments=24, rot=(0, 0, 0), uv=False, caps=True):
    """Profile follows the exterior from the bottom and may return down the interior."""
    vertices = [(radius * math.cos(i * TAU / segments), radius * math.sin(i * TAU / segments), z)
                for radius, z in profile for i in range(segments)]
    faces = []
    for row in range(len(profile) - 1):
        for i in range(segments):
            a, b = row * segments + i, row * segments + (i + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    face_count = len(faces)
    if caps:
        faces.extend([tuple(reversed(range(segments))),
                      tuple(range(len(vertices) - segments, len(vertices)))])

    def profile_uv(face, loop, vertex):
        if face >= face_count:
            return 0.5, 0.5
        z_min = min(p[1] for p in profile)
        z_max = max(p[1] for p in profile)
        u = (face % segments + (loop in (1, 2))) / segments
        return u, (vertices[vertex][2] - z_min) / (z_max - z_min)

    obj = mesh_object(name, vertices, faces, mat, at, rot, smooth=True, uv=profile_uv if uv else None)
    if caps:
        for face in list(obj.data.polygons)[-2:]:
            face.use_smooth = False
    return obj


def disc(name, radius, height, at, mat, rot=(0, 0, 0), sides=20):
    inset = min(height * 0.25, radius * 0.14)
    return lathe(name, [(radius - inset, -height / 2), (radius, -height / 2 + inset),
                        (radius, height / 2 - inset), (radius - inset, height / 2)],
                 at, mat, sides, rot)


def tube(name, points, radius, mat, sides=8, closed=False, ref=(0, 1, 0)):
    """Sweep a round profile along a polyline with averaged joint tangents."""
    points = [Vector(point) for point in points]
    count = len(points)
    radii = [radius] * count if isinstance(radius, (float, int)) else radius
    vertices = []
    for i, point in enumerate(points):
        prev = points[(i - 1) % count] if closed or i else point
        following = points[(i + 1) % count] if closed or i < count - 1 else point
        tangent = ((point - prev).normalized() + (following - point).normalized()).normalized()
        u = Vector(ref).cross(tangent)
        if u.length < 0.001:
            u = tangent.orthogonal()
        u.normalize()
        v = tangent.cross(u)
        for side in range(sides):
            angle = side * TAU / sides
            vertices.append(point + radii[i] * (math.cos(angle) * u + math.sin(angle) * v))
    faces = []
    for row in range(count if closed else count - 1):
        for side in range(sides):
            b = (side + 1) % sides
            next_row = ((row + 1) % count) * sides
            faces.append((row * sides + side, row * sides + b, next_row + b, next_row + side))
    if not closed:
        faces += [tuple(reversed(range(sides))), tuple(range(len(vertices) - sides, len(vertices)))]
    return mesh_object(name, vertices, faces, mat, smooth=True)


def ellipse_rail(name, at, a, b, radius, mat, plane="XZ", count=40, sides=8):
    points = []
    for i in range(count):
        x, y, z = at
        angle = i * TAU / count
        x += a * math.cos(angle)
        if plane == "XZ":
            z += b * math.sin(angle)
        else:
            y += b * math.sin(angle)
        points.append((x, y, z))
    return tube(name, points, radius, mat, sides, closed=True,
                ref=(0, 1, 0) if plane == "XZ" else (0, 0, 1))


def rod(name, a, b, radius, mat, sides=10, end=None):
    start, stop = Vector(a), Vector(b)
    length = (stop - start).length
    rotation = (stop - start).to_track_quat("Z", "Y").to_euler()
    profile = [(radius, -length / 2), (end if end is not None else radius, length / 2)]
    return lathe(name, profile, (start + stop) / 2, mat, sides, rotation)


def beam(name, a, b, width, depth, mat, edge=0.007):
    start, stop = Vector(a), Vector(b)
    axis = stop - start
    return box(name, (width, depth, axis.length), (start + stop) / 2, mat, edge,
               axis.to_track_quat("Z", "Y").to_euler())


def cushion(name, size, at, mat, rot=(0, 0, 0), count=40, exponent=.35):
    """Rounded rectangular upholstery, with a flat crown and softly convex sides."""
    w, d, h = size
    plan = [(math.copysign(abs(math.cos(i * TAU / count)) ** exponent, math.cos(i * TAU / count)),
             math.copysign(abs(math.sin(i * TAU / count)) ** exponent, math.sin(i * TAU / count)))
            for i in range(count)]
    profile = [(0.79, -0.5), (0.92, -0.44), (0.985, -0.27), (1, 0),
               (0.985, 0.27), (0.92, 0.44), (0.79, 0.5)]
    vertices = [(u * w * scale / 2, v * d * scale / 2, z * h) for scale, z in profile for u, v in plan]
    faces = [(j * count + i, j * count + (i + 1) % count, (j + 1) * count + (i + 1) % count,
              (j + 1) * count + i) for j in range(len(profile) - 1) for i in range(count)]
    faces += [tuple(reversed(range(count))), tuple(range(len(vertices) - count, len(vertices)))]
    return mesh_object(name, vertices, faces, mat, at, rot, smooth=True,
                       uv=lambda f, l, v: (vertices[v][0] / w + 0.5, vertices[v][1] / d + 0.5))


def cabriole(name, x, y, z, s, wood):
    profile = [(0.024 * s, 0), (0.03 * s, z * 0.10), (0.019 * s, z * 0.21),
               (0.021 * s, z * 0.54), (0.041 * s, z * 0.90), (0.045 * s, z)]
    return lathe(name, profile, (x, y, 0), wood, segments=16)


def tiny_plant(name, at, scale, pot, soil, foliage, seed):
    x, y, z = at
    lathe(name + " ceramic", [(0.037 * scale, 0), (0.05 * scale, 0.066 * scale),
                              (0.054 * scale, 0.067 * scale), (0.054 * scale, 0.078 * scale),
                              (0.043 * scale, 0.078 * scale), (0.039 * scale, 0.021 * scale)],
          at, pot, 20)
    disc(name + " soil", 0.044 * scale, 0.012 * scale, (x, y, z + 0.06 * scale), soil)
    rng = random.Random(seed)
    for i in range(6):
        angle = i * 2.4
        reach = rng.uniform(0.037, 0.062) * scale
        dx, dy = reach * math.cos(angle), reach * math.sin(angle)
        tip = (x + dx, y + dy, z + rng.uniform(0.11, 0.18) * scale)
        rod(name + " shoot", (x, y, z + 0.06 * scale), tip, 0.003 * scale, foliage[i % 2], 6)
        sphere(name + " leaf", (0.036 * scale, 0.018 * scale, 0.007 * scale), tip,
               foliage[i % 2], (0, -0.32, angle), segments=12, rings=6)


def merge_meshes(name, objects):
    """Combine repeatable parts, preserving their disconnected geometry."""
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    objects[0].name = name
    objects[0].data.name = name
    return objects[0]


def quad_curve(a, b, c, steps=12):
    a, b, c = Vector(a), Vector(b), Vector(c)
    return [(1 - t) ** 2 * a + 2 * t * (1 - t) * b + t ** 2 * c
            for t in (i / steps for i in range(steps + 1))]


def require(condition, details):
    if not condition:
        raise RuntimeError(details)


def score_art(title, color):
    art = Art(640, 384, "f6e8d8")
    for page in range(2):
        x = page * 320
        art.rect(x + 5, 4, x + 315, 380, "fff5e4")
        art.frame(x + 18, 15, x + 302, 365, "cdb590", 2)
        art.label(x + 34, 32, title if not page else "NOCTURNE  II", color, 3)
        art.label(x + 34, 62, "ANDANTE", "988474", 2)
        for staff in range(4):
            y = 103 + staff * 61
            for pitch in range(5):
                art.rect(x + 34, y + pitch * 6, x + 288, y + pitch * 6 + 1, "9b8c88")
            for bar in range(4):
                px = x + 34 + bar * 63
                art.rect(px, y, px + 1, y + 25, "665965")
                for note in range(4):
                    nx = px + 10 + note * 12
                    ny = y + 26 - 3 * ((page * 3 + staff * 2 + bar * 3 + note * 5) % 11)
                    art.oval(nx, ny, 4, 2.5, color)
                    art.rect(nx + 3, ny - 17, nx + 5, ny + 1, color)
                    if note in (1, 3):
                        art.poly([(nx + 3, ny - 17), (nx + 10, ny - 13),
                                  (nx + 10, ny - 8), (nx + 3, ny - 12)], color)
        art.label(x + 277, 343, str(page + 1), "988474", 2)
    art.rect(317, 3, 323, 381, "ad927e")
    return art


def amp_art():
    art = Art(512, 512, "30232c")
    art.gradient("3e3039", "1e1822")
    art.frame(8, 8, 504, 504, "bc876b", 4)
    art.rect(20, 18, 492, 105, "241c26")
    art.label(31, 32, "SUGAR RUSH", "ead1ae", 3)
    art.label(34, 66, "BASS CLUB", "d7789f", 2)
    for i in range(7):
        x = 238 + i * 35
        art.oval(x, 60, 12, 12, "0d0c11")
        art.oval(x, 59, 8, 8, "705964")
        art.line([(x, 58), (x - 4 + i % 3 * 4, 52)], "edc28a", 2)
        art.rect(x - 9, 79, x + 10, 81, "aa8e83")
    for y in range(119, 490, 4):
        for x in range(21 + (y % 8 == 3) * 3, 490, 6):
            shade = 13 * math.sin((x - 256) * 0.029) * math.sin((y - 270) * 0.023)
            color = tuple(round(c + shade) for c in (115, 89, 89))
            art.rect(x, y, x + 4, y + 2, color)
            art.rect(x + 3, y + 2, x + 5, y + 4, "513c42")
    art.frame(21, 116, 491, 490, "ad7f6a", 3)
    art.rect(351, 447, 475, 470, "291e2b")
    art.label(358, 452, "RUSH B-04", "e8bd8d", 2)
    return art


def pixel_town():
    art = Art(160, 120, "91cff1")
    art.gradient("69b9ec", "d4ecf1")
    art.oval(118, 22, 12, 12, "ffe4a8")
    for x, y, scale in [(19, 26, 1), (54, 13, 0.8), (135, 40, 0.75), (99, 33, 0.55)]:
        art.rect(x - 16 * scale, y, x + 15 * scale, y + 5 * scale, "f9f9e9")
        art.rect(x - 9 * scale, y - 4 * scale, x + 10 * scale, y, "f9f9e9")
        art.rect(x - 4 * scale, y - 7 * scale, x + 6 * scale, y - 4 * scale, "f9f9e9")
    art.poly([(0, 72), (17, 50), (25, 55), (43, 36), (60, 55), (73, 46),
              (94, 65), (123, 46), (160, 64), (160, 88), (0, 88)], "9cbaca")
    art.poly([(0, 75), (24, 56), (49, 67), (78, 57), (106, 70),
              (134, 55), (160, 64), (160, 105), (0, 105)], "83b5a8")
    art.rect(0, 79, 160, 120, "82b478")
    art.poly([(27, 120), (61, 91), (104, 84), (125, 84), (83, 101), (62, 120)], "e2c79d")
    for x, y, w, h, wall, roof in [
        (10, 64, 25, 22, "fff0cb", "bd7186"), (37, 70, 19, 19, "e8efe1", "6c8fae"),
        (63, 57, 24, 27, "fff2cd", "758db3"), (98, 65, 23, 19, "f4d3b3", "b86c79"),
        (127, 63, 21, 25, "e7efdf", "628eac"), (16, 89, 24, 24, "f5cfac", "ac6d86"),
        (112, 89, 24, 22, "fff1cd", "8497ba"),
    ]:
        art.rect(x, y, x + w, y + h, wall)
        art.rect(x + w - 4, y, x + w, y + h, mix(rgb(wall), rgb("717b9c"), 0.28))
        art.poly([(x - 3, y + 1), (x + w / 2, y - 12), (x + w + 3, y + 1)], roof)
        for dx in (4, w - 9):
            art.rect(x + dx, y + 5, x + dx + 5, y + 12, "577394")
            art.rect(x + dx + 1, y + 6, x + dx + 2, y + 11, "bdd4d4")
        art.rect(x + w / 2 - 2, y + h - 9, x + w / 2 + 3, y + h, "9e756e")
    art.rect(71, 36, 78, 59, "fff1d3")
    art.poly([(68, 40), (75, 29), (81, 40)], "7b86ab")
    art.rect(73, 42, 77, 47, "5a6e94")
    for x, y in [(5, 78), (58, 82), (86, 79), (151, 94), (102, 109), (50, 104)]:
        art.rect(x - 1, y - 3, x + 2, y + 8, "8e6954")
        art.rect(x - 5, y - 10, x + 5, y + 1, "548879")
        art.rect(x - 3, y - 13, x + 3, y - 5, "73a88c")
    rng = random.Random(301)
    for _ in range(120):
        x, y = rng.randrange(160), rng.randrange(96, 120)
        art.rect(x, y, x + 2, y + 1, rng.choice(("d9b37b", "da90a3", "a8c584", "fff2cb")))
    return art


def bike_art():
    art = Art(384, 192, "204163")
    art.gradient("2a5274", "182b49")
    art.frame(7, 7, 377, 185, "80b9cb", 3)
    art.poly([(13, 119), (64, 53), (114, 119)], "74c2d9")
    art.poly([(35, 119), (76, 80), (105, 119)], "244565")
    art.poly([(47, 120), (63, 89), (79, 120)], "f1e5be")
    art.label(129, 42, "ABYDOS", "e9f4f4", 5)
    art.label(132, 90, "ROAD SERVICE", "90cae4", 2)
    for x in range(17, 365, 28):
        art.poly([(x, 153), (x + 12, 139), (x + 23, 139), (x + 11, 153)], "4f8ab5")
    art.label(274, 164, "TEAM 05", "e0c99f", 2)
    return art


def weave(art, background, thread, spacing=4):
    color = rgb(background)
    line = rgb(thread)
    for y in range(0, art.h, spacing):
        art.rect(0, y, art.w, y + 1, mix(color, line, 0.32))
    for x in range(2, art.w, spacing):
        art.rect(x, 0, x + 1, art.h, mix(color, line, 0.20))


def whale_art():
    art = Art(512, 256, "80c7e7")
    for y in range(256):
        t = abs(y - 114) / 144
        tint = mix(rgb("9bd6ee"), rgb("5a9cc7"), min(1, t))
        if 171 < y < 240:
            tint = mix(rgb("e9f1ef"), rgb("c9e2ed"), abs(y - 200) / 58)
        art.rect(0, y, 512, y + 1, tint)
    for y in range(0, 256, 4):
        art.rect(0, y, 512, y + 1, mix(rgb("92c7de"), tuple(art.rows[y][:3]), 0.82))
    for y in (111, 22):
        art.line([(123, y + 2), (130, y - 3), (136, y - 3), (145, y + 1)], "294f79", 4)
        art.line([(65, y + 17), (76, y + 22), (88, y + 22), (100, y + 17)], "456a90", 4)
        art.oval(151, y + 12, 9, 3.5, "ecb6c0")
    for d in range(3):
        art.line([(86, 188 + d * 9), (135, 190 + d * 9), (209, 188 + d * 9)], "b2cddd", 2)
    return art


def daybed_art():
    art = Art(384, 384, "e9bcad")
    weave(art, "e9bcad", "f8e5c9")
    for x in (35, 54, 330, 349):
        art.rect(x, 0, x + 3, 384, "f8e3d2")
    for j in range(5):
        for i in range(5):
            x, y = 71 + i * 59, 37 + j * 77
            art.poly([(x - 6, y), (x, y - 8), (x + 6, y), (x, y + 8)], "f5dbbf")
    return art


def cloud_scroll(art, x, y, scale, color):
    pattern = [(-23, 5), (-11, 5), (-10, 0), (-7, -3), (-1, -3), (0, -9), (6, -13),
               (14, -12), (18, -7), (17, -2), (11, 0), (6, -2), (7, -6), (12, -7)]
    art.line([(x + dx * scale, y + dy * scale) for dx, dy in pattern], color, 2 * scale)
    art.line([(x - 16 * scale, y + 10 * scale), (x + 23 * scale, y + 10 * scale),
              (x + 27 * scale, y + 6 * scale), (x + 33 * scale, y + 6 * scale)], color, 1.3 * scale)


def brocade_art(jade=False):
    base, thread, gold = ("669989", "b4c6a8", "eac78c") if jade else ("193c43", "4b6a66", "c39d60")
    art = Art(512, 512, base)
    weave(art, base, thread)
    art.frame(14, 14, 498, 498, gold, 3)
    art.frame(25, 25, 487, 487, gold)
    for y in (17, 475):
        for x in range(30, 483, 21):
            art.line([(x, y + 1), (x, y + 9), (x + 13, y + 9),
                      (x + 13, y + 3), (x + 4, y + 3), (x + 4, y + 6),
                      (x + 9, y + 6)], gold, 1.3)
    for row in range(6):
        for column in range(5):
            cloud_scroll(art, 63 + column * 91 + (row % 2) * 17, 69 + row * 72, 1.06, gold)
            art.star(76 + column * 91, 94 + row * 72, 4, thread)
    return art


def ink_landscape():
    width, height = 1088, 784
    art = Art(width, height, "f4e9cf")
    art.gradient("f7eedb", "dedbc1")
    rng = random.Random(302)
    art.oval(750, 147, 53, 53, "e4b38e")
    for layer, (baseline, color, amplitude) in enumerate([
        (370, "d3d5bc", 142), (435, "b8c5ab", 170),
        (517, "91a895", 205), (601, "718e82", 192), (738, "546f65", 206),
    ]):
        points = [(-15, height)]
        for x in range(-15, width + 24, 12):
            wave = 0.5 + 0.25 * math.sin(x * 0.012 + layer * 1.52)
            wave += 0.22 * math.sin(x * 0.022 + layer * 2.26)
            y = baseline - amplitude * wave + rng.uniform(-11, 11)
            points.append((x, y))
        art.poly(points + [(width + 25, height)], color)
        for i in range(34):
            x = rng.randrange(width)
            y = baseline - amplitude * 0.32 + rng.randrange(58)
            col = mix(rgb(color), rgb("e3e1c9"), rng.uniform(0.07, 0.24))
            art.line([(x, y), (x + rng.randrange(9, 31), y + rng.randrange(2, 9))], col, 2)
    for x, y, w in [(48, 494, 390), (580, 558, 430), (244, 594, 468), (406, 701, 232)]:
        art.oval(x + w / 2, y, w / 2, 9, "b6c5ae")
        art.oval(x + w * 0.42, y - 4, w * 0.33, 3, "d1d5bb")
    for x, y, size in [(157, 710, 1.3), (211, 699, 0.88), (909, 731, 1.06), (1000, 753, 0.85)]:
        art.line([(x, y), (x - 9 * size, y - 53 * size),
                  (x + 4 * size, y - 95 * size), (x + 18 * size, y - 160 * size)], "3a534c", 7 * size)
        for i in range(5):
            cx, cy = x + (i % 2 * 2 - 1) * (32 - 2 * i) * size, y - (67 + 20 * i) * size
            art.line([(x, cy + 13 * size), (cx, cy)], "3a534c", 3 * size)
            for j in range(5):
                art.oval(cx + (j - 2) * 7 * size, cy + rng.randrange(-7, 5) * size,
                         (15 + j) * size, 6 * size, ("476359", "526e60", "688171")[j % 3])
    for x, y in [(474, 220), (513, 233), (549, 211)]:
        art.line([(x - 10, y - 3), (x, y + 2), (x + 8, y - 2)], "768779", 2)
    art.rect(1029, 76, 1052, 104, "ac6450")
    art.frame(1032, 79, 1049, 101, "efd9c0", 2)
    art.line([(1036, 84), (1044, 84), (1044, 96), (1037, 92), (1046, 92)], "efd9c0", 2)
    return art


def porcelain_art():
    art = Art(576, 352, "f1efe0")
    art.gradient("e5e9e3", "fff4df")
    for y in (15, 24, 290, 300, 329, 338):
        art.rect(0, y, 576, y + 3, "325e8a")
    for i in range(8):
        x = i * 72 + 36
        cloud_scroll(art, x, 133 + i % 2 * 32, 0.73, "4c78a3")
        for shift in (-22, 22):
            art.line([(x, 239), (x + shift * 0.60, 207), (x + shift, 183)], "4d7498", 2)
            art.oval(x + shift + 1, 184, 7, 3, "507da7")
        for n in range(5):
            angle = n * TAU / 5
            art.oval(x + math.cos(angle) * 13, 236 + math.sin(angle) * 11, 8, 6, "4975a3")
        art.oval(x, 236, 4, 4, "e1e4d7")
    return art


def mika_lace():
    art = Art(512, 512, "edafc9")
    art.gradient("f9d3e2", "eaa3c2")
    for d in range(-512, 1024, 49):
        art.line([(d, 0), (d + 512, 512)], "f4bfd5", 1)
        art.line([(d, 0), (d - 512, 512)], "e8a6c6", 1)
    art.frame(12, 12, 500, 500, "fff3ed", 3)
    art.frame(27, 27, 485, 485, "f9e3e7", 2)
    for y in (24, 488):
        for x in range(31, 489, 17):
            art.oval(x, y, 8, 5, "fff4ed")
            art.oval(x, y, 4, 2, "e6a5c0")
    for j in range(5):
        for i in range(5):
            x, y = 60 + i * 97 + (j % 2) * 13, 64 + j * 96
            art.star(x, y, 11, "fff2dd")
            art.oval(x + 32, y + 24, 10, 10, "ffe8d1")
            art.oval(x + 37, y + 21, 8, 8, "f3b9cf")
            art.star(x - 17, y + 20, 4, "fff6eb")
    return art


def mirror_art():
    art = Art(384, 512, "b1bbd3")
    art.gradient("e7e3ef", "9dabc5")
    art.oval(177, 158, 143, 157, "dce0ee")
    art.poly([(-10, 114), (288, 0), (347, 0), (-10, 181)], "fff4f0")
    art.poly([(-10, 202), (463, 20), (463, 52), (-10, 235)], "edf0f3")
    art.poly([(-10, 343), (420, 183), (420, 202), (-10, 362)], "bfcce1")
    art.star(289, 112, 14, "fff7ed")
    art.star(311, 140, 6, "fff7ed")
    return art


def request_board_art():
    art = Art(640, 512, "a87b55")
    rng = random.Random(68)
    for _ in range(4400):
        x, y = rng.randrange(640), rng.randrange(512)
        art.rect(x, y, x + rng.randrange(2, 7), y + rng.randrange(1, 4),
                 rng.choice(("926446", "ad835d", "b48a63", "9b694a", "bb916a")))
    art.rect(21, 20, 619, 118, "462637")
    art.frame(28, 27, 611, 111, "bd9464", 2)
    art.label(49, 44, "PROBLEM SOLVER", "efdbb8", 4)
    art.label(510, 36, "68", "e4a784", 9)
    art.label(52, 80, "REQUEST BOARD", "c78d82", 2)
    for i, (x, y, w, h) in enumerate([(44, 147, 163, 156), (229, 139, 157, 142), (410, 154, 173, 172),
                                      (61, 326, 187, 141), (273, 299, 155, 178), (451, 354, 132, 109)]):
        art.poly([(x + 3, y + 7), (x + w + 6, y + 2), (x + w + 9, y + h + 10),
                  (x + 9, y + h + 12)], "72513f")
        paper = ("f6deae", "eadac6", "e6b59f")[i % 3]
        art.poly([(x, y), (x + w, y - 4), (x + w + 2, y + h), (x + 4, y + h + 3)], paper)
        art.label(x + 10, y + 17, ("WANTED", "CASE 08", "REQUEST", "PENDING", "CASE 12", "URGENT")[i],
                  "784654", 2)
        for line_index in range(4):
            y0 = y + 43 + 13 * line_index
            art.rect(x + 12, y0, x + w - rng.randrange(14, 51), y0 + 2, "94796c")
        art.oval(x + w * 0.5, y + 4, 6, 5, "aa4e55")
        if h >= 140:
            art.frame(x + w - 55, y + h - 32, x + w - 15, y + h - 16, "b56563", 3)
    return art


def ledger_art(trend):
    art = Art(512, 330, "e8f2fc")
    art.rect(0, 0, 512, 50, "243b63")
    art.label(18, 16, "SEMINAR", "e6f7fd", 3)
    art.label(334, 20, "FY 26   ONLINE", "8de4da", 2)
    title = "BUDGET FORECAST" if trend else "EXPENSE LEDGER"
    art.label(21, 69, title, "27507d", 3)
    if trend:
        art.rect(21, 109, 490, 284, "f9fcff")
        for y in range(124, 268, 26):
            art.rect(49, y, 467, y + 1, "cedde9")
        for x in range(50, 467, 56):
            art.rect(x, 115, x + 1, 265, "d7e5f1")
        coords = [(x, 237 - 7 * i - (i % 3) * 13 + (i % 5 == 3) * 28)
                  for i, x in enumerate(range(55, 468, 42))]
        art.poly(coords + [(coords[-1][0], 265), (55, 265)], "cee5f8")
        art.line(coords, "3d7cc8", 4)
        art.line([(x, y - 21 + (i % 3) * 8) for i, (x, y) in enumerate(coords)], "45aaa8", 3)
        for x, y in coords:
            art.oval(x, y, 3, 3, "386cac")
    else:
        art.rect(21, 108, 491, 137, "5c83ae")
        for x, label in [(30, "CODE"), (145, "CATEGORY"), (336, "ACTUAL"), (419, "PLAN")]:
            art.label(x, 117, label, "ffffff", 2)
        for i, name in enumerate(("OPERATIONS", "SUPPLIES", "PROJECTS", "TRAVEL", "RESERVE", "TOTAL")):
            y = 138 + 24 * i
            art.rect(22, y, 491, y + 24, "f9fcff" if i % 2 == 0 else "dae7f5")
            art.label(32, y + 6, f"{210 + i * 11}", "41678c", 2)
            art.label(145, y + 6, name, "41678c", 2)
            art.label(339, y + 6, str(480 + i * 61), "2c5781", 2)
            art.label(424, y + 6, str(490 + i * 62), "2c5781", 2)
    art.rect(23, 295, 490, 317, "cce5ea")
    art.label(31, 299, "BALANCE VERIFIED", "356882", 2)
    return art


def stained_glass():
    art = Art(384, 384, "3f3758")
    art.gradient("6a577e", "322b4d")
    art.poly([(14, 365), (14, 90), (100, 18), (284, 18), (370, 90), (370, 365)], "646e9d")
    art.frame(21, 22, 363, 363, "e8b777", 5)
    for x, y in [(62, 60), (322, 60), (62, 322), (322, 322)]:
        art.star(x, y, 26, "f3c97f", 4)
    rng = random.Random(202)
    colors = ("de6d86", "f7aa84", "f4d182", "89c7bf", "8ba8e1", "b591cd")
    center = (192, 192)
    art.oval(*center, 143, 143, "30273f")
    art.oval(*center, 135, 135, "f7d297")
    art.oval(*center, 124, 124, "443d64")
    for i in range(12):
        angle = i * TAU / 12
        points = []
        for delt, radius in [(0.0, 118), (0.24, 86), (0.17, 53), (0, 36), (-0.17, 53), (-0.24, 86)]:
            points.append((192 + math.cos(angle + delt) * radius, 192 + math.sin(angle + delt) * radius))
        art.poly(points, colors[i % len(colors)])
        art.line(points + [points[0]], "403451", 4)
        art.line([points[0], points[3]], colors[(i + rng.randrange(1, 4)) % len(colors)], 2)
    art.oval(*center, 31, 31, "3e3152")
    art.oval(*center, 25, 25, "f8d795")
    art.star(*center, 19, "fff0bf", 8)
    return art


def build_hina(staging):
    m = palette(ebony="191622", trim="53435a", felt="6a344e",
                ivory="fbf3e4", velvet="67507b", seam="9876a1", ceramic="efe2cb",
                soil="53463d", sage="6b8e76", leaf="91a080")
    m["case"] = material("Deep purple satin piano lacquer", "2c2234", .36)
    brass = material("Brushed aged brass", "ca9a5d", 0.39, 0.53)
    amber = material("Amber opaline lamp", "ffc17a", 0.47, glow=0.55)
    score = ink("Hina nocturne engraved score", score_art("MOON NOCTURNE", "49384c"), staging)
    box("Upright piano soundboard case", (1.43, .383, .953), (0, .220, .517), m["case"], .027)
    box("Moulded bottom plinth", (1.46, .410, .080), (0, .208, .055), m["ebony"], .021)
    box("Hinged top lid", (1.48, .424, .040), (0, .208, 1.010), m["case"], .016)
    box("Lid shadow seam", (1.423, .009, .013), (0, .002, .983), m["trim"], .003)
    box("Recessed pedals kickboard", (1.24, .025, .393), (0, .021, .312), m["trim"], .019)
    box("Inset lower fallboard", (1.19, .017, .352), (0, .004, .315), m["case"], .012)
    box("Raised nameboard", (1.345, .040, .169), (0, -.005, .833), m["case"], .013)
    box("Open fallboard lip", (1.337, .044, .024), (0, -.027, .762), m["trim"], .008)
    box("Keyboard support shelf", (1.458, .254, .066), (0, -.045, .666), m["case"], .013)
    box("Keyboard red felt guide", (1.30, .013, .013), (0, -.021, .714), m["felt"], .004)
    for s in (-1, 1):
        box("Piano cheek block", (.070, .218, .082), (s * .687, -.067, .719), m["ebony"], .010)
        box("Keyboard shelf column", (.079, .084, .580), (s * .672, -.104, .337), m["case"], .015)
        box("Piano floor runner", (.113, .503, .044), (s * .668, .144, .022), m["ebony"], .011)
        box("Pilaster brass shoe", (.080, .087, .038), (s * .672, -.105, .063), brass, .008)
        box("Recessed border inlay", (.013, .010, .340), (s * .575, -.008, .315), brass, .003)
    whites, blacks = [], []
    pitch_classes = {1, 3, 6, 8, 10}
    pitch_width = 1.294 / 52
    for midi in range(21, 109):
        note = midi % 12
        octave = midi // 12 - 1
        note_names = ("C", "Cs", "D", "Ds", "E", "F", "Fs", "G", "Gs", "A", "As", "B")
        name = f"Piano key {note_names[note]}{octave}"
        if note in pitch_classes:
            x = -0.647 + len(whites) * pitch_width
            blacks.append(box(name, (.0144, .087, .021), (x, -.067, .730), m["ebony"], .0025, segments=1))
        else:
            x = -0.647 + (len(whites) + 0.5) * pitch_width
            whites.append(box(name, (pitch_width - .00125, .145, .023), (x, -.099, .7085),
                              m["ivory"], .0018, segments=1))
    require((len(whites), len(blacks)) == (52, 36), "Hina keyboard must have 52 white and 36 black keys")
    merge_meshes("Keyboard 52 separate ivory keys A0 to C8", whites)
    merge_meshes("Keyboard 36 separate ebony accidentals", blacks)
    for x in (-.087, 0, .087):
        slab("Cast brass pedal", [(-.014, -.008), (.014, -.008), (.023, .007),
                                 (.019, .019), (-.021, .019), (-.023, .008)],
             .150, (x, -.054, .100), brass, .005, (-.12, 0, 0))
        box("Pedal ferrule", (.038, .035, .042), (x, .018, .105), m["ebony"], .006)
    stand_angle = -.24
    box("Slanted hinged score rest", (.617, .025, .266), (0, .012, 1.012), m["case"], .013,
        (stand_angle, 0, 0))
    box("Score ledge with brass edge", (.635, .070, .019), (0, -.046, .888), brass, .004)
    box("Score binding", (.539, .014, .221), (0, -.005, 1.017), m["felt"], .007, (stand_angle, 0, 0))
    xs = (-.260, -.205, -.129, -.055, 0, .055, .129, .205, .260)
    vertices = [(x, -.021 - math.sin(stand_angle) * z - .012 * math.sin(math.pi * abs(x) / .260),
                 1.017 + z * math.cos(stand_angle)) for z in (-.104, .104) for x in xs]
    faces = [(i, i + 1, i + 10, i + 9) for i in range(8)]
    mesh_object("Open nocturne score leaf spread", vertices, faces, score,
                uv=lambda f, l, v: (xs[v % 9] / .520 + .5, float(v // 9)))
    disc("Amber piano lamp foot", .081, .022, (.490, .176, 1.039), brass)
    tube("Bent brass lamp neck", [(.49, .176, 1.047), (.49, .176, 1.155), (.49, .156, 1.187),
                                 (.49, .122, 1.198), (.49, .075, 1.198)], .008, brass)
    box("Rounded amber bar lamp", (.324, .100, .054), (.478, .048, 1.201), brass, .025, segments=3)
    cushion("Opal amber light diffuser", (.278, .071, .016), (.478, .038, 1.177), amber)
    tiny_plant("Piano maidenhair", (-.510, .196, 1.03), 1.1, m["ceramic"], m["soil"],
               (m["sage"], m["leaf"]), 19)
    by = -.329
    for x in (-.232, .232):
        for y in (by - .085, by + .085):
            cabriole("Turned piano bench leg", x, y, .356, .88, m["case"])
    box("Bench apron", (.561, .212, .059), (0, by, .352), m["case"], .012)
    cushion("Seat | Hina bench", (.590, .245, .077), (0, by, .4015), m["velvet"])
    ellipse_rail("Bench velvet welt", (0, by, .402), .291, .118, .0035, m["seam"], "XY")
    for x in (-.165, 0, .165):
        disc("Velvet covered tuft", .009, .005, (x, by, .439), m["velvet"], sides=12)


def build_kazusa(staging):
    m = palette(wine="793550", edge="3d2335", pearl="e9d7cd", walnut="8b5357", ebony="332835",
                amp="44343d", rubber="26232c", mat="514250", steel="aeb5bc", led="e18aa2", rack="b48b73")
    chrome = material("Bass nickel hardware", "d7c8ca", .36, .62)
    grille = ink("Sugar Rush woven twin speaker grille", amp_art(), staging, rough=.82)
    box("Retro bass cabinet", (.615, .471, .648), (.169, .105, .367), m["amp"], .037, segments=3)
    box("Grille inset bevel", (.568, .023, .600), (.169, -.139, .367), m["rubber"], .011)
    picture("Printed woven grille and amplifier controls", .551, .583, (.169, -.152, .367), grille)
    for z in (.108, .626):
        for x in (-.111, .449):
            box("Amp nickel corner bumper", (.045, .047, .055), (x, -.122, z), chrome, .013)
    for x in (-.036, .374):
        for y in (-.035, .253):
            disc("Amplifier isolation foot", .037, .050, (x, y, .025), m["rubber"])
    tube("Amp strap handle", [(.060, .100, .691), (.088, .100, .720), (.244, .100, .720),
                             (.270, .100, .691)], .012, m["rubber"])
    for i in range(7):
        disc("Knurled amp control", .009, .013, (.150 + i * .0375, -.160, .590), m["walnut"], FRONT, 10)

    # The bass shares one local coordinate system so strings, pickups and neck stay aligned.
    pivot = Vector((-.485, -.037, .333))
    rotation = (0, .20, -.07)
    matrix = Matrix.Rotation(rotation[2], 3, "Z") @ Matrix.Rotation(rotation[1], 3, "Y")
    def bass(x, y, z):
        return pivot + matrix @ Vector((x, y, z))

    outline = [(-.154, -.160), (-.096, -.195), (-.007, -.208), (.095, -.199),
               (.162, -.159), (.180, -.095), (.164, -.013), (.121, .061),
               (.123, .124), (.139, .183), (.123, .208), (.098, .194), (.076, .125),
               (.047, .082), (.009, .088), (-.026, .145), (-.045, .204), (-.082, .242),
               (-.120, .233), (-.125, .197), (-.116, .138), (-.137, .090),
               (-.176, .032), (-.198, -.051), (-.193, -.115)]
    slab("Contoured four-string bass body", outline, .104, bass(0, 0, 0), m["wine"], .026, rotation)
    guard = [(-.100, -.095), (.050, -.138), (.105, -.091), (.109, -.021),
             (.074, .051), (.034, .060), (-.037, .079), (-.077, .109), (-.093, .079)]
    slab("Ivory bass pickguard", guard, .008, bass(0, -.052, 0), m["pearl"], .003, rotation)
    box("Maple set neck", (.091, .068, .716), bass(0, .004, .443), m["walnut"], .015, rotation)
    box("Rosewood fretboard", (.088, .012, .701), bass(0, -.037, .450), m["ebony"], .005, rotation)
    head = [(-.050, -.119), (.042, -.119), (.068, .023), (.058, .097), (.021, .127),
            (-.036, .122), (-.071, .081), (-.068, .019)]
    slab("Sculpted bass headstock", head, .053, bass(0, .003, .905), m["wine"], .012, rotation)
    box("Bone nut", (.096, .018, .011), bass(0, -.042, .802), m["pearl"], .003, rotation)
    box("Nickel bass bridge", (.105, .017, .048), bass(0, -.061, -.110), chrome, .005, rotation)
    for z in (-.020, .058):
        box("Bass split-coil pickup", (.100, .022, .033), bass(0, -.059, z), m["ebony"], .006, rotation)
    frets = []
    for i in range(20):
        z = .80 - .701 * (1 - 2 ** (-(i + 1) / 12)) / (1 - 2 ** (-20 / 12))
        frets.append(rod("Fret wire", bass(-.044, -.047, z), bass(.044, -.047, z), .0018, chrome, 6))
        if i in (2, 4, 6, 8, 11, 14, 16, 18):
            disc("Fret dot", .0045, .002, bass(0, -.049, z + .009), m["pearl"], FRONT, 10)
    merge_meshes("20 Nickel fret wires", frets)
    for i in range(4):
        x = (i - 1.5) * .020
        rod("Wound bass string", bass(x, -.071, -.124), bass(x, -.053, .941 + i * .030),
            .0015 - i * .00021, chrome, 6)
        rod("Through-head tuner spindle", bass(x, -.043, .904 + i * .028),
            bass(x, .030, .904 + i * .028), .007, chrome, 10)
        sphere("Bass tuning paddle", (.024, .012, .015), bass(-.072, .008, .879 + i * .038),
               chrome, segments=12, rings=7)
    for x, z in ((.091, -.066), (.117, -.108), (.075, -.148)):
        disc("Bass volume and tone knob", .013, .012, bass(x, -.060, z), chrome, FRONT, 12)
    for sign in (-1, 1):
        rod("A-frame rear leg", (-.49, .145, .622), (-.49 + sign * .145, .271, .018), .017, m["rubber"])
        rod("A-frame front leg", (-.49, .145, .622), (-.49 + sign * .161, -.177, .018), .017, m["rubber"])
        tube("Foamed cradle under bass", [(-.49 + sign * .121, .005, .210),
                                         (-.49 + sign * .121, -.113, .158),
                                         (-.49 + sign * .121, -.151, .181)], .020, m["mat"])
    box("Effect pedal stomp box", (.232, .174, .052), (-.095, -.266, .034), m["edge"], .022)
    box("Effect pedal face", (.206, .151, .010), (-.095, -.266, .063), m["wine"], .006)
    disc("Bypass footswitch", .018, .016, (-.095, -.293, .074), chrome)
    for x in (-.154, -.095, -.036):
        disc("Effects control", .013, .017, (x, -.218, .075), m["rubber"], sides=12)
    disc("Effect active jewel", .008, .008, (-.057, -.262, .074), m["led"], sides=12)
    tube("Coiled patch cable", [(-.205, -.240, .027), (-.241, -.242, .018), (-.304, -.269, .013),
                                (-.382, -.278, .012), (-.414, -.245, .012), (-.396, -.211, .012),
                                (-.316, -.202, .012), (-.240, -.178, .012), (-.139, -.155, .048)],
         .005, m["rubber"], 7, ref=(0, 0, 1))
    box("Record display rack foot", (.309, .302, .065), (.622, .029, .0325), m["rack"], .013)
    for x in (.481, .765):
        box("Vinyl box side", (.024, .272, .220), (x, .032, .148), m["rack"], .009)
    box("Low record crate fascia", (.294, .030, .085), (.622, -.115, .099), m["walnut"], .009)
    for i, hue in enumerate(("a16a95", "e1ab90", "7e819c", "c8889a", "eee0bd")):
        album = material(f"Indie sleeve {i + 1}", hue)
        box("Record sleeve", (.233, .014, .238), (.622, -.069 + i * .037, .203 + i * .018),
            album, .003, (-.17, 0, 0))
    disc("Vinyl disc displayed in open jacket", .095, .008, (.623, -.083, .218), m["ebony"], FRONT)
    disc("Vinyl center label", .027, .003, (.623, -.089, .218), m["led"], FRONT)
    disc("Vinyl label spindle hole", .004, .003, (.623, -.092, .218), m["rubber"], FRONT, 12)
    box("Jewel case tucked into front", (.106, .015, .112), (.674, -.091, .124), m["pearl"], .004, (0, -.11, 0))


def build_midori(staging):
    m = palette(oak="c79865", maple="e5bb87", bevel="ab774e", mint="83b9a8", jade="507e73",
                rubber="47565e", canvas="f6e9cf", metal="afc5c6", water="83b9c1", hair="6c4a54")
    art = ink("Midori original pixel town landscape", pixel_town(), staging, pixel=True)
    for sign in (-1, 1):
        beam("Easel splayed A-frame leg", (-.28 + sign * .360, -.246, .018),
             (-.28 + sign * .167, .137, 1.505), .060, .064, m["oak"])
        box("Rubber easel foot", (.075, .082, .038), (-.28 + sign * .36, -.247, .019), m["bevel"], .008)
        disc("Easel pivot bolt", .019, .012, (-.28 + sign * .170, .096, 1.445), m["metal"], FRONT)
    beam("Folding easel rear kickstand", (-.28, .476, .019), (-.28, .163, 1.427), .061, .060, m["oak"])
    box("Rear kickstand glide", (.071, .073, .034), (-.28, .478, .017), m["bevel"], .009)
    beam("Adjustable central square mast", (-.28, -.094, .367), (-.28, .214, 1.542),
         .075, .066, m["maple"])
    beam("Easel hinged tension stay", (-.28, -.108, .510), (-.28, .363, .493), .037, .028, m["bevel"])
    box("Easel cross brace", (.654, .073, .075), (-.28, -.114, .536), m["oak"], .010)
    box("Canvas support ledge", (.824, .162, .056), (-.28, -.104, .735), m["maple"], .009)
    box("Canvas ledge raised lip", (.820, .020, .043), (-.28, -.182, .750), m["bevel"], .005)
    box("Slider head clamp", (.158, .155, .046), (-.28, .094, 1.428), m["maple"], .007)
    disc("Mast clamp thumb screw", .023, .018, (-.28, .010, 1.440), m["jade"], FRONT)
    rotation = (-.214, 0, 0)
    box("Large maple pixel-art frame", (.800, .046, .663), (-.28, -.010, 1.084), m["bevel"], .011, rotation)
    box("Inset canvas mat", (.752, .015, .610), (-.28, -.032, 1.088), m["canvas"], .006, rotation)
    picture("Pixel town stretched canvas", .715, .568, (-.28, -.0405, 1.090), art, rotation)
    cx, cy = .396, -.025
    for x in (-.154, .154):
        for y in (-.145, .145):
            disc("Art trolley caster wheel", .036, .025, (cx + x, cy + y, .036), m["rubber"], FRONT, 14)
            disc("Caster hub", .013, .029, (cx + x, cy + y, .036), m["metal"], FRONT, 12)
            rod("Rounded trolley stanchion", (cx + x, cy + y, .066), (cx + x, cy + y, .642), .013, m["jade"])
    for z in (.186, .581):
        box("Shallow trolley tray", (.399, .385, .034), (cx, cy, z), m["mint"], .017)
        for sign in (-1, 1):
            box("Tray long rolled lip", (.405, .021, .053), (cx, cy + sign * .183, z + .024), m["mint"], .009)
            box("Tray short rolled lip", (.024, .364, .053), (cx + sign * .189, cy, z + .024), m["mint"], .009)
    tube("Trolley padded push handle", [(.54, .100, .644), (.55, .100, .716), (.565, .077, .734),
                                       (.565, -.127, .734), (.55, -.150, .716), (.54, -.150, .644)],
         .012, m["jade"], 10, ref=(1, 0, 0))
    cup_x, cup_y = .474, .063
    lathe("Ceramic rinsing jar", [(.041, 0), (.047, .020), (.052, .109), (.056, .121),
                                (.046, .123), (.043, .027)], (cup_x, cup_y, .599), m["canvas"])
    disc("Rinsing water surface", .046, .005, (cup_x, cup_y, .686), m["water"])
    for i, hue in enumerate(("d87e90", "e8ad67", "619bb6", "86ad79", "9d86b0", "ecd39d")):
        paint = material(f"Artist pigment {i + 1}", hue)
        x, y = (.255 + i % 3 * .064, -.124 + i // 3 * .074)
        box("Soft paint tube", (.045, .025, .069), (x, y, .640), paint, .010, (.14 + i * .033, 0, 0))
        disc("Paint tube screw cap", .016, .021, (x, y - .004, .608), m["canvas"], sides=12)
        angle = i * TAU / 6
        end = (cup_x + .063 * math.cos(angle), cup_y + .059 * math.sin(angle), .814 + i % 3 * .029)
        start = (cup_x + .021 * math.cos(angle), cup_y + .019 * math.sin(angle), .636)
        neck = Vector(start).lerp(Vector(end), .81)
        rod("Brush lacquer handle", start, neck, .005, paint, 8)
        rod("Brush metal ferrule", neck, Vector(start).lerp(Vector(end), .91), .0065, m["metal"], 9)
        rod("Brush pointed bristles", Vector(start).lerp(Vector(end), .91), end, .007, m["hair"], 9, .001)
    disc("Oval wooden paint palette", .118, .021, (.389, -.018, .221), m["maple"], sides=32).scale.y = .71
    for i, hue in enumerate(("cc7890", "7399ba", "e5bb61", "88ae77", "f6ede4", "af88ab")):
        angle = math.pi * i / 5
        sphere("Mixed paint daub", (.019, .016, .0065),
               (.389 + .075 * math.cos(angle), -.024 - .050 * math.sin(angle), .235),
               material(f"Mixed color {i + 1}", hue), segments=10, rings=6)
    box("Folded cotton clean-up rag", (.132, .099, .024), (.472, .092, .218), m["canvas"], .012, (0, 0, -.17))


def build_shiroko(staging):
    m = palette(sky="76bbdf", ice="dceff0", blue="3e75a1", ink="243950", tire="252935",
                spoke="cad4da", alloy="8da3b5", rack="52768d", latch="e5bd7b", tool="59627b")
    team = ink("Abydos road service team identity plate", bike_art(), staging)
    decal_art = Art(480, 64, "edf5f2")
    decal_art.rect(0, 0, 480, 7, "8ad2e6")
    decal_art.rect(0, 57, 480, 64, "8ad2e6")
    for x in (16, 43, 398, 425):
        decal_art.poly([(x, 44), (x + 13, 18), (x + 28, 18), (x + 15, 44)], "70bdd8")
    decal_art.label(125, 14, "ABYDOS", "365b83", 5)
    decal = ink("Abydos ice blue road frame typography", decal_art, staging, rough=.46)
    wz, wy = .759, -.046
    for side in (-1, 1):
        x = side * .482
        ellipse_rail("Road slick tire", (x, wy, wz), .313, .313, .026, m["tire"], count=64, sides=10)
        ellipse_rail("Machined silver racing rim", (x, wy, wz), .281, .281, .014, m["alloy"], count=64)
        for dy in (-.018, .018):
            ellipse_rail("Ice-blue fine rim stripe", (x, wy + dy, wz), .301, .301, .0029,
                         m["sky"], count=64, sides=5)
        disc("Bearing hub", .039, .093, (x, wy, wz), m["ink"], FRONT)
        disc("Quick release axle tip", .022, .111, (x, wy, wz), m["spoke"], FRONT)
        spokes = []
        for i in range(20):
            angle = i * TAU / 20
            flange = -1 if i % 2 else 1
            a = (x + .032 * math.cos(angle + .44 * flange), wy + .031 * flange,
                 wz + .032 * math.sin(angle + .44 * flange))
            b = (x + .276 * math.cos(angle), wy + .008 * flange, wz + .276 * math.sin(angle))
            spokes.append(rod("Laced wheel spoke", a, b, .00235, m["spoke"], 6))
        merge_meshes("20 laced stainless steel wheel spokes", spokes)
        rod("Presta valve", (x + .162, wy, wz + .210), (x + .183, wy, wz + .237), .004, m["spoke"], 8)

    crank = (-.122, wy, .764)
    seat = (-.253, wy, 1.113)
    neck = (.313, wy, 1.154)
    low_neck = (.340, wy, 1.016)
    for name, a, b, radius, mat in [
        ("Hydroformed top tube", seat, neck, .031, m["ice"]),
        ("Oversize aero down tube", crank, low_neck, .037, m["sky"]),
        ("Seat tube", crank, seat, .029, m["sky"]),
        ("Steerer head tube", low_neck, neck, .034, m["blue"]),
    ]:
        rod(name, a, b, radius, mat, 16)
    tilt = -math.atan2(neck[2] - seat[2], neck[0] - seat[0])
    picture("Abydos road team top tube paint mark", .348, .032, (.041, wy - .033, 1.135),
            decal, (0, tilt, 0))
    for dy in (-.037, .037):
        for name, a, b, radius, mat in [
            ("Rear seat stay", seat, (-.482, wy + dy, wz), .013, m["ice"]),
            ("Rear chainstay", (crank[0], wy + dy * .7, crank[2]),
             (-.482, wy + dy, wz), .015, m["sky"]),
            ("Tapered carbon fork blade", low_neck, (.482, wy + dy, wz), .022, m["ice"]),
        ]:
            rod(name, a, b, radius, mat, 12, radius * .58)
    rod("Seat post", seat, (-.284, wy, 1.235), .019, m["alloy"])
    cushion("Slim split road saddle", (.215, .145, .039), (-.289, wy, 1.255), m["ink"],
            (0, -.068, 0), count=28)
    box("Saddle mint accent", (.063, .007, .013), (-.342, wy - .068, 1.253), m["sky"], .003)
    rod("Upturned steering stem", neck, (.393, wy, 1.263), .022, m["alloy"], 12)
    rod("Drop-bar crossbar", (.393, wy - .15, 1.270), (.393, wy + .15, 1.270), .016, m["alloy"])
    for side in (-1, 1):
        y = wy + side * .15
        tube("Wrapped compact road drop bar",
             [(.389, y, 1.270), (.443, y, 1.268), (.482, y, 1.239), (.487, y, 1.200),
              (.469, y, 1.160), (.429, y, 1.146), (.379, y, 1.150)], .019, m["ink"], 10)
        box("Shift brake lever hood", (.065, .041, .036), (.465, y, 1.262), m["ink"], .012, (0, .22, 0))
        tube("Brake lever blade", [(.489, y, 1.241), (.510, y, 1.212), (.503, y, 1.171)], .006, m["alloy"])
    tube("Front brake cable housing", [(.466, wy - .15, 1.260), (.513, wy - .129, 1.242),
                                       (.475, wy - .080, 1.160), (.347, wy - .018, 1.091)],
         .004, m["ink"])
    sprocket = (crank[0], wy - .057, crank[2])
    disc("Double chainset spider", .058, .020, sprocket, m["alloy"], FRONT)
    for radius, y in ((.087, wy - .059), (.072, wy - .041)):
        ellipse_rail("Chainring bevel", (crank[0], y, crank[2]), radius, radius, .007,
                     m["ink"], count=36, sides=7)
    for i in range(5):
        angle = i * TAU / 5
        rod("Chainring spider arm", sprocket,
            (crank[0] + .077 * math.cos(angle), sprocket[1], crank[2] + .077 * math.sin(angle)),
            .008, m["alloy"], 8)
    disc("Rear cassette", .042, .035, (-.482, wy - .061, wz), m["alloy"], FRONT)
    tube("Tensioned drive chain",
         [(-.490, wy - .071, wz + .033), (-.148, wy - .071, wz + .086),
          (-.078, wy - .071, wz + .064), (-.057, wy - .071, wz + .026),
          (-.067, wy - .071, wz - .051), (-.121, wy - .071, wz - .087),
          (-.504, wy - .071, wz - .035), (-.519, wy - .071, wz)],
         .0055, m["spoke"], 7, closed=True)
    for side in (-1, 1):
        end = (crank[0] + .071 * side, wy + .077 * side, crank[2] - .108 * side)
        rod("Crank arm", (crank[0], end[1], crank[2]), end, .012, m["alloy"])
        box("Platform clipless pedal", (.067, .096, .028),
            (end[0], end[1] + .026 * side, end[2]), m["ink"], .008)
    for side in (-1, 1):
        y = wy + .036 * side
        tube("Alloy bottle cage rail", [(-.019, y, .828), (-.041, y, .873), (.023, y, .963),
                                       (.058, y, .968)], .005, m["alloy"])
    bottle_rotation = (0, .60, 0)
    lathe("Ice-blue bidon", [(.027, -.078), (.036, -.061), (.035, .037), (.024, .058), (.022, .074)],
          (.016, wy, .928), m["ice"], 18, bottle_rotation)
    disc("Bidon cap", .025, .021, (.059, wy, .989), m["blue"], bottle_rotation, 16)
    for x in (-.310, .233):
        box("Twin-post stand stabilizer", (.25, .650, .049), (x, .006, .0245), m["rack"], .011)
        rod("Dual stand upright post", (x, .173, .047), (x, .173, .992), .027, m["rack"], 16)
        disc("Stand height-lock collar", .041, .039, (x, .173, .831), m["ink"])
        rod("Workstand forward jaw extension", (x, .173, .900), (x, .051, .900), .020, m["rack"])
        if x < 0:
            a, b = (x, .051, .900), (-.422, wy, .834)
        else:
            a, b = (x, .051, .900), (.175, wy, .958)
        rod("Stand padded arm supporting frame", a, b, .018, m["rack"])
        sphere("Rubberized support clamp", (.041, .044, .034), b, m["ink"], segments=14, rings=8)
    box("Maintenance toolbox", (.431, .250, .204), (-.367, -.135, .146), m["tool"], .023)
    box("Toolbox lid", (.451, .260, .044), (-.367, -.135, .252), m["blue"], .013)
    picture("Abydos workshop plate", .263, .108, (-.367, -.262, .155), team)
    for x in (-.513, -.221):
        box("Small brass toolbox latch", (.046, .021, .063), (x, -.269, .220), m["latch"], .006)
    tube("Folding toolbox carry handle", [(-.469, -.135, .268), (-.452, -.135, .313),
                                        (-.281, -.135, .313), (-.267, -.135, .268)], .009, m["ink"])
    box("Pump floor foot", (.160, .186, .033), (.642, -.145, .0165), m["ink"], .009)
    rod("Track pump painted barrel", (.643, -.147, .034), (.643, -.147, .503), .022, m["sky"], 16)
    rod("Track pump steel piston", (.643, -.147, .500), (.643, -.147, .656), .009, m["alloy"])
    box("Floor pump T handle", (.178, .040, .040), (.643, -.147, .667), m["ink"], .016)
    tube("Pump valve hose", [(.643, -.122, .081), (.702, -.118, .086), (.745, -.100, .159),
                           (.728, -.067, .274), (.673, -.116, .437)], .007, m["ink"])
    rod("Freestanding helmet peg post", (.633, .224, .049), (.633, .224, 1.357), .020, m["rack"])
    box("Helmet post ground base", (.269, .207, .051), (.633, .209, .0255), m["rack"], .016)
    rod("Helmet hanger peg", (.633, .224, 1.340), (.633, .105, 1.340), .012, m["alloy"])
    lathe("Ventilated cycling helmet shell", [(.111, 0), (.127, .017), (.124, .052),
                                             (.103, .082), (.073, .101), (.023, .111)],
          (.633, .121, 1.314), m["ice"], 28).scale.y = .75
    for dx in (-.059, 0, .059):
        tube("Helmet longitudinal vent", [(.633 + dx, .055, 1.380), (.633 + dx, .067, 1.403),
                                         (.633 + dx, .107, 1.423 - abs(dx) * .23),
                                         (.633 + dx, .157, 1.409 - abs(dx) * .16)],
             .008, m["blue"], 8, ref=(1, 0, 0))
    tube("Hanging helmet chin strap", [(.553, .115, 1.331), (.577, .086, 1.243),
                                     (.639, .087, 1.207), (.681, .124, 1.248), (.707, .132, 1.332)],
         .005, m["ink"], 7)


def simple_bed_base(name, width, depth, mattress_top, wood, shadow, upholstery):
    for x in (-width / 2 + .115, width / 2 - .115):
        for y in (-depth / 2 + .110, depth / 2 - .110):
            cabriole(name + " foot", x, y, .262, 1.18, wood)
    box(name + " shadow line base", (width - .083, depth - .077, .088), (0, 0, .218), shadow, .020)
    box(name + " carved platform", (width, depth, .094), (0, 0, .283), wood, .026, segments=3)
    cushion("Mattress | " + name, (width - .101, depth - .084, mattress_top - .320),
            (0, 0, (.320 + mattress_top) / 2), upholstery)


def build_hoshino(staging):
    m = palette(oak="c69668", grain="a97450", linen="e6c7a2", seam="f0dabd", salmon="daa6a6",
                cream="fff0d5", tail="78b9d8", fin="659bc4", tag="7e777e")
    whale_skin = ink("Smiling blue whale plush embroidered face", whale_art(), staging, rough=.92)
    blanket = ink("Rose sand woven nap throw", daybed_art(), staging, rough=.90)
    simple_bed_base("Hoshino low oak daybed", 1.95, 1.18, .462, m["oak"], m["grain"], m["linen"])
    for y in (-.484, .484):
        box("Daybed headboard stile", (.076, .077, .609), (-.894, y, .451), m["oak"], .016)
        sphere("Softly rounded headboard finial", (.043, .044, .044), (-.894, y, .773), m["oak"])
    box("Low oak slatted headboard rail", (.080, 1.083, .067), (-.901, 0, .731), m["oak"], .020)
    for y in (-.395, -.236, -.079, .079, .236, .395):
        box("Daybed headboard slat", (.041, .060, .362), (-.901, y, .549), m["oak"], .010)
    box("Rear safety apron", (1.311, .049, .185), (-.251, .543, .474), m["oak"], .022)
    box("Rear rounded bolster rail", (1.309, .065, .058), (-.251, .536, .575), m["seam"], .021)
    cushion("Warm cream envelope pillow", (.376, .408, .142), (-.616, .225, .539), m["cream"], (.09, -.42, -.19))
    cushion("Blush tufted square pillow", (.371, .352, .151), (-.412, .303, .576), m["salmon"], (.42, -.14, .22))
    disc("Square pillow tuft button", .015, .008, (-.411, .287, .644), m["seam"], sides=12)
    cushion("Folded nap throw lower fold", (.661, .877, .061), (.500, -.023, .469), m["salmon"], count=32)
    cushion("Folded striped nap throw", (.629, .868, .064), (.516, -.030, .513), blanket, count=36)
    box("Layered throw edge", (.608, .035, .026), (.517, -.449, .485), m["seam"], .009)
    tassels = []
    for i in range(15):
        x = .236 + i * .040
        tassels.append(rod("Blanket edge woven tassel", (x, -.459, .488),
                           (x + i % 2 * .009, -.479, .457 + .004 * (i % 3)), .004, m["seam"], 6))
    merge_meshes("Nap throw fringe", tassels)

    # A continuous plush body narrows to an upturned caudal peduncle.
    sections = [(-.801, .638, .012, .018), (-.781, .637, .100, .095),
                (-.732, .637, .171, .141), (-.643, .635, .200, .161),
                (-.524, .623, .202, .158), (-.397, .610, .181, .135),
                (-.280, .600, .141, .098), (-.186, .616, .097, .067),
                (-.111, .654, .063, .046), (-.055, .708, .043, .037),
                (-.007, .758, .033, .025), (.018, .781, .022, .018)]
    rings = 40
    vertices = [(x, -.165 - ry * math.cos(TAU * (i / rings - .5)),
                 z + rz * math.sin(TAU * (i / rings - .5)))
                for x, z, ry, rz in sections for i in range(rings)]
    faces = [(j * rings + i, (j + 1) * rings + i, (j + 1) * rings + (i + 1) % rings,
              j * rings + (i + 1) % rings)
             for j in range(len(sections) - 1) for i in range(rings)]
    faces.extend([tuple(range(rings)), tuple(reversed(range(len(vertices) - rings, len(vertices))))])
    whale = mesh_object("Blue whale continuous plush body", vertices, faces, whale_skin, smooth=True,
                        uv=lambda f, l, v: ((vertices[v][0] - sections[0][0]) / (sections[-1][0] - sections[0][0]),
                                            (f % rings + (l in (2, 3))) / rings
                                            if f < (len(sections) - 1) * rings else .49))
    # Smooth the larger figure while keeping the welded tail and embroidered surface.
    smooth = whale.modifiers.new("Plush Subdivision", "SUBSURF")
    smooth.levels = 1
    smooth.render_levels = 1
    for side in (-1, 1):
        sphere("Whale upturned rounded tail fluke", (.135, .087, .040),
               (.054, -.165 + side * .066, .805), m["tail"], (side * .28, -.43, side * .70), segments=22, rings=12)
        sphere("Whale padded pectoral flipper", (.115, .065, .032),
               (-.407, -.166 + side * .176, .548), m["fin"], (side * .21, -.38, side * .42))
    box("Whale plush fabric tag", (.050, .015, .032), (-.257, -.297, .532), m["cream"], .004, (0, -.3, 0))
    box("Daybed carved end plaque", (.223, .013, .052), (.452, -.590, .269), m["grain"], .008)
    for x in (.389, .452, .515):
        sphere("Oak bed apron decorative plug", (.014, .006, .012), (x, -.598, .269), m["seam"],
               segments=10, rings=5)


def fret(name, x, y, z, scale, mat, mirror=1):
    points = [(0, 0), (.88, 0), (.88, .71), (.20, .71), (.20, .21),
              (.64, .21), (.64, .49), (.43, .49)]
    return tube(name, [(x + mirror * dx * scale, y, z + dz * scale) for dx, dz in points],
                scale * .053, mat, sides=6)


def curtain(name, x0, x1, y0, top, bottom, mat, sway=1.0, anchor="right", rows=12, cols=30):
    """A gathered textile follows folded vertical drape lines, with a shaped hem."""
    verts = []
    for row in range(rows + 1):
        t = row / rows
        for col in range(cols + 1):
            u = col / cols
            pull = (1 - u) if anchor == "right" else -u
            x = x0 + (x1 - x0) * (u + .58 * pull * math.sin(math.pi * t) ** 2)
            y = y0 + sway * (.019 * math.sin(u * TAU * 5) * (.7 + .4 * t)
                              + .037 * math.sin(t * math.pi))
            hem = bottom + .035 * math.sin(u * math.pi) + .014 * math.sin(u * TAU * 5)
            verts.append((x, y, (1 - t) * top + t * hem))
    faces = [(j * (cols + 1) + i, (j + 1) * (cols + 1) + i,
              (j + 1) * (cols + 1) + i + 1, j * (cols + 1) + i + 1)
             for j in range(rows) for i in range(cols)]
    return mesh_object(name, verts, faces, mat, smooth=True)


def valance(name, x0, x1, y, z, drop, mat, hem_mat, swags, samples=16, rows=6, hem_sides=6):
    cols = swags * samples
    verts = []
    for row in range(rows + 1):
        t = row / rows
        for i in range(cols + 1):
            u = i / cols
            dip = abs(math.sin(u * math.pi * swags)) ** .78
            verts.append((x0 + (x1 - x0) * u, y - .017 * math.sin(t * math.pi) - .012 * dip * t,
                          z - t * (.026 + drop * dip)))
    faces = [(j * (cols + 1) + i, (j + 1) * (cols + 1) + i,
              (j + 1) * (cols + 1) + i + 1, j * (cols + 1) + i + 1)
             for j in range(rows) for i in range(cols)]
    mesh_object(name, verts, faces, mat, smooth=True)
    tube(name + " embroidered hem", verts[-cols - 1:], .0038, hem_mat, hem_sides)


def build_kisaki_bed(staging):
    m = palette(lacquer="70352f", lip="a95342", blackwood="432828", jade="92b5a0",
                ticking="d0c1a1", jade_dark="496c61", teal="264f53")
    gold = material("Antique warm gold leaf", "c49a65", .55, .33)
    silk = material("Translucent jade silk curtain", "9fcbb3", .77, alpha=.40)
    silk_deep = material("Semi-sheer jade silk valance", "91baa5", .78, alpha=.67)
    cover = ink("Kisaki dark silk auspicious gold clouds", brocade_art(), staging, rough=.68)
    embroidered = ink("Kisaki celadon silk embroidered pillows", brocade_art(jade=True), staging, rough=.75)
    simple_bed_base("Kisaki carved red lacquer bed", 2.05, 1.36, .458, m["lacquer"], m["blackwood"], m["ticking"])
    box("Front footboard apron lintel", (1.943, .072, .101), (0, -.629, .251), m["lacquer"], .018)
    box("Front recessed lacquered relief", (1.683, .024, .064), (0, -.671, .252), m["blackwood"], .009)
    for i in range(9):
        fret("Carved square thunder fret apron", -.787 + i * .185, -.687, .226, .073, gold, 1 if i % 2 else -1)
    for x in (-.941, .941):
        for y in (-.586, .586):
            box("Babu canopy structural lacquer column", (.102, .102, 1.728), (x, y, .901),
                m["lacquer"], .016)
            box("Reeded black lacquer column foot", (.135, .135, .107), (x, y, .087),
                m["blackwood"], .014)
            for z in (.361, 1.645, 1.741):
                box("Column carved collar and capital", (.122, .119, .046), (x, y, z),
                    m["lip"], .009)
            box("Rounded square canopy column cap", (.136, .136, .064), (x, y, 1.838),
                m["blackwood"], .010)
    for y in (-.594, .594):
        box("Upper projecting canopy eave", (2.046, .110, .073), (0, y, 1.841), m["lacquer"], .015)
        box("Recessed eave moulding", (1.950, .076, .076), (0, y, 1.754), m["blackwood"], .013)
        box("Gilt eave fillet", (1.904, .017, .013), (0, y - .044, 1.804), gold, .004)
    for x in (-.949, .949):
        box("Canopy side eave", (.105, 1.185, .073), (x, 0, 1.841), m["lacquer"], .015)
        for z in (.516, .804):
            box("Side square rail", (.071, 1.117, .058), (x, 0, z), m["lacquer"], .009)
        for y in (-.433, -.212, 0, .212, .433):
            box("Bed side rail carved upright", (.050, .043, .284), (x, y, .661), m["lip"], .006)
    for z in (.516, .815):
        box("Rear lattice horizontal rail", (1.817, .066, .053), (0, .589, z), m["lacquer"], .010)
    for i in range(9):
        x = -.806 + i * .202
        box("Rear lattice upright", (.031, .052, .286), (x, .585, .664), m["lip"], .005)
        fret("Rear fret-cut redwood inset", x + .025, .553, .598, .165, m["lip"], -1 if i > 4 else 1)
    for side in (-1, 1):
        x = side * .745
        slab("Pierced curved eave bracket",
             [(-.141, .042), (.140, .042), (.140, -.058), (.077, -.073),
              (.029, -.045), (-.020, -.010), (-.097, .001)],
             .042, (x, -.599, 1.700), m["lip"], .007)
        hem_x = .829 * side
        curtain("Long jade canopy side curtain", -.924 if side < 0 else .514,
                -.514 if side < 0 else .924, -.634, 1.730, .530, silk,
                anchor="left" if side < 0 else "right")
        ellipse_rail("Gathered curtain gold tie", (hem_x, -.620, 1.131), .073, .027, .005, gold, "XY", 24)
        rod("Canopy curtain tassel", (hem_x, -.653, 1.132), (hem_x, -.655, 1.027), .008, gold, 9)
        sphere("Canopy curtain tassel end", (.017, .014, .027), (hem_x, -.655, 1.014), m["jade_dark"],
               segments=12, rings=7)
    valance("Shan Hai Jing gathered silk pelmet", -.917, .917, -.629, 1.752, .138, silk_deep, gold, 3)
    for x in (-.918, .918):
        curtain("Jade rear canopy textile", x - .024, x + .024, .552, 1.765, .854, silk)
    cushion("Shan Hai Jing cloud brocade quilt", (1.161, 1.073, .102), (.302, -.012, .488), cover, count=48)
    flap = cushion("Folded bound celadon quilt edge", (.122, 1.060, .069), (-.251, -.010, .536), m["jade"], count=32)
    flap.rotation_euler.y = -.065
    cushion("Square embroidered jade pillow front", (.393, .405, .143), (-.665, -.258, .536), embroidered,
            (.12, -.23, -.11))
    cushion("Square embroidered jade pillow rear", (.384, .398, .139), (-.660, .240, .541), embroidered,
            (-.11, -.30, .16))
    box("Entrance threshold step", (1.312, .122, .089), (0, -.598, .0445), m["blackwood"], .016)
    box("Threshold golden red cap", (1.281, .109, .023), (0, -.621, .095), m["lip"], .008)


def build_kisaki_tea(staging):
    m = palette(wood="593934", rim="78493d", ebony="392b32", gold="be955f", glazed="81aa91",
                foot="56806f", tea="a87950", bronze="896643", ash="a99c8d", silk="627a76")
    landscape = ink("Four continuous Xuan paper ink mountains and pines", ink_landscape(), staging, rough=.88)
    brocade = ink("Tea pavilion jade silk cushion embroidery", brocade_art(jade=True), staging, rough=.89)
    hinge_x = (-.916, -.467, 0, .467, .916)
    hinge_y = (.342, .495, .355, .495, .342)
    for i in range(4):
        a = Vector((hinge_x[i], hinge_y[i], 0))
        b = Vector((hinge_x[i + 1], hinge_y[i + 1], 0))
        middle = (a + b) / 2
        angle = math.atan2(b.y - a.y, b.x - a.x)
        rot = (0, 0, angle)
        w = (b - a).length
        x_axis = (b - a).normalized()
        toward = Vector((x_axis.y, -x_axis.x, 0))
        def panel_at(u, depth, height):
            return middle + x_axis * u + toward * depth + Vector((0, 0, height))

        box("Four-fold screen solid Xuan panel backing", (w - .035, .030, 1.363),
            panel_at(0, 0, .876), m["rim"], .007, rot)
        face = picture("Mountain landscape folding screen leaf", w - .055, 1.178,
                       panel_at(0, .017, .952), landscape, rot)
        for loop in face.data.uv_layers.active.data:
            loop.uv.x = (i + loop.uv.x) / 4
        for side in (-1, 1):
            box("Screen mortised upright", (.030, .061, 1.574),
                panel_at(side * (w / 2 - .018), 0, .787), m["wood"], .008, rot)
        for z in (.161, .339, 1.550, 1.602):
            box("Screen carved horizontal rail", (w - .011, .064, .040),
                panel_at(0, 0, z), m["wood"], .008, rot)
        box("Screen carved apron panel", (w - .079, .019, .126), panel_at(0, .034, .245),
            m["ebony"], .009, rot)
        bosses = []
        for u in (-.127, 0, .127):
            p = panel_at(u, .048, .241)
            slab("Screen fret diamond", [(0, -.046), (.044, 0), (0, .046), (-.044, 0)],
                 .006, p, m["rim"], .004, rot)
            bosses.append(disc("Screen carved bronze boss", .013, .009, panel_at(u, .054, .241),
                               m["gold"], (math.pi / 2, 0, angle), 10))
        merge_meshes("Three bronze bosses on folding screen leaf", bosses)
        for u in (-.135, .135):
            box("Screen mortised foot shoe", (.072, .103, .044), panel_at(u, -.004, .022),
                m["ebony"], .011, rot)
    for i in (1, 2, 3):
        for z in (.421, 1.267):
            disc("Bronze screen hinge knuckle", .017, .083, (hinge_x[i], hinge_y[i], z), m["gold"], sides=12)
    table_y = -.044
    for x in (-.455, .455):
        for y in (table_y - .145, table_y + .145):
            cabriole("Low tea table hoof foot", x, y, .306, .95, m["wood"])
    box("Low tea table curved apron", (1.081, .425, .080), (0, table_y, .265), m["wood"], .015)
    box("Low tea table carved slab", (1.141, .451, .065), (0, table_y, .3325), m["rim"], .018)
    box("Tea table central black plaque", (.735, .018, .040), (0, -.267, .278), m["ebony"], .008)
    for i in range(6):
        fret("Tea table gold geometric inlay", -.328 + .126 * i, -.278, .262, .043, m["gold"])
    box("Draining tea tray", (.596, .265, .038), (-.122, -.050, .382), m["ebony"], .011)
    slots = [box("Tea tray raised drainage slat", (.014, .224, .009), (-.392 + .036 * i, -.050, .405),
                 m["rim"], .003, segments=1) for i in range(16)]
    merge_meshes("Slatted hardwood gongfu tea tray", slots)
    px, py = -.256, -.031
    lathe("Longquan celadon teapot body", [(.046, 0), (.063, .012), (.087, .053), (.081, .088),
                                          (.067, .112), (.043, .124)], (px, py, .408), m["glazed"])
    lathe("Teapot fitted lid", [(.043, 0), (.050, .004), (.045, .013), (.024, .024), (.017, .025)],
          (px, py, .529), m["glazed"])
    sphere("Teapot lid knob", (.018, .018, .014), (px, py, .561), m["foot"])
    tube("Longquan teapot curved spout", [(px + .064, py, .452), (px + .111, py, .461),
                                         (px + .144, py, .492), (px + .158, py, .521)],
         [.030, .025, .015, .011], m["glazed"], 16)
    tube("Longquan teapot loop handle", [(px - .062, py, .511), (px - .100, py, .522),
                                         (px - .126, py, .513), (px - .138, py, .486),
                                         (px - .120, py, .456), (px - .082, py, .443)],
         .012, m["glazed"], 12)
    for x, y in [(-.026, -.120), (.089, -.078), (.014, .057)]:
        lathe("Celadon tasting cup with open bowl", [(.022, 0), (.028, .006), (.040, .032),
                                                     (.040, .040), (.035, .040), (.032, .027),
                                                     (.019, .014)], (x, y, .410), m["glazed"], 22)
        disc("Amber tea surface", .029, .003, (x, y, .437), m["tea"], sides=20)
    censer_x, censer_y = .385, .006
    lathe("Bronze tripod censer", [(.057, 0), (.077, .025), (.080, .063), (.071, .080),
                                   (.078, .087), (.065, .088), (.062, .043)],
          (censer_x, censer_y, .392), m["bronze"])
    for i in range(3):
        angle = i * TAU / 3
        sphere("Censer elephant foot", (.018, .018, .025),
               (censer_x + .052 * math.cos(angle), censer_y + .052 * math.sin(angle), .381),
               m["bronze"], segments=12, rings=7)
    disc("Censer bed of incense ash", .062, .006, (censer_x, censer_y, .458), m["ash"])
    for dx in (-.018, .017):
        rod("Incense stick", (censer_x + dx, censer_y, .460), (censer_x + dx * 1.9, censer_y, .576),
            .0028, m["rim"], 6)
    for x in (-.565, .565):
        lathe("Round zabuton brocade cushion wall", [(.151, 0), (.192, .026), (.207, .064), (.201, .107),
                                                    (.171, .133)], (x, -.344, 0), m["silk"], 40)
        cushion("Seat | Kisaki round brocade floor cushion", (.358, .358, .084),
                (x, -.344, .138), brocade, exponent=1.0)
        ellipse_rail("Round cushion gold piping", (x, -.344, .093), .200, .200, .005,
                     m["gold"], "XY", count=40)


def build_kisaki_shelf(staging):
    m = palette(red="763d37", trim="a15342", black="34282e", dark="492d2d", brass="bf9b67",
                jade="8db9a0", edge="63927c", paper="e6d8b0", blue="50627b", ivory="f2e5cc",
                pine="497568", sage="73977a", bark="66524c", clay="51666c")
    porcelain = ink("Hand-painted blue and white plum blossom porcelain", porcelain_art(), staging, rough=.29)
    box("Black lacquer antique shelf stepped foot", (1.414, .427, .068), (0, .014, .034), m["black"], .012)
    box("Red lacquer full bottom shelf", (1.384, .399, .075), (0, .009, .104), m["red"], .011)
    for x in (-.672, .672):
        box("Red lacquer antique shelf upright", (.071, .384, 1.550), (x, .012, .913), m["red"], .013)
        box("Offset carved column foot", (.087, .404, .067), (x, .012, .155), m["trim"], .010)
    box("Full crown beam", (1.42, .433, .067), (0, .006, 1.724), m["red"], .019)
    box("Double-stepped black lacquer crest", (1.371, .391, .060), (0, .016, 1.778), m["black"], .017)
    box("Golden front bead of crown moulding", (1.303, .018, .014), (0, -.210, 1.727),
        m["brass"], .004)
    levels = [(-.360, .350, .461), (.340, .417, .538), (-.475, .403, .825),
              (.474, .392, .932), (-.480, .388, 1.314), (.496, .352, 1.381),
              (.006, 1.280, .671)]
    for x, width, z in levels:
        box("Offset antique display ledge", (width, .362, .046), (x, .003, z), m["red"], .010)
        box("Lacquer lip with muted brass inlay", (width - .025, .016, .017),
            (x, -.182, z), m["brass"], .004)
    for x, low, high in [(-.187, .142, .651), (.177, .142, .651), (-.273, .670, .890),
                         (.265, .673, .954), (-.303, 1.354, 1.698), (.317, 1.379, 1.697)]:
        box("Asymmetric mortised compartment divider", (.043, .356, high - low),
            (x, .012, (low + high) / 2), m["dark"], .007)
    for y, radius, mat in [(-.131, .285, m["red"]), (.017, .285, m["black"]), (-.165, .281, m["trim"])]:
        ellipse_rail("Moon gate circular carved surround", (0, y, 1.085), radius, radius,
                     .033 if y > -.160 else .010, mat, count=64, sides=10)
    for x in (-.295, .295):
        fret("Pierced moon gate corner insert", x, -.161, 1.349, .123, m["trim"], 1 if x > 0 else -1)
    box("Moon gate object platform", (.510, .309, .039), (0, -.001, .839), m["black"], .009)

    lathe("Blue-white meiping vase", [(.047, 0), (.049, .013), (.052, .044), (.069, .104),
                                     (.097, .185), (.093, .224), (.073, .250), (.032, .262),
                                     (.025, .279), (.033, .285), (.027, .295), (.018, .291), (.016, .270)],
          (-.475, -.013, .849), porcelain, 36, uv=True)
    lathe("Small matching plum porcelain jar", [(.052, 0), (.068, .020), (.084, .070), (.081, .110),
                                                 (.069, .135), (.048, .142), (.046, .152)],
          (.484, .014, .955), porcelain, 32, uv=True)
    disc("Porcelain jar fitted celadon lid", .053, .014, (.484, .014, 1.108), m["jade"])
    sphere("Jar lid finial", (.017, .017, .018), (.484, .014, 1.125), m["jade"], segments=12, rings=6)
    box("Ruyi carved hardwood stand", (.312, .176, .034), (0, -.012, .878), m["dark"], .012)
    for x in (-.098, .096):
        box("Ruyi stand riser", (.044, .073, .048), (x, -.012, .912), m["red"], .006)
    tube("Jade ruyi curved sceptre handle", [(-.152, -.016, .942), (-.110, -.017, .944),
                                            (-.050, -.014, .966), (.024, -.009, 1.002),
                                            (.093, -.009, 1.016), (.135, -.013, 1.038)],
         [.013, .016, .018, .019, .022, .027], m["jade"], 12)
    for x, z, rx in [(.123, 1.051, .055), (.136, 1.074, .041), (.095, 1.061, .030)]:
        sphere("Ruyi jade cloud head", (rx, .021, .026), (x, -.013, z), m["jade"], segments=16, rings=9)
    cloud = [(x, -.036, z) for x, z in [(.090, 1.041), (.119, 1.036), (.145, 1.042),
                                          (.155, 1.058), (.141, 1.070), (.124, 1.063),
                                          (.132, 1.055)]]
    tube("Ruyi engraved jade cloud line", cloud, .0035, m["edge"], 7)
    for i in range(4):
        z = .496 + .028 * i
        x = -.395 + .012 * (i % 3)
        box("Thread-bound classical book cover", (.238, .234, .028), (x, -.008, z),
            m["blue"] if i % 2 else m["red"], .004)
        box("Hand folded book paper block", (.221, .012, .017), (x, -.129, z), m["paper"], .002)
        for stitch in (-.073, -.044, -.012):
            box("Silk book binding loop", (.006, .018, .027), (x + stitch, -.134, z),
                m["paper"], .002, segments=1)
    lathe("Scroll jar interior and foot", [(.048, 0), (.062, .016), (.061, .135),
                                          (.065, .149), (.053, .152), (.049, .031)],
          (.490, .031, 1.404), m["clay"], 22)
    for i in range(3):
        x = .466 + .024 * i
        z = 1.514 + .008 * (i % 2)
        rot = (.09 * (i - 1), -.13 + .12 * i, 0)
        disc("Silk mounted scroll rolled paper", .013, .162, (x, .026, z), m["paper"], rot, 14)
        disc("Scroll wood endcap", .014, .010, (x, .028, z + .081), m["dark"], rot, 14)
    bx, by, bz = -.466, -.006, 1.337
    box("Rectangular bonsai glazed pot", (.241, .183, .055), (bx, by, bz + .027), m["clay"], .013)
    box("Bonsai moss top", (.207, .151, .012), (bx, by, bz + .060), m["edge"], .007)
    tube("Twisted pine bonsai trunk", [(bx, by, bz + .053), (bx + .034, by, bz + .126),
                                     (bx + .017, by + .013, bz + .174), (bx - .029, by + .017, bz + .221),
                                     (bx - .016, by + .020, bz + .267)],
         [.017, .015, .012, .009, .006], m["bark"], 10)
    for i, (dx, dy, dz, size) in enumerate([(-.083, .014, .147, .075), (.078, .003, .185, .071),
                                           (-.056, -.035, .231, .083), (-.013, .016, .273, .066)]):
        tip = (bx + dx, by + dy, bz + dz)
        rod("Pine bonsai broom branch", (bx + .016, by, bz + dz - .041), tip, .007, m["bark"], 8)
        sphere("Sculpted pine cloud pad", (size, size * .65, .025), tip,
               m["pine"] if i % 2 else m["sage"], segments=18, rings=9)
    box("Lacquer coffer in the lower display niche", (.306, .248, .142), (.444, .033, .216),
        m["dark"], .015)
    box("Lacquer coffer rounded red lid", (.318, .250, .038), (.444, .033, .296), m["red"], .011)
    box("Coffer brass lock escutcheon", (.068, .010, .072), (.444, -.094, .253), m["brass"], .009)
    box("Coffer lock slot", (.013, .006, .026), (.444, -.101, .254), m["black"], .003)
    for x in (.314, .574):
        box("Coffer folded brass corner protector", (.029, .015, .042), (x, -.095, .207), m["brass"], .004)
    box("Carved black stone inkstone", (.233, .139, .035), (-.406, .014, .159), m["black"], .010)
    disc("Inkstone recessed well", .044, .007, (-.440, .024, .178), m["dark"], sides=20).scale.y = .82
    rod("Antique bamboo writing brush", (-.505, -.060, .182), (-.333, -.027, .193),
        .0065, m["trim"], 10)
    rod("Writing brush tapered bristles", (-.333, -.027, .193), (-.294, -.019, .187),
        .009, m["black"], 10, .0015)
    for x in (-.522, .474):
        box("Bronze plaque on black lacquer base", (.194, .015, .048), (x, -.202, .096), m["black"], .006)
        for dx in (-.062, .062):
            sphere("Antique shelf gilt stud", (.012, .007, .012), (x + dx, -.212, .096),
                   m["brass"], segments=10, rings=6)


def bow(name, at, scale, satin, shade, metal):
    x, y, z = at
    lobes = [(0, -.019), (.036, -.067), (.113, -.099), (.170, -.078), (.179, -.022),
             (.155, .055), (.115, .077), (.065, .056), (.021, .023)]
    ribbons = [(0, .007), (.051, .002), (.102, -.054), (.117, -.137), (.091, -.128),
               (.068, -.159), (.049, -.082), (.013, -.040)]
    for side in (-1, 1):
        for label, outline, mat, dy in [("satin loop", lobes, satin, 0), ("folded ribbon tail", ribbons, shade, .018)]:
            coords = [(a * scale * side, b * scale) for a, b in outline]
            if side < 0:
                coords.reverse()
            slab(name + " " + label, coords, .047 * scale, (x, y + dy * scale, z),
                 mat, .012 * scale)
        tube(name + " piping", [(x + dx * side * scale, y - .024 * scale, z + dz * scale)
                                for dx, dz in [(0, 0), (.05, .020), (.105, .034), (.144, .023)]],
             .003 * scale, metal, 7)
    sphere(name + " sculpted center knot", (.042 * scale, .035 * scale, .048 * scale),
           at, satin, segments=12, rings=7)
    disc(name + " golden knot jewel", .014 * scale, .005 * scale,
         (x, y - .037 * scale, z), metal, FRONT, 16)


def cloud_pillow(name, x, y, z, scale, mat, rotate=0):
    outline = [(u, z0) for u, z0 in [(-.224, -.025), (-.220, -.049), (-.194, -.069),
               (-.132, -.074), (-.028, -.076), (.093, -.074), (.178, -.064),
               (.223, -.044), (.234, -.018), (.225, .012), (.205, .028),
               (.187, .030), (.181, .056), (.149, .071), (.126, .071),
               (.108, .106), (.077, .128), (.039, .135), (.021, .131),
               (-.001, .151), (-.039, .153), (-.081, .133), (-.110, .099),
               (-.158, .095), (-.184, .073), (-.193, .037), (-.214, .019)]]
    contour = [(.24, -.079), (.69, -.069), (.93, -.041), (1.0, 0),
               (.93, .041), (.69, .069), (.24, .079)]
    verts = [(u * shape * scale, depth * scale, (.019 + (v - .019) * shape) * scale)
             for shape, depth in contour for u, v in outline]
    n = len(outline)
    faces = [(j * n + i, (j + 1) * n + i, (j + 1) * n + (i + 1) % n, j * n + (i + 1) % n)
             for j in range(len(contour) - 1) for i in range(n)]
    faces += [tuple(range(n)), tuple(reversed(range(len(verts) - n, len(verts))))]
    mesh_object(name + " padded cloud silhouette", verts, faces, mat, (x, y, z), (0, 0, rotate),
                smooth=True)


def trinity_star(name, x, y, z, radius, mat):
    points = []
    for i in range(8):
        r = radius if i % 2 == 0 else radius * .34
        angle = i * TAU / 8 - math.pi / 2
        points.append((math.cos(angle) * r, math.sin(angle) * r))
    return slab(name, points, radius * .21, (x, y, z), mat, .0022)


def build_mika_bed(staging):
    m = palette(ivory="f3e4d2", rosewood="c48ca8", pillow="f7bdd8", cloud="fff1e1", trim="e4a5bf",
                shell="f7d8e2", mattress="f5e7e0", seam="db93b5")
    gold = material("Trinity satin gold leaf", "e5bc79", .43, .48)
    veil = material("Rose champagne translucent star veil", "fadce8", .76, alpha=.36)
    voile = material("Trinity layered rose silk translucent pelmet", "f5c2da", .77, alpha=.59)
    lace = ink("Trinity pink gold crescent star lace quilt", mika_lace(), staging, rough=.86)
    simple_bed_base("Mika ivory princess bed", 1.92, 1.375, .460, m["ivory"], m["rosewood"], m["mattress"])
    for x in (-.876, .876):
        for y in (-.609, .609):
            lathe("Fluted ivory canopy column",
                  [(.054, 0), (.059, .033), (.052, .092), (.039, .190), (.034, .316),
                   (.042, .429), (.027, .512), (.024, 1.242), (.035, 1.461),
                   (.045, 1.546), (.034, 1.609), (.023, 1.634)], (x, y, .034), m["ivory"], 14)
            for z in (.460, 1.501, 1.627):
                disc("Gold column moulding", .045, .024, (x, y, z), gold, sides=12)
            sphere("Trinity turned spindle finial", (.044, .044, .063), (x, y, 1.695),
                   gold, segments=12, rings=8)
    for y in (-.609, .609):
        arch = [(-.876 + 1.752 * i / 28, y, 1.651 + .309 * math.sin(math.pi * i / 28) ** .91)
                for i in range(29)]
        tube("Ivory canopy crown arch", arch, .021, m["ivory"], 8)
        tube("Satin gold canopy crown edge", [(x, y - .016, z + .007) for x, y, z in arch],
             .007, gold, 6)
    for x in (-.876, .876):
        rod("Ivory canopy side rail", (x, -.606, 1.652), (x, .606, 1.652), .018, m["ivory"])
    # A shallow ribbed roof leaves the arch silhouette readable through the voile.
    cols, rows = 28, 8
    verts = []
    for j in range(rows + 1):
        y = -.605 + 1.21 * j / rows
        for i in range(cols + 1):
            u = i / cols
            z = 1.651 + .309 * math.sin(math.pi * u) ** .91 - .041 * math.sin(math.pi * j / rows)
            z += .010 * math.sin(TAU * u * 9)
            verts.append((-.876 + 1.752 * u, y, z))
    faces = [(j * (cols + 1) + i, j * (cols + 1) + i + 1,
              (j + 1) * (cols + 1) + i + 1, (j + 1) * (cols + 1) + i)
             for j in range(rows) for i in range(cols)]
    mesh_object("Sheer arch canopy star voile roof", verts, faces, veil, smooth=True)
    valance("Front three ivory star voile draped swags", -.854, .854, -.612, 1.686, .132, voile, gold, 3, 10, 4, 5)
    valance("Back rose silk canopy swags", -.854, .854, .608, 1.685, .128, voile, m["trim"], 3, 10, 4, 5)
    for side in (-1, 1):
        side_x = side * .826
        curtain("Mika draped side curtain", -.871 if side < 0 else .582,
                -.582 if side < 0 else .871, -.612, 1.640, .548, veil,
                anchor="left" if side < 0 else "right", rows=8, cols=20)
        ellipse_rail("Canopy curtain rose gold clasp", (side_x, -.601, 1.095), .056, .023,
                     .006, gold, "XY", 20, 6)
        bow("Sheer canopy tie-back bow", (side_x, -.647, 1.092), .32, m["pillow"], m["seam"], gold)
    for x, z, r in [(-.568, 1.369, .052), (-.360, 1.453, .040), (.356, 1.438, .048), (.555, 1.353, .037)]:
        rod("Hanging star fine gold chain", (x, -.578, 1.663), (x, -.578, z + r), .0022, gold, 6)
        trinity_star("Trinity hanging four-point star", x, -.578, z, r, gold)
    moon = []
    for i in range(17):
        angle = .58 + (TAU - 1.16) * i / 16
        moon.append((.087 * math.cos(angle), .083 * math.sin(angle)))
    a, b = moon[-1], moon[0]
    inner = quad_curve((a[0], 0, a[1]), (-.078, 0, 0), (b[0], 0, b[1]), 16)
    moon.extend((point.x, point.z) for point in inner[1:-1])
    rod("Crescent moon fine gold chain", (0, -.575, 1.675), (0, -.575, 1.511), .003, gold, 6)
    slab("Hanging cut golden crescent moon", moon, .013, (0, -.575, 1.446), gold, .003)
    headboard = [(-.491, -.189), (.491, -.189), (.489, -.016), (.379, .086),
                 (.248, .088), (.140, .179), (0, .212), (-.140, .179),
                 (-.248, .088), (-.379, .086), (-.489, -.016)]
    slab("Shell-profile tufted headboard", headboard, .096, (-.840, 0, .610), m["shell"],
         .019, (0, 0, math.pi / 2))
    for y, z in [(-.29, .660), (-.15, .700), (0, .743), (.15, .700), (.29, .660)]:
        sphere("Tiny gold headboard tuft", (.014, .013, .013), (-.786, y, z), gold, segments=10, rings=5)
    cushion("Blush pillow on canopy bed", (.388, .420, .121), (-.640, .270, .527), m["pillow"], (.13, -.31, .17))
    cushion("Cream pillow on canopy bed", (.372, .398, .132), (-.642, -.255, .530), m["cloud"], (-.13, -.30, -.14))
    cloud_pillow("Ivory cloud pillow", -.570, -.275, .570, .88, m["cloud"], -.14)
    cloud_pillow("Blush cloud pillow", -.601, .137, .586, .75, m["pillow"], .10)
    cloud_pillow("Mini pale cloud pillow", -.320, .198, .519, .52, m["shell"], -.19)
    cushion("Star and moon lace quilt top", (1.151, 1.056, .102), (.275, .009, .490), lace, count=48)
    cushion("Folded satin contrasting quilt hem", (.128, 1.030, .065), (-.274, .006, .539), m["shell"], count=32)
    valance("Sakura pink pleated quilt ruffle", -.291, .827, -.529, .489, .070,
            m["pillow"], m["cloud"], 9, 6, 4, 5)
    bow("Quilt large embroidered satin bow", (.469, -.565, .461), .62, m["pillow"], m["seam"], gold)


def build_mika_vanity(staging):
    m = palette(ivory="f3e5d8", shell="efd0df", rose="d997b9", pink="ebb0ca",
                lining="f6e4e0", velvet="bc83a6", phial="cb94af", cake="e8ac82",
                cream="fff1de", berry="d86586", mint="91ad91")
    gold = material("Vanity burnished pink gold", "d4a96d", .38, .58)
    bulbs = material("Vanity soft candle white bulbs", "ffe4ab", .44, glow=.65)
    mirror = ink("Vanity hand-painted soft mirror highlights", mirror_art(), staging, rough=.26, metal=.22)
    cx, cy = 0, .133
    for x in (-.570, .570):
        for y in (-.023, .293):
            cabriole("Vanity turned and gilded leg", x, y, .633, 1.22, m["ivory"])
            disc("Vanity gilded foot ferrule", .030, .028, (x, y, .030), gold)
    box("Off-white curved vanity apron", (1.274, .395, .158), (cx, cy, .594), m["ivory"], .038, segments=3)
    box("Pink gold piped vanity top", (1.360, .447, .063), (cx, cy, .689), m["shell"], .026, segments=3)
    box("Vanity gold fillet edge", (1.295, .009, .011), (cx, -.091, .689), gold, .004)
    for x, width in ((-.442, .303), (0, .501), (.442, .303)):
        box("Satin pink raised drawer panel", (width, .022, .103), (x, -.072, .590), m["rose"], .014)
        box("Centre pale drawer inset", (width - .038, .009, .069), (x, -.086, .595), m["shell"], .010)
        sphere("Drawer gold rosette pull", (.025, .018, .020), (x, -.105, .595), gold, segments=14, rings=8)
    for x in (-.281, .281):
        box("Mirror upright support", (.046, .058, .452), (x, .253, .869), m["ivory"], .012)
        disc("Mirror stand turning pivot", .023, .061, (x, .223, 1.009), gold, FRONT)
    mx, my, mz = 0, .193, 1.108
    slab("Oval ivory mirror cabinet", oval_outline(.424, .391, 60), .078,
         (mx, my, mz), m["ivory"], .019)
    slab("Oval mirror silver highlights with hand-cut silhouette", oval_outline(.344, .308, 60),
         .010, (mx, my - .046, mz), mirror, .003, uv_box=(.688, .616))
    ellipse_rail("Gold oval mirror inner fillet", (mx, my - .051, mz), .351, .315, .008, gold, count=60)
    ellipse_rail("Gold oval mirror outer fillet", (mx, my - .045, mz), .409, .376, .009, gold, count=60)
    for i in range(16):
        angle = i * TAU / 16
        x, z = .380 * math.cos(angle), mz + .343 * math.sin(angle)
        disc("Faceted mirror bulb brass bezel", .019, .012, (x, my - .050, z), gold, FRONT, 14)
        sphere("Vanity glowing globe bulb", (.016, .015, .016), (x, my - .060, z), bulbs,
               segments=12, rings=8)
    bow("Vanity crown oversize rose bow", (0, my - .059, 1.469), 1.0, m["pink"], m["rose"], gold)
    for x, y, radius, h in ((-.473, .100, .057, .133), (-.560, .209, .045, .165)):
        lathe("Tinted cut-glass perfume decanter", [(radius * .71, 0), (radius, .017),
                                                  (radius, h * .61), (radius * .39, h * .88),
                                                  (radius * .32, h)], (x, y, .720), m["phial"], 12)
        disc("Perfume golden stopper", radius * .40, .027, (x, y, .724 + h), gold, sides=12)
    box("Velvet lined jewellery casket", (.210, .158, .080), (-.269, .102, .754), m["velvet"], .020)
    box("Jewellery box gilded closure", (.063, .018, .030), (-.269, .019, .758), gold, .007)
    sphere("Jewellery casket pearl catch", (.013, .010, .015), (-.269, .008, .759), m["cream"],
           segments=12, rings=7)
    # Open gift box with individually iced strawberry Swiss-roll slices.
    bx, by = .379, .088
    box("Strawberry roll gift box base", (.405, .257, .039), (bx, by, .736), m["rose"], .011)
    for s in (-1, 1):
        box("Gift box folded long wall", (.405, .015, .053), (bx, by + s * .118, .767), m["shell"], .005)
        box("Gift box folded short wall", (.015, .232, .053), (bx + s * .195, by, .767), m["shell"], .005)
    box("Open strawberry gift box hinged lid", (.403, .018, .181), (bx, by + .133, .842), m["shell"],
        .011, (-.32, 0, 0))
    for i in range(3):
        x = bx - .120 + i * .119
        disc("Strawberry Swiss roll sponge", .054, .116, (x, by - .006, .801), m["cake"], FRONT, 28)
        disc("Swiss roll sliced cream filling", .043, .006, (x, by - .064, .803), m["cream"], FRONT)
        spiral = []
        for j in range(34):
            angle = j * TAU / 19
            r = .039 * (1 - j / 36)
            spiral.append((x + r * math.cos(angle), by - .069, .803 + r * math.sin(angle)))
        tube("Strawberry jam spiral", spiral, .0027, m["berry"], 6)
        sphere("Fresh strawberry garnish", (.026, .022, .025), (x, by + .009, .856), m["berry"],
               segments=14, rings=8)
        for dx in (-.012, .012):
            sphere("Strawberry calyx", (.016, .008, .004), (x + dx, by + .009, .875),
                   m["mint"], (0, .25, 0), segments=10, rings=5)
    sy = -.247
    for angle in (math.pi / 2, math.pi * 7 / 6, math.pi * 11 / 6):
        cabriole("Three-legged vanity stool foot", .135 * math.cos(angle), sy + .112 * math.sin(angle),
                 .350, .69, m["ivory"])
    disc("Round stool turned ivory apron", .193, .045, (0, sy, .348), m["ivory"], sides=32)
    lathe("Seat | Mika vanity velvet stool", [(.158, 0), (.185, .012), (.192, .036),
                                              (.179, .056), (.147, .069)], (0, sy, .371), m["velvet"], 40)
    ellipse_rail("Round velvet stool gold piping", (0, sy, .401), .190, .190, .004, gold, "XY")
    for x in (-.061, .061):
        disc("Pink velvet covered button", .010, .003, (x, sy, .4405), m["pink"], sides=12)


def globe_art():
    art = Art(512, 256, "436c77")
    art.gradient("9caa90", "365f71")
    continents = [
        [(42, 73), (72, 52), (103, 40), (130, 48), (143, 70), (124, 82), (121, 103),
         (105, 116), (98, 140), (82, 118), (76, 99), (49, 96), (35, 88)],
        [(104, 134), (126, 135), (161, 151), (158, 177), (139, 191), (132, 219),
         (113, 205), (110, 185), (115, 171), (99, 149)],
        [(254, 82), (270, 68), (286, 53), (337, 57), (353, 40), (412, 51), (442, 72),
         (467, 70), (480, 89), (443, 106), (424, 132), (402, 121), (386, 148),
         (368, 133), (355, 105), (325, 100), (310, 117), (273, 102), (251, 107)],
        [(257, 111), (287, 105), (310, 116), (327, 137), (308, 157), (292, 191),
         (267, 183), (264, 158), (243, 146), (247, 123)],
        [(406, 169), (432, 159), (462, 173), (470, 197), (439, 211), (412, 193)],
        [(153, 47), (163, 36), (195, 31), (203, 47), (175, 67), (155, 62)],
    ]
    for shape in continents:
        art.poly(shape, "cfb87e")
        art.line(shape + [shape[0]], "9f885f", 2)
    for x in range(0, 512, 32):
        art.rect(x, 0, x + 1, 256, "91a190")
    for y in range(24, 256, 24):
        art.rect(0, y, 512, y + 1, "a2ab93")
    return art


def build_aru(staging):
    m = palette(walnut="4a3036", ebony="2b222c", rim="764746", leather="843d50",
                tuck="a76268", shade="562e43", board="765047", cork="b18662", linen="f9dfbb",
                pen="303147", paper="e7cdb3")
    brass = material("Aru antique brass", "c3a06a", .42, .63)
    flame = material("Warm candle flame", "ffc575", .40, glow=.68)
    board = ink("Problem Solver 68 original request typography and notes", request_board_art(), staging)
    world = ink("Brass globe engraved vintage world chart", globe_art(), staging, rough=.56)
    x, y = -.275, -.092
    box("Executive desk walnut top", (1.284, .557, .083), (x, y, .6825), m["walnut"], .026, segments=3)
    box("Burgundy leather blotter", (.672, .345, .014), (x, y - .036, .730), m["leather"], .016)
    box("Desk gold accent under the rolled edge", (1.229, .016, .013), (x, -.375, .672),
        brass, .004)
    for sign in (-1, 1):
        side = x + sign * .443
        box("Executive desk paneled pedestal", (.303, .484, .586), (side, y, .344), m["ebony"], .017)
        box("Walnut pedestal carved plinth", (.334, .520, .052), (side, y, .026), m["walnut"], .014)
        for i in range(3):
            z = .168 + i * .157
            box("Raised walnut drawer front", (.271, .021, .139), (side, y - .247, z), m["rim"], .011)
            box("Inset burgundy drawer panel", (.237, .011, .112), (side, y - .260, z), m["walnut"], .008)
            tube("Antique brass drawer pull", [(side - .046, y - .267, z), (side - .035, y - .281, z - .009),
                                              (side + .035, y - .281, z - .009), (side + .046, y - .267, z)],
                 .006, brass, 8)
    box("Executive desk recessed modesty panel", (.592, .035, .386), (x, -.270, .430), m["walnut"], .015)
    box("Blind-tooled front leather modesty inset", (.519, .017, .263), (x, -.292, .423), m["shade"], .016)
    for dx in (-.222, .222):
        box("Executive brass border on panel", (.008, .005, .212), (x + dx, -.305, .423), brass, .002)
    for z in (.310, .537):
        box("Executive brass border on panel", (.448, .005, .008), (x, -.305, z), brass, .002)
    bx, by = .619, .317
    for dx in (-.261, .261):
        for ys in (-.102, .084):
            rod("Commission board stand leg", (bx + dx, by + ys, .027),
                (bx + dx, by, .794), .023, m["ebony"])
        box("Commission board post foot", (.093, .244, .046), (bx + dx, by - .010, .023), m["walnut"], .010)
        box("Commission board mahogany frame stile", (.045, .064, .731),
            (bx + dx, by, 1.033), m["walnut"], .012)
    for z in (.686, 1.395):
        box("Commission board carved edge", (.573, .070, .051), (bx, by, z), m["walnut"], .014)
    box("Commission board pinned cork backing", (.520, .036, .664), (bx, by, 1.041), m["cork"], .010)
    picture("Cork board with requests and custom 68 badge", .511, .659, (bx, by - .019, 1.041), board)
    for dx, z in [(-.126, 1.156), (.002, 1.171), (.158, 1.147), (-.114, .930), (.060, .958)]:
        sphere("Three-dimensional ruby notice pin", (.008, .007, .008), (bx + dx, by - .024, z),
               m["tuck"], segments=10, rings=6)
    gx, gy = -.695, -.036
    lathe("Brass globe pedestal", [(.064, 0), (.078, .012), (.061, .034), (.033, .044),
                                  (.025, .093), (.041, .105)], (gx, gy, .724), brass)
    gz, radius = .933, .112
    profile = [(radius * max(.004, math.sin(math.pi * i / 24)), gz - radius * math.cos(math.pi * i / 24))
               for i in range(25)]
    lathe("Sepia map of the world globe", [(r, z - gz) for r, z in profile],
          (gx, gy, gz), world, 48, (.13, -.22, .34), uv=True)
    ellipse_rail("Brass engraved globe meridian ring", (gx, gy, gz), .129, .132,
                 .0075, brass, count=48)
    for z in (gz - .126, gz + .126):
        sphere("Globe brass pivot finial", (.015, .012, .015), (gx, gy, z), brass, segments=12, rings=7)
    lx, ly = .145, -.067
    lathe("Three-arm candelabra heavy brass base", [(.052, 0), (.066, .009), (.062, .019),
                                                (.032, .030), (.023, .056), (.015, .126)],
          (lx, ly, .724), brass)
    for i, dx in enumerate((-.098, 0, .098)):
        z = .942 if not dx else .906
        tube("Candelabra scrolling brass arm", [(lx, ly, .809), (lx + dx * .55, ly, .812),
                                               (lx + dx * .9, ly, .841), (lx + dx, ly, z)],
             .009, brass, 10)
        disc("Candle drip pan", .029, .013, (lx + dx, ly, z), brass)
        rod("Ivory pillar candle", (lx + dx, ly, z + .005), (lx + dx, ly, z + .092),
            .013, m["linen"], 16, .011)
        sphere("Small candle flame", (.007, .006, .016), (lx + dx, ly, z + .104), flame,
               segments=12, rings=8)
    for i in range(3):
        box("Executive desk pale paper stack", (.219, .143, .008),
            (-.284, -.188 + i * .007, .741 + i * .007), m["paper"], .003, (0, 0, -.13 + i * .053))
    rod("Black fountain pen on blotter", (-.197, -.245, .763), (-.128, -.186, .763), .005, m["pen"], 10)
    rod("Brass fountain pen nib", (-.128, -.186, .763), (-.114, -.174, .763), .004, brass, 8, .001)
    sx, sy = -.236, .336
    disc("Boss chair bronze height-adjustable column", .031, .307, (sx, sy, .233), brass)
    disc("Boss chair dark adjustment collar", .046, .138, (sx, sy, .222), m["ebony"])
    for i in range(5):
        angle = i * TAU / 5
        dx, dy = .170 * math.cos(angle), .170 * math.sin(angle)
        rod("Swivel chair five-point base spoke", (sx, sy, .126), (sx + dx, sy + dy, .058),
            .018, m["ebony"])
        disc("Boss chair swivel caster", .031, .024, (sx + dx, sy + dy, .031), m["ebony"], FRONT, 14)
    cushion("Seat | Aru burgundy leather executive chair", (.464, .300, .092), (sx, sy, .414), m["leather"])
    outline = [(-.205, -.223), (.205, -.223), (.212, .099), (.172, .221),
               (.083, .256), (-.083, .256), (-.172, .221), (-.212, .099)]
    slab("Burgundy button-tufted high chair back", outline, .087, (sx, .470, .736),
         m["leather"], .032, (-.125, 0, .08))
    tube("Gilded chair back perimeter", [(sx + dx * .94, .421 + z * .124, .736 + z * .99)
                                         for dx, z in outline], .005, brass, 8, closed=True)
    for row in range(3):
        for col in range(3):
            x0 = sx + (col - 1) * .098 + .015 * (row % 2)
            z = .638 + row * .103
            sphere("Chair leather covered diamond tuft", (.014, .008, .014),
                   (x0, .421 + (z - .736) * .124, z), m["shade"], segments=12, rings=7)
    for dx in (-.229, .229):
        tube("Chair brass arm strut", [(sx + dx, .344, .438), (sx + dx, .320, .509),
                                      (sx + dx, .268, .555), (sx + dx, .233, .566)], .010, brass)
        cushion("Burgundy padded chair armrest", (.057, .198, .040), (sx + dx, .309, .578),
                m["shade"], count=24)


def build_yuuka(staging):
    m = palette(white="edf1f1", blue="425e87", edge="7f9cb9", navy="29364e", steel="a3b7c8",
                cushion="58739e", powder="d8e7eb", folder="607d9c", mint="a9d6c5", mint_dark="6b9f94",
                pastel="b8d2eb", pink="e3a9c3", paper="f4f1e5", lilac="b7abc8")
    report = ink("Seminar expense ledger screen", ledger_art(False), staging, rough=.26, glow=.15)
    chart = ink("Seminar budget forecast curve screen", ledger_art(True), staging, rough=.26, glow=.15)
    dx, dy = -.328, .127
    box("Seminar white worktop", (1.284, .523, .069), (dx, dy, .6965), m["white"], .024, segments=3)
    box("Seminar powder blue worktop leading edge", (1.219, .016, .015), (dx, dy - .263, .690),
        m["edge"], .004)
    for x in (dx - .550, dx + .550):
        box("Desk square tubular leg frame", (.067, .069, .617), (x, dy + .122, .343), m["white"], .014)
        box("Seminar desk flat rail foot", (.103, .505, .044), (x, dy, .022), m["blue"], .012)
        box("Desk rear leg stiffener", (.055, .304, .043), (x, dy + .010, .584), m["edge"], .009)
    box("Desk blue rear structural bar", (1.074, .065, .100), (dx, dy + .192, .521), m["blue"], .014)
    box("White bookkeeping drawer pedestal", (.286, .381, .500), (.106, .166, .299), m["powder"], .020)
    for z in (.137, .264, .392):
        box("Seminar clean front filing drawer", (.264, .021, .103), (.106, -.034, z), m["white"], .012)
        box("Recessed blue handle", (.098, .012, .014), (.106, -.048, z + .025), m["edge"], .005)
    for i, (x, z, angle, image) in enumerate([(-.622, 1.101, .13, report), (-.121, 1.130, -.09, chart)]):
        table_y = .229
        box("Monitor foot plate", (.224, .162, .025), (x, table_y, .743), m["blue"], .009)
        box("Monitor neck with cable chase", (.065, .059, .260), (x, table_y + .019, .882), m["steel"], .011)
        rotation = (0, 0, angle)
        box("Two-tone financial terminal shell", (.477, .052, .330), (x, table_y, z),
            m["white"], .019, rotation)
        front = Vector((math.sin(angle), -math.cos(angle), 0))
        p = Vector((x, table_y, z))
        box("Terminal blue bezel", (.455, .011, .303), p + .028 * front, m["navy"], .010, rotation)
        picture("Financial expense statement" if not i else "Financial budget trend curve",
                .434, .280, p + .035 * front, image, rotation)
        sphere("Terminal active indicator", (.007, .004, .005), p + .035 * front + Vector((.186, 0, -.149)),
               m["mint"], segments=10, rings=6)
        tube("Monitor data cable", [(x, table_y + .030, z - .114), (x, table_y + .072, .883),
                                   (x + .054, table_y + .092, .767)], .005, m["navy"])
    box("Compact accounting keyboard shell", (.424, .113, .025), (-.410, -.030, .743), m["powder"], .010)
    typing_keys = []
    for row in range(4):
        for col in range(13):
            typing_keys.append(box("Keycap", (.026, .017, .008), (-.579 + col * .028, -.070 + row * .022, .759),
                                   m["white"] if col < 10 else m["edge"], .002, segments=1))
    white_keys = [obj for obj in typing_keys if obj.data.materials[0] == m["white"]]
    blue_keys = [obj for obj in typing_keys if obj.data.materials[0] == m["edge"]]
    merge_meshes("Accounting keyboard pale keycaps", white_keys)
    merge_meshes("Accounting keyboard blue keycaps", blue_keys)
    cushion("Seminar white optical mouse", (.077, .118, .038), (-.115, -.013, .750), m["white"], count=28)
    box("Optical mouse dark scroll wheel", (.011, .016, .010), (-.115, .018, .772), m["blue"], .003)
    calc_x, calc_y = .103, -.023
    calculator_angle = .095
    box("Calculator dark blue shell", (.132, .157, .028), (calc_x, calc_y, .743),
        m["navy"], .010, (0, 0, calculator_angle))
    box("Calculator mint LCD", (.095, .039, .007), (calc_x - .005, calc_y + .044, .760),
        m["mint"], .004, (0, 0, calculator_angle))
    calc_keys = []
    for row in range(3):
        for col in range(4):
            calc_keys.append(box("Calculator membrane button", (.019, .017, .008),
                                 (calc_x + (col - 1.5) * .024, calc_y - .054 + row * .023, .763),
                                 m["powder"], .002, segments=1))
    merge_meshes("Calculator numeric button matrix", calc_keys)
    for i in range(4):
        x = .102 + i * .043
        box("Blue-grey accounts ring binder", (.038, .161, .241), (x, .237, .847),
            m["folder"] if i % 2 else m["edge"], .007)
        box("Binder paper page stack", (.027, .150, .209), (x, .247, .850), m["paper"], .003)
        box("Binder spine project label", (.021, .006, .062), (x, .153, .884), m["white"], .002)
        disc("Binder finger ring", .0075, .005, (x, .152, .801), m["navy"], FRONT, 12)
    sx, sy = -.379, -.268
    disc("Task chair gas lift", .034, .301, (sx, sy, .238), m["steel"])
    disc("Task chair height sleeve", .045, .119, (sx, sy, .191), m["blue"])
    for i in range(5):
        angle = i * TAU / 5
        x, y = sx + .137 * math.cos(angle), sy + .121 * math.sin(angle)
        rod("Office chair five star base", (sx, sy, .130), (x, y, .056), .017, m["blue"])
        disc("Office chair swivel caster", .027, .026, (x, y, .027), m["navy"], FRONT, 14)
    cushion("Seat | Yuuka office chair", (.405, .310, .098), (sx, sy, .401), m["cushion"], count=36)
    box("Office chair adjustable lumbar spine", (.092, .034, .233), (sx, -.396, .533), m["blue"],
        .010, (.08, 0, 0))
    cushion("Ergonomic task chair perforated back cushion", (.384, .389, .072), (sx, -.408, .680),
            m["cushion"], (math.pi / 2 + .10, 0, 0), count=36)
    for x in (sx - .105, sx - .070, sx - .035, sx, sx + .035, sx + .070, sx + .105):
        tube("Task chair subtle blue woven rib", [(x, -.452, .612), (x, -.452, .670), (x, -.452, .732)],
             .0027, m["edge"], 6)
    for x in (sx - .199, sx + .199):
        tube("Task chair moulded arm", [(x, -.303, .405), (x, -.298, .463),
                                      (x, -.254, .508), (x, -.160, .505)], .010, m["navy"])
        box("Task chair soft arm cap", (.038, .140, .029), (x, -.212, .518), m["blue"], .010)
    mx = .690
    cushion("Pale mint unfurled yoga mat", (.501, .827, .020), (mx, -.012, .012), m["mint"], count=40)
    rod("Yoga mat rolled outer lip", (mx - .230, .342, .051), (mx + .230, .342, .051),
        .046, m["mint_dark"], 28)
    rod("Yoga mat rolled inner layer", (mx - .235, .342, .051), (mx + .235, .342, .051),
        .033, m["mint"], 24)
    for sign in (-1, 1):
        rod("Thin embossed mat trim", (mx + .227 * sign, -.351, .019),
            (mx + .227 * sign, .310, .019), .0035, m["mint_dark"], 7)
    for x, y, hue, angle in [(.575, -.216, m["pastel"], -.21), (.765, -.277, m["pink"], .24)]:
        axis = Vector((math.cos(angle), math.sin(angle), 0))
        at = Vector((x, y, .063))
        rod("Pastel dumbbell soft grip handle", at - .061 * axis, at + .061 * axis, .015, hue, 14)
        for sign in (-1, 1):
            center = at + sign * .068 * axis
            disc("Dumbbell rounded hexagonal weight", .040, .047, center, hue,
                 axis.to_track_quat("Z", "Y").to_euler(), 6)
            disc("Dumbbell end weight medallion", .019, .007, center + sign * .025 * axis,
                 hue, axis.to_track_quat("Z", "Y").to_euler(), 12)


def build_mari(staging):
    m = palette(ivory="f0e4d2", warm="d9bb96", honey="a5795d", soft="faeddf", clay="daceae",
                linen="eee0d1", seam="c9b9bc", stem="668f76", leaf="86a68a", pollen="e0b576")
    brass = material("Chapel lamp antique burnished brass", "ba8d60", .52, .47)
    glass = ink("Chapel rose window leaded colored glass", stained_glass(), staging, rough=.43, glow=.48)
    hymn = ink("Mari illuminated chapel prayer hymnal", score_art("MORNING HYMN", "665877"), staging)
    for x in (-.600, .600):
        for y in (-.043, .244):
            cabriole("Ivory prayer desk moulded leg", x, y, .644, 1.03, m["ivory"])
            disc("Prayer desk warm wood foot", .033, .030, (x, y, .022), m["warm"])
    box("Ivory prayer table edge", (1.420, .472, .068), (0, .113, .686), m["ivory"], .022, segments=3)
    box("Carved warm ivory apron", (1.321, .380, .132), (0, .111, .602), m["ivory"], .019)
    box("Ivory recessed fascia detail", (.634, .022, .072), (0, -.084, .612), m["warm"], .012)
    for x in (-.539, -.432, .432, .539):
        trinity_star("Petal-marked ivoried drawer inlay", x, -.086, .601, .031, m["warm"])
    for z in (.585, .661):
        box("Carved prayer desk beading", (1.244, .014, .013), (0, -.139, z), m["warm"], .004)

    # Open ogee tracery reads against the room behind the desk.
    y = .274
    arch = (quad_curve((-.578, y, .715), (-.584, y, 1.280), (0, y, 1.500), 20)
            + quad_curve((0, y, 1.500), (.584, y, 1.280), (.578, y, .715), 20)[1:])
    tube("Carved pointed ivory chapel arch", arch, .027, m["ivory"], 12)
    tube("Narrow warm carved arch bead", [(x, y - .020, z + .004) for x, y, z in arch],
         .008, m["warm"], 8)
    for side in (-1, 1):
        x = side * .429
        inner = (quad_curve((x - .130, y, .715), (x - .134, y, 1.002), (x, y, 1.170), 14)
                 + quad_curve((x, y, 1.170), (x + .134, y, 1.002), (x + .130, y, .715), 14)[1:])
        tube("Flanking open pointed lancet tracery", inner, .014, m["ivory"], 9)
        disc("Tall chapel stile capital", .034, .050, (x, y, .754), m["warm"], sides=16)
    ellipse_rail("Carved altar arch circular halo", (0, y, 1.272), .125, .125, .016,
                 m["ivory"], count=44)
    for i in range(4):
        angle = math.pi * i / 2
        ellipse_rail("Ivory quatrefoil tracery lobe", (.055 * math.cos(angle), y,
                                                      1.272 + .055 * math.sin(angle)),
                     .057, .057, .008, m["warm"], count=24, sides=7)
    trinity_star("Chapel arch small petal crest", 0, y - .022, 1.272, .044, m["warm"])
    box("Lower choir desk rear book rails", (1.159, .054, .053), (0, y, .851), m["ivory"], .009)

    x0, y0 = -.472, .040
    lathe("Rose glass chapel lamp ornate foot", [(.056, 0), (.098, .009), (.088, .022),
                                                (.044, .037), (.029, .062), (.033, .085),
                                                (.018, .117), (.016, .197)],
          (x0, y0, .720), brass)
    # Six lead-framed trapezoids form the shade, each with its own complete rose window.
    outer, inner = .149, .069
    bot, top = .906, 1.105
    for i in range(6):
        a = i * TAU / 6 - TAU / 3
        b = a + TAU / 6
        points = [(x0 + radius * math.cos(angle), y0 + radius * math.sin(angle), z)
                  for radius, angle, z in [(outer, a, bot), (outer, b, bot),
                                           (inner, b, top), (inner, a, top)]]
        corners = [(0, 0), (1, 0), (1, 1), (0, 1)]
        mesh_object("Illuminated rose window miniature glass panel", points, [(0, 1, 2, 3)], glass,
                    uv=lambda f, l, v: corners[v])
        rod("Leaded shade corner ridge", points[0], points[3], .0055, brass, 8)
        rod("Leaded shade lower trace", points[0], points[1], .0055, brass, 8)
        rod("Leaded shade upper trace", points[3], points[2], .0045, brass, 8)
    lathe("Hexagonal chapel lamp canopy finial", [(.065, 0), (.068, .009), (.044, .025),
                                                  (.023, .042), (.009, .063)],
          (x0, y0, 1.104), brass, 12)
    sphere("Chapel lamp rounded top knob", (.012, .012, .013), (x0, y0, 1.170),
           brass, segments=12, rings=7)
    for x in (-.241, .241):
        beam("Hymnal standing oak rear easel", (x, .191, .722), (x, .192, .993), .027, .030, m["honey"])
    angle = -.42
    box("Tilted curved wood hymnal rack", (.536, .030, .315), (0, .083, .876),
        m["honey"], .016, (angle, 0, 0))
    box("Carved wood score shelf lip", (.551, .069, .028), (0, .018, .746), m["warm"], .009)
    box("Soft hymn book leather cover", (.475, .020, .270), (0, .067, .877), m["seam"], .010, (angle, 0, 0))
    box("Open hymnal leaf thickness", (.457, .014, .256), (0, .052, .882), m["soft"], .004, (angle, 0, 0))
    picture("Open Morning Hymn printed score", .449, .246, (0, .044, .886), hymn, (angle, 0, 0))
    tube("Ivory bookmark ribbon", [(.097, .005, .772), (.100, -.012, .746), (.115, -.022, .713)],
         .0035, m["seam"], 6)

    vx, vy = .465, .110
    lathe("Ivory lily vase flared greenstem mouth", [(.043, 0), (.057, .012), (.074, .078),
                                                      (.061, .148), (.038, .175), (.043, .194),
                                                      (.036, .199), (.032, .178), (.032, .156)],
          (vx, vy, .720), m["clay"])
    for i, (dx, dy, z) in enumerate([(-.087, -.034, 1.135), (.010, .014, 1.224), (.098, -.018, 1.113)]):
        apex = Vector((vx + dx, vy + dy, z))
        tube("White lily gracefully curved stem", [(vx, vy, .896), (vx + dx * .28, vy + dy * .4, .966),
                                                  (vx + dx * .59, vy + dy * .8, z - .041), apex],
             .0045, m["stem"], 8)
        direction = Vector((dx * 4, -1, .73)).normalized()
        u = direction.cross(Vector((0, 0, 1))).normalized()
        v = u.cross(direction).normalized()
        flower = apex + direction * .028
        for j in range(6):
            a = j * TAU / 6 + i * .23
            radial = math.cos(a) * u + math.sin(a) * v
            center = apex + radial * .032 + direction * .022
            tube("Porcelain white lily petal",
                 [apex + radial * .008, center, apex + radial * .056 + direction * .035,
                  apex + radial * .070 + direction * .030],
                 [.005, .013, .011, .0015], m["soft"], 9)
        sphere("Pale gold lily pollen", (.012, .010, .012), flower, m["pollen"], segments=12, rings=7)
        for sign in (-1, 1):
            sphere("Lily elongated sage leaf", (.050, .014, .008),
                   (vx + dx * .32 + sign * .041, vy + dy * .30, .986 + .018 * i),
                   m["leaf"], (0, -sign * .38, sign * .46), segments=14, rings=7)
    sx, sy = 0, -.253
    for x in (-.167, .167):
        for yy in (sy - .093, sy + .093):
            cabriole("Chapel chair turned ivory foot", x, yy, .357, .76, m["ivory"])
    box("White chair carved seat frame", (.441, .289, .063), (sx, sy, .356), m["ivory"], .013)
    cushion("Seat | Mari white single prayer chair", (.461, .313, .092), (sx, sy, .394), m["linen"], count=36)
    chair_arch = (quad_curve((-.188, -.370, .389), (-.205, -.391, .737), (0, -.391, .831), 15)
                  + quad_curve((0, -.391, .831), (.205, -.391, .737), (.188, -.370, .389), 15)[1:])
    tube("White prayer chair open carved arch", chair_arch, .022, m["ivory"], 10)
    cushion("Cream prayer chair upper back pad", (.288, .218, .064), (0, -.370, .610),
            m["linen"], (math.pi / 2, 0, 0), count=32)
    ellipse_rail("White chair gilded rosette opening", (0, -.388, .757), .040, .040, .007,
                 m["warm"], count=24, sides=7)


ASSETS = (
    ("ba_hina_upright_piano.glb", (1.48, 1.24, .88), build_hina,
     (("Seat | Hina bench", .44, 1), ("Keyboard 52", .72, 1), ("Keyboard 36", .7405, 1))),
    ("ba_kazusa_guitar_corner.glb", (1.56, 1.38, .72), build_kazusa, ()),
    ("ba_midori_art_easel.glb", (1.28, 1.56, .82), build_midori, ()),
    ("ba_shiroko_road_bike_rack.glb", (1.68, 1.42, .66), build_shiroko, ()),
    ("ba_hoshino_whale_daybed.glb", (1.95, .92, 1.18), build_hoshino, (("Mattress |", .462, 1),)),
    ("ba_kisaki_lacquer_bed.glb", (2.05, 1.88, 1.36), build_kisaki_bed, (("Mattress |", .458, 1),)),
    ("ba_kisaki_oriental_tea_pavilion.glb", (1.88, 1.62, 1.05), build_kisaki_tea, (("Seat |", .18, 2),)),
    ("ba_kisaki_antique_shelf.glb", (1.42, 1.82, .44), build_kisaki_shelf, ()),
    ("ba_mika_canopy_bed.glb", (1.92, 1.98, 1.38), build_mika_bed, (("Mattress |", .460, 1),)),
    ("ba_mika_princess_vanity.glb", (1.36, 1.54, .74), build_mika_vanity,
     (("Seat |", .44, 1), ("Pink gold piped vanity top", .7205, 1))),
    ("ba_aru_boss_desk.glb", (1.86, 1.42, .88), build_aru,
     (("Seat |", .46, 1), ("Executive desk walnut top", .724, 1))),
    ("ba_yuuka_accounting_station.glb", (1.96, 1.36, .92), build_yuuka,
     (("Seat |", .45, 1), ("Seminar white worktop", .731, 1))),
    ("ba_mari_chapel_nook.glb", (1.42, 1.52, .76), build_mari,
     (("Seat |", .44, 1), ("Ivory prayer table edge", .720, 1))),
)


def scene_meshes():
    return [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]


def bounds(objects):
    low = [math.inf] * 3
    high = [-math.inf] * 3
    for obj in objects:
        transform = obj.matrix_world
        for vertex in obj.data.vertices:
            point = transform @ vertex.co
            for axis, value in enumerate(point):
                low[axis] = min(low[axis], value)
                high[axis] = max(high[axis], value)
    return low, high


def normalize_scene(objects):
    for obj in objects:
        # Bake evaluated geometry before measuring, including subdivision and bevels.
        bpy.context.view_layer.objects.active = obj
        for modifier in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.context.view_layer.update()
    for obj in objects:
        obj.data.transform(obj.matrix_world)
        obj.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
    low, high = bounds(objects)
    offset = ((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2])
    for obj in objects:
        for vertex in obj.data.vertices:
            vertex.co = tuple(value - axis_offset for value, axis_offset in zip(vertex.co, offset))
        obj.data.update()
    low, high = bounds(objects)
    require(low[2] == 0.0, f"Blender floor must be exactly zero, got {low[2]}")
    require(all(low[i] == -high[i] for i in (0, 1)), f"Uncentered Blender geometry: {low}, {high}")


def export_asset(path, build, staging):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build(staging)
    for image in bpy.data.images:
        if image.users and image.source == "FILE":
            require(image.packed_file is not None, f"{path.name}: unpacked image {image.name}")
    objects = scene_meshes()
    normalize_scene(objects)
    result = bpy.ops.export_scene.gltf(filepath=str(path), export_yup=True, export_format="GLB",
                                       export_image_format="AUTO", export_materials="EXPORT",
                                       export_cameras=False, export_lights=False)
    require("FINISHED" in result, f"{path.name}: export failed: {result}")


def read_glb(path):
    data = path.read_bytes()
    magic, version, length = struct.unpack_from("<4sII", data)
    require((magic, version, length) == (b"glTF", 2, len(data)), f"{path.name}: invalid GLB header")
    chunks = {}
    cursor = 12
    while cursor < length:
        chunk_length, kind = struct.unpack_from("<I4s", data, cursor)
        cursor += 8
        chunks[kind] = data[cursor:cursor + chunk_length]
        cursor += chunk_length
    require(cursor == length and b"JSON" in chunks and b"BIN\0" in chunks, f"{path.name}: invalid GLB chunks")
    return json.loads(chunks[b"JSON"]), chunks[b"BIN\0"]


def embedded_pngs(document, binary, path):
    embedded = set()
    referenced = {entry["source"] for entry in document.get("textures", []) if "source" in entry}
    require(len(referenced) == len(document.get("images", [])),
            f"{path.name}: unused or unsupported GLB texture image")
    for i in referenced:
        image = document["images"][i]
        require(image.get("mimeType") == "image/png" and "bufferView" in image and "uri" not in image,
                f"{path.name}: image {i} is not an embedded PNG")
        view = document["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        end = start + view["byteLength"]
        require(view["buffer"] == 0 and end <= len(binary) and binary[start:start + 8] == b"\x89PNG\r\n\x1a\n",
                f"{path.name}: invalid PNG payload {i}")
        require(binary[end - 8:end - 4] == b"IEND", f"{path.name}: truncated PNG payload {i}")
        embedded.add(i)
    return embedded


def validate_asset(path, target, heights):
    require(path.is_file() and path.stat().st_size > 0, f"{path.name}: missing or empty file")
    document, binary = read_glb(path)
    textures = embedded_pngs(document, binary, path)
    require(len(textures) >= 1, f"{path.name}: no embedded texture")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    result = bpy.ops.import_scene.gltf(filepath=str(path))
    require("FINISHED" in result, f"{path.name}: reimport failed: {result}")
    bpy.context.view_layer.update()
    objects = scene_meshes()
    mesh_count = len(objects)
    triangles = 0
    for obj in objects:
        obj.data.calc_loop_triangles()
        triangles += len(obj.data.loop_triangles)
    require(22 <= mesh_count <= 110, f"{path.name}: {mesh_count} meshes outside [22, 110]")
    require(3000 <= triangles <= 20000, f"{path.name}: {triangles} triangles outside [3000, 20000]")

    # Blender's glTF importer maps (x, y, z) in glTF back to (x, -z, y).
    low, high = bounds(objects)
    size = (high[0] - low[0], high[2] - low[2], high[1] - low[1])
    min_y = low[2]
    center_x = (low[0] + high[0]) / 2
    center_z = -(low[1] + high[1]) / 2
    require(abs(min_y) <= .003 and abs(center_x) <= .01 and abs(center_z) <= .01,
            f"{path.name}: invalid glTF origin {(min_y, center_x, center_z)}")
    require(all(.85 * nominal <= value <= 1.15 * nominal for value, nominal in zip(size, target)),
            f"{path.name}: W × H × D {tuple(round(v, 4) for v in size)} outside ±15% of {target}")
    for prefix, expected, count in heights:
        surfaces = [obj for obj in objects if obj.name.startswith(prefix)]
        require(len(surfaces) == count, f"{path.name}: expected {count} surfaces named {prefix}")
        for obj in surfaces:
            actual = bounds([obj])[1][2] - min_y
            require(abs(actual - expected) <= .0025,
                    f"{path.name}: {obj.name} height {actual:.4f} m, expected {expected:.4f} m")
    return path.name, size, mesh_count, triangles, len(textures), path.stat().st_size, (min_y, center_x, center_z)


def publish_report(rows):
    print("\nPhase 6 Wave 1 furniture QA (reimported GLBs, Y-up)")
    print(f"{'File':45} {'W x H x D (m)':29} {'Meshes':>6} {'Tris':>7} {'PNG':>4} {'KB':>9}"
          "  Origin (min Y, center X, center Z)")
    for name, size, meshes, triangles, textures, nbytes, origin in rows:
        dimensions = " x ".join(f"{value:.6f}" for value in size)
        deviations = ", ".join(f"{value:+.2e}" for value in origin)
        print(f"{name:45} {dimensions:29} {meshes:6} {triangles:7} {textures:4} "
              f"{nbytes / 1000:9.2f}  PASS ({deviations})")
    print(f"PASS: published and verified {len(rows)}/{len(ASSETS)} GLBs.", flush=True)


def main():
    require(OUT_DIR.is_dir(), f"Furniture output directory does not exist: {OUT_DIR}")
    with tempfile.TemporaryDirectory(prefix="ba-character-furniture-") as work:
        staging = Path(work)
        for name, _, build, _ in ASSETS:
            print(f"Generating {name}", flush=True)
            export_asset(staging / name, build, staging)
        rows = []
        errors = []
        for name, dimensions, _, heights in ASSETS:
            try:
                rows.append(validate_asset(staging / name, dimensions, heights))
            except RuntimeError as error:
                errors.append(str(error))
        require(not errors, "Furniture QA failed:\n" + "\n".join(errors))
        for name, _, _, _ in ASSETS:
            os.replace(staging / name, OUT_DIR / name)
        publish_report(rows)


if __name__ == "__main__":
    main()

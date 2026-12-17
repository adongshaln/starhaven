#!/usr/bin/env python3
"""Build resource-light original 3D crop models as Godot text scenes."""
from pathlib import Path
import math

ROOT = Path(__file__).resolve().parents[2] / "assets/library/settlement/crops"
PREFIX = "res://assets/library/settlement/crops/"
PALETTES = {
    "potato": (("#476747", "#86a459", "#c09862", "#9d7143"), 0.44),
    "blueberry": (("#476a45", "#82a66b", "#596cb0", "#36487d"), 0.54),
    "buckwheat": (("#6e7945", "#a78959", "#e8c4bb", "#a67e5a"), 0.69),
    "snow_melon": (("#548877", "#81a994", "#c2e3cf", "#87b6a7"), 0.35),
    "bok_choy": (("#3d7553", "#9acf7a", "#dbe9ba", "#b0ce96"), .35),
    "snap_pea": (("#4d7549", "#80a95c", "#a8cb6f", "#d0ddaa"), .62),
    "strawberry": (("#3e7654", "#73a660", "#d56066", "#bc454f"), .38),
    "cucumber": (("#426446", "#78965c", "#587e47", "#6d9b59"), .58),
    "sunflower": (("#52723f", "#78984d", "#edbf56", "#785032"), .79),
    "beet": (("#4a6557", "#799963", "#ab5574", "#854057"), .45),
    "table_grape": (("#436645", "#7c9759", "#a2729c", "#714d7e"), .60),
    "winter_leek": (("#528879", "#80a99b", "#e3ead1", "#aac3a5"), .67),
}


def res(color):
    parts = [int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return f"Color({parts[0]:.5f}, {parts[1]:.5f}, {parts[2]:.5f}, 1)"


def vec(a):
    return "Vector3(" + ", ".join(f"{v:.4f}" for v in a) + ")"


def materials(colors):
    return "\n".join(
        f'[sub_resource type="StandardMaterial3D" id="Color{i}"]\nalbedo_color = {res(c)}\nroughness = 0.88\n'
        for i, c in enumerate(colors)
    )


def rendering(root, colors, shapes):
    body = [f"[gd_scene load_steps={len(colors)+2} format=3]", "", materials(colors),
            '[sub_resource type="SphereMesh" id="Organic"]',
            "radial_segments = 10", "rings = 5", "",
            f'[node name="{root}" type="Node3D"]']
    for i, (at, size, rgb, tilt) in enumerate(shapes):
        body += ["", f'[node name="PlantPart{i:02d}" type="MeshInstance3D" parent="."]',
                 "position = " + vec(at), "rotation = " + vec(tilt), "scale = " + vec(size),
                 'mesh = SubResource("Organic")',
                 f'material_override = SubResource("Color{rgb}")']
    return "\n".join(body) + "\n"


def individual(key, stem, young=False):
    shapes = []
    shrink = 0.52 if young else 1
    for i in range(5):
        angle = 2 * math.pi * i / 5
        x, z = math.cos(angle), math.sin(angle)
        shapes.append(((x*.08, stem*.39*shrink, z*.08), (.06, stem*.82*shrink, .06), 0, (z*.20, 0, -x*.20)))
        shapes.append(((x*.19, stem*.7*shrink, z*.19), (.33*shrink, .085, .18*shrink), i % 2, (.19, -angle, -.18)))
    if young:
        return shapes
    for i in range(4 if key in ("snow_melon","sunflower") else 7):
        angle = (i + .15) * math.tau / (4 if key in ("snow_melon","sunflower") else 7)
        if key in ("potato","beet"):
            at = (.25*math.cos(angle), .135, .21*math.sin(angle))
            size = (.29, .22, .21)
        elif key in ("blueberry","strawberry","table_grape"):
            at = (.22*math.cos(angle), .32+.05*(i%3), .22*math.sin(angle))
            size = (.128, .122, .128)
        elif key == "buckwheat":
            at = (.16*math.cos(angle), .55+.05*(i%3), .16*math.sin(angle))
            size = (.132, .107, .113)
        elif key == "bok_choy":
            at = (.11*math.cos(angle), .18, .12*math.sin(angle))
            size = (.19, .24, .17)
        elif key in ("snap_pea","cucumber"):
            at = (.19*math.cos(angle), .42+.07*(i%3), .19*math.sin(angle))
            size = (.13, .31 if key=="cucumber" else .21, .115)
        elif key == "sunflower":
            at = (.18*math.cos(angle), .70+.03*i, .18*math.sin(angle))
            size = (.33, .075, .31)
            shapes.append(((at[0],at[1]+.05,at[2]),(.15,.048,.15),3,(0,0,0)))
        elif key == "winter_leek":
            at = (.15*math.cos(angle), .18, .15*math.sin(angle))
            size = (.10, .29, .10)
        else:
            at = (.23*math.cos(angle), .18, .22*math.sin(angle))
            size = (.36, .31, .34)
        shapes.append((at, size, 2 if i%3 else 3, (0, angle, .11)))
    return shapes


def composite(key, mode):
    source = ("shoot_" if mode == "young" else "sample_") + key
    boxed = mode == "parcel"
    text = [f"[gd_scene load_steps={4 if boxed else 2} format=3]", "",
            f'[ext_resource type="PackedScene" path="{PREFIX}{source}.tscn" id="Crop"]', ""]
    if boxed:
        text += [materials(("#b78e5a",)),
                 '[sub_resource type="BoxMesh" id="Crate"]', "size = Vector3(0.9, 0.16, 0.62)",
                 'material = SubResource("Color0")', ""]
    text += ['[node name="CropDisplay" type="Node3D"]']
    if boxed:
        text += ["", '[node name="WoodTray" type="MeshInstance3D" parent="."]',
                 'mesh = SubResource("Crate")', 'position = Vector3(0, 0.075, 0)']
    positions = [(-.22,.12,0),(.22,.12,0)] if boxed else [
        (-.86,0,-.53),(0,0,-.56),(.86,0,-.50),(-.86,0,.52),(0,0,.48),(.86,0,.53)]
    for i, at in enumerate(positions):
        factor = .62 if boxed else (0.91 + (i % 3) * .07)
        text += ["", f'[node name="Crop{i}" parent="." instance=ExtResource("Crop")]',
                 f"position = {vec(at)}", f"rotation = {vec((0, .73*i, 0))}",
                 f"scale = {vec((factor,)*3)}"]
    return "\n".join(text) + "\n"


if __name__ == "__main__":
    ROOT.mkdir(parents=True, exist_ok=True)
    for name, (palette, stem) in PALETTES.items():
        (ROOT / f"sample_{name}.tscn").write_text(rendering("Sample", palette, individual(name, stem)), encoding="utf8")
        (ROOT / f"shoot_{name}.tscn").write_text(rendering("Shoot", palette, individual(name, stem, True)), encoding="utf8")
        for filename, mode in ((name, "mature"), (name+"_young", "young"), ("parcel_"+name, "parcel")):
            (ROOT / (filename+".tscn")).write_text(composite(name, mode), encoding="utf8")

"""Build Group L Batch 2 (5 materials): ui_copper, ui_iron, ui_coal, ui_quartz, ui_bronze."""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import l_kit as K

OUT_DIR = os.path.dirname(HERE)


def _local_to_world_g(center_g, rot_g, local_g):
    """Transform a local Godot-space offset by rot_g around center_g."""
    rm = K.g2b_rot(rot_g).to_matrix()
    pb = rm @ K.g2b(*local_g)
    return (
        center_g[0] + pb.x,
        center_g[1] + pb.z,
        center_g[2] - pb.y,
    )


def build_ui_copper():
    K.clear_scene()
    # Cool-slate faceted host boulder (wide organic base + asymmetrical upper shoulder)
    K.add_faceted_rock(
        (0.36, 0.28, 0.31), (-0.03, 0.26, -0.02), "slate",
        seed=21, subdiv=2, jitter=0.22, bevel=0.012, bevel_seg=1,
        rot_g=(0.06, 0.18, -0.08),
    )
    K.add_faceted_rock(
        (0.24, 0.20, 0.22), (0.17, 0.19, 0.05), "slate_dark",
        seed=22, subdiv=2, jitter=0.20, bevel=0.010, bevel_seg=1,
        rot_g=(-0.05, -0.35, 0.10),
    )
    K.add_faceted_rock(
        (0.21, 0.22, 0.19), (-0.16, 0.37, 0.01), "slate_dark",
        seed=23, subdiv=2, jitter=0.18, bevel=0.010, bevel_seg=1,
        rot_g=(0.12, 0.42, 0.14),
    )

    # 6 bold metallic orange-red copper ore chunks & warm coral Pigment edge accents
    ore_specs = [
        ((-0.02, 0.46, 0.08), (0.145, 0.125, 0.135), (0.25, 0.20, -0.18), 101,
         (0.02, 0.03, 0.04), (0.095, 0.075, 0.085), "coral"),
        ((0.18, 0.29, 0.18), (0.135, 0.110, 0.125), (-0.18, -0.45, 0.22), 102,
         (0.02, 0.02, 0.04), (0.090, 0.070, 0.080), "copper_bright"),
        ((-0.23, 0.24, 0.16), (0.125, 0.115, 0.115), (0.12, 0.55, -0.25), 103,
         (-0.02, 0.02, 0.04), (0.085, 0.070, 0.075), "coral"),
        ((0.02, 0.17, 0.25), (0.120, 0.095, 0.110), (0.35, -0.10, 0.15), 104,
         (0.01, 0.02, 0.04), (0.085, 0.060, 0.072), "copper_bright"),
        ((0.23, 0.34, -0.07), (0.110, 0.120, 0.105), (-0.22, -0.75, -0.15), 105,
         (0.03, 0.03, 0.01), (0.075, 0.075, 0.070), "coral_deep"),
        ((-0.18, 0.42, -0.08), (0.105, 0.110, 0.100), (0.15, 0.85, 0.20), 106,
         (-0.02, 0.03, 0.01), (0.072, 0.072, 0.068), "copper_bright"),
    ]
    for pos, rad, rot, seed, a_off, a_rad, a_col in ore_specs:
        K.add_faceted_rock(
            rad, pos, "CopperOre",
            seed=seed, subdiv=2, jitter=0.22, bevel=0.009, bevel_seg=1, rot_g=rot,
        )
        # Organic faceted warm coral Pigment accent crest hugging each ore nugget
        ap = (pos[0] + a_off[0], pos[1] + a_off[1], pos[2] + a_off[2])
        K.add_faceted_rock(
            a_rad, ap, a_col,
            seed=seed + 50, subdiv=1, jitter=0.18, bevel=0.006, bevel_seg=1, rot_g=rot,
        )

    # Diagonal copper mineral vein cluster across front-left rock face
    for t, rad_v, col_v in (
        (-0.09, 0.055, "CopperOre"),
        (-0.02, 0.062, "coral"),
        (0.05, 0.054, "CopperOre"),
    ):
        K.add_faceted_rock(
            (rad_v * 1.2, rad_v * 0.85, rad_v), (-0.07 + t, 0.28 + t * 0.55, 0.23), col_v,
            seed=120 + int(t * 100), subdiv=1, jitter=0.16, bevel=0.006, bevel_seg=1,
            rot_g=(0.15, 0.10, 0.45),
        )

    K.finalize_ui_icon("ui_copper", OUT_DIR, target_span=0.92)


def build_ui_iron():
    K.clear_scene()
    # Darker blue-grey angular host rock mass (set slightly back/low so IronShine facets pop cleanly without z-fighting)
    K.add_faceted_rock(
        (0.36, 0.25, 0.27), (0.0, 0.22, -0.05), "deep_navy",
        seed=31, subdiv=2, jitter=0.22, bevel=0.009, bevel_seg=1,
        rot_g=(-0.04, -0.14, 0.06),
    )
    K.add_faceted_rock(
        (0.25, 0.20, 0.20), (-0.19, 0.19, -0.01), "slate_dark",
        seed=32, subdiv=2, jitter=0.18, bevel=0.009, bevel_seg=1,
        rot_g=(0.08, 0.28, -0.10),
    )
    K.add_faceted_rock(
        (0.23, 0.17, 0.21), (0.20, 0.16, -0.01), "steel_dark",
        seed=33, subdiv=2, jitter=0.18, bevel=0.008, bevel_seg=1,
        rot_g=(-0.06, -0.40, -0.05),
    )

    # Dramatic gleaming silver-grey cleaved iron ore crystal facets (IronShine)
    # Cleanly protruding past the dark host rock so there is zero jagged intersection
    cleave_specs = [
        # Main tall central-right cleaved ore crystal slab
        ((0.24, 0.30, 0.19), (0.05, 0.39, 0.05), (0.22, -0.34, -0.20), 0.020),
        # Bold front-left angular cleaved block (pulled forward cleanly in +Z)
        ((0.22, 0.21, 0.18), (-0.14, 0.26, 0.16), (0.26, 0.44, 0.22), 0.018),
        # Lower-front wedge facet
        ((0.21, 0.15, 0.17), (0.08, 0.15, 0.19), (0.36, -0.20, 0.12), 0.016),
        # Upper-left sharp cleaved peak
        ((0.18, 0.22, 0.16), (-0.12, 0.41, 0.01), (-0.14, 0.26, 0.32), 0.016),
        # Right flank metallic crystal cheek
        ((0.17, 0.20, 0.17), (0.22, 0.24, 0.05), (0.14, -0.62, -0.24), 0.016),
    ]
    for sz, pos, rot, bev in cleave_specs:
        K.add_box(sz, pos, "IronShine", rot_g=rot, bevel=bev, bevel_seg=2, smooth=False)

        # Bright steel/ivory highlight bevel strip seated cleanly along top-front edge of each cleaved facet
        w, h, d = sz
        edge_pos = _local_to_world_g(pos, rot, (0.0, h * 0.45, d * 0.36))
        K.add_box(
            (w * 0.72, 0.020, 0.026), edge_pos, "ivory",
            rot_g=rot, bevel=0.006, bevel_seg=1, smooth=False,
        )
        side_pos = _local_to_world_g(pos, rot, (-w * 0.44, 0.0, d * 0.36))
        K.add_box(
            (0.022, h * 0.68, 0.026), side_pos, "steel_blue",
            rot_g=rot, bevel=0.006, bevel_seg=1, smooth=False,
        )

    # Crown cleaved octahedral-like IronShine crystal spire
    K.add_crystal_prism(
        0.130, 0.105, 0.23, 0.11, (0.01, 0.42, 0.04), "IronShine",
        sides=4, rot_g=(0.20, 0.45, -0.16), bevel=0.010, smooth=False,
    )

    K.finalize_ui_icon("ui_iron", OUT_DIR, target_span=0.92)


def build_ui_coal():
    K.clear_scene()
    # Solid dark interior core lumps so the pyramidal cluster has zero see-through gaps
    K.add_faceted_rock(
        (0.25, 0.20, 0.23), (0.04, 0.22, 0.04), "coal_dark",
        seed=40, subdiv=1, jitter=0.10, bevel=0.008, bevel_seg=1, rot_g=(0.05, 0.20, 0.0),
    )
    # Pyramidal cluster of 8 chunky faceted glossy black coal lumps
    lumps = [
        # Bottom tier: 4 chunky base lumps
        ((0.20, 0.16, 0.19), (-0.19, 0.14, 0.10), "CoalGloss", 41, (0.08, 0.22, -0.15), "coal_edge"),
        ((0.21, 0.17, 0.18), (0.14, 0.15, 0.11), "coal_dark", 42, (-0.10, -0.35, 0.12), "slate_dark"),
        ((0.19, 0.16, 0.18), (0.02, 0.14, -0.17), "CoalGloss", 43, (0.15, 0.65, 0.05), "coal_edge"),
        ((0.16, 0.14, 0.16), (0.01, 0.13, 0.19), "CoalGloss", 44, (0.14, 0.35, -0.14), "coal_edge"),
        # Mid tier: 3 rising angled lumps
        ((0.18, 0.17, 0.17), (-0.10, 0.32, 0.04), "coal_dark", 45, (0.12, 0.45, -0.22), "slate_dark"),
        ((0.18, 0.18, 0.16), (0.12, 0.31, -0.02), "CoalGloss", 46, (-0.18, -0.50, 0.20), "coal_edge"),
        ((0.16, 0.15, 0.16), (0.04, 0.26, 0.12), "CoalGloss", 47, (0.18, -0.25, 0.16), "coal_edge"),
        # Hero apex coal lump crowning the pyramid
        ((0.17, 0.20, 0.16), (0.0, 0.50, 0.01), "CoalGloss", 48, (0.14, 0.32, -0.16), "coal_edge"),
    ]
    for rad, pos, mat_col, seed, rot, h_col in lumps:
        K.add_faceted_rock(
            rad, pos, mat_col,
            seed=seed, subdiv=2, jitter=0.26, bevel=0.010, bevel_seg=1, rot_g=rot,
        )
        # Sleek fractured edge highlight rock shard embedded along upper-front ridge (no boxy tabs)
        hp = (pos[0] - 0.01, pos[1] + rad[1] * 0.46, pos[2] + rad[2] * 0.38)
        K.add_faceted_rock(
            (rad[0] * 0.46, rad[1] * 0.22, rad[2] * 0.30), hp, h_col,
            seed=seed + 30, subdiv=1, jitter=0.14, bevel=0.005, bevel_seg=1,
            rot_g=(rot[0] + 0.25, rot[1], rot[2] - 0.10),
        )

    # Sharp anthracite spire crowning the top coal lump for crisp 48px silhouette
    K.add_crystal_prism(
        0.095, 0.075, 0.22, 0.10, (0.01, 0.52, 0.02), "CoalGloss",
        sides=5, rot_g=(0.18, 0.25, -0.18), bevel=0.008, smooth=False,
    )

    K.finalize_ui_icon("ui_coal", OUT_DIR, target_span=0.92)


def build_ui_quartz():
    K.clear_scene()
    # Lavender-slate rock matrix bed (Pigment)
    K.add_faceted_rock(
        (0.36, 0.16, 0.28), (0.0, 0.13, 0.0), "slate_dark",
        seed=51, subdiv=2, jitter=0.20, bevel=0.010, bevel_seg=1,
        rot_g=(0.04, 0.14, 0.0),
    )
    K.add_faceted_rock(
        (0.24, 0.14, 0.21), (-0.17, 0.12, 0.06), "slate",
        seed=52, subdiv=2, jitter=0.18, bevel=0.009, bevel_seg=1,
        rot_g=(0.08, -0.35, -0.06),
    )
    K.add_faceted_rock(
        (0.22, 0.13, 0.20), (0.18, 0.11, -0.04), "lavender_deep",
        seed=53, subdiv=2, jitter=0.18, bevel=0.009, bevel_seg=1,
        rot_g=(-0.05, 0.42, 0.08),
    )

    # 6 fanning hexagonal pointed quartz prisms (inner bright lavender-white Pigment core + QuartzCrystal outer shell)
    # Rotated ~0.45 rad in Y so crisp vertical hexagonal edge faces camera (+Z) for strong left/right facet shading
    crystal_specs = [
        ((0.00, 0.18, -0.02), 0.122, 0.110, 0.63, 0.20, (0.08, 0.42, 0.02), "lavender"),
        ((-0.14, 0.16, 0.03), 0.100, 0.090, 0.51, 0.16, (0.16, 0.55, 0.34), "ice_white"),
        ((0.14, 0.16, 0.02), 0.098, 0.088, 0.49, 0.15, (0.14, -0.45, -0.36), "lavender"),
        ((-0.24, 0.13, 0.10), 0.082, 0.074, 0.35, 0.12, (0.28, 0.62, 0.62), "ivory"),
        ((0.23, 0.13, 0.09), 0.080, 0.072, 0.34, 0.11, (0.25, -0.58, -0.60), "ice_white"),
        ((0.03, 0.14, 0.13), 0.086, 0.078, 0.36, 0.12, (0.42, 0.35, -0.12), "lavender"),
    ]
    for pos, rb, rs, h, th, rot, core_col in crystal_specs:
        # Inner bright lavender-white Pigment core
        in_pos = _local_to_world_g(pos, rot, (0.0, 0.035, 0.0))
        K.add_crystal_prism(
            rb * 0.56, rs * 0.54, h * 0.84, th * 0.82,
            in_pos, core_col, sides=6, rot_g=rot, bevel=0.003, smooth=False,
        )
        # Outer translucent QuartzCrystal hexagonal prism shell
        K.add_crystal_prism(
            rb, rs, h, th,
            pos, "QuartzCrystal", sides=6, rot_g=rot, bevel=0.005, smooth=False,
        )
        # Lavender-deep mineral collar cuff at base of prism
        K.add_cyl(
            rb * 1.16, rb * 0.96, 0.048, pos, "lavender_deep",
            seg=6, rot_g=rot, bevel_caps=0.005, smooth=False,
        )

    K.finalize_ui_icon("ui_quartz", OUT_DIR, target_span=0.92)


def _add_bronze_ingot(center_g, size_g, rot_g, stamp_offset_x=0.0):
    w, h, d = size_g
    taper = 0.74
    # Gleaming RoseBronze beveled shell
    K.add_ingot(size_g, center_g, "RoseBronze", taper=taper, rot_g=rot_g, bevel=0.020, bevel_seg=3, smooth=True)

    # Raised RoseBronze top rim rails flanking a deep rose Pigment recessed top channel
    rail_z = d * taper * 0.34
    for sz_sign in (1.0, -1.0):
        rail_pos = _local_to_world_g(center_g, rot_g, (0.0, h * 0.505, sz_sign * rail_z))
        K.add_box(
            (w * taper * 0.86, 0.024, d * 0.075), rail_pos, "RoseBronze",
            rot_g=rot_g, bevel=0.007, bevel_seg=2, smooth=True,
        )
    # Recessed deep rose Pigment top channel inset cleanly between the rails
    chan_pos = _local_to_world_g(center_g, rot_g, (0.0, h * 0.492, 0.0))
    K.add_box(
        (w * taper * 0.78, 0.020, d * taper * 0.46), chan_pos, "rose_deep",
        rot_g=rot_g, bevel=0.004, bevel_seg=1, smooth=True,
        shade_top=0.95, shade_bot=0.70,
    )

    # Deep rose Pigment side accent stripes seated flush along sloped front & back flanks
    slope_ang = math.atan2(d * 0.5 * (1.0 - taper), h)
    mid_z = d * 0.5 * (1.0 + taper) * 0.5
    for sz_sign in (1.0, -1.0):
        side_pos = _local_to_world_g(center_g, rot_g, (0.0, 0.0, sz_sign * mid_z))
        side_rot = (rot_g[0] + sz_sign * slope_ang, rot_g[1], rot_g[2])
        K.add_box(
            (w * 0.68, h * 0.24, 0.026), side_pos, "rose_deep",
            rot_g=side_rot, bevel=0.006, bevel_seg=1, smooth=True,
            shade_top=0.95, shade_bot=0.70,
        )

    # Warm peach-gold foundry highlight stamp nestled inside the top channel
    stamp_pos = _local_to_world_g(center_g, rot_g, (stamp_offset_x, h * 0.515, 0.0))
    K.add_cyl(
        d * 0.145, d * 0.125, 0.024, stamp_pos, "honey",
        seg=18, rot_g=rot_g, bevel_caps=0.006, smooth=True,
    )
    bar_pos = _local_to_world_g(center_g, rot_g, (stamp_offset_x, h * 0.538, 0.0))
    K.add_box(
        (d * 0.15, 0.016, d * 0.055), bar_pos, "cream",
        rot_g=rot_g, bevel=0.004, bevel_seg=1, smooth=True,
    )
    # Warm peach-gold foundry highlight strip along front top rail edge
    edge_pos = _local_to_world_g(center_g, rot_g, (0.0, h * 0.525, rail_z))
    K.add_box(
        (w * taper * 0.64, 0.012, 0.022), edge_pos, "bread_gold",
        rot_g=rot_g, bevel=0.004, bevel_seg=1, smooth=True,
    )


def build_ui_bronze():
    K.clear_scene()
    # Two stacked/angled trapezoidal rose-copper ingots in a clear crossed stack
    # Bottom ingot angled right-forward; top ingot angled left-forward & slightly tilted toward camera
    _add_bronze_ingot(
        center_g=(-0.03, 0.125, 0.04),
        size_g=(0.74, 0.21, 0.36),
        rot_g=(0.12, 0.55, 0.02),
        stamp_offset_x=-0.13,
    )
    _add_bronze_ingot(
        center_g=(0.03, 0.345, -0.02),
        size_g=(0.72, 0.21, 0.35),
        rot_g=(0.24, -0.48, -0.04),
        stamp_offset_x=0.0,
    )

    K.finalize_ui_icon("ui_bronze", OUT_DIR, target_span=0.92)


if __name__ == "__main__":
    build_ui_copper()
    build_ui_iron()
    build_ui_coal()
    build_ui_quartz()
    build_ui_bronze()
    print("[BATCH 2 COMPLETE]")

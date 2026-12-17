"""Shared dark-wood plinth and brass nameplate helper for Group G (8 public lessons).

Unified footprint:
  Width  = 0.640 m (88.9% of 0.72 m max)
  Depth  = 0.460 m (88.5% of 0.52 m max)
  Height = 0.068 m (<= 0.08 m cap)
  Top deck surface at Y = 0.068 m, bottom at Y = 0.000 m.
"""

import sys
sys.path.insert(0, "/Users/mac/Documents/all project/模拟/模型交付/common")
import valley_kit as vk

PLINTH_W = 0.640
PLINTH_D = 0.460
PLINTH_H = 0.068
TOP_Y = PLINTH_H

DARK_WALNUT = "4A2F21"
DARK_WALNUT_DECK = "5D3C2A"
DARK_WALNUT_TRIM = "3B2418"


def add_lesson_plinth():
    """Creates the shared dark-wood plinth with subtle corner feet, brass fillet, and front nameplate."""
    # Four low grounded feet at Y=0..0.012
    for sx in (-1, 1):
        for sz in (-1, 1):
            vk.add_box(
                (0.068, 0.014, 0.068),
                (sx * (PLINTH_W * 0.5 - 0.044), 0.007, sz * (PLINTH_D * 0.5 - 0.044)),
                DARK_WALNUT_TRIM,
                bevel=0.005,
                bevel_seg=1,
            )

    # Lower molded base skirt (Y=0.010..0.040)
    vk.add_box((PLINTH_W, 0.032, PLINTH_D), (0.0, 0.026, 0.0), DARK_WALNUT, bevel=0.008, bevel_seg=2)

    # Upper stepped tabletop deck (Y=0.040..0.068)
    vk.add_box((PLINTH_W - 0.026, 0.028, PLINTH_D - 0.026), (0.0, 0.054, 0.0), DARK_WALNUT_DECK, bevel=0.006, bevel_seg=2)

    # Thin brass inlay fillet along the step shoulder (Y=0.041..0.046)
    inlay_w = PLINTH_W - 0.014
    inlay_d = PLINTH_D - 0.014
    for sz in (-1, 1):
        vk.add_box((inlay_w, 0.006, 0.008), (0.0, 0.043, sz * (inlay_d * 0.5 - 0.004)), "StarBrass", bevel=0.002, bevel_seg=1)
    for sx in (-1, 1):
        vk.add_box((0.008, 0.006, inlay_d - 0.012), (sx * (inlay_w * 0.5 - 0.004), 0.043, 0.0), "StarBrass", bevel=0.002, bevel_seg=1)

    # Front beveled StarBrass nameplate (blank, zero text) with 2 tiny rivets
    vk.add_box((0.148, 0.026, 0.010), (0.0, 0.026, PLINTH_D * 0.5 + 0.002), "StarBrass", bevel=0.003, bevel_seg=1)
    for rx in (-0.058, 0.058):
        vk.add_cyl(0.0045, 0.0045, 0.006, (rx, 0.026, PLINTH_D * 0.5 + 0.007), "AgedCopper", seg=6, rot_g=(1.5708, 0.0, 0.0), bevel_caps=0.001)

    return TOP_Y

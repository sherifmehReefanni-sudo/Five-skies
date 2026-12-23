#!/usr/bin/env python3
"""Draw the Five Skies app icon: a gold crescent over five horizon lines, one per daily prayer.

Writes three 1024x1024 files into FiveSkies/Assets.xcassets/AppIcon.appiconset/ :
  AppIcon-1024.png         light and default, opaque
  AppIcon-1024-dark.png    dark appearance, clear background (iOS draws its own dark ground)
  AppIcon-1024-tinted.png  tinted appearance, grayscale on black

Usage (from the repo root):  python3 tools/make_app_icon.py
Requires cairocffi and Pillow.
"""

import io
import math
import os

import cairocffi as cairo
from PIL import Image

SIZE = 1024
OUT = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "FiveSkies", "Assets.xcassets", "AppIcon.appiconset",
)

GROUND = [(0.0, 0x0A0F1F), (0.16, 0x0C1129), (1.0, 0x16214E)]
GOLD = 0xE3C27A
LINE = 0xCBDAF4
# (left, right, center y, strength): the farthest horizon is the faintest.
LINES = [
    (302, 722, 583.5, 0.28),
    (261, 763, 645.0, 0.44),
    (220, 804, 706.5, 0.62),
    (184, 840, 768.0, 0.80),
    (154, 870, 829.5, 1.00),
]
LINE_HALF = 15.5
MOON = (502, 338, 143.5)
CUT = (545.5, 311.5, 118.5)


def rgb(value):
    return tuple(((value >> shift) & 0xFF) / 255 for shift in (16, 8, 0))


def draw(ground, moon, line):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, SIZE, SIZE)
    ctx = cairo.Context(surface)
    if ground:
        gradient = cairo.LinearGradient(0, 0, 0, SIZE)
        for stop, color in ground:
            gradient.add_color_stop_rgb(stop, *rgb(color))
        ctx.set_source(gradient)
        ctx.paint()

    # The crescent is the moon with the cut circle taken away, drawn in its own group so the
    # ground shows through the cut instead of a painted disc.
    ctx.push_group()
    ctx.set_source_rgb(*rgb(moon))
    ctx.arc(*MOON, 0, 2 * math.pi)
    ctx.fill()
    ctx.set_operator(cairo.OPERATOR_CLEAR)
    ctx.arc(*CUT, 0, 2 * math.pi)
    ctx.fill()
    ctx.pop_group_to_source()
    ctx.paint()

    for left, right, y, strength in LINES:
        ctx.set_source_rgba(*rgb(line), strength)
        ctx.new_sub_path()
        ctx.arc(right - LINE_HALF, y, LINE_HALF, -math.pi / 2, math.pi / 2)
        ctx.arc(left + LINE_HALF, y, LINE_HALF, math.pi / 2, 3 * math.pi / 2)
        ctx.close_path()
        ctx.fill()

    png = io.BytesIO()
    surface.write_to_png(png)
    png.seek(0)
    return Image.open(png)


def main():
    draw(GROUND, GOLD, LINE).convert("RGB").save(os.path.join(OUT, "AppIcon-1024.png"))
    draw(None, GOLD, LINE).convert("RGBA").save(os.path.join(OUT, "AppIcon-1024-dark.png"))
    draw([(0.0, 0x000000), (1.0, 0x000000)], 0xFFFFFF, 0xE0E0E0).convert("L").save(
        os.path.join(OUT, "AppIcon-1024-tinted.png")
    )
    for name in sorted(os.listdir(OUT)):
        if name.endswith(".png"):
            image = Image.open(os.path.join(OUT, name))
            assert image.size == (SIZE, SIZE), (name, image.size)
            print(name, image.mode, image.size)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Renders the app icons and launch images from assets/brand/alumunion-mark.svg.

Run from mobile/:  python3 tool/brand_assets.py   (needs Pillow)
"""
import json
import os
import re

from PIL import Image, ImageChops, ImageDraw

BLUE = (0x25, 0x63, 0xEB)
BOX = (80, 80, 1094)  # the SVG's viewBox: x, y, side

svg = open("assets/brand/alumunion-mark.svg").read()
d = re.search(r' d="([^"]*)"', svg).group(1)
subpaths = []
for part in d.split("M")[1:]:
    n = [float(v) for v in re.findall(r"-?\d+(?:\.\d+)?", part)]
    subpaths.append(list(zip(n[0::2], n[1::2])))


def mask(size, scale):
    """The mark as an alpha mask, `scale` of a `size` square, centred. Even-odd fill."""
    big = size * 4
    side = big * scale
    off = (big - side) / 2
    out = Image.new("1", (big, big), 0)
    for points in subpaths:
        layer = Image.new("1", (big, big), 0)
        ImageDraw.Draw(layer).polygon(
            [(off + (x - BOX[0]) / BOX[2] * side, off + (y - BOX[1]) / BOX[2] * side) for x, y in points],
            fill=1,
        )
        out = ImageChops.logical_xor(out, layer)
    return out.convert("L").resize((size, size), Image.LANCZOS)


def white_on_blue(size, scale):
    img = Image.new("RGB", (size, size), BLUE)
    img.paste((255, 255, 255), mask=mask(size, scale))
    return img


def white_on_clear(size, scale):
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    img.putalpha(mask(size, scale))
    return img


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


# iOS app icon: opaque, the system rounds the corners.
ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for entry in json.load(open(f"{ios}/Contents.json"))["images"]:
    if "filename" not in entry:
        continue
    px = round(float(entry["size"].split("x")[0]) * int(entry["scale"][0]))
    save(white_on_blue(px, 0.70), f"{ios}/{entry['filename']}")

# iOS launch image: the white mark, 112pt, on the storyboard's blue.
for k, suffix in [(1, ""), (2, "@2x"), (3, "@3x")]:
    save(white_on_clear(112 * k, 1.0), f"ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{suffix}.png")

res = "android/app/src/main/res"
for name, k in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
    save(white_on_blue(round(48 * k), 0.70), f"{res}/mipmap-{name}/ic_launcher.png")
    # Adaptive icon foreground: 108dp, with the mark inside the 66dp safe circle.
    save(white_on_clear(round(108 * k), 0.48), f"{res}/mipmap-{name}/ic_launcher_foreground.png")
    save(white_on_clear(round(112 * k), 1.0), f"{res}/drawable-{name}/launch_mark.png")

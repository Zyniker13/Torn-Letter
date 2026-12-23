#!/usr/bin/env python3
"""Draws the app icon and writes the color sets. Needs Pillow. Run it again after changing it."""
import json
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ASSETS = Path(__file__).resolve().parent.parent / "App/TornLetter/Assets.xcassets"
INFO = {"author": "xcode", "version": 1}
# Neutral grays around the chart, so the surroundings never tint a color.
COLORS = {
    "Surround": ("#DEDFE0", "#29292A"),
    "Panel": ("#F4F4F4", "#3A3A3B"),
    "Ink": ("#1D2124", "#F1F1F1"),
    "AccentColor": ("#8C2F26", "#EE9A8C"),
}


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + "\n")


def components(value):
    red, green, blue = (value[i : i + 2] for i in (1, 3, 5))
    return {
        "color-space": "srgb",
        "components": {"red": f"0x{red}", "green": f"0x{green}", "blue": f"0x{blue}", "alpha": "1.000"},
    }


def color_sets():
    for name, (light, dark) in COLORS.items():
        write(
            ASSETS / f"{name}.colorset/Contents.json",
            {
                "colors": [
                    {"idiom": "universal", "color": components(light)},
                    {
                        "idiom": "universal",
                        "appearances": [{"appearance": "luminosity", "value": "dark"}],
                        "color": components(dark),
                    },
                ],
                "info": INFO,
            },
        )


def icon():
    """A paint chart showing through the tear in a letter, held by a wax seal."""
    size = 2048
    chart = ["#75353D", "#AF755F", "#D86C85", "#0D7773", "#BB9949", "#FFE769", "#196165", "#0D62A8", "#83A1B3",
             "#8C688F", "#AA70CB", "#F7B0EC"]
    image = Image.new("RGB", (size, size), "#DEDFE0")
    draw = ImageDraw.Draw(image)
    for index, color in enumerate(chart):
        column, row = index % 3, index // 3
        left, top = 410 + column * 420, 40 + row * 500
        draw.rounded_rectangle((left, top, left + 388, top + 468), 40, fill=color)
    tear = random.Random(5)

    def edge(center, lean):
        return [(center + lean * (y - size / 2) / size + tear.uniform(-46, 46), y) for y in range(-40, size + 90, 86)]

    left = [(-40, -40)] + edge(800, -260) + [(-40, size + 40)]
    right = [(size + 40, -40)] + edge(1500, -260) + [(size + 40, size + 40)]
    for half in (left, right):
        shadow = Image.new("L", (size, size), 0)
        ImageDraw.Draw(shadow).polygon(half, fill=120)
        shadow = shadow.resize((512, 512)).filter(ImageFilter.GaussianBlur(9)).resize((size, size))
        image.paste("#1D2124", (0, 0), shadow)
        draw = ImageDraw.Draw(image)
        draw.polygon(half, fill="#FBF7EC")
    # Lines of handwriting, cut off by the tear.
    for row in range(5):
        y = 420 + row * 270
        shift = -260 * (y - size / 2) / size
        draw.line((150, y, 640 + shift, y), fill="#A9A493", width=30)
        draw.line((1680 + shift, y, 1900, y), fill="#A9A493", width=30)
    seal = (1290, 1230, 1870, 1810)
    draw.ellipse(seal, fill="#8C2F26")
    draw.ellipse((1350, 1290, 1810, 1750), outline="#B4574B", width=26)
    # A key, the first player's sign.
    draw.ellipse((1430, 1420, 1590, 1580), outline="#FBF7EC", width=44)
    draw.line((1580, 1500, 1745, 1500), fill="#FBF7EC", width=44)
    draw.line((1723, 1500, 1723, 1580), fill="#FBF7EC", width=44)
    draw.line((1650, 1500, 1650, 1562), fill="#FBF7EC", width=40)
    image = image.resize((1024, 1024), Image.LANCZOS)
    folder = ASSETS / "AppIcon.appiconset"
    folder.mkdir(parents=True, exist_ok=True)
    image.save(folder / "icon-1024.png")
    images = [{"idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "icon-1024.png"}]
    # The Mac draws no mask of its own, so its icon carries rounded corners and a margin.
    mask = Image.new("L", (1648, 1648), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 1647, 1647), 370, fill=255)
    mac = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    mac.paste(image.resize((824, 824), Image.LANCZOS), (100, 100), mask.resize((824, 824), Image.LANCZOS))
    for points in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            name = f"mac-{points}@{scale}x.png"
            mac.resize((points * scale, points * scale), Image.LANCZOS).save(folder / name)
            images.append(
                {"idiom": "mac", "size": f"{points}x{points}", "scale": f"{scale}x", "filename": name})
    write(folder / "Contents.json", {"images": images, "info": INFO})


write(ASSETS / "Contents.json", {"info": INFO})
color_sets()
icon()

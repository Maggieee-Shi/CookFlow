#!/usr/bin/env python3
"""Draws the app icon (an egg in a pan, sticker style) in light, dark and tinted
versions, using the theme's colors. Needs Pillow; only run when changing the icon."""
import json
import math
import pathlib

from PIL import Image, ImageDraw

ASSETS = pathlib.Path(__file__).resolve().parent.parent / "App/Assets.xcassets"
OUT = ASSETS / "AppIcon.appiconset"
SIZE, SCALE = 1024, 4


def token(name, mode="light"):
    for entry in json.loads((ASSETS / f"Tokens/{name}.colorset/Contents.json").read_text())["colors"]:
        if entry.get("appearances", [{}])[0].get("value", "light") == mode:
            c = entry["color"]["components"]
            return tuple(int(c[k], 16) for k in ("red", "green", "blue"))
    raise KeyError(name)


def draw(background, line, pan, inside, white, yolk, shine):
    image = Image.new("RGB", (SIZE * SCALE, SIZE * SCALE), background)
    d = ImageDraw.Draw(image)

    def circle(x, y, r, fill):
        d.ellipse([(v * SCALE) for v in (x - r, y - r, x + r, y + r)], fill=fill)

    def handle(x0, y0, x1, y1, r, fill):
        d.line([x0 * SCALE, y0 * SCALE, x1 * SCALE, y1 * SCALE], fill=fill, width=2 * r * SCALE)
        circle(x0, y0, r, fill)
        circle(x1, y1, r, fill)

    def egg(grow, fill):
        # A soft, uneven blob.
        points = []
        for i in range(720):
            a = math.radians(i / 2)
            r = 196 + 17 * math.sin(3 * a + 0.6) + 11 * math.cos(2 * a) + grow
            points.append(((440 + r * math.cos(a)) * SCALE, (560 + r * math.sin(a)) * SCALE))
        d.polygon(points, fill=fill)

    # Hard sticker shadow, outline, then the pan.
    for dy, extra, fills in ((30, 24, (line, line)), (0, 24, (line, line)), (0, 0, (pan, pan))):
        handle(650, 350, 838, 162, 46 + extra, fills[0])
        circle(440, 560, 310 + extra, fills[1])
    circle(440, 560, 256, inside)
    egg(18, line)
    egg(0, white)
    circle(452, 548, 98, line)
    circle(452, 548, 80, yolk)
    circle(424, 520, 19, shine)
    return image.resize((SIZE, SIZE), Image.LANCZOS)


outline, red, white = token("outline"), token("accentPrimary"), (255, 255, 255)
yolk = (255, 190, 61)
versions = {
    "light": draw(token("dish1Soft"), outline, red, token("accentSoft"), white, yolk, white),
    "dark": draw(token("bgSurface", "dark"), token("outline", "dark"), token("accentPrimary", "dark"),
                 token("accentSoft", "dark"), (255, 246, 236), yolk, white),
    "tinted": draw((0, 0, 0), (28, 28, 28), (150, 150, 150), (62, 62, 62), (245, 245, 245), (165, 165, 165), (245, 245, 245)).convert("L"),
}
images = []
for name, image in versions.items():
    image.save(OUT / f"AppIcon-{name}.png")
    entry = {"filename": f"AppIcon-{name}.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
    if name != "light":
        entry["appearances"] = [{"appearance": "luminosity", "value": name}]
    images.append(entry)
(OUT / "Contents.json").write_text(json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")

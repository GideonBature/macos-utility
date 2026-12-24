#!/usr/bin/env python3
"""Android Emulator — Emerald Glass app icon.

The 1024px master is drawn on a 2x canvas and downsampled with Lanczos. All
artwork is original: an emerald glass tile, a polished phone, and Android's
recognizable bugdroid in a luminous mint gradient.
"""
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Resources"
OUT.mkdir(exist_ok=True)
N = 1024
S = 2
M = N * S


def px(v):
    return round(v * S)


def box(*v):
    return tuple(px(x) for x in v)


def vgrad(size, top, bottom):
    y = np.linspace(0, 1, size, dtype=np.float32)[:, None, None]
    a = np.array(top, dtype=np.float32)[None, None, :]
    b = np.array(bottom, dtype=np.float32)[None, None, :]
    arr = a * (1 - y) + b * y
    arr = np.repeat(arr, size, axis=1)
    return Image.fromarray(np.uint8(np.clip(arr, 0, 255)), "RGB").convert("RGBA")


def diag_gradient(size, start, end, horizontal=0.35):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / (size - 1)
    t = np.clip(yy * (1 - horizontal) + xx * horizontal, 0, 1)[..., None]
    arr = np.array(start, dtype=np.float32) * (1 - t) + np.array(end, dtype=np.float32) * t
    return Image.fromarray(np.uint8(np.clip(arr, 0, 255)), "RGB").convert("RGBA")


def rounded_mask(size, rect, radius):
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle(box(*rect), radius=px(radius), fill=255)
    return m


def rounded_mask_local(size, rect, radius):
    """Mask at canvas resolution (without an extra S multiply)."""
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle(tuple(round(v * S) for v in rect), radius=round(radius * S), fill=255)
    return m


def add_shadow(canvas, mask, offset_y, blur, opacity, color=(0, 0, 0)):
    shifted = Image.new("L", mask.size, 0)
    shifted.paste(mask, (0, px(offset_y)))
    shifted = shifted.filter(ImageFilter.GaussianBlur(px(blur)))
    layer = Image.new("RGBA", mask.size, (*color, 0))
    layer.putalpha(shifted.point(lambda v: int(v * opacity / 255)))
    canvas.alpha_composite(layer)


def composite_gradient(canvas, gradient, mask):
    layer = gradient.copy()
    layer.putalpha(mask)
    canvas.alpha_composite(layer)


def soft_glow(canvas, mask, color, blur, opacity):
    glow = mask.filter(ImageFilter.GaussianBlur(px(blur)))
    layer = Image.new("RGBA", mask.size, (*color, 0))
    layer.putalpha(glow.point(lambda v: int(v * opacity / 255)))
    canvas.alpha_composite(layer)


# 1. Rounded-square tile and its soft external shadow.
outer = rounded_mask(M, (64, 64, 960, 960), 218)
canvas = Image.new("RGBA", (M, M), (0, 0, 0, 0))
add_shadow(canvas, outer, 22, 22, 94, (0, 28, 20))

# Rich diagonal emerald background with a top-left light source.
bg = diag_gradient(M, (89, 236, 163), (4, 86, 70), horizontal=0.38)
yy, xx = np.mgrid[0:M, 0:M].astype(np.float32) / M
glow = np.exp(-(((xx - 0.23) ** 2 + (yy - 0.12) ** 2) / 0.24**2))[..., None]
ba = np.asarray(bg.convert("RGB"), dtype=np.float32)
ba = ba + (255 - ba) * (glow * 0.19)
bg = Image.fromarray(np.uint8(np.clip(ba, 0, 255)), "RGB").convert("RGBA")
composite_gradient(canvas, bg, outer)
d = ImageDraw.Draw(canvas, "RGBA")
# Fine rim light (composited explicitly so Pillow does not overwrite pixels' alpha).
rim = Image.new("RGBA", (M, M), (0, 0, 0, 0))
ImageDraw.Draw(rim).rounded_rectangle(box(72, 72, 952, 952), radius=px(211), outline=(244, 255, 250, 255), width=px(4))
rim.putalpha(rim.getchannel("A").point(lambda v: int(v * 0.28)))
canvas.alpha_composite(rim)
d = ImageDraw.Draw(canvas, "RGBA")

# 2. A generous mint aura behind the device.
aura = rounded_mask(M, (274, 106, 754, 913), 126).filter(ImageFilter.GaussianBlur(px(54)))
aura_layer = Image.new("RGBA", (M, M), (204, 255, 227, 0))
aura_layer.putalpha(aura.point(lambda v: int(v * 0.26)))
canvas.alpha_composite(aura_layer)

# 3. Phone body: polished mint metal rim, obsidian-glass face and two side keys.
phone_shadow = rounded_mask(M, (300, 121, 724, 900), 110)
add_shadow(canvas, phone_shadow, 28, 25, 112, (0, 28, 22))
body_mask = rounded_mask(M, (300, 112, 724, 884), 108)
composite_gradient(canvas, vgrad(M, (232, 255, 244), (126, 222, 187)), body_mask)

# Two small hardware buttons on the left, one on the right.
d = ImageDraw.Draw(canvas, "RGBA")
d.rounded_rectangle(box(286, 296, 304, 362), radius=px(9), fill=(151, 243, 205, 255))
d.rounded_rectangle(box(286, 380, 304, 432), radius=px(9), fill=(133, 232, 192, 255))
d.rounded_rectangle(box(720, 329, 738, 453), radius=px(9), fill=(196, 255, 235, 255))

# Inner bezel.
d.rounded_rectangle(box(314, 126, 710, 870), radius=px(96), fill=(5, 25, 20, 255))
# Tiny edge highlight just inside the bezel.
d.rounded_rectangle(box(317, 129, 707, 867), radius=px(94), outline=(235, 255, 247, 28), width=px(2))

# 4. Immersive screen: deep forest glass with a centered emerald glow.
screen_mask = rounded_mask(M, (340, 205, 684, 782), 55)
screen = vgrad(M, (4, 36, 29), (1, 20, 18))
yy2, xx2 = np.mgrid[0:M, 0:M].astype(np.float32) / M
studio = np.exp(-(((xx2 - 0.50) ** 2) / 0.21**2 + ((yy2 - 0.49) ** 2) / 0.33**2))[..., None]
sa = np.asarray(screen.convert("RGB"), dtype=np.float32)
sa = sa + np.array((7, 134, 101), dtype=np.float32)[None, None, :] * (studio * 0.76)
screen = Image.fromarray(np.uint8(np.clip(sa, 0, 255)), "RGB").convert("RGBA")
composite_gradient(canvas, screen, screen_mask)
d = ImageDraw.Draw(canvas, "RGBA")
d.rounded_rectangle(box(340, 205, 684, 782), radius=px(55), outline=(183, 255, 225, 80), width=px(3))

# Earpiece, front lens and home indicator.
d.rounded_rectangle(box(476, 158, 548, 168), radius=px(5), fill=(60, 132, 108, 255))
d.ellipse(box(575, 158, 586, 169), fill=(20, 72, 58, 255))
d.rounded_rectangle(box(474, 813, 550, 822), radius=px(5), fill=(181, 250, 222, 220))

# 5. The bugdroid as a single luminous, gradient-filled silhouette.
robot = Image.new("L", (M, M), 0)
rd = ImageDraw.Draw(robot)
# Antennae.
rd.line([(px(467), px(333)), (px(438), px(267))], fill=255, width=px(16))
rd.line([(px(557), px(333)), (px(586), px(267))], fill=255, width=px(16))
rd.ellipse(box(423, 247, 452, 276), fill=255)
rd.ellipse(box(572, 247, 601, 276), fill=255)
# Dome head with a flat lower edge.
rd.pieslice(box(408, 299, 616, 514), 180, 360, fill=255)
rd.rectangle(box(408, 406, 616, 410), fill=255)
# Body.
rd.rounded_rectangle(box(416, 429, 608, 597), radius=px(35), fill=255)
# Arms.
rd.rounded_rectangle(box(365, 433, 407, 565), radius=px(21), fill=255)
rd.rounded_rectangle(box(617, 433, 659, 565), radius=px(21), fill=255)
# Legs.
rd.rounded_rectangle(box(448, 609, 492, 690), radius=px(22), fill=255)
rd.rounded_rectangle(box(532, 609, 576, 690), radius=px(22), fill=255)

# Cut the eyes out of the silhouette so the dark screen shows through.
rd.ellipse(box(463, 359, 493, 389), fill=0)
rd.ellipse(box(531, 359, 561, 389), fill=0)

# A soft green reflection behind the bot makes it read as lit glass.
soft_glow(canvas, robot, (85, 255, 170), 25, 65)
robot_rgba = Image.new("RGBA", (M, M), (0, 0, 0, 0))
rg = vgrad(M, (192, 255, 188), (46, 227, 139))
rg.putalpha(robot)
robot_rgba.alpha_composite(rg)
canvas.alpha_composite(robot_rgba)

# Downsample the supersampled artwork and write the standard macOS icon set.
final = canvas.resize((N, N), Image.Resampling.LANCZOS)
final.save(OUT / "AppIcon.png")

with tempfile.TemporaryDirectory(prefix="android-emulator-icon-") as temp_dir:
    iconset = Path(temp_dir) / "AppIcon.iconset"
    iconset.mkdir()
    for name, size in [
        ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
    ]:
        final.resize((size, size), Image.Resampling.LANCZOS).save(iconset / name)
    subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(OUT / "AppIcon.icns")], check=True)

print(OUT / "AppIcon.png")

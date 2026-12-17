#!/usr/bin/env python3
"""Regenerate Resources/AppIcon.png and Resources/AppIcon.icns.

Run with a Python that has Pillow and numpy installed:

    python3 scripts/make_icon.py
"""

import math
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Resources"
S = 1024
SUPERSAMPLE = 2
W = S * SUPERSAMPLE


def make_master() -> Image.Image:
    # Diagonal indigo-to-violet background with a soft glow behind the dial.
    yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
    t = xx / (W - 1) * 0.58 + yy / (W - 1) * 0.42
    c1 = np.array([20, 15, 68], np.float32)
    c2 = np.array([80, 54, 224], np.float32)
    background = c1[None, None, :] * (1 - t[..., None]) + c2[None, None, :] * t[..., None]

    glow_x, glow_y = 0.50 * W, 0.36 * W
    distance = np.sqrt((xx - glow_x) ** 2 + (yy - glow_y) ** 2) / (0.62 * W)
    background += (np.clip(1 - distance, 0, 1) ** 2)[..., None] * np.array([34, 32, 112], np.float32)
    image = Image.fromarray(np.clip(background, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).rounded_rectangle((128, 128, W - 128, W - 128), radius=448, fill=255)

    # Symmetric gauge ring, centered in the icon.
    cx = cy = W // 2
    radius = int(W * 0.285)
    stroke = int(W * 0.030)
    ring_box = (cx - radius, cy - radius, cx + radius, cy + radius)

    ring_mask = Image.new("L", (W, W), 0)
    ring_draw = ImageDraw.Draw(ring_mask)
    ring_draw.arc(ring_box, 150, 390, fill=255, width=stroke)
    for angle in (150, 390):
        theta = math.radians(angle)
        px = cx + radius * math.cos(theta)
        py = cy + radius * math.sin(theta)
        cap = stroke // 2
        ring_draw.ellipse((px - cap, py - cap, px + cap, py + cap), fill=255)

    # Smooth cyan-to-lavender angular gradient around the gauge.
    angle = (np.degrees(np.arctan2(yy - cy, xx - cx)) % 360).astype(np.float32)
    angle = np.where(angle < 150, angle + 360, angle)
    progress = np.clip((angle - 150) / 240, 0, 1)[..., None]
    color = np.array([105, 235, 255], np.float32) * (1 - progress) + np.array([158, 145, 255], np.float32) * progress
    ring = np.zeros((W, W, 4), np.uint8)
    ring[..., :3] = color.astype(np.uint8)
    ring[..., 3] = (np.asarray(ring_mask).astype(np.float32) * 0.92).astype(np.uint8)
    image.alpha_composite(Image.fromarray(ring, "RGBA"))

    # Nine evenly spaced ticks, balanced around the top center.
    draw = ImageDraw.Draw(image, "RGBA")
    for i in range(9):
        theta = math.radians(162 + 27 * i)
        inner = radius - int(W * 0.057)
        outer = radius - int(W * 0.036)
        draw.line(
            (
                cx + inner * math.cos(theta),
                cy + inner * math.sin(theta),
                cx + outer * math.cos(theta),
                cy + outer * math.sin(theta),
            ),
            fill=(255, 255, 255, 120),
            width=max(3, int(W * 0.006)),
        )

    # Up/down arrows from the rounded SF system face.
    font = ImageFont.truetype("/System/Library/Fonts/SFNSRounded.ttf", int(W * 0.292))
    for character, xx_pos in (("↓", int(W * 0.365)), ("↑", int(W * 0.635))):
        draw.text(
            (xx_pos, int(W * 0.5) + int(W * 0.015)),
            character,
            font=font,
            fill=(255, 255, 255, 255),
            anchor="mm",
        )

    # Subtle inner edge.
    edge = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(edge).rounded_rectangle(
        (128, 128, W - 128, W - 128),
        radius=448,
        outline=(255, 255, 255, 26),
        width=4,
    )
    image.alpha_composite(edge)

    # Soft drop shadow, then mask everything to the rounded-square icon shape.
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (128, 128, W - 128, W - 128), radius=448, fill=(0, 0, 0, 120)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(28))
    output = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    output.alpha_composite(shadow, (0, 22))
    output.paste(image, (0, 0), mask)
    return output.resize((S, S), Image.Resampling.LANCZOS)


def main() -> None:
    master = make_master()
    OUT.mkdir(parents=True, exist_ok=True)
    master.save(OUT / "AppIcon.png")

    sizes = {
        "icon_16x16.png": 16,
        "icon_16x16@2x.png": 32,
        "icon_32x32.png": 32,
        "icon_32x32@2x.png": 64,
        "icon_128x128.png": 128,
        "icon_128x128@2x.png": 256,
        "icon_256x256.png": 256,
        "icon_256x256@2x.png": 512,
        "icon_512x512.png": 512,
        "icon_512x512@2x.png": 1024,
    }
    with tempfile.TemporaryDirectory(prefix="NetworkSpeedIcon") as tmp:
        iconset = Path(tmp) / "AppIcon.iconset"
        iconset.mkdir()
        for name, size in sizes.items():
            master.resize((size, size), Image.Resampling.LANCZOS).save(iconset / name)
        iconutil = shutil.which("iconutil") or "/usr/bin/iconutil"
        subprocess.run(
            [iconutil, "-c", "icns", str(iconset), "-o", str(OUT / "AppIcon.icns")],
            check=True,
        )
    print(f"Wrote {OUT / 'AppIcon.png'} and {OUT / 'AppIcon.icns'}")


if __name__ == "__main__":
    main()

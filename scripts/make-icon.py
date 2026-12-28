#!/usr/bin/env python3
"""Generates Sydia's 1024x1024 app icon.

The mark is an open package box — a nod to Cydia's cardboard box — rendered in
Sydia's indigo → violet brand gradient with stev3ui's high-contrast, rounded
language. The same image is written to the AppIcon set and the Brand imageset.

Usage: python3 scripts/make-icon.py [output.png]
Requires Pillow (build-time only; the app itself has no Python dependency).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
SCALE = 2  # supersampling for crisp edges

# Brand palette (matches SydiaBrand in the app and the landing page).
INDIGO_TOP = (48, 40, 176)
INDIGO_MID = (82, 56, 220)
VIOLET_LOW = (142, 62, 224)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def gradient_background():
    # Small gradient upscaled for smooth, banding-free color.
    small = Image.new("RGB", (64, 64))
    pixels = small.load()
    for y in range(64):
        for x in range(64):
            t = (x * 0.55 + y * 0.85) / (64 * 1.4)
            t = max(0.0, min(1.0, t))
            low = lerp(INDIGO_TOP, INDIGO_MID, t * 2) if t < 0.5 else lerp(INDIGO_MID, VIOLET_LOW, (t - 0.5) * 2)
            pixels[x, y] = low
    return small.resize((SIZE, SIZE), Image.Resampling.BICUBIC).convert("RGBA")


def make_icon() -> Image.Image:
    base = gradient_background()

    # Soft glow accents.
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((590, -280, 1420, 540), fill=(255, 255, 255, 36))
    gd.ellipse((-340, 580, 440, 1360), fill=(110, 84, 255, 80))
    glow = glow.filter(ImageFilter.GaussianBlur(90))
    base = Image.alpha_composite(base, glow)

    s = SCALE
    layer = Image.new("RGBA", (SIZE * s, SIZE * s), (0, 0, 0, 0))

    def p(x, y):
        return (int(x * s), int(y * s))

    # Ground shadow under the box.
    shadow = Image.new("RGBA", (SIZE * s, SIZE * s), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.ellipse((int(190 * s), int(700 * s), int(834 * s), int(840 * s)), fill=(20, 12, 78, 120))
    shadow = shadow.filter(ImageFilter.GaussianBlur(20 * s))
    layer = Image.alpha_composite(layer, shadow)
    draw = ImageDraw.Draw(layer)

    def poly(points, fill):
        draw.polygon([p(x, y) for x, y in points], fill=fill)

    def line(points, fill, width):
        draw.line([p(x, y) for x, y in points], fill=fill, width=int(width * s), joint="curve")

    # Isometric rim corners.
    back = (512, 392)   # back corner of the opening
    left = (268, 504)   # left corner
    front = (512, 616)  # front corner
    right = (756, 504)  # right corner

    # Hinge lines of the four open flaps.
    back_left_up = (438, 248)
    back_left_out = (196, 352)
    back_right_up = (586, 248)
    back_right_out = (828, 352)

    front_left_down = (438, 760)
    front_left_out = (196, 656)
    front_right_down = (586, 760)
    front_right_out = (828, 656)

    # Back flaps (catch the light: near-white).
    poly([left, back, back_left_up, back_left_out], (240, 236, 255, 255))
    poly([back, right, back_right_out, back_right_up], (216, 210, 252, 255))

    # Box body: left face lighter, right face darker.
    bottom = (512, 812)
    left_low = (268, 700)
    right_low = (756, 700)
    poly([left, front, bottom, left_low], (198, 190, 252, 255))
    poly([front, right, right_low, bottom], (150, 140, 234, 255))

    # Opening: deep interior with the inner back walls visible.
    poly([back, right, front, left], (46, 34, 128, 255))
    # Inner back walls slightly lighter to read as depth.
    inner_back = (512, 512)
    poly([back, right, inner_back], (72, 54, 164, 255))
    poly([back, left, inner_back], (60, 46, 150, 255))

    # Front flaps fold outward over the body faces.
    poly([left, front, front_left_down, front_left_out], (226, 220, 255, 255))
    poly([front, right, front_right_out, front_right_down], (186, 178, 246, 255))

    # Tape: a translucent brand stripe running down the front folds.
    # (A soft highlight along the top edges keeps the folds readable.)
    line([back_left_out, back_left_up, back, back_right_up, back_right_out], (255, 255, 255, 120), 3)
    line([front_left_out, front_left_down, bottom, front_right_down, front_right_out], (255, 255, 255, 70), 3)
    line([left, front, right], (255, 255, 255, 150), 3.5)

    # Install arrow on the left body face, in the brand accent.
    a = [(398, 602), (446, 626), (446, 668), (478, 668), (426, 726), (374, 668), (406, 668), (406, 626)]
    poly(a, (74, 58, 206, 255))

    # Sparkle (AI / modern) at top right.
    def sparkle(cx, cy, r, color):
        points = [
            (cx, cy - r), (cx + r * 0.24, cy - r * 0.24), (cx + r, cy),
            (cx + r * 0.24, cy + r * 0.24), (cx, cy + r),
            (cx - r * 0.24, cy + r * 0.24), (cx - r, cy), (cx - r * 0.24, cy - r * 0.24),
        ]
        poly(points, color)

    sparkle(792, 214, 56, (255, 255, 255, 255))
    sparkle(864, 132, 26, (255, 236, 160, 255))
    sparkle(716, 140, 18, (255, 255, 255, 215))

    layer = layer.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    return Image.alpha_composite(base, layer).convert("RGB")


def main():
    script_dir = Path(__file__).resolve().parent
    assets = script_dir.parent / "Sydia/Resources/Assets.xcassets"
    app_icon = assets / "AppIcon.appiconset/AppIcon-1024.png"
    brand = assets / "Brand.imageset/Brand.png"
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else app_icon
    for destination in {out, app_icon, brand}:
        destination.parent.mkdir(parents=True, exist_ok=True)
        make_icon().save(destination, "PNG")
        print(f"wrote {destination}")


if __name__ == "__main__":
    main()

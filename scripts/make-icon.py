#!/usr/bin/env python3
"""Generates Sydia's 1024x1024 app icon.

Usage: python3 scripts/make-icon.py [output.png]
Requires Pillow (build-time only; the app itself has no Python dependency).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
SCALE = 2  # supersampling for crisp edges


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def gradient_background():
    # Small gradient upscaled for smooth, banding-free color.
    small = Image.new("RGB", (64, 64))
    top_left = (56, 48, 190)
    bottom_right = (118, 52, 196)
    mid = (70, 58, 214)
    pixels = small.load()
    for y in range(64):
        for x in range(64):
            t = (x + y) / 126.0
            low = lerp(top_left, mid, t * 2) if t < 0.5 else lerp(mid, bottom_right, (t - 0.5) * 2)
            pixels[x, y] = low
    return small.resize((SIZE, SIZE), Image.Resampling.BICUBIC).convert("RGBA")


def make_icon() -> Image.Image:
    base = gradient_background()

    # Soft glow accents.
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((560, -260, 1400, 560), fill=(255, 255, 255, 34))
    gd.ellipse((-320, 560, 460, 1340), fill=(120, 90, 255, 70))
    glow = glow.filter(ImageFilter.GaussianBlur(90))
    base = Image.alpha_composite(base, glow)

    s = SCALE
    layer = Image.new("RGBA", (SIZE * s, SIZE * s), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)

    def p(x, y):
        return (int(x * s), int(y * s))

    def poly(points, fill):
        draw.polygon([p(x, y) for x, y in points], fill=fill)

    # Shadow under the box.
    shadow = Image.new("RGBA", (SIZE * s, SIZE * s), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.ellipse((int(220 * s), int(660 * s), int(804 * s), int(800 * s)), fill=(20, 12, 70, 110))
    shadow = shadow.filter(ImageFilter.GaussianBlur(22 * s))
    layer = Image.alpha_composite(layer, shadow)
    draw = ImageDraw.Draw(layer)

    # Isometric cube.
    top = (512, 252)
    right = (764, 372)
    mid = (512, 492)
    left = (260, 372)
    bottom = (512, 762)
    left_low = (260, 642)
    right_low = (764, 642)

    poly([left, mid, bottom, left_low], (222, 222, 252, 255))      # left face
    poly([mid, right, right_low, bottom], (176, 172, 240, 255))    # right face
    poly([top, right, mid, left], (250, 250, 255, 255))            # top face

    # Tape strip across the top face and down the left face.
    tape_top = (512, 252)  # apex
    poly([(432, 330), (512, 292), (592, 330), (512, 368)], (108, 92, 230, 255))
    poly([(470, 371), (512, 392), (512, 700), (470, 679)], (108, 92, 230, 255))
    poly([(470, 371), (512, 392), (512, 470), (470, 449)], (138, 122, 245, 255))

    # Subtle edge highlights.
    draw.line([p(*left), p(*mid), p(*right)], fill=(255, 255, 255, 140), width=3 * s)
    draw.line([p(*left), p(*left_low), p(*bottom), p(*right_low), p(*right)], fill=(255, 255, 255, 46), width=3 * s)

    # Down-arrow "install" glyph on the left face.
    arrow = [(430, 500), (470, 520), (470, 584), (496, 584), (452, 636), (408, 584), (430, 584)]
    poly(arrow, (88, 72, 214, 255))

    # Sparkle (AI / modern) at top right.
    def sparkle(cx, cy, r, color):
        points = [
            (cx, cy - r), (cx + r * 0.24, cy - r * 0.24), (cx + r, cy),
            (cx + r * 0.24, cy + r * 0.24), (cx, cy + r),
            (cx - r * 0.24, cy + r * 0.24), (cx - r, cy), (cx - r * 0.24, cy - r * 0.24),
        ]
        poly(points, color)

    sparkle(772, 252, 62, (255, 255, 255, 255))
    sparkle(846, 168, 28, (255, 236, 160, 255))
    sparkle(700, 172, 20, (255, 255, 255, 210))

    layer = layer.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    return Image.alpha_composite(base, layer).convert("RGB")


def main():
    script_dir = Path(__file__).resolve().parent
    default_out = script_dir.parent / "Sydia/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else default_out
    out.parent.mkdir(parents=True, exist_ok=True)
    make_icon().save(out, "PNG")
    print(f"wrote {out}")


if __name__ == "__main__":
    main()

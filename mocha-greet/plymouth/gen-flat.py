#!/usr/bin/env python3
"""Render the catppuccin-mocha-flat Plymouth assets (needs Pillow + ImageMagick).

  gen-flat.py

Looks: the rEFInd background (Catppuccin overview stripes, 1920x1080), the
lavender Arch logo, and a flat password field: solid Mocha base, radius 4,
2px Mocha text ("white") underline, lock glyph left, lavender arrow right,
11px dots, and a solid lavender arc spinner. The prompt is drawn as hint text
below the field by the script. Fixed lavender accent (like rEFInd), not the
live accent: Plymouth lives in the initramfs and would go stale.
"""
import os
import subprocess
import sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "catppuccin-mocha-flat")
SS = 4
NERD = "/usr/share/fonts/TTF/SymbolsNerdFont-Regular.ttf"

BASE = "1e1e2e"
SURFACE0 = "313244"  # field fill: the background centre is base
LAVENDER = "b4befe"
TEXT = "cdd6f4"
SUBTEXT1 = "bac2de"


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def field(path, underline, w=300, h=40, radius=4, line=2):
    big = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([0, 0, w * SS - 1, h * SS - 1], radius * SS, fill=rgb(SURFACE0) + (255,))
    d.rounded_rectangle([0, (h - line) * SS, w * SS - 1, h * SS - 1], 1 * SS, fill=rgb(underline) + (255,))
    big.resize((w, h), Image.LANCZOS).save(path, optimize=True)


def glyph(path, char, px, color):
    f = ImageFont.truetype(NERD, px * SS)
    l, t, r, b = f.getbbox(char)
    size = max(r - l, b - t) + 2 * SS
    size += (-size) % SS
    big = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(big).text(((size - (r - l)) / 2 - l, (size - (b - t)) / 2 - t), char,
                             font=f, fill=rgb(color) + (255,))
    big.resize((size // SS, size // SS), Image.LANCZOS).save(path, optimize=True)


def arc(path, start, end, d=28, width=3, color=LAVENDER):
    """Solid ring segment from `start` to `end` degrees (0 = 12 o'clock,
    clockwise) with rounded caps, antialiased by supersampling."""
    import math
    D, Wd = d * SS, width * SS
    big = Image.new("RGBA", (D, D), (0, 0, 0, 0))
    g = ImageDraw.Draw(big)
    # PIL strokes an arc inward from its box, so the stroke's centerline sits
    # Wd/2 inside the full box: the round caps go on that same circle.
    box = [0, 0, D - 1, D - 1]
    g.arc(box, start - 90, end - 90, fill=rgb(color) + (255,), width=Wd)
    r = (D - Wd) / 2 - 0.5
    for a in (start - 90, end - 90):  # round caps
        cx = (D - 1) / 2 + r * math.cos(math.radians(a))
        cy = (D - 1) / 2 + r * math.sin(math.radians(a))
        g.ellipse([cx - Wd / 2, cy - Wd / 2, cx + Wd / 2, cy + Wd / 2], fill=rgb(color) + (255,))
    big.resize((d, d), Image.LANCZOS).save(path, optimize=True)


def spinner_frames(n=70):
    """Windows 11-style progress ring, one full period baked into n frames
    (played at Plymouth's 50 Hz refresh: 70 frames = 1.4 s). The head runs
    ahead (30 -> 270 degree arc) in the first half, the tail catches up in
    the second, and the whole ring turns 120 degrees, so the last frame
    hands off seamlessly to the first."""
    def ease(x):
        x = min(1.0, max(0.0, x))
        return x * x * (3 - 2 * x)
    for k in range(n):
        t = k / n
        base = 120 * t
        head = base + 30 + 240 * ease(2 * t)
        tail = base + 240 * ease(2 * t - 1)
        arc(os.path.join(OUT, f"spinner-{k:02d}.png"), tail, head)


def dot(path, d=11, color=TEXT):
    big = Image.new("RGBA", (d * SS, d * SS), (0, 0, 0, 0))
    ImageDraw.Draw(big).ellipse([0, 0, d * SS - 1, d * SS - 1], fill=rgb(color) + (255,))
    big.resize((d, d), Image.LANCZOS).save(path, optimize=True)


def main():
    os.makedirs(OUT, exist_ok=True)

    # Background: same generator as the rEFInd theme.
    sys.path.insert(0, os.path.expanduser("~/.config/refind"))
    import importlib.util
    spec = importlib.util.spec_from_file_location("refind_assets", os.path.expanduser("~/.config/refind/gen-assets.py"))
    ra = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ra)
    ra.background(os.path.join(OUT, "background.png"))

    subprocess.run(["magick", "-background", "none", "-density", "300",
                    os.path.join(HERE, "arch-lavender.svg"), "-resize", "160x160",
                    os.path.join(OUT, "logo.png")], check=True, stderr=subprocess.DEVNULL)
    field(os.path.join(OUT, "field.png"), TEXT)
    glyph(os.path.join(OUT, "lock.png"), "", 15, SUBTEXT1)
    glyph(os.path.join(OUT, "arrow.png"), "", 15, LAVENDER)
    # Spinner frames (SPINNER_FRAMES in the .script must match).
    for old in os.listdir(OUT):
        if old.startswith("spinner"):
            os.remove(os.path.join(OUT, old))
    spinner_frames(70)
    dot(os.path.join(OUT, "dot.png"))
    print("assets written to", OUT)


if __name__ == "__main__":
    main()

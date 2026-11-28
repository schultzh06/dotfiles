#!/usr/bin/env python3
"""Generate rEFInd theme assets into ./theme (run from anywhere; needs Pillow).

  - background.png: diagonal bands in muted Mocha tones like the quickshell-flat
    panel: surface0 | wide base centre | crust, 1920x1080 (DP-1).
  - selection_{big,small}.png: the theme's selection underline in lavender.
  - icons/os_firmware.png: big "firmware setup" icon for the third entry.
Icons copied from catppuccin/refind (MIT) live in theme/icons already.
"""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
THEME = os.path.join(HERE, "theme")
W, H = 1920, 1080
SS = 4  # supersampling for smooth diagonal edges

MOCHA = {
    "rosewater": "f5e0dc", "flamingo": "f2cdcd", "pink": "f5c2e7", "mauve": "cba6f7",
    "red": "f38ba8", "maroon": "eba0ac", "peach": "fab387", "yellow": "f9e2af",
    "green": "a6e3a1", "teal": "94e2d5", "sky": "89dceb", "sapphire": "74c7ec",
    "blue": "89b4fa", "lavender": "b4befe",
}
TEXT = "#cdd6f4"


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def background(path, w=W, h=H):
    """Three bands like the quickshell-flat panel (modules/PanelStripes.qml):
    mirrored outer blocks (surface0 | crust) around a wide Mocha-base centre.
    The block edges sit at SIDE of the width at mid-height and lean outward
    towards the bottom at the catppuccin/refind overview's slope (200px over
    603px), so the centre is a trapezoid, wider at the bottom."""
    left, centre, right = "313244", "1e1e2e", "11111b"  # Mocha surface0, base, crust
    SIDE = 0.25
    sw, sh = w * SS, h * SS
    img = Image.new("RGB", (sw, sh), rgb(centre))
    d = ImageDraw.Draw(img)
    lean = sh * 200 / 603 / 2  # half the horizontal drift, top vs bottom
    x = sw * SIDE
    d.polygon([(0, 0), (x + lean, 0), (x - lean, sh), (0, sh)], fill=rgb(left))
    d.polygon([(sw, 0), (sw - x - lean, 0), (sw - x + lean, sh), (sw, sh)], fill=rgb(right))
    img = img.resize((w, h), Image.LANCZOS)
    # rEFInd colors its text menus (e.g. the Arch submenu) from the banner's
    # top-left pixel; pin that one pixel to Mocha base so the box stays the
    # same whatever the left block is.
    img.putpixel((0, 0), rgb("1e1e2e"))
    img.save(path, optimize=True)


def selections(src_big, src_small, color=MOCHA["lavender"]):
    for src, fn in ((src_big, "selection_big.png"), (src_small, "selection_small.png")):
        im = Image.open(src).convert("RGBA")
        solid = Image.new("RGBA", im.size, rgb(color) + (255,))
        solid.putalpha(im.getchannel("A"))
        solid.save(os.path.join(THEME, fn), optimize=True)


def glyph_icon(path, char, size=256, px=150, color=TEXT,
               font="/usr/share/fonts/TTF/SymbolsNerdFont-Regular.ttf"):
    f = ImageFont.truetype(font, px * SS)
    big = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    l, t, r, b = d.textbbox((0, 0), char, font=f)
    d.text(((size * SS - (r - l)) / 2 - l, (size * SS - (b - t)) / 2 - t), char,
           font=f, fill=rgb(color) + (255,))
    big.resize((size, size), Image.LANCZOS).save(path, optimize=True)


if __name__ == "__main__":
    import sys
    os.makedirs(os.path.join(THEME, "icons"), exist_ok=True)
    background(os.path.join(THEME, "background.png"))
    # base selection images: the upstream mocha ones (any color, only alpha is used)
    src = sys.argv[1] if len(sys.argv) > 1 else THEME
    selections(os.path.join(src, "selection_big.png"), os.path.join(src, "selection_small.png"))
    glyph_icon(os.path.join(THEME, "icons", "os_firmware.png"), "\U000F061A")  # nf-md-chip
    print("assets written to", THEME)

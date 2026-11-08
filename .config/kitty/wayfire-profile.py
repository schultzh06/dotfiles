# Per-session kitty tweaks, pulled in by `geninclude` in kitty.conf: prints
# extra settings only inside Wayfire with the flat profile active
# (~/.config/wayfire/profiles/current) or inside niri; nothing in Hyprland. Transparency (background_opacity in kitty.conf) is left alone.
import os

desktop = os.environ.get("XDG_CURRENT_DESKTOP", "")
try:
    with open(os.path.expanduser("~/.config/wayfire/profiles/current")) as f:
        profile = f.read().strip()
except OSError:
    profile = ""

if ("Wayfire" in desktop and profile == "flat") or "niri" in desktop:
    print("window_padding_width 10 12")

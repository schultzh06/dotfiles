#!/usr/bin/env python3
"""Render icon-theme icons to PNG files for the patched expo plugin.

usage: icon-png.py <cache dir> <theme> <icon name>...

The expo labels (Wayfire's expo, see ExpoLabels.qml) are drawn with cairo,
which loads PNG only, while Papirus icons are SVG. Each name is looked up in
<theme> (falling back through its inherited themes, like Qt does), rendered at
96px and saved as <cache dir>/<name>.png unless that file already exists.
An absolute path (Icon=/path in a .desktop file) is loaded directly.
Prints one JSON object: {name: png path, or "" if not found}.
"""
import json
import os
import re
import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gtk  # noqa: E402

SIZE = 96


def main():
    cache, theme_name, names = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(cache, exist_ok=True)
    theme = Gtk.IconTheme.new()
    theme.set_custom_theme(theme_name)
    result = {}
    for name in names:
        out = os.path.join(cache, re.sub(r"[^A-Za-z0-9._-]", "_", name) + ".png")
        if os.path.exists(out):
            result[name] = out
            continue
        try:
            if name.startswith("/"):
                pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_size(name, SIZE, SIZE)
            else:
                pixbuf = theme.load_icon(name, SIZE, Gtk.IconLookupFlags.FORCE_SIZE)
            pixbuf.savev(out, "png", [], [])
            result[name] = out
        except Exception:  # missing icon, unreadable file
            result[name] = ""
    print(json.dumps(result), flush=True)


if __name__ == "__main__":
    main()

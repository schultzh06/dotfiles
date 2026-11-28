#!/bin/sh
# Pixel-accurate preview: run from a text console (Ctrl+Alt+F3, log in) so it gets
# the same compositor, resolution, scale and cursor as greetd at boot.
# Demo mode: password "pass" exits; Ctrl+Alt+F<n> switches back to your session.
cd "$(dirname "$0")" || exit 1
exec env XCURSOR_PATH="$PWD/data/cursors:/usr/share/icons" \
    XCURSOR_THEME=Bibata-Modern-Ice XCURSOR_SIZE=24 \
    cage -s -m last -- env GDK_SCALE=2 python3 ./greeter.py --demo --data ./data

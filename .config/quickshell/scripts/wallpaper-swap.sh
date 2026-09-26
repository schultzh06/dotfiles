#!/usr/bin/env bash
# Manually swaps between the wallpapers in ~/Pictures/wallpapers/, pointing
# hyprpaper at the new one, writing accent-state.json, and telling the
# running shell to re-read it (see Theme.qml's accentStateFile).
#
# Each wallpaper's filename is wallpaper_<accent>.<ext>, where <accent> must
# be a key in Theme.qml's accentPalette (rosewater, lavender, blue, teal,
# green, yellow, peach, red, mauve). No timer/rotation yet -- run this by
# hand whenever you want to swap; a systemd timer can call it later.
set -euo pipefail

WALLPAPER_DIR="$HOME/Pictures/wallpapers"
STATE_FILE="$HOME/.config/quickshell/accent-state.json"

mapfile -t wallpapers < <(find "$WALLPAPER_DIR" -maxdepth 1 -type f -name 'wallpaper_*' | sort)
if [ "${#wallpapers[@]}" -eq 0 ]; then
    echo "no wallpaper_* files found in $WALLPAPER_DIR" >&2
    exit 1
fi

current=$(hyprctl hyprpaper listactive | awk -F': ' '{print $2; exit}')

next=""
for wp in "${wallpapers[@]}"; do
    if [ "$wp" != "$current" ]; then
        next="$wp"
        break
    fi
done
[ -z "$next" ] && next="${wallpapers[0]}"

hyprctl hyprpaper wallpaper ",$next" >/dev/null

accent=$(basename "$next")
accent=${accent#wallpaper_}
accent=${accent%.*}

printf '{"accent": "%s"}\n' "$accent" > "$STATE_FILE"

# accent-state.json's watchChanges doesn't reliably auto-fire on this
# system, so nudge Theme's FileView to re-read it directly. Fine if
# quickshell isn't running (e.g. testing the wallpaper swap alone).
quickshell ipc call theme reloadAccent >/dev/null 2>&1 || true

echo "swapped to $next (accent: $accent)"

#!/bin/sh
# Flat profile's fallback launcher: quickshell-flat/scripts/launcher.sh runs
# it when the shell (and its launcher grid) is down.
pkill -x wofi && exit 0
exec wofi --conf "$HOME/.config/wofi/flat.conf" --style "$HOME/.config/wofi/flat.css"

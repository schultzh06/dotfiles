#!/bin/sh
# Toggle the flat profile's launcher (panel Arch tile, Super+R).
pkill -x wofi && exit 0
exec wofi --conf "$HOME/.config/wofi/flat.conf" --style "$HOME/.config/wofi/flat.css"

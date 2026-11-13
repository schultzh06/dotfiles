#!/bin/sh
# Lock the screen with hyprlock. The input field, clock and power buttons go on the
# first connected output below (hyprlock.conf reads $lockmon from the cache file);
# every other screen only gets the blurred background.
pidof -q hyprlock && exit 0
mon=HDMI-A-1
for o in HDMI-A-1 DP-1; do
    if grep -qsx connected /sys/class/drm/card*-"$o"/status; then mon=$o; break; fi
done
mkdir -p "$HOME/.cache"
printf '$lockmon = %s\n' "$mon" > "$HOME/.cache/hyprlock-monitor.conf"
exec hyprlock "$@"

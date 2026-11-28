#!/bin/sh
# Supervisor for quickshell-flat: the flat profile's [autostart] shell.
# Restarts `qs` whenever it exits (crash, OOM, a stray pkill), so a dead
# shell never leaves Wayfire's "lock client crashed" screen up for good:
# LockState.qml keeps $XDG_RUNTIME_DIR/quickshell-flat/locked while locked
# and a fresh instance that finds it locks again straight away.
#
# wf-profile restart-shell kills this script first, then qs, then starts a
# new one. Stops by itself once the Wayland socket is gone (Wayfire exited).
rt="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
fast=0
while :; do
    [ -n "${WAYLAND_DISPLAY:-}" ] && [ -S "$rt/$WAYLAND_DISPLAY" ] || exit 0
    start=$(date +%s)
    # The shell is the notification daemon. While it was down, D-Bus may
    # have activated mako (fr.emersion.mako.service) for a notification;
    # it would keep org.freedesktop.Notifications from the new instance.
    pkill -x mako
    qs -p "$HOME/.config/quickshell-flat"
    [ -S "$rt/${WAYLAND_DISPLAY:-none}" ] || exit 0
    # Crash loop guard: after 5 deaths within 10s of starting each, slow
    # down -- unless locked, where getting a lock surface back matters most.
    if [ $(( $(date +%s) - start )) -lt 10 ]; then fast=$((fast + 1)); else fast=0; fi
    if [ "$fast" -ge 5 ] && [ ! -e "$rt/quickshell-flat/locked" ]; then
        sleep 30
    else
        sleep 1
    fi
done

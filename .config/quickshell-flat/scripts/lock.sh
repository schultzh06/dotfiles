#!/bin/sh
# Lock the Wayfire session with quickshell-flat's lock screen (LockScreen.qml).
# hypridle-wayfire.conf's lock_cmd, so `loginctl lock-session` (idle, before
# sleep, the sidebar/wlogout Lock buttons) ends up here. If the shell isn't
# running (or its IPC fails), fall back to hyprlock so the session still locks.
qs -p "$HOME/.config/quickshell-flat" ipc call lock lock >/dev/null 2>&1 && exit 0
exec "$HOME/.config/hypr/scripts/lock.sh"

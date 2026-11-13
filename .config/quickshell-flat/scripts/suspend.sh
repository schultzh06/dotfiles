#!/bin/sh
# Lock, wait until the lock screen fully covers the desktop, then suspend.
#
# A bare `systemctl suspend` sleeps ~1ms after the request: hypridle's
# before_sleep_cmd locks, but hypridle drops its sleep inhibitor as soon as
# it has spawned the command, so the last frame before sleep was the unlocked
# desktop and it flashed for a moment on wake. (hypridle's inhibit_sleep = 3
# would wait for the lock but needs hyprland-lock-notify-v1; Wayfire lacks it.)
#
# Used by Super+Shift+S (wayfire.ini command_suspend), the sidebar/lock-screen
# Sleep buttons, the idle pill's "Suspend now" and idle-wayfire.sh.
qs_ipc() { qs -p "$HOME/.config/quickshell-flat" ipc call lock "$@" 2>/dev/null; }

loginctl lock-session

if qs_ipc isLocked >/dev/null; then
    # quickshell-flat lock: wait for the fade-in to finish (LockState.covering),
    # capped at 2s so a stuck shell can't block suspending.
    i=0
    while [ "$(qs_ipc isCovering)" != "true" ] && [ $i -lt 40 ]; do
        sleep 0.05
        i=$((i + 1))
    done
    # Let the opaque frame reach the screens.
    sleep 0.1
else
    # Shell down: lock.sh fell back to hyprlock, which gives no such signal.
    sleep 1
fi

exec systemctl suspend

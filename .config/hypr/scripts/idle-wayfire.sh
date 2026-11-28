#!/usr/bin/env bash
# Wayfire copy of idle.sh -- identical except screen off/on uses wlopm
# (wlr-output-power-management) instead of Hyprland's hyprctl dispatch.
#
# Helper for hypridle.conf's listeners. hypridle timeouts are fixed, so the
# AC-vs-battery split works by registering listeners at both schedules'
# times and having each step check the power source here:
#
#   idle.sh <step> <ac|bat|any>   run <step> only if on that power source
#   idle.sh resume                undo whatever steps actually ran
#
# Steps: dim, warn, lock, screenoff, suspend. Each one records what it did
# under $XDG_RUNTIME_DIR/hypr-idle so `resume` never restores a stale
# brightness from a dim that was skipped (brightnessctl -r would otherwise
# happily restore whatever was saved last time).
#
# Also honors the quickshell bar's "No suspend" idle mode, which is just
# the flag file $XDG_RUNTIME_DIR/hypr-idle/nosuspend (see IdleState.qml).
# The bar's "Keep awake" mode mostly works through a Wayland idle
# inhibitor, but its flag file $XDG_RUNTIME_DIR/hypr-idle/awake makes every
# step here a no-op too (see keep_awake below).
set -u

state="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr-idle"
mkdir -p "$state"

kbd=platform::kbd_backlight
dim_percent=10

on_ac() {
    local f
    # No battery at all (desktop) counts as AC.
    compgen -G '/sys/class/power_supply/BAT*' >/dev/null || return 0
    for f in /sys/class/power_supply/AC*/online; do
        [ -r "$f" ] && [ "$(cat "$f")" = 1 ] && return 0
    done
    return 1
}

wanted() {
    case "$1" in
        ac)  on_ac ;;
        bat) ! on_ac ;;
        *)   true ;;
    esac
}

# "Keep awake": the bar's idle inhibitor stops hypridle normally, but it
# only counts while the panel is visible (not under the lock screen, not
# while outputs are torn down around suspend), so the flag file is checked
# here as well. It holds the expiry in epoch seconds, 0 = indefinitely.
keep_awake() {
    local until
    [ -e "$state/awake" ] || return 1
    until=$(cat "$state/awake" 2>/dev/null)
    [ "${until:-0}" -eq 0 ] 2>/dev/null && return 0
    [ "$until" -gt "$(date +%s)" ] 2>/dev/null
}

step="${1:-}"
if [ "$step" != resume ]; then
    wanted "${2:-any}" || exit 0
    keep_awake && exit 0
fi

case "$step" in
    dim)
        [ -e "$state/dimmed" ] && exit 0
        # Don't *raise* the backlight if it's already below the dim level.
        cur=$(brightnessctl -c backlight -m 2>/dev/null | cut -d, -f4 | tr -d %)
        if [ "${cur:-0}" -gt "$dim_percent" ]; then
            brightnessctl -q -c backlight -s set "${dim_percent}%"
            touch "$state/dimmed"
        fi
        if brightnessctl -q -d "$kbd" info >/dev/null 2>&1; then
            brightnessctl -q -d "$kbd" -s set 0
            touch "$state/kbd-off"
        fi
        ;;
    warn)
        # Already locked (e.g. manual lock) -- nothing to warn about.
        pidof -q hyprlock && exit 0
        [ "$(qs -p "$HOME/.config/quickshell-flat" ipc call lock isLocked 2>/dev/null)" = true ] && exit 0
        echo "$id" >"$state/warn-id"
        ;;
    lock)
        loginctl lock-session
        ;;
    screenoff)
        wlopm --off '*'
        touch "$state/screen-off"
        ;;
    suspend)
        [ -e "$state/nosuspend" ] && exit 0
        "$HOME/.config/quickshell-flat/scripts/suspend.sh"
        ;;
    resume)
        if [ -e "$state/screen-off" ]; then
            wlopm --on '*'
            rm -f "$state/screen-off"
        fi
        if [ -e "$state/dimmed" ]; then
            brightnessctl -q -c backlight -r
            rm -f "$state/dimmed"
        fi
        if [ -e "$state/kbd-off" ]; then
            brightnessctl -q -d "$kbd" -r
            rm -f "$state/kbd-off"
        fi
        if [ -e "$state/warn-id" ]; then
            # Any notification daemon (quickshell-flat's own, normally).
            wid=$(cat "$state/warn-id")
            [ -n "$wid" ] && gdbus call --session --dest org.freedesktop.Notifications \
                --object-path /org/freedesktop/Notifications \
                --method org.freedesktop.Notifications.CloseNotification "$wid" >/dev/null 2>&1
            rm -f "$state/warn-id"
        fi
        ;;
    *)
        echo "usage: idle.sh <dim|warn|lock|screenoff|suspend> <ac|bat|any> | idle.sh resume" >&2
        exit 2
        ;;
esac

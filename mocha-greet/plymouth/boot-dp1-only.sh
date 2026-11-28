#!/usr/bin/env bash
# Keep the boot splash (and the LUKS PIN prompt) on DP-1 only.
#
# Why the .script can't do it: the firmware lights both 1080p monitors as a
# clone on one CRTC, and Plymouth's DRM renderer keeps connectors that share a
# controller in one "head", so the theme only ever sees one display and
# moving the "other" Window off-screen does nothing; DP-2 mirrors the splash.
#
# Fix: `video=DP-2:d` on the kernel command line forces the connector off from
# the start (so the initramfs, Plymouth and fbcon only see DP-1), and
# dp2-redetect.service hands it back to normal hotplug detection (writes
# `detect` to its sysfs status) after Plymouth quits and before greetd starts
# Wayfire, so the desktop gets DP-2 as usual.
#
#   sudo bash boot-dp1-only.sh          # enable (rebuilds the UKIs)
#   sudo bash boot-dp1-only.sh undo     # remove it again (rebuilds the UKIs)
#
# If DP-2 is ever dark in Wayfire: sudo sh -c 'echo detect > /sys/class/drm/card*-DP-2/status'
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }

cmdline=/etc/kernel/cmdline
unit=/etc/systemd/system/dp2-redetect.service
param="video=DP-2:d"

if [ "${1:-}" = undo ]; then
    sed -i "s/ *$param//" "$cmdline"
    systemctl disable dp2-redetect.service 2>/dev/null || true
    rm -f "$unit"
    systemctl daemon-reload
    mkinitcpio -P
    echo "DP-2 is back on during boot."
    exit 0
fi

cat > "$unit" <<'EOF'
[Unit]
Description=Re-enable DP-2 after the boot splash (video=DP-2:d keeps it off for Plymouth)
DefaultDependencies=no
After=plymouth-quit-wait.service plymouth-quit.service
Before=greetd.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'for s in /sys/class/drm/card*-DP-2/status; do [ -e "$s" ] && echo detect > "$s"; done; exit 0'

[Install]
WantedBy=greetd.service
EOF
systemctl daemon-reload
systemctl enable dp2-redetect.service

grep -q "$param" "$cmdline" || sed -i "1s/\$/ $param/" "$cmdline"
echo "kernel cmdline: $(cat "$cmdline")"
mkinitcpio -P
echo "Done: the next boot shows the splash on DP-1 only."

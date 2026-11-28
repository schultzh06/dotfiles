#!/bin/sh
# Toggle quickshell-flat's app launcher (LauncherState, modules/Launcher.qml):
# command_launcher (Super+R) in wayfire/profiles/flat.ini. If the shell isn't
# running (or its IPC fails), fall back to the flat wofi launcher.
qs -p "$HOME/.config/quickshell-flat" ipc call launcher toggle >/dev/null 2>&1 && exit 0
exec "$HOME/.config/wofi/flat.sh"

import QtQuick
import Quickshell
import "../"

// Accent power tile at the panel's right end: opens wlogout with the flat
// style (same toggle as Super+Escape, command_power_menu in profiles/flat.ini).
Pill {
    id: root
    underline: false
    horizontalPadding: 9
    idleColor: Theme.accent
    hoverColor: Theme.mix(Theme.accent, Theme.text, 0.35)
    tooltipText: "Power"
    onClicked: Quickshell.execDetached(["sh", "-c", "pkill wlogout || wlogout -C ~/.config/wlogout/flat.css"])

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        color: Theme.crust
        text: ""
    }
}

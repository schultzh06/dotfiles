import QtQuick
import Quickshell
import "../"

// Power button at the panel's right end: opens wlogout with the flat
// style via ~/.config/wayfire/power-menu (same toggle as Super+Escape).
Pill {
    id: root
    underline: false
    horizontalPadding: 9
    // Styled like a taskbar button: no background until hovered.
    idleColor: "transparent"
    hoverColor: Theme.surface0
    tooltipText: "Power"
    onClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/wayfire/power-menu"])

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        color: Theme.accent
        text: ""
    }
}

import QtQuick
import Quickshell
import "../"

// Small clipboard pill after the quick toggles: opens clipse in the same
// floating kitty window as Super+Shift+V (command_clipboard in wayfire.ini).
Pill {
    id: root
    horizontalPadding: 8
    tooltipText: "Clipboard"
    onClicked: Quickshell.execDetached(["kitty", "--class", "clipse-float",
        "-o", "remember_window_size=no", "-o", "initial_window_width=80c",
        "-o", "initial_window_height=28c", "-e", "clipse"])

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 12
        color: Theme.subtext1
        text: "" // clipboard
    }
}

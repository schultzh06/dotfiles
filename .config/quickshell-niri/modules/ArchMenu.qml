import QtQuick
import Quickshell
import "../"

// Arch logo tile at the bar's left end (replaces the workspace pills):
// toggles this screen's sidebar. Ported from quickshell-flat's ArchMenu.
Pill {
    id: root
    required property string screenName
    // Filled with the accent while this screen's sidebar is open.
    readonly property bool selected: SidebarState.openOn === screenName
    horizontalPadding: 9
    // No fill at rest; accent tint on hover, solid accent while open.
    idleColor: selected ? Theme.accent : "transparent"
    hoverColor: selected ? Theme.mix(Theme.accent, Theme.text, 0.25) : Theme.alpha(Theme.accent, 0.18)
    tooltipText: "Menu"
    onClicked: SidebarState.toggle(root.screenName)

    Text {
        text: "\uf303" // nf-linux-archlinux
        font.family: Theme.iconFontFamily
        font.pixelSize: 15
        color: root.selected ? Theme.crust : Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }
}

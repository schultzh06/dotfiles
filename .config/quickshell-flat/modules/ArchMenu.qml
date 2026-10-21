import QtQuick
import Quickshell
import "../"

// Arch logo tile at the panel's left end: toggles this screen's sidebar
// (the launcher is in there, and on Super+R).
Pill {
    id: root
    readonly property string screenName: root.QsWindow.window ? root.QsWindow.window.screen.name : ""
    // Filled with the accent while this screen's sidebar is open.
    readonly property bool selected: screenName !== "" && SidebarState.openOn === screenName
    horizontalPadding: 9
    underline: false
    idleColor: selected ? Theme.accent : Theme.alpha(Theme.accent, 0.18)
    hoverColor: selected ? Theme.mix(Theme.accent, Theme.text, 0.25) : Theme.alpha(Theme.accent, 0.32)
    tooltipText: "Menu"
    tooltipAlignLeft: true
    onClicked: SidebarState.toggle(root.screenName)

    Text {
        text: "" // nf-linux-archlinux
        font.family: Theme.iconFontFamily
        font.pixelSize: 15
        color: root.selected ? Theme.crust : Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }
}

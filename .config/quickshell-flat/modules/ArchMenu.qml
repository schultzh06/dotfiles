import QtQuick
import Quickshell
import "../"

// Arch logo tile at the panel's left end: toggles this screen's sidebar
// (the launcher is in there, and on Super+R).
Pill {
    id: root
    readonly property string screenName: root.QsWindow.window ? root.QsWindow.window.screen.name : ""
    // Regular pill with the accent underline; solid surface0 while this
    // screen's sidebar is open.
    readonly property bool selected: screenName !== "" && SidebarState.openOn === screenName
    horizontalPadding: 9
    idleColor: selected ? Theme.surface0 : Theme.alpha(Theme.surface0, 0.55)
    hoverColor: Theme.surface0
    tooltipText: "Menu"
    tooltipAlignLeft: true
    onClicked: SidebarState.toggle(root.screenName)

    Text {
        text: "" // nf-linux-archlinux
        font.family: Theme.iconFontFamily
        font.pixelSize: 15
        color: Theme.accent
    }
}

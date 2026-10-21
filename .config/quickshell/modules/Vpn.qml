import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../"

// Single shield pill for the two mutually exclusive tunnels (Tailscale exit
// node via tsx() in ~/.zshrc, Proton via wg-quick "proton"; see VpnState).
// Shows whichever is up; click opens a dropdown to pick exit node / Proton /
// off. Shouts red when the kill switch is left up with no tunnel (all
// traffic blocked) or the exit node is on but offline.
Pill {
    id: root
    horizontalPadding: 6

    readonly property string mode: VpnState.mode
    readonly property bool ksOn: VpnState.ksOn
    readonly property bool stranded: VpnState.strandedKillswitch
    property bool menuOpen: false

    // Material Design icons (Symbols Nerd Font)
    readonly property string glyph: String.fromCodePoint(
        mode === "proton" ? 0xF099D                                     // shield-lock
        : mode === "exit" ? (ksOn && VpnState.exitOnline ? 0xF0565 : 0xF0498) // shield-check / shield
        : (stranded ? 0xF0498 : 0xF099E))                               // shield / shield-off
    readonly property color statusColor: {
        if (mode === "off") return stranded ? Theme.red : Theme.overlay0;
        if (mode === "exit" && !VpnState.exitOnline) return Theme.red;
        return ksOn ? Theme.green : Theme.yellow;
    }

    tooltipText: {
        if (menuOpen) return "";
        if (mode === "proton")
            return "Proton VPN: up\nKill switch: " + VpnState.killswitch;
        if (mode === "exit")
            return "Exit node: " + VpnState.exitHost + (VpnState.exitOnline ? "" : " (offline)")
                + "\nKill switch: " + VpnState.killswitch;
        return stranded ? "VPN off — kill switch still up, traffic blocked" : "VPN off";
    }

    onClicked: menuOpen = !menuOpen

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: root.glyph
        color: root.statusColor
        Behavior on color { ColorAnimation { duration: Theme.animMed } }
    }

    Text {
        visible: root.mode !== "off"
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.subtext1
        text: root.mode === "proton" ? "Proton" : VpnState.exitHost
        elide: Text.ElideRight
        Layout.maximumWidth: 90
    }

    PopupWindow {
        id: menu
        visible: root.menuOpen
        color: "transparent"
        implicitWidth: 168
        implicitHeight: menuColumn.implicitHeight + 12

        anchor.item: root
        anchor.edges: Edges.Bottom | Edges.Left
        anchor.gravity: Edges.Bottom | Edges.Right
        anchor.margins.top: 6

        // See DockContextMenu.qml: HyprlandFocusGrab only detects the
        // outside click, leaving `visible` a plain binding, and needs a
        // beat after mapping before it can activate.
        HyprlandFocusGrab {
            id: focusGrab
            windows: [menu]
            onCleared: root.menuOpen = false
        }
        onVisibleChanged: {
            if (visible) grabDelay.start();
            else focusGrab.active = false;
        }
        Timer {
            id: grabDelay
            interval: 30
            onTriggered: focusGrab.active = menu.visible
        }

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: Theme.mantle
            border.width: 1
            border.color: Theme.alpha(Theme.accent, 0.35)
        }

        Column {
            id: menuColumn
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
            spacing: 2

            Repeater {
                model: [
                    { mode: "exit",   label: "Exit node", glyph: 0xF0565 },
                    { mode: "proton", label: "Proton",    glyph: 0xF099D },
                    { mode: "off",    label: "Off",       glyph: 0xF099E }
                ]
                delegate: Rectangle {
                    id: option
                    required property var modelData
                    readonly property bool current: root.mode === modelData.mode
                    width: menuColumn.width
                    height: 30
                    radius: 6
                    color: optionMouse.containsMouse ? Theme.alpha(Theme.surface0, 0.8) : "transparent"

                    Text {
                        id: optionIcon
                        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                        font.family: Theme.iconFontFamily
                        font.pixelSize: 13
                        text: String.fromCodePoint(option.modelData.glyph)
                        color: option.current ? root.statusColor : Theme.overlay0
                    }

                    Text {
                        anchors { left: optionIcon.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
                        text: option.modelData.label
                        color: option.current ? Theme.text : Theme.subtext0
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: option.current
                    }

                    Text {
                        visible: option.current
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        font.family: Theme.iconFontFamily
                        font.pixelSize: 12
                        text: String.fromCodePoint(0xF012C) // check
                        color: Theme.accent
                    }

                    MouseArea {
                        id: optionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            // Re-picking "off" is still useful to clear a
                            // stranded kill switch; otherwise it's a no-op.
                            if (!option.current || (option.modelData.mode === "off" && root.stranded))
                                VpnState.setMode(option.modelData.mode);
                            root.menuOpen = false;
                        }
                    }
                }
            }
        }
    }
}

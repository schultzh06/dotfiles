import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../"

// Right-click menu for a dock icon: jump to any open window of that app,
// pin/unpin it, or close every window it has open. A real PopupWindow (its
// own floating surface) rather than crammed into the dock's own window, so
// its height can vary freely with the number of open windows.
PopupWindow {
    id: popup
    property var entry: null
    property var anchorItem: null
    required property var dockRoot

    readonly property var toplevels: entry ? entry.toplevels : []
    readonly property int rowHeight: 40
    readonly property int thumbWidth: 46
    readonly property int thumbHeight: 28

    readonly property bool wanted: entry !== null && anchorItem !== null
    visible: false
    onWantedChanged: visible = wanted

    // niri: the popup's own xdg_popup grab (grabFocus) dismisses it on an
    // outside click. That grab sets `visible` false by itself, so visible
    // is driven imperatively from the open state (a plain binding would
    // fight it) and a compositor dismiss is reported back to that state.
    grabFocus: true
    onVisibleChanged: if (!visible && (popup.wanted)) popup.dockRoot.closeMenu()

    color: "transparent"
    implicitWidth: 232
    implicitHeight: content.implicitHeight + 16

    anchor.window: anchorItem ? anchorItem.QsWindow.window : null
    anchor.item: anchorItem
    anchor.edges: Edges.Top
    anchor.gravity: Edges.Top
    anchor.margins.bottom: 8

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: Theme.mantle
        border.width: 1
        border.color: Theme.alpha(Theme.accent, 0.35)
    }

    Column {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 8
        spacing: 2

        Text {
            width: parent.width
            text: popup.entry ? popup.entry.name : ""
            color: Theme.subtext0
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.bold: true
            elide: Text.ElideRight
            bottomPadding: 4
        }

        Repeater {
            model: popup.toplevels
            delegate: Rectangle {
                id: windowRow
                required property var modelData
                width: content.width
                height: popup.rowHeight
                radius: 6
                color: windowMouse.containsMouse ? Theme.alpha(Theme.surface0, 0.8) : "transparent"

                Rectangle {
                    id: thumb
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    width: popup.thumbWidth
                    height: popup.thumbHeight
                    radius: 4
                    clip: true
                    color: Theme.surface0

                    // The Hyprland shell put a live per-window capture here
                    // (hyprland-toplevel-export-v1); niri has no per-toplevel
                    // capture protocol, so this shows the app's icon instead.
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: popup.thumbHeight - 8
                        source: popup.entry ? Theme.iconSource(popup.entry.icon) : ""
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: thumb.right
                    anchors.right: parent.right
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    elide: Text.ElideRight
                    text: windowRow.modelData.title || "(untitled)"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }

                MouseArea {
                    id: windowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        WindowFocus.focus(windowRow.modelData); // scrolls off-screen columns into view
                        popup.dockRoot.closeMenu();
                    }
                }
            }
        }

        Rectangle {
            visible: popup.toplevels.length > 0
            width: content.width
            height: 1
            color: Theme.alpha(Theme.subtext0, 0.2)
        }

        Rectangle {
            visible: popup.entry && (popup.entry.execCommand || popup.entry.desktopEntry)
            width: content.width
            height: popup.rowHeight
            radius: 6
            color: newWindowMouse.containsMouse ? Theme.alpha(Theme.surface0, 0.8) : "transparent"

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 6
                text: "New Window"
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }

            MouseArea {
                id: newWindowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (popup.anchorItem) popup.anchorItem.launchNew();
                    popup.dockRoot.closeMenu();
                }
            }
        }

        Rectangle {
            width: content.width
            height: popup.rowHeight
            radius: 6
            color: pinMouse.containsMouse ? Theme.alpha(Theme.surface0, 0.8) : "transparent"

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 6
                text: (popup.entry && popup.entry.pinned) ? "Unpin from Dock" : "Pin to Dock"
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }

            MouseArea {
                id: pinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!popup.entry) return;
                    if (popup.entry.pinned) popup.dockRoot.unpinApp(popup.entry.pinId);
                    else popup.dockRoot.pinApp(popup.entry.appIdKey);
                    popup.dockRoot.closeMenu();
                }
            }
        }

        Rectangle {
            visible: popup.toplevels.length > 0
            width: content.width
            height: popup.rowHeight
            radius: 6
            color: closeMouse.containsMouse ? Theme.alpha(Theme.red, 0.25) : "transparent"

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 6
                text: "Close All Windows"
                color: Theme.red
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    var tps = popup.toplevels;
                    for (var i = 0; i < tps.length; i++) {
                        if (tps[i]) tps[i].close();
                    }
                    popup.dockRoot.closeMenu();
                }
            }
        }
    }
}

import QtQuick
import Quickshell.Widgets
import "../"

// Taskbar hover preview (PreviewState.entry): one card per window the app
// has on this screen's current workspace -- app icon and title, since
// Wayfire has no per-window capture for real thumbnails (see CLAUDE.md).
// Click a card to focus that window. Drawn inside its own Overlay-layer
// window in shell.qml.
Rectangle {
    id: root
    readonly property var entry: PreviewState.entry
    // Same set the taskbar button counts: this screen's current workspace.
    readonly property var windows: Apps.viewsOnWorkspace(entry, PreviewState.screenName)
    readonly property string icon: entry ? Apps.iconPath(entry) : ""
    readonly property int cardWidth: 150
    readonly property int cardHeight: 92
    readonly property int maxCards: 5

    implicitWidth: Math.max(1, Math.min(windows.length, maxCards)) * (cardWidth + strip.spacing) - strip.spacing + 12
    implicitHeight: header.implicitHeight + cardHeight + 22
    color: Theme.mantle
    border.width: 2
    border.color: Theme.accent

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onEntered: PreviewState.notePopupHover(true)
        onExited: PreviewState.notePopupHover(false)
    }

    Text {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        font.family: Theme.fontFamily
        font.pixelSize: 10
        font.bold: true
        color: Theme.subtext0
        text: root.entry ? root.entry.name.toUpperCase() : ""
        elide: Text.ElideRight
    }

    // Past maxCards the strip scrolls sideways (wheel or drag).
    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 6; topMargin: 0 }
        height: root.cardHeight + 4
        contentWidth: strip.implicitWidth
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Connections {
            target: PreviewState
            function onEntryChanged() { flick.contentX = 0; }
        }
        WheelHandler {
            onWheel: (event) => {
                var d = event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y;
                flick.contentX = Math.max(0, Math.min(flick.contentWidth - flick.width, flick.contentX - d));
            }
        }

        Row {
            id: strip
            spacing: 6

            Repeater {
                model: root.windows
                delegate: Rectangle {
                    id: card
                    required property var modelData
                    width: root.cardWidth
                    height: root.cardHeight
                    radius: Theme.pillRadius
                    color: cardMouse.containsMouse ? Theme.surface1 : Theme.surface0
                    border.width: modelData.activated && !modelData.minimized ? 1 : 0
                    border.color: Theme.accent
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    IconImage {
                        id: cardIcon
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 }
                        implicitSize: 32
                        source: root.icon
                        opacity: card.modelData.minimized ? 0.45 : 1
                    }
                    Text {
                        anchors { left: parent.left; right: parent.right; top: cardIcon.bottom; margins: 8; topMargin: 6 }
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: card.modelData.minimized ? Theme.overlay1 : Theme.text
                        text: card.modelData.title || "(untitled)"
                    }

                    Row {
                        anchors { top: parent.top; right: parent.right; margins: 5 }
                        spacing: 3
                        StateBadge { kind: "sticky"; active: card.modelData.sticky }
                        StateBadge { kind: "onTop"; active: card.modelData.onTop }
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: PreviewState.notePopupHover(true)
                        onExited: PreviewState.notePopupHover(false)
                        onClicked: { Wayfire.focus(card.modelData); PreviewState.close(); }
                    }
                }
            }
        }
    }
}

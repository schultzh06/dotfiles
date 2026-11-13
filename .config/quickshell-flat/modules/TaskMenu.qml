import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../"

// Taskbar app menu (MenuState.entry): its open windows (click to focus),
// then New Window, taskbar/pin toggles and Close All. Drawn inside its own
// Overlay-layer window in shell.qml, not a popup, so the shared outside-click
// catcher can dismiss it reliably.
Rectangle {
    id: root
    readonly property var entry: MenuState.entry
    // Same set the taskbar button counts: this screen's current workspace.
    readonly property var windows: Apps.viewsOnWorkspace(entry, MenuState.screenName)
    readonly property string icon: entry ? Apps.iconPath(entry) : ""
    readonly property int rowHeight: 32

    implicitWidth: 260
    implicitHeight: column.implicitHeight + 12
    color: Theme.mantle
    border.width: 2
    border.color: Theme.accent

    function done() { MenuState.close(); }

    component Row_: Rectangle {
        id: row
        property string text
        property string glyph
        property color textColor: Theme.text
        property bool danger: false
        signal activated()
        Layout.fillWidth: true
        implicitHeight: root.rowHeight
        color: rowMouse.containsMouse ? (danger ? Theme.alpha(Theme.red, 0.2) : Theme.surface0) : "transparent"
        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
            spacing: 8
            Text {
                Layout.preferredWidth: 16
                horizontalAlignment: Text.AlignHCenter
                font.family: Theme.iconFontFamily
                font.pixelSize: 11
                color: row.danger ? Theme.red : Theme.subtext0
                text: row.glyph
            }
            Text {
                Layout.fillWidth: true
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: row.danger ? Theme.red : row.textColor
                text: row.text
                elide: Text.ElideRight
            }
        }
        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.activated()
        }
    }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
        spacing: 0

        Text {
            Layout.fillWidth: true
            Layout.margins: 4
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.bold: true
            color: Theme.subtext0
            text: root.entry ? root.entry.name.toUpperCase() : ""
            elide: Text.ElideRight
        }

        Repeater {
            model: root.windows
            delegate: Rectangle {
                id: winRow
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: root.rowHeight
                color: winMouse.containsMouse ? Theme.surface0 : "transparent"
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: 2
                    visible: winRow.modelData.activated
                    color: Theme.accent
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    spacing: 8
                    IconImage {
                        implicitSize: 16
                        source: root.icon
                        opacity: winRow.modelData.minimized ? 0.5 : 1
                    }
                    Text {
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: winRow.modelData.minimized ? Theme.overlay1 : Theme.text
                        text: winRow.modelData.title || "(untitled)"
                        elide: Text.ElideRight
                    }
                    StateBadge { kind: "sticky"; active: winRow.modelData.sticky; visible: active }
                    StateBadge { kind: "onTop"; active: winRow.modelData.onTop; visible: active }
                }
                MouseArea {
                    id: winMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { Wayfire.focus(winRow.modelData); root.done(); }
                }
            }
        }

        Rectangle {
            visible: root.windows.length > 0
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            implicitHeight: 1
            color: Theme.surface0
        }

        Row_ {
            visible: root.entry !== null && (root.entry.execCommand !== null || root.entry.desktopEntry !== null)
            glyph: ""
            text: "New Window"
            onActivated: { Apps.launch(root.entry); root.done(); }
        }
        Row_ {
            visible: root.entry !== null && root.entry.pinned === true
            glyph: root.entry && root.entry.favorite ? "" : ""
            text: root.entry && root.entry.favorite ? "Remove from Taskbar" : "Show in Taskbar"
            onActivated: { Apps.setTaskbar(root.entry.pinId, !root.entry.favorite); root.done(); }
        }
        Row_ {
            glyph: ""
            text: root.entry && root.entry.pinned ? "Unpin" : "Pin"
            onActivated: {
                if (root.entry.pinned) Apps.unpin(root.entry.pinId);
                else Apps.pin(root.entry.appIdKey);
                root.done();
            }
        }
        Row_ {
            visible: root.windows.length > 0
            danger: true
            glyph: ""
            text: root.windows.length > 1 ? "Close All Windows" : "Close Window"
            onActivated: { root.windows.forEach(v => Wayfire.close(v)); root.done(); }
        }
    }
}

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Recent notifications from mako's history (`makoctl history -j`); mako keeps
// showing the popups itself. mako can't delete history entries, so "Clear"
// and each row's × just hide them here (until the shell restarts). Polls
// only while the sidebar is open.
ColumnLayout {
    id: root
    spacing: 6
    Layout.fillWidth: true

    property var items: []
    property var hidden: ({})
    readonly property var shown: items.filter(n => !hidden[n.id])

    function hide(ids) {
        var next = Object.assign({}, root.hidden);
        ids.forEach(id => next[id] = true);
        root.hidden = next;
    }

    Process {
        id: history
        command: ["makoctl", "history", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(this.text);
                    // mako lists oldest first.
                    if (Array.isArray(parsed)) root.items = parsed.slice().reverse().slice(0, 20);
                } catch (e) {
                    root.items = [];
                }
            }
        }
    }
    Timer {
        interval: 3000
        repeat: true
        triggeredOnStart: true
        running: root.QsWindow.window ? root.QsWindow.window.visible : false
        onTriggered: history.running = true
    }

    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.bold: true
            color: Theme.subtext0
            text: "NOTIFICATIONS"
        }
        Text {
            visible: root.shown.length > 0
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: clearMouse.containsMouse ? Theme.accent : Theme.overlay1
            text: "Clear"
            MouseArea {
                id: clearMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.hide(root.shown.map(n => n.id))
            }
        }
    }

    Text {
        visible: root.shown.length === 0
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        topPadding: 6
        bottomPadding: 6
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.overlay0
        text: "No notifications"
    }

    Repeater {
        model: root.shown.slice(0, 6)
        delegate: Rectangle {
            id: card
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: body.implicitHeight + 16
            color: Theme.alpha(Theme.surface0, 0.55)
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 2
                color: card.modelData.urgency === "critical" ? Theme.red : Theme.accent
            }

            ColumnLayout {
                id: body
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8; leftMargin: 12 }
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.overlay1
                        text: card.modelData.app_name || ""
                        elide: Text.ElideRight
                    }
                    Text {
                        font.family: Theme.iconFontFamily
                        font.pixelSize: 10
                        color: closeMouse.containsMouse ? Theme.accent : Theme.overlay0
                        text: ""
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.hide([card.modelData.id])
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.text
                    text: card.modelData.summary || ""
                    elide: Text.ElideRight
                }
                Text {
                    visible: text.length > 0
                    Layout.fillWidth: true
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.subtext1
                    text: card.modelData.body || ""
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }
    }
}

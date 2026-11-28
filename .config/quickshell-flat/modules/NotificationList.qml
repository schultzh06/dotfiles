import QtQuick
import QtQuick.Layouts
import "../"

// The sidebar's notification history (NotificationState.history, newest
// first; restored across restarts). Entries still live on the server keep
// their action buttons; click = default action. × removes one, Clear removes
// all, the bell toggles do not disturb (only critical notifications pop up).
ColumnLayout {
    id: root
    spacing: 6
    Layout.fillWidth: true

    readonly property int maxShown: 20

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Text {
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.bold: true
            color: Theme.subtext0
            text: "NOTIFICATIONS"
        }
        Text {
            visible: NotificationState.count > 0
            Layout.fillWidth: true
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.overlay0
            text: NotificationState.count
        }
        Item { visible: NotificationState.count === 0; Layout.fillWidth: true }
        Text {
            font.family: Theme.iconFontFamily
            font.pixelSize: 12
            color: dndMouse.containsMouse ? Theme.accent
                : NotificationState.dnd ? Theme.peach : Theme.overlay1
            text: NotificationState.dnd ? "" : ""
            MouseArea {
                id: dndMouse
                anchors.fill: parent
                anchors.margins: -5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: NotificationState.setDnd(!NotificationState.dnd)
            }
        }
        Text {
            visible: NotificationState.count > 0
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: clearMouse.containsMouse ? Theme.accent : Theme.overlay1
            text: "Clear"
            MouseArea {
                id: clearMouse
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: NotificationState.clearHistory()
            }
        }
    }

    Text {
        visible: NotificationState.dnd
        Layout.fillWidth: true
        font.family: Theme.fontFamily
        font.pixelSize: 10
        color: Theme.peach
        text: "Do not disturb: only critical notifications pop up"
    }

    Text {
        visible: NotificationState.count === 0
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
        model: NotificationState.history.slice(0, root.maxShown)
        delegate: NotificationCard {
            required property var modelData
            Layout.fillWidth: true
            implicitWidth: 0
            compact: true
            entry: modelData
            notif: modelData.live ? (NotificationState.live[modelData.id] || null) : null
            onCloseRequested: NotificationState.remove(modelData.id, modelData.time)
            onActivated: {
                if (notif && NotificationState.activate(modelData.id)) {
                    NotificationState.remove(modelData.id, modelData.time);
                    SidebarState.close();
                }
            }
        }
    }
}

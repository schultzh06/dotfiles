import QtQuick
import "../"

// Workspace number in a small accent chip (WorkspaceOsd, WorkspaceRename).
Rectangle {
    id: root
    required property int index
    implicitWidth: Math.max(24, label.implicitWidth + 12)
    implicitHeight: 24
    radius: Theme.pillRadius
    color: Theme.alpha(Theme.accent, 0.18)
    border.width: 1
    border.color: Theme.alpha(Theme.accent, 0.5)

    Text {
        id: label
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.Bold
        font.features: ({ "tnum": 1 })
        color: Theme.accent
        text: root.index
    }
}

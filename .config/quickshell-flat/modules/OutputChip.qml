import QtQuick
import "../"

// Output name (DP-1, ...) in a neutral chip, next to WorkspaceChip in the
// workspace OSD and rename field.
Rectangle {
    id: root
    required property string name
    implicitWidth: label.implicitWidth + 14
    implicitHeight: 24
    radius: Theme.pillRadius
    color: Theme.surface0

    Text {
        id: label
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: Theme.subtext0
        text: root.name
    }
}

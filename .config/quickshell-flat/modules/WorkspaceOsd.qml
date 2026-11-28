import QtQuick
import "../"

// Workspace switch OSD content (window in shell.qml; WorkspaceNames drives
// it): the volume OSD's card style, the output in a neutral chip, the
// workspace number in an accent chip, then its custom name (if any); a minimap
// of the grid with that workspace lit sits between output and number.
// The window (fixed width, click-through) is wider than the card: the card
// is centred in it and animates its width, so switching workspace while
// it's up eases to the new name instead of snapping (resizing the layer
// surface every frame would be janky). Content sits at the card's left
// edge and is clipped, so a longer name is revealed as the card grows; the
// name also fades in when it changes.
Item {
    id: root
    required property string screenName
    readonly property int index: WorkspaceNames.osdIndex
    readonly property string custom: WorkspaceNames.customName(root.screenName, root.index)
    // Only animate while showing here: opening it jumps straight to size.
    readonly property bool showing: WorkspaceNames.osdScreen === root.screenName

    implicitHeight: 44
    // Widest the card can get: the chips plus a 320px name.
    implicitWidth: 520

    onCustomChanged: if (showing) nameFade.restart()

    Item {
        id: card
        anchors { top: parent.top; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        width: Math.min(row.implicitWidth + 20, root.width)
        clip: true
        Behavior on width {
            enabled: root.showing
            NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic }
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.pillRadius
            color: Theme.mantle
            border.width: 1
            border.color: Theme.surface0
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.underlineHeight
            radius: 1
            color: Theme.accent
        }

        Row {
            id: row
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 8

            OutputChip { name: root.screenName; anchors.verticalCenter: parent.verticalCenter }
            WorkspaceGridChip { screenName: root.screenName; index: root.index; anchors.verticalCenter: parent.verticalCenter }
            WorkspaceChip { index: root.index; anchors.verticalCenter: parent.verticalCenter }

            Text {
                id: nameText
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                visible: root.custom.length > 0
                color: Theme.text
                text: root.custom
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 320)

                NumberAnimation {
                    id: nameFade
                    target: nameText
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Theme.animMed
                    easing.type: Theme.easeOutCubic
                }
            }
        }
    }
}

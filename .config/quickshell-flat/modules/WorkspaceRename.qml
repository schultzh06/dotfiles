import QtQuick
import "../"

// Rename field for a workspace (window in shell.qml, opened by
// WorkspaceNames.startRename / Super+N). Same card as the workspace OSD,
// with a text field prefilled (and selected) with the current custom name.
// Enter saves, Escape cancels; saving an empty field resets to the number.
Item {
    id: root
    required property string screenName
    readonly property int index: WorkspaceNames.renamingIndex

    implicitWidth: 320
    implicitHeight: 44

    // Called by the window each time it opens.
    function begin() {
        input.text = WorkspaceNames.customName(root.screenName, root.index);
        input.selectAll();
        input.forceActiveFocus();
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

    OutputChip {
        id: outputChip
        name: root.screenName
        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
    }
    WorkspaceChip {
        id: chip
        index: root.index
        anchors { left: outputChip.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
    }

    TextInput {
        id: input
        anchors {
            left: chip.right; leftMargin: 10
            right: hint.left; rightMargin: 8
            verticalCenter: parent.verticalCenter
        }
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.text
        selectionColor: Theme.alpha(Theme.accent, 0.35)
        selectedTextColor: Theme.text
        cursorDelegate: Rectangle { width: 2; color: Theme.accent; visible: input.cursorVisible }
        clip: true
        maximumLength: 40
        selectByMouse: true

        Keys.onReturnPressed: WorkspaceNames.finishRename(input.text)
        Keys.onEnterPressed: WorkspaceNames.finishRename(input.text)
        Keys.onEscapePressed: WorkspaceNames.cancelRename()

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0
            font: input.font
            color: Theme.overlay0
            text: "Workspace " + root.index
        }
    }

    Text {
        id: hint
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        color: Theme.overlay1
        text: ""   // nf-fa-pen_to_square
    }
}

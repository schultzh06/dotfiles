import QtQuick
import "../"

// Minimap of an output's workspace grid (3x3) in a neutral chip, the given
// workspace's cell lit in the accent (WorkspaceOsd, right of WorkspaceChip).
Rectangle {
    id: root
    required property string screenName
    required property int index   // 1-based, reading order

    readonly property var output: {
        var outs = Wayfire.outputs;
        for (var i = 0; i < outs.length; i++)
            if (outs[i].name === root.screenName) return outs[i];
        return null;
    }
    readonly property int cols: output && output.gridWidth > 0 ? output.gridWidth : 3
    readonly property int rows: output && output.gridHeight > 0 ? output.gridHeight : 3

    readonly property int cell: 4
    readonly property int gap: 2

    implicitHeight: 24
    implicitWidth: grid.implicitWidth + (implicitHeight - grid.implicitHeight)
    radius: Theme.pillRadius
    color: Theme.surface0

    Grid {
        id: grid
        anchors.centerIn: parent
        columns: root.cols
        spacing: root.gap

        Repeater {
            model: root.cols * root.rows
            Rectangle {
                required property int index
                readonly property bool current: index + 1 === root.index
                width: root.cell
                height: root.cell
                radius: 1
                color: current ? Theme.accent : Theme.overlay0
                Behavior on color { ColorAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic } }
            }
        }
    }
}

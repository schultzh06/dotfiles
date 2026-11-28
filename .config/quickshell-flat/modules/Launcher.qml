import QtQuick
import Quickshell
import Quickshell.Widgets
import "../"

// App launcher (LauncherState; window in shell.qml): a search field over a
// grid of big app icons with their names below. The selected tile gets a
// surface0 background and an accent underline, like the panel's pills.
// Typing filters (LauncherState.search), arrows / Tab move, Enter launches,
// Escape closes; hovering selects, a click launches.
Item {
    id: root
    property bool portrait: false

    readonly property int columns: Theme.launcherColumns
    readonly property int cellW: Theme.launcherCellWidth
    readonly property int cellH: Theme.launcherCellHeight
    readonly property int pad: 12

    property var apps: []
    // Hover only selects once the pointer has really moved since opening:
    // the surface mapping under a resting cursor would otherwise select
    // whatever tile is under it instead of the first.
    property bool hoverArmed: false
    property var hoverOrigin: null
    readonly property var results: LauncherState.search(root.apps, input.text)

    implicitWidth: columns * cellW + pad * 2
    implicitHeight: pad + search.height + 10 + Theme.launcherRows * cellH + pad

    // Called by the window each time it opens.
    function begin() {
        root.apps = LauncherState.allApps();
        input.text = LauncherState.initialQuery;
        grid.currentIndex = 0;
        grid.positionViewAtBeginning();
        root.hoverArmed = false;
        root.hoverOrigin = null;
        input.forceActiveFocus();
    }

    function move(dx, dy) {
        var n = grid.count;
        if (n === 0) return;
        var i = grid.currentIndex + dx + dy * root.columns;
        if (dy !== 0) i = Math.max(0, Math.min(n - 1, i));
        else i = (i + n) % n;
        grid.currentIndex = i;
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.pillRadius
        color: Theme.alpha(Theme.mantle, root.portrait ? 0.95 : 0.8)
        border.width: 1
        border.color: Theme.surface0
    }

    // ---- search ----
    Rectangle {
        id: search
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: root.pad }
        height: 38
        color: Theme.alpha(Theme.surface0, 0.7)
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.underlineHeight
            color: Theme.accent
        }
        Text {
            id: searchGlyph
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
            font.family: Theme.iconFontFamily
            font.pixelSize: 13
            color: Theme.accent
            text: ""   // nf-fa-magnifying_glass
        }
        TextInput {
            id: input
            anchors {
                left: searchGlyph.right; leftMargin: 10
                right: count.left; rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            font.family: Theme.fontFamily
            font.pixelSize: 14
            color: Theme.text
            selectionColor: Theme.alpha(Theme.accent, 0.35)
            selectedTextColor: Theme.text
            cursorDelegate: Rectangle { width: 2; color: Theme.accent; visible: input.cursorVisible }
            clip: true
            onTextChanged: grid.currentIndex = 0

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Escape: LauncherState.close(); break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    if (grid.currentIndex >= 0 && grid.currentIndex < root.results.length)
                        LauncherState.launch(root.results[grid.currentIndex]);
                    break;
                case Qt.Key_Left: root.move(-1, 0); break;
                case Qt.Key_Right: root.move(1, 0); break;
                case Qt.Key_Up: root.move(0, -1); break;
                case Qt.Key_Down: root.move(0, 1); break;
                case Qt.Key_Tab: root.move(1, 0); break;
                case Qt.Key_Backtab: root.move(-1, 0); break;
                case Qt.Key_PageDown: root.move(0, Theme.launcherRows); break;
                case Qt.Key_PageUp: root.move(0, -Theme.launcherRows); break;
                default: return;
                }
                event.accepted = true;
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text.length === 0
                font: input.font
                color: Theme.overlay0
                text: "Search apps…"
            }
        }
        Text {
            id: count
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.overlay1
            text: root.results.length
        }
    }

    // ---- grid ----
    GridView {
        id: grid
        anchors {
            top: search.bottom; topMargin: 10
            left: parent.left; leftMargin: root.pad
            right: parent.right; rightMargin: root.pad
            bottom: parent.bottom; bottomMargin: root.pad
        }
        clip: true
        cellWidth: root.cellW
        cellHeight: root.cellH
        model: root.results
        boundsBehavior: Flickable.StopAtBounds
        highlightFollowsCurrentItem: false
        // Keep the selection in view when moved with the keyboard.
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)

        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            readonly property bool selected: GridView.isCurrentItem
            readonly property string icon: tile.modelData.icon
                ? Quickshell.iconPath(tile.modelData.icon, "application-x-executable") : ""
            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                anchors { fill: parent; margins: 2 }
                color: tile.selected ? Theme.surface0
                    : tileMouse.containsMouse ? Theme.alpha(Theme.surface0, 0.5) : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                // Accent underline when selected; pins keep a dim one (like
                // the sidebar's favorites).
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: Theme.underlineHeight
                    color: Theme.accent
                    opacity: tile.selected ? 1 : tile.modelData.pinned ? 0.35 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                }

                IconImage {
                    id: iconImage
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 14 }
                    implicitSize: Theme.launcherIconSize
                    source: tile.icon
                }
                Text {
                    anchors {
                        top: iconImage.bottom; topMargin: 8
                        left: parent.left; right: parent.right
                        leftMargin: 6; rightMargin: 6
                    }
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: tile.selected ? Font.DemiBold : Font.Normal
                    color: tile.selected ? Theme.text : Theme.subtext1
                    text: tile.modelData.name
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: tileMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: mouse => {
                    if (!root.hoverArmed) {
                        var p = mapToItem(root, mouse.x, mouse.y);
                        if (root.hoverOrigin === null) { root.hoverOrigin = p; return; }
                        if (Math.abs(p.x - root.hoverOrigin.x) + Math.abs(p.y - root.hoverOrigin.y) < 4) return;
                        root.hoverArmed = true;
                    }
                    grid.currentIndex = tile.index;
                }
                onClicked: LauncherState.launch(tile.modelData)
            }
        }
    }

    Text {
        anchors.centerIn: grid
        visible: root.results.length === 0
        font.family: Theme.fontFamily
        font.pixelSize: 13
        color: Theme.overlay1
        text: "No apps match"
    }
}

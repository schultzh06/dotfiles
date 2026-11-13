import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import "../"

// System tray, folded into a dropdown: a chevron chip right of the clipboard
// pill opens a BarDropdown, centered above it, holding a row
// of tray icons with the hovered item's name underneath (tooltips can't
// paint outside the dropdown's own window). Left click activates the item
// (or opens its menu if it only has a menu), right click opens its menu,
// middle click is secondary activate, wheel scrolls it. The dropdown closes
// after an activate; it stays open while an item's own menu is up.
Pill {
    id: root
    readonly property bool menuOpen: dropdown.open
    readonly property int count: SystemTray.items.values.length
    readonly property int slot: 32
    readonly property int slotSpacing: 2

    tooltipText: menuOpen ? "" : (count === 1 ? "1 tray item" : count + " tray items")
    // A small square chip rather than a full pill: no underline,
    // a fainter surface0 fill than the other pills (0.35 vs 0.55), solid surface0 on hover / while open.
    implicitWidth: 22
    implicitHeight: 22
    underline: false
    idleColor: menuOpen ? Theme.surface0 : Theme.alpha(Theme.surface0, 0.35)
    hoverColor: Theme.surface0
    onClicked: dropdown.toggle()

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: String.fromCodePoint(0xF0143) // chevron-up
        color: root.menuOpen ? Theme.accent : Theme.subtext1
        rotation: root.menuOpen ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic } }
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    BarDropdown {
        id: dropdown
        anchorItem: root
        // Icon row + the column's 6px margins; wide enough for the label.
        implicitWidth: Math.max(120, root.count * root.slot + Math.max(0, root.count - 1) * root.slotSpacing + 12)
        body: Column {
            id: body
            spacing: 4
            property string hoveredLabel: ""

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.slotSpacing

                Repeater {
                    model: SystemTray.items

                    delegate: Rectangle {
                        id: cell
                        required property var modelData
                        readonly property string label: {
                            var t = modelData.tooltipTitle;
                            return t && t.length > 0 ? t : (modelData.title || modelData.id);
                        }
                        width: root.slot
                        height: root.slot
                        radius: 6
                        color: cellMouse.containsMouse ? Theme.alpha(Theme.surface0, 0.8) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 18
                            source: cell.modelData.icon
                            smooth: true
                            scale: cellMouse.pressed ? 0.82 : 1.0
                            Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Theme.easeOutCubic } }
                        }

                        QsMenuAnchor {
                            id: menuAnchor
                            menu: cell.modelData.menu
                            anchor.item: cell
                        }

                        MouseArea {
                            id: cellMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onContainsMouseChanged: {
                                if (containsMouse) body.hoveredLabel = cell.label;
                                else if (body.hoveredLabel === cell.label) body.hoveredLabel = "";
                            }
                            onClicked: (m) => {
                                var item = cell.modelData;
                                if (m.button === Qt.RightButton) {
                                    if (item.hasMenu) menuAnchor.open();
                                    else { item.secondaryActivate(); MenuState.close(); }
                                } else if (m.button === Qt.MiddleButton) {
                                    item.secondaryActivate();
                                    MenuState.close();
                                } else if (item.onlyMenu && item.hasMenu) {
                                    menuAnchor.open();
                                } else {
                                    item.activate();
                                    MenuState.close();
                                }
                            }
                            onWheel: (w) => cell.modelData.scroll(w.angleDelta.y, false)
                        }
                    }
                }
            }

            Text {
                width: parent.width
                height: 16
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: root.count === 0 ? "Nothing in the tray"
                    : (body.hoveredLabel.length > 0 ? body.hoveredLabel : "System tray")
                color: body.hoveredLabel.length > 0 ? Theme.text : Theme.overlay0
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }
        }
    }
}

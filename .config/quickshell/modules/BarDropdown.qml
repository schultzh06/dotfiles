import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../"

// Shared dropdown for the bar's pick-one-state pills (PowerProfile, Idle):
// a column of options, the current one ticked and tinted with its own
// color. Options with `action: true` are one-shot commands (e.g. "Lock
// now") rather than states -- drawn below a divider, never ticked.
//
// Each option: { key, label, glyph (codepoint), color?, action? }
PopupWindow {
    id: menu

    required property Item anchorItem
    property bool open: false
    property var options: []
    property var currentKey

    signal selected(var option)
    signal dismissed()

    readonly property var stateOptions: options.filter(o => !o.action)
    readonly property var actionOptions: options.filter(o => o.action)

    visible: open
    color: "transparent"
    implicitWidth: 168
    implicitHeight: menuColumn.implicitHeight + 12

    anchor.item: anchorItem
    anchor.edges: Edges.Bottom | Edges.Left
    anchor.gravity: Edges.Bottom | Edges.Right
    anchor.margins.top: 6

    // See DockContextMenu.qml: HyprlandFocusGrab only detects the
    // outside click, leaving `visible` a plain binding, and needs a
    // beat after mapping before it can activate.
    HyprlandFocusGrab {
        id: focusGrab
        windows: [menu]
        onCleared: menu.dismissed()
    }
    onVisibleChanged: {
        if (visible) grabDelay.start();
        else focusGrab.active = false;
    }
    Timer {
        id: grabDelay
        interval: 30
        onTriggered: focusGrab.active = menu.visible
    }

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: Theme.mantle
        border.width: 1
        border.color: Theme.alpha(Theme.accent, 0.35)
    }

    component Option: Rectangle {
        id: option
        required property var modelData
        readonly property bool current: !modelData.action && menu.currentKey === modelData.key
        width: menuColumn.width
        height: 30
        radius: 6
        color: optionMouse.containsMouse ? Theme.alpha(Theme.surface0, 0.8) : "transparent"

        Text {
            id: optionIcon
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
            font.family: Theme.iconFontFamily
            font.pixelSize: 13
            text: String.fromCodePoint(option.modelData.glyph)
            color: option.current ? (option.modelData.color ?? Theme.text) : Theme.overlay0
        }

        Text {
            anchors { left: optionIcon.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
            text: option.modelData.label
            color: option.current ? Theme.text : Theme.subtext0
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.bold: option.current
        }

        Text {
            visible: option.current
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            font.family: Theme.iconFontFamily
            font.pixelSize: 12
            text: String.fromCodePoint(0xF012C) // check
            color: Theme.accent
        }

        MouseArea {
            id: optionMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: menu.selected(option.modelData)
        }
    }

    Column {
        id: menuColumn
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
        spacing: 2

        Repeater {
            model: menu.stateOptions
            delegate: Option {}
        }

        Rectangle {
            visible: menu.stateOptions.length > 0 && menu.actionOptions.length > 0
            width: menuColumn.width - 16
            x: 8
            height: 1
            color: Theme.alpha(Theme.overlay0, 0.35)
        }

        Repeater {
            model: menu.actionOptions
            delegate: Option {}
        }
    }
}

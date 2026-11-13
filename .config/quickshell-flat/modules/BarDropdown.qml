import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// Shared dropdown for the panel's quick-toggle pills (Vpn, PowerProfile,
// Idle, BluetoothPill), in the panel or a sidebar tile: a column of options,
// the current one ticked and tinted with its own color. Options with
// `action: true` are one-shot commands (e.g. "Lock now") rather than
// states -- drawn below a divider, never ticked.
//
// Each option: { key, label, glyph (codepoint), color?, action? }
// `body` (a Component) is drawn below the options instead/as well, for
// menus that aren't a list of states (e.g. TrayMenu); it gets the
// column's width.
//
// It's its own Overlay-layer window registered in MenuState (like the
// taskbar's TaskMenu), not a grabFocus PopupWindow: Wayfire didn't reliably
// dismiss those, while MenuState's full-screen catcher in shell.qml closes
// it on any outside click. Opened via toggle(); closed via MenuState.close().
PanelWindow {
    id: menu

    required property Item anchorItem
    property var options: []
    property var currentKey
    property Component body: null
    // Center over the pill (all current dropdowns); false lines up the
    // right edges instead.
    property bool centered: true

    signal selected(var option)

    readonly property bool open: MenuState.dropdown === anchorItem
    readonly property var stateOptions: options.filter(o => !o.action)
    readonly property var actionOptions: options.filter(o => o.action)

    function toggle() {
        var win = anchorItem.QsWindow.window;
        MenuState.toggleDropdown(anchorItem, win && win.screen ? win.screen.name : "");
    }

    // Centered over the pill (or right edges lined up, see `centered`),
    // bottom edge just above its top, in screen coordinates. Layer-shell gives no window position, so it's
    // derived from the owning window's own anchors/margins (the panel and
    // the sidebar are both anchored bottom-left). Captured on open: the
    // sidebar can scroll, so it isn't a live binding.
    property real _left: 0
    property real _bottom: 0
    function place() {
        var win = anchorItem.QsWindow.window;
        if (!win || !win.screen) return;
        var sw = win.screen.width, sh = win.screen.height;
        var winX = win.anchors.left ? win.margins.left
            : win.anchors.right ? sw - win.width - win.margins.right : (sw - win.width) / 2;
        var winY = win.anchors.bottom ? sh - win.height - win.margins.bottom
            : win.anchors.top ? win.margins.top : (sh - win.height) / 2;
        var p = anchorItem.mapToItem(null, centered ? anchorItem.width / 2 : anchorItem.width, 0);
        var left = winX + p.x - (centered ? implicitWidth / 2 : implicitWidth);
        _left = Math.round(Math.max(6, Math.min(left, sw - implicitWidth - 6)));
        _bottom = sh - (winY + p.y) + 6;
    }
    onOpenChanged: if (open) place()

    screen: anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
    visible: open
    anchors { left: true; bottom: true }
    margins { left: menu._left; bottom: menu._bottom }
    // Margins count from the screen edge, not from the panel's reserved
    // zone (which exclusiveZone: 0 would offset them by).
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: 168
    implicitHeight: menuColumn.implicitHeight + 12
    WlrLayershell.namespace: "quickshell-dropdown"
    WlrLayershell.layer: WlrLayer.Overlay
    // OnDemand only so Escape can close it.
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: MenuState.close()
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.pillRadius
        color: Theme.mantle
        border.width: 1
        border.color: Theme.alpha(Theme.accent, 0.6)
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

        Loader {
            active: menu.body !== null
            width: menuColumn.width
            sourceComponent: menu.body
        }
    }
}

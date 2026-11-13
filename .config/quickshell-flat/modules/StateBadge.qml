import QtQuick
import "../"

// Small round accent badge for a window state: "onTop" (always on top,
// Super+T, a pin) or "sticky" (on every workspace, Super+Shift+P, ∞).
// Pops in/out with `active` instead of toggling visibility abruptly.
Rectangle {
    id: root
    required property string kind
    property bool active: false
    property int size: 13

    width: size
    height: size
    radius: size / 2
    color: Theme.crust
    border.width: 1
    border.color: Theme.alpha(Theme.accent, 0.6)
    visible: scale > 0
    scale: active ? 1 : 0
    Behavior on scale { NumberAnimation { duration: Theme.animMed; easing.type: Easing.OutBack } }

    Text {
        anchors.centerIn: parent
        text: root.kind === "onTop" ? "󰐃" : "󰚾"
        color: Theme.accent
        font.family: Theme.iconFontFamily
        font.pixelSize: Math.round(root.size * 0.62)
    }
}

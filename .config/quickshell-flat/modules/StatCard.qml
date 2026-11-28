import QtQuick
import QtQuick.Layouts
import "../"

// Sidebar system stat card: glyph + caption, a big value, an optional
// detail line, and (with `values`) a sparkline along the bottom edge.
Rectangle {
    id: card
    property string glyph
    property string label
    property string value
    property string detail: ""
    property var values: null
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 76
    color: Theme.alpha(Theme.surface0, 0.55)
    clip: true

    Sparkline {
        visible: card.values !== null
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 30
        values: card.values || []
        opacity: 0.8
    }
    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        spacing: 2
        RowLayout {
            spacing: 6
            Text {
                font.family: Theme.iconFontFamily
                font.pixelSize: 12
                color: Theme.accent
                text: card.glyph
            }
            Text {
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
                color: Theme.subtext0
                text: card.label
            }
        }
        Text {
            Layout.fillWidth: true
            font.family: Theme.fontFamily
            font.pixelSize: 17
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            color: Theme.text
            text: card.value
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            visible: card.detail !== ""
            font.family: Theme.fontFamily
            font.pixelSize: 10
            color: Theme.overlay1
            text: card.detail
            elide: Text.ElideRight
        }
    }
}

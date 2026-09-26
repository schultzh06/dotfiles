import QtQuick
import QtQuick.Layouts
import "../"

// One stat tile in the desklet stack: icon + label on top, value + graph
// below. Unlike Pill, this is never interactive -- it lives on the
// background layer behind normal windows, so there's nothing to hover or
// click.
//
// Deliberately solid, not glass: Bar/Dock's frosted look depends on
// Hyprland actually blending this surface's alpha against whatever's
// behind it, which -- confirmed by testing this same tile on the Top
// layer vs. Bottom -- Hyprland does not do for Bottom-layer surfaces here
// (regardless of the alpha value used, it renders opaque). Rather than a
// low-alpha fill that silently renders as a flat, muddy block, this uses
// the same solid-chrome treatment as Pill's own tooltip (Theme.mantle +
// an accent-tinted border) -- an intentional solid panel instead of
// broken-looking fake glass.
Item {
    id: root

    default property alias graph: graphSlot.data
    property string icon: ""
    property string label: ""
    property string valueText: ""
    property color accentColor: Theme.accent

    implicitWidth: Theme.deskletWidth
    implicitHeight: column.implicitHeight + Theme.deskletPadding * 2

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.base
        border.width: 1
        border.color: Theme.alpha(Theme.accent, 0.35)
    }

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: Theme.deskletPadding
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                font.family: Theme.iconFontFamily
                font.pixelSize: 12
                text: root.icon
                color: root.accentColor
            }

            Text {
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.subtext0
                text: root.label
                Layout.fillWidth: true
            }

            Text {
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.features: ({ "tnum": 1 })
                color: Theme.text
                text: root.valueText
            }
        }

        Item {
            id: graphSlot
            Layout.fillWidth: true
            Layout.preferredHeight: Theme.deskletGraphHeight
        }
    }
}

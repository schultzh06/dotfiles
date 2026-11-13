import QtQuick
import QtQuick.Layouts
import "../"

// The volume OSD's content (window lives in shell.qml): flat mantle card
// with an accent underline, sink glyph, level bar and percentage, in the
// panel's pill style. Driven by OsdState.
Item {
    id: root
    implicitWidth: 300
    implicitHeight: 44

    readonly property string glyph: {
        if (OsdState.muted) return "";       // volume off
        if (OsdState.isBluetooth) return "";  // headphones
        if (OsdState.pct < 34) return "";
        if (OsdState.pct < 67) return "";
        return "";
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
        color: OsdState.muted ? Theme.overlay0 : Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    RowLayout {
        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
        spacing: 12

        Text {
            Layout.preferredWidth: 18
            horizontalAlignment: Text.AlignHCenter
            font.family: Theme.iconFontFamily
            font.pixelSize: 15
            color: OsdState.muted ? Theme.overlay0 : Theme.text
            text: root.glyph
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 6
            radius: 3
            color: Theme.surface1

            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                radius: 3
                width: parent.width * Math.min(1, OsdState.muted ? 0 : OsdState.volume)
                color: Theme.accent
                Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Theme.easeOutCubic } }
            }
        }

        Text {
            Layout.preferredWidth: 42
            horizontalAlignment: Text.AlignRight
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            color: OsdState.muted ? Theme.overlay1 : Theme.text
            text: OsdState.muted ? "Muted" : OsdState.pct + "%"
        }
    }
}

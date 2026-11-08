import QtQuick
import QtQuick.Layouts
import "../"

// Sidebar slider: glyph, label, a flat track with an accent fill and the
// value in percent. Drag or click to set; the wheel deliberately does
// nothing here, so scrolling the sidebar over a slider can't change it.
// `value` is 0..1; the row emits moved(v) and the owner applies it (and
// feeds value back). `steps` > 0 snaps to that many equal steps (e.g. 2 =
// 0 / 50 / 100%) for devices with only a few levels.
Item {
    id: root
    property string glyph
    property string label
    property real value: 0
    property bool enabled: true
    property int steps: 0
    signal moved(real v)

    implicitHeight: 30
    Layout.fillWidth: true
    opacity: enabled ? 1 : 0.45

    RowLayout {
        anchors.fill: parent
        spacing: 10

        Text {
            Layout.preferredWidth: 18
            horizontalAlignment: Text.AlignHCenter
            font.family: Theme.iconFontFamily
            font.pixelSize: 14
            color: Theme.accent
            text: root.glyph
        }
        Text {
            Layout.preferredWidth: 78
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.subtext1
            text: root.label
            elide: Text.ElideRight
        }
        Item {
            id: track
            Layout.fillWidth: true
            implicitHeight: 18

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 6
                radius: 3
                color: Theme.surface0
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, root.value))
                    height: parent.height
                    radius: 3
                    color: Theme.accent
                    Behavior on width { NumberAnimation { duration: Theme.animFast } }
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.enabled
                cursorShape: Qt.PointingHandCursor
                function setFrom(x) {
                    var v = Math.max(0, Math.min(1, x / width));
                    if (root.steps > 0) v = Math.round(v * root.steps) / root.steps;
                    if (v !== root.value) root.moved(v);
                }
                onPressed: (m) => setFrom(m.x)
                onPositionChanged: (m) => { if (pressed) setFrom(m.x); }
            }
        }
        Text {
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.features: ({ "tnum": 1 })
            color: Theme.subtext1
            text: Math.round(root.value * 100) + "%"
        }
    }
}

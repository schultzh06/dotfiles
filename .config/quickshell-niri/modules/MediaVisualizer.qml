import QtQuick
import "../"

// Audio spectrum visualizer for one stereo channel, flanking the clock:
// channel "left" sits left of it, "right" right of it. cava's stereo output
// is mirrored (left channel treble->bass, then right channel bass->treble),
// so taking each half in order puts the bass next to the clock on both
// sides. Bars grow symmetrically from the vertical center
// (macOS/waybar style) rather than from a bottom baseline. Collapses to
// zero width and fades out whenever playback isn't actively running
// (paused, stopped, or no player).
Item {
    id: root
    readonly property bool active: MediaState.isPlaying
    property string channel: "right"
    readonly property int offset: channel === "left" ? 0 : Theme.visualizerBarCount

    implicitWidth: active ? Theme.mediaSquareSize : 0
    implicitHeight: Theme.mediaSquareSize
    opacity: active ? 1 : 0
    clip: true

    Behavior on implicitWidth {
        NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutExpo }
    }
    Behavior on opacity {
        NumberAnimation { duration: Theme.animMed }
    }

    Row {
        anchors.centerIn: parent
        spacing: Theme.visualizerBarSpacing

        Repeater {
            model: Theme.visualizerBarCount

            Rectangle {
                id: bar
                required property int index
                readonly property real level: {
                    var levels = MediaState.levels;
                    var i = root.offset + index;
                    return i < levels.length ? Math.max(0, Math.min(100, levels[i])) : 0;
                }

                width: Theme.visualizerBarWidth
                radius: width / 2
                color: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
                height: Math.max(width, Theme.mediaSquareSize * (level / 100))

                Behavior on height {
                    NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                }
            }
        }
    }
}

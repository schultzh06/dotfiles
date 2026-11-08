import QtQuick
import "../"

// Audio spectrum bars from MediaState.levels, growing from the vertical
// centre. `bars` may be fewer than the cava bar count: neighbouring levels
// are averaged down. Always shown -- flat when paused or with no player
// (cava only runs while something plays).
Item {
    id: root
    property int bars: 6
    property real barWidth: 3
    property real barSpacing: 2
    property real maxHeight: 16

    implicitWidth: bars * barWidth + (bars - 1) * barSpacing
    implicitHeight: maxHeight
    // Dimmed while nothing is actually playing.
    opacity: MediaState.isPlaying ? 1 : 0.5
    Behavior on opacity { NumberAnimation { duration: Theme.animMed } }

    Row {
        anchors.centerIn: parent
        spacing: root.barSpacing

        Repeater {
            model: root.bars
            Rectangle {
                required property int index
                readonly property real level: {
                    var lv = MediaState.levels;
                    var per = lv.length / root.bars;
                    var sum = 0, n = 0;
                    for (var i = Math.floor(index * per); i < Math.floor((index + 1) * per) && i < lv.length; i++) {
                        sum += lv[i];
                        n++;
                    }
                    return n > 0 ? Math.max(0, Math.min(100, sum / n)) : 0;
                }
                width: root.barWidth
                radius: width / 2
                color: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
                height: Math.max(width, root.maxHeight * level / 100)
                Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            }
        }
    }
}

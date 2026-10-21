import QtQuick
import QtQuick.Layouts
import "../"

// The sidebar's full player: art, title/artist/album, progress, transport
// controls and the full-width spectrum. A "No media" placeholder (spectrum
// still shown, flat) with no MPRIS player.
ColumnLayout {
    id: root
    spacing: 8
    Layout.fillWidth: true

    function fmt(sec) {
        if (!(sec > 0)) return "0:00";
        var s = Math.floor(sec % 60);
        return Math.floor(sec / 60) + ":" + (s < 10 ? "0" : "") + s;
    }

    Rectangle {
        visible: !MediaState.hasMedia
        Layout.fillWidth: true
        implicitHeight: 56
        color: Theme.alpha(Theme.surface0, 0.55)
        Row {
            anchors.centerIn: parent
            spacing: 10
            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.iconFontFamily
                font.pixelSize: 18
                color: Theme.overlay0
                text: "\uf001"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.fontFamily
                font.pixelSize: 12
                color: Theme.overlay1
                text: "No media playing"
            }
        }
    }

    RowLayout {
        visible: MediaState.hasMedia
        Layout.fillWidth: true
        spacing: 12

        Rectangle {
            implicitWidth: 72
            implicitHeight: 72
            color: Theme.surface0
            clip: true
            Text {
                anchors.centerIn: parent
                visible: art.status !== Image.Ready
                font.family: Theme.iconFontFamily
                font.pixelSize: 26
                color: Theme.overlay1
                text: ""
            }
            Image {
                id: art
                anchors.fill: parent
                source: MediaState.trackArtUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.text
                text: MediaState.trackTitle || "Unknown title"
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.subtext1
                text: MediaState.trackArtist
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                visible: text.length > 0
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.overlay1
                text: MediaState.trackAlbum
                elide: Text.ElideRight
            }

            RowLayout {
                Layout.topMargin: 4
                spacing: 16
                Repeater {
                    model: [
                        { glyph: "", act: "prev" },
                        { glyph: MediaState.isPlaying ? "" : "", act: "toggle" },
                        { glyph: "", act: "next" }
                    ]
                    delegate: Text {
                        required property var modelData
                        font.family: Theme.iconFontFamily
                        font.pixelSize: modelData.act === "toggle" ? 16 : 13
                        color: ctl.containsMouse ? Theme.accent : Theme.text
                        text: modelData.glyph
                        MouseArea {
                            id: ctl
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var p = MediaState.activePlayer;
                                if (!p) return;
                                if (modelData.act === "prev") p.previous();
                                else if (modelData.act === "next") p.next();
                                else p.togglePlaying();
                            }
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: MediaState.hasMedia && MediaState.length > 0
        spacing: 8
        Text {
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.features: ({ "tnum": 1 })
            color: Theme.overlay1
            text: root.fmt(MediaState.position)
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 4
            radius: 2
            color: Theme.surface0
            Rectangle {
                height: parent.height
                radius: 2
                width: parent.width * Math.max(0, Math.min(1, MediaState.position / MediaState.length))
                color: Theme.accent
                Behavior on width { NumberAnimation { duration: 900 } }
            }
        }
        Text {
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.features: ({ "tnum": 1 })
            color: Theme.overlay1
            text: root.fmt(MediaState.length)
        }
    }

    Visualizer {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignHCenter
        bars: Theme.visualizerBarCount
        barWidth: 6
        barSpacing: 6
        maxHeight: 30
    }
}

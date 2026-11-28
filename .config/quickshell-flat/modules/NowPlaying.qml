import QtQuick
import QtQuick.Layouts
import "../"

// Album art (or a gray note) + "Title · Artist" plus a small cava spectrum for the active MPRIS player,
// next to the Arch button (title first, so truncation eats the artist rather
// than the song; the album is only in the tooltip). Click toggles
// play/pause, scroll skips tracks. Shows a dim "No media" with no player;
// the sidebar has the full player.
Pill {
    id: root
    horizontalPadding: 10
    tooltipAlignLeft: true
    // Portrait panel: art + visualizer only (the track is in the tooltip).
    property bool compact: false
    interactive: MediaState.hasMedia
    tooltipText: !MediaState.hasMedia ? "" : [MediaState.trackArtist, MediaState.displayTitle, MediaState.trackAlbum].filter(t => t).join(" — ")

    onClicked: if (MediaState.activePlayer) MediaState.activePlayer.togglePlaying()
    onWheelMoved: (delta) => {
        var p = MediaState.activePlayer;
        if (!p) return;
        if (delta < 0 && p.canGoNext) p.next();
        else if (delta > 0 && p.canGoPrevious) p.previous();
    }

    // Album art thumbnail; a gray music note stands in when there's no
    // player or the art is missing/failed to load.
    Item {
        Layout.preferredWidth: 20
        Layout.preferredHeight: 20
        Layout.alignment: Qt.AlignVCenter
        Text {
            anchors.centerIn: parent
            visible: thumb.status !== Image.Ready
            font.family: Theme.iconFontFamily
            font.pixelSize: 13
            color: Theme.overlay1
            text: ""
        }
        Image {
            id: thumb
            anchors.fill: parent
            source: MediaState.hasMedia ? MediaState.trackArtUrl : ""
            sourceSize.width: 40
            sourceSize.height: 40
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            visible: status === Image.Ready
        }
    }
    Text {
        visible: !root.compact
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: MediaState.hasMedia ? Theme.subtext1 : Theme.overlay0
        text: MediaState.hasMedia ? MediaState.displayTitle : "No media"
        elide: Text.ElideRight
        Layout.maximumWidth: 160
    }
    // Separator dot as its own item so the row spacing sits evenly on both
    // sides (a "· " prefix put 6px spacing on the left but only a space's
    // width on the right). Negative margins trim the 6px gaps to ~4px.
    Text {
        visible: artist.visible
        Layout.leftMargin: -2
        Layout.rightMargin: -2
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.overlay1
        text: "·"
    }
    Text {
        id: artist
        visible: !root.compact && MediaState.hasMedia && MediaState.trackArtist.trim().length > 0
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.overlay1
        text: MediaState.trackArtist
        elide: Text.ElideRight
        Layout.maximumWidth: 90
    }
    Visualizer {
        Layout.leftMargin: 2
        bars: 6
        maxHeight: 14
    }
}

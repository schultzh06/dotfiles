import QtQuick
import QtQuick.Layouts
import "../"

// "▶ Title · Artist" plus a small cava spectrum for the active MPRIS player,
// next to the Arch button (title first, so truncation eats the artist rather
// than the song; the album is only in the tooltip). Click toggles
// play/pause, scroll skips tracks. Shows a dim "No media" with no player;
// the sidebar has the full player.
Pill {
    id: root
    horizontalPadding: 10
    tooltipAlignLeft: true
    interactive: MediaState.hasMedia
    tooltipText: !MediaState.hasMedia ? "" : [MediaState.trackArtist, MediaState.trackTitle, MediaState.trackAlbum].filter(t => t).join(" — ")

    onClicked: if (MediaState.activePlayer) MediaState.activePlayer.togglePlaying()
    onWheelMoved: (delta) => {
        var p = MediaState.activePlayer;
        if (!p) return;
        if (delta < 0 && p.canGoNext) p.next();
        else if (delta > 0 && p.canGoPrevious) p.previous();
    }

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 11
        color: MediaState.hasMedia ? Theme.accent : Theme.overlay0
        text: !MediaState.hasMedia ? "\uf001" : (MediaState.isPlaying ? "\uf04b" : "\uf04c") // note / play / pause
    }
    Text {
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: MediaState.hasMedia ? Theme.subtext1 : Theme.overlay0
        text: MediaState.hasMedia ? MediaState.trackTitle : "No media"
        elide: Text.ElideRight
        Layout.maximumWidth: 160
    }
    Text {
        visible: MediaState.hasMedia && MediaState.trackArtist.length > 0
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.overlay1
        text: "· " + MediaState.trackArtist
        elide: Text.ElideRight
        Layout.maximumWidth: 90
    }
    Visualizer {
        Layout.leftMargin: 2
        bars: 6
        maxHeight: 14
    }
}

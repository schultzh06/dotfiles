pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Shared now-playing state for every screen's panel and sidebar: one Mpris
// lookup and one cava process (spectrum levels) serve all of them -- cava
// reads the same system audio regardless of which surface draws it.
QtObject {
    id: root

    readonly property var _players: Mpris.players.values

    // Prefer whichever player is actually playing; fall back to the first
    // known player so pausing doesn't instantly yank the art away.
    readonly property var activePlayer: {
        for (var i = 0; i < _players.length; i++) {
            if (_players[i].isPlaying) return _players[i];
        }
        return _players.length > 0 ? _players[0] : null;
    }

    readonly property bool hasMedia: activePlayer !== null
    readonly property bool isPlaying: activePlayer !== null && activePlayer.isPlaying
    readonly property string trackTitle: activePlayer ? activePlayer.trackTitle : ""
    // Never blank: players without metadata (or lingering while closing)
    // fall back to the player's name, then a generic label.
    readonly property string displayTitle: {
        if (!activePlayer) return "";
        var t = (activePlayer.trackTitle || "").trim();
        if (t) return t;
        var id = (activePlayer.identity || "").trim();
        return id || "Unknown title";
    }
    readonly property string trackArtist: activePlayer ? activePlayer.trackArtist : ""
    readonly property string trackArtUrl: activePlayer ? activePlayer.trackArtUrl : ""
    readonly property string trackAlbum: activePlayer ? activePlayer.trackAlbum : ""
    readonly property real length: activePlayer ? activePlayer.length : 0

    // MprisPlayer.position isn't pushed while playing; sample it once a second.
    property real position: 0
    property Timer positionTimer: Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.activePlayer !== null
        onTriggered: root.position = root.activePlayer ? root.activePlayer.position : 0
    }

    // Spectrum levels 0..100, cava/cava.conf's `bars` wide. The panel shows a
    // downsampled few (modules/Visualizer.qml), the sidebar all of them.
    readonly property int barCount: Theme.visualizerBarCount
    property var levels: new Array(barCount).fill(0)

    onIsPlayingChanged: {
        if (!isPlaying) root.levels = new Array(root.barCount).fill(0);
    }

    property Process cava: Process {
        running: root.isPlaying
        command: ["cava", "-p", Quickshell.shellPath("cava/cava.conf")]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (data) => {
                var parts = data.split(";").filter(p => p.length > 0).map(Number);
                if (parts.length === root.barCount) root.levels = parts;
            }
        }
    }
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live wallpaper on/off (sidebar tile modules/WallpaperToggle.qml, or
// `qs -p ~/.config/quickshell-flat ipc call wallpaper toggle`). Off freezes
// the shader on its current frame -- it looks the same, just still, and
// costs no GPU since nothing redraws. Persisted in ~/.cache so it survives
// restarts. The lock screen's wallpaper ignores this and always animates.
QtObject {
    id: root

    readonly property bool animate: !paused
    // Shader time per screen name (Wallpaper.syncKey): the desktop and
    // lock-screen copies resume from it, so lock/unlock crossfades match.
    property var times: ({})
    property bool paused: false

    property FileView file: FileView {
        path: Quickshell.env("HOME") + "/.cache/quickshell-flat-wallpaper"
        printErrors: false
        blockLoading: true
        onLoaded: root.paused = text().trim() === "paused"
    }

    function setAnimate(on) {
        paused = !on;
        file.setText(paused ? "paused\n" : "live\n");
    }
    function toggle() { setAnimate(paused); }

    property IpcHandler ipc: IpcHandler {
        target: "wallpaper"
        function toggle(): string { root.toggle(); return root.paused ? "paused" : "live"; }
        function status(): string { return root.paused ? "paused" : "live"; }
    }
}

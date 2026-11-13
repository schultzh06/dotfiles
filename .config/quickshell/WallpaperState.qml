pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live wallpaper on/off: `qs ipc call wallpaper toggle|status`. Off freezes
// the shader on its current frame (no redraws, no GPU). Persisted in ~/.cache
// so it survives restarts. Hyprland copy of quickshell-flat's WallpaperState
// (own cache file, so the two profiles toggle independently).
QtObject {
    id: root

    property bool paused: false
    // Shader time per screen name (Wallpaper.syncKey).
    property var times: ({})
    readonly property bool animate: !paused

    property FileView file: FileView {
        path: Quickshell.env("HOME") + "/.cache/quickshell-hypr-wallpaper"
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

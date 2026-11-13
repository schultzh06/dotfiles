import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "./modules" as Modules

// The session lock (ext-session-lock via Wayfire's session-lock plugin).
// Every screen gets the wallpaper (the shader one on the desktop, the
// ~/Pictures/wp2.jpg on the laptop); only LockState.mainScreen also gets the
// clock, password field, media and power buttons (modules/LockContent.qml).
// Each surface forwards keys to LockState, so typing works no matter which
// screen holds keyboard focus.
Scope {
    IpcHandler {
        target: "lock"
        function lock(): string { LockState.lock(true); return "locked"; }
        function isLocked(): string { return LockState.locked ? "true" : "false"; }
        // Lock surfaces fully opaque (fade-in done); scripts/suspend.sh waits on it.
        function isCovering(): string { return LockState.covering ? "true" : "false"; }
    }

    WlSessionLock {
        locked: LockState.locked

        WlSessionLockSurface {
            id: surface
            // Transparent so the fade in/out shows the desktop underneath
            // (like hyprlock on Hyprland); `fader`'s crust backdrop makes the
            // surface opaque once it's fully in.
            color: "transparent"
            readonly property bool isMain: surface.screen !== null && surface.screen.name === LockState.mainScreen

            Item {
                id: fader
                anchors.fill: parent
                // Starts invisible only for a fresh lock (LockState.fadingIn);
                // fades out on unlock before LockState drops the lock.
                opacity: LockState.fadingIn ? 0 : 1
                Component.onCompleted: opacity = Qt.binding(() => LockState.unlocking ? 0 : 1)
                Behavior on opacity { NumberAnimation { duration: LockState.fadeDuration; easing.type: Easing.InOutCubic } }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.crust
                }
                Loader {
                    anchors.fill: parent
                    active: Theme.shaderWallpaper
                    // Same syncKey as the desktop wallpaper on this screen, so
                    // both run on one clock and the crossfade lines up.
                    sourceComponent: Modules.Wallpaper {
                        running: true
                        syncKey: surface.screen ? surface.screen.name : ""
                    }
                }
                Image {
                    anchors.fill: parent
                    visible: !Theme.shaderWallpaper
                    source: Theme.shaderWallpaper ? "" : "file://" + Quickshell.env("HOME") + "/Pictures/wp2.jpg"
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                // Darken a little so the text reads over the ribbons. Fades
                // with the whole surface, so the desktop's (identical)
                // wallpaper isn't a dim->bright jump.
                Rectangle {
                    anchors.fill: parent
                    color: Theme.crust
                    opacity: surface.isMain ? 0.35 : 0.2
                }

                Item {
                    anchors.fill: parent
                    focus: true
                    Keys.onPressed: event => LockState.key(event)

                    Loader {
                        anchors.fill: parent
                        active: surface.isMain
                        sourceComponent: Modules.LockContent {}
                    }
                }
            }
        }
    }
}

//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import "./modules" as Modules

ShellRoot {
    // Animated aurora wallpaper (desktop only, see Theme.shaderWallpaper):
    // full-screen, click-through, on the Background layer. Own namespace so
    // the bar's blur layer rule doesn't touch it. Frozen while this monitor's
    // workspace has a fullscreen window, or when toggled off
    // (`qs ipc call wallpaper toggle`).
    Variants {
        model: Theme.shaderWallpaper ? Quickshell.screens : []
        PanelWindow {
            id: wallpaperWindow
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            implicitWidth: modelData ? modelData.width : 0
            implicitHeight: modelData ? modelData.height : 0
            exclusiveZone: -1
            color: Theme.crust
            focusable: false
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "quickshell-wallpaper"

            readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
            readonly property bool fullscreenShown: !!(hyprMonitor && hyprMonitor.activeWorkspace
                && hyprMonitor.activeWorkspace.hasFullscreen)

            Modules.Wallpaper {
                anchors.fill: parent
                syncKey: modelData ? modelData.name : ""
                // Expo draws its own (slowed) copy over this one while open.
                running: WallpaperState.animate && !wallpaperWindow.fullscreenShown && !ExpoState.shown
            }
        }
    }

    IpcHandler {
        target: "expo"
        function toggle(): string { ExpoState.toggle(); return "ok"; }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; left: true; right: true }
            implicitHeight: Theme.barHeight + Theme.tooltipReserve
            exclusiveZone: Theme.barHeight
            color: "transparent"
            mask: Region { item: bar }

            Bar {
                id: bar
                anchors { top: parent.top; left: parent.left; right: parent.right }
                screen: modelData
            }
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: dockWindow
            required property var modelData
            screen: modelData
            anchors { bottom: true }
            implicitWidth: dock.restWidth + Theme.dockHorizontalHeadroom * 2
            implicitHeight: dock.hitHeight + Theme.dockMarginBottom
            exclusiveZone: 0
            color: "transparent"
            mask: Region { item: dock.maskItem }

            Dock {
                id: dock
                anchors.fill: parent
                screen: modelData
            }
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            // Bar/Dock each anchor 1-3 edges and set an explicit
            // implicit* size for whichever dimension isn't anchor-
            // stretched; anchoring all 4 edges with no implicit size at
            // all turned out to be an untested combination here -- it
            // mapped (no error, ExpoState.shown read back true) but drew
            // nothing, consistent with the compositor being asked to
            // size a surface with no size hint at all. Binding both
            // dimensions to the screen explicitly sidesteps that.
            implicitWidth: modelData ? modelData.width : 0
            implicitHeight: modelData ? modelData.height : 0
            // Stays mapped through the close animation (Expo.alive).
            visible: expo.alive
            // Whole screen, over the bar and dock (Overlay layer): the open
            // animation zooms out of the real desktop, bar included.
            exclusiveZone: -1
            WlrLayershell.layer: WlrLayer.Overlay
            // Click-through while animating closed.
            mask: ExpoState.shown ? null : emptyRegion
            Region { id: emptyRegion }
            color: "transparent"
            // Distinct namespace so hyprland.lua's blur-quickshell layer
            // rule (tuned for the thin, mostly-static bar/dock) doesn't
            // also apply to this full-screen, live-video-heavy overlay --
            // compositor blur on something this size, updating every
            // frame, was a real chunk of the reported lag. PanelWindow has
            // no plain `namespace` property (confirmed: "Cannot assign to
            // non-existent property"); only the WlrLayershell.namespace
            // attached form compiles. A previous attempt also set
            // WlrLayershell.layer alongside it and the surface never
            // mapped -- namespace alone is untested in isolation, so this
            // is being verified via hyprctl layers, not assumed safe.
            WlrLayershell.namespace: "quickshell-expo"
            // Tried WlrKeyboardFocus.Exclusive here for Escape-to-close --
            // reverted. Confirmed by exact timing twice: the shell died
            // with a Wayland "error in client communication" a few
            // minutes after it was added, specifically when closing an
            // unrelated window (a focus-stack change), and again after a
            // second attempt. An exclusive keyboard grab on a layer-shell
            // surface interacting badly with focus changes elsewhere is a
            // known-risky combination; not worth it for a convenience key.
            // (Escape-to-close now lives in Expo.qml's Keys handler instead,
            // on the OnDemand focus below -- no special grab needed.)
            //
            // OnDemand (for the number-key-to-workspace shortcut) is a
            // different mode, not a retry of the same one -- it plays by
            // the compositor's normal focus-stack rules (participates like
            // any other on-demand surface, e.g. a launcher) rather than
            // Exclusive's forced seat grab that fought focus-stack changes
            // elsewhere. Also, unlike that reverted attempt, this is only
            // ever set while ExpoState.shown -- back to None the instant
            // it hides, so it never holds any special focus mode at rest.
            WlrLayershell.keyboardFocus: ExpoState.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            Expo {
                id: expo
                anchors.fill: parent
                screen: modelData
            }
        }
    }
    // Hold-Super navigation hints: arrows at each screen edge showing what
    // apps are off-screen left/right on the scrolling tape and on the
    // workspace above/below. Shown/hidden by SuperHintState (Hyprland
    // custom events from hyprland.lua's Super_L/Super_R binds).
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: hintWindow
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            // Same explicit full-screen size hint as the Expo block above.
            implicitWidth: modelData ? modelData.width : 0
            implicitHeight: modelData ? modelData.height : 0
            readonly property bool active: SuperHintState.shown && !ExpoState.shown
            // Mapped (still fully transparent) as soon as Super goes down,
            // so the surface already exists when the slide-in starts --
            // mapping it on the same frame the animation began made the
            // first part of the slide stutter.
            readonly property bool preparing: SuperHintState.held && !ExpoState.shown
            // Stay mapped until the fade-out finishes.
            visible: preparing || active || hints.opacity > 0
            // 0 (not -1): keeps clear of the bar's exclusive zone, so the
            // up hint sits just under the bar.
            exclusiveZone: 0
            color: "transparent"
            focusable: false
            // Purely visual -- never eats a click.
            mask: Region {}
            // Own namespace so the bar's blur layer rule doesn't apply to
            // a full-screen surface (see the Expo block above).
            WlrLayershell.namespace: "quickshell-hints"

            SuperHints {
                id: hints
                anchors.fill: parent
                screen: modelData
                revealed: hintWindow.active
                prepared: hintWindow.preparing
            }
        }
    }
}

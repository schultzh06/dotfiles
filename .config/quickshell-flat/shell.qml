//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import "./modules" as Modules

ShellRoot {
    // Session lock (LockScreen.qml); `ipc call lock lock` from scripts/lock.sh.
    LockScreen {}

    // Singletons load lazily; this one only writes a file for the patched
    // expo plugin (workspace labels), so nothing else would load it.
    readonly property bool expoLabelsLoaded: ExpoLabels.path.length > 0
    // Same for the notification server: it has to own the D-Bus name from
    // startup, not from the first time the sidebar is opened.
    readonly property bool notificationsLoaded: NotificationState.historyMax > 0

    // `qs -p ~/.config/quickshell-flat ipc call sidebar toggle` -- opens it on
    // the screen with the focused window (Super+A in wayfire.ini).
    IpcHandler {
        target: "sidebar"
        function toggle(): string {
            var focused = Wayfire.views.find(v => v.activated);
            var name = focused ? focused.output : (Quickshell.screens.length ? Quickshell.screens[0].name : "");
            SidebarState.toggle(name);
            return SidebarState.openOn || "closed";
        }
    }

    // Animated shader wallpaper (desktop only, Theme.shaderWallpaper; the
    // laptop has no live wallpaper). Background
    // layer, click-through, frozen while a fullscreen window covers it.
    Variants {
        model: Theme.shaderWallpaper ? Quickshell.screens : []
        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: Theme.crust
            mask: Region {}
            WlrLayershell.namespace: "quickshell-wallpaper"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Modules.Wallpaper {
                anchors.fill: parent
                syncKey: modelData.name
                // Also paused while the lock fully covers it (the lock surfaces
                // run their own; both keep going during the fades) or when
                // switched off from the sidebar (WallpaperState).
                running: {
                    if (LockState.covering) return false;
                    if (!WallpaperState.animate) return false;
                    var v = Wayfire.focusedOn(modelData.name);
                    return !(v !== null && v.fullscreen);
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: panelWindow
            required property var modelData
            screen: modelData
            anchors { bottom: true; left: true; right: true }
            implicitHeight: Theme.panelHeight + Theme.tooltipReserve
            exclusiveZone: Theme.panelHeight
            color: "transparent"
            mask: Region { item: panel }
            // Wayfire 0.11's blur breaks blurred surfaces on rotated outputs
            // (nothing drawn, or cropped/offset), and its rules can't match
            // by output: portrait screens get a namespace that isn't in
            // [blur] blur_by_default.
            WlrLayershell.namespace: Theme.isPortrait(modelData) ? "quickshell-portrait" : "quickshell"
            // Overlay, not Top: Wayfire hides the whole Top layer the instant
            // a fullscreen window is on top, which would cut the panel off
            // before it could slide away. Fullscreen windows ignore the
            // exclusive zone anyway, so it stays put while hidden.
            WlrLayershell.layer: WlrLayer.Overlay

            // This output's focused window (see Wayfire.focusedOn) is
            // fullscreen: slide the panel off the bottom edge (its mask
            // region goes with it, so nothing is clickable there), and back
            // when that window leaves fullscreen, minimizes, loses focus to
            // another window here (alt-tab to a window over it), or the
            // workspace changes -- or while the sidebar (or a menu) is open
            // over it on this screen.
            readonly property bool fullscreenShown: {
                var v = Wayfire.focusedOn(modelData.name);
                return v !== null && v.fullscreen;
            }
            readonly property bool panelHidden: fullscreenShown
                && SidebarState.openOn !== modelData.name && MenuState.screenName !== modelData.name
            onFullscreenShownChanged: {
                if (!fullscreenShown) return;
                if (MenuState.screenName === modelData.name) MenuState.close();
                if (SidebarState.openOn === modelData.name) SidebarState.close();
            }

            Panel {
                id: panel
                anchors {
                    bottom: parent.bottom; left: parent.left; right: parent.right
                    bottomMargin: panelWindow.panelHidden ? -Theme.panelHeight : 0
                }
                Behavior on anchors.bottomMargin {
                    NumberAnimation { duration: Theme.animSlow; easing.type: Theme.easeOutCubic }
                }
                screen: modelData
            }

            // Stands in for the outside-click catcher over the panel, which
            // now sits above it: while a menu is open here, a click on the
            // panel only closes it. The sidebar deliberately stays open, so
            // its pills (taskbar etc.) stay usable while it's up -- also over
            // a fullscreen game, where the panel only shows with the sidebar.
            MouseArea {
                anchors.fill: panel
                visible: MenuState.screenName === panelWindow.modelData.name
                acceptedButtons: Qt.AllButtons
                onClicked: MenuState.close()
            }
        }
    }

    // Outside-click catcher for the sidebar and the taskbar menu: a
    // transparent full-screen surface (ExclusionMode.Ignore) under them,
    // since layer-shell surfaces have no reliable popup-style grab here. Any
    // click on it closes whatever is open on this screen. The panel is on the
    // Overlay layer above it, so the panel window has its own catcher.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: SidebarState.openOn === modelData.name || MenuState.screenName === modelData.name
                || LauncherState.openOn === modelData.name
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell-catcher"
            WlrLayershell.layer: WlrLayer.Top
            // The sidebar shares the Top layer (so it slides out from under
            // the panel) and may stack below this surface: cut its rect out
            // of the input region so clicks inside it never land here.
            mask: Region {
                x: 0; y: 0; width: catchArea.width; height: catchArea.height
                Region {
                    intersection: Intersection.Subtract
                    x: SidebarState.openOn === modelData.name ? Theme.sidebarMargin : 0
                    y: catchArea.height - Theme.panelHeight - Theme.sidebarMargin - SidebarState.height
                    width: SidebarState.openOn === modelData.name ? Theme.sidebarWidth : 0
                    height: SidebarState.openOn === modelData.name ? SidebarState.height : 0
                }
            }
            MouseArea {
                id: catchArea
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: { SidebarState.close(); MenuState.close(); LauncherState.close(); }
            }
        }
    }

    // Taskbar app menu, centred over the icon it was opened from (clamped
    // to the screen), just above the panel.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: menuWindow
            required property var modelData
            screen: modelData
            visible: MenuState.entry !== null && MenuState.screenName === modelData.name
            anchors { left: true; bottom: true }
            exclusiveZone: 0
            margins {
                bottom: 4
                left: Math.max(6, Math.min(MenuState.anchorX - taskMenu.implicitWidth / 2,
                    (modelData ? modelData.width : 1920) - taskMenu.implicitWidth - 6))
            }
            implicitWidth: taskMenu.implicitWidth
            implicitHeight: taskMenu.implicitHeight
            color: "transparent"
            WlrLayershell.namespace: "quickshell-menu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            Modules.TaskMenu {
                id: taskMenu
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: MenuState.close()
            }
        }
    }

    // Taskbar hover preview, centred over the hovered icon (clamped to the
    // screen) and flush with the panel's top edge, so the cursor can move
    // from the icon onto the cards without crossing a gap. Hidden while a
    // menu or the sidebar is open. Off unless Theme.taskPreviewsEnabled.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: Theme.taskPreviewsEnabled && PreviewState.screenName === modelData.name && taskPreview.windows.length > 0
                && !MenuState.isOpen && SidebarState.openOn === ""
            anchors { left: true; bottom: true }
            exclusiveZone: 0
            margins {
                bottom: 0
                left: Math.max(6, Math.min(PreviewState.anchorX - taskPreview.implicitWidth / 2,
                    (modelData ? modelData.width : 1920) - taskPreview.implicitWidth - 6))
            }
            implicitWidth: taskPreview.implicitWidth
            implicitHeight: taskPreview.implicitHeight
            color: "transparent"
            WlrLayershell.namespace: "quickshell-preview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Modules.TaskPreview {
                id: taskPreview
                anchors.fill: parent
            }
        }
    }

    Variants {
        model: Quickshell.screens
        Scope {
        id: sidebarScope
        required property var modelData

        // Pointer release over fullscreen windows: a game that locked or
        // confined the pointer (pointer-constraints) keeps it as long as its
        // surface has pointer focus, and the Top-layer catcher is hidden
        // under fullscreen. This transparent full-screen Overlay surface maps
        // under the cursor while the sidebar is open over a fullscreen window
        // here, so Wayfire moves pointer focus to it, which deactivates the
        // game's constraint and the cursor moves freely (it re-locks when
        // the catcher unmaps and the game gets the pointer back). Being
        // mapped after the panel it stacks above it, so its input region
        // cuts out the panel strip and the sidebar exactly -- any gap would
        // expose the game and let it re-lock the cursor. A click on it closes
        // the sidebar like the normal catcher.
        PanelWindow {
            readonly property var fsView: Wayfire.focusedOn(sidebarScope.modelData.name)
            screen: sidebarScope.modelData
            visible: SidebarState.openOn === sidebarScope.modelData.name && fsView !== null && fsView.fullscreen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell-catcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {
                x: 0; y: 0; width: releaseArea.width; height: releaseArea.height
                Region {
                    intersection: Intersection.Subtract
                    x: 0; y: releaseArea.height - Theme.panelHeight
                    width: releaseArea.width; height: Theme.panelHeight
                }
                Region {
                    intersection: Intersection.Subtract
                    x: sidebarWindow.margins.left
                    y: releaseArea.height - Theme.panelHeight - sidebarWindow.margins.bottom - sidebarWindow.implicitHeight
                    width: sidebarWindow.implicitWidth; height: sidebarWindow.implicitHeight
                }
            }
            MouseArea {
                id: releaseArea
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: { SidebarState.close(); MenuState.close(); }
            }
        }

        PanelWindow {
            id: sidebarWindow
            readonly property var modelData: sidebarScope.modelData
            screen: modelData
            visible: SidebarState.openOn === modelData.name
            anchors { left: true; bottom: true }
            margins { left: Theme.sidebarMargin; bottom: Theme.sidebarMargin }
            exclusiveZone: 0
            implicitWidth: sidebar.implicitWidth
            implicitHeight: Math.min(sidebar.implicitHeight, (modelData ? modelData.height : 800) - Theme.panelHeight - 16)
            color: "transparent"
            // Unblurred on portrait screens, like the panel (both namespaces
            // are in layer-slide's from_bottom: a short slide up + fade).
            WlrLayershell.namespace: Theme.isPortrait(modelData) ? "quickshell-sidebar-portrait" : "quickshell-sidebar"
            // Top, below the Overlay-layer panel, so it slides up from under
            // the panel. Wayfire hides the whole Top layer under a fullscreen
            // window, so over one it goes on Overlay (above the panel).
            readonly property var focusedHere: Wayfire.focusedOn(modelData.name)
            WlrLayershell.layer: focusedHere !== null && focusedHere.fullscreen ? WlrLayer.Overlay : WlrLayer.Top
            // For the shared catcher's input cut-out.
            onVisibleChanged: if (visible) SidebarState.height = implicitHeight
            onImplicitHeightChanged: if (visible) SidebarState.height = implicitHeight
            // OnDemand (not Exclusive): only so Escape can close it.
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            Sidebar {
                id: sidebar
                anchors.fill: parent
                screen: sidebarWindow.modelData
                focus: true
                Keys.onEscapePressed: SidebarState.close()
                onCloseRequested: SidebarState.close()
            }
        }
        }
    }

    // Volume OSD: bottom-centre above the panel, on the Overlay layer so it
    // shows over fullscreen windows too. Click-through (empty mask). The
    // slide/fade is layer-slide's `quickshell-osd` rule in wayfire.ini.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: OsdState.screenName === modelData.name
            anchors { bottom: true }
            margins { bottom: Theme.panelHeight + 36 }
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: volumeOsd.implicitWidth
            implicitHeight: volumeOsd.implicitHeight
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "quickshell-osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Modules.VolumeOsd {
                id: volumeOsd
                anchors.fill: parent
            }
        }
    }

    // Notification popups (NotificationState; this shell is the
    // notification daemon): top-right column on NotificationState.popupScreen,
    // sized to its cards (blur covers the whole surface, so no slack).
    // Overlay layer so critical ones show over fullscreen windows; input
    // only on the cards. Takes keyboard focus only while a reply is typed.
    // Cards animate themselves, so there's no layer-slide rule.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: NotificationState.popupScreen === modelData.name && NotificationState.popups.count > 0
            anchors { top: true; right: true }
            margins { top: 12; right: 12 }
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: popups.width
            implicitHeight: Math.max(1, popups.implicitHeight)
            color: "transparent"
            mask: Region { item: popups }
            WlrLayershell.namespace: Theme.isPortrait(modelData) ? "quickshell-notifications-portrait" : "quickshell-notifications"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: popups.replying ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            Modules.NotificationPopups {
                id: popups
            }
        }
    }

    // Workspace OSD (WorkspaceNames): the switched-to workspace's name,
    // top-centre in the volume OSD's style, click-through. Namespace
    // `quickshell-workspace` slides down via layer-slide's from_top rule.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: WorkspaceNames.osdScreen === modelData.name
            anchors { top: true }
            margins { top: Theme.workspaceOsdMargin }
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: workspaceOsd.implicitWidth
            implicitHeight: workspaceOsd.implicitHeight
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "quickshell-workspace"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Modules.WorkspaceOsd {
                id: workspaceOsd
                anchors.fill: parent
                screenName: modelData.name
            }
        }
    }

    // App launcher (LauncherState; Super+R -> scripts/launcher.sh), centred,
    // Exclusive keyboard focus while open. Namespace `quickshell-launcher` is
    // blurred and slid up by layer-slide's from_bottom rule; portrait screens
    // get an unblurred namespace (blur breaks on rotated outputs). Outside
    // clicks hit the shared catcher above.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: LauncherState.openOn === modelData.name
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: launcher.implicitWidth
            implicitHeight: launcher.implicitHeight
            color: "transparent"
            WlrLayershell.namespace: Theme.isPortrait(modelData) ? "quickshell-launcher-portrait" : "quickshell-launcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            onVisibleChanged: if (visible) launcher.begin()

            Modules.Launcher {
                id: launcher
                anchors.fill: parent
                portrait: Theme.isPortrait(modelData)
            }
        }
    }

    // Workspace rename field (Super+N -> ipc call workspaces rename), same
    // top-centre spot; takes the keyboard exclusively until Enter/Escape.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: WorkspaceNames.renamingOn === modelData.name
            anchors { top: true }
            margins { top: Theme.workspaceOsdMargin }
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: workspaceRename.implicitWidth
            implicitHeight: workspaceRename.implicitHeight
            color: "transparent"
            WlrLayershell.namespace: "quickshell-workspace"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            onVisibleChanged: if (visible) workspaceRename.begin()

            Modules.WorkspaceRename {
                id: workspaceRename
                anchors.fill: parent
                screenName: modelData.name
            }
        }
    }
}

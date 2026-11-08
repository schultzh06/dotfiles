//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

ShellRoot {
    // `quickshell ipc -p ~/.config/quickshell-niri/shell.qml call sidebar toggle`
    // (Super+A in niri/config.kdl): opens on the focused output.
    IpcHandler {
        target: "sidebar"
        function toggle(): string {
            var ws = Niri.workspaces.find(w => w.is_focused);
            var name = ws ? ws.output : (Quickshell.screens.length ? Quickshell.screens[0].name : "");
            SidebarState.toggle(name);
            return SidebarState.openOn || "closed";
        }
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
            // restArea (strip while hidden, full dock while shown) plus the
            // fixed reveal strip, so the edge under the dock never drops out
            // of the input region mid-change (see Dock.qml revealStrip).
            mask: Region {
                item: dock.maskItem
                Region { item: dock.stripItem }
            }

            Dock {
                id: dock
                anchors.fill: parent
                screen: modelData
            }
        }
    }

    // Outside-click catcher for the sidebar: a transparent full-screen
    // surface (ExclusionMode.Ignore) under it -- layer-shell surfaces have no
    // popup-style grab. Any click on it closes the sidebar (including a click
    // on the bar, which this covers -- so the Arch tile still toggles).
    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: SidebarState.openOn === modelData.name
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell-catcher"
            WlrLayershell.layer: WlrLayer.Top
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: SidebarState.close()
            }
        }
    }

    // The sidebar (Sidebar.qml), top-left under the bar. Slides + fades in
    // from the left in QML (quickshell-flat relied on a Wayfire plugin for
    // this); the window stays mapped until the slide-out finishes.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: sidebarWindow
            required property var modelData
            screen: modelData
            readonly property bool open: SidebarState.openOn === modelData.name
            property real progress: open ? 1 : 0
            Behavior on progress {
                NumberAnimation { duration: Theme.animMed; easing.type: Theme.easeOutCubic }
            }
            visible: open || progress > 0
            anchors { left: true; top: true }
            margins { left: 8; top: 8 }
            exclusiveZone: 0
            implicitWidth: sidebar.implicitWidth
            implicitHeight: Math.min(sidebar.implicitHeight, (modelData ? modelData.height : 800) - Theme.barHeight - 16)
            color: "transparent"
            WlrLayershell.namespace: "quickshell-sidebar"
            WlrLayershell.layer: WlrLayer.Overlay
            // OnDemand (not Exclusive): only so Escape can close it.
            WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            Sidebar {
                id: sidebar
                width: parent.width
                height: parent.height
                x: (sidebarWindow.progress - 1) * (width * 0.35)
                opacity: sidebarWindow.progress
                screen: sidebarWindow.modelData
                focus: true
                Keys.onEscapePressed: SidebarState.close()
                onCloseRequested: SidebarState.close()
            }
        }
    }
}

import QtQuick
import QtQuick.Layouts

import "./modules" as Modules

// The flat profile's single bottom panel (replaces the macOS profile's top
// bar + dock). Left: Arch tile (sidebar), now-playing, quick toggles, clipboard,
// tray menu. Middle: taskbar. Right: compact stats, sound, network, battery,
// clock. Solid, full width; the sidebar holds the expanded versions.
// Pill underlines run through the Mocha palette left to right (red ->
// mauve) instead of all using the accent; the taskbar keeps the accent.
// On a portrait screen (`compact`) the stats pill is dropped (the sidebar
// has it) and now-playing, network and the clock shrink to glyphs/time.
Item {
    id: panel
    required property var screen
    readonly property bool compact: Theme.isPortrait(screen)

    // Fixed to the visible panel height, bottom-anchored within a taller
    // panel window -- see Theme.tooltipReserve; tooltips paint upwards into
    // the reserved space, which is excluded from the input mask.
    height: Theme.panelHeight

    // Outer blocks fit the wider side group (both mirror each other).
    Modules.PanelStripes {
        anchors.fill: parent
        sideWidth: Math.max(leftGroup.x + leftGroup.width,
            panel.width - rightGroup.x) + Theme.panelStripePad
        opacity: Theme.panelOpacityFor(panel.screen)
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 1
        color: Theme.surface0
    }

    RowLayout {
        id: leftGroup
        anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
        spacing: 6
        Modules.ArchMenu {}
        Modules.NowPlaying { underlineColor: Theme.pink; compact: panel.compact }

        // The quick toggles share one pill (and one underline) so they read
        // as a single group rather than four separate items.
        Rectangle {
            implicitWidth: toggles.implicitWidth + 4
            implicitHeight: Theme.pillHeight
            radius: Theme.pillRadius
            color: Theme.alpha(Theme.surface0, 0.55)
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: Theme.underlineHeight
                radius: 1
                color: Theme.mauve
            }
            RowLayout {
                id: toggles
                anchors.centerIn: parent
                spacing: 0
                Modules.Vpn { underline: false; idleColor: "transparent" }
                Modules.PowerProfile { underline: false; idleColor: "transparent" }
                Modules.Idle { underline: false; idleColor: "transparent" }
                Modules.BluetoothPill { underline: false; idleColor: "transparent" }
            }
        }
        Modules.Clipboard { underlineColor: Theme.flamingo; visible: !panel.compact }
        Modules.TrayMenu {}
    }

    // Centred, but pushed aside rather than overlapping a side group when
    // the panel is narrow (portrait).
    Modules.Taskbar {
        anchors.verticalCenter: parent.verticalCenter
        x: Math.round(Math.max(leftGroup.x + leftGroup.width + 6,
            Math.min((panel.width - width) / 2, rightGroup.x - width - 6)))
        screenName: panel.screen.name
    }

    RowLayout {
        id: rightGroup
        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
        spacing: 6
        Modules.StatsPill { underlineColor: Theme.green }
        Modules.Volume { underlineColor: Theme.teal }
        Modules.Network { underlineColor: Theme.rosewater; visible: !panel.compact; compact: panel.compact }
        Modules.Battery { underlineColor: Theme.lavender }
        Modules.PanelClock { underlineColor: Theme.blue; compact: panel.compact }
    }
}

import QtQuick
import QtQuick.Layouts
import "./modules" as Modules

// The flat profile's single bottom panel (replaces the macOS profile's top
// bar + dock). Left: Arch tile (sidebar), now-playing, quick toggles, clipboard, tray.
// Middle: taskbar. Right: compact stats, sound, network, battery, clock,
// power. Solid, full width; the sidebar holds the expanded versions.
// Pill underlines run through the Mocha palette left to right (red ->
// mauve) instead of all using the accent; the taskbar keeps the accent.
Item {
    id: panel
    required property var screen

    // Fixed to the visible panel height, bottom-anchored within a taller
    // panel window -- see Theme.tooltipReserve; tooltips paint upwards into
    // the reserved space, which is excluded from the input mask.
    height: Theme.panelHeight

    Rectangle {
        anchors.fill: parent
        color: Theme.mantle
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 1
        color: Theme.surface0
    }

    RowLayout {
        anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
        spacing: 6
        Modules.ArchMenu {}
        Modules.NowPlaying { underlineColor: Theme.red }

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
                color: Theme.peach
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
        Modules.Clipboard { underlineColor: Theme.yellow }

        Modules.Tray {}
    }

    Modules.Taskbar {
        anchors.centerIn: parent
        screenName: panel.screen.name
    }

    RowLayout {
        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
        spacing: 6
        Modules.StatsPill { underlineColor: Theme.green }
        Modules.Volume { underlineColor: Theme.teal }
        Modules.Network { underlineColor: Theme.blue }
        Modules.Battery { underlineColor: Theme.lavender }
        Modules.PanelClock { underlineColor: Theme.mauve }
        Modules.PowerButton {}
    }
}

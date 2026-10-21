pragma Singleton
import QtQuick
import Quickshell.Hyprland

// Whether the hold-Super navigation hints (SuperHints.qml) are showing.
// Driven by Hyprland custom events rather than IPC calls: hyprland.lua
// binds Super_L/Super_R press and release (non-consuming, so every other
// Super combo still works) to hl.dsp.event("superhint>>down"/"up"), which
// lands here as a socket2 "custom" event -- no process spawn per keypress.
//
// `shown` only flips on after Theme.superHintDelay of continuous holding,
// so quick Super+key combos don't flash the overlay. Once shown it stays
// up for as long as Super is held, including while Super+H/L etc. are
// pressed -- the hints update live, which is the point.
QtObject {
    id: root
    property bool held: false
    property bool shown: false

    property Timer showTimer: Timer {
        interval: Theme.superHintDelay
        onTriggered: root.shown = root.held
    }

    property Connections events: Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "custom") return;
            if (event.data === "superhint>>down") {
                if (root.held) return;
                root.held = true;
                root.showTimer.restart();
            } else if (event.data === "superhint>>up") {
                root.held = false;
                root.showTimer.stop();
                root.shown = false;
            }
        }
    }
}

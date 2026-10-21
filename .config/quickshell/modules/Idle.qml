import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../"

// Idle mode picker (see IdleState): grey coffee cup when hypridle runs
// normally, yellow sleep-off when only suspend is blocked, green full cup
// while keeping awake. Also offers one-shot Lock / Suspend now.
Pill {
    id: root
    horizontalPadding: 6

    readonly property string mode: IdleState.mode
    property bool menuOpen: false

    readonly property var modes: ({
        normal:    { glyph: 0xF06CA, color: Theme.overlay0 }, // coffee-outline
        nosuspend: { glyph: 0xF04B3, color: Theme.yellow },   // sleep-off
        awake:     { glyph: 0xF0176, color: Theme.green }     // coffee
    })
    readonly property var current: modes[mode] ?? modes.normal
    // Keys double as the dropdown's currentKey: timed and indefinite
    // "awake" are separate rows, so tick whichever one is active.
    readonly property string currentKey: mode === "awake"
        ? (IdleState.awakeUntil > 0 ? "awake60" : "awake") : mode

    tooltipText: {
        if (menuOpen) return "";
        if (mode === "nosuspend") return "Idle: no suspend\nScreen still dims, locks and turns off";
        if (mode === "awake")
            return "Idle: keeping awake" + (IdleState.awakeUntil > 0 ? " (" + IdleState.minutesLeft + "m left)" : "");
        return "Idle: normal";
    }

    onClicked: menuOpen = !menuOpen

    // One inhibitor per bar (i.e. per monitor) -- redundant but harmless,
    // and it keeps working if any single monitor is unplugged.
    IdleInhibitor {
        enabled: IdleState.keepAwake
        window: root.QsWindow.window
    }

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: String.fromCodePoint(root.current.glyph)
        color: root.current.color
        Behavior on color { ColorAnimation { duration: Theme.animMed } }
    }

    Text {
        visible: IdleState.keepAwake && IdleState.awakeUntil > 0
        font.family: Theme.fontFamily
        font.pixelSize: 11
        color: Theme.subtext1
        text: IdleState.minutesLeft + "m"
    }

    BarDropdown {
        anchorItem: root
        open: root.menuOpen
        currentKey: root.currentKey
        options: [
            { key: "normal",    label: "Normal",            glyph: 0xF06CA, color: Theme.overlay0 },
            { key: "nosuspend", label: "No suspend",        glyph: 0xF04B3, color: Theme.yellow },
            { key: "awake",     label: "Keep awake",        glyph: 0xF0176, color: Theme.green },
            { key: "awake60",   label: "Keep awake for 1h", glyph: 0xF051F, color: Theme.green }, // timer-sand
            { key: "lock",      label: "Lock now",          glyph: 0xF033E, action: true },
            { key: "suspend",   label: "Suspend now",       glyph: 0xF04B2, action: true }
        ]
        onDismissed: root.menuOpen = false
        onSelected: option => {
            root.menuOpen = false;
            if (option.key === "lock") IdleState.lockNow();
            else if (option.key === "suspend") IdleState.suspendNow();
            else if (option.key === "awake60") IdleState.setMode("awake", 60);
            else IdleState.setMode(option.key, 0);
        }
    }
}

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import "../"

// power-profiles-daemon selector (same backend as powerprofilesctl), via
// Quickshell's built-in PowerProfiles D-Bus binding -- event-driven, no
// polling. Grey when balanced, green on power-saver, red on performance.
Pill {
    id: root
    horizontalPadding: 6

    readonly property int profile: PowerProfiles.profile
    property bool menuOpen: false

    readonly property var options: [
        { key: PowerProfile.PowerSaver,  label: "Power saver", glyph: 0xF032A, color: Theme.green },    // leaf
        { key: PowerProfile.Balanced,    label: "Balanced",    glyph: 0xF0F85, color: Theme.overlay0 }, // speedometer-medium
        { key: PowerProfile.Performance, label: "Performance", glyph: 0xF04C5, color: Theme.red }       // speedometer
    ]
    readonly property var current: options.find(o => o.key === profile) ?? options[1]

    tooltipText: menuOpen ? "" : "Power profile: " + current.label
        + (profile === PowerProfile.Performance && PowerProfiles.degradationReason !== PerformanceDegradationReason.None
            ? " (degraded)" : "")

    onClicked: menuOpen = !menuOpen

    Text {
        font.family: Theme.iconFontFamily
        font.pixelSize: 13
        text: String.fromCodePoint(root.current.glyph)
        color: root.current.color
        Behavior on color { ColorAnimation { duration: Theme.animMed } }
    }

    BarDropdown {
        anchorItem: root
        open: root.menuOpen
        options: root.options.filter(o => o.key !== PowerProfile.Performance
            || PowerProfiles.hasPerformanceProfile)
        currentKey: root.profile
        onDismissed: root.menuOpen = false
        onSelected: option => {
            if (option.key !== root.profile)
                PowerProfiles.profile = option.key;
            root.menuOpen = false;
        }
    }
}
